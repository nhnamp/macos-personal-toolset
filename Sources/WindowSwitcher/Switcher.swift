import AppKit

/// The switch logic. Option-Tab opens the list of the frontmost app's windows.
/// Each Tab moves the selection. When Option goes up, the selected window gets the focus.
final class Switcher {
    private let store: WindowStore
    private let panel = SwitcherPanel()
    /// The app of the switch in progress. It is nil when no switch is in progress.
    private var app: NSRunningApplication?
    private var windows: [SwitcherWindow] = []
    private var selected = 0

    init(store: WindowStore, hotkeys: Hotkeys) {
        self.store = store
        hotkeys.onNext = { [weak self] in self?.next() }
        hotkeys.onOptionUp = { [weak self] in self?.finish() }
    }

    private func next() {
        if app != nil {
            selected = (selected + 1) % windows.count
            panel.select(selected)
            return
        }
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.processIdentifier != getpid() else { return }
        let list = store.windows(of: frontApp)
        guard !list.isEmpty else {
            NSSound.beep()
            return
        }
        // The first window has the focus, so the first Tab selects the window before it in focus order.
        let first = list.count == 1 ? 0 : 1

        // A fast tap: Option is already up when the hot key event arrives.
        // Switch at once. Do not show the panel, because no Option release comes to close it.
        guard Hotkeys.isOptionDown else {
            Focus.focus(list[first], of: frontApp)
            return
        }

        app = frontApp
        windows = list
        selected = first
        panel.show(titles: list.map(\.title), icon: frontApp.icon, selected: first)
        store.searchIfNeeded(for: frontApp) { [weak self] in self?.reload() }
    }

    deinit { panel.hide() }

    /// Adds the windows that the background search found. The selection stays on the same window.
    private func reload() {
        guard let app, !windows.isEmpty else { return }
        let current = windows[selected]
        let list = store.windows(of: app)
        guard !list.isEmpty else { return }
        windows = list
        selected = list.firstIndex { isSame($0, current) } ?? min(selected, list.count - 1)
        panel.show(titles: list.map(\.title), icon: app.icon, selected: selected)
    }

    private func finish() {
        guard let app, !windows.isEmpty else { return }
        let target = windows[selected]
        self.app = nil
        windows = []
        panel.hide()
        Focus.focus(target, of: app)
    }

    private func isSame(_ a: SwitcherWindow, _ b: SwitcherWindow) -> Bool {
        if let idA = a.windowId, let idB = b.windowId { return idA == idB }
        return CFEqual(a.element, b.element)
    }
}
