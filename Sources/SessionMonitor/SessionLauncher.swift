import SwiftUI
import ToolsetCore

struct SessionLauncher: View {
    @ObservedObject var monitor: SessionMonitor
    weak var panel: LauncherPanel?
    @State private var query = ""
    @State private var selected: String?
    @FocusState private var searchFocused: Bool

    private var openable: [SessionEntry] {
        monitor.groups(matching: query).flatMap(\.entries).filter { $0.destination != nil }
    }

    private var ids: [String] { openable.map(\.id) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search sessions", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
            }
            .padding(12)
            Divider()
            ScrollViewReader { proxy in
                Form {
                    SessionMonitorView(monitor: monitor, query: query, selected: selected, panel: panel)
                }
                .formStyle(.grouped)
                .onChange(of: selected) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
        .frame(width: 550, height: 400)
        .onAppear {
            selected = ids.first
            searchFocused = true
            bindKeyboard()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEndSheetNotification)) { notification in
            guard let panel, notification.object as? NSWindow === panel else { return }
            searchFocused = false
            DispatchQueue.main.async { [weak panel] in
                guard let panel, panel.isVisible, panel.attachedSheet == nil else { return }
                searchFocused = true
            }
        }
        .onChange(of: query) { selected = ids.first }
        .onChange(of: ids) {
            if !ids.contains(where: { $0 == selected }) {
                selected = ids.first
            }
        }
    }

    private func bindKeyboard() {
        panel?.openSelection = {
            if let entry = openable.first(where: { $0.id == selected }) {
                monitor.openSession(entry, from: panel)
            }
        }
        panel?.moveSelection = { step in
            let ids = ids
            guard !ids.isEmpty else { return }
            let index = ids.firstIndex(where: { $0 == selected }) ?? (step > 0 ? -1 : ids.count)
            selected = ids[min(max(index + step, 0), ids.count - 1)]
        }
    }
}
