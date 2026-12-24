import SwiftUI

/// What the host app needs from each feature.
/// The host starts features that are enabled. A feature can present its own controls.
public protocol ToolsetFeature: AnyObject {
    /// Stable key for saved settings, such as "hidpi".
    var id: String { get }
    /// Name in the sidebar, such as "HiDPI".
    var title: String { get }
    /// One line under the title in Settings.
    var summary: String? { get }
    /// True when the current settings require Accessibility.
    var needsAccessibility: Bool { get }
    /// Whether the host supplies a shared switch above the feature settings.
    var showsEnableToggle: Bool { get }

    /// Features that can detect a failed registration may retry on the next activation.
    var isReady: Bool { get }
    func start()
    func stop()
    /// The `Section`s of the feature's settings pane. The host puts them in a grouped `Form`,
    /// under a header with the title, the summary, and the on/off switch.
    func makeSettingsSections() -> AnyView
}

public extension ToolsetFeature {
    var isReady: Bool { true }
    var summary: String? { nil }
    var showsEnableToggle: Bool { true }
}
