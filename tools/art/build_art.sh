#!/bin/sh
# Rebuild sprites with Blender. With no arguments it rebuilds everything, two jobs at a time
# (more than that only fights over the GPU). To rebuild a few: build_art.sh pin rails chute_front
cd "$(dirname "$0")/../.." || exit 1
B="${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}"
T="$(mktemp -d)"
run() { "$B" -b --factory-startup --python-exit-code 1 -P "tools/art/build_$1.py" -- $2 > "$T/$1.log" 2>&1; }
run pegs "$*" & A=$!
run board "$*" & C=$!
R=0; wait $A || R=1; wait $C || R=1
grep -hE "Error|Traceback" "$T"/*.log
echo "$(cat "$T"/*.log | grep -c WROTE) sprites written"
rm -rf "$T"
exit $R
