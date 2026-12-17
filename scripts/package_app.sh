#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="牛马赛克.app"
APP_BUNDLE="$DIST_DIR/$APP_NAME"
VERSION="${1:-1.0.0}"

echo "🔨 Building release binaries (arm64)..."
cd "$ROOT_DIR"
swift build -c release --product NiuMaSaike
swift build -c release --product niumasaike-cli

APP_BIN="$ROOT_DIR/.build/release/NiuMaSaike"
CLI_BIN="$ROOT_DIR/.build/release/niumasaike-cli"

echo "📦 Assembling $APP_BUNDLE (v$VERSION)..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$APP_BIN" "$APP_BUNDLE/Contents/MacOS/NiuMaSaike"
cp "$CLI_BIN" "$APP_BUNDLE/Contents/MacOS/niumasaike-cli"
chmod +x "$APP_BUNDLE/Contents/MacOS/NiuMaSaike" "$APP_BUNDLE/Contents/MacOS/niumasaike-cli"

# Copy commercial Nano Banana 3 visual assets & Apple ICNS
cp "$ROOT_DIR/assets/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$ROOT_DIR/assets/AppIcon-1024.png" "$APP_BUNDLE/Contents/Resources/AppIcon-1024.png"
cp "$ROOT_DIR/assets/HeroVisual.png" "$APP_BUNDLE/Contents/Resources/HeroVisual.png"
cp "$ROOT_DIR/assets/WelcomeMascot.png" "$APP_BUNDLE/Contents/Resources/WelcomeMascot.png"

# Generate Info.plist
cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>牛马赛克</string>
    <key>CFBundleExecutable</key>
    <string>NiuMaSaike</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.niumasaike.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>牛马赛克</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSScreenCaptureUsageDescription</key>
    <string>牛马赛克需要屏幕录制权限以支持一键区域截屏打码，所有图像仅在本地离线处理，绝不联网上传。</string>
</dict>
</plist>
PLIST

echo "🔐 Applying ad-hoc code signature..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "✅ Packaged: $APP_BUNDLE"
du -sh "$APP_BUNDLE"
