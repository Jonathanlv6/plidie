#!/bin/sh
# Headless audio test, about 15 seconds. It mixes sound in real time, so it cannot use gd.sh, which quits after 2 frames.
. "$(dirname "$0")/sandbox.sh"
out=$("$GODOT" --headless --path . --script tests/audio_test.gd --quit-after 20000 2>&1); code=$?
printf '%s\n' "$out"
printf '%s\n' "$out" | grep -q '^0 failures$' || { echo "audio test failed or did not finish"; exit 1; }
exit $code
