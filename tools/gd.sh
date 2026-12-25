#!/bin/sh
# Runs a headless Godot script and always exits, even if the script fails to load.
# tools/gd.sh tests/run_tests.gd
. "$(dirname "$0")/sandbox.sh"
script="$1"; shift
exec "$GODOT" --headless --path . --script "$script" --quit-after 2 -- "$@"
