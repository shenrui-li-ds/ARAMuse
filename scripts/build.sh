#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Frostline
bin="$(swift build -c release --show-bin-path)"
contents="dist/Frostline.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" .build/Frostline.iconset
cp "$bin/Frostline" "$contents/MacOS/"
cp scripts/Info.plist "$contents/"
cp Sources/MayhemCore/Resources/* "$contents/Resources/"
swift scripts/Icon.swift .build/Frostline.iconset
iconutil -c icns .build/Frostline.iconset -o "$contents/Resources/Frostline.icns"
codesign --force --sign "${FROSTLINE_SIGN_IDENTITY:--}" dist/Frostline.app
codesign --verify --strict --verbose=2 dist/Frostline.app
echo "Ready at $PWD/dist/Frostline.app"
