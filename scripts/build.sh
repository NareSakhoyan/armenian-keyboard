#!/bin/bash
# Builds "build/Armenian Keyboard.app" for both Apple and Intel processors.
# Set SIGN_IDENTITY to a "Developer ID Application" certificate for a public
# release. Without it the app is signed for local use only.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/Armenian Keyboard.app"
archs=(--arch arm64 --arch x86_64)

swift build -c release "${archs[@]}" --product ArmenianKeyboard
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release "${archs[@]}" --show-bin-path)/ArmenianKeyboard" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/MenuIcon.pdf Resources/en.lproj Resources/informal.txt Resources/forms.dawg Resources/seen.dawg \
    Resources/frequencies.bin Resources/connections.bin Resources/western-forms.dawg Resources/western-seen.dawg \
    Resources/western-frequencies.bin Resources/western-connections.bin Resources/SOURCES.md LICENSE \
    "$app/Contents/Resources/"
if [ -n "${SIGN_IDENTITY:-}" ]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
else
    codesign --force --sign - "$app"
fi
echo "Built $app"
