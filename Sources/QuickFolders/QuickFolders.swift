import AppKit
import Carbon.HIToolbox
import SwiftUI
import ToolsetCore

public final class QuickFolders: NSObject, ToolsetFeature, ObservableObject, NSWindowDelegate {
    public let id = "quick-folders"
    public let title = "Quick Folders"
    public let needsAccessibility = false

    public var isReady: Bool { shortcut != nil }

    private let library = FolderLibrary()
    private let manage: () -> Void
    private var panel: LauncherPanel?
    private var isEnabled = false
    private var shortcut: GlobalShortcut?
    @Published private var shortcutAvailable = false

    public init(manage: @escaping () -> Void) {
        self.manage = manage
    }

    public func start() {
        isEnabled = true
        shortcut = GlobalShortcut(keyCode: UInt32(kVK_ANSI_F), modifiers: UInt32(cmdKey | optionKey),
                                  signature: 0x5146_4C44) { [weak self] in
            self?.showLauncher()
        }
        shortcutAvailable = shortcut != nil
    }

    public func stop() {
        isEnabled = false
        shortcut = nil
        shortcutAvailable = false
        panel?.close()
    }

    public func makeSettingsSections() -> AnyView {
        AnyView(QuickFoldersSettings(library: library, shortcutAvailable: shortcutAvailable))
    }

    @objc public func showLauncher() {
        DispatchQueue.main.async { [weak self] in self?.presentLauncher() }
    }

    private func presentLauncher() {
        guard isEnabled else { return }
        if let panel {
            if panel.attachedSheet == nil { panel.close() }
            return
        }
        let panel = LauncherPanel(title: title, size: NSSize(width: 560, height: 380))
        panel.delegate = self
        panel.setLauncherContent(FolderLauncher(
            search: FolderSearch(library), panel: panel, open: { [weak self] in self?.open($0) },
            manage: { [weak self] in
                self?.panel?.close()
                self?.manage()
            }
        ))
        self.panel = panel
        panel.presentLauncher()
    }

    public func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? LauncherPanel, closing === panel else { return }
        closing.command = nil
        closing.openSelection = nil
        closing.moveSelection = nil
        closing.contentViewController = nil
        panel = nil
    }

    private func open(_ folder: SavedFolder) {
        guard let panel else { return }
        let url = folder.resolve()
        let workspace = NSWorkspace.shared
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue,
           workspace.open(url) {
            if url.path != folder.path {
                var updated = folder
                updated.setLocation(url)
                library.save(updated)
            }
            panel.close()
        } else {
            let alert = NSAlert()
            alert.messageText = "Could not open \(folder.name)"
            alert.informativeText = "Choose its current location in Quick Folders settings."
            alert.addButton(withTitle: "OK")
            alert.beginSheetModal(for: panel)
        }
    }
}
