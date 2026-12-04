import Foundation
import SwiftUI

struct FolderGroup: Identifiable, Codable {
    var id = UUID()
    var name: String
}

struct SavedFolder: Identifiable, Codable {
    var id = UUID()
    var name: String
    var path: String
    var bookmark: Data?
    var groupID: UUID?

    mutating func setLocation(_ url: URL) {
        path = url.path
        bookmark = try? url.bookmarkData(options: .minimalBookmark)
    }

    func resolve() -> URL {
        if let bookmark {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                                  relativeTo: nil, bookmarkDataIsStale: &stale) {
                return url
            }
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}

enum FolderOrder: String, CaseIterable, Codable, Identifiable {
    case manual = "Manual"
    case name = "Name (A–Z)"

    var id: Self { self }
}

final class FolderLibrary: ObservableObject {
    struct Contents: Codable {
        var groups: [FolderGroup] = []
        var folders: [SavedFolder] = []
        var order: FolderOrder = .manual
    }

    private let defaults: UserDefaults
    private static let key = "QuickFolders.library"

    @Published var contents: Contents {
        didSet {
            if let data = try? JSONEncoder().encode(contents) {
                defaults.set(data, forKey: Self.key)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        contents = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Contents.self, from: $0) } ?? Contents()
    }

    var groupIDs: [UUID?] { [nil] + contents.groups.map { Optional($0.id) } }

    func groupName(_ id: UUID?) -> String {
        contents.groups.first(where: { $0.id == id })?.name ?? "Ungrouped"
    }

    func folders(in groupID: UUID?) -> [SavedFolder] {
        let folders = contents.folders.filter { $0.groupID == groupID }
        guard contents.order == .name else { return folders }
        return folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func save(_ folder: SavedFolder) {
        if let index = contents.folders.firstIndex(where: { $0.id == folder.id }) {
            contents.folders[index] = folder
        } else {
            contents.folders.append(folder)
        }
    }

    func save(_ group: FolderGroup) {
        if let index = contents.groups.firstIndex(where: { $0.id == group.id }) {
            contents.groups[index] = group
        } else {
            contents.groups.append(group)
        }
    }

    func delete(_ group: FolderGroup) {
        var updated = contents
        updated.groups.removeAll { $0.id == group.id }
        for index in updated.folders.indices where updated.folders[index].groupID == group.id {
            updated.folders[index].groupID = nil
        }
        contents = updated
    }

    @discardableResult
    func move(_ sourceID: UUID, to targetID: UUID) -> Bool {
        guard contents.order == .manual, sourceID != targetID,
              let source = contents.folders.firstIndex(where: { $0.id == sourceID }),
              let target = contents.folders.firstIndex(where: { $0.id == targetID }),
              contents.folders[source].groupID == contents.folders[target].groupID else { return false }
        var folders = contents.folders
        let moved = folders.remove(at: source)
        folders.insert(moved, at: target)
        contents.folders = folders
        return true
    }

    func move(_ folder: SavedFolder, by offset: Int) {
        let siblings = folders(in: folder.groupID)
        guard let index = siblings.firstIndex(where: { $0.id == folder.id }),
              siblings.indices.contains(index + offset) else { return }
        move(folder.id, to: siblings[index + offset].id)
    }
}
