import Carbon.HIToolbox

public final class GlobalShortcut {
    fileprivate let signature: OSType
    fileprivate let action: () -> Void
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?

    public init?(keyCode: UInt32, modifiers: UInt32, signature: OSType, action: @escaping () -> Void) {
        self.signature = signature
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        guard InstallEventHandler(target, shortcutPressed, 1, &spec,
                                  Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr else { return nil }
        let id = EventHotKeyID(signature: signature, id: 1)
        guard RegisterEventHotKey(keyCode, modifiers, id, target, UInt32(kEventHotKeyExclusive), &key) == noErr else { return nil }
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

private func shortcutPressed(_ handler: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event, let context else { return OSStatus(eventNotHandledErr) }
    let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
    var id = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, id.signature == shortcut.signature, id.id == 1 else { return OSStatus(eventNotHandledErr) }
    shortcut.action()
    return noErr
}
