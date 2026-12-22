import AppKit

// Use a real AppKit text buffer without presenting a window or reading the desktop.
final class Editor: DraftField {
    let view = NSTextView(frame: .zero)
    let before = "📝 До [", after = "] После 🧊"
    var initial: NSRange { NSRange(location: before.utf16.count, length: 0) }
    var canRevise = true, readable = true, moveAfterSelect = false
    var prefersKeyboard = false, temporarilyUnavailable = false
    var error: String?
    var reject = false, drop = false, keepSelected = false, hideCaret = false
    var committed = [String](), writes = 0

    var staleReads = 0, hiddenReadsAfterWrite = 0
    var acceptButReportFailure = false
    var takeOnce: Int?
    var onKeyboard: (() -> Void)?
    var onWrite: (() -> Void)?
    var characterCount: Int? { view.string.utf16.count }

    init() {
        view.string = before + after
        view.setSelectedRange(initial)
    }
    var range: NSRange? { hideCaret ? nil : view.accessibilitySelectedTextRange() }
    func problem() -> String? { error }
    func read(_ span: NSRange) -> String? {
        if staleReads > 0 { staleReads -= 1; return nil }
        guard readable && NSMaxRange(span) <= view.string.utf16.count else { return nil }
        return view.accessibilityString(for: span)
    }
    func select(_ span: NSRange) -> Bool {
        view.setAccessibilitySelectedTextRange(span)
        if moveAfterSelect { view.setSelectedRange(initial) }
        return true
    }
    func write(_ value: String) -> Bool {
        if reject { return false }
        writes += 1
        if drop { return true }
        let old = view.selectedRange()
        let actual = takeOnce.map { String(value.prefix($0)) } ?? value
        takeOnce = nil
        view.setAccessibilitySelectedText(actual)
        staleReads = hiddenReadsAfterWrite
        onWrite?()
        if keepSelected { view.setSelectedRange(NSRange(location: old.location, length: value.utf16.count)) }
        return !acceptButReportFailure
    }
    func sendFinal(_ value: String) -> Bool {
        onKeyboard?()
        committed.append(value)
        return write(value)
    }
    var allowPaste = false, ignorePaste = false
    var pastes = 0, restored = 0
    var canPaste: Bool { allowPaste }
    func beginPaste(_ text:String, valid: () -> Bool) -> (() -> Void)? {
        guard allowPaste, valid() else { return nil }
        pastes += 1
        if !ignorePaste { drop = false; _ = write(text) }
        return { self.restored += 1 }
    }
    func check(_ inside: String) {
        precondition(view.string == before + inside + after, view.string)
        precondition(view.selectedRange() == NSRange(location: before.utf16.count + inside.utf16.count, length: 0))
    }
}
