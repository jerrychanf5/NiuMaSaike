#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
VERSION="${1:-1.0.0}"
APP_BUNDLE="$DIST_DIR/牛马赛克.app"
DMG_STAGING="$DIST_DIR/dmg-staging"
DMG_OUT="$DIST_DIR/NiuMaSaike-v${VERSION}-macOS-arm64.dmg"

if [ ! -d "$APP_BUNDLE" ]; then
    "$ROOT_DIR/scripts/package_app.sh" "$VERSION"
fi

echo "💿 Creating distributable DMG: $DMG_OUT"
rm -rf "$DMG_STAGING" "$DMG_OUT"
mkdir -p "$DMG_STAGING"

cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "牛马赛克 NiuMaSaike v${VERSION}" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_OUT"

rm -rf "$DMG_STAGING"
echo "✅ Created DMG:"
ls -lh "$DMG_OUT"
shasum -a 256 "$DMG_OUT" | tee "${DMG_OUT}.sha256"
