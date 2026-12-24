"""Writes audio/CREDITS.md: every audio file and the script function that makes it."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "synth"))
import core, impacts, chimes, events, music
rows = []
def spy(mod):
    def save(rel, x, loop=False): rows.append((rel, f"tools/audio/synth/{mod}.py", fn)); return rel
    return save
for m in (impacts, chimes, events, music):
    m.save = spy(m.__name__)
    if m is music: rows += [(f"music/{f}.ogg", "tools/audio/synth/music.py", g) for f, g in [("hub_loop", "hub"), ("stem_aiming", "aiming"), ("stem_flight", "flight"), ("stem_heat", "heat")]]; continue
    m.level = lambda x, *a, **k: x
    for f, a in m.jobs(): fn = f.__name__; f(*a)
real = {os.path.relpath(os.path.join(d, f), core.OUT) for d, _, n in os.walk(core.OUT) for f in n if f.endswith((".wav", ".ogg"))}
assert real == {r[0] for r in rows}, real ^ {r[0] for r in rows}
with open(os.path.join(core.OUT, "CREDITS.md"), "w") as o:
    o.write("# Where the audio comes from\n\nEvery file listed here is original. Each one is computed from scratch by our own Python scripts, using maths and seeded noise. "
            "No recordings, samples, loops or presets from anyone else are used. The music was written for this game.\n\n"
            "No license has been chosen yet. That is the project owner's decision.\n\n"
            "Rebuild from `tools/audio`: `python build.py`, then `python verify.py`, then `python notes.py`. Needs numpy, scipy and soundfile.\n\n| File | Script | Function |\n|---|---|---|\n")
    for r in sorted(rows): o.write("| `%s` | `%s` | `%s` |\n" % r)
print(len(rows), "files listed")
