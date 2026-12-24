"""75 second demo mix using the game's own files: hub, aiming, a banked drop, then a lost one."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "synth"))
from core import *
D = 75.0; y = np.zeros((2, n_of(D))); g = rng_for("preview")
def ld(rel): return sf.read(os.path.join(OUT, rel), always_2d=True)[0].T
def play(rel, at, gain=0., p=0., rate=1.):
    x = ld(rel)
    if rate != 1: x = np.stack([np.interp(np.arange(0, x.shape[1] - 1, rate), np.arange(x.shape[1]), c) for c in x])
    if x.shape[0] == 1:
        a = (p * .7 + 1) * np.pi / 4; x = np.stack([x[0] * np.cos(a), x[0] * np.sin(a)]) * 1.414
    put(y, x, n_of(at), db(gain))
def bed(rel, pts, gain=0., src=0.):
    """Looped bed with a volume curve given as (time, level 0..1) points."""
    a, b = n_of(pts[0][0]), n_of(pts[-1][0]); x = ld(rel); i = (np.arange(b - a) + n_of(src)) % x.shape[1]
    env = np.interp(np.arange(a, b) / SR, [q[0] for q in pts], [q[1] for q in pts])
    z = x[:, i] * env * db(gain); y[:, a:b] += z if len(z) == 2 else np.repeat(z, 2, 0)
def drop(t0, hits, mat, first=1):
    c = first - 1
    for dt, surf, s, p in hits:
        at = t0 + dt; v = g.integers(1, 6); play(f"impacts/body/{mat}_{s}_{v}.wav", at, -2, p, g.uniform(.96, 1.04)); play(f"impacts/surface/{surf}_{g.integers(1, 6)}.wav", at, 0, p)
        if surf in ("brass_pin", "chrome_mult"): play(f"chimes/chime_{min(c + 1, 14):02d}.wav", at, 0, p); c += 1
        if surf == "solenoid_bumper": play("chimes/hazard_tritone.wav", at, -1, p)

bed("music/hub_loop.ogg", [(0, 0), (.4, 1), (14, 1), (16.5, 0)])
play("ui/move.wav", 11.6); play("ui/move.wav", 12.1); play("ui/buy.wav", 12.9); play("ui/confirm.wav", 14.6)
S = 15.5                                                  # gameplay stems share one clock
n1, n2, t1, t2 = 32.6, 33.6, 36.4, 57.0
bed("music/stem_aiming.ogg", [(S, 0), (S + 2, 1), (n1, 1), (n1 + .08, .12), (n2, .12), (n2 + .2, 1), (54, 1), (59, .55), (66.3, .5), (66.5, 0)])
bed("furnace/idle_loop.wav", [(S, 0), (S + 2, 1), (n1, 1), (n1 + .08, .2), (n2, .2), (n2 + .2, 1), (68, 1), (72, .4), (D, 0)])
bed("music/stem_flight.ogg", [(S, 0), (24.5, 0), (25.2, 1), (n1, 1), (n1 + .08, .1), (n2, .1), (n2 + .2, .8), (37, 0), (47.5, 0), (48.2, 1), (66.3, 1), (66.5, 0)])
bed("music/stem_heat.ogg", [(S, 0), (54, 0), (58, 1), (66.3, 1), (66.5, 0)])
bed("launcher/charge_loop.wav", [(22.2, .5), (24.4, 1)]); play("launcher/release.wav", 24.4)
P = "brass_pin"; M = "chrome_mult"
drop(25, [(.35, P, "medium", -.2), (.8, P, "medium", -.35), (1.3, M, "medium", -.1), (1.75, P, "soft", .1), (2.3, "wall", "medium", .8), (2.75, P, "medium", .6), (3.2, M, "hard", .4),
          (3.7, "solenoid_bumper", "hard", .1), (4.3, P, "medium", -.2), (4.7, M, "medium", -.4), (5.2, "risk_peg", "medium", -.3), (5.9, P, "soft", -.1), (6.4, P, "medium", .1), (6.9, M, "medium", .2), (7.3, P, "soft", .15)], "brass")
play("chimes/risk_survive_chord.wav", 30.45, -1, -.3)
play("nearmiss/heartbeat.wav", n1); play("nearmiss/wire_scrape.wav", n1 + .1); play("nearmiss/draft_inhale.wav", n1 + .05)
play("impacts/surface/chute_lip_2.wav", n2)
for f, o in [("1_hopper_clunk", 0), ("2_lever_clack", .18), ("3_kaching_tier3", .34), ("4_split_flap", .62), ("5_receipt_stamp", 1.02), ("coin_rattle", .5)]: play(f"bank/{f}.wav", n2 + .3 + o)
play("chimes/milestone_x25.wav", 36.2); play("result/floor_cleared.wav", 38.6)
bed("launcher/charge_loop.wav", [(45.4, .5), (47.4, 1)]); play("launcher/release.wav", 47.4)
drop(48, [(.4, P, "medium", .2), (.9, P, "medium", .3), (1.4, "magnet_peg", "medium", .4), (2.1, M, "medium", .1), (2.6, P, "soft", 0), (3.1, "rubber_dampener", "medium", -.4), (3.8, P, "medium", -.5),
          (4.4, M, "hard", -.3), (4.9, "orb_orb", "medium", -.2), (5.4, P, "medium", 0), (6.1, "wall", "hard", -.9), (6.7, P, "medium", -.6), (7.4, M, "medium", -.4), (8.1, P, "soft", -.2)], "glass")
play("furnace/damper_chains.wav", 56.4); bed("furnace/draft_loop.wav", [(56.6, 0), (66.2, 1.6), (66.6, 0)])
for k in [61, 62, 63, 64, 64.5, 65, 65.5]: play("furnace/klaxon_ding.wav", k, -3)
drop(58, [(.5, P, "medium", .1), (1.2, M, "medium", .3), (2.0, P, "soft", .2), (3.2, P, "medium", 0), (4.1, "solenoid_bumper", "hard", -.1), (5.4, "wall", "medium", .8), (6.6, P, "medium", .5)], "glass", 11)
play("impacts/surface/risk_peg_3.wav", 65.9); play("orb/shatter_1.wav", 66.15); play("furnace/incinerate_whoosh.wav", 66.7); play("furnace/grate_clang.wav", 67.6)
play("orb/shard_ping_2.wav", 68.4); play("result/run_lost.wav", 69.6)
y *= np.minimum((D - tt(D)) / 1.2, 1); y *= db(-16 - lufs(y)); c = db(-2.4); k = .55 * c; a = np.abs(y)
y = np.where(a > k, np.sign(y) * (k + (c - k) * np.tanh((a - k) / (c - k))), y)
save("../build/preview_mix.ogg", y); z = ld("../build/preview_mix.ogg"); print("preview", z.shape[1] / SR, "s", round(lufs(z), 1), "LUFS", round(true_peak(z), 2), "dBTP")
