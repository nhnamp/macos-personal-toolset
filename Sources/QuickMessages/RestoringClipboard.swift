import AppKit

/// Used on the main thread. A second paste inside the restore delay must
/// preserve the original items, not the first temporary message.
final class RestoringClipboard {
    private let board: NSPasteboard
    private var pending: (change: Int, items: [NSPasteboardItem])?

    init(_ board: NSPasteboard) { self.board = board }

    func copy(_ text: String) -> Bool {
        pending = nil
        board.clearContents()
        return board.setString(text, forType: .string)
    }

    func paste(_ text: String, canPaste: () -> Bool = { true }, send: () -> Bool) -> Bool {
        let change = board.changeCount
        guard let items = snapshot(change), canPaste(), board.changeCount == change else { return false }
        board.clearContents()
        let written = board.setString(text, forType: .string)
        board.setData(Data(), forType: NSPasteboard.PasteboardType("Toolset.temporary"))
        let token = board.changeCount
        pending = (token, items)
        guard written, board.changeCount == token, send() else {
            restore(token)
            return false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.restore(token) }
        return true
    }

    func restore(_ token: Int) {
        guard let pending, pending.change == token else { return }
        self.pending = nil
        guard board.changeCount == token else { return }
        board.clearContents()
        if !pending.items.isEmpty { board.writeObjects(pending.items) }
    }

    private func snapshot(_ change: Int) -> [NSPasteboardItem]? {
        if let pending, pending.change == change { return pending.items }
        guard let items = board.pasteboardItems else { return board.types?.isEmpty == false ? nil : [] }
        var copies: [NSPasteboardItem] = []
        for item in items {
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), copy.setData(data, forType: type) else { return nil }
            }
            copies.append(copy)
        }
        return copies
    }
}
