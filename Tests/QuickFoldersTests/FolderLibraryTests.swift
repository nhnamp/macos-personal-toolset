import Foundation
import Testing
@testable import QuickFolders

struct FolderLibraryTests {
    @Test func testOldLibraryAndRanking() throws {
        let domain = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let json = #"{"groups":[],"folders":[{"id":"00000000-0000-4000-8000-000000000001","name":"Đề thi","path":"/demo"}],"order":"Manual"}"#
        defaults.set(Data(json.utf8), forKey: "QuickFolders.library")
        let library = FolderLibrary(defaults: defaults)
        var first = try #require(library.contents.folders.first)
        #expect(first.pinned == nil)
        let group = FolderGroup(name: "Tài liệu")
        library.save(group)
        first.groupID = group.id
        first.pinned = true
        library.save(first)
        let exact = SavedFolder(name: "Đề", path: "/example")
        library.save(exact)
        let search = FolderSearch(FolderLibrary(defaults: defaults))
        #expect(search.items.first?.shortcut == 1)
        #expect(search.matches("tai lieu de thi").map(\.id) == [first.id])
        #expect(search.matches("de").map(\.id) == [exact.id, first.id])
        #expect(search.matches("example").map(\.id) == [exact.id])
        #expect(search.matches("unknown").count == 0)
        #expect(library.move(exact.id, to: first.id))
        #expect(library.contents.folders.first?.groupID == group.id)
        library.delete(group)
        #expect(library.contents.folders.compactMap(\.groupID).count == 0)
    }

    @Test func testBulkAddAndDeduplication() throws {
        let domain = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let library = FolderLibrary(defaults: defaults)
        let file = URL(fileURLWithPath: #filePath)
        let dir = file.deletingLastPathComponent()
        library.add([dir, dir, file, dir.deletingLastPathComponent()], to: nil)
        #expect(library.contents.folders.count == 2)
        #expect(library.contents.folders.first?.resolve().resolvingSymlinksInPath().path == dir.resolvingSymlinksInPath().path)
    }
}
