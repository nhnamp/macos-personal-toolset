import AppKit
import ApplicationServices
import HiDPI
import KeyboardLock
import Mouse
import QuickFolders
import SessionMonitor
import SwiftUI
import ToolsetCore
import WindowSwitcher
import WorkspaceMotion

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let focus = FocusTracker()
    private let displays = DisplayWatcher()
    private let settingsSelection = SettingsSelection()
    private lazy var quickFolders = QuickFolders { [weak self] in
        self?.openQuickFoldersSettings()
    }
    private let sessionMonitor = SessionMonitor()
    private lazy var registry = FeatureRegistry(features: [
        HiDPI(watcher: displays),
        WindowSwitcher(focus: focus),
        Mouse(),
        WorkspaceMotion(),
        KeyboardLock(),
        quickFolders,
        sessionMonitor,
    ])
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A frozen app must not freeze the toolset. Each Accessibility call waits 0.5 s at most.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
        setUpStatusItem()
        installMainMenu()
        registry.startAll()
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
        menu.autoenablesItems = false
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(NSMenuItem(title: "Quit Toolset", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        status.menu = menu
        statusItem = status
    }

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
        window.setContentSize(NSSize(width: 720, height: 520))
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
