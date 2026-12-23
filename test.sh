#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/notepadair-tests.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT
mkdir -p "$TEST_ROOT/home"
SOURCES=()
for file in "$ROOT"/Sources/NotepadAir/*.swift; do
  [ "$(basename "$file")" = main.swift ] || SOURCES+=("$file")
done
swiftc -O -swift-version 5 \
  "${SOURCES[@]}" \
  "$ROOT/Tests/NotepadAirTests/DocumentTests.swift" \
  -o "$TEST_ROOT/NativeTests"
# Foundation uses this home for Notes, scratch backups, and preferences.
# The user's real notes are never test fixtures.
CFFIXED_USER_HOME="$TEST_ROOT/home" "$TEST_ROOT/NativeTests"
