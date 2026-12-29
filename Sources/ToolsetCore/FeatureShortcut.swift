import Carbon.HIToolbox
import SwiftUI

public final class FeatureShortcut: ObservableObject {
    public enum Feature: String, CaseIterable {
        case notes = "Notes", folders = "Quick Folders", messages = "Quick Messages"

        var preference: String { rawValue.replacingOccurrences(of: " ", with: "") + ".key" }

        var defaultLetter: String {
            switch self {
            case .notes: return "N"
            case .folders: return "F"
            case .messages: return "M"
            }
        }

        var signature: OSType {
            switch self {
            case .notes: return 0x4E4F_5445
            case .folders: return 0x5146_4C44
            case .messages: return 0x514D_5347
            }
        }

        func letter(in defaults: UserDefaults) -> String {
            guard let value = defaults.string(forKey: preference), codes[value] != nil else {
                return defaultLetter
            }
            return value
        }
    }

    static let codes: [String: Int] = [
        "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E,
        "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J,
        "K": kVK_ANSI_K, "L": kVK_ANSI_L, "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O,
        "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
        "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X, "Y": kVK_ANSI_Y,
        "Z": kVK_ANSI_Z
    ]

    let feature: Feature
    private let defaults: UserDefaults
    private var action: (() -> Void)?
    private var registration: GlobalShortcut?
    @Published private(set) var letter: String
    @Published private(set) var warning: String?

    public init(_ feature: Feature, defaults: UserDefaults = .standard) {
        self.feature = feature
        self.defaults = defaults
        letter = feature.letter(in: defaults)
    }

    public func start(_ action: @escaping () -> Void) {
        self.action = action
        select(letter)
    }

    public func stop() {
        registration = nil
        action = nil
        warning = nil
    }

    func select(_ candidate: String) {
        guard let code = Self.codes[candidate] else { return }
        if let owner = Feature.allCases.first(where: { $0 != feature && $0.letter(in: defaults) == candidate }) {
            warning = "⌘⌥\(candidate) is assigned to \(owner.rawValue). Choose another letter."
            return
        }
        if let action, candidate != letter || registration == nil {
            // Keep the current shortcut until macOS accepts the replacement.
            guard let next = GlobalShortcut(keyCode: UInt32(code), modifiers: UInt32(cmdKey | optionKey),
                                            signature: feature.signature, action: action) else {
                warning = "⌘⌥\(candidate) is unavailable. Choose another letter or use the Toolset menu."
                return
            }
            registration = next
        }
        if candidate != letter {
            defaults.set(candidate, forKey: feature.preference)
            letter = candidate
        }
        warning = nil
    }
}

public struct ShortcutPicker: View {
    @ObservedObject private var shortcut: FeatureShortcut

    public init(_ shortcut: FeatureShortcut) { self.shortcut = shortcut }

    public var body: some View {
        HStack {
            Picker("Shortcut", selection: Binding(get: { shortcut.letter }, set: shortcut.select)) {
                ForEach(FeatureShortcut.codes.keys.sorted(), id: \.self) { letter in
                    Text("⌘⌥\(letter)").tag(letter)
                }
            }
            Button("Reset to Default") { shortcut.select(shortcut.feature.defaultLetter) }
                .disabled(shortcut.letter == shortcut.feature.defaultLetter && shortcut.warning == nil)
        }
        if let warning = shortcut.warning {
            Text(warning).foregroundStyle(.secondary)
        }
    }
}
