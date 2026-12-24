#!/bin/sh
# Plays through every screen in a window and saves pictures to build/shots.
# tools/ui_playthrough.sh 1280x800         every screen, on a stand-in board
# tools/ui_playthrough.sh 1280x800 real    complete runs on the real board
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.." || exit 1
exec "$GODOT" --path . --resolution "${1:-1920x1080}" --script "tests/${2:-ui}_playthrough.gd"
