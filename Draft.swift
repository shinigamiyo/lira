import Foundation

// All offsets refer to UTF-16 code units, as in macOS accessibility ranges.
protocol DraftField: AnyObject {
    var range: NSRange? { get }
    var characterCount: Int? { get }
    var prefersKeyboard: Bool { get }
    var temporarilyUnavailable: Bool { get }
    var canRevise: Bool { get }
    var canRead: Bool { get }
    func problem() -> String?
    func read(_ span: NSRange) -> String?
    func select(_ span: NSRange) -> Bool
    func write(_ value: String) -> Bool
    func sendFinal(_ value: String) -> Bool
    var canPaste: Bool { get }
    func beginPaste(_ text: String, valid: () -> Bool) -> (() -> Void)?
}

extension DraftField {
    var prefersKeyboard: Bool { false }
    var temporarilyUnavailable: Bool { false }
    var canPaste: Bool { false }
    func beginPaste(_ text: String, valid: () -> Bool) -> (() -> Void)? { nil }
    var canRead: Bool { true }
}

private struct Phrase {
    let target: String
    let final: Bool
}

// Owned by recognition. The record never depends on which updates a slow editor accepts.
private struct Transcript {
    private var previous: [Substring] = []
    private(set) var text = ""

    mutating func observe(_ raw: String, final: Bool) -> Phrase {
        let words = raw.split(whereSeparator: { $0.isWhitespace })
        let n = final ? words.count : zip(previous, words).prefix(while: ==).count
        previous = final ? [] : words
        let prefix = words.prefix(n).joined(separator:" ")
        let target = (text.isEmpty || prefix.isEmpty ? "" : " ") + prefix
        if final { text += target }
        return Phrase(target:target, final:final)
    }
}

struct DeliveryStatus: Equatable {
    var failure: String?
    var unverified = false
    var finalOnly = false
    var remainderOffset: Int?

    func remainder(in text: String) -> String? {
        guard !unverified, let offset = remainderOffset, offset > 0, offset < text.utf16.count,
              let start = String.Index(text.utf16.index(text.utf16.startIndex, offsetBy:offset), within:text)
        else { return nil }
        return String(text[start...])
    }
}

// One owner per editor. The app always calls this on its private, serial typing queue.
// The synchronous interface also lets tests use an isolated AppKit buffer on the main thread.
final class LiveDraft {
    private var expected: NSRange?
    private var confirmed = ""
    private var witness = "" // A short tail of *our own* previous finished text only.
    private var completedLength = 0
    private enum Route { case direct, keyboard, paste }
    private var route: Route?
    // Compare a small neighbourhood, never the entire document. Nothing is persisted.
    private struct Anchor: Equatable {
        let count: Int
        let span: NSRange
        let text: String
        init?(_ field: DraftField, _ caret: NSRange) {
            guard let n = field.characterCount, caret.location <= n, caret.length == 0 else { return nil }
            count = n
            let start = max(0,caret.location - 16)
            span = NSRange(location:start,length:min(n,caret.location + 16) - start)
            guard let sample = n == 0 ? "" : field.read(span), sample.utf16.count == span.length else { return nil }
            text = sample
        }
        static func == (lhs:Anchor,rhs:Anchor) -> Bool {
            lhs.count == rhs.count && lhs.span == rhs.span && lhs.text.utf16.elementsEqual(rhs.text.utf16)
        }
    }
    private var fallback: Anchor?
    private var record = Transcript()
    private(set) var status = DeliveryStatus()
    private var missingPrefix: String?
    private let wait: (TimeInterval) -> Void
    private let delays = [0.0, 0.02, 0.04, 0.08, 0.16, 0.30]
    // A reply may be late even when the editor already owns our write.
    private var receiptDelays: [TimeInterval] { delays + [0.45,0.75] }
    var failure: String? { status.failure }
    var transcript: String { record.text }

    init(initial: NSRange?, wait: @escaping (TimeInterval) -> Void = Thread.sleep(forTimeInterval:)) {
        expected = initial
        self.wait = wait
    }

    func receive(_ text: String, final: Bool, in field: DraftField) {
        apply(record.observe(text, final:final), in:field)
    }

    fileprivate func apply(_ phrase: Phrase, in field: DraftField) {
        let target = phrase.target
        if failure != nil {
            if phrase.final, let prefix = missingPrefix {
                if target.utf16.starts(with:prefix.utf16) {
                    status.remainderOffset = completedLength + prefix.utf16.count
                }
                missingPrefix = nil
            }
            return
        }
        if !phrase.final && target.utf16.count <= confirmed.utf16.count { return }
        if target.isEmpty && confirmed.isEmpty { return }
        guard available(field) else { return }
        let current = caret(in:field)
        guard (expected == nil || current == expected), (current?.length ?? 0) == 0 else {
            status.failure = "Курсор сместился · текст в меню"
            return
        }
        if route == nil {
            let keyboard = field.prefersKeyboard && current != nil && field.canRead
            route = !keyboard && current != nil && field.canRevise ? .direct : .keyboard
            status.finalOnly = route == .keyboard && !keyboard
        }
        if status.finalOnly && !phrase.final { return }
        guard status.failure == nil else { return }
        if let position = current, field.canRead {
            let baseline = Anchor(field,position)
            if let fallback, baseline != fallback {
                status.failure = "Поле изменилось · текст в меню"
                return
            }
            var result: Receipt = .uncertain
            while let mode = route {
                let extending = target.utf16.starts(with:confirmed.utf16)
                // Never use keystrokes to erase or replace earlier words.
                if !extending && !field.canRevise {
                    if !phrase.final { return }
                    status.failure = "Не удалось уточнить слова · текст в меню"
                    return
                }
                result = reconcile(target, at:position, live:mode == .direct || !extending, field:field)
                guard result == .unchanged, extending, let baseline,
                      field.range == position, Anchor(field,position) == baseline,
                      available(field) else { break }
                switch mode {
                case .direct:
                    route = .keyboard
                case .keyboard where field.canPaste:
                    route = .paste
                default: break
                }
                if route == mode { break }
                expected = position
                fallback = baseline
                status.finalOnly = route == .paste || confirmed.isEmpty
                if status.finalOnly && !phrase.final { return }
            }
            fallback = nil
            guard result == .applied else {
                if status.failure == nil { status.failure = "Проверьте ввод · текст в меню" }
                if result == .unchanged {
                    if phrase.final {
                        if target.utf16.starts(with:confirmed.utf16) {
                            status.remainderOffset = completedLength + confirmed.utf16.count
                        }
                    } else { missingPrefix = confirmed }
                }
                return
            }
        } else {
            guard confirmed.isEmpty, fallback == nil, route != .paste else {
                status.failure = "Проверьте ввод · текст в меню"
                return
            }
            // Some editors offer keyboard entry only. Never replay a sent fragment.
            guard route == .keyboard && phrase.final, field.sendFinal(target) else {
                status.failure = "Ввод остановлен · текст в меню"
                return
            }
            status.unverified = true
            expected = current.map { NSRange(location:$0.location + target.utf16.count,length:0) }
        }
        if phrase.final {
            witness = String((witness + target).suffix(32))
            completedLength += target.utf16.count
            confirmed = ""
        }
    }

    private func available(_ field: DraftField) -> Bool {
        for delay in delays.dropFirst() {
            if !field.temporarilyUnavailable { break }
            wait(delay)
        }
        if let issue = field.problem() { status.failure = issue; return false }
        return true
    }

    // Only missing information can be transient. A real movement isn't an invitation to follow it.
    private func caret(in field: DraftField) -> NSRange? {
        for delay in delays {
            if delay > 0 { wait(delay); if !available(field) { break } }
            if let range = field.range { return range }
            if expected == nil { break }
        }
        return nil
    }

    private func matches(_ text: String, from start: Int, in field: DraftField) -> Bool {
        guard start >= 0 else { return false }
        return text.isEmpty || field.read(NSRange(location:start,length:text.utf16.count))?.utf16.elementsEqual(text.utf16) == true
    }

    private enum Receipt: Equatable { case applied, unchanged, uncertain }
    private func reconcile(_ target: String, at caret: NSRange, live: Bool, field: DraftField,
                           allowSuffix: Bool = true) -> Receipt {
        let size = confirmed.utf16.count
        let start = caret.location - size
        let anchor = start - witness.utf16.count
        let owned = NSRange(location:start,length:size)
        guard anchor >= 0 else { return .uncertain }
        let previous = witness + confirmed
        func same(_ range: NSRange) -> Bool {
            field.range == range && matches(previous, from:anchor, in:field) && field.range == range
        }
        var ready = false
        for delay in delays {
            if delay > 0 { wait(delay) }
            guard available(field) else { return .uncertain }
            if same(caret) { ready = true; break }
            if let actual = field.range, actual != caret { return .uncertain }
        }
        guard ready else { return .uncertain }
        if target.utf16.elementsEqual(confirmed.utf16) { return .applied }

        let append = target.utf16.starts(with:confirmed.utf16)
        let edit = append ? caret : owned
        let replacement = append ? String(decoding:target.utf16.dropFirst(size),as:UTF16.self) : target
        let count = field.characterCount
        if let fallback, Anchor(field,caret) != fallback { return .uncertain }
        // Some contenteditable fields expose a solitary line break until the first edit.
        let emptyLine = count == 1 && edit.location == 0 && edit.length == 0 &&
            field.read(NSRange(location:0,length:1)) == "\n"
        if !append {
            // A selection setter can time out after taking effect, too.
            guard live, available(field), field.range == caret else { return .uncertain }
            _ = field.select(owned)
            for delay in delays {
                if delay > 0 { wait(delay) }
                guard available(field) else { return .uncertain }
                let actual = field.range
                if actual == owned { break }
                if let actual, actual != caret { return .uncertain }
            }
        }
        guard available(field), same(edit), count == nil || field.characterCount == count, available(field), field.range == edit else {
            if !append && available(field) && same(owned) { _ = field.select(caret) }
            return .uncertain
        }

        // Even a reported failure can have changed the field. Read back before deciding.
        var restore: (() -> Void)?
        defer { restore?() }
        if live {
            _ = field.write(replacement)
        } else if route == .paste {
            guard append, field.canPaste, let before = Anchor(field,edit),
                  fallback == nil || fallback == before else { return .uncertain }
            restore = field.beginPaste(replacement) {
                available(field) && same(edit) && Anchor(field,edit) == before && available(field)
            }
            guard restore != nil else { return .uncertain }
        } else {
            guard fallback == nil || Anchor(field,edit) == fallback else { return .uncertain }
            _ = field.sendFinal(replacement)
        }
        fallback = nil
        let end = NSRange(location:start + target.utf16.count,length:0)
        let inserted = NSRange(location:edit.location,length:replacement.utf16.count)
        let desired = witness + target
        let expectedCount = count.map { $0 - edit.length + replacement.utf16.count }
        var partial: String?
        var stable = 0
        for delay in receiptDelays {
            if delay > 0 { wait(delay) }
            guard available(field) else { return .uncertain }
            let now = field.range
            let length = field.characterCount
            let countOK = expectedCount == nil || length == expectedCount ||
                (emptyLine && length == target.utf16.count && now == end)
            if countOK, !(target.isEmpty && count == nil), matches(desired, from:anchor, in:field) {
                if inserted.length > 0, now == inserted, field.range == inserted, available(field) {
                    _ = field.select(end)
                }
                if field.range == end {
                    expected = end
                    confirmed = target
                    return .applied
                }
            }

            // Require a stable prefix and independently matching length and caret advance.
            // A cursor alone cannot distinguish delayed updates from an unrelated edit.
            var candidate: String?
            if route != .paste, allowSuffix, let count, let length, let now, now.length == 0 {
                let added = length - count + edit.length
                if added > 0, added < replacement.utf16.count, now.location == edit.location + added,
                   let edge = String.Index(replacement.utf16.index(replacement.utf16.startIndex,offsetBy:added),within:replacement) {
                    let prefix = (append ? confirmed : "") + replacement[..<edge]
                    if (append || !prefix.utf16.elementsEqual(confirmed.utf16)),
                       matches(witness + prefix, from:anchor, in:field) { candidate = String(prefix) }
                }
            }
            stable = candidate != nil && candidate == partial ? stable + 1 : 1
            partial = candidate
        }
        guard available(field) else { return .uncertain }
        if let prefix = partial, stable >= 2, let count,
           field.characterCount == count + prefix.utf16.count - size {
            let boundary = NSRange(location:start + prefix.utf16.count,length:0)
            guard field.range == boundary, matches(witness + prefix, from:anchor, in:field) else { return .uncertain }
            expected = boundary
            confirmed = prefix
            return reconcile(target, at:boundary, live:live, field:field, allowSuffix:false)
        }
        if let count, field.characterCount == count, same(edit) {
            if !append && available(field) { _ = field.select(caret) }
            return .unchanged
        }
        return .uncertain
    }
}

// Main-thread input. Recognition owns the transcript, the worker owns the editor.
// Only obsolete previews are skipped. A final segment is never superseded.
enum FinishMode { case insert, save }

struct DictationKey {
    private var held: (id:UInt32, start:TimeInterval)?
    mutating func press(_ id:UInt32, at time:TimeInterval) -> Bool {
        guard held == nil else { return false }
        held = (id,time)
        return true
    }
    mutating func release(_ id:UInt32, at time:TimeInterval) -> Bool {
        guard let key = held, key.id == id else {return false}
        held = nil
        return time-key.start >= 0.35
    }
}
final class DraftSession {
    private let queue = DispatchQueue(label:"Lira.editor",qos:.userInitiated)
    private let writer: LiveDraft
    private let lock = NSLock()
    private var revision = 0
    private var writingSince: TimeInterval?
    var pending: Bool {
        lock.withLock {
            guard let since = writingSince else { return false }
            return ProcessInfo.processInfo.systemUptime - since > 0.4
        }
    }
    private var cancelled = false
    private var record = Transcript()
    let afterStop: Bool
    private let initial: NSRange?
    private var finished: DeliveryStatus?
    private(set) var preview = ""
    private let field: DraftField
    private let notify: (DeliveryStatus) -> Void
    var transcript: String { record.text }

    init(field: DraftField, initial:NSRange?, afterStop:Bool = false, notify: @escaping (DeliveryStatus) -> Void) {
        self.initial = initial
        self.afterStop = afterStop
        self.field = field
        self.writer = LiveDraft(initial:initial)
        self.notify = notify
    }

    func receive(_ text:String, final:Bool) {
        let phrase = record.observe(text, final:final)
        if afterStop {
            let tail = String(record.text.suffix(240))
            preview = String((final ? tail : tail + " " + text).suffix(240))
                .trimmingCharacters(in:.whitespacesAndNewlines)
            return
        }
        let id = lock.withLock { revision += 1; return revision }
        queue.async { [self] in
            guard lock.withLock({ !cancelled && (phrase.final || revision == id) }) else { return }
            lock.withLock { writingSince = ProcessInfo.processInfo.systemUptime }
            defer { lock.withLock { writingSince = nil } }
            let previous = writer.status
            writer.apply(phrase, in:field)
            let current = writer.status
            if current != previous {
                DispatchQueue.main.async { [self] in
                    if lock.withLock({ !cancelled }) { notify(current) }
                }
            }
        }
    }

    func cancel() { lock.withLock { cancelled = true } }
    // Called only on the editor queue, after the last audio segment has settled.
    private func insertOnce(_ text:String, mode:FinishMode) -> DeliveryStatus {
        if let finished { return finished }
        let result:DeliveryStatus
        switch mode {
        case .save: result = DeliveryStatus()
        case .insert: result = deliver(text)
        }
        finished = result
        return result
    }

    private func deliver(_ text:String) -> DeliveryStatus {
        guard !text.isEmpty, !lock.withLock({ cancelled }) else { return DeliveryStatus() }
        if let issue = field.problem() { return DeliveryStatus(failure:issue) }
        let start = field.range
        guard start == initial, (start?.length ?? 0) == 0 else {
            return DeliveryStatus(failure:"Курсор сместился · текст в меню")
        }
        func valid() -> Bool {
            !lock.withLock({ cancelled }) && field.problem() == nil && field.range == start
        }
        let size = text.utf16.count
        if field.canPaste, let restore = field.beginPaste(text,valid:valid) {
            // Posting Cmd-V is asynchronous. Never replay a possibly accepted paste.
            defer { restore() }
            for delay in [0.12,0.12,0.20,0.32,0.44] {
                Thread.sleep(forTimeInterval:delay)
                guard field.problem() == nil else { break }
                if let start, field.range == NSRange(location:start.location+size,length:0),
                   field.canRead, field.read(NSRange(location:start.location,length:size))?.utf16.elementsEqual(text.utf16) == true {
                    return DeliveryStatus()
                }
            }
            return DeliveryStatus(unverified:true)
        }
        // No paste event was posted. Respect disabled or non-restorable clipboards.
        guard valid(), field.sendFinal(text) else {
            return DeliveryStatus(failure:"Проверьте ввод · текст в меню")
        }
        return DeliveryStatus(unverified:true)
    }

    func drain(mode:FinishMode = .insert, _ completion:@escaping (DeliveryStatus) -> Void) {
        let fullText = record.text
        queue.async { [self] in
            let value = afterStop ? insertOnce(fullText,mode:mode) : writer.status
            DispatchQueue.main.async { completion(value) }
        }
    }
}
