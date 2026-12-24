import SwiftUI
import ToolsetCore

/// The sections of the HiDPI pane: one section for each connected external display.
struct HiDPISettingsView: View {
    @ObservedObject var hidpi: HiDPI
    @ObservedObject var settings: HiDPISettings

    var body: some View {
        Group {
            if !PrivateAPIs.canSetHiddenModes {
                Section { note("This macOS does not have the functions that HiDPI uses.") }
            } else if hidpi.displays.isEmpty {
                Section { note("No external display is connected.") }
            }
            ForEach(hidpi.displays) { display in
                Section {
                    Picker("Looks like", selection: binding(for: display)) {
                        Text("Not managed").tag(HiDPISize?.none)
                        Divider()
                        ForEach(display.sizes) { Text($0.label).tag(HiDPISize?.some($0)) }
                    }
                    LabeledContent("Current mode", value: display.currentText)
                    if let size = display.currentSize {
                        LabeledContent("2× backing size", value: "\(size.width * 2) × \(size.height * 2)")
                    }
                } header: { Label(display.name, systemImage: "display") }
            }
        }
        .onAppear { hidpi.refresh() }
    }

    private func binding(for display: ExternalDisplay) -> Binding<HiDPISize?> {
        Binding(get: { settings.sizes[display.key] }, set: { hidpi.choose($0, for: display) })
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
    }
}
