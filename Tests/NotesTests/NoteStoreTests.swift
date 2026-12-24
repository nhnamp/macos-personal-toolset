import Foundation
import Testing
@testable import Notes

struct NoteStoreTests {
    @Test func testRoundTrip() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(root: root)
        var note = Note()
        let text = "# Đề thi\n- [x] Tài liệu 📚"
        try store.save(note, text: text)
        note.pinned = true
        try store.save(note, text: nil)
        let saved = try store.read(note.id)
        #expect(saved.note.pinned)
        #expect(saved.text == text)
        #expect(NoteEntry.key(saved.title) == "de thi")
        try store.move(note.id, toTrash: true)
        try #expect(store.entries(deleted: false).count == 0)
        try #expect(store.entries(deleted: true).first?.text == text)
        try store.move(note.id, toTrash: false)
        try #expect(store.read(note.id).text == text)
    }
}

extension NoteStoreTests {
    @Test func testMetadataRecoveryAndRetention() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NoteStore(root: root)
        let note = Note()
        try store.save(note, text: "Original")
        try store.save(note, text: "Updated")
        try FileManager.default.removeItem(at: root.appendingPathComponent(note.id.uuidString + ".json"))
        try #expect(store.read(note.id).text == "Updated")
        let old = Date(timeIntervalSince1970: 1)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: store.file(note.id).path)
        try store.move(note.id, toTrash: true)
        try #expect(store.entries(deleted: true).count == 1)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: store.file(note.id, deleted: true).path)
        try #expect(store.entries(deleted: true).count == 0)
    }
}
