import Cocoa
import AVFoundation
import Carbon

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
            DispatchQueue.main.async {
                if !final {
                    self.previewBusy=false
                    guard id == self.index else { return } // A final result is already queued.
                }
                self.onText?(id,text,final)
            }
        }
    }
}

func focused() -> AXUIElement? {
    var ref:CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(),kAXFocusedUIElementAttribute as CFString,&ref) == .success, let ref, CFGetTypeID(ref)==AXUIElementGetTypeID() else{return nil}
    return (ref as! AXUIElement)
}
func secure(_ field:AXUIElement)->Bool {
    var value:CFTypeRef?
    AXUIElementCopyAttributeValue(field,kAXSubroleAttribute as CFString,&value)
    return value as? String == kAXSecureTextFieldSubrole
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

private func protectedFocus(_ focus: AXUIElement) -> Bool {
    var element: AXUIElement? = focus
    for _ in 0..<12 {
        guard let current = element else { return false }
        if secure(current) { return true }
        element = parent(current)
    }
    return false
}

private func cursor(_ field: AXUIElement) -> NSRange? {
    guard let r = selection(field), r.length >= 0, r.location <= Int(Int32.max), r.length <= Int(Int32.max) else { return nil }
    return NSRange(location:r.location, length:r.length)
}

final class Destination: DraftField {
    let pid: pid_t?
    let windowID: CGWindowID?
    let draft: LiveDraft
    private let input: AXUIElement?
    private let initialFocus: AXUIElement?
    var changed = false

    init(_ pid: pid_t?) {
        self.pid = pid
        windowID = pid.flatMap(frontmostWindowID)
        // A menu command can momentarily focus Lira instead of the editor.
        let focus: AXUIElement?
        if let pid, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
            focus = focused()
        } else if let pid, let appFocus = attribute(AXUIElementCreateApplication(pid),kAXFocusedUIElementAttribute),
                  CFGetTypeID(appFocus) == AXUIElementGetTypeID() {
            focus = (appFocus as! AXUIElement)
        } else { focus = nil }
        initialFocus = focus
        if let pid, let focus, !IsSecureEventInputEnabled(), !protectedFocus(focus) {
            input = focusedInput(focus,pid)
        } else { input = nil }
        draft = LiveDraft(initial:input.flatMap(cursor))
    }
    func current() -> Bool {
        guard let pid else { return false }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return front == pid || front == ProcessInfo.processInfo.processIdentifier
    }
    func sameWindow() -> Bool {
        guard let pid else { return false }
        guard let windowID else { return true }
        return frontmostWindowID(pid) == windowID
    }
    func problem() -> String? {
        guard CGPreflightPostEventAccess() else { return "Проверьте доступ в настройках Lira" }
        guard let pid, !changed, sameWindow(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            return "Окно изменилось · текст в меню"
        }
        guard !IsSecureEventInputEnabled(), let focus = focused(), !protectedFocus(focus) else {
            return "Ввод недоступен · текст в меню"
        }
        guard let input, let initialFocus, CFEqual(initialFocus, focus),
              let now = focusedInput(focus,pid), CFEqual(input,now) else {
            return "Проверьте поле · текст в меню"
        }
        if let ranges = attribute(input,kAXSelectedTextRangesAttribute) as? [Any], ranges.count > 1 {
            return "Несколько курсоров · текст в меню"
        }
        return nil
    }
    var range: NSRange? { input.flatMap(cursor) }
    var canRevise: Bool {
        guard let input, writable(input,kAXSelectedTextRangeAttribute),
              writable(input,kAXSelectedTextAttribute) else { return false }
        var names: CFArray?
        guard AXUIElementCopyParameterizedAttributeNames(input,&names) == .success else { return false }
        return (names as? [String])?.contains(kAXStringForRangeParameterizedAttribute) == true
    }
    private func axRange(_ span: NSRange) -> AXValue? {
        var value = CFRange(location:span.location,length:span.length)
        return AXValueCreate(.cfRange,&value)
    }
    func read(_ span: NSRange) -> String? {
        guard let input, let value = axRange(span) else { return nil }
        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(input,kAXStringForRangeParameterizedAttribute as CFString,
                                                         value,&result) == .success else { return nil }
        return result as? String
    }
    func select(_ span: NSRange) -> Bool {
        guard let input, let value = axRange(span) else { return false }
        return AXUIElementSetAttributeValue(input,kAXSelectedTextRangeAttribute as CFString,value) == .success
    }
    func write(_ value: String) -> Bool {
        guard let input else { return false }
        return AXUIElementSetAttributeValue(input,kAXSelectedTextAttribute as CFString,value as CFString) == .success
    }
    func sendFinal(_ text: String) -> Bool {
        guard let pid, problem() == nil, (range?.length ?? 0) == 0 else { return false }
        let source = CGEventSource(stateID:.privateState)
        for character in text {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  !IsSecureEventInputEnabled(), let initialFocus, let now = focused(),
                  CFEqual(initialFocus,now), !secure(now),
                  let down = CGEvent(keyboardEventSource:source,virtualKey:0,keyDown:true),
                  let up = CGEvent(keyboardEventSource:source,virtualKey:0,keyDown:false) else { return false }
            let units = Array(String(character).utf16)
            for event in [down,up] {
                event.flags = []
                event.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
                event.postToPid(pid)
            }
        }
        return true
    }
}
