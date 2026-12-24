"""Measure every generated file. Writes build/audio_report.json. Exit code 1 if any check fails.  python verify.py [folder] [name filter]"""
import os, sys, json
for v in ("OMP_NUM_THREADS", "VECLIB_MAXIMUM_THREADS"): os.environ.setdefault(v, "1")
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "synth"))
from concurrent.futures import ProcessPoolExecutor
import numpy as np, soundfile as sf
from core import SR, OUT, true_peak, loud_short, lufs, decay40, seam_ratio

DECAY = {"brass": (.18, .28), "steel": (.26, .42), "glass": (.15, .30), "ceramic": (.07, .13), "stone": (.09, .16)}
CHIME_MIDI = [62, 64, 65, 69, 71, 72, 74, 76, 78, 79, 81, 83, 85, 86]
LOOPS = ("charge_loop", "idle_loop", "draft_loop", "hub_loop", "stem_")

def pitch(x, f0):
    y = x[int(.03 * SR):]; y = y * np.hanning(len(y)); n = 1 << 20
    m = np.abs(np.fft.rfft(y, n)); f = np.fft.rfftfreq(n, 1 / SR)
    i = np.nonzero((f > f0 * .944) & (f < f0 * 1.06))[0]; k = i[m[i].argmax()]
    a, b, c = np.log(m[k - 1:k + 2]); return (k + .5 * (a - c) / (a - 2 * b + c)) * SR / n

def check(p):
    rel = os.path.relpath(p, ROOT); x, sr = sf.read(p, always_2d=True); x = x.T; bad = []
    base = os.path.splitext(os.path.basename(p))[0]; loop = any(k in base for k in LOOPS)
    r = dict(file=rel, seconds=round(x.shape[1] / sr, 3), samples=x.shape[1], channels=x.shape[0], loop=loop)
    r["true_peak_db"] = round(true_peak(x), 2); r["dc"] = float(np.abs(x.mean(1)).max())
    r["loudness"] = round(float(lufs(x) if loop else loud_short(x)), 2)
    if sr != SR: bad.append("sample rate")
    if r["true_peak_db"] > -1: bad.append("true peak")
    if r["dc"] > .001: bad.append("dc offset")
    if x.shape[0] != (2 if "music" in rel else 1): bad.append("channels")
    if loop:
        # The jump and the change of slope across the join must look like ordinary moments nearby in the file.
        for order in (1, 2):
            r[f"seam{order}"] = round(seam_ratio(x, order), 2)
            if r[f"seam{order}"] > 1.5: bad.append(f"seam order {order}")
        e = lambda v: 10 * np.log10((v ** 2).mean() + 1e-12); k = int(.05 * sr)
        r["seam_level_db"] = round(float(e(x[:, :k]) - e(x[:, -k:])), 2)
    else:
        pk = np.abs(x).max(); r["start"] = float(np.abs(x[:, 0]).max() / pk); r["end"] = float(np.abs(x[:, -48:]).max() / pk)
        if r["start"] > .01: bad.append("click at start")
        if r["end"] > .01: bad.append("click at end")
    if "impacts/body" in rel:
        lo, hi = DECAY[base.split("_")[0]]; r["decay_ms"] = round(decay40(x[0]) * 1000, 1)
        if not lo <= r["decay_ms"] / 1000 <= hi: bad.append("decay")
    if base.startswith("chime_"):
        f0 = 440 * 2 ** ((CHIME_MIDI[int(base[-2:]) - 1] - 69) / 12); f = pitch(x[0], f0)
        r["hz"] = round(float(f), 3); r["cents"] = round(float(1200 * np.log2(f / f0)), 2)
        if abs(r["cents"]) > 5: bad.append("pitch")
    if base in ("stem_aiming", "stem_heat"):
        X = (np.abs(np.fft.rfft(x.mean(0))) ** 2); f = np.fft.rfftfreq(x.shape[1], 1 / sr); ok = (f > 60) & (f < 2000)
        pc = np.round(12 * np.log2(f[ok] / 440) + 69).astype(int) % 12; c = np.bincount(pc, X[ok], 12)
        r["F_and_Fsharp_vs_D_db"] = [round(float(10 * np.log10(c[k] / c[2])), 1) for k in (5, 6)]
        if max(r["F_and_Fsharp_vs_D_db"]) > -15: bad.append("F or F# too strong")
    r["bad"] = bad; return r

def groups(res):
    g = {}
    for r in res:
        d, b = os.path.split(r["file"]); b = b.rsplit(".", 1)[0]
        if d.endswith("body"): g.setdefault(("body " + b.split("_")[1], 1.5), []).append(r)
        elif d.endswith("surface") or b[:-2] in ("shatter", "split", "nudge", "shard_ping"): g.setdefault((b[:-2], 1.5), []).append(r)
        elif b.startswith("chime_"): g.setdefault(("chimes", 1.5), []).append(r)
    out = []
    for (n, tol), rs in g.items():
        l = [r["loudness"] for r in rs]; out.append(dict(group=n, files=len(rs), spread_db=round(max(l) - min(l), 2), ok=max(l) - min(l) <= tol))
    st = [r for r in res if "stem_" in r["file"]]
    if st: out.append(dict(group="stems equal length", files=len(st), samples=[r["samples"] for r in st], ok=len(st) == 3 and len({r["samples"] for r in st}) == 1))
    return out

ROOT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else OUT
if __name__ == "__main__":
    flt = sys.argv[2] if len(sys.argv) > 2 else ""
    fs = sorted(os.path.join(d, f) for d, _, n in os.walk(ROOT) for f in n if f.endswith((".wav", ".ogg")) and "preview" not in f and flt in os.path.join(d, f))
    with ProcessPoolExecutor(max_workers=5) as ex: res = list(ex.map(check, fs))
    gr = groups(res); bad = [r for r in res if r["bad"]]; gb = [g for g in gr if not g["ok"]]
    rp = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../build"); os.makedirs(rp, exist_ok=True)
    json.dump(dict(files=res, groups=gr), open(os.path.join(rp, "audio_report.json"), "w"), indent=1)
    print(f"{len(res)} files, {len(bad)} failing; {len(gr)} groups, {len(gb)} failing")
    for r in bad: print("FAIL", {k: v for k, v in r.items() if k not in ("samples", "channels")})
    for g in gb: print("GROUP", g)
    sys.exit(bool(bad or gb))
