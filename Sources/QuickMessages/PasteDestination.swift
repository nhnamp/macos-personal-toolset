import AppKit
import Carbon.HIToolbox

struct PasteDestination {
    let app: NSRunningApplication
    private let field: AXUIElement?

    init?() {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != getpid() else { return nil }
        app = front
        field = Self.focus(front)
    }

    private static func focus(_ app: NSRunningApplication) -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.2)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard (subrole as? String) != "AXSecureTextField" else { return nil }
        // Browser contenteditable regions can expose a generic role.
        var editable: CFTypeRef?
        AXUIElementCopyAttributeValue(element, "AXEditable" as CFString, &editable)
        guard (editable as? Bool) == true ||
              ["AXTextArea", "AXTextField", "AXComboBox"].contains(role as? String ?? "") else { return nil }
        return element
    }

    func activate() { app.activate(options: []) }

    private var stillFocused: Bool {
        guard app.isActive, let field, let current = Self.focus(app) else { return false }
        return app.isActive && CFEqual(current, field)
    }

    // AXSelectedText replaces just the selection, or inserts at a collapsed caret.
    // Never rewrite AXValue, which would replace the whole document.
    private func insert(_ text: String) -> AXError {
        guard let field, stillFocused else { return .invalidUIElement }
        let attribute = kAXSelectedTextAttribute as CFString
        var writable = DarwinBoolean(false)
        let check = AXUIElementIsAttributeSettable(field, attribute, &writable)
        guard check == .success else { return check }
        guard writable.boolValue else { return .attributeUnsupported }
        guard stillFocused else { return .invalidUIElement }
        return AXUIElementSetAttributeValue(field, attribute, text as CFString)
    }

    private func pasteShortcut() -> Bool {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false),
              app.isActive else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(app.processIdentifier)
        up.postToPid(app.processIdentifier)
        return true
    }

    static func deliver(_ text: String, to target: Self?, paste: Bool) {
        guard paste else {
            if !clipboard.copy(text) { NSSound.beep() }
            return
        }

        func attempt(_ remaining: Int) {
            if let target, !target.app.isTerminated, !target.app.isActive, remaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { attempt(remaining - 1) }
                return
            }
            guard let target, deliverInsert(target.insert(text), fallback: {
                target.stillFocused && clipboard.paste(text, canPaste: { target.stillFocused }, send: target.pasteShortcut)
            }) else {
                insertionNotice()
                return
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { attempt(10) }
    }

    private static let clipboard = RestoringClipboard(.general)

    static func deliverInsert(_ result: AXError, fallback: () -> Bool) -> Bool {
        switch result {
        case .success: return true
        case .attributeUnsupported, .notImplemented, .actionUnsupported, .illegalArgument:
            return fallback()
        default:
            // A timeout may mean the app inserted the text but failed to reply.
            return false
        }
    }

    private static func insertionNotice() {
        let label = NSTextField(labelWithString: "Check the field. Reopen and use ⌘C to copy.")
        label.alignment = .center
        let notice = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 48),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        notice.isOpaque = false
        notice.backgroundColor = .clear
        notice.hasShadow = false
        notice.ignoresMouseEvents = true
        notice.level = .popUpMenu
        notice.hidesOnDeactivate = false
        notice.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let background = NSVisualEffectView(frame: notice.frame)
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true
        label.frame = NSRect(x: 0, y: 14, width: 320, height: 20)
        background.addSubview(label)
        notice.contentView = background
        notice.center()
        notice.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { notice.orderOut(nil) }
    }
}
