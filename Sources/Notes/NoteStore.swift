import CoreGraphics
import Foundation

enum Paper: String, Codable, CaseIterable {
    case system, yellow, green, blue, purple, pink
}

struct Note: Codable, Identifiable {
    let id: UUID
    var frame: CGRect?
    var pinned = false
    var favorite = false
    var allSpaces = false
    var paper = Paper.system
    var fontSize: Double = 16

    init(id: UUID = UUID()) { self.id = id }
}

struct NoteEntry: Identifiable {
    let note: Note
    let text: String
    let modified: Date
    let deleted: Bool
    var id: UUID { note.id }
    var title: String {
        let first = text.split(maxSplits: 1, whereSeparator: \.isNewline).first ?? ""
        let name = first.trimmingCharacters(in: CharacterSet(charactersIn: "# \t"))
        return name.isEmpty ? "Untitled" : String(name.prefix(90))
    }

    var preview: String {
        let lines = text.split(maxSplits: 1, whereSeparator: \.isNewline)
        guard lines.count > 1 else { return "" }
        return String(lines[1].drop(while: { $0.isWhitespace }).prefix(96))
    }

    static func key(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: "đ", with: "d")
    }
}

/// File access is serialized by Notes. Markdown files are authoritative even if a sidecar is lost.
struct NoteStore {
    let root: URL
    private let fm = FileManager.default

    func folder(_ deleted: Bool) -> URL {
        root.appendingPathComponent(deleted ? "Trash" : "Documents", isDirectory: true)
    }

    func file(_ id: UUID, deleted: Bool = false) -> URL {
        folder(deleted).appendingPathComponent(id.uuidString + ".md")
    }

    private func metadata(_ id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString + ".json")
    }

    func read(_ id: UUID, deleted: Bool = false) throws -> NoteEntry {
        let url = file(id, deleted: deleted)
        let text = try String(contentsOf: url, encoding: .utf8)
        let meta = try? JSONDecoder().decode(Note.self, from: Data(contentsOf: metadata(id)))
        let date = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast
        let note = meta.flatMap { $0.id == id ? $0 : nil } ?? Note(id: id)
        return NoteEntry(note: note, text: text, modified: date, deleted: deleted)
    }

    func save(_ note: Note, text: String?) throws {
        try fm.createDirectory(at: folder(false), withIntermediateDirectories: true)
        if let text { try Data(text.utf8).write(to: file(note.id), options: .atomic) }
        try JSONEncoder().encode(note).write(to: metadata(note.id), options: .atomic)
    }

    func move(_ id: UUID, toTrash: Bool) throws {
        let from = file(id, deleted: !toTrash)
        try fm.createDirectory(at: folder(toTrash), withIntermediateDirectories: true)
        // Retention starts on deletion, even for notes last edited years ago.
        try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: from.path)
        try fm.moveItem(at: from, to: file(id, deleted: toTrash))
    }

    func entries(deleted: Bool) throws -> [NoteEntry] {
        let dir = folder(deleted)
        guard fm.fileExists(atPath: dir.path) else { return [] }
        let files = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])
        let cutoff = Date().addingTimeInterval(-30 * 86400)
        return try files.compactMap { url -> NoteEntry? in
            guard url.pathExtension == "md", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { return nil }
            if deleted, let date = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               date < cutoff {
                try fm.removeItem(at: url)
                if !fm.fileExists(atPath: file(id).path) { try? fm.removeItem(at: metadata(id)) }
                return nil
            }
            return try read(id, deleted: deleted)
        }.sorted {
            if !deleted && $0.note.favorite != $1.note.favorite { return $0.note.favorite }
            return $0.modified > $1.modified
        }
    }
}
