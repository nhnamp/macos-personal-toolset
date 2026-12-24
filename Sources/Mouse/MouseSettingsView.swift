import SwiftUI

/// The sections of the Mouse pane.
struct MouseSettingsView: View {
    @ObservedObject var mouse: Mouse

    var body: some View {
        Group {
            Section {
                Toggle("Smooth scrolling", isOn: $mouse.smooth)
                Picker("Glide", selection: $mouse.smoothness) {
                    ForEach(Smoothness.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(!mouse.smooth)
                Toggle("Invert direction", isOn: $mouse.invert)
            } header: { Label("Mouse Wheel", systemImage: "computermouse") }
            Section {
                ForEach(MouseButton.allCases) { button in
                    Picker(button.title, selection: holdBinding(button)) {
                        ForEach(ButtonAction.allCases) { Text($0.title).tag($0) }
                    }
                }
            } header: { Label("Hold a Button", systemImage: "hand.tap") }
        }
    }

    private func holdBinding(_ button: MouseButton) -> Binding<ButtonAction> {
        Binding(get: { mouse.holdActions[button] ?? .none }, set: { mouse.setHoldAction($0, for: button) })
    }
}
