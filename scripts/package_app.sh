#!/bin/bash
# Builds NotchRecApp via SwiftPM and assembles a signed NotchRec.app bundle.
# No Xcode project — the bundle is hand-assembled so TCC sees a proper app
# (its own bundle id + usage strings + code signature).
set -euo pipefail

PKG_DIR="$(cd "$(dirname "$0")/../RecorderEngine" && pwd)"
DIST_DIR="$(cd "$(dirname "$0")/.." && pwd)/dist"
APP="$DIST_DIR/NotchRec.app"
BUNDLE_ID="com.notchrec.app"
# Set NOTCHREC_SIGN_IDENTITY to your Apple Developer certificate fingerprint,
# or leave unset / use "-" for ad-hoc signing (loses TCC permission stability).
# Default to the developer-account cert in the keychain (Developer ID first,
# then Apple Development); only fall back to ad-hoc when neither exists.
DEFAULT_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Developer ID Application/ {print $2; exit}')"
[ -n "$DEFAULT_IDENTITY" ] || DEFAULT_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}')"
IDENTITY="${NOTCHREC_SIGN_IDENTITY:-${DEFAULT_IDENTITY:--}}"
CONFIG="${1:-release}"

echo "▶︎ Building NotchRecApp ($CONFIG)…"
( cd "$PKG_DIR" && swift build -c "$CONFIG" --product NotchRecApp )
BIN_DIR="$(cd "$PKG_DIR" && swift build -c "$CONFIG" --show-bin-path)"
BIN="$BIN_DIR/NotchRecApp"
[ -x "$BIN" ] || { echo "ERROR: NotchRecApp binary not found"; exit 1; }

echo "▶︎ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/NotchRec"

# Sparkle.framework (auto-update). SwiftPM leaves the prebuilt xcframework in
# .build/artifacts; copy the macOS slice into Contents/Frameworks and point the
# executable at it. The framework must be signed *before* the app bundle.
SPARKLE_FW="$(find "$PKG_DIR/.build/artifacts" -type d -name "Sparkle.framework" 2>/dev/null | head -1)"
if [ -n "$SPARKLE_FW" ]; then
    mkdir -p "$APP/Contents/Frameworks"
    cp -R "$SPARKLE_FW" "$APP/Contents/Frameworks/"
    install_name_tool -add_rpath "@executable_path/../Frameworks" \
        "$APP/Contents/MacOS/NotchRec" 2>/dev/null || true
    echo "▶︎ Embedded Sparkle.framework"
else
    echo "warning: Sparkle.framework not found in .build/artifacts"
fi

# App icon (assets/NotchRec.icns — generated from assets/icon.svg via iconutil)
ASSETS_DIR="$(cd "$(dirname "$0")/../assets" && pwd)"
if [ -f "$ASSETS_DIR/NotchRec.icns" ]; then
    cp "$ASSETS_DIR/NotchRec.icns" "$APP/Contents/Resources/NotchRec.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>NotchRec</string>
    <key>CFBundleDisplayName</key>     <string>NotchRec</string>
    <key>CFBundleIdentifier</key>      <string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key>      <string>NotchRec</string>
    <key>CFBundleIconFile</key>        <string>NotchRec</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleShortVersionString</key> <string>1.0.1</string>
    <key>CFBundleVersion</key>         <string>2</string>
    <key>LSMinimumSystemVersion</key>  <string>14.0</string>
    <key>LSUIElement</key>             <true/>
    <key>NSHighResolutionCapable</key> <true/>
    <key>NSPrincipalClass</key>        <string>NSApplication</string>
    <key>NSCameraUsageDescription</key>
        <string>NotchRec shows your camera as a circular bubble in the recording.</string>
    <key>NSMicrophoneUsageDescription</key>
        <string>NotchRec records your microphone into the screen recording.</string>
    <key>SUFeedURL</key>
        <string>https://raw.githubusercontent.com/h-k-c/notchrec/main/appcast.xml</string>
    <key>SUPublicEDKey</key>
        <string>oZbK6h0R4eqy7h8ve0FeYhw7NFpOAdY9omn2fRxx/cU=</string>
    <key>SUEnableAutomaticChecks</key> <true/>
    <key>SUAutomaticallyUpdate</key>    <false/>
    <key>SUScheduledCheckInterval</key>  <integer>86400</integer>
    <key>NSScreenCaptureUsageDescription</key>
        <string>NotchRec records your screen to create videos.</string>
</dict>
</plist>
PLIST

ENTITLEMENTS="$DIST_DIR/notchrec.entitlements"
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
if [ -d "$APP/Contents/Frameworks/Sparkle.framework" ]; then
    FW="$APP/Contents/Frameworks/Sparkle.framework"
    # Sign inside-out: nested helpers first, then the framework, then the app.
    # Notarization rejects anything nested that lacks a Developer ID signature
    # or a secure timestamp, and `codesign` on the framework alone does not
    # reach the helpers inside it.
    for item in \
        "$FW/Versions/B/Autoupdate" \
        "$FW/Versions/B/Updater.app" \
        "$FW/Versions/B/XPCServices/Downloader.xpc" \
        "$FW/Versions/B/XPCServices/Installer.xpc"; do
        [ -e "$item" ] || continue
        codesign --force --options runtime --timestamp \
            --sign "$IDENTITY" "$item"
    done
    codesign --force --options runtime --timestamp --sign "$IDENTITY" "$FW"
fi

codesign --force --options runtime \
    --entitlements "$ENTITLEMENTS" \
    --identifier "$BUNDLE_ID" \
    --sign "$IDENTITY" \
    --timestamp \
    "$APP"

echo "▶︎ Verifying…"
codesign --verify --verbose=2 "$APP"
echo "✓ Built $APP"
