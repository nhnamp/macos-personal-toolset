import AppKit
import Testing
@testable import QuickMessages

@MainActor
struct InsertionTests {
    @Test func directInsertDoesNotInvokeClipboard() {
        var calls = 0
        func fallback() -> Bool { calls += 1; return true }
        #expect(PasteDestination.deliverInsert(.success, fallback: fallback))
        for error in [AXError.cannotComplete, .invalidUIElement, .apiDisabled, .failure] {
            #expect(!PasteDestination.deliverInsert(error, fallback: fallback))
        }
        #expect(calls == 0)
        #expect(PasteDestination.deliverInsert(.attributeUnsupported, fallback: fallback))
        #expect(calls == 1)
    }

    @Test func fallbackRestoresFormatsAndHandlesRepeatedInserts() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let clipboard = RestoringClipboard(board)
        let item = NSPasteboardItem()
        item.setString("Original", forType: .string)
        item.setString("<b>Original</b>", forType: .html)
        try #require(board.writeObjects([item]))
        let prompt = "Đề thử\n第二行"
        try #require(clipboard.paste(prompt) { board.string(forType: .string) == prompt })
        let first = board.changeCount
        try #require(clipboard.paste("Second") { true })
        clipboard.restore(first)
        #expect(board.string(forType: .string) == "Second")
        clipboard.restore(board.changeCount)
        #expect(board.string(forType: .string) == "Original")
        #expect(board.string(forType: .html) == "<b>Original</b>")
    }

    @Test func focusLossLeavesBoardUntouchedAndTimerRestoresEmptyBoard() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        let clipboard = RestoringClipboard(board)
        let before = board.changeCount
        let sent = clipboard.paste("Cancelled", canPaste: { false }) {
            Issue.record("Paste sent after focus changed")
            return true
        }
        #expect(!sent)
        #expect(board.changeCount == before)
        try #require(clipboard.paste("Temporary") { true })
        try await Task.sleep(for: .seconds(1.1))
        #expect(board.string(forType: .string) == nil)
    }

    @Test func explicitCopyAndExternalChangesWin() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let clipboard = RestoringClipboard(board)
        try #require(clipboard.paste("Temporary") { true })
        let token = board.changeCount
        try #require(clipboard.copy("Explicit"))
        clipboard.restore(token)
        #expect(board.string(forType: .string) == "Explicit")
        try #require(clipboard.paste("Temporary") { true })
        let second = board.changeCount
        board.clearContents()
        board.setString("External", forType: .string)
        clipboard.restore(second)
        #expect(board.string(forType: .string) == "External")
        #expect(!clipboard.paste("Cancelled") { false })
        #expect(board.string(forType: .string) == "External")
    }
}
