"""Impact sounds: orb body layer (by material and strength) and surface layer."""
from core import *

# ratio, amplitude, relative ring time. Ratios are inharmonic, as in real struck solids.
BODY = {
    "brass":   dict(f=1480, modes=[(1, 1, 1), (1.51, .55, .8), (2.32, .6, .75), (3.17, .32, .5), (4.41, .2, .38), (5.9, .1, .25)],
                    decay=(.195, .265), noise=(1800, 7000, .018, .35), low=(.42, .25)),
    "steel":   dict(f=2350, modes=[(1, .8, 1), (1.73, .8, .95), (2.61, .7, .85), (3.48, .5, .7), (4.72, .35, .5), (6.1, .2, .35)],
                    decay=(.28, .40), noise=(4000, 15000, .012, .5), low=(.45, .1)),
    "glass":   dict(f=3150, modes=[(1, .9, 1), (1.012, .5, .95), (1.94, .6, .7), (2.83, .55, .55), (3.9, .3, .4), (5.2, .15, .3)],
                    decay=(.17, .28), noise=(6000, 18000, .006, .45), low=(.5, .03)),
    "ceramic": dict(f=1900, modes=[(1, 1, 1), (1.62, .7, .7), (2.41, .5, .5), (3.7, .25, .3)],
                    decay=(.08, .12), noise=(2500, 9000, .012, .6), low=(.5, .2)),
    "stone":   dict(f=410, modes=[(1, 1, 1), (1.58, .8, .8), (2.76, .5, .5), (4.6, .35, .3), (7.3, .2, .2)],
                    decay=(.10, .15), noise=(700, 4500, .02, .7), low=(.4, .6)),
}
STRENGTH = {"soft": (-27, .35, .93), "medium": (-22, .7, 1.0), "hard": (-17, 1.15, 1.05)}  # loudness, brightness, ring

def body(mat, strength, v):
    m = BODY[mat]; name = f"{mat}_{strength}"
    loud, bright, ring = STRENGTH[strength]
    lo, hi = m["decay"]
    r = rng_for(name, v)
    target = np.clip((lo + (hi - lo) * (v + r.uniform(.2, .8)) / 5) * ring, lo, hi)
    jit = r.normal(0, .006, len(m["modes"])); aj = r.uniform(.7, 1.3, len(m["modes"]))
    base = m["f"] * (1 + r.uniform(-.012, .012))
    def render(t60):
        g = rng_for(name, 100 + v)
        d = target * 1.75
        fs = [base * q * (1 + j) for (q, _, _), j in zip(m["modes"], jit)]
        am = [a * k * bright ** (i * .55) for i, ((_, a, _), k) in enumerate(zip(m["modes"], aj))]
        y = modal(d, fs, am, [t60 * q for *_, q in m["modes"]], g)
        y += m["low"][1] * modal(d, [base * m["low"][0]], [1], [t60 * .35], g)
        a, b, t, amt = m["noise"]
        return clean(y + amt * bright * noise_hit(d, a, b, t, g), fade_out=.02)
    a, b = .02, 1.6
    for _ in range(16):
        c = (a * b) ** .5
        if decay40(render(c)) < target: a = c
        else: b = c
    save(f"impacts/body/{name}_{v + 1}.wav", level(render((a * b) ** .5), loud))

def pin(g, d=.12):
    f = 2700 * g.uniform(.97, 1.03)
    return modal(d, [f, f * 2.09, f * 3.3], [.6, .35, .2], [.10, .06, .04], g) + .7 * noise_hit(d, 2500, 11000, .012, g)
def mult(g, d=.22):
    f = 3600 * g.uniform(.98, 1.02)
    return modal(d, [f, f * 1.47, f * 2.2, f * 3.1], [.5, .5, .35, .2], [.2, .17, .12, .08], g) + .6 * noise_hit(d, 5000, 16000, .009, g)
def dampener(g, d=.16):
    f = 150 * g.uniform(.93, 1.07)
    return sweep(d, f * 1.5, f, .4) * exp_env(d, .13, .002) + .35 * noise_hit(d, 200, 1100, .05, g, .002)
def bumper(g, d=.36):
    th = sweep(d, 135 * g.uniform(.95, 1.05), 52, .35) * exp_env(d, .33, .0015)
    cl = modal(d, [820, 1370, 2210, 3480], [.5, .5, .4, .25], [.07, .06, .05, .03], g) + noise_hit(d, 1200, 8000, .02, g)
    return th + .55 * cl + .3 * np.roll(cl, n_of(.021)) * (tt(d) > .021)
def risk(g, d=.42):
    t = tt(d); f = 2100 * g.uniform(.97, 1.03)
    bend = 2 * np.pi * np.cumsum(f * (1 + .035 * (1 - np.exp(-t / .06)))) / SR
    y = sum(a * np.sin(bend * q) * 10 ** (-3 * t / r) for q, a, r in [(1, .6, .28), (1.414, .5, .24), (2.67, .35, .18), (3.95, .2, .12)])
    y = y * (1 + .4 * np.sin(2 * np.pi * 71 * t)) + .7 * noise_hit(d, 3000, 14000, .015, g)
    at = .05
    while at < .33:                                  # hairline creaks
        c = modal(.02, [g.uniform(3500, 8000), g.uniform(5000, 11000)], [1, .6], [.012, .008], g, .0002)
        put(y, c, n_of(at), g.uniform(.12, .4)); at += g.uniform(.006, .034)
    return y
def magnet(g, d=.40):
    t = tt(d); f = 3000 * g.uniform(.97, 1.03)
    tink = modal(d, [f, f * 1.62, f * 2.7], [.5, .35, .2], [.11, .08, .05], g) + .4 * noise_hit(d, 3000, 12000, .01, g)
    s = sweep(d, 120, 480, 1.4); h = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.5
    return tink + .5 * h * (s + .3 * s ** 3) * (1 + .3 * np.sin(2 * np.pi * 60 * t))
def chute_lip(g, d=.30):
    y = np.zeros(n_of(d)); at, a, gap = 0., 1., .05 * g.uniform(.9, 1.1)
    while at < .24 and a > .05:
        k = modal(.06, [640 * g.uniform(.95, 1.05), 1190, 1930 * g.uniform(.97, 1.03), 3300], [.7, .6, .4, .2], [.05, .045, .03, .02], g)
        put(y, k + .5 * noise_hit(.06, 900, 6000, .015, g), n_of(at), a); at += gap; gap *= .8; a *= .72
    return y
def wall(g, d=.20):
    f = 230 * g.uniform(.94, 1.06)
    return modal(d, [f, f * 1.71, f * 2.9, f * 4.4], [1, .6, .35, .2], [.11, .08, .05, .03], g, .001) + .6 * noise_hit(d, 500, 3500, .022, g)
def orb_orb(g, d=.12):
    f = 4100 * g.uniform(.95, 1.05)
    return modal(d, [f, f * 1.37, f * 2.05], [.6, .5, .3], [.07, .06, .04], g) + noise_hit(d, 3500, 13000, .006, g)

def coin(g, d=.24):
    f = 4300 * g.uniform(.97, 1.03)                  # thin disc: close, high, slightly beating partials
    return modal(d, [f, f * 1.018, f * 1.58, f * 2.31], [.55, .4, .4, .2], [.22, .2, .14, .08], g) + .5 * noise_hit(d, 5000, 16000, .007, g)
def bronze(g, d=.24):
    f = 1950 * g.uniform(.97, 1.03)
    return modal(d, [f, f * 1.52, f * 2.44, f * 3.6], [.7, .5, .35, .15], [.22, .17, .11, .06], g) + .5 * noise_hit(d, 2200, 9000, .012, g)
def iron(g, d=.26):
    f = 390 * g.uniform(.95, 1.05)                   # heavy cast plate, dull and short
    return modal(d, [f, f * 1.47, f * 2.33, f * 3.71, f * 5.2], [1, .7, .5, .3, .15], [.2, .15, .1, .06, .04], g, .0008) + .6 * noise_hit(d, 400, 4000, .02, g)
def shutter(g, d=.28):
    f = 720 * g.uniform(.96, 1.04)                   # loose sheet steel: a slap, then a quick flutter
    y = modal(d, [f, f * 1.36, f * 2.18, f * 3.05], [.6, .6, .45, .25], [.17, .14, .1, .07], g) + .7 * noise_hit(d, 900, 7000, .02, g)
    return y * (1 + .45 * np.sin(2 * np.pi * 47 * tt(d)))

SURF = {"coin": (coin, -23), "bronze": (bronze, -23), "iron": (iron, -22), "shutter": (shutter, -22),
        "brass_pin": (pin, -25), "chrome_mult": (mult, -23), "rubber_dampener": (dampener, -23), "solenoid_bumper": (bumper, -17),
        "risk_peg": (risk, -19), "magnet_peg": (magnet, -22), "chute_lip": (chute_lip, -22), "wall": (wall, -23), "orb_orb": (orb_orb, -24)}

def surface(name, v):
    fn, loud = SURF[name]
    save(f"impacts/surface/{name}_{v + 1}.wav", level(clean(fn(rng_for(name, v))), loud))

def risk_calm(v):
    y = filt(risk(rng_for("risk_peg", v)), "lowpass", 2600, 2)
    save(f"calm/risk_peg_calm_{v + 1}.wav", level(clean(y), -22))

def jobs():
    j = [(body, (m, s, v)) for m in BODY for s in STRENGTH for v in range(5)]
    return j + [(surface, (n, v)) for n in SURF for v in range(5)] + [(risk_calm, (v,)) for v in range(5)]
