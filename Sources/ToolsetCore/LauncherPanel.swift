import AppKit
import Carbon.HIToolbox
import SwiftUI

package final class LauncherPanel: NSPanel {
    package var moveSelection: ((Int) -> Void)?
    package var openSelection: (() -> Void)?

    package var command: ((String) -> Bool)?

    package override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if attachedSheet == nil, event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
           let key = event.charactersIgnoringModifiers,
           !(key == "c" && ((firstResponder as? NSTextView)?.selectedRange().length ?? 0) > 0),
           command?(key) == true { return true }
        return super.performKeyEquivalent(with: event)
    }

    private var isClosing = false

    private let launcherSize: NSSize
    package init(title: String, size: NSSize) {
        launcherSize = size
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

    package override var canBecomeKey: Bool { true }

    package func setLauncherContent<Content: View>(_ content: Content) {
        let radius: CGFloat = 26
        let host = NSHostingController(rootView: content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .controlBackgroundColor).ignoresSafeArea())
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.28), lineWidth: 1)
                    .allowsHitTesting(false)
            })
        host.sizingOptions = []
        host.view.wantsLayer = true
        host.view.layer?.cornerCurve = .continuous
        host.view.layer?.cornerRadius = radius
        host.view.layer?.masksToBounds = true
        let origin = frame.origin
        contentViewController = host
        setFrame(NSRect(origin: origin, size: launcherSize), display: false)
    }

    package func resizeResults(height: CGFloat?) {
        let next = height ?? launcherSize.height
        guard frame.height != next else { return }
        setFrame(NSRect(x: frame.minX, y: frame.maxY - next, width: launcherSize.width, height: next), display: true)
    }

    package func presentLauncher() {
        presentInFront()
    }

    package override func close() {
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

    package override func sendEvent(_ event: NSEvent) {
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
