import Foundation

/// One note on disk: a scratch note, or a text file in ~/Notes.
struct NoteEntry: Equatable {
    let url: URL
    let title: String
    let preview: String
    let modified: Date
    let isScratch: Bool
    fileprivate let searchText: String
}

enum NotesIndex {
    /// Reads every note, newest first. Safe to call off the main thread.
    static func load(scratch: URL = Document.scratchDir, notes: URL = Document.quickSaveDir) -> [NoteEntry] {
        (entries(in: scratch, isScratch: true) + entries(in: notes, isScratch: false))
            .sorted { $0.modified > $1.modified }
    }

    /// Every typed word has to appear somewhere in the note or its file name.
    static func search(_ query: String, in entries: [NoteEntry]) -> [NoteEntry] {
        let words = fold(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return entries }
        return entries.filter { entry in words.allSatisfy { entry.searchText.contains($0) } }
    }

    private static func entries(in folder: URL, isScratch: Bool) -> [NoteEntry] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
        return files.compactMap { url in
            guard ["txt", "md", "text"].contains(url.pathExtension.lowercased()),
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let handle = try? FileHandle(forReadingFrom: url) else { return nil }
            defer { try? handle.close() }
            // The first megabyte is plenty to list and search a note.
            let data = (try? handle.read(upToCount: 1 << 20)) ?? Data()
            if isScratch && data.isEmpty { return nil }

            let text = TextFileEncoding.decode(data).text
            let lines = text.split(whereSeparator: \.isNewline).lazy
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let name = url.deletingPathExtension().lastPathComponent
            let first = lines.first.map { String($0.prefix(120)) } ?? ""
            let title = isScratch ? first : name
            // Quick-saved files are named after their first line: show the next one.
            let body = first.hasPrefix(title.prefix(30)) ? lines.dropFirst().first : lines.first
            return NoteEntry(url: url, title: title.isEmpty ? "Untitled" : title,
                             preview: body.map { String($0.prefix(160)) } ?? "",
                             modified: values.contentModificationDate ?? .distantPast,
                             isScratch: isScratch,
                             searchText: fold((isScratch ? "" : name + "\n") + text))
        }
    }

    /// Case and accents don't matter: "racun" finds "Račun".
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
    }
}
