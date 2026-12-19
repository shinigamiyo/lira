import Foundation

// All offsets refer to UTF-16 code units, as in macOS accessibility ranges.
protocol DraftField: AnyObject {
    var range: NSRange? { get }
    var canRevise: Bool { get }
    func problem() -> String?
    func read(_ span: NSRange) -> String?
    func select(_ span: NSRange) -> Bool
    func write(_ value: String) -> Bool
    func sendFinal(_ value: String) -> Bool
}

final class LiveDraft {
    private var previous = [String]()
    private var confirmed = ""
    private var expected: NSRange?
    private var revisable: Bool?
    private(set) var transcript = ""
    private(set) var failure: String?

    init(initial: NSRange?) { expected = initial }

    func receive(_ text: String, final: Bool, in field: DraftField) {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let count = final ? words.count : zip(previous, words).prefix(while: ==).count
        previous = final ? [] : words
        let phrase = words.prefix(count).joined(separator:" ")
        let target = (transcript.isEmpty || phrase.isEmpty ? "" : " ") + phrase

        // Final recognition continues even if the destination stopped accepting input.
        defer {
            if final {
                transcript += target
                confirmed = ""
            }
        }
        guard failure == nil else { return }
        // Never shrink a draft just because two unfinished hypotheses disagree.
        if !final && (count == 0 || target.utf16.count <= confirmed.utf16.count) { return }
        if target.isEmpty && confirmed.isEmpty { return }
        if let issue = field.problem() { failure = issue; return }
        let current = field.range
        guard (expected == nil || current == expected), (current?.length ?? 0) == 0 else {
            failure = "Курсор сместился · текст в меню"
            return
        }
        if revisable == nil { revisable = current != nil && field.canRevise }
        if revisable == true, let caret = current {
            guard revise(target, at:caret, in:field) else {
                failure = "Проверьте ввод · текст в меню"
                return
            }
        } else if final {
            // No range editing here. Never replay a possibly accepted write.
            guard field.sendFinal(target) else {
                failure = "Ввод остановлен · текст в меню"
                return
            }
            expected = current.map { NSRange(location:$0.location + target.utf16.count, length:0) }
        }
    }

    private func revise(_ target: String, at caret: NSRange, in field: DraftField) -> Bool {
        let size = confirmed.utf16.count
        guard caret.location >= size else { return false }
        let owned = NSRange(location: caret.location - size, length: size)
        func matches(_ text: String, _ range: NSRange) -> Bool {
            range.length == 0 || field.read(range)?.utf16.elementsEqual(text.utf16) == true
        }
        guard matches(confirmed, owned) else { return false }
        if target.utf16.elementsEqual(confirmed.utf16) { return true }

        // Append when possible. A correction can select only this segment's
        // verified characters, never the surrounding document or earlier phrases.
        let append = target.utf16.starts(with: confirmed.utf16)
        let edit = append ? caret : owned
        let replacement = append ? String(decoding: target.utf16.dropFirst(size), as: UTF16.self) : target
        if !append {
            guard field.problem() == nil, field.range == caret, field.select(owned) else { return false }
        }
        guard field.problem() == nil, field.range == edit, matches(confirmed, owned),
              field.range == edit, field.write(replacement) else {
            // Undo only our selection on a rejected write, never undo the text.
            if !append, field.problem() == nil, field.range == owned, matches(confirmed, owned) {
                _ = field.select(caret)
            }
            return false
        }

        let updated = NSRange(location:owned.location, length:target.utf16.count)
        let end = NSRange(location:NSMaxRange(updated), length:0)
        guard field.problem() == nil, matches(target, updated) else { return false }
        let inserted = NSRange(location:edit.location, length:replacement.utf16.count)
        if inserted.length > 0, field.range == inserted, !field.select(end) { return false }
        guard field.range == end else { return false }
        expected = end
        confirmed = target
        return true
    }
}
