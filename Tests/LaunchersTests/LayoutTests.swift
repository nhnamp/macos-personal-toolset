import SwiftUI
import Testing
import ToolsetCore
@testable import Launchers

struct LayoutTests {
    @MainActor @Test func firstResultPositionAfterSearch() async throws {
        _ = NSApplication.shared
        let panel = LauncherPanel(title: "Search", size: NSSize(width: 600, height: 460))
        defer { panel.close() }
        let catalog = Catalog()
        catalog.apps = (0...30).map { Application(id: URL(filePath: "/tmp/\($0).app"), name: $0 == 0 ? "Alpha" : "Demo \($0)") }
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        panel.setLauncherContent(AppSearch(catalog: catalog, panel: panel, clipboard: clipboard))
        let view = try #require(panel.contentView)
        func field(_ root: NSView) -> NSTextField? {
            if let input = root as? NSTextField { return input }
            return root.subviews.compactMap(field).first
        }
        func firstRow() throws -> Int {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            view.layoutSubtreeIfNeeded()
            let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let x = rep.pixelsWide / 2
            // The center column crosses the thin divider before the solid selection.
            let background = rep.colorAt(x: x, y: 10)
            return try #require((0..<(rep.pixelsHigh - 10)).first { y in
                (0..<10).allSatisfy { rep.colorAt(x: x, y: y + $0) != background }
            })
        }
        let initial = try firstRow()
        let input = try #require(field(view))
        input.stringValue = "d"
        input.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: input))
        let filtered = try firstRow()
        #expect(initial == filtered)
        let top = panel.frame.maxY
        for (text, height) in [("2+2", 134.0), ("Demo", 460.0), ("15% of 2500", 134.0)] {
            input.stringValue = text
            input.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: input))
            try await Task.sleep(for: .milliseconds(150))
            #expect(panel.frame.height == CGFloat(height))
            #expect(panel.frame.maxY == top)
        }
        panel.openSelection?()
        #expect(clipboard.string(forType: .string) == "375")
    }

    @MainActor @Test func launcherSizes() throws {
        _ = NSApplication.shared
        for width in [600, 820] {
            let size = NSSize(width: width, height: 460)
            let file = URL.temporaryDirectory.appending(path: UUID().uuidString + ".txt")
            defer { try? FileManager.default.removeItem(at: file) }
            let panel = LauncherPanel(title: "Test", size: size)
            defer { panel.close() }
            if width == 600 {
                let catalog = Catalog()
                catalog.apps = [Application(id: URL(filePath: "/System/Applications/Calculator.app"), name: "Calculator")]
                panel.setLauncherContent(AppSearch(catalog: catalog, panel: panel))
            } else {
                let history = History()
                try "A sample clipboard entry".write(to: file, atomically: true, encoding: .utf8)
                history.clips = [Clip(id: file, date: .now, title: "A sample clipboard entry")]
                panel.setLauncherContent(HistoryView(history: history, panel: panel) { _ in })
            }
            let view = try #require(panel.contentView)
            view.layoutSubtreeIfNeeded()
            #expect(panel.frame.size == size)
            #expect(view.bounds.size == size)
        }
    }
}
