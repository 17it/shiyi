#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(cat VERSION 2>/dev/null || echo 0.1.0)"
APP="$PWD/build/拾遗.app"
DMG="$PWD/build/shiyi-$VERSION.dmg"
RESOURCES="$APP/Contents/Resources"
rm -rf "$APP" "$DMG"
mkdir -p "$APP/Contents/MacOS" "$RESOURCES" "$PWD/build/module-cache"

swiftc -target "$(uname -m)-apple-macosx12.0" -module-cache-path "$PWD/build/module-cache" \
    Sources/App/*.swift \
    Sources/Core/*.swift \
    Sources/System/*.swift \
    Sources/UI/*.swift \
    -o "$APP/Contents/MacOS/ShiyiLauncher" \
    -framework Cocoa -framework Carbon -framework Vision -Xlinker -weak_framework -Xlinker VisionKit

TMP_ICON_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_ICON_DIR"' EXIT
qlmanage -t -s 1024 -o "$TMP_ICON_DIR" "$PWD/Resources/logo.svg" >/dev/null 2>&1
BASE_PNG="$TMP_ICON_DIR/logo.svg.png"
ICONSET="$TMP_ICON_DIR/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    double=$((size * 2))
    sips -z "$size" "$size" "$BASE_PNG" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z "$double" "$double" "$BASE_PNG" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$RESOURCES/AppIcon.icns"
sips -z 128 128 "$BASE_PNG" --out "$RESOURCES/AppLogo.png" >/dev/null
cp "$PWD/Resources/icon.svg" "$RESOURCES/icon.svg"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>CFBundleExecutable</key><string>ShiyiLauncher</string>
<key>CFBundleIdentifier</key><string>com.shiyi.launcher</string>
<key>CFBundleName</key><string>拾遗</string>
<key>CFBundleDisplayName</key><string>拾遗</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# 优先用固定签名的自签名证书（保证辅助功能授权在重建后仍有效），无证书时回退 ad-hoc
SIGN_ID="shiyi-dev"
if ! security find-identity -v -p codesigning | grep -q "shiyi-dev"; then
    SIGN_ID="-"
    printf '提示：未找到 shiyi-dev 证书，使用 ad-hoc 签名（重装后需重新授权辅助功能）\n'
fi
codesign --force --sign "$SIGN_ID" "$APP"

# 打包 DMG
STAGING="$(mktemp -d)"
trap 'rm -rf "$TMP_ICON_DIR" "$STAGING"' EXIT
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "拾遗 $VERSION" -srcfolder "$STAGING" -ov -format UDZO -quiet "$DMG"

printf '已生成：%s\n' "$APP"
printf '已生成：%s\n' "$DMG"
