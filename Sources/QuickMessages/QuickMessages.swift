import AppKit
import SwiftUI
import Carbon.HIToolbox
import ToolsetCore

public final class QuickMessages: NSObject, ObservableObject, ToolsetFeature, NSWindowDelegate {
    public let id = "quick-messages"
    public let title = "Quick Messages"
    public let needsAccessibility = false
    private let library = MessageLibrary()
    private let manage: () -> Void
    private var panel: LauncherPanel?
    private var shortcut: GlobalShortcut?
    private var enabled = false
    private var destination: PasteDestination?
    @Published private(set) var available = false

    public init(manage: @escaping () -> Void) { self.manage = manage }

    enum Key: String, CaseIterable {
        case x = "X", j = "J", b = "B"
        var code: Int {
            switch self {
            case .x: return kVK_ANSI_X
            case .j: return kVK_ANSI_J
            case .b: return kVK_ANSI_B
            }
        }
    }

    @Published var key = Key(rawValue: UserDefaults.standard.string(forKey: "QuickMessages.key") ?? "") ?? .x {
        didSet {
            UserDefaults.standard.set(key.rawValue, forKey: "QuickMessages.key")
            if enabled { start() }
        }
    }

    public func start() {
        enabled = true
        shortcut = nil
        shortcut = GlobalShortcut(keyCode: UInt32(key.code), modifiers: UInt32(cmdKey | optionKey),
                                  signature: 0x514D5347) { [weak self] in self?.showLauncher() }
        available = shortcut != nil
    }

    public func stop() {
        enabled = false
        shortcut = nil
        available = false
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
        PasteDestination.deliver(item.content, to: target, paste: paste,
                                 restore: UserDefaults.standard.bool(forKey: "QuickMessages.restore"))
    }
}
