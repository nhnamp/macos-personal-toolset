import AppKit

enum DockMotion {
    private static let domain = "com.apple.dock" as CFString
    private static let backupKey = "WorkspaceMotion.previousDockTiming"
    private static let delayKey = "autohide-delay"
    private static let durationKey = "autohide-time-modifier"
    private static let keys = [delayKey, durationKey]
    private static let durations: [MotionSpeed: Double] = [.low: 0.65, .medium: 0.42, .high: 0.24]

    static var speed: MotionSpeed {
        CFPreferencesAppSynchronize(domain)
        guard matches(preference(delayKey), 0) else { return .off }
        return durations.first { matches(preference(durationKey), $0.value) }?.key ?? .off
    }

    static func setSpeed(_ speed: MotionSpeed) -> Bool {
        let current = self.speed
        guard speed != current || (speed == .off && UserDefaults.standard.object(forKey: backupKey) != nil)
        else { return true }

        let timing: [String: Double]? = durations[speed].map { [delayKey: 0, durationKey: $0] }
        let currentTiming: [String: Double] = durations[current].map { [delayKey: 0, durationKey: $0] } ?? [:]
        let defaults = UserDefaults.standard
        let before = keys.reduce(into: [String: CFPropertyList]()) { values, key in
            values[key] = preference(key)
        }
        let backup = defaults.dictionary(forKey: backupKey)
        if let timing {
            // Retain the original value for settings we already control, even
            // if another program changed just one of the two timings.
            var previous: [String: Any] = [:]
            for key in keys {
                if let original = currentTiming[key], matches(before[key], original) {
                    previous[key] = backup?[key]
                } else {
                    previous[key] = before[key]
                }
            }
            defaults.set(previous, forKey: backupKey)
            for (key, expected) in timing { write(expected as NSNumber, key) }
            guard synchronizeAndRestart(restoring: before) else {
                defaults.set(backup, forKey: backupKey)
                return false
            }
        } else {
            for (key, expected) in currentTiming where matches(before[key], expected) {
                // An older build may already have applied the timing. Without
                // a saved value, remove its override to restore macOS timing.
                write(backup?[key] as AnyObject?, key)
            }
            guard synchronizeAndRestart(restoring: before) else { return false }
            defaults.removeObject(forKey: backupKey)
        }
        return true
    }

    private static func matches(_ value: CFPropertyList?, _ expected: Double) -> Bool {
        // The defaults command stores timing as Float, while NSNumber may use Double.
        (value as? NSNumber)?.floatValue == Float(expected)
    }

    private static func preference(_ key: String) -> CFPropertyList? {
        CFPreferencesCopyValue(key as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private static func write(_ value: CFPropertyList?, _ key: String) {
        CFPreferencesSetValue(key as CFString, value, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private static func synchronizeAndRestart(restoring before: [String: CFPropertyList]) -> Bool {
        if CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost),
           NSRunningApplication.runningApplications(withBundleIdentifier: domain as String)
            .allSatisfy({ kill($0.processIdentifier, SIGTERM) == 0 || errno == ESRCH }) {
            return true
        }

        for key in keys { write(before[key], key) }
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return false
    }
}
