import AppKit
import SwiftUI
import ToolsetCore

public final class QuickMessages: NSObject, ObservableObject, ToolsetFeature, NSWindowDelegate {
    public let id = "quick-messages"
    public let title = "Quick Messages"
    public let needsAccessibility = false
    private let library = MessageLibrary()
    private let manage: () -> Void
    private var panel: LauncherPanel?
    let shortcut = FeatureShortcut(.messages)
    private var enabled = false
    private var destination: PasteDestination?

    public init(manage: @escaping () -> Void) { self.manage = manage }

    public func start() {
        enabled = true
        shortcut.start { [weak self] in self?.showLauncher() }
    }

    public func stop() {
        enabled = false
        shortcut.stop()
        destination = nil
        panel?.close()
    }

    public func makeSettingsSections() -> AnyView {
        AnyView(MessageSettings(library: library, feature: self))
    }

    public func showLauncher() {
        DispatchQueue.main.async { [weak self] in self?.toggle() }
    }

    private func toggle() {
        guard enabled else { return }
        if let panel {
            if panel.attachedSheet == nil { panel.close() }
            return
        }
        destination = PasteDestination()
        let window = LauncherPanel(title: title, size: NSSize(width: 820, height: 480))
        window.delegate = self
        window.setLauncherContent(MessageLauncher(library: library, panel: window, use: { [weak self] item, paste in
            self?.use(item, paste: paste)
        }, manage: { [weak self] in
            self?.destination = nil
            self?.panel?.close()
            self?.manage()
        }))
        panel = window
        window.presentLauncher()
    }

    public func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? LauncherPanel, window === panel else { return }
        if NSApp.isActive { destination?.activate() }
        destination = nil
        window.command = nil
        window.moveSelection = nil
        window.openSelection = nil
        window.contentViewController = nil
        panel = nil
    }

    private func use(_ item: Message, paste: Bool) {
        let target = destination
        var used = item
        used.lastUsed = Date()
        library.save(used)
        panel?.close()
        PasteDestination.deliver(item.content, to: target, paste: paste)
    }
}
