#!/usr/bin/env bash
set -euo pipefail

APP_NAME="NotepadAir"
DISPLAY_NAME="Notepad Air"
BUNDLE_ID="com.version2.notepadair"
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT/.build/release"
APP_DIR="$ROOT/$APP_NAME.app"

# Stable self-signed identity (same scheme as Snipper/talkty). Notepad Air
# needs no TCC grants, so the ad-hoc fallback is perfectly fine here.
SIGN_KC="$HOME/Library/Keychains/notepadair-codesign.keychain-db"
SIGN_ID="NotepadAir Code Signing"
SIGN_PASS_FILE="$ROOT/.signing/keychain-pass"
ICON_SRC="$ROOT/icon/AppIcon.png"   # 1024×1024 master (regenerate via icon/make-icon.swift)

echo "▸ Building $APP_NAME (release)…"
swift build -c release --package-path "$ROOT"

echo "▸ Assembling $APP_NAME.app…"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BUILD_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>${APP_NAME}</string>
  <key>CFBundleDisplayName</key><string>${DISPLAY_NAME}</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleVersion</key><string>4</string>
  <key>CFBundleShortVersionString</key><string>1.3</string>
  <key>CFBundleExecutable</key><string>${APP_NAME}</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>${BUNDLE_ID}</string>
      <key>CFBundleURLSchemes</key><array><string>notepadair</string></array>
    </dict>
  </array>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Plain Text</string>
      <key>CFBundleTypeRole</key><string>Editor</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.plain-text</string>
        <string>public.text</string>
      </array>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>NSDocumentClass</key><string>${APP_NAME}.Document</string>
    </dict>
  </array>
  <key>NSHumanReadableCopyright</key><string>Version2</string>
</dict>
</plist>
PLIST

# Build the .icns from the 1024px master and drop it in the bundle.
if [ -f "$ICON_SRC" ]; then
  echo "▸ Generating app icon…"
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for s in 16 32 128 256 512; do
    sips -z "$s" "$s" "$ICON_SRC" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    d=$(( s * 2 ))
    sips -z "$d" "$d" "$ICON_SRC" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
  rm -rf "$(dirname "$ICONSET")"
fi

if [ -f "$SIGN_PASS_FILE" ]; then
  security unlock-keychain -p "$(cat "$SIGN_PASS_FILE")" "$SIGN_KC" 2>/dev/null || true
fi
if security find-identity -v -p codesigning "$SIGN_KC" 2>/dev/null | grep -q "$SIGN_ID"; then
  echo "▸ Code signing with stable identity '$SIGN_ID'…"
  CURRENT=$(security list-keychains -d user | sed 's/"//g' | xargs)
  case " $CURRENT " in
    *" $SIGN_KC "*) : ;;
    *) security list-keychains -d user -s "$SIGN_KC" $CURRENT >/dev/null ;;
  esac
  codesign --force --deep --sign "$SIGN_ID" "$APP_DIR"
else
  echo "▸ Code signing (ad-hoc)…"
  codesign --force --deep --sign - "$APP_DIR"
fi

echo "✓ Built: $APP_DIR"
echo "  Run with:  open \"$APP_DIR\""
