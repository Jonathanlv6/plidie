#!/bin/sh
# Plays through every screen with real keys, mouse and gamepad, and checks each one.
# tools/ui_playthrough.sh             without a window
# tools/ui_playthrough.sh 1280x800    in a window, with pictures in build/shots/1280x800
. "$(dirname "$0")/sandbox.sh"
if [ -n "$1" ]; then
	exec "$GODOT" --path . --resolution "$1" --script tests/ui_playthrough.gd
fi
exec "$GODOT" --headless --path . --resolution 1920x1080 --script tests/ui_playthrough.gd
