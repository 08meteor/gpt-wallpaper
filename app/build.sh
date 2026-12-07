#!/bin/bash
# 编译并打包成 gpt壁纸.app
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="gpt壁纸"
OUT="${OUT_DIR:-$HOME/Desktop}/${APP_NAME}.app"
APP_VERSION="${APP_VERSION:-1.9.4}"
if [[ ! "$APP_VERSION" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  echo "Invalid app version: $APP_VERSION" >&2
  exit 1
fi

echo "==> 编译"
swiftc -O main.swift -framework AVFoundation -o DreamSkinManager

echo "==> 生成图标"
if [ -f icon-1024.png ]; then
  rm -rf AppIcon.iconset && mkdir AppIcon.iconset
  for s in 16 32 128 256 512; do
    sips -z $s $s icon-1024.png --out "AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    d=$((s*2))
    sips -z $d $d icon-1024.png --out "AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns AppIcon.iconset -o AppIcon.icns
fi

echo "==> 打包 $OUT"
rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
cp DreamSkinManager "$OUT/Contents/MacOS/DreamSkinManager"
[ -f AppIcon.icns ] && cp AppIcon.icns "$OUT/Contents/Resources/AppIcon.icns"
chmod +x "$OUT/Contents/MacOS/DreamSkinManager"

cat > "$OUT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>DreamSkinManager</string>
  <key>CFBundleIdentifier</key><string>cc.dreamskin.manager</string>
  <key>CFBundleName</key><string>gpt壁纸</string>
  <key>CFBundleDisplayName</key><string>gpt壁纸</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$APP_VERSION</string>
  <key>CFBundleVersion</key><string>$APP_VERSION</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

# 内置初始壁纸（仓库根目录 wallpapers/）
if [ -d ../wallpapers ]; then
  mkdir -p "$OUT/Contents/Resources/Wallpapers"
  cp ../wallpapers/[0-9]*.jpg ../wallpapers/index.json "$OUT/Contents/Resources/Wallpapers/" 2>/dev/null || true
  echo "==> 内置壁纸：$(ls "$OUT/Contents/Resources/Wallpapers"/*.jpg 2>/dev/null | wc -l | tr -d ' ') 张"
fi

codesign -s - --force --deep "$OUT" >/dev/null 2>&1 || true
echo "==> 完成：$OUT"
