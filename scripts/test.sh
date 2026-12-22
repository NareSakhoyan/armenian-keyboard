#!/bin/bash
# Runs the tests. Works with full Xcode or only the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
flags=()
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [ -d "$plugins" ]; then
    flags=(-Xswiftc -plugin-path -Xswiftc "$plugins")
fi
swift test ${flags[@]+"${flags[@]}"} "$@"
