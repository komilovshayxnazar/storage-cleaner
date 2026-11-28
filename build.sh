#!/bin/bash
# Xotira Tozalagich.app ni yig'adi
set -euo pipefail
cd "$(dirname "$0")"
APP="Xotira Tozalagich.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -parse-as-library -swift-version 5 main.swift ssd.swift writers.swift memory.swift -o "$APP/Contents/MacOS/XotiraTozalagich"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Xotira Tozalagich</string>
  <key>CFBundleDisplayName</key><string>Xotira Tozalagich</string>
  <key>CFBundleIdentifier</key><string>uz.local.xotira-tozalagich</string>
  <key>CFBundleExecutable</key><string>XotiraTozalagich</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Documents papkasidagi keraksiz fayllarni topish va o'chirish uchun.</string>
  <key>NSDesktopFolderUsageDescription</key><string>Desktop'dagi keraksiz fayllarni topish va o'chirish uchun.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>Downloads papkasidagi eski fayllarni topish va o'chirish uchun.</string>
  <key>NSRemovableVolumesUsageDescription</key><string>Fayllarni skanerlash uchun.</string>
  <key>NSAppleEventsUsageDescription</key><string>Ruxsat yetmagan fayllarni Finder orqali Savatga o'tkazish uchun.</string>
</dict>
</plist>
PLIST
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Tayyor: $(pwd)/$APP"
