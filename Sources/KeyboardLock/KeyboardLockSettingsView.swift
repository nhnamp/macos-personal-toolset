import SwiftUI

/// The sections of the Keyboard Lock pane. The shortcut is fixed, so the pane shows it as text.
struct KeyboardLockSettingsView: View {
    @ObservedObject var lock: KeyboardLock

    var body: some View {
        Group {
            Section("Keys") {
                LabeledContent("Lock the keyboard", value: "Hold ⌘ ⇧ L for 3 s")
                LabeledContent("Unlock", value: "Click the lock, then wait 3 s")
                Button("Lock Now") { lock.lockNow() }.buttonStyle(.glassProminent)
            }
        }
    }
}
