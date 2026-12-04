import AppKit

public extension NSWindow {
    /// Makes a Toolset window visible and gives it keyboard focus.
    func presentInFront() {
        if NSApp.isHidden { NSApp.unhide(nil) }
        if isMiniaturized { deminiaturize(nil) }
        NSApp.activate()
        orderFrontRegardless()
        makeKeyAndOrderFront(nil)
        if !NSApp.isActive, let windowID = CGWindowID(exactly: windowNumber),
           let getProcessForPID = PrivateAPIs.getProcessForPID,
           let setFrontProcess = PrivateAPIs.setFrontProcess {
            // A shortcut or status menu click can leave cooperative activation pending.
            var process = ProcessSerialNumber()
            if getProcessForPID(getpid(), &process) == noErr {
                let userGenerated: UInt32 = 0x200
                _ = setFrontProcess(&process, windowID, userGenerated)
            }
        }
    }
}
