#!/usr/bin/env python3
"""Bot play: runs tools/bots.gd in several processes and adds up the results.

tools/bots.py GAMES SEED [bot=never,beginner,skilled] [choice=keep] [goals=25,40,50,60,75,90] [bucket=0.6]

What each bot does is written at the top of tools/bots.gd. The same games and
seed always give the same numbers. On a laptop it only runs on AC power.
"""
import json, os, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHUNK, JOBS = 25, 7


def on_power():
    try:
        text = subprocess.run(["pmset", "-g", "batt"], capture_output=True, text=True).stdout
    except OSError:
        return True
    return "AC Power" in text or "Battery" not in text


def play(bots, games, seed, extra):
    """All bots at once. Returns {bot: [game, ...]}."""
    folder = tempfile.mkdtemp(prefix="bots-")
    todo = [(b, f, os.path.join(folder, "%s-%d" % (b, f))) for b in bots for f in range(0, games, CHUNK)]
    files, going = list(todo), []
    while todo or going:
        while todo and len(going) < JOBS:
            if not on_power():
                sys.exit("not on AC power")
            b, first, out = todo.pop(0)
            log = open(out + ".log", "w")
            going.append((subprocess.Popen(["tools/gd.sh", "tools/bots.gd", "out=" + out, "bot=" + b, "seed=%d" % seed,
                                            "first=%d" % first, "runs=%d" % CHUNK, *extra], cwd=ROOT, stdout=log, stderr=log), out))
        for g in [g for g in going if g[0].poll() is not None]:
            going.remove(g)
            text = open(g[1] + ".log").read()
            if "ERROR" in text or not os.path.exists(g[1]):
                sys.exit("a bot failed:\n" + text[:3000])
        time.sleep(0.05)
    return {b: [json.loads(line) for bb, _, f in files if bb == b for line in open(f)][:games] for b in bots}


def report(bot, rows):
    n = len(rows)
    print("%s, %d games. Margin on cleared: up to %.1f points" % (bot, n, 98.0 / n ** 0.5))
    for i in range(6):
        lv = [r[i] for r in rows]
        drops = sum(x["drops"] - x["doubled"] for x in lv)
        coins = sorted(c for x in lv for c in x["coins"]) or [0]
        doubled = sum(x["doubled"] for x in lv)
        print("  level %d: cleared on one try %5.1f%%   landed %4.1f%%   coins a landing: middle %2d, best tenth %2d   balls used %.1f   %.1f s a drop%s" % (
            i + 1, 100 * sum(x["clear"] for x in lv) / n, 100 * sum(x["landed"] for x in lv) / drops, coins[len(coins) // 2], coins[int(len(coins) * .9)],
            drops / n, sum(x["seconds"] for x in lv) / sum(x["drops"] for x in lv),
            "   doubled %d, saved %.0f%%" % (doubled, 100 * sum(x["saved"] for x in lv) / doubled) if doubled else ""))
    sys.stdout.flush()


if __name__ == "__main__":
    games, seed = int(sys.argv[1]), int(sys.argv[2])
    extra = [a for a in sys.argv[3:] if not a.startswith("bot=")]
    names = [a[4:].split(",") for a in sys.argv[3:] if a.startswith("bot=")] or [["never", "beginner", "skilled"]]
    for name, rows in play(names[0], games, seed, extra).items():
        report(name, rows)
