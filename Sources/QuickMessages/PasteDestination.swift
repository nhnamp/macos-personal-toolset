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

    static func deliver(_ text: String, to target: Self?, paste: Bool, restore: Bool) {
        let board = NSPasteboard.general
        let previous = paste && restore ? snapshot(board) : nil
        board.clearContents()
        guard board.setString(text, forType: .string) else { NSSound.beep(); return }
        let change = board.changeCount
        guard paste else { return }

        func attempt(_ remaining: Int) {
            guard board.changeCount == change else { return }
            guard let target, let field = target.field, !target.app.isTerminated else {
                copiedNotice()
                return
            }
            if !target.app.isActive && remaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { attempt(remaining - 1) }
                return
            }
            guard target.app.isActive, let now = focus(target.app), CFEqual(now, field),
                  target.app.isActive, board.changeCount == change,
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
            else { copiedNotice(); return }
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.postToPid(target.app.processIdentifier)
            up.postToPid(target.app.processIdentifier)
            if let previous {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    guard board.changeCount == change else { return }
                    board.clearContents()
                    if !previous.isEmpty { board.writeObjects(previous) }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { attempt(10) }
    }

    private static func snapshot(_ board: NSPasteboard) -> [NSPasteboardItem]? {
        var copies: [NSPasteboardItem] = []
        for item in board.pasteboardItems ?? [] {
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), copy.setData(data, forType: type) else { return nil }
            }
            copies.append(copy)
        }
        return copies
    }

    private static func copiedNotice() {
        let label = NSTextField(labelWithString: "Message copied. Press ⌘V to paste.")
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
