import AppKit

final class Document: NSDocument {

    var content = ""
    private(set) var fileEncoding = TextFileEncoding.utf8

    // Scratch notes: untitled documents that silently persist to Application
    // Support and come back on relaunch — no save dialogs, ever. A scratch
    // note graduates to a normal file-backed document on first ⌘S / Save As.
    // File-backed documents are the opposite: Windows-Notepad semantics, the
    // file on disk only changes on an explicit save.
    private(set) var isScratch = false
    private(set) var scratchURL: URL?
    private var scratchSaveTimer: Timer?

    static let scratchDir: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("NotepadAir/Scratch", isDirectory: true)

    static let quickSaveDir: URL = FileManager.default
        .homeDirectoryForCurrentUser
        .appendingPathComponent("Notes", isDirectory: true)

    override class var autosavesInPlace: Bool { false }

    var editorController: EditorWindowController? {
        windowControllers.first as? EditorWindowController
    }

    override func makeWindowControllers() {
        if fileURL == nil && scratchURL == nil {
            isScratch = true
            scratchURL = Self.scratchDir.appendingPathComponent(UUID().uuidString + ".txt")
        }
        addWindowController(EditorWindowController(document: self))
    }

    // MARK: - Scratch lifecycle

    /// Reopens every scratch note left on disk. Returns how many were opened.
    static func restoreScratchNotes() -> Int {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: scratchDir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return 0 }

        let alreadyOpen = Set(NSDocumentController.shared.documents.compactMap { ($0 as? Document)?.scratchURL })
        let notes = files
            .filter { $0.pathExtension == "txt" && !alreadyOpen.contains($0) }
            .sorted { mtime($0) < mtime($1) }

        var opened = 0
        for url in notes {
            guard let data = try? Data(contentsOf: url) else { continue }
            if data.isEmpty {
                try? fm.removeItem(at: url)
                continue
            }
            guard let doc = (try? NSDocumentController.shared.openUntitledDocumentAndDisplay(false)) as? Document else { continue }
            doc.isScratch = true
            doc.scratchURL = url
            doc.content = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            doc.makeWindowControllers()
            doc.showWindows()
            opened += 1
        }
        return opened
    }

    private static func mtime(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
    }

    /// Called by the editor on every change.
    func noteChanged(text: String) {
        content = text
        guard isScratch else { return }  // file-backed dirty state comes from the undo manager
        scratchSaveTimer?.invalidate()
        scratchSaveTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: false) { [weak self] _ in
            self?.flushScratch()
        }
        windowControllers.forEach { $0.synchronizeWindowTitleWithDocumentName() }
    }

    /// Writes a scratch note to disk now; an emptied note is deleted instead.
    func flushScratch() {
        scratchSaveTimer?.invalidate()
        guard isScratch, let url = scratchURL else { return }
        if let editor = editorController { content = editor.textView.string }
        let fm = FileManager.default
        if content.isEmpty {
            try? fm.removeItem(at: url)
        } else {
            try? fm.createDirectory(at: Self.scratchDir, withIntermediateDirectories: true)
            try? Data(content.utf8).write(to: url, options: .atomic)
        }
    }

    // Scratch notes are never "dirty" — they self-persist, so closing one
    // must never raise a save prompt. (Typing registers undo actions with
    // the document's undo manager, which would otherwise mark it edited.)
    override func updateChangeCount(_ change: NSDocument.ChangeType) {
        if isScratch { return }
        super.updateChangeCount(change)
        editorController?.refreshDocumentLocation()
    }

    var firstLineTitle: String {
        let line = content
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        return String(line.prefix(40))
    }

    // MARK: - Saving

    override func save(_ sender: Any?) {
        if isScratch {
            quickSaveToNotes()
        } else {
            super.save(sender)
        }
    }

    /// ⌘S on a scratch note: one keystroke, no panel — straight to ~/Notes,
    /// named after the first line.
    private func quickSaveToNotes() {
        if let editor = editorController { content = editor.textView.string }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: Self.quickSaveDir, withIntermediateDirectories: true)
        } catch {
            presentError(error)
            return
        }

        var base = firstLineTitle
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if base.isEmpty { base = "Note" }

        var url = Self.quickSaveDir.appendingPathComponent(base).appendingPathExtension("txt")
        var n = 2
        while fm.fileExists(atPath: url.path) {
            url = Self.quickSaveDir.appendingPathComponent("\(base) \(n)").appendingPathExtension("txt")
            n += 1
        }
        save(to: url, ofType: fileType ?? "public.plain-text", for: .saveAsOperation) { [weak self] error in
            if let error { self?.presentError(error) }
        }
    }

    // Quick-save and a manual Save As… both land here; success graduates the
    // scratch note into a normal file-backed document.
    override func save(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
                       completionHandler: @escaping (Error?) -> Void) {
        super.save(to: url, ofType: typeName, for: saveOperation) { [weak self] error in
            if error == nil, let self, self.isScratch {
                self.isScratch = false
                if let stale = self.scratchURL { try? FileManager.default.removeItem(at: stale) }
                self.scratchURL = nil
            }
            self?.windowControllers.forEach { $0.synchronizeWindowTitleWithDocumentName() }
            completionHandler(error)
        }
    }

    // MARK: - Reading / writing / printing

    override func data(ofType typeName: String) throws -> Data {
        if let editor = editorController {
            content = editor.textView.string
        }
        if let data = fileEncoding.encode(content) { return data }
        // Text the original encoding can't hold (an emoji typed into a
        // Windows-1250 file): move to UTF-8 rather than lose characters.
        fileEncoding = .utf8
        return Data(content.utf8)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        (content, fileEncoding) = TextFileEncoding.decode(data)
        if let editor = editorController {
            editor.textView.string = content
            editor.refreshStatus()
            editor.synchronizeWindowTitleWithDocumentName()
        }
    }

    override func printOperation(withSettings printSettings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        let info = NSPrintInfo(dictionary: printSettings)
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        guard let editor = editorController else {
            throw NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
        }
        return NSPrintOperation(view: editor.textView, printInfo: info)
    }
}
