import AppKit
import ToolsetCore

final class NotePanel: NSPanel, NSWindowDelegate, NSTextViewDelegate, NSToolbarDelegate {
    private(set) var note: Note
    private unowned let owner: Notes
    let editor = NSTextView()
    private var persisted: Bool
    private let status = NSTextField(labelWithString: "")
    private var dirty = false
    private var textChanged = false
    private var saveTimer: Timer?
    private var firstChange = Date.distantPast
    private var revision = 0
    private var saving = false
    private let pinItem = NSToolbarItem(itemIdentifier: .init("pin"))

    init(note: Note, text: String, owner: Notes, isNew: Bool = false) {
        persisted = !isNew
        self.note = note
        self.owner = owner
        super.init(contentRect: NSRect(x: 0, y: 0, width: 420, height: 360),
                   styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isFloatingPanel = false
        title = "Note"
        titleVisibility = .hidden
        minSize = NSSize(width: 320, height: 190)
        let bar = NSToolbar(identifier: "NoteActions")
        bar.delegate = self
        bar.displayMode = .iconOnly
        toolbarStyle = .unifiedCompact
        toolbar = bar

        let scroll = NSScrollView(frame: contentView!.bounds)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        editor.frame = scroll.bounds
        editor.autoresizingMask = [.width]
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 15, height: 16)
        editor.isRichText = false
        editor.allowsUndo = true
        editor.usesFindBar = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.drawsBackground = false
        editor.textColor = .labelColor
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        editor.defaultParagraphStyle = paragraph
        editor.string = text
        scroll.documentView = editor
        contentView = scroll
        status.font = .systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        status.alignment = .right
        status.frame = NSRect(x: scroll.bounds.width - 98, y: 8, width: 80, height: 16)
        status.autoresizingMask = [.minXMargin, .minYMargin]
        status.isHidden = true
        scroll.addSubview(status)
        applyAppearance()
        applyFont()
        if let rect = note.frame { setFrame(rect, display: false) }
        else if let area = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.visibleFrame {
            let offset = CGFloat(NSApp.windows.filter { $0 is NotePanel && $0.isVisible }.count % 8) * 22
            setFrameOrigin(NSPoint(x: area.midX - frame.width / 2 + offset, y: area.midY - frame.height / 2 - offset))
        }
        fitToScreen()
        editor.delegate = self
        delegate = self
    }

    func fitToScreen() {
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard let area = screens.max(by: { overlap($0) < overlap($1) }) else { return }
        let width = min(max(frame.width, minSize.width), area.width)
        let height = min(max(frame.height, minSize.height), area.height)
        let x = min(max(frame.minX, area.minX), area.maxX - width)
        let y = min(max(frame.minY, area.minY), area.maxY - height)
        let rect = NSRect(x: x, y: y, width: width, height: height)
        if frame != rect { setFrame(rect, display: false) }
    }

    private func overlap(_ area: NSRect) -> CGFloat {
        let rect = frame.intersection(area)
        return rect.isNull ? 0 : rect.width * rect.height
    }

    private func applyAppearance() {
        level = note.pinned ? .floating : .normal
        collectionBehavior = note.allSpaces ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.moveToActiveSpace]
        pinItem.image = NSImage(systemSymbolName: note.pinned ? "pin.fill" : "pin", accessibilityDescription: "Keep on Top")
        pinItem.toolTip = note.pinned ? "Unpin (⇧⌘P)" : "Keep on Top (⇧⌘P)"
        let colors: [Paper: NSColor] = [.yellow: .systemYellow, .green: .systemGreen, .blue: .systemBlue,
                                        .purple: .systemPurple, .pink: .systemPink]
        let tint = colors[note.paper]
        backgroundColor = NSColor(name: nil) { appearance in
            var color = NSColor.textBackgroundColor
            appearance.performAsCurrentDrawingAppearance {
                if let tint { color = color.blended(withFraction: 0.14, of: tint) ?? color }
            }
            return color
        }
    }

    private func applyFont() {
        editor.font = .systemFont(ofSize: note.fontSize)
        styleLines(NSRange(location: 0, length: editor.string.utf16.count))
    }

    // Markdown remains plain text. Never replace or restyle an input method's marked range.
    private func styleLines(_ range: NSRange) {
        guard !editor.hasMarkedText(), let storage = editor.textStorage else { return }
        let string = storage.string as NSString
        var start = range.location
        while start < NSMaxRange(range), start < string.length {
            let line = string.lineRange(for: NSRange(location: start, length: 0))
            let prefix = string.substring(with: NSRange(location: start, length: min(6, line.length)))
            let heading = prefix.hasPrefix("# ") || prefix.hasPrefix("## ")
            let done = prefix.lowercased().hasPrefix("- [x] ")
            storage.addAttributes([.font: heading ? NSFont.boldSystemFont(ofSize: note.fontSize + 3) :
                                    NSFont.systemFont(ofSize: note.fontSize),
                                   .foregroundColor: done ? NSColor.secondaryLabelColor : NSColor.labelColor,
                                   .strikethroughStyle: done ? 1 : 0], range: line)
            start = NSMaxRange(line)
        }
    }

    private var editStart: Int?

    func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
        if range.location != NSNotFound { editStart = range.location }
        return true
    }

    func textDidChange(_ notification: Notification) {
        guard !editor.hasMarkedText() else { return }
        let string = editor.string as NSString
        let end = min(string.length, NSMaxRange(editor.selectedRange()))
        let start = min(editStart ?? end, end)
        editStart = nil
        styleLines(string.lineRange(for: NSRange(location: start, length: end - start)))
        changed(text: true)
        owner.edited(self)
    }

    func windowDidMove(_ notification: Notification) { changed() }
    func windowDidEndLiveResize(_ notification: Notification) { changed() }
    func windowDidBecomeKey(_ notification: Notification) { owner.remember(self) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { savePendingChanges() }
    func windowWillClose(_ notification: Notification) {
        saveTimer?.invalidate()
        delegate = nil
        owner.closed(self)
    }

    var isDraft: Bool {
        !persisted && !saving && editor.string.isEmpty && !note.pinned && !note.favorite
    }

    private func changed(text: Bool = false) {
        status.isHidden = true
        if !dirty || isDraft { firstChange = Date() }
        dirty = true
        textChanged = textChanged || text
        revision += 1
        if isDraft { dirty = false; saveTimer?.invalidate() } else { scheduleSave() }
    }

    private func scheduleSave() {
        saveTimer?.invalidate()
        guard !saving else { return }
        let delay = max(0.05, min(0.5, firstChange.addingTimeInterval(4).timeIntervalSinceNow))
        saveTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.autosave()
        }
    }

    private func autosave() {
        guard dirty, !saving, !isDraft, !editor.hasMarkedText() else { return }
        note.frame = frame
        let snapshot = note, version = revision, text = (textChanged || !persisted) ? editor.string : nil
        saving = true
        owner.io.async { [weak self, store = owner.store] in
            let result = Result { try store.save(snapshot, text: text) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.saving = false
                guard self.dirty else { return }
                if case .success = result { self.persisted = true }
                if self.revision != version { self.scheduleSave(); return }
                switch result {
                case .success:
                    self.dirty = false
                    self.textChanged = false
                    if text != nil && !self.editor.hasMarkedText() { self.saved(version) }
                case .failure(let error): self.presentError(error)
                }
            }
        }
    }

    private func saved(_ version: Int) {
        status.stringValue = "Saved"
        status.isHidden = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard self?.revision == version else { return }
            self?.status.isHidden = true
        }
    }

    func savePendingChanges() -> Bool {
        saveTimer?.invalidate()
        guard dirty, !isDraft else { return true }
        note.frame = frame
        let text = (textChanged || !persisted) ? editor.string : nil
        do {
            try owner.io.sync { try owner.store.save(note, text: text) }
            persisted = true
            dirty = false
            textChanged = false
            return true
        } catch { presentError(error); return false }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.init("list"), .flexibleSpace, .init("new"), .init("check"), .init("pin"), .init("more")]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = id.rawValue == "pin" ? pinItem : NSToolbarItem(itemIdentifier: id)
        let info: (String, String, Selector)
        switch id.rawValue {
        case "list": info = ("Browse Notes (⌘O)", "list.bullet", #selector(browse))
        case "new": info = ("New Note (⌘N)", "square.and.pencil", #selector(create))
        case "check": info = ("Toggle Checklist (⌘Return)", "checklist", #selector(check))
        case "pin": info = ("Keep on Top (⇧⌘P)", note.pinned ? "pin.fill" : "pin", #selector(pin))
        case "more": info = ("Note Options", "ellipsis.circle", #selector(options))
        default: return nil
        }
        item.label = info.0
        item.toolTip = info.0
        item.image = NSImage(systemSymbolName: info.1, accessibilityDescription: info.0)
        item.target = self
        item.action = info.2
        return item
    }

    @objc private func browse() { owner.library(from: self) }
    @objc private func create() { owner.newNote() }
    @objc private func pin() {
        note.pinned.toggle()
        applyAppearance()
        changed()
        owner.pinsChanged()
    }

    @objc private func check() {
        guard !editor.hasMarkedText() else { return }
        let text = editor.string as NSString
        let line = text.lineRange(for: NSRange(location: editor.selectedRange().location, length: 0))
        let value = text.substring(with: line)
        let hasBox = value.hasPrefix("- [ ] ") || value.lowercased().hasPrefix("- [x] ")
        let range = NSRange(location: line.location, length: hasBox ? 6 : 0)
        let prefix = value.hasPrefix("- [ ] ") ? "- [x] " : "- [ ] "
        let caret = editor.selectedRange().location
        editor.insertText(prefix, replacementRange: range)
        editor.setSelectedRange(NSRange(location: min(editor.string.utf16.count, caret + 6 - range.length), length: 0))
        makeFirstResponder(editor)
    }

    @objc private func options() {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, checked: Bool = false, tag: Int = 0) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = checked ? .on : .off
            item.tag = tag
        }
        add("Favorite", #selector(favorite), checked: note.favorite)
        add("Show on All Desktops", #selector(spaces), checked: note.allSpaces)
        menu.addItem(.separator())
        for (index, paper) in Paper.allCases.enumerated() {
            add(paper.rawValue.capitalized, #selector(color(_:)), checked: note.paper == paper, tag: index)
        }
        menu.addItem(.separator())
        add("Recently Deleted", #selector(deleted))
        add("Move to Recently Deleted", #selector(removeNote))
        menu.popUp(positioning: nil, at: NSPoint(x: frame.width - 46, y: contentView!.bounds.height), in: contentView)
    }

    @objc private func favorite() { note.favorite.toggle(); changed() }
    @objc private func spaces() { note.allSpaces.toggle(); applyAppearance(); changed() }
    @objc private func color(_ sender: NSMenuItem) { note.paper = Paper.allCases[sender.tag]; applyAppearance(); changed() }
    @objc private func deleted() { owner.library(from: self, deleted: true) }
    @objc private func removeNote() { owner.trash(self) }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        guard attachedSheet == nil, !editor.hasMarkedText() else { return super.performKeyEquivalent(with: event) }
        let key = event.charactersIgnoringModifiers?.lowercased()
        if flags == [.command, .shift] {
            if key == "p" { pin(); return true }
            if key == "f" { browse(); return true }
        }
        if flags == .command || (flags == [.command, .shift] && key == "+") {
            switch key {
            case "n": create()
            case "o": browse()
            case ",": owner.settings?()
            case "w": performClose(nil)
            case "s": _ = savePendingChanges()
            case "f":
                let sender = NSMenuItem()
                sender.tag = Int(NSTextFinder.Action.showFindInterface.rawValue)
                editor.performTextFinderAction(sender)
            case "\r": check()
            case "+", "=", "-", "0":
                note.fontSize = key == "0" ? 16 : max(12, min(32, note.fontSize + (key == "-" ? -1 : 1)))
                applyFont()
                changed()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { owner.hide(self) }
}
