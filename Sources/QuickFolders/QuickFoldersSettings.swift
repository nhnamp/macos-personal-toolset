import AppKit
import SwiftUI

struct QuickFoldersSettings: View {
    @ObservedObject var library: FolderLibrary
    let shortcutAvailable: Bool
    @State private var folderEditor: SavedFolder?
    @State private var groupEditor: FolderGroup?
    @State private var groupToDelete: FolderGroup?

    var body: some View {
        Group {
            Section {
                LabeledContent("Open Quick Folders", value: shortcutAvailable ? "⌘⌥F" : "Shortcut unavailable")
                Picker("Sort folders", selection: $library.contents.order) {
                    ForEach(FolderOrder.allCases) { Text($0.rawValue).tag($0) }
                }
                HStack {
                    Button("Add Folder…") { addFolder() }
                    Button("Add Group…") { groupEditor = FolderGroup(name: "") }
                }
            }
            .sheet(item: $folderEditor) { folder in
                FolderEditor(library: library, folder: folder)
            }
            .sheet(item: $groupEditor) { group in
                GroupEditor(library: library, group: group)
            }
            .alert("Delete group?", isPresented: Binding(
                get: { groupToDelete != nil },
                set: { if !$0 { groupToDelete = nil } }
            ), presenting: groupToDelete) { group in
                Button("Delete Group", role: .destructive) { library.delete(group) }
            } message: { group in
                Text("Folders in \(group.name) will move to Ungrouped.")
            }

            ForEach(library.groupIDs, id: \.self) { groupID in
                Section {
                    let folders = library.folders(in: groupID)
                    ForEach(folders) { folder in
                        folderRow(folder, siblings: folders)
                    }
                    if folders.isEmpty {
                        Text("No folders").foregroundStyle(.secondary)
                    }
                } header: {
                    HStack {
                        Text(library.groupName(groupID))
                        Spacer()
                        if let group = library.contents.groups.first(where: { $0.id == groupID }) {
                            Menu {
                                Button("Rename Group…") { groupEditor = group }
                                Button("Delete Group…", role: .destructive) { groupToDelete = group }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .accessibilityLabel("Manage \(group.name)")
                        }
                    }
                }
            }
        }
    }

    private func addFolder() {
        guard let url = chooseFolder() else { return }
        var folder = SavedFolder(name: url.lastPathComponent, path: url.path)
        folder.setLocation(url)
        folderEditor = folder
    }

    @ViewBuilder
    private func folderRow(_ folder: SavedFolder, siblings: [SavedFolder]) -> some View {
        let row = HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                Text((folder.path as NSString).abbreviatingWithTildeInPath)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Menu {
                Button("Edit Folder…") { folderEditor = folder }
                if library.contents.order == .manual, siblings.count > 1 {
                    Button("Move Up") { library.move(folder, by: -1) }
                        .disabled(folder.id == siblings.first?.id)
                    Button("Move Down") { library.move(folder, by: 1) }
                        .disabled(folder.id == siblings.last?.id)
                }
                Button("Remove from Quick Folders", role: .destructive) {
                    library.contents.folders.removeAll { $0.id == folder.id }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Manage \(folder.name)")
        }
        if library.contents.order == .manual {
            row.draggable(folder.id.uuidString)
                .dropDestination(for: String.self) { items, _ in
                    guard let item = items.first, let id = UUID(uuidString: item) else { return false }
                    return library.move(id, to: folder.id)
                }
        } else {
            row
        }
    }
}

private struct FolderEditor: View {
    @ObservedObject var library: FolderLibrary
    @State var folder: SavedFolder
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .trailing, spacing: 16) {
            Form {
                TextField("Name", text: $folder.name)
                LabeledContent("Folder") {
                    Text((folder.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button("Choose…") {
                        if let url = chooseFolder(at: folder.resolve()) { folder.setLocation(url) }
                    }
                }
                Picker("Group", selection: $folder.groupID) {
                    ForEach(library.groupIDs, id: \.self) { id in
                        Text(library.groupName(id)).tag(id)
                    }
                }
            }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    folder.name = folder.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    library.save(folder)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(folder.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

private struct GroupEditor: View {
    @ObservedObject var library: FolderLibrary
    @State var group: FolderGroup
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .trailing, spacing: 16) {
            TextField("Group Name", text: $group.name)
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    group.name = name
                    library.save(group)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || library.contents.groups.contains {
                    $0.id != group.id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
                } || name.localizedCaseInsensitiveCompare("Ungrouped") == .orderedSame)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private var name: String { group.name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

private func chooseFolder(at directory: URL? = nil) -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = false
    panel.allowsMultipleSelection = false
    panel.prompt = "Choose"
    panel.directoryURL = directory
    return panel.runModal() == .OK ? panel.url : nil
}
