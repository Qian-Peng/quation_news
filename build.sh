#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/EquationNews.app/Contents/MacOS build/EquationNews.app/Contents/Resources
swiftc -swift-version 5 -O -module-cache-path /tmp/eqn-module-cache -target arm64-apple-macosx13.0 Sources/Core.swift Sources/BlockBeats.swift Sources/KeyStore.swift Sources/Monitor.swift Sources/App.swift -o build/EquationNews.app/Contents/MacOS/EquationNews -framework SwiftUI -framework AppKit -framework UserNotifications -framework Security
cat > build/EquationNews.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.qianpeng.EquationNewsDesktop</string>
<key>CFBundleName</key><string>EquationNews</string>
<key>CFBundleDisplayName</key><string>方程式快讯</string>
<key>CFBundleExecutable</key><string>EquationNews</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
cp Assets/AppIcon.icns build/EquationNews.app/Contents/Resources/AppIcon.icns
codesign --force --sign - --identifier local.qianpeng.EquationNewsDesktop build/EquationNews.app
printf 'Built: %s/build/EquationNews.app\n' "$PWD"
