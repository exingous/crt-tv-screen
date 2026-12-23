#!/bin/sh
# Builds "CRT Screen.app" into the build directory.
set -eu

cd "$(dirname "$0")/.."
app="build/CRT Screen.app"

swift build -c release --product CRTScreen
binary="$(swift build -c release --show-bin-path)/CRTScreen"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/CRTScreen"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"

# Set CODESIGN_IDENTITY to keep the screen recording permission across rebuilds.
codesign --force --sign "${CODESIGN_IDENTITY:--}" "$app"
echo "Built $app"
