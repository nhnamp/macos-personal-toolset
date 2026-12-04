import AppKit

enum DockMotion {
    private static let domain = "com.apple.dock" as CFString
    private static let backupKey = "WorkspaceMotion.previousDockTiming"
    private static let timing: [String: Double] = [
        "autohide-delay": 0,
        "autohide-time-modifier": 0.24,
    ]

    static var isEnabled: Bool {
        CFPreferencesAppSynchronize(domain)
        return timing.allSatisfy { key, expected in matches(preference(key), expected) }
    }

    static func setEnabled(_ enabled: Bool) -> Bool {
        let currentlyEnabled = isEnabled
        guard enabled != currentlyEnabled || (!enabled && UserDefaults.standard.object(forKey: backupKey) != nil)
        else { return true }

        let defaults = UserDefaults.standard
        let before = timing.keys.reduce(into: [String: CFPropertyList]()) { values, key in
            values[key] = preference(key)
        }
        let backup = defaults.dictionary(forKey: backupKey)
        if enabled {
            // Retain the original value for settings we already control, even
            // if another program changed just one of the two timings.
            var previous: [String: Any] = [:]
            for (key, expected) in timing {
                if let backup, matches(before[key], expected) {
                    previous[key] = backup[key]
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
            for (key, expected) in timing where matches(before[key], expected) {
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

        for key in timing.keys { write(before[key], key) }
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return false
    }
}
