import Foundation
import Testing
@testable import ToolsetCore

struct FeatureShortcutTests {
    @Test func preferencesAndConflicts() throws {
        let domain = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let notes = FeatureShortcut(.notes, defaults: defaults)
        let folders = FeatureShortcut(.folders, defaults: defaults)
        let messages = FeatureShortcut(.messages, defaults: defaults)
        #expect([notes.letter, folders.letter, messages.letter] == ["N", "F", "M"])
        #expect(FeatureShortcut.codes.count == 26)
        #expect(Set(FeatureShortcut.codes.values).count == 26)
        notes.select("J")
        #expect(FeatureShortcut(.notes, defaults: defaults).letter == "J")
        folders.select("J")
        #expect(folders.warning != nil)
        #expect(folders.letter == "F")
        messages.select("N")
        notes.select(notes.feature.defaultLetter)
        #expect(notes.letter == "J")
        #expect(notes.warning != nil)
        messages.select(messages.feature.defaultLetter)
        notes.select(notes.feature.defaultLetter)
        #expect(notes.warning == nil)
        #expect(FeatureShortcut(.notes, defaults: defaults).letter == "N")
        folders.select("A")
        #expect(folders.warning == nil)
        #expect(FeatureShortcut(.folders, defaults: defaults).letter == "A")
    }

    @Test func existingMessagesPreference() throws {
        let domain = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        for key in ["X", "J", "B", "invalid"] {
            defaults.set(key, forKey: "QuickMessages.key")
            #expect(FeatureShortcut(.messages, defaults: defaults).letter == (key == "invalid" ? "M" : key))
        }
    }
}
