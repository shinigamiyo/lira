import AppKit

// Use a real AppKit text buffer without presenting a window or reading the desktop.
final class Editor: DraftField {
    let view = NSTextView(frame: .zero)
    let before = "📝 До [", after = "] После 🧊"
    var initial: NSRange { NSRange(location: before.utf16.count, length: 0) }
    var canRevise = true, readable = true, moveAfterSelect = false
    var error: String?
    var reject = false, drop = false, keepSelected = false, hideCaret = false
    var committed = [String](), writes = 0

    init() {
        view.string = before + after
        view.setSelectedRange(initial)
    }
    var range: NSRange? { hideCaret ? nil : view.accessibilitySelectedTextRange() }
    func problem() -> String? { error }
    func read(_ span: NSRange) -> String? {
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
        view.setAccessibilitySelectedText(value)
        if keepSelected { view.setSelectedRange(NSRange(location: old.location, length: value.utf16.count)) }
        return true
    }
    func sendFinal(_ value: String) -> Bool {
        committed.append(value)
        return write(value)
    }
    func check(_ inside: String) {
        precondition(view.string == before + inside + after, view.string)
        precondition(view.selectedRange() == NSRange(location: before.utf16.count + inside.utf16.count, length: 0))
    }
}
