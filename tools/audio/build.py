"""Rebuild audio: python build.py [impacts chimes events music]   (AUDIO_OUT sets the output folder)"""
import os, sys, time
for v in ("OMP_NUM_THREADS", "VECLIB_MAXIMUM_THREADS", "OPENBLAS_NUM_THREADS"): os.environ.setdefault(v, "1")
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "synth"))
from concurrent.futures import ProcessPoolExecutor
import impacts, chimes, events, music
MODS = dict(music=music, impacts=impacts, chimes=chimes, events=events)
def run(j):
    try: j[0](*j[1])
    except Exception as e: return f"{j[0].__name__}{j[1]}: {type(e).__name__}: {e}"
if __name__ == "__main__":
    t = time.time(); js = [j for m in MODS if not sys.argv[1:] or m in sys.argv[1:] for j in MODS[m].jobs()]
    with ProcessPoolExecutor(max_workers=5) as ex: bad = [r for r in ex.map(run, js) if r]
    print(f"{len(js)} jobs, {len(bad)} failed, {time.time() - t:.1f}s"); print("\n".join(bad)); sys.exit(bool(bad))
