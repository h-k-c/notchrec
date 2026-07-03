#!/bin/bash
# Builds VideoLoomApp via SwiftPM and assembles a signed VideoLoom.app bundle.
# No Xcode project — the bundle is hand-assembled so TCC sees a proper app
# (its own bundle id + usage strings + code signature).
set -euo pipefail

PKG_DIR="$(cd "$(dirname "$0")/../RecorderEngine" && pwd)"
DIST_DIR="$(cd "$(dirname "$0")/.." && pwd)/dist"
APP="$DIST_DIR/VideoLoom.app"
BUNDLE_ID="com.auralink.recorder"
# Set VIDEOLOOM_SIGN_IDENTITY to your Apple Developer certificate fingerprint,
# or leave unset / use "-" for ad-hoc signing (loses TCC permission stability).
# Default to the developer-account cert in the keychain (Developer ID first,
# then Apple Development); only fall back to ad-hoc when neither exists.
DEFAULT_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Developer ID Application/ {print $2; exit}')"
[ -n "$DEFAULT_IDENTITY" ] || DEFAULT_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}')"
IDENTITY="${VIDEOLOOM_SIGN_IDENTITY:-${DEFAULT_IDENTITY:--}}"
CONFIG="${1:-release}"

export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer

echo "▶︎ Building VideoLoomApp + VideoLoomPlugin ($CONFIG)…"
# NOTE: repeated --product flags do NOT accumulate — the last one wins and the
# app silently never rebuilds. Build each product explicitly, and resolve the
# bin dir from SwiftPM instead of guessing (a stale .build/<config>/ copy once
# shipped a weeks-old binary).
( cd "$PKG_DIR" && swift build -c "$CONFIG" --product VideoLoomApp )
( cd "$PKG_DIR" && swift build -c "$CONFIG" --product VideoLoomPlugin )
BIN_DIR="$(cd "$PKG_DIR" && swift build -c "$CONFIG" --show-bin-path)"
BIN="$BIN_DIR/VideoLoomApp"
PLUGIN_BIN="$BIN_DIR/VideoLoomPlugin"
[ -x "$BIN" ] || { echo "ERROR: VideoLoomApp binary not found"; exit 1; }
[ -x "$PLUGIN_BIN" ] || { echo "ERROR: VideoLoomPlugin binary not found"; exit 1; }

echo "▶︎ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/VideoLoom"
cp "$PLUGIN_BIN" "$APP/Contents/MacOS/VideoLoomPlugin"

# App icon (assets/VideoLoom.icns — generated from assets/icon.svg via iconutil)
ASSETS_DIR="$(cd "$(dirname "$0")/../assets" && pwd)"
if [ -f "$ASSETS_DIR/VideoLoom.icns" ]; then
    cp "$ASSETS_DIR/VideoLoom.icns" "$APP/Contents/Resources/VideoLoom.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>VideoLoom</string>
    <key>CFBundleDisplayName</key>     <string>VideoLoom</string>
    <key>CFBundleIdentifier</key>      <string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key>      <string>VideoLoom</string>
    <key>CFBundleIconFile</key>        <string>VideoLoom</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleShortVersionString</key> <string>0.1.0</string>
    <key>CFBundleVersion</key>         <string>1</string>
    <key>LSMinimumSystemVersion</key>  <string>14.0</string>
    <key>LSUIElement</key>             <true/>
    <key>NSHighResolutionCapable</key> <true/>
    <key>NSPrincipalClass</key>        <string>NSApplication</string>
    <key>NSCameraUsageDescription</key>
        <string>VideoLoom shows your camera as a circular bubble in the recording.</string>
    <key>NSMicrophoneUsageDescription</key>
        <string>VideoLoom records your microphone into the screen recording.</string>
</dict>
</plist>
PLIST

ENTITLEMENTS="$DIST_DIR/videoloom.entitlements"
cat > "$ENTITLEMENTS" <<ENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.device.camera</key>       <true/>
    <key>com.apple.security.device.audio-input</key>  <true/>
</dict>
</plist>
ENT

echo "▶︎ Signing…"
# Sign the plugin binary first with its own identifier so it remains valid
# when AuraLink extracts and runs it outside this app bundle.
codesign --force --options runtime \
    --identifier "com.videoloom.plugin" \
    --sign "$IDENTITY" \
    --timestamp=none \
    "$APP/Contents/MacOS/VideoLoomPlugin"
# Then sign the outer app bundle (main executable + resources).
codesign --force --options runtime \
    --entitlements "$ENTITLEMENTS" \
    --identifier "$BUNDLE_ID" \
    --sign "$IDENTITY" \
    --timestamp=none \
    "$APP"

echo "▶︎ Verifying…"
codesign --verify --verbose=2 "$APP"
echo "✓ Built $APP"
