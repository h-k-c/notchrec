#!/bin/bash
# One-command release: bump version → build → notarize → staple → zip →
# appcast → GitHub release.
#
#   ./scripts/release.sh 1.0.2                       # full release
#   ./scripts/release.sh 1.0.2 --notes notes.md      # custom release notes
#   ./scripts/release.sh --dry-run                   # build only, no publish
#
# Credentials live in scripts/notary.env (gitignored). Create it once with:
#   NOTARY_KEY="$HOME/.appstoreconnect/private_keys/AuthKey_XXXX.p8"
#   NOTARY_KEY_ID="XXXXXXXXXX"
#   NOTARY_ISSUER="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
APP="$DIST/NotchRec.app"
PKG="$ROOT/scripts/package_app.sh"

VERSION=""
NOTES=""
DRY_RUN=0
while [ $# -gt 0 ]; do
    case "$1" in
        --notes)   NOTES="$2"; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *)         VERSION="$1"; shift ;;
    esac
done

# ---------------------------------------------------------------- credentials
if [ -f "$ROOT/scripts/notary.env" ]; then
    # shellcheck disable=SC1091
    source "$ROOT/scripts/notary.env"
fi

# github.com is not reachable directly on this network — use the local proxy
# when one is listening and nothing was configured explicitly.
if [ -z "${HTTPS_PROXY:-}" ] && nc -z 127.0.0.1 10808 2>/dev/null; then
    export HTTPS_PROXY="socks5h://127.0.0.1:10808"
    export HTTP_PROXY="$HTTPS_PROXY"
fi

# ------------------------------------------------------------------- version
if [ -n "$VERSION" ]; then
    OLD="$(/usr/bin/sed -n '/<key>CFBundleShortVersionString<\/key>/s/.*<string>\(.*\)<\/string>.*/\1/p' "$PKG" | head -1)"
    echo "▶︎ Version → $VERSION (was ${OLD:-unknown})"
    /usr/bin/sed -i '' \
        "s|<key>CFBundleShortVersionString</key> <string>[^<]*</string>|<key>CFBundleShortVersionString</key> <string>$VERSION</string>|" "$PKG"
    # build number: bump by the patch component
    PATCH="${VERSION##*.}"
    [[ "$PATCH" =~ ^[0-9]+$ ]] || PATCH=1
    /usr/bin/sed -i '' \
        "s|<key>CFBundleVersion</key>         <string>[^<]*</string>|<key>CFBundleVersion</key>         <string>$PATCH</string>|" "$PKG"
else
    VERSION="$(/usr/bin/sed -n '/<key>CFBundleShortVersionString<\/key>/s/.*<string>\(.*\)<\/string>.*/\1/p' "$PKG" | head -1)"
    echo "▶︎ Version stays $VERSION (pass a version to bump, e.g. ./scripts/release.sh 1.0.2)"
fi

# --------------------------------------------------------------------- build
echo "▶︎ Building…"
"$ROOT/scripts/package_app.sh" | tail -2

BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist")"
ZIP="$DIST/NotchRec-$VERSION.zip"

# --------------------------------------------------------------- notarization
if [ "$DRY_RUN" = "1" ]; then
    echo "▶︎ Dry run — skipping notarization and publishing"
else
    if [ -z "${NOTARY_KEY:-}" ] || [ -z "${NOTARY_KEY_ID:-}" ] || [ -z "${NOTARY_ISSUER:-}" ]; then
        cat >&2 <<EOF
ERROR: notarization credentials missing.
Create $ROOT/scripts/notary.env with:
  NOTARY_KEY="\$HOME/.appstoreconnect/private_keys/AuthKey_XXXX.p8"
  NOTARY_KEY_ID="XXXXXXXXXX"
  NOTARY_ISSUER="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
EOF
        exit 1
    fi

    echo "▶︎ Notarizing $VERSION (1–5 min)…"
    rm -f "$ZIP"
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
    xcrun notarytool submit "$ZIP" \
        --key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" \
        --wait | grep -E "status:|id:"

    echo "▶︎ Stapling…"
    xcrun stapler staple "$APP" >/dev/null
    xcrun stapler validate "$APP" | tail -1
fi

# ------------------------------------------------------------------------- zip
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"

# --------------------------------------------------------------------- appcast
SIGN_UPDATE="$ROOT/RecorderEngine/.build/artifacts/sparkle/Sparkle/bin/sign_update"
[ -x "$SIGN_UPDATE" ] || { echo "ERROR: sign_update missing (run package_app.sh once)"; exit 1; }
SIG_LINE="$("$SIGN_UPDATE" "$ZIP")"
URL="https://github.com/h-k-c/notchrec/releases/download/v$VERSION/NotchRec-$VERSION.zip"

cat > "$ROOT/appcast.xml" <<XML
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
echo "✓ $ZIP"
echo "  sha256: $SHA"

if [ "$DRY_RUN" = "1" ]; then
    echo "▶︎ Dry run — nothing published. appcast.xml updated locally."
    exit 0
fi

# -------------------------------------------------------------------- publish
echo "▶︎ Publishing GitHub release v$VERSION…"
if gh release view "v$VERSION" >/dev/null 2>&1; then
    gh release upload "v$VERSION" "$ZIP" --clobber
else
    if [ -n "$NOTES" ] && [ -f "$NOTES" ]; then
        gh release create "v$VERSION" "$ZIP" --title "NotchRec v$VERSION" --notes-file "$NOTES"
    else
        gh release create "v$VERSION" "$ZIP" --title "NotchRec v$VERSION" --generate-notes
    fi
fi

echo "▶︎ Pushing version bump + appcast…"
git -C "$ROOT" add appcast.xml scripts/package_app.sh
git -C "$ROOT" commit -q -m "chore(release): v$VERSION" || echo "  (nothing to commit)"
git -C "$ROOT" push origin main

echo
echo "✓ Done — https://github.com/h-k-c/notchrec/releases/tag/v$VERSION"
