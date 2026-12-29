import SwiftUI
import ToolsetCore
import Testing

struct LauncherPanelTests {
    @MainActor
    @Test func testPanelClipsOpaqueContentAtAllCorners() async throws {
        _ = NSApplication.shared
        let panel = LauncherPanel(title: "Test", size: NSSize(width: 560, height: 380))
        defer { panel.close() }
        panel.setLauncherContent(Color.red)
        panel.contentView?.layoutSubtreeIfNeeded()
        #expect(panel.frame.size == NSSize(width: 560, height: 380))
        #expect(panel.contentView?.bounds.size == panel.frame.size)
        let layer = try #require(panel.contentView?.layer)
        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor.alphaComponent == 0)
        #expect(panel.hasShadow)
        #expect(layer.masksToBounds)
        #expect(layer.cornerCurve == .continuous)
        #expect(layer.cornerRadius == 26)
        #expect(layer.maskedCorners == [.layerMinXMinYCorner, .layerMaxXMinYCorner,
                                             .layerMinXMaxYCorner, .layerMaxXMaxYCorner])
    }
}
