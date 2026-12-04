import AppKit
import SwiftUI
import ToolsetCore

/// Option-Tab lists the windows of the frontmost app on all Spaces. The release of Option focuses the selected window.
/// Command-Tab still changes the app, as before. This feature was the separate app OptionTab.
public final class WindowSwitcher: NSObject, ObservableObject, ToolsetFeature {
    public let id = "window-switcher"
    public let title = "Window Switcher"
    public let needsAccessibility = true

    private let focus: FocusTracker
    private let store = WindowStore()
    private let hotkeys = Hotkeys()
    private var switcher: Switcher?
    private var lastPid: pid_t?
    private var isRunning = false

    /// The host passes the toolset's shared focus tracker.
    public init(focus: FocusTracker) {
        self.focus = focus
        super.init()
        focus.subscribe { [weak self] window in self?.focusChanged(to: window) }
    }

    public func start() {
        guard !isRunning else { return }
        // The event tap for the Option release needs the Accessibility permission.
        guard hotkeys.start() else {
            NSLog("Window Switcher: could not start Option-Tab")
            return
        }
        isRunning = true
        switcher = Switcher(store: store, hotkeys: hotkeys)
        focus.start()
    }

    public func stop() {
        guard isRunning else { return }
        hotkeys.stop()
        switcher = nil
        focus.stop()
        lastPid = nil
        isRunning = false
    }

    public func makeSettingsSections() -> AnyView {
        AnyView(Section {
            LabeledContent("Open the list, next window", value: "⌥ Tab")
        })
    }

    /// Records the focus order, and searches the windows on other Spaces when the user changes the app.
    /// The search runs now, so the windows are ready before the next Option-Tab.
    private func focusChanged(to window: FocusedWindow) {
        guard isRunning, window.pid != getpid() else { return }
        if window.windowID != 0 {
            store.noteFocused(pid: window.pid, windowId: window.windowID)
        }
        guard window.pid != lastPid, let app = NSRunningApplication(processIdentifier: window.pid) else { return }
        lastPid = window.pid
        store.searchIfNeeded(for: app) {}
    }
}
