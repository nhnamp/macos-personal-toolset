import SwiftUI
import ToolsetCore
import UniformTypeIdentifiers

struct MessageEditor: View {
    @ObservedObject var library: MessageLibrary
    @State var item: Message
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(library.items.contains(where: { $0.id == item.id }) ? "Edit Message" : "New Message").font(.title2.bold())
            TextField("Name", text: $item.name)
            HStack {
                TextField("Group", text: $item.group)
                Menu("Groups") {
                    ForEach(Set(library.items.map(\.group)).sorted().filter { !$0.isEmpty }, id: \.self) { name in
                        Button(name) { item.group = name }
                    }
                }.fixedSize()
                Toggle("Pinned", isOn: $item.pinned)
            }
            TextField("Keywords", text: $item.keywords)
            Text("Content").font(.headline)
            TextEditor(text: $item.content)
                .autocorrectionDisabled()
                .font(.body).padding(6).background(.background, in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    item.group = item.group.trimmingCharacters(in: .whitespacesAndNewlines)
                    library.save(item)
                    dismiss()
                }.keyboardShortcut("s").disabled(!item.valid)
            }
        }.padding(22).frame(width: 560, height: 470)
    }
}

struct MessageSettings: View {
    @ObservedObject var library: MessageLibrary
    @ObservedObject var feature: QuickMessages
    @State private var editor: Message?
    @State private var deleting: Message?
    @State private var query = ""
    @AppStorage("QuickMessages.restore") private var restore = false

    var body: some View {
        Section {
            Picker("Open Quick Messages", selection: $feature.key) {
                ForEach(QuickMessages.Key.allCases, id: \.self) { key in
                    Text("⌘⌥\(key.rawValue)").tag(key)
                }
            }
            if !feature.available {
                Text("Shortcut unavailable. Choose another or use the Toolset menu.").foregroundStyle(.secondary)
            }
            Toggle("Restore clipboard after automatic paste", isOn: $restore)
            if !AXIsProcessTrusted() {
                Button("Allow Accessibility for automatic paste…") { AX.openAccessibilitySettings() }
            }
        } footer: {
            Text("Return pastes into the previous field. Without Accessibility, use ⌘V after copying. Clipboard restoration is best effort.")
        }
        Section {
            HStack {
                TextField("Filter messages", text: $query)
                Menu("JSON") {
                    Button("Import…") { transfer(importing: true) }
                    Button("Export…") { transfer(importing: false) }
                }.fixedSize()
                Button("Add Message") { editor = Message() }
            }
            ForEach(query.isEmpty ? library.items : library.matches(query)) { item in
                HStack {
                    Button {
                        var copy = item
                        copy.pinned.toggle()
                        library.save(copy)
                    } label: { Image(systemName: item.pinned ? "star.fill" : "star") }.help("Toggle pin")
                    Button { editor = item } label: {
                        VStack(alignment: .leading) {
                            Text(item.name)
                            if !item.group.isEmpty { Text(item.group).font(.caption).foregroundStyle(.secondary) }
                        }.lineLimit(1)
                    }
                    Spacer()
                    if let index = library.pins.firstIndex(of: item) { Text("⌘\(index + 1)") }
                    Menu {
                        Button("Edit…") { editor = item }
                        Button("Duplicate…") { editor = item.duplicate() }
                        Button("Move Up") { library.move(item, by: -1) }.disabled(item == library.items.first || !query.isEmpty)
                        Button("Move Down") { library.move(item, by: 1) }.disabled(item == library.items.last || !query.isEmpty)
                        Button("Delete…", role: .destructive) { deleting = item }
                    } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize()
                }.buttonStyle(.plain)
            }
        } footer: { Text("The first nine starred messages get ⌘1–9 in library order. JSON import skips existing IDs.") }
        .sheet(item: $editor) { MessageEditor(library: library, item: $0) }
        .alert("Delete message?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
            Button("Delete", role: .destructive) { library.remove(item) }
            Button("Cancel", role: .cancel) {}
        } message: { Text($0.name) }
        .alert("Quick Messages", isPresented: Binding(get: { library.error != nil }, set: { if !$0 { library.error = nil } })) {
            Button("OK") { library.error = nil }
        } message: { Text(library.error ?? "") }
    }

    private func transfer(importing: Bool) {
        let panel: NSSavePanel = importing ? NSOpenPanel() : NSSavePanel()
        panel.allowedContentTypes = [.json]
        if !importing { panel.nameFieldStringValue = "Quick Messages.json" }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if importing { try library.merge(Data(contentsOf: url)) }
            else { try library.export().write(to: url, options: .atomic) }
        } catch { library.error = error.localizedDescription }
    }
}
