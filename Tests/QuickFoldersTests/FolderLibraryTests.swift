import Foundation
import XCTest
@testable import QuickFolders

final class FolderLibraryTests: XCTestCase {
    func testOldLibraryAndRanking() throws {
        let domain = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let json = #"{"groups":[],"folders":[{"id":"00000000-0000-4000-8000-000000000001","name":"Đề thi","path":"/demo"}],"order":"Manual"}"#
        defaults.set(Data(json.utf8), forKey: "QuickFolders.library")
        let library = FolderLibrary(defaults: defaults)
        var first = try XCTUnwrap(library.contents.folders.first)
        XCTAssertNil(first.pinned)
        let group = FolderGroup(name: "Tài liệu")
        library.save(group)
        first.groupID = group.id
        first.pinned = true
        library.save(first)
        let exact = SavedFolder(name: "Đề", path: "/example")
        library.save(exact)
        let search = FolderSearch(FolderLibrary(defaults: defaults))
        XCTAssertEqual(search.items.first?.shortcut, 1)
        XCTAssertEqual(search.matches("tai lieu de thi").map(\.id), [first.id])
        XCTAssertEqual(search.matches("de").map(\.id), [exact.id, first.id])
        XCTAssertEqual(search.matches("example").map(\.id), [exact.id])
        XCTAssertEqual(search.matches("unknown").count, 0)
        XCTAssertEqual(library.move(exact.id, to: first.id), true)
        XCTAssertEqual(library.contents.folders.first?.groupID, group.id)
        library.delete(group)
        XCTAssertEqual(library.contents.folders.compactMap(\.groupID).count, 0)
    }

    func testBulkAddAndDeduplication() throws {
        let domain = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let library = FolderLibrary(defaults: defaults)
        let file = URL(fileURLWithPath: #filePath)
        let dir = file.deletingLastPathComponent()
        library.add([dir, dir, file, dir.deletingLastPathComponent()], to: nil)
        XCTAssertEqual(library.contents.folders.count, 2)
        XCTAssertEqual(library.contents.folders.first?.resolve().resolvingSymlinksInPath().path, dir.resolvingSymlinksInPath().path)
    }
}
