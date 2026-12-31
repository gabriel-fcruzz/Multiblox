#!/bin/bash
# Testa a abertura de duas contas com um Roblox falso, sem precisar do Roblox instalado.
set -euo pipefail
cd "$(dirname "$0")"
base=/tmp/multiblox-teste
rm -rf "$base"
mkdir -p "$base/Roblox.app/Contents/MacOS"
clang -fobjc-arc -Wno-deprecated-declarations -framework Cocoa -framework Security falso.m -o "$base/Roblox.app/Contents/MacOS/RobloxPlayer"
cat > "$base/Roblox.app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.multiblox.falso</string>
<key>CFBundleExecutable</key><string>RobloxPlayer</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1</string>
<key>LSMultipleInstancesProhibited</key><true/>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLSchemes</key><array><string>roblox-player</string></array></dict></array>
</dict></plist>
P
codesign --force --sign - "$base/Roblox.app"
swiftc -swift-version 5 main.swift ../Roblox.swift -o "$base/teste"
"$base/teste"
rm -rf "$base"
