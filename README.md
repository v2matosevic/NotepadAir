# Notepad Air

The Windows Notepad idea, done right for macOS: a dead-simple plain-text
scratchpad that strips **all** formatting from anything you paste into it.
Native AppKit, zero dependencies, instant launch.

## The point

Paste anything — Word, web pages, PDFs, styled email — and it lands as bare
default text. No fonts, no colors, no watermark cruft, no hidden styling.
Plain text in, plain text out, always.

## Features

- **Plain text only** — rich pastes (RTF/HTML/Word) are stripped to characters
- **Autosave** — macOS-standard (like TextEdit): edits persist without ⌘S,
  untitled scratch notes survive relaunch, `File ▸ Revert to Saved` undoes
- **Tabs** — windows merge into native tabs
- **Find & Replace** — ⌘F / ⌥⌘F (native find bar)
- **Status bar** — live line/column, word count, char count, selection size
- **Word wrap toggle** — ⌥⌘L
- **Font** — monospaced (default) or system, ⌘+/⌘−/⌘0 zoom; app-wide setting
- **Insert Date & Time** — ⇧⌘D (the Notepad F5 homage)
- Print, Open Recent, dark mode — for free from AppKit

## Build & run

```sh
./build.sh          # swift build + assemble NotepadAir.app + codesign
open NotepadAir.app
```

Needs only Command Line Tools (no Xcode.app). Regenerate the icon master with
`swift icon/make-icon.swift`.

## Architecture

SwiftPM executable (same scaffold as Snipper/talkty-mac), NSDocument-based:

- `main.swift` / `AppDelegate.swift` — programmatic NSApplication, no nibs
- `MenuBuilder.swift` — full main menu built in code
- `Document.swift` — NSDocument subclass, UTF-8 plain text (lossy fallback
  for legacy encodings), print support
- `EditorWindowController.swift` — window + `PlainTextView` (paste-stripping
  NSTextView) + status bar; `Prefs` holds app-wide font/wrap settings
