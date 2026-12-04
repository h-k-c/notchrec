#!/bin/bash
# Build → sign → notarize → staple → zip → appcast entry.
#
# One-time setup (stores the Apple ID app-specific password in the keychain):
#   xcrun notarytool store-credentials "notchrec" \
#       --apple-id "you@example.com" --team-id "7T73244V8V"
#
# Usage:
#   ./scripts/release.sh            # build, notarize, staple, zip, update appcast
#   NOTARIZE=0 ./scripts/release.sh # skip notarization (local test)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
APP="$DIST/NotchRec.app"
PROFILE="${NOTARY_PROFILE:-notchrec}"
NOTARIZE="${NOTARIZE:-1}"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist" 2>/dev/null || echo "")"
BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist" 2>/dev/null || echo "")"

echo "▶︎ Building…"
"$ROOT/scripts/package_app.sh" | tail -3

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist")"
ZIP="$DIST/NotchRec-$VERSION.zip"

# ---------------------------------------------------------------- notarization
if [ "$NOTARIZE" = "1" ]; then
    if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
        echo "ERROR: no notarytool credentials for profile '$PROFILE'."
        echo "Run once:"
        echo "  xcrun notarytool store-credentials \"$PROFILE\" \\"
        echo "      --apple-id \"<your Apple ID>\" --team-id \"7T73244V8V\""
        exit 1
    fi

    echo "▶︎ Notarizing $VERSION (this usually takes 1–5 minutes)…"
    rm -f "$ZIP"
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
    xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait

    echo "▶︎ Stapling the ticket…"
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
else
    echo "▶︎ Skipping notarization (NOTARIZE=0)"
fi

# ------------------------------------------------------------------------ zip
echo "▶︎ Packaging…"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
SIZE="$(stat -f%z "$ZIP")"

# ------------------------------------------------------------------- appcast
SIGN_UPDATE="$ROOT/RecorderEngine/.build/artifacts/sparkle/Sparkle/bin/sign_update"
if [ -x "$SIGN_UPDATE" ]; then
    SIG_LINE="$("$SIGN_UPDATE" "$ZIP")"   # sparkle:edSignature="…" length="…"
else
    echo "WARNING: sign_update not found — appcast entry will be unsigned"
    SIG_LINE='sparkle:edSignature="" length="0"'
fi

URL="https://github.com/h-k-c/notchrec/releases/download/v$VERSION/NotchRec-$VERSION.zip"
APPCAST="$ROOT/appcast.xml"

cat > "$APPCAST" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>NotchRec</title>
    <link>https://github.com/h-k-c/notchrec</link>
    <description>NotchRec release feed</description>
    <language>en</language>
    <item>
      <title>Version $VERSION</title>
      <pubDate>$(date -R)</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <description><![CDATA[See https://github.com/h-k-c/notchrec/releases/tag/v$VERSION]]></description>
      <enclosure url="$URL" $SIG_LINE type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML

echo
echo "✓ Release $VERSION ready"
echo "  artifact : $ZIP"
echo "  sha256   : $SHA"
echo "  bytes    : $SIZE"
echo "  appcast  : $APPCAST"
echo
echo "Next:"
echo "  git add appcast.xml && git commit -m \"chore(release): v$VERSION\" && git push"
echo "  gh release create v$VERSION \"$ZIP\" --title \"NotchRec v$VERSION\" --notes-file <notes.md>"
