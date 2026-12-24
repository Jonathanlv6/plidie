"""Launcher, bank, furnace, orb, near-miss, result and menu sounds."""
from core import *
from chimes import bell, brass, chord

def click(g, f, d=.05, amp=1.0, bright=1.0):
    return amp * (modal(d, [f, f * 1.63, f * 2.71, f * 4.1], [.7, .5, .35, .2 * bright], [d * .8, d * .6, d * .4, d * .25], g)
                  + .7 * noise_hit(d, f * .8, min(f * 6, 18000), d * .3, g))

def clunk(g, f=95, d=.4, metal=520):
    return (sweep(d, f * 1.7, f, .3) * exp_env(d, d * .7, .0015)
            + .5 * modal(d, [metal, metal * 1.59, metal * 2.43, metal * 3.7], [.6, .5, .35, .2], [d * .5, d * .4, d * .28, d * .15], g)
            + .5 * noise_hit(d, 250, 4000, .035, g))

def air(g, d, lo, hi, env):
    x = filt(g.standard_normal(n_of(d)), "bandpass", [lo, hi]); return x / np.sqrt(np.mean(x ** 2)) * .3 * env

def one(rel, x, loud, fi=.0004, fo=.02): save(rel, level(clean(x, fi, fo), loud))

# --- launcher ---
def charge_loop():
    g = rng_for("charge"); n = n_of(2.0); y = np.zeros(n)
    for i in range(16):
        put(y, click(g, 1150 if i % 2 else 980, .06, g.uniform(.8, 1)), n * i / 16, 1, True)
    t = np.arange(n) / SR
    creak = loop_noise(n, band_shape(380, 900, 3), g) * (.5 + .5 * np.sin(2 * np.pi * 27 * t)) ** 3
    spring = np.sin(2 * np.pi * 310 * t + 3 * np.sin(2 * np.pi * 13.5 * t)) * (.5 + .5 * np.sin(2 * np.pi * t))
    y += .10 * creak + .035 * spring
    save("launcher/charge_loop.wav", level(y - y.mean(), -25), True)

def release():
    g = rng_for("release"); d = .75; t = tt(d)
    y = place(d, [(0, 1, clunk(g, 88, .3, 610)), (.0, .5, click(g, 1500, .06)),
                  (.035, .55, air(g, .68, 2200, 9500, np.minimum(tt(.68) / .02, 1) * np.exp(-tt(.68) / .15)))])
    one("launcher/release.wav", y, -17, fo=.08)

def nudge():
    g = rng_for("nudge")
    for v in range(3):
        y = place(.3, [(0, 1, clunk(g, 120 * g.uniform(.94, 1.06), .24, 380)), (.03, .25, click(g, 900, .05))])
        one(f"launcher/nudge_{v + 1}.wav", filt(y, "lowpass", 3500), -21)

# --- bank ---
def hopper(): one("bank/1_hopper_clunk.wav", clunk(rng_for("hopper"), 72, .5, 340), -17)
def lever():
    g = rng_for("lever"); one("bank/2_lever_clack.wav", place(.22, [(0, .5, click(g, 760, .07)), (.055, 1, click(g, 1240, .12)), (.055, .4, clunk(g, 160, .15, 900))]), -18)

TIER = {1: ("D6", "A6"), 2: ("E6", "B6"), 3: ("G6", "D7"), 4: ("A6", "E7")}
def kaching(t):
    g = rng_for("kaching", t); d = 1.0 + .15 * t
    def b(n): 
        f = hz(n); return modal(d, [f, f * 1.002, f * 2.0, f * 2.76, f * 4.07], [.7, .35, .35, .3, .12], [d * .9, d * .85, d * .5, d * .35, d * .2], None, .0006)
    a, c = TIER[t]
    parts = [(0, .8, b(a)), (0, .5, noise_hit(.05, 3000, 14000, .015, g)), (.095, 1, b(c)), (.095, .5, noise_hit(.05, 4000, 15000, .012, g))]
    if t >= 3: parts += [(.19 + .07 * i, .35 / (1 + .3 * i), b(TIER[t][i % 2])) for i in range(t)]
    one(f"bank/3_kaching_tier{t}.wav", place(d, parts), -19 + t, fo=.12)

def flap():
    g = rng_for("flap"); d = .62; y = np.zeros(n_of(d)); at = 0.
    while at < .56:
        put(y, click(g, g.uniform(1500, 2500), .03, 1, .6), n_of(at), g.uniform(.45, 1) * (1 - .5 * at / d)); at += g.uniform(.010, .024) * (1 + 1.2 * at)
    one("bank/4_split_flap.wav", y, -23)

def receipt():
    g = rng_for("receipt"); d = .62; t = tt(.24)
    rip = air(g, .24, 1500, 9000, np.minimum(t / .02, 1) * (.55 + .45 * np.sign(np.sin(2 * np.pi * (60 * t + 90 * t ** 2)))) * np.minimum((.24 - t) / .02, 1))
    rip = filt(rip, "lowpass", 9000)
    one("bank/5_receipt_stamp.wav", place(d, [(0, .7, rip), (.27, 1.1, clunk(g, 78, .33, 300)), (.27, .4, click(g, 1700, .05))]), -18)

def coins():
    g = rng_for("coins"); d = 1.6; y = np.zeros(n_of(d))
    for at in np.sort(g.beta(1.3, 2.2, 75) * 1.4):
        f = g.uniform(3300, 6400)
        put(y, modal(.16, [f, f * 1.43, f * 2.1], [.6, .5, .3], [.14, .1, .06], g) + .4 * noise_hit(.16, 4000, 14000, .006, g), n_of(at), g.uniform(.25, 1) * (1 - .5 * at / d))
    one("bank/coin_rattle.wav", y, -20, fo=.1)

# --- furnace ---
def rumble(n, g, lo, hi, crackle, name):
    t = np.arange(n) / SR; T = n / SR
    a = sum(np.sin(2 * np.pi * k * t / T + g.uniform(0, 6.28)) / k ** .5 for k in (1, 2, 3, 5, 8))
    y = loop_noise(n, band_shape(lo, hi, 2), g) * (1 + .13 * a)
    for at in g.uniform(0, n, crackle):
        put(y, noise_hit(.02, 900, 6000, g.uniform(.003, .012), g), at, g.uniform(.3, 1.5), True)
    return y

def furnace_idle():
    g = rng_for("furnace"); y = rumble(n_of(8), g, 40, 110, 46, "") + .10 * loop_noise(n_of(8), band_shape(200, 900, 1), g)
    save("furnace/idle_loop.wav", level(y - y.mean(), -30, lufs), True)

def draft():
    g = rng_for("draft"); n = n_of(6); t = np.arange(n) / SR
    y = loop_noise(n, band_shape(160, 700, 2), g) * (1 + .25 * np.sin(2 * np.pi * t / 1.5) + .12 * np.sin(2 * np.pi * t * 3.5))
    y += .5 * loop_noise(n, band_shape(45, 120, 2), g) + .25 * loop_noise(n, lambda f: np.exp(-((f - 520) / 45) ** 2), g)
    save("furnace/draft_loop.wav", level(y - y.mean(), -26, lufs), True)

def chains():
    g = rng_for("chains"); d = 1.5; y = np.zeros(n_of(d)); at = 0.
    while at < 1.15:
        put(y, click(g, g.uniform(700, 1700), .09), n_of(at), g.uniform(.3, .9)); at += g.uniform(.018, .06)
    put(y, clunk(g, 62, .4, 260), n_of(1.08), 1.6); one("furnace/damper_chains.wav", y, -20, fo=.05)

def klaxon():
    g = rng_for("klaxon"); d = .42; f = hz("A5")
    y = modal(d, [f, f * 2, f * 2.76, f * 5.4], [1, .5, .4, .2], [.40, .3, .2, .09], None, .0008) + .5 * noise_hit(d, 2500, 9000, .012, g)
    one("furnace/klaxon_ding.wav", soft(y, 1.5), -18, fo=.05)
    w = modal(.55, [hz("A4"), hz("A5"), hz("E5")], [1, .12, .25], [.55, .2, .4], None, .012)
    one("calm/klaxon_calm.wav", filt(w, "lowpass", 1500), -23, .004, .06)

def whoosh():
    g = rng_for("whoosh"); d = 1.25; t = tt(d)
    e = np.minimum(t / .07, 1) ** 1.5 * np.exp(-np.maximum(t - .1, 0) / .2)
    y = air(g, d, 90, 900, e) + .6 * air(g, d, 700, 3500, e ** 1.6) + .8 * sweep(d, 95, 42) * e
    y += .30 * air(g, d, 4500, 12000, np.clip((t - .2) / .1, 0, 1) * np.exp(-np.maximum(t - .3, 0) / .22) * (.6 + .4 * np.sin(2 * np.pi * 31 * t)))
    one("furnace/incinerate_whoosh.wav", y, -16, .004, .12)

def grate():
    g = rng_for("grate"); d = 1.0
    y = modal(d, [178, 291, 447, 683, 1021, 1540, 2380], [.8, .9, .7, .6, .4, .25, .15], [.9, .8, .7, .5, .35, .25, .15], g, .0008)
    y += .8 * noise_hit(d, 300, 5000, .03, g) + .8 * sweep(d, 110, 58, .3) * exp_env(d, .3, .001)
    one("furnace/grate_clang.wav", y, -18, fo=.12)
    one("calm/grate_clang_calm.wav", filt(y, "lowpass", 700, 2), -22, .003, .12)

# --- orb ---
def split():
    g = rng_for("split")
    for v in range(3):
        y = place(.4, [(0, .7, click(g, 2600, .07)), (.028, .8, modal(.35, [hz("D6"), hz("D6") * 2.41], [.6, .3], [.3, .15], g)),
                       (.055, .8, modal(.3, [hz("A6"), hz("A6") * 2.41], [.6, .3], [.27, .13], g)), (0, .4, sweep(.12, 500, 1500) * exp_env(.12, .1, .004))])
        one(f"orb/split_{v + 1}.wav", y, -19, fo=.05)

def shatter():
    for v in range(3):
        g = rng_for("shatter", v); d = 1.3; y = np.zeros(n_of(d))
        put(y, noise_hit(.25, 2500, 17000, .09, g), 0, 1.6)
        put(y, modal(.4, g.uniform(1800, 7500, 14), g.uniform(.1, .35, 14), g.uniform(.06, .3, 14), g), 0, 1)
        for at in .02 + g.beta(1, 3.2, 60) * 1.05:
            f = g.uniform(3500, 11000); put(y, modal(.12, [f, f * 1.51], [.5, .3], [.09, .05], g), n_of(at), .7 * np.exp(-at / .4) * g.uniform(.3, 1))
        gr = brass("D2", .8, .35, g); put(y, gr / np.abs(gr).max(), 0, .35)
        one(f"orb/shatter_{v + 1}.wav", y, -16, fo=.12)
        one(f"calm/shatter_calm_{v + 1}.wav", filt(y, "lowpass", 1800, 2), -21, .003, .12)

def shard():
    g = rng_for("shard")
    for v, n in enumerate(["A6", "B6", "D7"]):
        f = hz(n); one(f"orb/shard_ping_{v + 1}.wav", modal(.5, [f, f * 2.76, f * 5.1], [.8, .2, .08], [.45, .2, .08], None, .0008), -27, fo=.05)

def reveal():
    """Bolt, glass-harmonica Dmaj9 swell, triple hallmark stamp. 250 ms of silence is applied by the game."""
    g = rng_for("reveal"); d = 3.4; t = tt(d); y = np.zeros_like(t)
    for i, n in enumerate(["D4", "A4", "C#5", "E5", "F#5", "A5", "D6"]):
        f = hz(n); s = .06 * i
        e = np.clip((t - s) / .5, 0, 1) ** 2 * np.exp(-np.maximum(t - s - .7, 0) / .85)
        y += e * (1 + .15 * np.sin(2 * np.pi * (4.6 + .3 * i) * t)) * (np.sin(2 * np.pi * f * t) + .12 * np.sin(4 * np.pi * f * t) + .06 * np.sin(6 * np.pi * f * t)) * .85 ** i
    y /= np.abs(y).max()
    put(y, clunk(g, 58, .6, 240), n_of(1.35), .8)
    for i in range(3): put(y, place(.16, [(0, 1, click(g, 1350, .09)), (0, .6, clunk(g, 120, .15, 700))]), n_of(1.95 + .17 * i), .6 + .1 * i)
    one("result/perfect_reveal.wav", y, -17, .004, .3)

# --- near miss ---
def nearmiss():
    g = rng_for("near"); d = 1.2; t = tt(d); y = np.zeros_like(t)
    def thump(a): 
        s = tt(.3); return a * np.sin(2 * np.pi * 58 * s) * np.minimum(s / .012, 1) * np.exp(-s / .062)
    for at in (0., .60):
        put(y, thump(1), n_of(at)); put(y, thump(.65), n_of(at + .20))
        put(y, click(g, 420, .04), n_of(at), .06)
    one("nearmiss/heartbeat.wav", y, -21, .004, .05)
    e = np.sin(np.pi * np.clip(t[:n_of(.9)] / .9, 0, 1)) ** .8
    s = tt(.9); f = 1850 + 240 * s + 14 * np.cumsum(g.standard_normal(len(s))) / np.sqrt(SR)
    ph = 2 * np.pi * np.cumsum(f) / SR
    grit = 1 + .5 * filt(g.standard_normal(len(s)), "lowpass", 90) * 12
    w = e * grit * (np.sin(ph) + .5 * np.sin(1.503 * ph) + .3 * np.sin(2.71 * ph)) + .5 * air(g, .9, 2000, 7000, e)
    one("nearmiss/wire_scrape.wav", w, -25, .01, .05)
    e = np.clip(t / d, 0, 1) ** 1.8 * np.clip((d - t) / .09, 0, 1) * (1 + .35 * np.sin(2 * np.pi * 9 * t))
    one("nearmiss/draft_inhale.wav", air(g, d, 260, 1500, e) + .3 * air(g, d, 1500, 4500, e ** 2), -23, .02, .06)

# --- results ---
def results():
    g = rng_for("results")
    y = place(2.2, [(0, .5, brass("D3", 1.3, .8, g) + brass("A3", 1.3, .8, g))] + [(.13 * i, .6, bell(n, 3 if i > 1 else 2, 1.6)) for i, n in enumerate(["D5", "A5", "B5", "D6"])])
    one("result/floor_cleared.wav", y, -17, fo=.3)
    d = 5.0; parts = []
    for at, ns, ln in [(0, ["D3", "A3", "D4"], .5), (.5, ["G3", "B3", "D4"], .5), (1.0, ["A3", "C#4", "E4"], .6), (1.6, ["D2", "D3", "A3", "D4", "F#4"], 2.6)]:
        parts += [(at, .30, brass(n, ln * 1.15, 1.0, g)) for n in ns]
    parts += [(1.6 + .11 * i, .55 * .95 ** i, bell(n, 3, 2.6)) for i, n in enumerate(["D5", "F#5", "A5", "D6", "F#6", "A6"])] + [(1.6, .8, clunk(g, 60, .6, 300))]
    one("result/run_won.wav", place(d, parts), -15, fo=.5)
    parts = [(0, .8, clunk(g, 52, .7, 210))] + [(at, .4, brass(n, ln, .35, g)) for at, n, ln in
             [(.25, "D3", .9), (.25, "A2", .9), (.95, "C3", .9), (.95, "G2", .9), (1.65, "A#2", 2.2), (1.65, "D2", 2.2), (1.65, "F2", 2.2)]]
    one("result/run_lost.wav", place(4.1, parts + [(1.7, .25, bell("D4", 1, 2.0))]), -18, .003, .5)

# --- board parts ---
def board_parts():
    g = rng_for("board_parts")
    one("board/chucker_bell.wav", place(.9, [(0, .7, click(g, 1600, .06)), (.02, 1, bell("D6", 2, .85)), (.09, .6, bell("A6", 2, .75))]), -20, fo=.1)
    one("board/tulip_catch.wav", place(.32, [(0, .8, click(g, 1250, .08)), (.05, .5, click(g, 1050, .08)), (.03, .5, clunk(g, 150, .22, 820))]), -21)
    one("board/tulip_eject.wav", place(.34, [(0, .9, click(g, 1500, .06)), (0, .6, sweep(.2, 180, 520) * exp_env(.2, .18, .003)), (.01, .4, air(g, .3, 1500, 7000, np.exp(-tt(.3) / .05)))]), -21)
    one("board/air_puff.wav", air(g, .4, 700, 5000, np.minimum(tt(.4) / .015, 1) * np.exp(-tt(.4) / .07)), -23, .003, .05)

# --- menu ---
def ui():
    g = rng_for("ui")
    one("ui/move.wav", click(g, 1900, .05, 1, .5), -30)
    one("ui/confirm.wav", place(.28, [(0, .8, click(g, 1100, .07)), (.03, .5, modal(.24, [hz("D6"), hz("A6")], [.6, .35], [.22, .18], None, .001))]), -24)
    one("ui/back.wav", place(.2, [(0, .7, click(g, 720, .07, 1, .4)), (.045, .6, click(g, 520, .08, 1, .3))]), -26)
    one("ui/buy.wav", place(.75, [(0, .8, click(g, 900, .08)), (.07, .7, clunk(g, 130, .2, 700)), (.13, .6, bell("A5", 2, .6)), (.2, .5, bell("D6", 2, .5))]), -21, fo=.08)
    y = place(.32, [(0, .8, clunk(g, 105, .2, 330)), (.11, .7, clunk(g, 95, .2, 310))])
    one("ui/error.wav", filt(y, "lowpass", 2200), -22)

def jobs():
    return [(f, ()) for f in (charge_loop, release, nudge, hopper, lever, flap, receipt, coins, furnace_idle, draft, chains, klaxon, whoosh, grate, split, shatter, shard, reveal, nearmiss, results, board_parts, ui)] + [(kaching, (t,)) for t in TIER]
