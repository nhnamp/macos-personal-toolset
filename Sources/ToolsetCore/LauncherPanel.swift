import AppKit
import Carbon.HIToolbox
import SwiftUI

public final class LauncherPanel: NSPanel {
    public var moveSelection: ((Int) -> Void)?
    public var openSelection: (() -> Void)?

    private var isClosing = false

    public init(title: String, size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                   backing: .buffered, defer: false)
        self.title = title
        level = .floating
        collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2))
        }

        let notifications = NotificationCenter.default
        notifications.addObserver(self, selector: #selector(windowResignedKey(_:)),
                                  name: NSWindow.didResignKeyNotification, object: nil)
        notifications.addObserver(self, selector: #selector(appResignedActive),
                                  name: NSApplication.didResignActiveNotification, object: NSApp)
    }

    public override var canBecomeKey: Bool { true }

    public func setLauncherContent<Content: View>(_ content: Content) {
        contentViewController = NSHostingController(rootView: content
            .background(.background)
            .clipShape(RoundedRectangle(cornerRadius: 14)))
    }

    public func presentLauncher() {
        presentInFront()
    }

    public override func close() {
        guard !isClosing else { return }
        isClosing = true
        if let attachedSheet { endSheet(attachedSheet, returnCode: .cancel) }
        super.close()
    }

    @objc private func appResignedActive() {
        closeWhenUnfocused()
    }

    @objc private func windowResignedKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, contains(window) else { return }
        closeWhenUnfocused()
    }

    private func closeWhenUnfocused() {
        // Give AppKit time to transfer focus between the panel and an attached sheet.
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(80)) { [weak self] in
            guard let self, self.isVisible, !self.isClosing else { return }
            if NSApp.isActive, self.isKeyWindow || NSApp.keyWindow.map(self.contains) == true { return }
            self.close()
        }
    }

    private func contains(_ window: NSWindow) -> Bool {
        if window === self || window === attachedSheet { return true }
        if let owner = window.sheetParent ?? window.parent { return contains(owner) }
        return false
    }

    public override func sendEvent(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        if event.type == .keyDown && modifiers.isEmpty && !composing && attachedSheet == nil {
            switch Int(event.keyCode) {
            case kVK_Escape: close()
            case kVK_DownArrow: moveSelection?(1)
            case kVK_UpArrow: moveSelection?(-1)
            case kVK_Return, kVK_ANSI_KeypadEnter: openSelection?()
            default: super.sendEvent(event)
            }
            return
        }
        super.sendEvent(event)
    }
}
