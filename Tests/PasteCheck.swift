import AppKit

@main enum PasteCheck {
    static func main() {
        let b = NSPasteboard.withUniqueName()
        defer { b.releaseGlobally() }
        b.clearContents()
        guard let empty = PasteLease("Лира",on:b) else { print("empty failed"); exit(1) }
        empty.finish()
        precondition(b.pasteboardItems?.isEmpty == true)
        let item = NSPasteboardItem()
        item.setString("Исходный",forType:.string)
        item.setString("<b>Исходный</b>",forType:.html)
        let metadata = ["org.chromium.internal.source-rfh-token","org.chromium.source-url"].map { NSPasteboard.PasteboardType($0) }
        for type in metadata { item.setData(Data([0,1,2]),forType:type) }
        precondition(b.writeObjects([item]))
        let lease = PasteLease("Временный",on:b)!
        precondition(lease.active && b.string(forType:.string) == "Временный")
        lease.finish()
        precondition(b.string(forType:.string) == "Исходный" && b.string(forType:.html) == "<b>Исходный</b>")
        for type in metadata { precondition(b.data(forType:type) == Data([0,1,2])) }
        let other = PasteLease("Фраза",on:b)!
        b.clearContents()
        b.setString("Новая копия",forType:.string)
        other.finish()
        precondition(b.string(forType:.string) == "Новая копия")
        b.clearContents()
        b.setString("test",forType:.init("org.nspasteboard.ConcealedType"))
        let before = b.changeCount
        precondition(PasteLease("Пропустить",on:b) == nil && b.changeCount == before)
        print("Isolated clipboard checks passed")
    }
}
