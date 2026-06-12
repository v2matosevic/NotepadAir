import AppKit

// The whole point of the app: whatever lands in here is bare text. With
// isRichText = false, NSTextView reads any pasteboard flavor (RTF, HTML,
// Word) and keeps only the characters — but prefer the plain-text flavor
// outright when one exists, so no conversion path can leak styling.
final class PlainTextView: NSTextView {
    override func paste(_ sender: Any?) {
        if NSPasteboard.general.availableType(from: [.string]) != nil {
            pasteAsPlainText(sender)
        } else {
            super.paste(sender)  // isRichText=false strips attributes from RTF/HTML-only pastes
        }
    }
}

final class EditorWindowController: NSWindowController, NSTextViewDelegate, NSMenuItemValidation {

    private(set) var textView: NSTextView!
    private let statusLabel = NSTextField(labelWithString: "")
    private var scrollView: NSScrollView!
    private var wordWrap = Prefs.wordWrap

    convenience init(document: Document) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 320, height: 220)
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "NotepadAirDocument"
        window.center()

        self.init(window: window)
        shouldCascadeWindows = true

        buildContent(in: window)
        textView.string = document.content
        applyWrap(wordWrap)
        refreshStatus()
        window.makeFirstResponder(textView)
    }

    // MARK: - UI assembly

    private func buildContent(in window: NSWindow) {
        let root = NSView()

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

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
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.font = Prefs.font

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail

        root.addSubview(scrollView)
        root.addSubview(separator)
        root.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            separator.topAnchor.constraint(equalTo: scrollView.bottomAnchor),
            separator.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            statusLabel.topAnchor.constraint(equalTo: separator.bottomAnchor, constant: 4),
            statusLabel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -4),
            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -12),
        ])

        window.contentView = root
    }

    // MARK: - Status bar

    func refreshStatus() {
        let text = textView.string
        let selection = textView.selectedRange()

        let ns = text as NSString
        var line = 1
        var lineStart = 0
        var index = 0
        let caret = min(selection.location, ns.length)
        while index < caret {
            if ns.character(at: index) == 0x0A {  // \n
                line += 1
                lineStart = index + 1
            }
            index += 1
        }
        let column = caret - lineStart + 1

        let words = text.split { $0.isWhitespace || $0.isNewline }.count
        let chars = text.count

        var parts = ["Ln \(line), Col \(column)", "\(words) words", "\(chars) chars"]
        if selection.length > 0 {
            parts.append("\(selection.length) selected")
        }
        statusLabel.stringValue = parts.joined(separator: "   ·   ")
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        (document as? Document)?.content = textView.string
        document?.updateChangeCount(.changeDone)
        refreshStatus()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        refreshStatus()
    }

    // MARK: - Format actions (reached via responder chain)

    @objc func toggleWordWrap(_ sender: Any?) {
        wordWrap.toggle()
        Prefs.wordWrap = wordWrap
        applyWrap(wordWrap)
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
