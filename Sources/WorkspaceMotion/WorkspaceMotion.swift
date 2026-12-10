import SwiftUI
import ToolsetCore

enum MotionSpeed: String, CaseIterable {
    case off = "Off"
    case low = "Low"
    case medium = "Medium"
    case high = "High"

    var missionControlVelocity: Double {
        switch self {
        case .off: 0
        case .low: 8
        case .medium: 20
        case .high: 200
        }
    }

    var spacesVelocity: Double {
        switch self {
        case .off: 0
        case .low: 40
        case .medium: 60
        case .high: 80
        }
    }
}


public final class WorkspaceMotion: ObservableObject, ToolsetFeature {
    public let id = "workspaceMotion"
    public let title = "Workspace Motion"
    public let needsAccessibility = true
    public let showsEnableToggle = false

    private static let missionControlKey = "WorkspaceMotion.missionControl"
    private static let spacesKey = "WorkspaceMotion.spaces"
    private static let missionControlSpeedKey = "WorkspaceMotion.missionControlSpeed"
    private static let spacesSpeedKey = "WorkspaceMotion.spacesSpeed"

    private let gestures = WorkspaceGestureTap()
    private var started = false
    @Published private var dockSpeed = DockMotion.speed
    @Published private var missionControlEnabled: Bool
    @Published private var spacesEnabled: Bool

    @Published private var missionControlSpeed: MotionSpeed
    @Published private var spacesSpeed: MotionSpeed

    public init() {
        let defaults = UserDefaults.standard
        let legacyEnabled = defaults.object(forKey: "Toolset.enabled.workspaceMotion") as? Bool ?? true
        missionControlEnabled = defaults.object(forKey: Self.missionControlKey) as? Bool ?? legacyEnabled
        spacesEnabled = defaults.object(forKey: Self.spacesKey) as? Bool ?? legacyEnabled
        missionControlSpeed = defaults.string(forKey: Self.missionControlSpeedKey).flatMap(MotionSpeed.init(rawValue:)) ?? .high
        spacesSpeed = defaults.string(forKey: Self.spacesSpeedKey).flatMap(MotionSpeed.init(rawValue:)) ?? .high
    }

    public func start() {
        started = true
        updateGestureTap()
    }

    public func stop() {
        started = false
        gestures.stop()
    }

    public func makeSettingsSections() -> AnyView {
        AnyView(MotionSettings(feature: self))
    }

    private func updateGestureTap() {
        gestures.missionControlEnabled = missionControlEnabled
        gestures.spacesEnabled = spacesEnabled
        gestures.missionControlVelocity = missionControlSpeed.missionControlVelocity
        gestures.spacesVelocity = spacesSpeed.spacesVelocity
        if started && (missionControlEnabled || spacesEnabled) {
            gestures.start()
        } else {
            gestures.stop()
        }
    }

    private struct MotionSettings: View {
        @ObservedObject var feature: WorkspaceMotion
        @State private var showDockError = false

        var body: some View {
            Section {
                speedRow("Dock", speed: Binding(get: { feature.dockSpeed }, set: { speed in
                    showDockError = !DockMotion.setSpeed(speed)
                    feature.dockSpeed = DockMotion.speed
                }))
                speedRow("Mission Control", speed: gestureSpeed(
                    enabled: $feature.missionControlEnabled, speed: $feature.missionControlSpeed,
                    enabledKey: WorkspaceMotion.missionControlKey, speedKey: WorkspaceMotion.missionControlSpeedKey
                ))
                .disabled(!WorkspaceGestureTap.isSupported)
                speedRow("Spaces", speed: gestureSpeed(
                    enabled: $feature.spacesEnabled, speed: $feature.spacesSpeed,
                    enabledKey: WorkspaceMotion.spacesKey, speedKey: WorkspaceMotion.spacesSpeedKey
                ))
                .disabled(!WorkspaceGestureTap.isSupported)
            }
            .onAppear { feature.dockSpeed = DockMotion.speed }
            .alert("Couldn’t apply Dock timing", isPresented: $showDockError) {
                Button("OK", role: .cancel) {}
            }
        }

        private func gestureSpeed(
            enabled: Binding<Bool>, speed: Binding<MotionSpeed>, enabledKey: String, speedKey: String
        ) -> Binding<MotionSpeed> {
            Binding(get: { enabled.wrappedValue ? speed.wrappedValue : .off }, set: { level in
                enabled.wrappedValue = level != .off
                UserDefaults.standard.set(enabled.wrappedValue, forKey: enabledKey)
                if level != .off {
                    speed.wrappedValue = level
                    UserDefaults.standard.set(level.rawValue, forKey: speedKey)
                }
                feature.updateGestureTap()
            })
        }

        private func speedRow(_ name: String, speed: Binding<MotionSpeed>) -> some View {
            let levels = MotionSpeed.allCases
            let position = Binding<Double>(
                get: { Double(levels.firstIndex(of: speed.wrappedValue) ?? 0) },
                set: { speed.wrappedValue = levels[Int($0.rounded())] }
            )

            return HStack {
                Text(name)
                Spacer(minLength: 16)
                VStack(spacing: 4) {
                    Slider(value: position, in: 0...Double(levels.count - 1), step: 1)
                        .labelsHidden()
                        .accessibilityLabel("\(name) speed")
                        .accessibilityValue(speed.wrappedValue.rawValue)
                    HStack {
                        ForEach(levels, id: \.self) { level in
                            if level != .off { Spacer(minLength: 0) }
                            Text(level.rawValue).fixedSize().frame(width: 0)
                        }
                    }
                    .padding(.horizontal, 10)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                }
                .frame(maxWidth: 280)
                .padding(.trailing, 8)
            }
        }
    }
}
