#!/bin/bash
# Xotira Tozalagich.app ni yig'adi
set -euo pipefail
cd "$(dirname "$0")"
APP="Xotira Tozalagich.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -parse-as-library -swift-version 5 main.swift -o "$APP/Contents/MacOS/XotiraTozalagich"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Xotira Tozalagich</string>
  <key>CFBundleDisplayName</key><string>Xotira Tozalagich</string>
  <key>CFBundleIdentifier</key><string>uz.local.xotira-tozalagich</string>
  <key>CFBundleExecutable</key><string>XotiraTozalagich</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Tayyor: $(pwd)/$APP"
