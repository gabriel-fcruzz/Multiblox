#!/bin/bash
# Gera dist/Multiblox.app (Apple Silicon e Intel). Requer: xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"
app=../dist/Multiblox.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
for arq in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library -target "$arq-apple-macos14.0" App.swift Roblox.swift Rota.swift -o "../dist/$arq"
done
lipo -create ../dist/arm64 ../dist/x86_64 -output "$app/Contents/MacOS/Multiblox"
rm ../dist/arm64 ../dist/x86_64
codesign --force --sign - "$app"
echo "Pronto: dist/Multiblox.app"
