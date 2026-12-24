"""Original music. Every note, tail and reverb wraps around the loop point, so loops have no seam."""
from core import *

def reverb(x, secs, wet, g, dark=4500):
    """Circular convolution with a synthetic noise-tail room: the tail of the end lands on the start."""
    n = x.shape[1]; t = tt(secs); out = np.empty_like(x)
    for c in range(2):
        ir = filt(g.standard_normal(len(t)), "bandpass", [180, dark], 1) * 10 ** (-3 * t / secs) * np.minimum(t / .012, 1)
        ir /= np.sqrt((ir ** 2).sum())
        out[c] = np.fft.irfft(np.fft.rfft(x[c]) * np.fft.rfft(ir, n), n)
    return x + wet * out

def pan(x, p):
    a = (p + 1) * np.pi / 4; return np.stack([x * np.cos(a), x * np.sin(a)]) * 1.414

LEAD = 1200   # every loop starts 25 ms before beat 1, so no note attack sits on the join

def finish(y, target):
    """Level only with a gain and a memoryless soft curve, so the loop stays periodic."""
    y = y - y.mean(1, keepdims=True)
    y = y * db(target - lufs(y))
    tp = true_peak(y)
    if tp > -2.0:
        c = db(-2.3); k = .5 * c; a = np.abs(y)
        y = np.where(a > k, np.sign(y) * (k + (c - k) * np.tanh((a - k) / (c - k))), y)
    return np.roll(y - y.mean(1, keepdims=True), LEAD, axis=1)

_cache = {}
def felt(m, vel, d=3.2):
    """Felt piano: soft hammer, few upper partials, slightly stretched tuning."""
    key = (m, round(vel, 1), d)
    if key not in _cache:
        f = hz(m); g = rng_for("felt", m); B = .00035
        hs = np.arange(1, 13); fs = f * hs * np.sqrt(1 + B * hs ** 2)
        am = np.exp(-hs * (.55 - .22 * vel) * (f / 260) ** .35) * np.abs(np.sin(np.pi * hs / 7.3)) ** .4
        ring = np.clip(5.5 * (220 / f) ** .5, 1.4, 6) / (1 + .35 * (hs - 1))
        y = modal(d, fs, am, ring, g, .006) + .10 * noise_hit(d, 120, 900, .06, g, .003)
        k = n_of(.35); y[-k:] *= np.linspace(1, 0, k) ** 2
        _cache[key] = y / np.abs(y).max()
    return vel * _cache[key]

def upright(m, d, g, muted=False):
    f = hz(m); t = tt(d); hs = np.arange(1, 15)
    ring = (.75 if muted else 2.1) / (1 + (.5 if muted else .28) * (hs - 1))
    glide = f * (1 + .012 * np.exp(-t / .03)); ph = 2 * np.pi * np.cumsum(glide) / SR
    y = sum(np.sin(h * ph + g.uniform(0, 1)) * h ** -1.05 * 10 ** (-3 * t / r) for h, r in zip(hs, ring))
    y *= np.minimum(t / .006, 1); y += .25 * noise_hit(d, 500, 2600, .025, g, .001) + .3 * noise_hit(d, 70, 260, .07, g, .002)
    k = min(n_of(.06), len(y) // 2); y[-k:] *= np.linspace(1, 0, k)
    return y / np.abs(y).max()

def ride(g, d=1.1):
    fs = np.exp(g.uniform(np.log(2600), np.log(13000), 46))
    y = modal(d, fs, g.uniform(.2, 1, 46) * (4000 / fs) ** .4, g.uniform(.4, 1.1, 46), g, .004)
    y = y / np.abs(y).max() + .5 * noise_hit(d, 5000, 14000, .18, g, .006)
    return y * np.minimum((d - tt(d)) / .1, 1)

def tick(g, hi):
    f = 2450 if hi else 1750
    return modal(.05, [f, f * 1.52, f * 2.6], [.6, .4, .25], [.035, .025, .015], g) + .3 * noise_hit(.05, 3000, 9000, .006, g)

# ---------- gameplay stems: 90 BPM, 24 bars (A A' B), D centre, no F or F# ----------
GB = 32000; GN = GB * 96
CH = ([(50, [57, 62, 64, 69])] * 2 + [(48, [55, 62, 64, 67])] + [(43, [55, 59, 62, 69])] + [(50, [57, 62, 64, 69])] * 2 + [(45, [55, 60, 62, 64])] + [(45, [57, 62, 64, 67])])
CH_B = [(43, [55, 59, 62, 64]), (43, [55, 59, 62, 69]), (45, [55, 60, 64, 71]), (45, [55, 60, 62, 67]), (40, [55, 59, 62, 67]), (40, [55, 59, 64, 71]), (45, [57, 62, 64, 69]), (45, [57, 62, 64, 71])]
FORM = CH + CH + CH_B

def aiming():
    g = rng_for("aiming"); y = np.zeros((2, GN))
    pat = [0, 2, 1, 3, 2, 1, 3, 2]; pat2 = [0, 2, 3, 1, 3, 2, 1, 2]
    mel = {8: [(2, 74, .5)], 9: [(1.5, 76, .45), (3, 74, .4)], 10: [(2, 79, .45)], 11: [(1, 78 - 2, .4), (2.5, 74, .45)], 12: [(2, 81, .45)], 13: [(1.5, 79, .4), (3, 76, .4)],
           14: [(2, 72, .45)], 15: [(1, 74, .4), (2.5, 69, .4)], 17: [(0, 83, .4), (1.5, 81, .4), (3, 79, .4)], 19: [(0, 79, .4), (2, 76, .4)], 21: [(0, 83, .4), (1.5, 79, .4), (3, 76, .4)], 23: [(1, 76, .4), (2.5, 74, .35)]}
    for b, (root, v) in enumerate(FORM):
        at = b * 4 * GB
        for i, k in enumerate((pat2 if b % 4 == 3 else pat)):
            if b >= 16 and i in (1, 6): continue          # B section breathes
            put(y, pan(felt(v[k], .42 + .14 * (i == 0) + g.uniform(-.05, .05)), (v[k] - 62) / 28), at + i * GB / 2 + g.normal(0, 190), .55, True)
        for bt, m, vel in mel.get(b, []):
            put(y, pan(felt(m, vel, 4.0), .25), at + bt * GB + g.normal(0, 250), .6, True)
        fifth = {50: 45, 48: 43, 43: 38, 45: 40, 40: 47}[root]
        r = root - 12 if root >= 45 else root
        for bt, m, a in [(0, r, 1), (1.5, r, .55), (2.5, fifth - 12 if fifth >= 45 else fifth, .7)]:
            put(y, pan(upright(m, .8, g, True), 0), at + bt * GB + g.normal(0, 140), .62 * a, True)
    save("music/stem_aiming.ogg", finish(reverb(y, 1.6, .28, g, 3500), -21), True)

def flight():
    g = rng_for("flight"); y = np.zeros((2, GN)); rides = [ride(rng_for("ride", i)) for i in range(4)]
    for b in range(24):
        at = b * 4 * GB; busy = b >= 16
        for i in range(8):                              # escapement: tick on the beat, tock between, 16ths in B
            put(y, pan(tick(g, i % 2 == 0), -.35 + .1 * (i % 2)), at + i * GB / 2, .30 if i % 2 == 0 else .2, True)
            if busy or (b % 4 == 3 and i > 4): put(y, pan(tick(g, False), -.2), at + (i + .5) * GB / 2, .10, True)
        hits = [(0, .8), (1, .55), (1.67, .35), (2, .75), (3, .55), (3.67, .4)]
        if b % 4 == 3: hits += [(2.67, .3)]
        for bt, a in hits:
            put(y, pan(rides[g.integers(4)], .3), at + bt * GB + g.normal(0, 160), .30 * a * g.uniform(.85, 1.1), True)
    y += .012 * np.stack([loop_noise(GN, band_shape(3500, 9000, 2), g) for _ in range(2)]) * (.5 + .5 * np.cos(2 * np.pi * np.arange(GN) / (2 * GB)))
    save("music/stem_flight.ogg", finish(reverb(y, .9, .16, g, 7000), -26), True)

def heat():
    g = rng_for("heat"); T = GN / SR; t = np.arange(GN) / SR; y = np.zeros((2, GN))
    q = lambda f: round(f * T) / T                      # whole cycles per loop
    lfo = lambda k, p=0: np.sin(2 * np.pi * k * t / T + p)
    for n, a, p in [("D2", 1, 0), ("A2", .55, -.4), ("D3", .4, .4), ("E3", .16, .6)]:
        for det in (-.12, .13):
            f = q(hz(n) + det); swell = .72 + .28 * lfo(6, g.uniform(0, 6.28)); s = np.zeros(GN)
            vib = .9 * lfo(round(4.8 * T), g.uniform(0, 6)) * f * .002 / 4.8
            for h in range(1, 15):
                if h * f > 1500: break
                if h % 5 == 0: continue           # 5th harmonic of D is F#, which would rub against the F chime
                s += np.sin(h * (2 * np.pi * f * t + vib) + g.uniform(0, 6.28)) / h ** .8 * np.exp(-h * f / (330 + 240 * swell)) * swell
            y += pan(s, p + det) * a * .5
    y += .07 * np.stack([loop_noise(GN, band_shape(250, 2600, 1), g) for _ in range(2)]) * (.7 + .3 * lfo(6))   # bow noise
    s = tt(.4); th = np.sin(2 * np.pi * (55 * s + 1.2 * (1 - np.exp(-s / .03)))) * np.minimum(s / .008, 1) * np.exp(-s / .085)
    th *= np.minimum((.4 - s) / .05, 1)
    for b in range(48):
        put(y, pan(th, 0), b * 2 * GB, 1.5, True); put(y, pan(th, 0), b * 2 * GB + .30 * SR, .9, True)
    save("music/stem_heat.ogg", finish(reverb(y, 1.8, .2, g, 1500), -23), True)

# ---------- hub: 72 BPM swing, 32-bar AABA, D minor ----------
HB = 40000; HN = HB * 128
Hq = {"Dm9": (38, [53, 57, 60, 64]), "Bm7b5": (35, [57, 62, 65, 69]), "E7b9": (40, [56, 62, 65, 71]), "A7#5": (33, [55, 61, 65, 71]), "Gm9": (43, [53, 58, 62, 69]), "C13": (36, [58, 64, 69, 74]),
      "Fmaj9": (41, [57, 60, 64, 67]), "Bbmaj7": (34, [57, 62, 65, 69]), "Em7b5": (40, [55, 58, 62, 67]), "A7b9": (33, [55, 61, 64, 70]), "Dm6": (38, [53, 57, 59, 64])}
A1 = ["Dm9", "Bm7b5", "Em7b5", "A7#5", "Dm9", "Gm9", "Em7b5", "A7b9"]
A2 = ["Dm9", "Bm7b5", "Gm9", "A7#5", "Bbmaj7", "Em7b5", "A7b9", "Dm6"]
B1 = ["Gm9", "C13", "Fmaj9", "Bbmaj7", "Em7b5", "A7b9", "Dm9", "E7b9"]
A3 = ["Dm9", "Bm7b5", "Gm9", "A7#5", "Bbmaj7", "Em7b5", "Dm6", "A7b9"]
HUB = A1 + A2 + B1 + A3
# bar: [(beat, midi, beats)]
MEL = {0: [(1, 69, .67), (1.67, 72, .33), (2, 76, 2)], 1: [(1.67, 74, .33), (2, 69, 1.5)], 2: [(1, 70, .67), (1.67, 74, .33), (2, 79, 1.5)], 3: [(0, 77, 1), (1.67, 73, 2)],
       4: [(1, 69, .67), (1.67, 72, .33), (2, 76, 1), (3, 77, 1)], 5: [(0, 74, 2.5)], 6: [(1, 70, .67), (1.67, 67, 1), (3, 64, 1)], 7: [(0, 61, 1), (1.67, 64, 2)],
       8: [(1, 69, .67), (1.67, 72, .33), (2, 76, 2)], 9: [(.67, 77, .33), (1, 76, .67), (1.67, 74, 2)], 10: [(1, 70, .67), (1.67, 74, .33), (2, 81, 1.5)], 11: [(0, 79, .67), (.67, 77, 1), (2.67, 73, 1)],
       12: [(0, 74, 2)], 13: [(1, 70, 1), (2, 67, 1.5)], 14: [(0, 64, .67), (.67, 67, .33), (1, 70, 1), (2.67, 73, 1)], 15: [(0, 74, 3)],
       16: [(0, 81, 1.67), (1.67, 79, .33), (2, 77, 1.5)], 17: [(0, 76, 2.5)], 18: [(0, 79, 1.67), (1.67, 77, .33), (2, 76, 1.5)], 19: [(0, 74, 2.5)], 20: [(0, 82, 1.67), (1.67, 79, .33), (2, 74, 1.5)], 21: [(.67, 73, .33), (1, 76, 1), (2.67, 79, 1)], 22: [(0, 77, 2.5)], 23: [(1, 74, .67), (1.67, 71, 1), (3, 68, 1)],
       24: [(1, 69, .67), (1.67, 72, .33), (2, 76, 2)], 26: [(1.67, 74, .33), (2, 81, 1.5)], 27: [(.67, 77, 1), (2, 73, 1.5)], 28: [(0, 74, 1.5), (2.67, 72, 1)], 29: [(0, 70, 1), (1.67, 67, 2)], 30: [(0, 69, 3)]}

def vibe(m, d, g):
    f = hz(m); d += .9; t = tt(d)
    y = modal(d, [f, 4 * f, 9.2 * f], [1, .14, .03], [2.6, .6, .12], g, .004) * (1 + .22 * np.sin(2 * np.pi * 4.3 * t))
    return y * np.minimum((d - t) / .5, 1)

def hub():
    g = rng_for("hub"); y = np.zeros((2, HN)); t = np.arange(HN) / SR
    for b, name in enumerate(HUB):
        at = b * 4 * HB; root, v = Hq[name]; nxt = Hq[HUB[(b + 1) % 32]][0]
        r = root + 12 if root < 33 else root
        tones = sorted({m % 12 for m in v}); walk = b // 8 == 2           # two-feel in A, walking in the bridge
        near = lambda pc, c: min((o * 12 + pc for o in range(2, 5)), key=lambda m: abs(m - c))
        if walk:
            line = [(0, r), (1, near(tones[1], r + 3)), (2, near(tones[2], r + 6)), (3, nxt + (1 if g.random() < .5 else -1))]
        else:
            line = [(0, r), (2, near((root + 7 - (name in ("Bm7b5", "Em7b5"))) % 12, r + 5))] + ([(3.67, nxt + 1)] if b % 2 else [])
        for i, (bt, m) in enumerate(line):
            ln = (line[i + 1][0] if i + 1 < len(line) else 4) - bt
            put(y, pan(upright(m, ln * HB / SR * .98, g), -.08), at + bt * HB + g.normal(0, 300), .66 if bt in (0, 2) else .5, True)
        comp = [(1.67, 1.3), (3.67, .8)] if b % 4 == 1 else [(.67, 2.2)] if b % 4 == 3 else [(0, 3.0)] if b % 4 == 0 else [(1.67, 2)]
        for bt, ln in comp:
            for i, m in enumerate(v):
                put(y, pan(felt(m, .4 + g.uniform(-.05, .05), 2.8), -.35 + .1 * i), at + bt * HB + i * 260 + g.normal(0, 200), .26, True)
        for bt, m, ln in MEL.get(b, []):
            put(y, pan(vibe(m, ln * HB / SR, g), .32), at + bt * HB + g.normal(260, 260), .30, True)
        for bt, a in [(1, .8), (3, 1.)] + ([(2.67, .4)] if b % 2 else []) + ([(3.67, .5), (3.33, .35)] if b % 8 == 7 else []):
            s = filt(g.standard_normal(n_of(.22)), "bandpass", [900, 7500]) * exp_env(.22, .17, .006)
            put(y, pan(s, .12), at + bt * HB + g.normal(0, 260), .16 * a, True)
        for i in range(4): put(y, pan(tick(g, i % 2 == 0), -.7), at + i * HB, .022, True)
        if b % 16 == 11:
            d = .9; p = filt(g.standard_normal(n_of(d)), "bandpass", [70, 420]) * np.exp(-tt(d) / .16) * np.minimum(tt(d) / .02, 1) * np.minimum((d - tt(d)) / .1, 1)
            put(y, pan(p, .6), at + 1.3 * HB, .25, True)
    beat = np.arange(HN) / HB                            # brush stirring the snare head, one circle per two beats
    stir = .35 + .65 * (.5 + .5 * np.sin(2 * np.pi * beat / 2 - 1.2)) ** 2
    br = np.stack([loop_noise(HN, band_shape(1200, 6500, 1), g) for _ in range(2)])
    y += .028 * br * stir
    save("music/hub_loop.ogg", finish(reverb(y, 2.3, .30, g, 3800), -20), True)

def jobs(): return [(hub, ()), (heat, ()), (aiming, ()), (flight, ())]
