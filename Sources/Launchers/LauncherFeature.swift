import SwiftUI
import Carbon.HIToolbox
import ToolsetCore

public final class LauncherFeature: NSObject, ToolsetFeature, NSWindowDelegate, ObservableObject {
    public enum Kind: String { case applications, clipboard }
    private let kind: Kind
    private var panel: LauncherPanel?
    private var key: GlobalShortcut?
    private var target: NSRunningApplication?
    private let catalog = Catalog()
    private let history = History()
    @Published private var conflict = false
    private var enabled = false
    public var id: String { kind.rawValue }
    public var title: String { kind == .clipboard ? "Clipboard History" : "App Launcher" }
    public var summary: String? {
        kind == .clipboard ? "⌘⇧V · Save up to 100 copied texts and images locally for seven days." : "⌘ Space · Search installed applications."
    }
    public let needsAccessibility = false

    public init(_ kind: Kind) {
        self.kind = kind
        super.init()
        if kind == .clipboard { history.update() }
    }

    public func start() {
        enabled = true
        register()
        if kind == .clipboard { history.start() } else { catalog.refresh() }
    }

    private func register() {
        let clips = kind == .clipboard
        key = GlobalShortcut(keyCode: UInt32(clips ? kVK_ANSI_V : kVK_Space),
                             modifiers: UInt32(clips ? cmdKey | shiftKey : cmdKey),
                             signature: clips ? 0x434C4950 : 0x41505053) { [weak self] in self?.show() }
        conflict = key == nil
    }

    public func stop() {
        enabled = false
        key = nil
        panel?.close()
        if kind == .clipboard { history.stop() }
    }

    public func makeSettingsSections() -> AnyView { AnyView(Options(feature: self, history: history)) }

    private struct Options: View {
        @ObservedObject var feature: LauncherFeature
        @ObservedObject var history: History
        @State var confirming = false
        var body: some View {
            Section {
                if feature.conflict {
                    Text("Shortcut unavailable. Release it in Spotlight or another app, then retry.")
                    Button("Retry Shortcut") { feature.register() }
                }
                if feature.kind == .clipboard {
                    Text("Allow clipboard access to record copies and Accessibility to paste. Sensitive items without a privacy marker may be saved.")
                    if let error = history.error { Text(error) }
                    Button("Clear History…", role: .destructive) { confirming = true }
                        .confirmationDialog("Delete all saved clipboard entries?", isPresented: $confirming) {
                            Button("Clear History", role: .destructive) { history.update(clear: true) }
                        }
                }
            }
        }
    }

    public func show() {
        DispatchQueue.main.async { [weak self] in self?.toggle() }
    }

    private func toggle() {
        guard enabled else { return }
        if let panel { panel.close(); return }
        let clips = kind == .clipboard
        let window = LauncherPanel(title: title, size: NSSize(width: clips ? 820 : 600, height: 460))
        panel = window
        window.delegate = self
        if clips {
            target = NSWorkspace.shared.frontmostApplication
            history.update()
            window.setLauncherContent(HistoryView(history: history, panel: window) { [weak self] clip in
                guard let self else { return }
                let app = self.target
                self.panel?.close()
                self.history.paste(clip, into: app)
            })
        } else {
            catalog.refresh()
            window.setLauncherContent(AppSearch(catalog: catalog, panel: window))
        }
        window.presentLauncher()
    }

    public func windowWillClose(_ notification: Notification) {
        if NSApp.isActive { target?.activate() }
        target = nil
        panel?.moveSelection = nil
        panel?.openSelection = nil
        panel?.contentViewController = nil
        panel = nil
    }
}
