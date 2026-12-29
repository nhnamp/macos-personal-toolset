import Testing
import AppKit
@testable import Launchers

struct LauncherTests {
    @Test func testSearch() {
        let app = Application(id: URL(filePath: "/Applications/Code.app"), name: "Visual Studio Code")
        #expect(app.rank("vsc") == 3)
        #expect(app.rank("visual") == 1)
        #expect(app.rank("vcx") == nil)
    }

    @Test func testArchive() throws {
        let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let archive = Archive(directory: dir)
        let now = Date(timeIntervalSince1970: 1800000000)
        for i in 0...100 {
            try archive.save(Data(String(i).utf8), format: "txt", now: now.addingTimeInterval(Double(i)))
        }
        let saved = try archive.entries(now: now)
        #expect(saved.count == 100)
        #expect(saved.last?.title == "1")
        try archive.save(Data("1".utf8), format: "txt", now: now.addingTimeInterval(101))
        let reopened = Archive(directory: dir)
        let clips = try reopened.entries(now: now.addingTimeInterval(100 + 7 * 86400))
        #expect(clips.map(\.title) == ["1"])
        #expect(try reopened.entries(clear: true).isEmpty)
        #expect(try reopened.entries().isEmpty)
    }

    @Test func testPrivatePasteboard() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("Hello", forType: .string)
        #expect(History.capture(board)?.0 == Data("Hello".utf8))
        board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        #expect(History.capture(board) == nil)
        board.clearContents()
        board.setData(Data([1]), forType: .png)
        #expect(History.capture(board)?.1 == "png")
        board.setString("file:///tmp/test", forType: .fileURL)
        #expect(History.capture(board) == nil)
    }
}
