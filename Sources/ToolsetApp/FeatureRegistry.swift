import AppKit
import ApplicationServices
import ToolsetCore

/// The list of features and the on/off state of each one.
/// A new feature is one more entry in the `features` array of `AppDelegate`.
final class FeatureRegistry: ObservableObject {
    let features: [ToolsetFeature]
    @Published private(set) var isTrusted = AXIsProcessTrusted()
    private var permissionTimer: Timer?
    private var requested = false
    private var running: Set<String> = []

    init(features: [ToolsetFeature]) {
        self.features = features
    }

    func isOn(_ feature: ToolsetFeature) -> Bool {
        guard feature.showsEnableToggle else { return true }
        return UserDefaults.standard.object(forKey: key(feature)) as? Bool ?? (feature.id != "clipboard")
    }

    func setOn(_ feature: ToolsetFeature, _ on: Bool) {
        objectWillChange.send()
        UserDefaults.standard.set(on, forKey: key(feature))
        refreshPermissions()
    }

    func refreshPermissions(fast: Bool = false) {
        let trusted = AXIsProcessTrusted()
        if trusted != isTrusted { isTrusted = trusted }
        var waiting = false
        for feature in features {
            let enabled = isOn(feature)
            let blocked = feature.needsAccessibility && !trusted
            if enabled && blocked { waiting = true }
            if enabled && !blocked {
                if !running.contains(feature.id) || !feature.isReady {
                    feature.start()
                    if feature.isReady { running.insert(feature.id) }
                    else {
                        running.remove(feature.id)
                        feature.stop()
                    }
                }
            } else if running.remove(feature.id) != nil {
                feature.stop()
            }
        }
        guard waiting else {
            permissionTimer?.invalidate()
            permissionTimer = nil
            return
        }
        let prompt = !requested
        if prompt {
            requested = true
            AX.requestPermission()
        }
        if fast || prompt || permissionTimer == nil {
            scheduleCheck(until: Date().addingTimeInterval(30))
        }
    }

    private func scheduleCheck(until deadline: Date) {
        permissionTimer?.invalidate()
        let interval: TimeInterval = Date() < deadline ? 1 : 60
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.refreshPermissions()
            if self.permissionTimer != nil { self.scheduleCheck(until: deadline) }
        }
        timer.tolerance = interval * 0.2
        permissionTimer = timer
    }

    private func key(_ feature: ToolsetFeature) -> String {
        "Toolset.enabled.\(feature.id)"
    }
}
