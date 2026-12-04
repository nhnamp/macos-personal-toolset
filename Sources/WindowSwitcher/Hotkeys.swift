import AppKit
import Carbon.HIToolbox

/// The global keyboard input of the switcher.
///
/// A Carbon hot key catches Option-Tab.
/// A listen-only event tap reports when the Option key goes up.
/// Both keep working while a password field has Secure Input on.
final class Hotkeys {
    var onNext: (() -> Void)?
    var onOptionUp: (() -> Void)?

    /// True while the user holds the Option key.
    static var isOptionDown: Bool {
        CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate)
    }

    fileprivate static let signature: OSType = 0x4F54_4142 // "OTAB"
    private var tabHotKey: EventHotKeyRef?
    private var eventTap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var handler: EventHandlerRef?

    /// Returns false if the event tap or the shortcut cannot be registered.
    func start() -> Bool {
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(1 << CGEventType.flagsChanged.rawValue),
            callback: flagsChanged,
            userInfo: refcon) else { return false }
        eventTap = tap
        tapSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        guard InstallEventHandler(GetApplicationEventTarget(), hotKeyPressed, 1, &spec, refcon, &handler) == noErr else {
            stop()
            return false
        }
        tabHotKey = registerTab()
        guard tabHotKey != nil else {
            stop()
            return false
        }
        return true
    }

    /// Releases Option-Tab and the event tap.
    func stop() {
        if let tabHotKey { UnregisterEventHotKey(tabHotKey) }
        tabHotKey = nil
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tapSource = nil
        if let eventTap { CFMachPortInvalidate(eventTap) }
        eventTap = nil
    }

    private func registerTab() -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let status = RegisterEventHotKey(UInt32(kVK_Tab), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &ref)
        if status != noErr {
            NSLog("Window Switcher: RegisterEventHotKey failed for Option-Tab, status \(status)")
        }
        return ref
    }

    fileprivate func handleFlags(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // macOS can turn off an event tap. Turn it on again.
            if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
            return
        }
        if type == .flagsChanged, !event.flags.contains(.maskAlternate) {
            onOptionUp?()
        }
    }
}

private func hotKeyPressed(_ handler: EventHandlerCallRef?, _ event: EventRef?, _ refcon: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event, let refcon else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, id.signature == Hotkeys.signature, id.id == 1 else { return OSStatus(eventNotHandledErr) }
    Unmanaged<Hotkeys>.fromOpaque(refcon).takeUnretainedValue().onNext?()
    return noErr
}

private func flagsChanged(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent, _ refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if let refcon {
        Unmanaged<Hotkeys>.fromOpaque(refcon).takeUnretainedValue().handleFlags(type, event)
    }
    return Unmanaged.passUnretained(event)
}
