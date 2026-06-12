# Notepad Air

The Windows Notepad idea, done right for macOS: a dead-simple plain-text
scratchpad that strips **all** formatting from anything you paste into it.
Native AppKit, zero dependencies, instant launch.

## The point

Paste anything — Word, web pages, PDFs, styled email — and it lands as bare
default text. No fonts, no colors, no watermark cruft, no hidden styling.
Plain text in, plain text out, always.

## The save model

Two kinds of documents, two opposite philosophies — both mean "never think
about saving":

- **Scratch notes** (anything you ⌘N or get on launch): zero ceremony. They
  silently self-persist (debounced, to Application Support) and come back on
  relaunch. Closing never asks anything; an emptied note just disappears.
  ⌘S graduates a scratch note to a real file: one keystroke, no panel —
  straight to `~/Notes/<first line>.txt`. Save As… still offers a location.
- **Real files** (opened from disk): Windows-Notepad semantics. The file on
  disk never changes until you explicitly ⌘S; closing with unsaved edits
  asks Save / Don't Save / Cancel.

## Features

- **Plain text only** — rich pastes (RTF/HTML/Word) are stripped to characters
- **Watermark scrubbing** — every paste drops invisible junk: zero-width
  spaces (the classic text watermark), BOMs, soft hyphens, bidi controls;
  NBSP variants become plain spaces. ZWJ/ZWNJ are kept (emoji, scripts).
- **Clean Text** (⇧⌘K) — the scrub plus smart quotes/dashes/ellipses → ASCII
- **Tabs** — windows merge into native tabs
- **Find & Replace** — ⌘F / ⌥⌘F (native find bar)
- **Status bar** — live line/column, word count, char count, selection size
- **Word wrap toggle** — ⌥⌘L
- **Font** — monospaced (default) or system, ⌘+/⌘−/⌘0 zoom; app-wide setting
- **Insert Date & Time** — ⇧⌘D (the Notepad F5 homage)
- **Drag a file onto a note** — opens it as its own document
- **Per-note window frames** — each note remembers its size and position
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
  for legacy encodings), print support; scratch-note lifecycle (self-persist,
  restore, ⌘S graduation to ~/Notes)
- `EditorWindowController.swift` — window + `PlainTextView` (paste-scrubbing,
  drop-to-open NSTextView) + status bar + per-note frame memory; `Prefs`
  holds app-wide font/wrap settings
- `TextScrubber.swift` — invisible-character scrub (paste) and typography
  normalization (Clean Text)

AppKit state restoration is disabled (`ApplePersistenceIgnoreState`) —
scratch restore and frame memory are the app's own, deterministic mechanisms.
