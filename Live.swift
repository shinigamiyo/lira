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

// The tap only copies the frames and transfers them to the session. A closed port
// rejects late callbacks from a previous device, even after a successful restart.
final class AudioPort {
    private let stream: Speech
    private let lock = NSLock()
    private var closed = false
    private var last: TimeInterval?
    var lastFrame: TimeInterval? { lock.withLock { last } }
    init(_ stream: Speech) { self.stream = stream }

    func push(_ data: [Float], rate: Int) {
        guard !data.isEmpty, rate > 0 else { return }
        lock.withLock {
            guard !closed else { return }
            last = ProcessInfo.processInfo.systemUptime
            stream.feed(data, rate)
        }
    }

    func close() {
        lock.withLock {
            guard !closed else { return }
            closed = true
            stream.flush()
        }
    }
}

// Absence of callbacks is a fault. A healthy stream of silent samples isn't.
struct InputHealth {
    enum Action { case ok, waiting, restart, end }
    private(set) var interrupted = false
    private(set) var attempts = 0
    private var since: TimeInterval
    private var retryAt: TimeInterval?
    private var healthySince: TimeInterval?
    init(start: TimeInterval) { since = start }

    mutating func check(now:TimeInterval, running:Bool, lastFrame:TimeInterval?) -> Action {
        if let retryAt {
            if now < retryAt { return .waiting }
            self.retryAt = nil
            attempts += 1
            since = now
            return .restart
        }
        if running && now - (lastFrame ?? since) < 2 {
            if lastFrame != nil {
                if healthySince == nil { healthySince = now }
                if let healthySince, now - healthySince >= 5 { attempts = 0 }
                return .ok
            }
            return interrupted ? .waiting : .ok
        }
        healthySince = nil
        interrupted = true
        guard attempts < 3 else { return .end }
        retryAt = now + [0.5, 1, 2][attempts]
        return .waiting
    }
}

final class Speech {
    typealias Decode = ([Float], Int) -> String?
    private let audio = DispatchQueue(label:"Lira.audio",qos:.userInitiated)
    private let decode: Decode
    private let lock = NSLock()
    private var cancelled = false
    private var active: Bool { lock.withLock { !cancelled } }
    private var samples = [Float]()
    private var silence = 0, index = 0, rate = 16000
    private var previewBusy = false, checkpoint = 0
    private var voice = false
    // Set on the main thread before feeding the first buffer. Callbacks run on main.
    var onText: ((Int,String,Bool)->Void)?
    var onLevel: ((CGFloat)->Void)?
    var onDecodeError: (()->Void)?

    init(decode: @escaping Decode = { data, hz in
        guard let ptr = decodeAudio(data,Int32(data.count),Int32(hz)) else { return nil }
        defer { free(ptr) }
        return String(cString:ptr).trimmingCharacters(in:.whitespacesAndNewlines)
    }) { self.decode = decode }

    func cancel() { lock.withLock { cancelled = true } }

    func feed(_ chunk:[Float], _ hz:Int) {
        guard !chunk.isEmpty, hz > 0 else { return }
        audio.async { [self] in
            guard active else { return }
            if rate != hz { finishSegment() }
            rate = hz
            let rms = sqrt(chunk.reduce(Float(0)) { $0 + $1*$1 } / Float(chunk.count))
            let level = CGFloat(min(25,3+sqrt(rms)*85))
            DispatchQueue.main.async { [self] in if active { onLevel?(level) } }
            samples += chunk
            if rms > 0.004 { silence = 0; voice = true } else { silence += chunk.count }
            if !voice {
                if samples.count > hz/5 { samples.removeFirst(samples.count - hz/5) }
                return
            }
            if (silence > hz/3 && samples.count > hz/2) ||
                (samples.count > hz*10 && silence > hz/8) || samples.count > hz*22 {
                finishSegment()
            } else if !previewBusy && samples.count - checkpoint >= hz*45/100 {
                checkpoint = samples.count
                previewBusy = true
                submit(false)
            }
        }
    }

    func flush(completion:(()->Void)? = nil) {
        audio.async { [self] in
            finishSegment()
            // The final decodes enqueue their callbacks on main before this barrier.
            if let completion { inferenceQueue.async { DispatchQueue.main.async(execute:completion) } }
        }
    }

    private func finishSegment() {
        if voice && active {
            samples += [Float](repeating:0,count:rate/8)
            submit(true)
            index += 1
        }
        checkpoint = 0; voice = false; silence = 0; samples = []
    }

    private func submit(_ final:Bool) {
        let data = samples, hz = rate, id = index
        inferenceQueue.async { [self] in
            guard active else { return }
            // Don't spend time decoding a preview after the pause is already known.
            if !final && audio.sync(execute:{ id != index }) {
                audio.async { self.previewBusy = false }
                return
            }
            let text = decode(data,hz)
            if !final {
                let current = audio.sync { () -> Bool in
                    previewBusy = false
                    return index == id
                }
                guard current else { return }
            }
            DispatchQueue.main.async { [self] in
                guard active else { return }
                if let text { onText?(id,text,final) }
                else if final { onDecodeError?() }
            }
        }
    }
}

enum ElectronFocus {
    static func supports(_ app: NSRunningApplication) -> Bool {
        guard let root = app.bundleURL else { return false }
        let framework = root.appendingPathComponent("Contents/Frameworks/Electron Framework.framework")
        let files = FileManager.default
        if files.fileExists(atPath:framework.path) { return true }
        // Packaged Electron builds can rename the framework, including Codex.
        let resources = root.appendingPathComponent("Contents/Resources")
        return ["app.asar","webview.asar"].allSatisfy {
            files.fileExists(atPath:resources.appendingPathComponent($0).path)
        }
    }

    // Electron builds the AX tree on demand. Warm it on activation, before the hotkey.
    static func prepare(_ app: NSRunningApplication) {
        guard app.isActive, supports(app), AXIsProcessTrusted() else { return }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.12)
        let result = AXUIElementSetAttributeValue(root,"AXManualAccessibility" as CFString,kCFBooleanTrue)
        if result != .success { NSLog("Lira AX: manual %d",result.rawValue) }
    }

    static func resolve<T>(system: T?, electron: Bool, active: Bool, local: () -> T?) -> T? {
        if let system { return system }
        return electron && active ? local() : nil
    }
}

func focused(_ pid: pid_t, electron: Bool) -> AXUIElement? {
    func element(_ root: AXUIElement) -> AXUIElement? {
        guard let ref = attribute(root,kAXFocusedUIElementAttribute),
              CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return (ref as! AXUIElement)
    }
    let global = element(AXUIElementCreateSystemWide())
    if let global { return global }
    return ElectronFocus.resolve(system:global, electron:electron,
        active:NSWorkspace.shared.frontmostApplication?.processIdentifier == pid) {
        element(AXUIElementCreateApplication(pid))
    }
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

// Only the explicitly supplied element is readable. This adapter does not search
// for a window, access the pasteboard, emit keyboard events or read a whole document.
class AXBuffer {
    let input: AXUIElement?
    var disabled: Bool { false }
    init(input: AXUIElement?) {
        self.input = input
        if let input { AXUIElementSetMessagingTimeout(input,0.12) }
    }
    var range: NSRange? { input.flatMap(cursor) }
    var characterCount: Int? {
        guard let input, let count = attribute(input,kAXNumberOfCharactersAttribute) as? NSNumber,
              count.intValue >= 0, count.intValue <= Int(Int32.max) else { return nil }
        return count.intValue
    }
    var canRevise: Bool {
        guard let input, writable(input,kAXSelectedTextRangeAttribute),
              writable(input,kAXSelectedTextAttribute) else { return false }
        return canRead
    }
    var canRead: Bool {
        guard let input else { return false }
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
        guard !disabled, let input, let value = axRange(span) else { return false }
        return AXUIElementSetAttributeValue(input,kAXSelectedTextRangeAttribute as CFString,value) == .success
    }
    func write(_ value: String) -> Bool {
        guard !disabled, let input else { return false }
        let result = AXUIElementSetAttributeValue(input,kAXSelectedTextAttribute as CFString,value as CFString)
        return result == .success
    }
}

final class Destination: AXBuffer, DraftField {
    override var disabled: Bool { changed }
    let pid: pid_t?
    let windowID: CGWindowID?
    let prefersKeyboard: Bool
    let initial: NSRange?
    private let initialFocus: AXUIElement?
    private let state = NSLock()
    private var invalid = false
    var changed: Bool {
        get { state.withLock { invalid } }
        set { state.withLock { invalid = invalid || newValue } }
    }

    init(_ pid: pid_t?) {
        self.pid = pid
        windowID = pid.flatMap(frontmostWindowID)
        let app = pid.flatMap { NSRunningApplication(processIdentifier:$0) }
        prefersKeyboard = app.map(ElectronFocus.supports) ?? false
        // A menu command can momentarily focus Lira instead of the editor.
        let focus: AXUIElement?
        if let pid, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
            var candidate = focused(pid,electron:prefersKeyboard)
            if prefersKeyboard, let app, candidate.map(editable) != true {
                ElectronFocus.prepare(app)
                let originalWindow = windowID
                for delay in [0.015,0.035,0.06] {
                    guard let originalWindow, app.isActive, !IsSecureEventInputEnabled() else { break }
                    if let existing = candidate {
                        var owner: pid_t = 0
                        guard AXUIElementGetPid(existing,&owner) == .success, owner == pid,
                              !protectedFocus(existing), focusedInput(existing,pid) == nil,
                              let role = attribute(existing,kAXRoleAttribute) as? String,
                              ["AXWindow","AXWebArea","AXGroup","AXApplication"].contains(role) else { break }
                    }
                    Thread.sleep(forTimeInterval:delay)
                    guard app.isActive, frontmostWindowID(pid) == originalWindow else { candidate = nil; break }
                    candidate = focused(pid,electron:true)
                    if let candidate, editable(candidate) { break }
                }
            }
            focus = candidate
        } else if let pid, let appFocus = attribute(AXUIElementCreateApplication(pid),kAXFocusedUIElementAttribute),
                  CFGetTypeID(appFocus) == AXUIElementGetTypeID() {
            focus = (appFocus as! AXUIElement)
        } else { focus = nil }
        initialFocus = focus
        let input: AXUIElement?
        if let pid, let focus, !IsSecureEventInputEnabled(), !protectedFocus(focus) {
            input = focusedInput(focus,pid)
        } else { input = nil }
        initial = input.flatMap(cursor)
        super.init(input:input)
        if prefersKeyboard {
            NSLog("Lira AX: focus=%d editor=%d caret=%d",focus != nil ? 1:0,input != nil ? 1:0,initial != nil ? 1:0)
        }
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
    var windowChanged: Bool {
        guard let pid, let windowID, let now = frontmostWindowID(pid) else { return false }
        return now != windowID
    }
    var temporarilyUnavailable: Bool {
        guard !changed, !Thread.isMainThread, let pid, current() else { return false }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier != pid ||
            (windowID != nil && frontmostWindowID(pid) == nil)
    }
    func problem() -> String? {
        guard CGPreflightPostEventAccess() else { return "Проверьте доступ в настройках Lira" }
        guard let pid, !changed, sameWindow(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            return "Окно изменилось · текст в меню"
        }
        guard !IsSecureEventInputEnabled() else { return "Защищённое поле · ввод остановлен" }
        var result = focused(pid,electron:prefersKeyboard)
        if result == nil && !Thread.isMainThread {
            for delay in [0.03,0.08,0.16,0.32,0.48] {
                Thread.sleep(forTimeInterval:delay)
                guard !changed, sameWindow(), NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { break }
                result = focused(pid,electron:prefersKeyboard)
                if result != nil { break }
            }
        }
        guard !changed, !IsSecureEventInputEnabled(), let focus = result, !protectedFocus(focus) else {
            return "Ввод недоступен · текст в меню"
        }
        guard let input else { return "Поле не найдено · текст в меню" }
        guard let initialFocus,
              (CFEqual(initialFocus, focus) || prefersKeyboard),
              let now = focusedInput(focus,pid), CFEqual(input,now) else {
            return "Проверьте поле · текст в меню"
        }
        if let ranges = attribute(input,kAXSelectedTextRangesAttribute) as? [Any], ranges.count > 1 {
            return "Несколько курсоров · текст в меню"
        }
        return nil
    }
    var canPaste: Bool {
        guard !UserDefaults.standard.bool(forKey:"disablePasteFallback"),
              let input, let role = attribute(input,kAXRoleAttribute) as? String else { return false }
        return [kAXTextAreaRole,kAXTextFieldRole,kAXComboBoxRole].contains(role) || range != nil
    }
    func beginPaste(_ text:String, valid: () -> Bool) -> (() -> Void)? {
        guard let pid, canPaste, valid(), problem() == nil,
              let source = CGEventSource(stateID:.privateState),
              let down = CGEvent(keyboardEventSource:source,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:true),
              let up = CGEvent(keyboardEventSource:source,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:false),
              let lease = PasteLease(text,on:.general) else { return nil }
        guard valid(), range?.length == 0, problem() == nil, lease.active else {
            lease.finish()
            return nil
        }
        for event in [down,up] {
            event.flags = .maskCommand
            event.postToPid(pid)
        }
        return { lease.finish() }
    }

    func sendFinal(_ text: String) -> Bool {
        guard let pid, problem() == nil, (range?.length ?? 0) == 0 else { return false }
        let source = CGEventSource(stateID:.privateState)
        for character in text {
            guard !changed, (range?.length ?? 0) == 0, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  !IsSecureEventInputEnabled(), let initialFocus, let now = focused(pid,electron:prefersKeyboard),
                  (CFEqual(initialFocus,now) || (prefersKeyboard && problem() == nil)), !secure(now),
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
