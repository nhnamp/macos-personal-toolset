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
    var pinned: Bool? // Absent in libraries saved before pinning.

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

    var ordered: [SavedFolder] {
        let folders = contents.folders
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
        guard sourceID != targetID,
              let source = contents.folders.firstIndex(where: { $0.id == sourceID }),
              let target = contents.folders.firstIndex(where: { $0.id == targetID }),
              contents.order == .manual || contents.folders[source].groupID != contents.folders[target].groupID else { return false }
        var folders = contents.folders
        var moved = folders.remove(at: source)
        moved.groupID = contents.folders[target].groupID
        folders.insert(moved, at: target)
        contents.folders = folders
        return true
    }

    func move(_ folder: SavedFolder, by offset: Int) {
        let siblings = contents.folders.filter { $0.groupID == folder.groupID }
        guard let index = siblings.firstIndex(where: { $0.id == folder.id }),
              siblings.indices.contains(index + offset) else { return }
        move(folder.id, to: siblings[index + offset].id)
    }

    func add(_ urls: [URL], to group: UUID?) {
        var updated = contents
        var paths = Set(updated.folders.map { URL(fileURLWithPath: $0.path).standardizedFileURL.path })
        for url in urls where url.isFileURL {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                  paths.insert(url.standardizedFileURL.path).inserted else { continue }
            var folder = SavedFolder(name: url.lastPathComponent, path: url.path, groupID: group)
            folder.setLocation(url)
            updated.folders.append(folder)
        }
        if updated.folders.count != contents.folders.count { contents = updated }
    }

    func assign(_ id: UUID, to group: UUID?) -> Bool {
        guard let index = contents.folders.firstIndex(where: { $0.id == id }) else { return false }
        contents.folders[index].groupID = group
        return true
    }
}

struct FolderSearch {
    struct Item: Identifiable {
        let folder: SavedFolder
        var id: UUID { folder.id }
        let group: String
        let nameKey: String
        let groupKey: String
        let pathKey: String
        let shortcut: Int?
    }

    let items: [Item]

    init(_ library: FolderLibrary) {
        let groups = Dictionary(uniqueKeysWithValues: library.contents.groups.map { ($0.id, $0.name) })
        let ordered = library.ordered
        let pinned = ordered.filter { $0.pinned == true }
        items = (pinned + ordered.filter { $0.pinned != true }).enumerated().map { index, folder in
            let group = folder.groupID.flatMap { groups[$0] } ?? "Ungrouped"
            return Item(folder: folder, group: group, nameKey: Self.key(folder.name),
                        groupKey: Self.key(group), pathKey: Self.key(folder.path),
                        shortcut: index < min(9, pinned.count) ? index + 1 : nil)
        }
    }

    private static func key(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: "đ", with: "d")
    }

    func matches(_ query: String) -> [Item] {
        let words = Self.key(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return items }
        let phrase = words.joined(separator: " ")
        var buckets = Array(repeating: [Item](), count: 5)
        for item in items {
            var rank = item.nameKey == phrase ? 0 : (item.nameKey.hasPrefix(phrase) ? 1 : 2)
            for word in words where !item.nameKey.contains(word) {
                if item.groupKey.contains(word) { rank = max(rank, 3) }
                else if item.pathKey.contains(word) { rank = 4 }
                else { rank = 5; break }
            }
            if rank < 5 { buckets[rank].append(item) }
        }
        return buckets.flatMap { $0 }
    }
}
