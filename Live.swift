import Cocoa
import AVFoundation

func frontmostWindowID(_ pid:pid_t)->CGWindowID? {
    guard let windows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else{return nil}
    for window in windows {
        guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value==pid,
              (window[kCGWindowLayer as String] as? NSNumber)?.intValue==0,
              let number=window[kCGWindowNumber as String] as? NSNumber else{continue}
        return CGWindowID(number.uint32Value)
    }
    return nil
}

// Audio capture stays on the main queue; model inference is serialized here.
final class Speech {
    let queue=inferenceQueue
    var samples=[Float]()
    var silence=0, index=0, rate=16000
    var previewBusy=false, checkpoint=0
    var voice=false
    var onText:((Int,String,Bool)->Void)?
    var level:CGFloat=0

    func feed(_ chunk:[Float],_ hz:Int) {
        rate=hz
        let rms=sqrt(chunk.reduce(Float(0)){$0+$1*$1}/Float(max(1,chunk.count)))
        level=CGFloat(min(25,3+sqrt(rms)*85))
        samples += chunk
        if rms>0.004 {silence=0;voice=true} else {silence += chunk.count}
        if !voice {
            if samples.count>hz/5 {samples.removeFirst(samples.count-hz/5)}
            return
        }
        if (silence>hz/3 && samples.count>hz/2) ||
            (samples.count>hz*10 && silence>hz/8) || samples.count>hz*22 {
            flush()
        } else if !previewBusy && samples.count-checkpoint >= hz*45/100 {
            checkpoint=samples.count
            previewBusy=true
            submit(false)
        }
    }

    func flush(completion:(()->Void)?=nil) {
        if voice && samples.count>rate/10 {
            samples += [Float](repeating:0,count:rate/8)
            submit(true)
            index += 1
        }
        checkpoint=0;voice=false;silence=0;samples=[]
        if let completion {
            queue.async { DispatchQueue.main.async(execute:completion) }
        }
    }

    private func submit(_ final:Bool) {
        let data=samples,hz=rate,id=index
        queue.async { [self] in
            var text=""
            if let ptr=decodeAudio(data,Int32(data.count),Int32(hz)) {
                text=String(cString:ptr).trimmingCharacters(in:.whitespacesAndNewlines)
                free(ptr)
            }
            DispatchQueue.main.async { if !final { self.previewBusy=false }; self.onText?(id,text,final) }
        }
    }
}

func attribute(_ field:AXUIElement,_ name:String)->CFTypeRef? {
    var value:CFTypeRef?
    guard AXUIElementCopyAttributeValue(field,name as CFString,&value) == .success else{return nil}
    return value
}
func selection(_ field:AXUIElement)->CFRange? {
    guard let obj=attribute(field,kAXSelectedTextRangeAttribute),CFGetTypeID(obj)==AXValueGetTypeID() else{return nil}
    var range=CFRange()
    guard AXValueGetValue(obj as! AXValue,.cfRange,&range),range.location>=0 else{return nil}
    return range
}
func writable(_ field:AXUIElement,_ key:String)->Bool {
    var flag=DarwinBoolean(false)
    return AXUIElementIsAttributeSettable(field,key as CFString,&flag) == .success && flag.boolValue
}
func parent(_ element:AXUIElement)->AXUIElement? {
    guard let value=attribute(element,kAXParentAttribute),CFGetTypeID(value)==AXUIElementGetTypeID() else{return nil}
    return unsafeBitCast(value,to:AXUIElement.self)
}
func editable(_ element:AXUIElement)->Bool {
    let role=attribute(element,kAXRoleAttribute) as? String ?? ""
    return selection(element) != nil || writable(element,kAXSelectedTextAttribute) ||
        [kAXTextAreaRole,kAXTextFieldRole,kAXComboBoxRole].contains(role)
}
func focusedInput(_ focused:AXUIElement,_ expectedPID:pid_t)->AXUIElement? {
    var element:AXUIElement?=focused
    for _ in 0..<12 {
        guard let current=element else{return nil}
        var pid:pid_t=0
        guard AXUIElementGetPid(current,&pid) == .success,pid==expectedPID else{return nil}
        if !secure(current) && editable(current) {return current}
        element=parent(current)
    }
    return nil
}

final class Destination {
    let pid:pid_t?
    let windowID:CGWindowID?
    let focusedElement:AXUIElement?
    var changed=false
    var transcript=""
    init(_ pid:pid_t?){
        self.pid=pid
        self.windowID=pid.flatMap(frontmostWindowID)
        if let pid,let element=focused(){
            var focusedPID:pid_t=0
            self.focusedElement=AXUIElementGetPid(element,&focusedPID) == .success && focusedPID==pid ? element : nil
        }else{self.focusedElement=nil}
    }
    func current()->Bool {
        guard let pid else{return false}
        let front=NSWorkspace.shared.frontmostApplication?.processIdentifier
        return front==pid || front==ProcessInfo.processInfo.processIdentifier
    }
    func sameWindow()->Bool {
        guard let pid else{return false}
        guard let windowID,let current=frontmostWindowID(pid) else{return true}
        return current==windowID
    }
    func sameFocus()->Bool {
        guard let pid,focusedElement != nil,let current=focused() else{return true}
        var focusedPID:pid_t=0
        guard AXUIElementGetPid(current,&focusedPID) == .success else{return true}
        return focusedPID==pid
    }
    private var previous=[String]()
    private var committed=[String]()
    var failure:String?
    var input:AXUIElement?
    var expectedCaret:Int?
    var lastInput=Date.distantPast

    func update(_ text:String,_ final:Bool)->String {
        let words=text.split(whereSeparator:{$0.isWhitespace}).map(String.init)
        defer {
            previous=final ? [] : words
            if final {
                let phrase=words.joined(separator:" ")
                if !phrase.isEmpty { transcript += (transcript.isEmpty ? "" : " ")+phrase }
                committed=[]
            }
        }
        let count=final ? words.count : zip(previous,words).prefix(while:{$0.0==$0.1}).count
        guard count>committed.count || (final && count==committed.count && count>0) else{return ""}
        // Never erase existing input or guess an offset after a revised prefix.
        func normalized(_ word:String)->String {
            word.lowercased().trimmingCharacters(in:.punctuationCharacters)
        }
        guard zip(committed,words).allSatisfy({normalized($0.0)==normalized($0.1)}) else {
            if final {failure="Фраза изменилась · полный текст в меню"}
            return ""
        }
        var delta=""
        if let old=committed.last {
            let revised=words[committed.count-1]
            if revised.hasPrefix(old) {delta += revised.dropFirst(old.count)}
        }
        if count==committed.count {return delta}
        if !committed.isEmpty || !transcript.isEmpty {delta += " "}
        delta += words[committed.count..<count].joined(separator:" ")
        committed=Array(words.prefix(count))
        return delta
    }
}
