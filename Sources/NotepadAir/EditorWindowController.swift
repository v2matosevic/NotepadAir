import AppKit

// The whole point of the app: whatever lands in here is bare text. Every
// paste is reduced to characters (no fonts/colors/attachments, whatever the
// pasteboard flavor) and scrubbed of invisible watermark characters.
final class PlainTextView: NSTextView {

    override func paste(_ sender: Any?) {
        let pasteboard = NSPasteboard.general
        var raw = pasteboard.string(forType: .string)
        if raw == nil,
           let attributed = pasteboard.readObjects(forClasses: [NSAttributedString.self]) as? [NSAttributedString],
           let first = attributed.first {
            raw = first.string  // RTF/HTML-only clipboards: keep the characters, drop the styling
        }
        guard let text = raw else {
            super.paste(sender)
            return
        }
        insertText(TextScrubber.scrubInvisibles(text), replacementRange: selectedRange())
    }

    // Dropping a file opens it as a document instead of splatting its
    // path/contents into the current note.
    private func droppedFileURLs(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL]) ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedFileURLs(sender).isEmpty ? super.draggingEntered(sender) : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = droppedFileURLs(sender)
        guard !urls.isEmpty else {
            // Text dragged within this note moves as usual; from anywhere else
            // it gets the same cleaning as a paste.
            guard sender.draggingSource as? NSTextView !== self,
                  let text = sender.draggingPasteboard.string(forType: .string) else {
                return super.performDragOperation(sender)
            }
            let index = characterIndexForInsertion(at: convert(sender.draggingLocation, from: nil))
            insertText(TextScrubber.scrubInvisibles(text), replacementRange: NSRange(location: index, length: 0))
            return true
        }
        for url in urls {
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
        }
        return true
    }
}

final class EditorWindowController: NSWindowController, NSTextViewDelegate, NSMenuItemValidation, NSWindowDelegate, NSToolbarDelegate, NSToolbarItemValidation {

    private(set) var textView: NSTextView!
    private let statusLabel = NSTextField(labelWithString: "")
    private let locationButton = NSButton(title: "", target: nil, action: nil)
    private var scrollView: NSScrollView!
    private var wordWrap = Prefs.wordWrap
    private var statusPending = false
    private var noteDocument: Document? { document as? Document }

    convenience init(document: Document) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 360, height: 220)
        window.toolbarStyle = .unifiedCompact
        window.tabbingMode = .preferred
        // Come to the Space you're on when called up with the shortcut.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenPrimary]
        window.tabbingIdentifier = "NotepadAirDocument"
        // Scratch notes are restored by Document.restoreScratchNotes(), not
        // by AppKit state restoration — keep the two from double-opening.
        window.isRestorable = false

        self.init(window: window)

        // Remember size/position per note; new notes cascade from center.
        if let saved = UserDefaults.standard.string(forKey: Self.frameKey(for: document)) {
            window.setFrame(NSRectFromString(saved), display: false)
            shouldCascadeWindows = false
        } else {
            window.center()
            shouldCascadeWindows = true
        }
        window.delegate = self

        buildContent(in: window)
        buildToolbar(in: window)
        textView.string = document.content
        applyWrap(wordWrap)
        refreshStatus()
        window.makeFirstResponder(textView)
    }

    // MARK: - Per-note window frame

    private static func frameKey(for document: Document) -> String {
        "frame:" + (document.fileURL?.path ?? document.scratchURL?.path ?? "untitled")
    }

    private func persistFrame() {
        guard let window, let doc = document as? Document else { return }
        UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Self.frameKey(for: doc))
    }

    // Undo must flow through the document's undo manager — that's what marks
    // a file-backed document edited (and thus what makes ⌘W ask "Save
    // changes?"). Without this the window invents its own manager and dirty
    // tracking silently never happens.
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        document?.undoManager
    }

    func windowDidMove(_ notification: Notification) { persistFrame() }
    func windowDidEndLiveResize(_ notification: Notification) { persistFrame() }

    func windowWillClose(_ notification: Notification) {
        persistFrame()
        (document as? Document)?.flushScratch()
    }

    // Scratch notes show their first line as the window/tab title.
    override func windowTitle(forDocumentDisplayName displayName: String) -> String {
        if let doc = document as? Document, doc.isScratch {
            let line = doc.firstLineTitle
            return line.isEmpty ? "Untitled" : line
        }
        return displayName
    }

    override func synchronizeWindowTitleWithDocumentName() {
        super.synchronizeWindowTitleWithDocumentName()
        refreshDocumentLocation()
    }

    /// The path stays visible after Save As, Rename, and Move To as well as ⌘S.
    func refreshDocumentLocation() {
        guard let doc = document as? Document, let window else { return }
        if let url = doc.fileURL {
            let path = (url.path as NSString).abbreviatingWithTildeInPath
            let folder = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
            window.subtitle = doc.isDocumentEdited ? "Edited · \(folder)" : folder
            window.representedURL = url
            locationButton.title = path
            locationButton.toolTip = "Show in Finder: \(url.path)"
            locationButton.setAccessibilityLabel("Show saved note in Finder")
        } else {
            window.subtitle = "Scratch note"
            window.representedURL = nil
            locationButton.title = "⌘S saves to ~/Notes"
            locationButton.toolTip = "Save this note with Command+S. Open the Notes folder."
            locationButton.setAccessibilityLabel("Open Notes folder. Command+S saves this note there.")
        }
        window.toolbar?.validateVisibleItems()
    }

    // MARK: - Native toolbar

    private enum ToolbarID {
        static let newNote = NSToolbarItem.Identifier("newNote")
        static let open = NSToolbarItem.Identifier("open")
        static let save = NSToolbarItem.Identifier("save")
        static let allNotes = NSToolbarItem.Identifier("allNotes")
        static let notes = NSToolbarItem.Identifier("notes")
        static let reveal = NSToolbarItem.Identifier("reveal")
        static let find = NSToolbarItem.Identifier("find")
        static let wrap = NSToolbarItem.Identifier("wrap")
    }

    private func buildToolbar(in window: NSWindow) {
        let toolbar = NSToolbar(identifier: "NotepadAirEditor")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = true
        toolbar.autosavesConfiguration = true
        window.toolbar = toolbar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [ToolbarID.newNote, ToolbarID.open, ToolbarID.save, .flexibleSpace,
         ToolbarID.allNotes, ToolbarID.reveal, ToolbarID.find]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar) + [ToolbarID.notes, ToolbarID.wrap, .space]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: identifier)
        let symbol: String
        switch identifier {
        case ToolbarID.newNote:
            item.label = "New Note"
            item.toolTip = "New Note (⌘N)"
            symbol = "square.and.pencil"
            item.target = NSDocumentController.shared
            item.action = #selector(NSDocumentController.newDocument(_:))
        case ToolbarID.open:
            item.label = "Open"
            item.toolTip = "Open a Text File (⌘O)"
            symbol = "doc"
            item.target = NSDocumentController.shared
            item.action = #selector(NSDocumentController.openDocument(_:))
        case ToolbarID.save:
            item.label = "Save"
            symbol = "square.and.arrow.down"
            item.target = self
            item.action = #selector(saveCurrentNote(_:))
        case ToolbarID.allNotes:
            item.label = "All Notes"
            item.toolTip = "All Notes (⇧⌘O)"
            symbol = "list.bullet"
            item.target = NSApp.delegate
            item.action = #selector(AppDelegate.showAllNotes(_:))
        case ToolbarID.notes:
            item.label = "Notes Folder"
            item.toolTip = "Open Notes Folder (~/Notes)"
            symbol = "folder"
            item.target = NSApp.delegate
            item.action = #selector(AppDelegate.openNotesFolder(_:))
        case ToolbarID.reveal:
            item.label = "Show in Finder"
            item.toolTip = "Show This Note in Finder"
            symbol = "doc.text.magnifyingglass"
            item.target = self
            item.action = #selector(showInFinder(_:))
        case ToolbarID.find:
            item.label = "Find"
            item.toolTip = "Find (⌘F)"
            symbol = "magnifyingglass"
            item.target = self
            item.action = #selector(findInNote(_:))
        case ToolbarID.wrap:
            item.label = "Word Wrap"
            symbol = "arrow.turn.down.left"
            item.target = self
            item.action = #selector(toggleWordWrap(_:))
        default:
            return nil
        }
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: item.label)
        item.paletteLabel = item.label
        return item
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        switch item.itemIdentifier {
        case ToolbarID.reveal:
            return noteDocument?.fileURL != nil
        case ToolbarID.save:
            item.toolTip = noteDocument?.fileURL == nil ? "Save to ~/Notes (⌘S)" : "Save (⌘S)"
            return noteDocument != nil
        case ToolbarID.wrap:
            item.toolTip = "Word Wrap: \(wordWrap ? "On" : "Off") (⌥⌘L)"
        default:
            break
        }
        return true
    }

    @objc private func saveCurrentNote(_ sender: Any?) {
        noteDocument?.save(sender)
    }

    @objc func showInFinder(_ sender: Any?) {
        guard let url = noteDocument?.fileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func openNoteLocation(_ sender: Any?) {
        if noteDocument?.fileURL != nil {
            showInFinder(sender)
        } else {
            (NSApp.delegate as? AppDelegate)?.openNotesFolder(sender)
        }
    }

    @objc private func findInNote(_ sender: Any?) {
        let action = NSMenuItem()
        action.tag = NSTextFinder.Action.showFindInterface.rawValue
        textView.performTextFinderAction(action)
    }

    // MARK: - UI assembly

    private func buildContent(in window: NSWindow) {
        let root = NSView()

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.backgroundColor = .textBackgroundColor

        textView = PlainTextView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        scrollView.documentView = textView
        textView.delegate = self
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.textContainerInset = NSSize(width: 16, height: 16)
        textView.font = Prefs.font
        textView.backgroundColor = .textBackgroundColor
        textView.textColor = .textColor
        textView.insertionPointColor = .textColor

        let footer = NSVisualEffectView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        footer.material = .headerView
        footer.blendingMode = .withinWindow
        footer.state = .followsWindowActiveState

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        locationButton.translatesAutoresizingMaskIntoConstraints = false
        locationButton.isBordered = false
        locationButton.font = NSFont.systemFont(ofSize: 11)
        locationButton.contentTintColor = .secondaryLabelColor
        locationButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        locationButton.imagePosition = .imageLeading
        locationButton.cell?.lineBreakMode = .byTruncatingMiddle
        locationButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        locationButton.target = self
        locationButton.action = #selector(openNoteLocation(_:))

        root.addSubview(scrollView)
        root.addSubview(footer)
        root.addSubview(separator)
        footer.addSubview(statusLabel)
        footer.addSubview(locationButton)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            footer.topAnchor.constraint(equalTo: scrollView.bottomAnchor),
            footer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 30),

            separator.topAnchor.constraint(equalTo: footer.topAnchor),
            separator.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            statusLabel.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: locationButton.leadingAnchor, constant: -12),
            locationButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            locationButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -12),
            locationButton.widthAnchor.constraint(lessThanOrEqualTo: footer.widthAnchor, multiplier: 0.48),
        ])

        window.contentView = root
    }

    // MARK: - Status bar

    /// Typing fires several change events per key, so counting is folded into one
    /// pass. In a very large note it waits for a pause instead of slowing typing.
    private func scheduleStatus() {
        guard !statusPending else { return }
        statusPending = true
        let delay = (textView.textStorage?.length ?? 0) > 200_000 ? 0.3 : 0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.refreshStatus()
        }
    }

    func refreshStatus() {
        statusPending = false
        let selection = textView.selectedRange()
        let status = TextStatus(textView.textStorage?.mutableString ?? "", caret: selection.location)
        var parts = ["Line \(status.line), column \(status.column)", "\(status.words) words", "\(status.characters) characters"]
        if selection.length > 0 { parts.append("\(selection.length) selected") }
        statusLabel.stringValue = parts.joined(separator: "     ")
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        noteDocument?.noteChanged()
        scheduleStatus()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        scheduleStatus()
    }

    // MARK: - Format actions (reached via responder chain)

    @objc func toggleWordWrap(_ sender: Any?) {
        wordWrap.toggle()
        Prefs.wordWrap = wordWrap
        applyWrap(wordWrap)
        window?.toolbar?.validateVisibleItems()
    }

    private func applyWrap(_ wrap: Bool) {
        guard let container = textView.textContainer else { return }
        let infinite = CGFloat.greatestFiniteMagnitude
        if wrap {
            scrollView.hasHorizontalScroller = false
            textView.isHorizontallyResizable = false
            container.widthTracksTextView = true
            container.containerSize = NSSize(width: scrollView.contentSize.width, height: infinite)
            textView.setFrameSize(NSSize(width: scrollView.contentSize.width, height: textView.frame.height))
            textView.autoresizingMask = [.width]
        } else {
            scrollView.hasHorizontalScroller = true
            textView.isHorizontallyResizable = true
            textView.maxSize = NSSize(width: infinite, height: infinite)
            container.widthTracksTextView = false
            container.containerSize = NSSize(width: infinite, height: infinite)
            textView.autoresizingMask = []
        }
    }

    @objc func increaseFontSize(_ sender: Any?) { adjustFontSize(by: 1) }
    @objc func decreaseFontSize(_ sender: Any?) { adjustFontSize(by: -1) }

    @objc func resetFontSize(_ sender: Any?) {
        Prefs.fontSize = Prefs.defaultFontSize
        applyFontEverywhere()
    }

    @objc func toggleMonospacedFont(_ sender: Any?) {
        Prefs.monospaced.toggle()
        applyFontEverywhere()
    }

    private func adjustFontSize(by delta: CGFloat) {
        Prefs.fontSize = min(max(Prefs.fontSize + delta, 8), 72)
        applyFontEverywhere()
    }

    // Font is an app-level preference, not per-document — push it to every
    // open editor so windows never drift apart.
    private func applyFontEverywhere() {
        for case let document as Document in NSDocumentController.shared.documents {
            for case let editor as EditorWindowController in document.windowControllers {
                editor.textView.font = Prefs.font
            }
        }
    }

    @objc func cleanText(_ sender: Any?) {
        let cleaned = TextScrubber.deepClean(textView.string)
        guard cleaned != textView.string else { return }
        let full = NSRange(location: 0, length: (textView.string as NSString).length)
        if textView.shouldChangeText(in: full, replacementString: cleaned) {
            textView.replaceCharacters(in: full, with: cleaned)
            textView.didChangeText()
        }
    }

    @objc func insertDateTime(_ sender: Any?) {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        textView.insertText(formatter.string(from: Date()), replacementRange: textView.selectedRange())
    }

    // MARK: - Menu validation

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleWordWrap(_:)):
            menuItem.state = wordWrap ? .on : .off
        case #selector(toggleMonospacedFont(_:)):
            menuItem.state = Prefs.monospaced ? .on : .off
        case #selector(showInFinder(_:)):
            return noteDocument?.fileURL != nil
        default:
            break
        }
        return true
    }
}

// MARK: - Preferences

enum Prefs {
    static let defaultFontSize: CGFloat = 13

    static var fontSize: CGFloat {
        get {
            let stored = UserDefaults.standard.double(forKey: "fontSize")
            return stored > 0 ? CGFloat(stored) : defaultFontSize
        }
        set { UserDefaults.standard.set(Double(newValue), forKey: "fontSize") }
    }

    static var monospaced: Bool {
        get { UserDefaults.standard.object(forKey: "monospaced") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "monospaced") }
    }

    static var wordWrap: Bool {
        get { UserDefaults.standard.object(forKey: "wordWrap") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "wordWrap") }
    }

    static var font: NSFont {
        monospaced
            ? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            : NSFont.systemFont(ofSize: fontSize)
    }
}
