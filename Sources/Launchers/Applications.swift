import SwiftUI
import ToolsetCore

struct Application: Identifiable {
    let id: URL
    let name: String

    static func scan() -> [Self] {
        let fm = FileManager.default
        let roots = fm.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask, .systemDomainMask])
        var apps = [Self]()
        for root in Set(roots + [URL(fileURLWithPath: "/System/Applications")]) {
            guard let files = fm.enumerator(at: root, includingPropertiesForKeys: [.isApplicationKey, .localizedNameKey],
                                            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in files where url.pathExtension.lowercased() == "app" {
                guard let values = try? url.resourceValues(forKeys: [.isApplicationKey, .localizedNameKey]),
                      values.isApplication == true else { continue }
                let name = values.localizedName ?? url.lastPathComponent
                apps.append(Self(id: url, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name))
            }
        }
        let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        if fm.fileExists(atPath: finder.path) { apps.append(Self(id: finder, name: "Finder")) }
        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func rank(_ query: String) -> Int? {
        let value = name.lowercased()
        if value == query { return 0 }
        if value.hasPrefix(query) { return 1 }
        if value.contains(query) { return 2 }
        var rest = value[...]
        for letter in query {
            guard let index = rest.firstIndex(of: letter) else { return nil }
            rest = rest[rest.index(after: index)...]
        }
        return 3
    }
}

final class Catalog: ObservableObject {
    @Published var apps = [Application]()
    private var scanning = false

    func refresh() {
        guard !scanning else { return }
        scanning = true
        DispatchQueue.global(qos: .utility).async {
            let results = Application.scan()
            DispatchQueue.main.async {
                self.apps = results
                self.scanning = false
            }
        }
    }
}

struct AppSearch: View {
    @ObservedObject var catalog: Catalog
    weak var panel: LauncherPanel?
    var clipboard: NSPasteboard = .general
    @State private var query = ""
    @State private var index = 0
    @State private var result: (query: String, value: String)?
    @FocusState private var focused: Bool

    private var results: [Application] {
        let key = query.lowercased().trimmingCharacters(in: .whitespaces)
        if key.isEmpty { return catalog.apps }
        return catalog.apps.compactMap { app in app.rank(key).map { ($0, app) } }
            .sorted { $0.0 < $1.0 }.map { $0.1 }
    }

    private func open(_ app: Application) {
        panel?.close()
        NSWorkspace.shared.openApplication(at: app.id, configuration: .init()) { _, error in
            if let error { DispatchQueue.main.async { NSApp.presentError(error) } }
        }
    }

    private func copyResult() {
        guard let result, result.query == query else { return }
        clipboard.clearContents()
        guard clipboard.setString(result.value, forType: .string) else { NSSound.beep(); return }
        panel?.close()
    }

    var body: some View {
        let answer = QuickAnswer(query)
        let matches = answer == nil ? results : []
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                TextField("Search", text: $query).textFieldStyle(.plain).focused($focused)
            }.font(.title2).padding(18)
            Divider()
            if let answer {
                AnswerRow(answer: answer, finish: { [query] value in
                    if let value { result = (query, value) }
                }, copy: copyResult).id(query)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(matches) { app in
                                let selected = matches.indices.contains(index) && matches[index].id == app.id
                                Button { open(app) } label: {
                                    HStack(spacing: 10) {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.id.path))
                                            .resizable().frame(width: 32, height: 32)
                                        Text(app.name).font(.headline)
                                        Spacer()
                                        if selected { Image(systemName: "return") }
                                    }.padding(.horizontal, 10).frame(height: 46)
                                        .foregroundStyle(selected ? Color.white : .primary)
                                        .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 10))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).help(app.id.path)
                            }
                        }.padding(.horizontal, 8)
                    }
                    .padding(.vertical, 8)
                    .overlay { if matches.isEmpty { Text("No matching applications").foregroundStyle(.secondary) } }
                    .onChange(of: index) { if matches.indices.contains(index) { proxy.scrollTo(matches[index].id) } }
                    .onChange(of: query) { index = 0; if let first = results.first { proxy.scrollTo(first.id, anchor: .top) } }
                }
            }
        }.onChange(of: query) {
            result = nil
            index = 0
            panel?.resizeResults(height: QuickAnswer(query) == nil ? nil : 134)
        }.onAppear {
            focused = true
            panel?.moveSelection = { delta in
                guard QuickAnswer(query) == nil else { return }
                index = max(0, min(results.count - 1, index + delta))
            }
            panel?.openSelection = {
                if QuickAnswer(query) != nil { copyResult(); return }
                let list = results
                if list.indices.contains(index) { open(list[index]) }
            }
        }
    }
}
