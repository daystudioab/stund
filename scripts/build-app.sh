#!/bin/bash
# Bygger Stund.app (universal: Apple Silicon + Intel) i ./build
# Kräver Xcode eller Command Line Tools (xcode-select --install).
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}"
BUILD="${BUILD:-$(date +%Y%m%d%H%M)}"
APP="build/Stund.app"

echo "▸ Kompilerar (release, universal)…"
if swift build -c release --arch arm64 --arch x86_64 2>/dev/null; then
    BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Stund"
else
    echo "  (universalbygge gick inte – bygger för den här Macens arkitektur)"
    swift build -c release
    BIN="$(swift build -c release --show-bin-path)/Stund"
fi

echo "▸ Paketerar ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Stund"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/report "$APP/Contents/Resources/report"
cp -R Resources/Mallar "$APP/Contents/Resources/Mallar"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "▸ Signerar (ad hoc)…"
codesign --force --deep --sign - "$APP"

echo "▸ Packar bryggan till Claude (Stund.mcpb)…"
( cd bridge && rm -f ../build/Stund.mcpb && zip -qr ../build/Stund.mcpb manifest.json server )

( cd build && rm -f Stund.zip && ditto -c -k --keepParent Stund.app Stund.zip )
echo "✓ Klar: ${APP}  (och build/Stund.zip, build/Stund.mcpb)"
echo "  Flytta till Program:  cp -R \"${APP}\" /Applications/"
