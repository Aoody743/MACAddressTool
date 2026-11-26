#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$PWD/build/MAC 地址工具.app"
iconset="$PWD/build/AppIcon.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$iconset"
cp Info.plist "$app/Contents/Info.plist"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Assets/AppIcon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" Assets/AppIcon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
xcrun swiftc -parse-as-library -O -target arm64-apple-macos14.0 \
  Sources/MACAddressTool.swift -o "$app/Contents/MacOS/MACAddressTool" \
  -framework SwiftUI -framework AppKit -framework CoreWLAN
identity="${MAC_TOOL_SIGN_IDENTITY:--}"
if [[ "$identity" == "-" ]]; then
  codesign --force --sign - "$app"
else
  codesign --force --sign "$identity" --options runtime --timestamp "$app"
fi
echo "$app"
