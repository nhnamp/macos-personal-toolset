import SwiftUI
import ToolsetCore

public final class WorkspaceMotion: ObservableObject, ToolsetFeature {
    public let id = "workspaceMotion"
    public let title = "Workspace Motion"
    public let needsAccessibility = true
    public let showsEnableToggle = false

    private static let missionControlKey = "WorkspaceMotion.missionControl"
    private static let spacesKey = "WorkspaceMotion.spaces"

    private let gestures = WorkspaceGestureTap()
    private var started = false
    @Published private var dockEnabled = DockMotion.isEnabled
    @Published private var missionControlEnabled: Bool
    @Published private var spacesEnabled: Bool

    public init() {
        let defaults = UserDefaults.standard
        let legacyEnabled = defaults.object(forKey: "Toolset.enabled.workspaceMotion") as? Bool ?? true
        missionControlEnabled = defaults.object(forKey: Self.missionControlKey) as? Bool ?? legacyEnabled
        spacesEnabled = defaults.object(forKey: Self.spacesKey) as? Bool ?? legacyEnabled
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
                Toggle("Dock", isOn: Binding(get: { feature.dockEnabled }, set: { enabled in
                    showDockError = !DockMotion.setEnabled(enabled)
                    feature.dockEnabled = DockMotion.isEnabled
                }))
                Toggle("Mission Control", isOn: Binding(get: { feature.missionControlEnabled }, set: { enabled in
                    feature.missionControlEnabled = enabled
                    UserDefaults.standard.set(enabled, forKey: WorkspaceMotion.missionControlKey)
                    feature.updateGestureTap()
                }))
                .disabled(!WorkspaceGestureTap.isSupported)
                Toggle("Spaces", isOn: Binding(get: { feature.spacesEnabled }, set: { enabled in
                    feature.spacesEnabled = enabled
                    UserDefaults.standard.set(enabled, forKey: WorkspaceMotion.spacesKey)
                    feature.updateGestureTap()
                }))
                .disabled(!WorkspaceGestureTap.isSupported)
            }
            .onAppear { feature.dockEnabled = DockMotion.isEnabled }
            .alert("Couldn’t apply Dock timing", isPresented: $showDockError) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}
