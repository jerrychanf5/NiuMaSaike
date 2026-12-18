#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
VERSION="${1:-1.3.0}"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][A-Za-z0-9]+)?$ ]]; then echo "Invalid version: $VERSION" >&2; exit 1; fi
APP_BUNDLE="$DIST_DIR/牛马赛克.app"
DMG_OUT="$DIST_DIR/NiuMaSaike-v${VERSION}-macOS-arm64.dmg"
mkdir -p "$DIST_DIR"
DMG_STAGING="$(mktemp -d "$DIST_DIR/dmg-staging.XXXXXX")"
trap 'rm -rf "$DMG_STAGING"' EXIT

if [ ! -d "$APP_BUNDLE" ] || [[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null)" != "$VERSION" ]]; then
    "$ROOT_DIR/scripts/package_app.sh" "$VERSION"
fi

echo "💿 Creating distributable DMG: $DMG_OUT"
case "$DMG_OUT" in "$DIST_DIR"/*) ;; *) echo "DMG output must be inside dist" >&2; exit 1 ;; esac
[[ ! -d "$DMG_OUT" ]] || { echo "DMG output is a directory" >&2; exit 1; }
rm -f "$DMG_OUT"

cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "牛马赛克 NiuMaSaike v${VERSION}" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_OUT"

echo "✅ Created DMG:"
printf '%s\n' "$DMG_OUT"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG_OUT")") | tee "${DMG_OUT}.sha256"
