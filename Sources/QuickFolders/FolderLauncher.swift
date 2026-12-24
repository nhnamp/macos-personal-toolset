import ToolsetCore
import AppKit
import SwiftUI

struct FolderLauncher: View {
    let search: FolderSearch
    weak var panel: LauncherPanel?
    let open: (SavedFolder) -> Void
    let manage: () -> Void
    @State private var query = ""
    @State private var results: [FolderSearch.Item] = []
    @State private var selection = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search by folder, group or path", text: Binding(
                    get: { query }, set: { query = $0; results = search.matches($0); selection = 0 }
                ))
                .textFieldStyle(.plain).font(.title3).focused($focused)
                Button(action: manage) { Image(systemName: "gearshape") }
                    .buttonStyle(.glass).buttonBorderShape(.circle).help("Manage folders (⌘,)")
            }
            .padding(16)
            Divider()
            if results.isEmpty {
                ContentUnavailableView {
                    Label(search.items.isEmpty ? "No saved folders" : "No matching folders", systemImage: "folder")
                } actions: {
                    Button("Manage Folders…", action: manage)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(results) { item in
                                row(item, selected: results.indices.contains(selection) && results[selection].id == item.id)
                            }
                        }.padding(8)
                    }
                    .onChange(of: selection) { scroll(proxy) }
                    .onChange(of: query) { scroll(proxy) }
                }
            }
            Divider()
            HStack {
                Text("\(results.count) of \(search.items.count)")
                Spacer()
                Text("↑↓ Select     ⌘C Copy Path     ↩ Open")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 9)
        }
        .frame(width: 560, height: 380)
        .onAppear {
            results = search.items
            focused = true
            panel?.openSelection = {
                if results.indices.contains(selection) { open(results[selection].folder) }
            }
            panel?.moveSelection = { step in
                selection = max(0, min(selection + step, results.count - 1))
            }
            panel?.command = { key in
                if key == "," { manage(); return true }
                if key == "c", results.indices.contains(selection) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(results[selection].folder.path, forType: .string)
                    return true
                }
                if let digit = Int(key), let item = search.items.prefix(9).first(where: { $0.shortcut == digit }) {
                    open(item.folder)
                    return true
                }
                return false
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        if results.indices.contains(selection) { proxy.scrollTo(results[selection].id) }
    }

    private func row(_ item: FolderSearch.Item, selected: Bool) -> some View {
        Button { open(item.folder) } label: {
            HStack(spacing: 10) {
                Image(systemName: item.folder.pinned == true ? "star.fill" : "folder")
                    .foregroundStyle(selected ? Color.white : Color.accentColor).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.folder.name).fontWeight(.medium)
                    if selected {
                        Text((item.folder.path as NSString).abbreviatingWithTildeInPath)
                            .font(.caption).truncationMode(.middle)
                    }
                }.layoutPriority(1)
                Spacer(minLength: 0)
                Text(item.group).font(.callout).opacity(0.8)
                if let digit = item.shortcut { Text("⌘\(digit)").monospacedDigit() }
            }
            .lineLimit(1).padding(.horizontal, 10).frame(height: 44)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
