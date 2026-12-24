"""Combo chimes. Exactly tuned (A4 = 440 Hz) and never randomly pitched in game."""
from core import *

NOTES = ["D4", "E4", "F4", "A4", "B4", "C5", "D5", "E5", "F#5", "G5", "A5", "B5", "C#6", "D6"]

def bell(note, tier, d):
    f = hz(note); g = rng_for("chime" + note)
    if tier == 1:      # muted vibraphone: tuned bar partials 1:4:10
        y = modal(d, [f, 4 * f, 10 * f], [1, .16, .04], [.95, .30, .09], None, .003)
        return y + .05 * noise_hit(d, 600, 2500, .02, g, .001)
    if tier == 2:      # brass chime with a soft octave double
        y = modal(d, [f, 2 * f, 2.76 * f, 5.4 * f], [1, .42, .16, .08], [1.4, 1.0, .5, .22], None, .0015)
        return y + .07 * noise_hit(d, 2000, 8000, .012, g)
    y = modal(d, [f / 2, f, 2 * f, 3 * f, 4.2 * f, 5.4 * f], [.22, 1, .45, .22, .14, .07], [2.2, 1.9, 1.2, .8, .45, .3], None, .001)
    y += .07 * noise_hit(d, 3500, 12000, .010, g)
    for i in range(1, 5):                            # faint ratchet ticks behind the bell tower
        put(y, noise_hit(.015, 2500, 7000, .008, g), n_of(.09 * i), .05 / i)
    return y

def chime(i):
    tier = 1 if i < 4 else 2 if i < 9 else 3
    d = {1: 1.0, 2: 1.4, 3: 1.9}[tier]
    save(f"chimes/chime_{i + 1:02d}.wav", level(clean(bell(NOTES[i], tier, d), fade_out=.12), -21))

def tritone():
    g = rng_for("tritone"); d = .5
    a, b = hz("D3"), hz("G#3")
    y = modal(d, [a, b, a * 2.76, b * 2.76, a * 5.4], [1, .9, .3, .25, .1], [.42, .36, .15, .12, .06], None, .002)
    save("chimes/hazard_tritone.wav", level(clean(y + .5 * noise_hit(d, 200, 1800, .03, g)), -19))

def chord(notes, d, tier, spread=.0):
    y = np.zeros(n_of(d))
    for i, n in enumerate(notes): put(y, bell(n, tier, d - spread * i), n_of(spread * i), .9 ** i)
    return y

def survive():
    save("chimes/risk_survive_chord.wav", level(clean(chord(["D5", "A5", "E6", "A6"], 1.7, 3, .035), fade_out=.15), -18))

def brass(note, d, bright, g):
    """Low brass: harmonics that open up with the breath, plus slow lip vibrato."""
    f = hz(note); t = tt(d)
    e = np.minimum(t / .045, 1) * (.75 + .25 * np.exp(-t / .12)) * np.clip((d - t) / (d * .55), 0, 1) ** 1.3
    ph = 2 * np.pi * np.cumsum(f * (1 + .0018 * np.sin(2 * np.pi * 4.7 * t + g.uniform(0, 6)) - .012 * np.exp(-t / .025))) / SR
    y = np.zeros_like(t)
    for h in range(1, 26):
        if h * f > 9000: break
        fall = h * f / (420 + 1900 * bright * e)
        y += np.sin(h * ph + g.uniform(0, .6)) / h ** .55 * np.exp(-fall) * e
    return y

def milestone(name, notes, d, bright, hiss):
    g = rng_for("milestone" + name)
    y = sum(brass(n, d, bright, g) for n in notes)
    y /= np.abs(y).max()
    h = noise_hit(d, 2500, 12000, hiss, g, .01) * .35
    put(y, h, n_of(.06)); save(f"chimes/milestone_{name}.wav", level(clean(soft(y, 1.2), .003, .08), -16))

def jobs():
    return [(chime, (i,)) for i in range(14)] + [(tritone, ()), (survive, ()),
        (milestone, ("x25", ["D2", "A2", "D3", "A3"], .9, .7, .35)),
        (milestone, ("x50", ["D2", "A2", "D3", "E3", "A3"], 1.2, 1.0, .5)),
        (milestone, ("fever", ["D2", "A2", "D3", "E3", "A3", "D4"], 1.7, 1.4, .8))]
