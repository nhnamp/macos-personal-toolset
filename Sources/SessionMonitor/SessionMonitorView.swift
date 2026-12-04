import AppKit
import SwiftUI
import ToolsetCore

struct SessionGroup: Identifiable {
    struct Key: Hashable {
        let app: SessionApp
        let name: String
        let workspace: String?
    }

    let id: Key
    let entries: [SessionEntry]
}

extension SessionMonitor {
    func groups(matching query: String) -> [SessionGroup] {
        func key(for entry: SessionEntry) -> SessionGroup.Key {
            if let name = preferences.sessionGroups[entry.id] ?? preferences.projectGroups[entry.workspaceKey] {
                return .init(app: entry.app, name: name, workspace: nil)
            }
            return .init(app: entry.app, name: entry.projectName, workspace: entry.workspace)
        }
        let terms = query.split(whereSeparator: \.isWhitespace)
        let filtered = entries.filter { entry in
            let group = key(for: entry)
            return terms.allSatisfy { term in
                [entry.name, entry.app.rawValue, group.name, entry.workspace ?? ""].contains {
                    $0.localizedStandardContains(String(term))
                }
            }
        }
        let grouped = Dictionary(grouping: filtered, by: key)
        return SessionApp.allCases.flatMap { app in
            grouped.keys.filter { $0.app == app }.sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? ($0.workspace ?? "") < ($1.workspace ?? "") : order == .orderedAscending
            }.map { key in
                SessionGroup(id: key, entries: grouped[key] ?? [])
            }
        }
    }
}

struct SessionMonitorView: View {
    @ObservedObject var monitor: SessionMonitor
    var query = ""
    var selected: String?
    weak var panel: LauncherPanel?

    var body: some View {
        let groups = monitor.groups(matching: query)
        Group {
            if monitor.isMonitoring && (!monitor.hasScanned || groups.isEmpty || !monitor.unavailable.isEmpty
                || (panel == nil && !monitor.shortcutAvailable)) {
                Section {
                    if !monitor.hasScanned {
                        ProgressView("Checking sessions…").controlSize(.small)
                    } else if groups.isEmpty {
                        Text(query.isEmpty ? "No running, waiting, or recently completed sessions." : "No matching sessions.")
                            .foregroundStyle(.secondary)
                    }
                    if !monitor.unavailable.isEmpty {
                        Text("Unable to read session data for \(monitor.unavailable.map(\.rawValue).sorted().joined(separator: ", ")).")
                            .foregroundStyle(.secondary)
                    }
                    if panel == nil && !monitor.shortcutAvailable {
                        Text("The ⌘⌥S shortcut is unavailable.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            ForEach(groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        SessionRow(monitor: monitor, entry: entry, selected: selected == entry.id, panel: panel)
                            .id(entry.id)
                    }
                } header: {
                    HStack(alignment: .center, spacing: 7) {
                        SessionAppIcon(app: group.id.app)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(group.id.app.rawValue) · \(group.id.name)")
                            if let workspace = group.id.workspace {
                                Text((workspace as NSString).abbreviatingWithTildeInPath)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct SessionAppIcon: View {
    let app: SessionApp

    private static let icons: [SessionApp: NSImage] = Dictionary(uniqueKeysWithValues: SessionApp.allCases.compactMap { app in
        let workspace = NSWorkspace.shared
        guard let bundle = workspace.urlForApplication(withBundleIdentifier: app.bundleIdentifier) else { return nil }
        if app == .codex, let icon = NSImage(contentsOf: bundle.appendingPathComponent("Contents/Resources/icon-codex-light.png")) {
            return (app, icon)
        }
        return (app, workspace.icon(forFile: bundle.path))
    })

    var body: some View {
        Group {
            if let icon = Self.icons[app] {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: app == .claude ? "sun.max" : "terminal")
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
}

private struct SessionRow: View {
    enum GroupKind: String, Identifiable {
        case session = "Session Group"
        case project = "Project Group"

        var id: Self { self }
    }

    @ObservedObject var monitor: SessionMonitor
    let entry: SessionEntry
    let selected: Bool
    weak var panel: LauncherPanel?
    @State private var editor: GroupKind?
    @State private var groupName = ""

    var body: some View {
        HStack(spacing: 8) {
            if entry.destination != nil {
                Button {
                    monitor.openSession(entry, from: panel)
                } label: {
                    details
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help("Open in \(entry.app.rawValue)")
            } else {
                details
            }
            if entry.status == .completed {
                Button {
                    monitor.markDone(entry)
                } label: {
                    Image(systemName: "checkmark")
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Mark Done")
                .help("Mark Done")
            }
            Menu {
                Button("Set Session Group…") { editGroup(.session) }
                Button("Set Project Group…") { editGroup(.project) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Manage \(entry.name)")
        }
        .listRowBackground(selected ? Color.accentColor.opacity(0.14) : nil)
        .sheet(item: $editor) { kind in
            VStack(alignment: .leading, spacing: 14) {
                Text(kind.rawValue).font(.headline)
                TextField("Group name", text: $groupName)
                HStack {
                    Button("Reset Group") { saveGroup("", kind: kind) }
                    Spacer()
                    Button("Cancel") { editor = nil }.keyboardShortcut(.cancelAction)
                    Button("Save") { saveGroup(groupName, kind: kind) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 380)
        }
    }

    private var details: some View {
        HStack(spacing: 10) {
            Image(systemName: statusSymbol)
                .foregroundStyle(entry.status == .waiting ? Color.orange : .secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name).lineLimit(2)
                HStack(spacing: 6) {
                    Text(entry.status.rawValue)
                    if entry.status != .completed {
                        Text(entry.activityAt, style: .relative)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var statusSymbol: String {
        switch entry.status {
        case .running: "arrow.trianglehead.clockwise"
        case .waiting: "bubble.left.and.exclamationmark.bubble.right"
        case .completed: "checkmark.circle"
        }
    }

    private func editGroup(_ kind: GroupKind) {
        groupName = (kind == .project ? monitor.preferences.projectGroups[entry.workspaceKey]
            : monitor.preferences.sessionGroups[entry.id]) ?? ""
        editor = kind
    }

    private func saveGroup(_ name: String, kind: GroupKind) {
        monitor.setGroup(name, for: entry, project: kind == .project)
        editor = nil
    }
}
