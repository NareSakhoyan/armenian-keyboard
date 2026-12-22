#!/bin/bash
# Builds the keyboard and zips it for download. See docs/RELEASING.md.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
zip="build/Armenian-Keyboard-$version.zip"
rm -f "$zip"
# Without extended attributes. Other unzip tools turn them into ._ files inside
# the app, which breaks its signature: "is damaged and can't be opened".
ditto -c -k --norsrc --noextattr --noacl --keepParent "build/Armenian Keyboard.app" "$zip"
check="$(mktemp -d)"
trap 'rm -rf "$check"' EXIT
unzip -q "$zip" -d "$check"
codesign --verify --strict --deep "$check/Armenian Keyboard.app"
echo "Packaged $zip"
shasum -a 256 "$zip"
