import AppKit

// Only accesses the child created by this test, regardless of the user's focus.
final class Fixture: AXBuffer, DraftField {
    let child = Process()
    init?(_ path: String) throws {
        let process = child
        process.executableURL = URL(fileURLWithPath:path)
        try process.run()
        let root = AXUIElementCreateApplication(process.processIdentifier)
        func find(_ e: AXUIElement) -> AXUIElement? {
            var pid:pid_t = 0
            guard process.isRunning, AXUIElementGetPid(e,&pid) == .success, pid == process.processIdentifier else { return nil }
            if attribute(e,kAXRoleAttribute) as? String == kAXTextAreaRole { return e }
            for node in attribute(e,kAXChildrenAttribute) as? [AXUIElement] ?? [] {
                if let field = find(node) { return field }
            }
            return nil
        }
        var result: AXUIElement?
        for _ in 0..<50 {
            result = find(root)
            if result != nil { break }
            Thread.sleep(forTimeInterval:0.05)
        }
        guard let result else { if process.isRunning { process.terminate() }; return nil }
        super.init(input:result)
    }
    func problem() -> String? {
        var pid:pid_t = 0
        guard child.isRunning, let input, AXUIElementGetPid(input,&pid) == .success,
              pid == child.processIdentifier, !secure(input) else { return "Wrong test fixture" }
        return nil
    }
    func sendFinal(_ text:String) -> Bool { fatalError("Never emit keys in a test") }
    func check(_ inside: String) -> Bool {
        let expected = "Лёд ❄️ ["+inside+"] 🧊"
        return characterCount == expected.utf16.count &&
            read(NSRange(location:0,length:expected.utf16.count)) == expected
    }
}
