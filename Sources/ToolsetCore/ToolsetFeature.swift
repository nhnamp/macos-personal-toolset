import SwiftUI

/// What the host app needs from each feature.
/// The host has one on/off switch for each feature. A feature that is off is never started,
/// so it costs no CPU and no observers.
public protocol ToolsetFeature: AnyObject {
    /// Stable key for saved settings, such as "hidpi".
    var id: String { get }
    /// Name in the sidebar, such as "HiDPI".
    var title: String { get }
    /// One line under the title in Settings.
    var summary: String? { get }
    /// True when the feature reads or controls other apps' windows.
    var needsAccessibility: Bool { get }

    func start()
    func stop()
    /// The `Section`s of the feature's settings pane. The host puts them in a grouped `Form`,
    /// under a header with the title, the summary, and the on/off switch.
    func makeSettingsSections() -> AnyView
}

public extension ToolsetFeature {
    var summary: String? { nil }
}
