# Changelog

This project follows [Semantic Versioning](https://semver.org) and the
[Keep a Changelog](https://keepachangelog.com) format.

## [1.3.0] - 2026-12-23

First public release.

### Added
- All Notes (⇧⌘O): every scratch note and everything in `~/Notes`, with search.
- ⇧⌥N shows or hides your notes from any app while Notepad Air is running.
- Open at Login, which starts the app without opening a window.
- `notepadair://new` starts a note from another app.

### Changed
- Pasted text loses more hidden characters, and accents split by PDFs are
  rejoined.
- Typing in very large notes is faster: about 5 ms per key in a 5 MB note.

### Fixed
- Files that aren't UTF-8 are saved back in their original encoding. They used
  to be opened and saved with damaged characters.

## [1.2.0] - 2026-10-01

### Added
- Native toolbar, clickable file location, Notes Folder and Show in Finder.
- An Edited label for unsaved changes to real files.

### Fixed
- A failed quick save shows an error and keeps the scratch note.
