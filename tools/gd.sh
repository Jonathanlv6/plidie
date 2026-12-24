#!/bin/sh
# Runs a headless Godot script and always exits, even if the script fails to load.
# tools/gd.sh tests/run_tests.gd
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.." || exit 1
script="$1"; shift
exec "$GODOT" --headless --path . --script "$script" --quit-after 2 -- "$@"
