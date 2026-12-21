import AppKit

// One short-lived transaction on the editor queue. Never persist clipboard contents.
final class PasteLease {
    private static let marker = NSPasteboard.PasteboardType("io.github.shinigamiyo.Lira.temporary")
    private static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let allowed: Set<NSPasteboard.PasteboardType> = [
        .init("org.chromium.internal.source-rfh-token"), .init("org.chromium.source-url"),
        .string, .html, .rtf, .init("public.url"), .png, .tiff,
        .init("Apple PNG pasteboard type"), .init("NeXT TIFF v4.0 pasteboard type"),
        .init("NSStringPboardType"), .init("Apple HTML pasteboard type"), .init("NeXT Rich Text Format v1.0 pasteboard type"),
        .init("public.utf16-plain-text"), .init("public.utf16-external-plain-text")
    ]
    private let board: NSPasteboard
    private let token = UUID().uuidString
    private var owned: Int?
    private var saved = [NSPasteboardItem]()

    init?(_ text: String, on board: NSPasteboard) {
        self.board = board
        let version = board.changeCount
        guard !text.isEmpty, text.rangeOfCharacter(from:.controlCharacters) == nil,
              let items = board.pasteboardItems, items.count <= 8 else { return nil }
        var budget = 4 * 1024 * 1024
        for item in items {
            // Reject concealed, promised, file and unknown data before requesting bytes.
            guard !item.types.isEmpty, Set(item.types).isSubset(of:Self.allowed) else { return nil }
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType:type), data.count <= budget,
                      copy.setData(data,forType:type) else { return nil }
                budget -= data.count
            }
            saved.append(copy)
        }
        let item = NSPasteboardItem()
        guard item.setString(token,forType:Self.marker), item.setData(Data(),forType:Self.transient),
              item.setString(text,forType:.string), board.changeCount == version else { return nil }
        let cleared = board.prepareForNewContents(with:.currentHostOnly)
        guard board.changeCount == cleared else { return nil }
        guard board.writeObjects([item]) else {
            if board.changeCount == cleared { restoreItems() }
            return nil
        }
        owned = board.changeCount
        guard active, board.string(forType:.string) == text else { finish(); return nil }
    }

    var active: Bool {
        guard let owned, board.changeCount == owned else { return false }
        return board.string(forType:Self.marker) == token && board.changeCount == owned
    }

    private func restoreItems() {
        let version = board.prepareForNewContents(with:.currentHostOnly)
        if !saved.isEmpty && board.changeCount == version { _ = board.writeObjects(saved) }
    }

    func finish() {
        if active { restoreItems() }
        owned = nil
        saved.removeAll()
    }
    deinit { finish() }
}
