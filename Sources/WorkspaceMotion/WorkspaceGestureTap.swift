import AppKit
import ToolsetCore

final class WorkspaceGestureTap {
    static var isSupported: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27 }

    private static let dockControl: UInt32 = 30
    var missionControlEnabled = false
    var spacesEnabled = false
    var missionControlVelocity = 200.0
    var spacesVelocity = 80.0

    var isRunning: Bool { tap != nil }
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    func start() {
        guard Self.isSupported, tap == nil,
              let port = CGEvent.tapCreate(
                  tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                  eventsOfInterest: 1 << Self.dockControl, callback: Self.callback,
                  userInfo: Unmanaged.passUnretained(self).toOpaque()
              ), let runLoopSource = CFMachPortCreateRunLoopSource(nil, port, 0)
        else { return }

        tap = port
        source = runLoopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    private static let callback: CGEventTapCallBack = { _, type, event, info in
        guard let info else { return .passUnretained(event) }
        let owner = Unmanaged<WorkspaceGestureTap>.fromOpaque(info).takeUnretainedValue()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput, let tap = owner.tap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        guard type.rawValue == dockControl, let replacement = owner.accelerated(event) else {
            return .passUnretained(event)
        }
        return .passRetained(replacement)
    }

    private func accelerated(_ event: CGEvent) -> CGEvent? {
        guard let release = DockSwipeRelease(event),
              abs(release.progress) > 0.025, abs(release.velocity) > 0.2,
              release.progress.sign == release.velocity.sign
        else { return nil }

        let horizontal = release.axis == .horizontal
        let speed = horizontal ? spacesVelocity : missionControlVelocity
        guard horizontal ? spacesEnabled : missionControlEnabled,
              abs(release.velocity) < speed else { return nil }

        let naturalScrolling = CFPreferencesCopyAppValue(
            "com.apple.swipescrolldirection" as CFString, kCFPreferencesAnyApplication
        ) as? Bool ?? true

        switch release.axis {
        case .horizontal:
            let direction = ((release.progress < 0) == naturalScrolling) ? 1 : -1
            guard let location = CGEvent(source: nil)?.location,
                  hasAdjacentSpace(direction: direction, at: location) else { return nil }
        case .vertical:
            let opensMissionControl = (release.progress > 0) == naturalScrolling
            guard opensMissionControl || isMissionControlVisible() else { return nil }
        }

        return release.replacingVelocity(with: release.velocity < 0 ? -speed : speed)
    }

    private func hasAdjacentSpace(direction: Int, at location: CGPoint) -> Bool {
        guard let connection = PrivateAPIs.mainWindowServerConnection,
              let copySpaces = PrivateAPIs.copyManagedDisplaySpaces,
              let displays = copySpaces(connection())?.takeRetainedValue() as? [[String: Any]]
        else { return false }

        var displayID: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(location, 1, &displayID, &count) == .success, count == 1,
              let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue()
        else { return false }

        let identifier = CFUUIDCreateString(nil, uuid) as String
        let matchedDisplay = displays.first { ($0["Display Identifier"] as? String) == identifier }
        let sharedDisplay = displays.count == 1 && displays.first?["Display Identifier"] as? String == "Main"
        guard let display = matchedDisplay ?? (sharedDisplay ? displays.first : nil),
              let current = (display["Current Space"] as? [String: Any])?["id64"] as? NSNumber,
              let ordered = display["Spaces"] as? [[String: Any]],
              let index = ordered.firstIndex(where: { ($0["id64"] as? NSNumber) == current })
        else { return false }

        return ordered.indices.contains(index + direction)
    }

    private func isMissionControlVisible() -> Bool {
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
                as? [[String: Any]]
        else { return false }
        return windows.contains {
            guard ($0[kCGWindowOwnerName as String] as? String) == "WindowManager" else { return false }
            if let name = $0[kCGWindowName as String] as? String { return name == "Spaces Bar" }
            // Window names can be redacted without Screen Recording access.
            // On macOS 27 WindowManager renders the Spaces Bar at layer 14.
            return ($0[kCGWindowLayer as String] as? Int) == 14
        }
    }
}
