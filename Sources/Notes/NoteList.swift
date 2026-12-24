import SwiftUI

struct NotesSettings: View {
    @ObservedObject var notes: Notes
    @AppStorage("Notes.restore") private var restore = true
    @AppStorage("Notes.allSpaces") private var spaces = false
    @AppStorage("Notes.size") private var size = 16.0

    var body: some View {
        Section {
            LabeledContent("Show or hide", value: notes.available ? "⌘⌥T" : "Shortcut unavailable")
            Toggle("Restore pinned notes at launch", isOn: $restore)
            Toggle("Show new notes on all desktops", isOn: $spaces)
            Stepper("New note text size · \(Int(size)) pt", value: $size, in: 12...32)
        }
        Section {
            HStack {
                Button("New Note", systemImage: "square.and.pencil", action: notes.newNote).buttonStyle(.glassProminent)
                Spacer()
                Button("Show Notes in Finder", systemImage: "folder") {
                    do {
                        try FileManager.default.createDirectory(at: notes.store.folder(false), withIntermediateDirectories: true)
                        NSWorkspace.shared.open(notes.store.folder(false))
                    } catch { NSApp.presentError(error) }
                }.buttonStyle(.glass)
            }
        } footer: {
            Text("Notes are saved locally as Markdown. Open a note and press ⌘O to browse notes or recover recently deleted items.")
        }
    }
}

struct NoteList: View {
    let owner: Notes
    @State var deleted: Bool
    let choose: (NoteEntry?) -> Void
    @State private var query = ""
    @State private var rows: [(NoteEntry, String)] = []
    @State private var selection: UUID?
    @State private var error: String?
    @State private var loading = true
    @FocusState private var focused: Bool

    var body: some View {
        let key = NoteEntry.key(query)
        let results = rows.compactMap { key.isEmpty || $0.1.contains(key) ? $0.0 : nil }
        VStack(spacing: 12) {
            Picker("Collection", selection: $deleted) {
                Text("Notes").tag(false)
                Text("Recently Deleted").tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            TextField("Search titles and text", text: $query).focused($focused)
                .textFieldStyle(.roundedBorder)
            List(results, selection: $selection) { item in
                HStack {
                    Image(systemName: item.note.favorite ? "star.fill" : "note.text")
                    VStack(alignment: .leading) {
                        Text(item.title).fontWeight(.medium).lineLimit(1)
                        Text(item.preview)
                            .lineLimit(1).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(item.modified, style: .date).font(.caption).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { choose(item) }
                .tag(item.id)
            }
            .overlay {
                if loading { ProgressView() }
                else if results.isEmpty { Text(error ?? "No notes found").foregroundStyle(.secondary) }
            }
            .onChange(of: results.map(\.id)) { selection = results.first?.id }
            HStack {
                if deleted { Text("Kept for 30 days").font(.caption) }
                Spacer()
                Button("Cancel") { choose(nil) }.keyboardShortcut(.cancelAction)
                Button(deleted ? "Restore" : "Open") {
                    if let item = results.first(where: { $0.id == selection }) { choose(item) }
                }.keyboardShortcut(.defaultAction).disabled(selection == nil || loading)
            }
        }
        .padding(18).frame(width: 390, height: 420)
        .onChange(of: deleted, initial: true) { _, trash in
            query = ""
            focused = true
            selection = nil
            loading = true
            rows = []
            error = nil
            owner.io.async {
                let result = Result { try owner.store.entries(deleted: trash).map { ($0, NoteEntry.key($0.text)) } }
                DispatchQueue.main.async {
                    guard deleted == trash else { return }
                    loading = false
                    do { rows = try result.get(); selection = rows.first?.0.id }
                    catch { self.error = error.localizedDescription }
                }
            }
        }
    }
}
