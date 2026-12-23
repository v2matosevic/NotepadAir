#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/notepadair-tests.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT
mkdir -p "$TEST_ROOT/home"
swiftc -swift-version 5 \
  "$ROOT/Sources/NotepadAir/AppDelegate.swift" \
  "$ROOT/Sources/NotepadAir/Document.swift" \
  "$ROOT/Sources/NotepadAir/EditorWindowController.swift" \
  "$ROOT/Sources/NotepadAir/MenuBuilder.swift" \
  "$ROOT/Sources/NotepadAir/TextFileEncoding.swift" \
  "$ROOT/Sources/NotepadAir/TextScrubber.swift" \
  "$ROOT/Tests/NotepadAirTests/DocumentTests.swift" \
  -o "$TEST_ROOT/NativeTests"
# Foundation uses this home for Notes, scratch backups, and preferences.
# The user's real notes are never test fixtures.
CFFIXED_USER_HOME="$TEST_ROOT/home" "$TEST_ROOT/NativeTests"
