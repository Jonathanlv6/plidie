#!/bin/sh
# Plays real drops in Drop Lab without a window, checks the sounds, and measures the recordings in build/audio_lab.
# Set PYTHON to a Python that has the packages in tools/audio/requirements.txt.
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"; PYTHON="${PYTHON:-python3}"
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/audio_lab; bad=0
all="${*:-brass_chute steel_incinerated glass_shattered brass_chute_slow glass_incinerated_slow}"
for s in $all; do rm -f "build/audio_lab/$s".*; "$GODOT" --headless --path . --script tests/audio_lab.gd -- "$s" > "build/audio_lab/$s.log" 2>&1 & done
wait
for s in $all; do
  cat "build/audio_lab/$s.log"
  grep -q "^finished $s, 0 failures" "build/audio_lab/$s.log" || bad=1
  if grep -qE 'ERROR|WARNING' "build/audio_lab/$s.log"; then bad=1; fi
done
"$PYTHON" tools/audio/measure_lab.py $all || bad=1
exit $bad
