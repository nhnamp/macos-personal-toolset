import AppKit
import HiDPI
import KeyboardLock
import Launchers
import Mouse
import Notes
import QuickFolders
import QuickMessages
import SwiftUI
import ToolsetCore
import WorkspaceMotion

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let applications = LauncherFeature(.applications)
    private let history = LauncherFeature(.clipboard)
    private let notes = Notes()
    private let keyboard = KeyboardLock()
    private let motion = WorkspaceMotion()
    private let displays = DisplayWatcher()
    private let settingsSelection = SettingsSelection()
    private lazy var quickFolders = QuickFolders { [weak self] in
        self?.openQuickFoldersSettings()
    }
    private lazy var messages = QuickMessages { [weak self] in
        self?.settingsSelection.id = "quick-messages"
        self?.openSettings()
    }
    private lazy var registry = FeatureRegistry(features: [
        HiDPI(watcher: displays),
        Mouse(),
        motion,
        keyboard,
        notes,
        applications, history,
        quickFolders,
        messages,
    ])
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        notes.settings = { [weak self] in
            self?.settingsSelection.id = "notes"
            self?.openSettings()
        }
        setUpStatusItem()
        installMainMenu()
        motion.permissionNeedsChanged = { [weak self] in self?.registry.refreshPermissions() }
        registry.refreshPermissions()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        registry.refreshPermissions()
    }

    /// Opening the app again (from Spotlight or Raycast) shows the settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    private func setUpStatusItem() {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = ToolsetGlyph.menuBarImage
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        menuNeedsUpdate(menu)
        status.menu = menu
        statusItem = status
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        notes.savePendingChanges() ? .terminateNow : .terminateCancel
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if registry.isOn(notes) {
            menu.addItem(item("New Note", #selector(newNote)))
            menu.addItem(item("Show Notes", #selector(showNotes)))
        }
        if registry.isOn(applications) { menu.addItem(item(applications.title, #selector(showApplications))) }
        if registry.isOn(history) { menu.addItem(item(history.title, #selector(showHistory))) }
        if registry.isOn(quickFolders) {
            menu.addItem(item("Quick Folders", #selector(showFolders)))
        }
        if registry.isOn(messages) { menu.addItem(item("Quick Messages", #selector(showMessages))) }
        if registry.isOn(keyboard) && registry.isTrusted {
            menu.addItem(item("Lock Keyboard", #selector(lockKeyboard)))
        }
        if menu.items.count > 0 { menu.addItem(.separator()) }
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(NSMenuItem(title: "Quit Toolset", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func newNote() { notes.newNote() }
    @objc private func showNotes() { notes.showLast() }
    @objc private func showApplications() { applications.show() }
    @objc private func showHistory() { history.show() }
    @objc private func showFolders() { quickFolders.showLauncher() }
    @objc private func showMessages() { messages.showLauncher() }
    @objc private func lockKeyboard() { keyboard.lockNow() }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func openQuickFoldersSettings() {
        settingsSelection.id = quickFolders.id
        openSettings()
    }

    @objc private func openSettings() {
        registry.refreshPermissions()
        if settingsWindow == nil {
            settingsWindow = makeSettingsWindow()
        }
        // While Settings is open, Toolset is a regular app: it has a Dock icon and a Command-Tab entry.
        NSApp.setActivationPolicy(.regular)
        // Raise the window after the status menu has finished tracking.
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.settingsWindow else { return }
            window.presentInFront()
        }
    }

    /// Without the Settings window, Toolset lives in the menu bar only.
    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === settingsWindow else { return }
        settingsWindow = nil
        NSApp.setActivationPolicy(.accessory)
    }

    /// The app menu shows only while Settings is open. Command-W closes the window, Command-Q quits.
    private func installMainMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(item("Settings…", #selector(openSettings), key: ","))
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit Toolset", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let mainMenu = NSMenu()
        for submenu in [appMenu, editMenu] {
            let menuItem = NSMenuItem()
            menuItem.submenu = submenu
            mainMenu.addItem(menuItem)
        }
        NSApp.mainMenu = mainMenu
    }

    /// An AppKit split view with a sidebar item gives the flat look of System Settings:
    /// a floating sidebar, no divider line, and no line under the title bar.
    /// SwiftUI `NavigationSplitView` in a plain window draws both lines.
    private func makeSettingsWindow() -> NSWindow {
        let selection = settingsSelection
        let sidebar = NSSplitViewItem(sidebarWithViewController: hosting(SettingsSidebar(registry: registry, selection: selection)))
        sidebar.canCollapse = false
        sidebar.minimumThickness = 200
        sidebar.maximumThickness = 200
        let detailView = SettingsDetail(registry: registry, selection: selection) { [weak self] title in
            self?.settingsWindow?.title = title
        }
        let detail = NSSplitViewItem(viewController: hosting(detailView))
        detail.titlebarSeparatorStyle = .none
        let split = NSSplitViewController()
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(detail)

        let window = NSWindow(contentViewController: split)
        window.title = registry.features.first { $0.id == selection.id }?.title ?? "General"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbar = NSToolbar(identifier: "ToolsetSettings")
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none
        window.setContentSize(NSSize(width: 760, height: 560))
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setFrameAutosaveName("ToolsetSettings")
        window.center()
        return window
    }

    /// The split view sets the size. The SwiftUI view must not resize the window.
    private func hosting<Content: View>(_ view: Content) -> NSHostingController<Content> {
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = []
        return controller
    }
}
