#!/bin/bash
# Builds the keyboard and installs it for the current user.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
"build/Armenian Keyboard.app/Contents/MacOS/ArmenianKeyboard" --install
