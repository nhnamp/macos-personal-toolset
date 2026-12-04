import AppKit
import Carbon.HIToolbox
import SwiftUI
import ToolsetCore

public final class SessionMonitor: NSObject, ObservableObject, ToolsetFeature, NSWindowDelegate {
    public let id = "session-monitor"
    public let title = "Sessions"
    public let needsAccessibility = false

    struct Preferences: Codable, Equatable {
        var completed: [String: SessionEntry] = [:]
        var markedDone: [String: SessionEntry] = [:]
        var projectGroups: [String: String] = [:]
        var sessionGroups: [String: String] = [:]
    }

    @Published private(set) var entries: [SessionEntry] = []
    @Published private(set) var unavailable: Set<SessionApp> = []
    @Published private(set) var hasScanned = false
    @Published private(set) var isMonitoring = false
    @Published private(set) var shortcutAvailable = false
    @Published private(set) var preferences: Preferences {
        didSet {
            if let data = try? JSONEncoder().encode(preferences) {
                defaults.set(data, forKey: Self.preferencesKey)
            }
        }
    }

    private static let preferencesKey = "SessionMonitor.preferences"
    private let defaults: UserDefaults
    private let queue = DispatchQueue(label: "Toolset.SessionMonitor", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var generation = UUID()
    private var shortcut: GlobalShortcut?
    private var launcher: LauncherPanel?

    public override convenience init() {
        self.init(defaults: .standard)
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        preferences = defaults.data(forKey: Self.preferencesKey)
            .flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
    }

    public func start() {
        guard timer == nil else { return }
        isMonitoring = true
        shortcut = GlobalShortcut(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(cmdKey | optionKey),
                                  signature: 0x5345_5353) { [weak self] in
            self?.showLauncher()
        }
        shortcutAvailable = shortcut != nil
        let scanner = SessionScanner()
        let generation = UUID()
        self.generation = generation
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .seconds(3), leeway: .milliseconds(500))
        timer.setEventHandler { [weak self] in
            let codex = NSRunningApplication.runningApplications(withBundleIdentifier: SessionApp.codex.bundleIdentifier)
            let result = autoreleasepool {
                scanner.scan(codexStarted: codex.compactMap(\.launchDate).min())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == generation else { return }
                self.apply(result)
            }
        }
        self.timer = timer
        timer.resume()
    }

    public func stop() {
        shortcut = nil
        shortcutAvailable = false
        launcher?.close()
        timer?.cancel()
        timer = nil
        generation = UUID()
        entries = []
        unavailable = []
        hasScanned = false
        isMonitoring = false
    }

    public func makeSettingsSections() -> AnyView {
        AnyView(SessionMonitorView(monitor: self))
    }

    @objc private func showLauncher() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isMonitoring else { return }
            if let launcher = self.launcher {
                launcher.presentLauncher()
                return
            }
            let panel = LauncherPanel(title: self.title, size: NSSize(width: 550, height: 400))
            panel.delegate = self
            panel.setLauncherContent(SessionLauncher(monitor: self, panel: panel))
            self.launcher = panel
            panel.presentLauncher()
        }
    }

    public func windowWillClose(_ notification: Notification) {
        guard let panel = notification.object as? LauncherPanel, panel === launcher else { return }
        panel.moveSelection = nil
        panel.openSelection = nil
        panel.contentViewController = nil
        launcher = nil
    }

    func openSession(_ entry: SessionEntry, from panel: LauncherPanel? = nil) {
        guard let link = entry.destination else { return }
        let parent = panel ?? NSApp.keyWindow
        let fromLauncher = panel != nil
        let workspace = NSWorkspace.shared
        guard let application = workspace.urlForApplication(withBundleIdentifier: entry.app.bundleIdentifier) else {
            showOpenError(entry, parent: parent)
            return
        }
        workspace.open([link], withApplicationAt: application, configuration: NSWorkspace.OpenConfiguration()) {
            [weak self, weak panel, weak parent] _, error in
            DispatchQueue.main.async {
                if error != nil {
                    guard !fromLauncher || panel?.isVisible == true else { return }
                    self?.showOpenError(entry, parent: parent)
                } else {
                    panel?.close()
                }
            }
        }
    }

    private func showOpenError(_ entry: SessionEntry, parent: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = "Could not open the session"
        alert.informativeText = "Open \(entry.name) in \(entry.app.rawValue)."
        if let parent, parent.isVisible, parent.attachedSheet == nil {
            alert.beginSheetModal(for: parent)
        } else {
            alert.runModal()
        }
    }

    func apply(_ scan: SessionScan, now: Date = .now) {
        var updated = preferences
        let cutoff = now.addingTimeInterval(-SessionEntry.completionLifetime)
        updated.completed = updated.completed.filter { $0.value.activityAt > cutoff && !scan.observedIDs.contains($0.key) }
        updated.markedDone = updated.markedDone.filter { $0.value.activityAt > cutoff }
        var active: [String: SessionEntry] = [:]
        for entry in scan.entries {
            if entry.status == .completed {
                if updated.markedDone[entry.id]?.revision != entry.revision && entry.activityAt > cutoff {
                    updated.completed[entry.id] = entry
                }
            } else {
                active[entry.id] = entry
            }
        }
        let visible = (Array(active.values) + updated.completed.values).sorted {
            if $0.status.priority != $1.status.priority { return $0.status.priority < $1.status.priority }
            if $0.activityAt != $1.activityAt { return $0.activityAt > $1.activityAt }
            return $0.id < $1.id
        }
        if updated != preferences { preferences = updated }
        if visible != entries { entries = visible }
        if scan.unavailable != unavailable { unavailable = scan.unavailable }
        if !hasScanned { hasScanned = true }
    }

    func markDone(_ entry: SessionEntry) {
        guard entry.status == .completed, entries.contains(entry) else { return }
        var updated = preferences
        updated.markedDone[entry.id] = entry
        updated.completed.removeValue(forKey: entry.id)
        preferences = updated
        entries.removeAll { $0 == entry }
    }

    func setGroup(_ name: String, for entry: SessionEntry, project: Bool) {
        var updated = preferences
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if project {
            updated.projectGroups[entry.workspaceKey] = value.isEmpty ? nil : value
        } else {
            updated.sessionGroups[entry.id] = value.isEmpty ? nil : value
        }
        if updated != preferences { preferences = updated }
    }
}
