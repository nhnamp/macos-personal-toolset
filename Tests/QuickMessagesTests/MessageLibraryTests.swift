import Foundation
import Testing
@testable import QuickMessages

struct MessageLibraryTests {
    @Test func testLibrary() throws {
        let domain = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let library = MessageLibrary(defaults: defaults)
        let first = Message(name: "Đề thi", content: "  First\nSecond\n")
        let second = Message(name: "Review", keywords: "đề thi", content: "Body", pinned: true)
        library.save(second)
        library.save(first)
        #expect(library.matches("DE THI") == [first, second])
        #expect(library.matches("review thi") == [second])
        #expect(library.matches("second") == [first])
        #expect(library.matches("") == [second, first])
        #expect(library.pins == [second])
        let backup = try library.export()
        library.remove(first)
        try library.merge(backup)
        #expect(MessageLibrary(defaults: defaults).items == [second, first])
        let invalid = try JSONEncoder().encode([first, first])
        #expect(throws: CocoaError.self) { try library.merge(invalid) }
        #expect(library.items == [second, first])
        library.move(first, by: -1)
        #expect(library.items == [first, second])
        library.save(first.duplicate())
        #expect(library.items.count == 3)
        #expect(library.items.last?.content == first.content)
    }
}
