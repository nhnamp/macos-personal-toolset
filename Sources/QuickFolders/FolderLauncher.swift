import AppKit
import SwiftUI
import ToolsetCore

struct FolderLauncher: View {
    enum Filter: Hashable {
        case all
        case group(UUID?)
    }

    @ObservedObject var library: FolderLibrary
    weak var panel: LauncherPanel?
    let open: (SavedFolder) -> Void
    let manage: () -> Void
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var selection: UUID?
    @FocusState private var searchFocused: Bool

    private var groups: [UUID?] {
        if case .group(let id) = filter { return [id] }
        return library.groupIDs
    }

    private var terms: [Substring] { query.split(whereSeparator: \.isWhitespace) }

    private func matches(in group: UUID?) -> [SavedFolder] {
        library.folders(in: group).filter { folder in
            terms.allSatisfy { term in
                folder.name.localizedStandardContains(String(term))
                    || folder.path.localizedStandardContains(String(term))
            }
        }
    }

    private var results: [SavedFolder] { groups.flatMap { matches(in: $0) } }
    private var resultIDs: [UUID] { results.map(\.id) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search folders", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                Picker("Group", selection: $filter) {
                    Text("All Groups").tag(Filter.all)
                    ForEach(library.groupIDs, id: \.self) { id in
                        Text(library.groupName(id)).tag(Filter.group(id))
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            .padding(12)
            Divider()

            if results.isEmpty {
                VStack(spacing: 10) {
                    Text(library.contents.folders.isEmpty ? "No saved folders" : "No matching folders")
                        .foregroundStyle(.secondary)
                    if library.contents.folders.isEmpty {
                        Button("Manage Folders…", action: manage)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(groups, id: \.self) { id in
                                let folders = matches(in: id)
                                if !folders.isEmpty {
                                    Text(library.groupName(id))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.top, 6)
                                    ForEach(folders) { folder in
                                        row(folder).id(folder.id)
                                    }
                                }
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: selection) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }
        }
        .frame(width: 520, height: 360)
        .onAppear {
            selection = resultIDs.first
            searchFocused = true
            setKeyboardActions()
        }
        .onChange(of: query) { selection = resultIDs.first }
        .onChange(of: filter) { selection = resultIDs.first }
        .onChange(of: resultIDs) {
            if !resultIDs.contains(where: { $0 == selection }) {
                selection = resultIDs.first
            }
        }
        .onChange(of: library.groupIDs) {
            if case .group(let id) = filter, !library.groupIDs.contains(id) { filter = .all }
        }
    }

    private func row(_ folder: SavedFolder) -> some View {
        Button {
            open(folder)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "folder").font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(folder.name).lineLimit(1)
                    Text((folder.path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(selection == folder.id ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .foregroundStyle(selection == folder.id ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(selection == folder.id ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == folder.id ? .isSelected : [])
    }

    private func setKeyboardActions() {
        panel?.openSelection = {
            if let folder = results.first(where: { $0.id == selection }) { open(folder) }
        }
        panel?.moveSelection = { offset in
            let ids = resultIDs
            guard !ids.isEmpty else { return }
            let current = ids.firstIndex(where: { $0 == selection }) ?? (offset > 0 ? -1 : ids.count)
            let next = min(max(current + offset, 0), ids.count - 1)
            selection = ids[next]
        }
    }
}
