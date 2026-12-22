#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product ARAMuse
bin="$(swift build -c release --show-bin-path)"
contents="dist/ARAMuse.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" .build/ARAMuse.iconset
# Replace the executable by rename so an active match keeps its mapped binary.
cp "$bin/ARAMuse" "$contents/MacOS/ARAMuse.new"
mv -f "$contents/MacOS/ARAMuse.new" "$contents/MacOS/ARAMuse"
cp scripts/Info.plist "$contents/"
cp Sources/MayhemCore/Resources/* "$contents/Resources/"
swift scripts/Icon.swift .build/ARAMuse.iconset
iconutil -c icns .build/ARAMuse.iconset -o "$contents/Resources/ARAMuse.icns"
codesign --force --sign "${ARAMUSE_SIGN_IDENTITY:-${FROSTLINE_SIGN_IDENTITY:--}}" dist/ARAMuse.app
codesign --verify --strict --verbose=2 dist/ARAMuse.app
echo "Ready at $PWD/dist/ARAMuse.app"
