#!/bin/bash
# 在 Mac 上組裝「論文排版小幫手.app」並做成 dmg。GitHub Actions 和本機都能用。
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="論文排版小幫手"
EXEC_NAME="ThesisPress"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"

ARCHS=(--arch arm64 --arch x86_64)   # Apple 晶片和 Intel 都能用
swift build -c release "${ARCHS[@]}" --product "$EXEC_NAME"
BIN_DIR="$(swift build -c release "${ARCHS[@]}" --show-bin-path)"

rm -rf build dist
APP="build/$APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" dist
cp "$BIN_DIR/$EXEC_NAME" "$APP/Contents/MacOS/$EXEC_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/zh-Hant.lproj "$APP/Contents/Resources/"

# 圖示：從 1024 的 PNG 做出 icns
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# 強化執行環境（hardened runtime）
codesign --force --deep --options runtime --entitlements Resources/ThesisPress.entitlements --sign - "$APP"
codesign --verify --deep --strict "$APP"
codesign -dv "$APP" 2>&1 | grep -E "flags=.*runtime" || { echo "hardened runtime missing" >&2; exit 1; }
lipo -info "$APP/Contents/MacOS/$EXEC_NAME"

STAGE="build/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/應用程式"
cp 使用說明.txt "$STAGE/使用說明.txt"

hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "dist/ThesisPress.dmg"
cp dist/ThesisPress.dmg "dist/ThesisPress-$VERSION.dmg"
echo "DMG: dist/ThesisPress.dmg (version $VERSION)"
