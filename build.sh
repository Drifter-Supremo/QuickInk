#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=QuickInk.app/Contents
mkdir -p "$app/MacOS"
swiftc -module-cache-path .build/modules -swift-version 5 -target "$(uname -m)-apple-macos13.0" -O -whole-module-optimization Sources/QuickInk/*.swift -o "$app/MacOS/QuickInk"
icons=.build/QuickInk.iconset
mkdir -p "$icons" "$app/Resources"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Assets/QuickInk.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  double=$((size*2))
  sips -z "$double" "$double" Assets/QuickInk.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Resources/QuickInk.icns"
cp Info.plist "$app/"
codesign --force --sign - QuickInk.app
