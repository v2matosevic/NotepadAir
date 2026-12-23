# Notepad Air

The Windows Notepad idea, done right for macOS: a dead-simple plain-text
scratchpad that strips **all** formatting from anything you paste into it.
Native AppKit, zero dependencies, instant launch.

## The point

Paste anything from Word, web pages, PDFs, or styled email and it lands as bare
default text. No fonts, no colors, no watermark cruft, no hidden styling.
Plain text in, plain text out, always.

## The save model

Two kinds of documents:

- Scratch notes (anything you ⌘N or get on launch): they
  silently self-persist (debounced, to Application Support) and come back on
  relaunch. Closing never asks anything; an emptied note just disappears.
  ⌘S graduates a scratch note to a real file with one keystroke and no panel,
  straight to `~/Notes/<first line>.txt`. Save As… still offers a location.
- Real files (opened from disk): Windows-Notepad semantics. The file on
  disk never changes until you explicitly ⌘S; closing with unsaved edits
  asks Save / Don't Save / Cancel.

The editor shows `⌘S saves to ~/Notes` before the first save, then the saved
file's path. Click that path or use File > Show in Finder to reveal the file.
File > Open Notes Folder opens `~/Notes` even when no document is open.
Scratch backups live in `~/Library/Application Support/NotepadAir/Scratch`.
Quick-save failures show an error and keep the note as a scratch note.

## Features

- ⇧⌥N from any app brings your notes forward, and puts them away again. It
  works while Notepad Air is running; turn on Open at Login in the app menu to
  have it ready after a restart, with no window opening by itself.
- All Notes (⇧⌘O): every scratch note and everything in `~/Notes`, newest first.
  Type to search the text; accents don't matter, so `racun` finds `Račun`.
- Native Mac toolbar: New, Open, Save, All Notes, Show in Finder, and Find.
  View > Customize Toolbar adds Notes Folder and Word Wrap or rearranges actions.
- Visible file location, native document icon, and an Edited subtitle for
  unsaved changes to real files.
- Plain text only: rich pastes (RTF/HTML/Word) are stripped to characters
- Watermark scrubbing: every paste drops invisible junk: zero-width
  spaces (the classic text watermark), BOMs, soft hyphens, bidi controls;
  NBSP variants become plain spaces, every
  line break becomes a normal one, and split accents from PDFs are rejoined.
  Text dragged in from another app gets the same cleaning. ZWJ/ZWNJ are kept (emoji, scripts).
- Clean Text (⇧⌘K): the scrub plus smart quotes/dashes/ellipses → ASCII
- Tabs: windows merge into native tabs; View > Show Tab Bar reveals the tabs
- Find & Replace: ⌘F / ⌥⌘F (native find bar)
- Status bar: live line/column, word count, char count, selection size
- Word wrap toggle: ⌥⌘L
- Font: monospaced (default) or system, ⌘+/⌘−/⌘0 zoom; app-wide setting
- Insert Date & Time: ⇧⌘D (the Notepad F5 homage)
- Drag a file onto a note: opens it as its own document
- Per-note window frames: each note remembers its size and position
- Print, Open Recent, and dark mode from AppKit

## Install

Needs macOS 13 or later. The download is for Apple silicon; on an Intel Mac,
build from source.

Get the latest zip from [Releases](https://github.com/v2matosevic/NotepadAir/releases),
unzip it and move `NotepadAir.app` to `/Applications`. The app isn't notarized by
Apple, so macOS blocks the first launch. To allow it, run:

```sh
xattr -dr com.apple.quarantine /Applications/NotepadAir.app
```

## Build & run

```sh
./build.sh          # swift build + assemble NotepadAir.app + codesign
open NotepadAir.app
```

Needs only Command Line Tools (no Xcode.app). Regenerate the icon master with
`swift icon/make-icon.swift`.

Run `./test.sh` for native save and document-location regression checks.
The tests use hidden windows and an isolated home directory, so they never
write test notes into your own Notes folder. XCTest is not required.

## Architecture

SwiftPM executable, NSDocument-based:

- `main.swift` / `AppDelegate.swift`: programmatic NSApplication, no nibs
- `MenuBuilder.swift`: full main menu built in code
- `TextFileEncoding.swift`: detects UTF-8, UTF-16 and Windows-1250 files and
  saves them back in the same encoding
- `Document.swift`: NSDocument subclass, plain text, print support; scratch-note lifecycle (self-persist,
  restore, ⌘S graduation to ~/Notes)
- `EditorWindowController.swift`: window + `PlainTextView` (paste-scrubbing,
  drop-to-open NSTextView) + status bar + per-note frame memory; `Prefs`
  holds app-wide font/wrap settings
- `NotesIndex.swift` / `NotesPanel.swift`: the All Notes list and its search
- `TextStatus.swift`: status bar counts in one pass
- `HotKey.swift`: the ⇧⌥N shortcut
- `TextScrubber.swift`: invisible-character scrub (paste) and typography
  normalization (Clean Text)

AppKit state restoration is disabled (`ApplePersistenceIgnoreState`):
scratch restore and frame memory are the app's own, deterministic mechanisms.

Changes in each version are in [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
