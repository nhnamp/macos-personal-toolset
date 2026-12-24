import AppKit
import SwiftUI

struct QuickFoldersSettings: View {
    @ObservedObject var library: FolderLibrary
    let shortcutAvailable: Bool
    @State private var folderEditor: SavedFolder?
    @State private var groupEditor: FolderGroup?
    @State private var groupToDelete: FolderGroup?

    @State private var filter = ""
    @State private var collapsed = Set<UUID?>()

    var body: some View {
        let grouped = Dictionary(grouping: library.ordered, by: \.groupID)
        Group {
            Section {
                LabeledContent("Open Quick Folders", value: shortcutAvailable ? "⌘⌥F" : "Shortcut unavailable")
                HStack {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Filter folders", text: $filter)
                            .textFieldStyle(.plain)
                    }
                    .padding(6)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
                    .frame(minWidth: 110, maxWidth: .infinity)
                    Picker("Sort", selection: $library.contents.order) {
                        ForEach(FolderOrder.allCases) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().fixedSize()
                    Menu("Add") {
                        Button("Folders…") { addFolders(to: nil) }
                        Button("Group…") { groupEditor = FolderGroup(name: "") }
                    }.buttonStyle(.glass).fixedSize()
                }.frame(height: 34)
                Label("Drop folders from Finder here or onto a group. Star favorites for quick access.", systemImage: "folder.badge.plus")
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    .dropDestination(for: URL.self) { urls, _ in library.add(urls, to: nil); return true }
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

            Section {
                ForEach(library.groupIDs, id: \.self) { id in
                    let name = library.groupName(id)
                    let folders = grouped[id] ?? []
                    let visible = filter.isEmpty || name.localizedStandardContains(filter) ? folders :
                        folders.filter { $0.name.localizedStandardContains(filter) || $0.path.localizedStandardContains(filter) }
                    if filter.isEmpty || !visible.isEmpty {
                        groupHeader(id, name: name, count: visible.count)
                        if !collapsed.contains(id) || !filter.isEmpty {
                            ForEach(visible) { folder in
                                folderRow(folder, siblings: folders)
                            }
                        }
                    }
                }
            }
        }
    }

    private func groupHeader(_ id: UUID?, name: String, count: Int) -> some View {
        HStack {
            Button {
                if !collapsed.insert(id).inserted { collapsed.remove(id) }
            } label: {
                Image(systemName: collapsed.contains(id) && filter.isEmpty ? "chevron.right" : "chevron.down")
                    .frame(width: 14)
                Text(name).fontWeight(.semibold)
                Text("\(count)").foregroundStyle(.secondary)
            }.buttonStyle(.plain).disabled(!filter.isEmpty)
            Spacer()
            Button { addFolders(to: id) } label: { Image(systemName: "plus") }
                .buttonStyle(.borderless).help("Add folders to \(name)")
            if let group = library.contents.groups.first(where: { $0.id == id }) {
                Menu {
                    Button("Rename Group…") { groupEditor = group }
                    Button("Delete Group…", role: .destructive) { groupToDelete = group }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Manage \(name)")
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            if let source = draggedFolder(urls) { return library.assign(source, to: id) }
            library.add(urls, to: id)
            return true
        }
    }

    private func draggedFolder(_ urls: [URL]) -> UUID? {
        guard urls.count == 1, let url = urls.first, url.scheme == "toolset-folder" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    private func addFolders(to group: UUID?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        if panel.runModal() == .OK { library.add(panel.urls, to: group) }
    }

    private func folderRow(_ folder: SavedFolder, siblings: [SavedFolder]) -> some View {
        let row = HStack {
            Image(systemName: "folder").foregroundStyle(.secondary).padding(.leading, 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                Text((folder.path as NSString).abbreviatingWithTildeInPath)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { folderEditor = folder }
            Spacer()
            Button {
                var changed = folder
                changed.pinned = folder.pinned != true
                library.save(changed)
            } label: {
                Image(systemName: folder.pinned == true ? "star.fill" : "star")
                    .foregroundStyle(folder.pinned == true ? Color.orange : Color.secondary)
            }
            .buttonStyle(.borderless).help(folder.pinned == true ? "Unpin" : "Pin")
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
        return row.draggable(URL(string: "toolset-folder:///\(folder.id.uuidString)")!)
            .dropDestination(for: URL.self) { urls, _ in
                if let id = draggedFolder(urls) { return library.move(id, to: folder.id) }
                library.add(urls, to: folder.groupID)
                return true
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
