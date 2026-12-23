import AppKit

/// All notes in one searchable list. Type to filter, arrows to move, Return to open.
final class NotesPanel: NSWindowController, NSTableViewDataSource, NSTableViewDelegate,
                        NSSearchFieldDelegate, NSMenuDelegate {
    var onOpen: ((NoteEntry) -> Void)?
    var onTrash: ((NoteEntry) -> Void)?

    private let searchField = NSSearchField()
    private let table = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: "")
    private var all: [NoteEntry] = []
    private var shown: [NoteEntry] = []

    init() {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 440),
                            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = "All Notes"
        panel.minSize = NSSize(width: 320, height: 240)
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.tabbingMode = .disallowed
        super.init(window: panel)
        buildContent(in: panel)
        panel.center()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func present() {
        searchField.stringValue = ""
        showWindow(nil)
        window?.makeFirstResponder(searchField)
        reload()
    }

    func reload() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let entries = NotesIndex.load()
            DispatchQueue.main.async { self?.show(entries) }
        }
    }

    func show(_ entries: [NoteEntry]) {
        all = entries
        filter()
    }

    private func filter() {
        shown = NotesIndex.search(searchField.stringValue, in: all)
        table.reloadData()
        emptyLabel.stringValue = all.isEmpty ? "No notes yet" : "No matching notes"
        emptyLabel.isHidden = !shown.isEmpty
        if !shown.isEmpty {
            table.selectRowIndexes([0], byExtendingSelection: false)
            table.scrollRowToVisible(0)
        }
    }

    // MARK: - Layout

    private func buildContent(in panel: NSPanel) {
        let root = NSView()
        searchField.placeholderString = "Search notes"
        searchField.setAccessibilityLabel("Search notes")
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = true
        searchField.controlSize = .large

        let column = NSTableColumn(identifier: .init("note"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 46
        table.style = .inset
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(openClicked)
        let menu = NSMenu()
        menu.delegate = self
        table.menu = menu

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        table.backgroundColor = .clear

        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.isHidden = true

        for view in [searchField, scroll, emptyLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            searchField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            scroll.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
        ])
        panel.contentView = root
    }

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("NoteRow")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NoteRowView ?? NoteRowView(identifier: id)
        cell.configure(shown[row])
        return cell
    }

    // MARK: - Actions

    func controlTextDidChange(_ notification: Notification) { filter() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): move(by: 1)
        case #selector(NSResponder.moveUp(_:)): move(by: -1)
        case #selector(NSResponder.insertNewline(_:)): open(row: table.selectedRow)
        case #selector(NSResponder.cancelOperation(_:)): close()
        default: return false
        }
        return true
    }

    private func move(by delta: Int) {
        guard !shown.isEmpty else { return }
        let row = min(max(table.selectedRow + delta, 0), shown.count - 1)
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    private func open(row: Int) {
        guard shown.indices.contains(row) else { return }
        let entry = shown[row]
        close()
        onOpen?(entry)
    }

    @objc private func openClicked() { open(row: table.clickedRow) }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard shown.indices.contains(table.clickedRow) else { return }
        for (title, action) in [("Open", #selector(openClicked)), ("Show in Finder", #selector(revealClicked)),
                                ("Move to Trash", #selector(trashClicked))] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
    }

    @objc private func revealClicked() {
        guard shown.indices.contains(table.clickedRow) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([shown[table.clickedRow].url])
    }

    @objc private func trashClicked() {
        guard shown.indices.contains(table.clickedRow) else { return }
        onTrash?(shown[table.clickedRow])
        reload()
    }
}

private final class NoteRowView: NSTableCellView {
    private let title = NSTextField(labelWithString: "")
    private let preview = NSTextField(labelWithString: "")
    private let date = NSTextField(labelWithString: "")

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        textField = title
        title.font = .systemFont(ofSize: 13, weight: .medium)
        preview.font = .systemFont(ofSize: 12)
        date.font = .systemFont(ofSize: 12)
        preview.textColor = .secondaryLabelColor
        date.textColor = .secondaryLabelColor
        for label in [title, preview, date] {
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
        }
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        preview.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        date.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            title.trailingAnchor.constraint(lessThanOrEqualTo: date.leadingAnchor, constant: -12),
            date.firstBaselineAnchor.constraint(equalTo: title.firstBaselineAnchor),
            date.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            preview.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 2),
            preview.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            preview.trailingAnchor.constraint(equalTo: date.trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func configure(_ entry: NoteEntry) {
        title.stringValue = entry.title
        preview.stringValue = entry.preview
        date.stringValue = Self.formatter.string(from: entry.modified)
    }
}
