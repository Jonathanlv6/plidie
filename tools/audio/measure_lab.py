"""Measures Drop Lab recordings: level, clipping, and whether sounds land on their events. Writes a WAV of each."""
import os, sys, json
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "synth"))
from core import *
from scipy.signal import stft
D = os.path.join(ROOT, "build/audio_lab"); bad = 0
for name in sys.argv[1:]:
    m = json.load(open(f"{D}/{name}.json")); sr = int(m["rate"]); x = np.fromfile(f"{D}/{name}.f32", "<f4").reshape(-1, 2).T
    sf.write(f"{D}/{name}.wav", x.T, sr, subtype="PCM_24")
    tp = true_peak(x); rms = 20 * np.log10(np.sqrt((x ** 2).mean()) + 1e-12)
    hop = 128; f, _, Z = stft(x.mean(0), sr, nperseg=512, noverlap=512 - hop, boundary=None); M = np.log(1e-4 + np.abs(Z[f > 1000]))
    on = np.maximum(np.diff(M, axis=1), 0).sum(0); ts = (np.arange(len(on)) + 1) * hop / sr + 256 / sr
    ev = [e for e in m["events"] if e["type"] == "launch" or (e["type"] == "impact" and e["impulse"] > 2)]
    near = lambda t, w=.012: on[(ts > t - w) & (ts < t + w)].max(initial=0)
    lags = np.arange(-.25, .25, .004); score = np.array([np.mean([near(e["t"] + l, .004) for e in ev]) for l in lags]); lag = lags[score.argmax()]
    thr = np.quantile(on, .95); hit = sum(near(e["t"] + lag) > thr for e in ev)
    g = rng_for(name); chance = np.mean([near(t) > thr for t in g.uniform(.3, x.shape[1] / sr - .3, 3000)])
    ok = tp <= -1 and rms > -45 and m["discarded"] == 0 and hit / len(ev) >= .85 and -.005 <= lag <= .1
    bad += not ok
    print(f"{'ok  ' if ok else 'FAIL'}  {name}: {x.shape[1] / sr:.1f} s, true peak {tp:.2f} dB, RMS {rms:.1f} dB, {hit}/{len(ev)} events have an onset {lag * 1000:.0f} ms later (chance {chance:.0%}), lost frames {m['discarded']}")
sys.exit(bool(bad))
