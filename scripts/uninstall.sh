#!/bin/bash
# Removes the keyboard. Your personal dictionary and learned phrases stay.
set -euo pipefail
installed="$HOME/Library/Input Methods/Armenian Keyboard.app/Contents/MacOS/ArmenianKeyboard"
if [ -x "$installed" ]; then
    "$installed" --uninstall
else
    echo "The keyboard is not installed."
fi
