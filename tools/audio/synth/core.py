"""Shared synthesis helpers. Everything is generated from maths and seeded noise; no samples."""
import os, zlib
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, sosfiltfilt, resample_poly, lfilter

SR = 48000
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))   # the repo
OUT = os.environ.get("AUDIO_OUT", os.path.join(ROOT, "audio"))
A4 = 440.0
_N = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

def hz(name):
    if not isinstance(name, str):
        return A4 * 2 ** ((name - 69) / 12)
    return A4 * 2 ** ((midi(name) - 69) / 12)

def midi(name):
    acc = name.count("#") - name.count("b")
    return 12 * (int(name[-1]) + 1) + _N[name[0]] + acc

def rng_for(name, k=0):
    return np.random.default_rng([zlib.crc32(name.encode()), k, 20261224])

def db(x): return 10 ** (x / 20)
def n_of(s): return int(round(s * SR))
def tt(d): return np.arange(n_of(d)) / SR

def filt(x, kind, f, order=2):
    return sosfilt(butter(order, f, kind, fs=SR, output="sos"), x)

def exp_env(d, t60, attack=0.0005):
    t = tt(d)
    e = 10 ** (-3 * t / t60)
    a = max(1, n_of(attack))
    e[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    return e

def modal(d, freqs, amps, t60s, rng=None, attack=0.0004):
    """Sum of decaying sines (struck-object resonance)."""
    t = tt(d)
    y = np.zeros_like(t)
    for f, a, r in zip(freqs, amps, t60s):
        if f > 20000: continue
        ph = rng.uniform(0, 2 * np.pi) if rng is not None else 0.0
        y += a * np.sin(2 * np.pi * f * t + ph) * 10 ** (-3 * t / r)
    k = max(1, n_of(attack))
    y[:k] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(k) / k)
    return y

def noise_hit(d, lo, hi, t60, rng, attack=0.0003):
    x = rng.standard_normal(n_of(d))
    x = filt(x, "bandpass", [lo, min(hi, 22000)])
    x /= np.sqrt(np.mean(x ** 2)) + 1e-12
    return x * exp_env(d, t60, attack) * 0.35

def sweep(d, f0, f1, shape=1.0):
    t = tt(d); u = np.linspace(0, 1, len(t)) ** shape
    return np.sin(2 * np.pi * np.cumsum(f0 * (f1 / f0) ** u) / SR)

def loop_noise(n, shape_fn, rng):
    """Noise whose spectrum is set by shape_fn(freqs). Periodic in n, so it loops with no seam."""
    f = np.fft.rfftfreq(n, 1 / SR)
    m = shape_fn(np.maximum(f, 1.0)) * (f > 18)
    s = m * np.exp(1j * rng.uniform(0, 2 * np.pi, len(f)))
    x = np.fft.irfft(s, n)
    return x / np.sqrt(np.mean(x ** 2))

def band_shape(lo, hi, p=2):
    return lambda f: 1 / np.sqrt((1 + (lo / f) ** (2 * p)) * (1 + (f / hi) ** (2 * p)))

def put(buf, x, at, gain=1.0, wrap=False):
    """Mix x into buf at a sample index, optionally wrapping past the end."""
    at = int(round(at))
    if wrap:
        n = buf.shape[-1]
        if x.shape[-1] <= n:
            at %= n
            k = min(x.shape[-1], n - at)
            buf[..., at:at + k] += gain * x[..., :k]
            if k < x.shape[-1]: buf[..., :x.shape[-1] - k] += gain * x[..., k:]
            return
        raise ValueError("event longer than loop")
    if at >= buf.shape[-1]: return
    k = min(x.shape[-1], buf.shape[-1] - at)
    buf[..., at:at + k] += gain * x[..., :k]

def place(d, parts):
    y = np.zeros(n_of(d))
    for at, gain, x in parts: put(y, x, n_of(at), gain)
    return y

def soft(x, drive=1.0): return np.tanh(x * drive) / np.tanh(drive)

# ---------- measurement (also used by verify.py) ----------
def _k(x):
    b1, a1 = [1.53512485958697, -2.69169618940638, 1.19839281085285], [1, -1.69065929318241, 0.73248077421585]
    b2, a2 = [1.0, -2.0, 1.0], [1, -1.99004745483398, 0.99007225036621]
    return lfilter(b2, a2, lfilter(b1, a1, x, axis=-1), axis=-1)

def _blocks(x, win, hop):
    x = np.atleast_2d(x)
    w, h = n_of(win), n_of(hop)
    if x.shape[1] < w: x = np.pad(x, ((0, 0), (0, w - x.shape[1])))
    c = np.cumsum(np.pad(_k(x) ** 2, ((0, 0), (1, 0))), axis=1)
    i = np.arange(0, x.shape[1] - w + 1, h)
    return ((c[:, i + w] - c[:, i]) / w).sum(0)

def loud_short(x):
    """Loudest 100 ms, K-weighted (dB): used for one-shot effects."""
    return -0.691 + 10 * np.log10(_blocks(x, 0.1, 0.01).max() + 1e-15)

def lufs(x):
    """Gated integrated loudness, BS.1770."""
    p = _blocks(x, 0.4, 0.1)
    l = lambda v: -0.691 + 10 * np.log10(v + 1e-15)
    p = p[l(p) > -70]
    if not len(p): return -99.0
    return float(l(p[l(p) > l(p.mean()) - 10].mean()))

def true_peak(x):
    x = np.atleast_2d(x)
    return 20 * np.log10(max(np.abs(x).max(), np.abs(resample_poly(x, 4, 1, axis=1)).max()) + 1e-12)

def decay40(x):
    """Time from the peak until a 5 ms RMS envelope stays 40 dB below the peak."""
    w = n_of(0.005)
    e = np.sqrt(np.convolve(np.asarray(x) ** 2, np.ones(w) / w, "same"))
    p = int(e.argmax())
    return (np.nonzero(e > e[p] * 0.01)[0][-1] - p) / SR

def seam_ratio(x, order):
    """Largest step (or change of slope) across the loop join, relative to the 99.9th percentile close by."""
    w = n_of(.25); d = np.abs(np.diff(np.concatenate([x[:, -w:], x[:, :w]], 1), order, axis=1))
    return float(d[:, w - 2:w + 1].max() / np.quantile(np.delete(d, range(w - 2, w + 1), 1), .999))

# ---------- finishing and saving ----------
def clean(x, fade_in=0.0004, fade_out=0.01, hp=22):
    pad = n_of(0.1)
    y = np.pad(x, (pad, pad))
    y = sosfiltfilt(butter(2, hp, "highpass", fs=SR, output="sos"), y)[pad:-pad]
    w = np.ones(len(y))
    a, b = max(2, n_of(fade_in)), min(max(2, n_of(fade_out)), len(y) // 2)
    w[:a] = 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    w[-b:] = 0.5 + 0.5 * np.cos(np.pi * (np.arange(b) + 1) / b)
    y = y * w
    return y - w * (y.sum() / w.sum())

def level(x, target, measure=loud_short, ceiling=-1.5):
    """Scale to target loudness. If peaks would pass the ceiling, round them off gently."""
    y = x * db(target - measure(x))
    for _ in range(14):
        tp = true_peak(y)
        if tp <= ceiling: break
        c = db(ceiling - 0.3)
        k = 0.6 * c
        a = np.abs(y)
        y = np.where(a > k, np.sign(y) * (k + (c - k) * np.tanh((a - k) / (c - k))), y)
        y = y * db(np.clip(target - measure(y), 0, 6))
    tp = true_peak(y)
    return y * db(ceiling - tp) if tp > ceiling else y

def save(rel, x, loop=False):
    p = os.path.join(OUT, rel)
    # The scripts also know sounds of the earlier, full version. Only those still in use are made again.
    if not os.path.exists(os.path.join(ROOT, "audio", rel)): return rel
    os.makedirs(os.path.dirname(p), exist_ok=True)
    x = np.asarray(x)
    if rel.endswith(".ogg"):
        # Vorbis adds a small error at the file edges. For loops, use the smallest file whose decoded join is clean.
        for q in (np.arange(.35, .02, -.015).round(3) if loop else (.35,)):
            with sf.SoundFile(p, "w", SR, x.shape[0], format="OGG", subtype="VORBIS", compression_level=float(q)) as f:
                for i in range(0, x.shape[1], 48000): f.write(x.T[i:i + 48000])
            if not loop or max(seam_ratio(sf.read(p)[0].T, o) for o in (1, 2)) < 1.2: break
        else: raise RuntimeError("no quality setting gives a clean loop join")
    else:
        sf.write(p, x.T, SR, subtype="PCM_16")
    return rel
