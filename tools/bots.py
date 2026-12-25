#!/usr/bin/env python3
"""Bot play: runs tools/bots.gd in several processes and adds up the results.

tools/bots.py RUNS SEED [bot=beginner,careless,skilled] [targets=40,60,80] [give=ID] [orb=steel:0.2] [never_risk]
    what if: [refill=1] [loaners=5] [drops=4] [wider=0.6] [risk_pegs=0]

What each bot does is written at the top of tools/bots.gd. The same runs and
seed always give the same numbers.
"""
import glob, hashlib, json, os, re, statistics as st, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHUNK = 10  # fixed, so the skilled bot's memory does not depend on the machine
JOBS = 7


_power = {"asked": -100.0, "ok": True, "level": 0}


def may_start():
    """Asked before each batch. On a Mac laptop: only on AC power, and not while the
    battery still falls. Batches already going are left to finish."""
    if time.time() - _power["asked"] < 20:
        return _power["ok"]
    _power["asked"] = time.time()
    try:
        text = subprocess.run(["pmset", "-g", "batt"], capture_output=True, text=True).stdout
    except OSError:
        return True
    charge = re.search(r"(\d+)%", text)
    if charge:
        level = int(charge.group(1))
        _power["ok"] = "AC Power" in text and level >= _power["level"]
        # After a fall, go on once it has risen again from the lowest point.
        _power["level"] = level if _power["ok"] else min(_power["level"], level + 1)
    return _power["ok"]


def fingerprint():
    """Changes with anything that could change a result."""
    h = hashlib.sha1()
    for pattern in ("data/*.json", "data/boards/*.json", "src/sim/*.gd", "src/run/*.gd", "src/run/drop/*.gd", "tools/bots.gd"):
        for f in sorted(glob.glob(os.path.join(ROOT, pattern))):
            if f.endswith("/practice.gd"):  # the tutorial, which bots never play
                continue
            h.update(open(f, "rb").read())
    return h.hexdigest()[:10]


def play(bot, runs, seed, extra):
    """Each batch is a file in build/bots, so a stopped measurement goes on where it was."""
    name = "-".join([fingerprint(), bot, str(seed)] + extra).replace(":", "_").replace("=", "_")
    folder = os.path.join(ROOT, "build", "bots", name)
    os.makedirs(folder, exist_ok=True)
    files = [os.path.join(folder, "%06d.json" % first) for first in range(0, runs, CHUNK)]
    todo = [(i * CHUNK, f) for i, f in enumerate(files) if not os.path.exists(f)]
    going = []
    while todo or going:
        while todo and len(going) < JOBS and may_start():
            first, out = todo.pop(0)
            log = open(out + ".log", "w")
            going.append((subprocess.Popen(
                ["tools/gd.sh", "tools/bots.gd", "out=" + out, "bot=" + bot, "seed=%d" % seed,
                 "first=%d" % first, "runs=%d" % CHUNK, *extra],
                cwd=ROOT, stdout=log, stderr=log), out))
        done = [g for g in going if g[0].poll() is not None]
        going = [g for g in going if g not in done]
        for _, out in done:
            text = open(out + ".log").read()
            if "ERROR" in text or not os.path.exists(out):
                sys.exit("a bot failed:\n" + text[:3000])
        time.sleep(0.1)
    return [json.loads(line) for f in files for line in open(f)][:runs]


def pct(a, b):
    return "%.1f%%" % (100.0 * a / b) if b else "-"


def report(bot, rows):
    n = len(rows)
    wins = sum(r["win"] for r in rows)
    print("%s: %d runs, %s won all floors (margin %.1f points)" % (
        bot, n, pct(wins, n), 196.0 * (max(wins, 1) / n * (1 - wins / n) / n) ** 0.5))
    for i in range(3):
        fl = [r["floors"][i] for r in rows if len(r["floors"]) > i]
        if not fl:
            continue
        k = len(fl)
        clear = sum(f["cleared"] for f in fl)
        drops = [d for f in fl for d in f["drops"]]
        landed = [d for d in drops if d["paid"]]
        ac = sorted(d["ac"] for d in landed if d["start"] == 1.0) or [0]
        q = lambda p: ac[min(len(ac) - 1, int(p * len(ac)))]
        lost = sum(d["out"] in ("incinerated", "shattered", "split") for d in drops)
        out_of_orbs = sum(not f["cleared"] and f["unused"] > 0 for f in fl)
        banked = sorted(f["banked"] for f in fl)
        risked = [d for d in landed if d.get("risked")]
        carried = [d for d in drops if d["start"] > 1.0]
        print("  floor %d: reached %d, cleared %s (margin %.1f), failed with drops left but no orbs %s" % (
            i + 1, k, pct(clear, k), 196.0 * (clear / k * (1 - clear / k) / k) ** 0.5, pct(out_of_orbs, k)))
        print("    orbs at start %.2f, drops used %.2f, chute %s, shattered %s, orbs lost %.2f a floor" % (
            st.mean(f["orbs"] for f in fl), len(drops) / k, pct(len(landed), len(drops)),
            pct(sum(d["out"] == "shattered" for d in drops), len(drops)), lost / k))
        print("    AC a landed drop: middle %d, half between %d and %d, best tenth from %d; banked on the floor: middle %d, best tenth from %d" % (
            q(.5), q(.25), q(.75), q(.9), banked[k // 2], banked[int(.9 * k)]))
        won = [f for f in fl if f["cleared"]]
        open_ = [d for d in drops if d.get("open")]
        print("    cleared with one landing %s of clears; risked %s of the %d landings that did not reach the target" % (
            pct(sum(sum(d["paid"] for d in f["drops"]) == 1 for f in won), len(won)), pct(sum(d["risked"] for d in open_), len(open_)), len(open_)))
        print("    risked %d times; carried drops landed %s of %d" % (
            len(risked), pct(sum(d["paid"] for d in carried), len(carried)), len(carried)))
    # The time a drop takes includes slow time near the chute; a risked orb slows about 1.3 s more.
    # 12 s to aim, 5 s to bank or risk, 10 s of screens a floor, 40 s a workshop: a guess, not measured.
    length = sorted(sum(sum(d["s"] + 1.3 * (d["start"] > 1.0) + 12 + (5 if d["paid"] else 0) for d in f["drops"]) + 10 + 40 * (i > 0)
                        for i, f in enumerate(r["floors"])) / 60 for r in rows)
    print("  run length, partly guessed: middle %.1f min, longest tenth from %.1f min" % (length[n // 2], length[int(.9 * n)]))
    stranded = sum("stranded" in f for r in rows for f in r["floors"])
    bought = {}
    for r in rows:
        for b in r["bought"]:
            bought[b] = bought.get(b, 0) + 1
    print("  middle credits taken home %d; stranded without orbs %d; bought %s" % (
        st.median(r["net"] for r in rows), stranded, bought or "nothing"))
    sys.stdout.flush()


if __name__ == "__main__":
    runs, seed = int(sys.argv[1]), int(sys.argv[2])
    extra = [a for a in sys.argv[3:] if not a.startswith("bot=")]
    bots = [a[4:].split(",") for a in sys.argv[3:] if a.startswith("bot=")] or [["beginner", "careless", "skilled"]]
    for b in bots[0]:
        report(b, play(b, runs, seed, extra))
