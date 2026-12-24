import Foundation
import Combine

struct Message: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var group = ""
    var keywords = ""
    var content = ""
    var pinned = false
    var lastUsed: Date?

    var valid: Bool {
        [name, content].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func duplicate() -> Message {
        Message(name: name + " copy", group: group, keywords: keywords, content: content)
    }
}

private func normalized(_ input: String) -> String {
    input.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi"))
        .replacingOccurrences(of: "đ", with: "d")
}

final class MessageLibrary: ObservableObject {
    @Published private(set) var items: [Message] = []
    @Published var error: String?
    private let defaults: UserDefaults
    private let key = "QuickMessages.library"
    private var unreadable = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key) {
            do { items = try Self.decode(data) }
            catch {
                unreadable = true
                self.error = "Cannot read the saved library. Changes are blocked to protect the original data."
            }
        }
    }

    var pins: [Message] { Array(items.filter(\.pinned).prefix(9)) }

    func matches(_ query: String) -> [Message] {
        let words = normalized(query).split(whereSeparator: \.isWhitespace)
        return items.compactMap { item -> (Message, Int)? in
            var remaining = words
            for (rank, field) in [item.name, item.keywords, item.group, item.content].enumerated() {
                if !remaining.isEmpty {
                    let value = normalized(field)
                    remaining.removeAll { value.contains($0) }
                }
                if remaining.isEmpty { return (item, rank) }
            }
            return nil
        }.sorted { a, b in
            if a.1 != b.1 { return a.1 < b.1 }
            if a.0.pinned != b.0.pinned { return a.0.pinned }
            if a.0.pinned { return false }
            return (a.0.lastUsed ?? .distantPast) > (b.0.lastUsed ?? .distantPast)
        }.map { $0.0 }
    }

    private func commit(_ next: [Message]) {
        guard !unreadable else { error = "Saved library is unreadable."; return }
        do {
            defaults.set(try JSONEncoder().encode(next), forKey: key)
            items = next
        } catch { self.error = error.localizedDescription }
    }

    func save(_ item: Message) {
        guard item.valid else { return }
        var next = items
        if let i = items.firstIndex(where: { $0.id == item.id }) { next[i] = item }
        else { next.append(item) }
        commit(next)
    }

    func remove(_ item: Message) { commit(items.filter { $0.id != item.id }) }

    func move(_ item: Message, by step: Int) {
        guard let i = items.firstIndex(of: item), items.indices.contains(i + step) else { return }
        var next = items
        next.swapAt(i, i + step)
        commit(next)
    }

    private static func decode(_ data: Data) throws -> [Message] {
        let list = try JSONDecoder().decode([Message].self, from: data)
        guard list.allSatisfy(\.valid), Set(list.map(\.id)).count == list.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return list
    }

    func merge(_ data: Data) throws {
        let incoming = try Self.decode(data)
        let existing = Set(items.map(\.id))
        commit(items + incoming.filter { !existing.contains($0.id) })
    }

    func export() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(items)
    }
}
