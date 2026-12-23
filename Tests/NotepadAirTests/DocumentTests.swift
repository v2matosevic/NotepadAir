import AppKit

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func check(_ condition: @autoclosure () throws -> Bool, _ message: String,
                   line: Int = #line) throws {
    if try !condition() { throw CheckFailure(description: "Line \(line): \(message)") }
}

private func unwrap<T>(_ value: T?, line: Int = #line) throws -> T {
    guard let value else { throw CheckFailure(description: "Line \(line): missing value") }
    return value
}

/// Real NSDocument saves, with hidden windows and an isolated test home.
/// No XCTest dependency: the app supports Command Line Tools without Xcode.
@main
@MainActor
struct DocumentTests {
    static func main() async {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let tests: [(String, () async throws -> Void)] = [
            ("Scratch destination and toolbar", testScratchDestination),
            ("Toolbar quick save and location", testToolbarQuickSave),
            ("Duplicate filename preserves original", testDuplicateFilename),
            ("Save As and edited status", testSaveAs),
            ("File-backed edits require explicit save", testFileBackedSave),
            ("Failed save preserves scratch backup", testFailedSave),
            ("Move updates displayed location", testMove),
            ("Opening and saving keeps the file encoding", testEncodingRoundTrip),
            ("Paste keeps characters and drops all formatting", testPasteCleaning),
            ("Status bar counts", testStatus),
            ("All Notes lists, searches and opens notes", testNotesIndex),
            ("Trashing an open scratch note doesn't bring it back", testDiscard),
            ("Typing stays fast in a 5 MB note", testLargeNote),
        ]
        var failures = 0
        for (name, test) in tests {
            do {
                try await test()
                print("PASS: \(name)")
            } catch {
                failures += 1
                print("FAIL: \(name): \(error)")
            }
        }
        print("\(tests.count - failures)/\(tests.count) native regression checks passed")
        exit(failures == 0 ? 0 : 1)
    }

    private static func makeNote(_ text: String) -> Document {
        let doc = Document()
        doc.content = text
        doc.fileType = "public.plain-text"
        doc.makeWindowControllers()
        return doc
    }

    private static func locationButton(_ doc: Document) -> NSButton? {
        func buttons(in view: NSView) -> [NSButton] {
            (view as? NSButton).map { [$0] } ?? view.subviews.flatMap { buttons(in: $0) }
        }
        return doc.editorController?.window?.contentView.flatMap { buttons(in: $0).first }
    }

    private static func save(_ doc: Document, to url: URL) async -> Error? {
        await withCheckedContinuation { continuation in
            doc.save(to: url, ofType: "public.plain-text", for: .saveAsOperation) { error in
                continuation.resume(returning: error)
            }
        }
    }

    private static func waitForQuickSave(_ doc: Document) async throws {
        let deadline = Date().addingTimeInterval(5)
        while doc.isScratch && Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try check(!doc.isScratch, "Quick save must finish")
    }

    private static func testScratchDestination() async throws {
        let doc = makeNote("Test note")
        let scratch = try unwrap(doc.scratchURL)
        defer {
            doc.close()
            try? FileManager.default.removeItem(at: scratch)
        }
        let editor = try unwrap(doc.editorController)
        try check(doc.isScratch, "New notes must be scratch notes")
        try check(editor.window?.subtitle == "Scratch note", "Scratch subtitle")
        try check(locationButton(doc)?.title == "⌘S saves to ~/Notes", "Save destination must be visible")
        let toolbar = try unwrap(editor.window?.toolbar)
        try check(editor.window?.toolbarStyle == .unifiedCompact, "Native compact toolbar")
        let reveal = try unwrap(toolbar.items.first { $0.itemIdentifier.rawValue == "reveal" })
        try check(!editor.validateToolbarItem(reveal), "Reveal must be disabled before save")
        try check(toolbar.items.filter { $0.itemIdentifier != .flexibleSpace }.allSatisfy { $0.image != nil }, "Toolbar symbols must exist")
        try check(editor.window?.isVisible == false, "Test windows must stay hidden")
    }

    private static func testToolbarQuickSave() async throws {
        let name = "Test \(UUID().uuidString.prefix(12))"
        let doc = makeNote(name + "\nBody with čćžšđ and emoji \u{1F4DD}")
        let scratch = try unwrap(doc.scratchURL)
        doc.flushScratch()
        let saved = Document.quickSaveDir.appendingPathComponent(name + ".txt")
        defer {
            doc.close()
            try? FileManager.default.removeItem(at: saved)
            try? FileManager.default.removeItem(at: scratch)
        }
        let editor = try unwrap(doc.editorController)
        let item = try unwrap(editor.window?.toolbar?.items.first { $0.itemIdentifier.rawValue == "save" })
        try check(NSApp.sendAction(try unwrap(item.action), to: item.target, from: item), "Save toolbar action must route to the document")
        try await waitForQuickSave(doc)
        try check(doc.fileURL == saved, "Quick save must use ~/Notes")
        try check(try String(contentsOf: saved, encoding: .utf8) == doc.content, "Saved text must match, including Unicode")
        try check(!FileManager.default.fileExists(atPath: scratch.path), "Successful save must retire scratch backup")
        try check(doc.scratchURL == nil, "Saved notes must graduate from scratch")
        try check(locationButton(doc)?.title == (saved.path as NSString).abbreviatingWithTildeInPath, "Saved path must be visible")
        try check(editor.window?.representedURL == saved, "Native title must represent the saved file")
        let reveal = try unwrap(editor.window?.toolbar?.items.first { $0.itemIdentifier.rawValue == "reveal" })
        try check(editor.validateToolbarItem(reveal), "Reveal must be enabled after save")
    }

    private static func testDuplicateFilename() async throws {
        let name = "Test \(UUID().uuidString.prefix(12))"
        let doc = makeNote(name + "\nNew content")
        let original = Document.quickSaveDir.appendingPathComponent(name + ".txt")
        let saved = Document.quickSaveDir.appendingPathComponent(name + " 2.txt")
        try FileManager.default.createDirectory(at: Document.quickSaveDir, withIntermediateDirectories: true)
        try Data("Existing content".utf8).write(to: original)
        defer {
            doc.close()
            try? FileManager.default.removeItem(at: original)
            try? FileManager.default.removeItem(at: saved)
        }
        doc.save(nil)
        try await waitForQuickSave(doc)
        try check(doc.fileURL == saved, "Duplicate names must get a numeric suffix")
        try check(try String(contentsOf: original, encoding: .utf8) == "Existing content", "Original note must be untouched")
        try check(try String(contentsOf: saved, encoding: .utf8) == name + "\nNew content", "New note must contain its own text")
    }

    private static func testSaveAs() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent("Elsewhere.txt")
        let doc = makeNote("Initial text")
        defer {
            doc.close()
            try? FileManager.default.removeItem(at: folder)
        }
        let error = await save(doc, to: target)
        try check(error == nil, "Save As must succeed")
        try check(!doc.isScratch, "Save As must graduate scratch notes")
        try check(locationButton(doc)?.title == (target.path as NSString).abbreviatingWithTildeInPath, "Save As must update displayed location")
        doc.updateChangeCount(.changeDone)
        try check(doc.isDocumentEdited, "File-backed edits must be tracked")
        try check(doc.editorController?.window?.subtitle.hasPrefix("Edited · ") == true, "Edited state must be visible")
        doc.updateChangeCount(.changeCleared)
        try check(doc.editorController?.window?.subtitle.hasPrefix("Edited · ") == false, "Clean state must remove Edited subtitle")
    }

    private static func testFailedSave() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let obstacle = folder.appendingPathComponent("Not a folder")
        try Data("Obstacle".utf8).write(to: obstacle)
        let doc = makeNote("Keep this note safe")
        let scratch = try unwrap(doc.scratchURL)
        doc.flushScratch()
        defer {
            doc.close()
            try? FileManager.default.removeItem(at: scratch)
            try? FileManager.default.removeItem(at: folder)
        }
        let error = await save(doc, to: obstacle.appendingPathComponent("Note.txt"))
        try check(error != nil, "Invalid destination must fail")
        try check(doc.isScratch && doc.fileURL == nil, "Failed save must remain a scratch note")
        try check(doc.scratchURL == scratch, "Failed save must keep its backup location")
        try check(try String(contentsOf: scratch, encoding: .utf8) == "Keep this note safe", "Failed save must keep the backed-up text")
        try check(locationButton(doc)?.title == "⌘S saves to ~/Notes", "Failed save must not display a saved-file path")
    }

    private static func testFileBackedSave() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent("Explicit save.txt")
        let doc = makeNote("Initial text")
        defer {
            doc.close()
            try? FileManager.default.removeItem(at: folder)
        }
        let error = await save(doc, to: target)
        try check(error == nil, "Initial save must succeed")
        let editor = try unwrap(doc.editorController)
        editor.textView.insertText(" appended", replacementRange: NSRange(location: 12, length: 0))
        try await Task.sleep(nanoseconds: 50_000_000)
        try check(doc.isDocumentEdited, "Typing must mark the document edited through its undo manager")
        try check(try String(contentsOf: target, encoding: .utf8) == "Initial text", "Typing must not overwrite a file before explicit save")
        doc.save(nil)
        let deadline = Date().addingTimeInterval(5)
        while doc.isDocumentEdited && Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try check(!doc.isDocumentEdited, "Explicit save must clear edited state")
        try check(try String(contentsOf: target, encoding: .utf8) == "Initial text appended", "Explicit save must write edits to the same file")
    }

    private static func testEncodingRoundTrip() async throws {
        let text = "Račun: čćžšđ ČĆŽŠĐ\r\nDrugi red"
        let cp1250 = try unwrap(text.data(using: .windowsCP1250))
        let fixtures: [(String, Data, String?)] = [
            ("UTF-8", Data(text.utf8), text),
            ("UTF-8 with mark", Data([0xEF, 0xBB, 0xBF]) + Data(text.utf8), text),
            ("Windows-1250", cp1250, text),
            ("UTF-16 LE", Data([0xFF, 0xFE]) + (try unwrap(text.data(using: .utf16LittleEndian))), text),
            ("UTF-16 BE", Data([0xFE, 0xFF]) + (try unwrap(text.data(using: .utf16BigEndian))), text),
            ("Every byte", Data((0...255).map { UInt8($0) }), nil),
            ("Empty", Data(), ""),
        ]
        for (name, bytes, expected) in fixtures {
            let doc = Document()
            try doc.read(from: bytes, ofType: "public.plain-text")
            if let expected { try check(doc.content == expected, "\(name) must decode correctly") }
            // Through a real text view, which is what a save reads from.
            doc.addWindowController(EditorWindowController(document: doc))
            defer { doc.close() }
            try check(try doc.data(ofType: "public.plain-text") == bytes, "\(name) must save back byte for byte")
        }
        let doc = Document()
        try doc.read(from: cp1250, ofType: "public.plain-text")
        doc.content += " \u{1F4DD}"
        try check(try doc.data(ofType: "public.plain-text") == Data(doc.content.utf8), "Unsupported characters must move the file to UTF-8")
    }

    private static func testPasteCleaning() async throws {
        let messy = "a\u{200B}b\u{FEFF}\u{00AD}\u{FFFC} x\u{00A0}y\u{2003}z\r\none\rtwo\u{2028}three\nc\u{030C}\u{2060}"
        try check(TextScrubber.scrubInvisibles(messy) == "ab x y z\none\ntwo\nthree\nč", "Hidden characters and look-alikes must go")
        let family = "👨\u{200D}👩\u{200D}👧 „navodnici“ 5–10 €"
        try check(TextScrubber.scrubInvisibles(family) == family, "Visible characters must stay")

        // A styled paste through the real text view, from a private pasteboard's text.
        let doc = makeNote("")
        let scratch = try unwrap(doc.scratchURL)
        defer { doc.close(); try? FileManager.default.removeItem(at: scratch) }
        let view = try unwrap(doc.editorController?.textView)
        let styled = NSAttributedString(string: "Naslov", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 40), .foregroundColor: NSColor.red, .backgroundColor: NSColor.yellow,
            .link: "https://example.com"])
        view.insertText(TextScrubber.scrubInvisibles(styled.string), replacementRange: view.selectedRange())
        let attributes = try unwrap(view.textStorage).attributes(at: 0, effectiveRange: nil)
        try check((attributes[.font] as? NSFont) == Prefs.font, "Pasted text must use the note's font")
        try check(attributes[.link] == nil && attributes[.backgroundColor] == nil, "Pasted text must have no styling")
    }

    private static func testStatus() async throws {
        let text = "Prvi red\nDrugi čaj 📝\n\nkraj" as NSString
        let status = TextStatus(text, caret: text.range(of: "čaj").location)
        try check(status.line == 2 && status.column == 7, "Caret position, got \(status)")
        try check(status.words == 6 && status.characters == 27 - 1, "Counts, got \(status)")
        try check(TextStatus("", caret: 0).line == 1 && TextStatus("", caret: 0).words == 0, "Empty note")
        let long = String(repeating: "riječ\n", count: 10_000) as NSString
        let end = TextStatus(long, caret: long.length)
        try check(end.line == 10_001 && end.column == 1 && end.words == 10_000, "Counts across chunks, got \(end)")
    }

    private static func testNotesIndex() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let scratch = folder.appendingPathComponent("scratch"), notes = folder.appendingPathComponent("notes")
        for url in [scratch, notes] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("\n  Račun za Đuru\n120 eura".utf8).write(to: scratch.appendingPathComponent("a.txt"))
        try Data("Popis\nmlijeko".utf8).write(to: notes.appendingPathComponent("Popis.txt"))
        try Data().write(to: scratch.appendingPathComponent("empty.txt"))
        try Data([0xFF, 0xD8]).write(to: notes.appendingPathComponent("photo.jpg"))
        let all = NotesIndex.load(scratch: scratch, notes: notes)
        try check(all.count == 2, "Only real notes are listed, got \(all.map(\.title))")
        let invoice = try unwrap(NotesIndex.search("racun duru", in: all).first)
        try check(invoice.title == "Račun za Đuru" && invoice.preview == "120 eura" && invoice.isScratch, "Accents must not matter, got \(invoice)")
        try check(NotesIndex.search("MLIJEKO", in: all).map(\.title) == ["Popis"], "Body text must be searched")
        try check(NotesIndex.search("nema", in: all).isEmpty, "No false matches")
    }

    private static func testDiscard() async throws {
        let doc = makeNote("Throw me away")
        let scratch = try unwrap(doc.scratchURL)
        doc.flushScratch()
        doc.noteChanged()
        try check(FileManager.default.fileExists(atPath: scratch.path), "Scratch must be on disk")
        try FileManager.default.removeItem(at: scratch)
        doc.closeDiscarding()
        try await Task.sleep(nanoseconds: 1_000_000_000)
        try check(!FileManager.default.fileExists(atPath: scratch.path), "Discarded note must stay gone")
    }

    private static func testLargeNote() async throws {
        let doc = makeNote(String(repeating: "Ovo je red teksta s nekoliko riječi.\n", count: 135_000))
        let scratch = try unwrap(doc.scratchURL)
        defer { doc.closeDiscarding(); try? FileManager.default.removeItem(at: scratch) }
        let view = try unwrap(doc.editorController?.textView)
        view.setSelectedRange(NSRange(location: 1000, length: 0))
        var times: [Double] = []
        for _ in 0..<30 {
            let start = CFAbsoluteTimeGetCurrent()
            view.insertText("a", replacementRange: view.selectedRange())
            times.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
        }
        let median = times.sorted()[15]
        let countStart = CFAbsoluteTimeGetCurrent()
        doc.editorController?.refreshStatus()
        print(String(format: "      key %.2f ms, slowest %.2f ms, count %.1f ms", median, times.max()!, (CFAbsoluteTimeGetCurrent() - countStart) * 1000))
        try check(median < 8, "A key press must fit in a screen frame, took \(median) ms")
    }

    private static func testMove() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let initial = folder.appendingPathComponent("Before.txt")
        let moved = folder.appendingPathComponent("After.txt")
        let doc = makeNote("Moving a note")
        defer {
            doc.close()
            try? FileManager.default.removeItem(at: folder)
        }
        let error = await save(doc, to: initial)
        try check(error == nil, "Initial save must succeed")
        let moveError: Error? = await withCheckedContinuation { continuation in
            doc.move(to: moved) { continuation.resume(returning: $0) }
        }
        try check(moveError == nil, "Move must succeed")
        try check(doc.fileURL == moved, "Document must track new location")
        try check(locationButton(doc)?.title == (moved.path as NSString).abbreviatingWithTildeInPath, "Move must refresh displayed location")
        try check(doc.editorController?.window?.representedURL == moved, "Move must update native represented URL")
    }
}
