import AppKit
import Carbon.HIToolbox
import SwiftUI
import ToolsetCore

public final class Notes: NSObject, ToolsetFeature, ObservableObject {
    public let id = "notes"
    public let title = "Notes"
    public let needsAccessibility = false
    public var settings: (() -> Void)?
    @Published private(set) var available = false
    private var shortcut: GlobalShortcut?
    private var panels: [UUID: NotePanel] = [:]
    private var previousApp: NSRunningApplication?
    private weak var recentPanel: NotePanel?
    private var enabled = false
    private let defaults: UserDefaults
    let store: NoteStore
    let io = DispatchQueue(label: "Toolset.Notes.files", qos: .utility)

    private var last: UUID? {
        didSet { defaults.set(last?.uuidString, forKey: "Notes.last") }
    }

    public override convenience init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.init(root: support.appendingPathComponent("Toolset/Notes"), defaults: .standard)
    }

    init(root: URL, defaults: UserDefaults) {
        store = NoteStore(root: root)
        self.defaults = defaults
        last = defaults.string(forKey: "Notes.last").flatMap(UUID.init(uuidString:))
    }

    public func start() {
        guard !enabled else { return }
        enabled = true
        shortcut = GlobalShortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(cmdKey | optionKey),
                                  signature: 0x4E4F_5445) { [weak self] in
            DispatchQueue.main.async { self?.toggle() }
        }
        available = shortcut != nil
        if defaults.object(forKey: "Notes.restore") as? Bool != false {
            for key in defaults.stringArray(forKey: "Notes.pinned") ?? [] {
                if let id = UUID(uuidString: key) { show(id, activate: false) }
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    public func stop() {
        enabled = false
        shortcut = nil
        available = false
        NotificationCenter.default.removeObserver(self)
        for panel in Array(panels.values) where panel.savePendingChanges() { panel.close() }
    }

    @objc private func reposition() { panels.values.forEach { $0.fitToScreen() } }

    public func savePendingChanges() -> Bool {
        panels.values.map { $0.savePendingChanges() }.allSatisfy { $0 }
    }

    func remember(_ panel: NotePanel) {
        recentPanel = panel
        if !panel.isDraft && last != panel.note.id { last = panel.note.id }
    }

    func edited(_ panel: NotePanel) {
        if recentPanel === panel { remember(panel) }
    }

    func pinsChanged() {
        guard enabled else { return }
        defaults.set(panels.values.filter { $0.note.pinned }.map { $0.note.id.uuidString }, forKey: "Notes.pinned")
    }

    func closed(_ panel: NotePanel) {
        if recentPanel === panel {
            remember(panel)
            recentPanel = nil
        }
        panels.removeValue(forKey: panel.note.id)
        pinsChanged()
    }

    func hide(_ panel: NotePanel) {
        guard panel.savePendingChanges() else { return }
        if !panel.note.pinned { panel.close() }
        if let app = previousApp, !app.isTerminated { app.activate() }
        else { panel.resignKey() }
    }

    public func toggle() {
        guard enabled else { return }
        if let panel = NSApp.keyWindow as? NotePanel, panel.isVisible, NSApp.isActive {
            if panel.attachedSheet == nil { hide(panel) }
        } else { showLast() }
    }

    public func showLast() {
        guard enabled else { return }
        if let recentPanel { focus(recentPanel) }
        else if let last { show(last) }
        else { newNote() }
    }

    public func newNote() {
        guard enabled else { return }
        var note = Note()
        note.fontSize = defaults.object(forKey: "Notes.size") as? Double ?? 16
        note.allSpaces = defaults.bool(forKey: "Notes.allSpaces")
        present(note, text: "", activate: true, isNew: true)
    }

    func show(_ id: UUID, activate: Bool = true) {
        if let panel = panels[id] {
            if activate { focus(panel) }
            return
        }
        do {
            let entry = try io.sync { try store.read(id) }
            if activate || entry.note.pinned { present(entry.note, text: entry.text, activate: activate) }
        } catch {
            if !activate { return }
            if (error as NSError).code == NSFileReadNoSuchFileError { newNote() }
            else { NSApp.presentError(error) }
        }
    }

    private func focus(_ panel: NotePanel) {
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() { previousApp = app }
        panel.presentInFront()
        panel.makeFirstResponder(panel.editor)
        remember(panel)
    }

    private func present(_ note: Note, text: String, activate: Bool, isNew: Bool = false) {
        let panel = NotePanel(note: note, text: text, owner: self, isNew: isNew)
        panels[note.id] = panel
        if activate { focus(panel) } else { panel.orderFrontRegardless() }
    }

    func trash(_ panel: NotePanel) {
        guard panel.savePendingChanges() else { return }
        if panel.isDraft { panel.close(); return }
        do {
            try io.sync { try store.move(panel.note.id, toTrash: true) }
            panel.close()
            if last == panel.note.id { last = panels.keys.first }
        } catch { NSApp.presentError(error) }
    }

    func library(from panel: NotePanel, deleted: Bool = false) {
        guard panel.attachedSheet == nil, savePendingChanges() else { return }
        let sheet = NSPanel(contentViewController: NSHostingController(rootView:
            NoteList(owner: self, deleted: deleted) { [weak panel, weak self] entry in
                guard let panel, let sheet = panel.attachedSheet, let self else { return }
                panel.endSheet(sheet)
                guard let entry else { return }
                do {
                    if entry.deleted { try self.io.sync { try self.store.move(entry.id, toTrash: false) } }
                    if panel.isDraft { panel.close() }
                    self.show(entry.id)
                } catch { NSApp.presentError(error) }
            }))
        sheet.title = "Notes"
        panel.beginSheet(sheet)
    }

    public func makeSettingsSections() -> AnyView { AnyView(NotesSettings(notes: self)) }
}
