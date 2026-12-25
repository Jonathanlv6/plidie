#!/usr/bin/env python3
"""What a nudge is worth: the same drops with and without nudges, on each floor.

tools/nudge_lab.py DROPS "WAY" ["WAY" ...]     a way is options for tools/bots.gd, such as "react=0.3 finish_scale=1"

Half-worn brass unless a way says orb=glass:0.5, random aim. Waits for power like bots.py. Results are kept in build/nudges, so a stopped
measurement goes on where it was.
"""
import json, os, subprocess, sys, time
import bots

CHUNK, JOBS = 250, 7


def change(a, b, mark):
    """How often the mark comes up without and with nudges, on the same drops."""
    up = sum(x != mark and y == mark for x, y in zip(a, b))
    down = sum(x == mark and y != mark for x, y in zip(a, b))
    n = len(a)
    diff = (up - down) / n
    margin = 1.96 * ((up + down) / n - diff ** 2) ** 0.5 / n ** 0.5
    return "%.1f -> %.1f (%+.1f, margin %.1f)" % (100 * a.count(mark) / n, 100 * b.count(mark) / n, 100 * diff, 100 * margin)


def main():
    drops, ways = int(sys.argv[1]), sys.argv[2:]
    folder = os.path.join(bots.ROOT, "build", "nudges", bots.fingerprint())
    os.makedirs(folder, exist_ok=True)

    def base(way):  # these change drops without nudges too, so they have their own base
        return " ".join(["no_nudge"] + [w for w in way.split() if w.startswith(("wider=", "orb="))])

    def path(way, floor, first):
        return os.path.join(folder, "%s-%d-%d" % (way.replace(" ", "_").replace("=", "_"), floor, first))

    todo = [(w, f, n) for w in dict.fromkeys([base(w) for w in ways] + ways) for f in range(3)
            for n in range(0, drops, CHUNK) if not os.path.exists(path(w, f, n))]
    going = []
    while todo or going:
        while todo and len(going) < JOBS and bots.may_start():
            w, f, n = todo.pop(0)
            log = open(path(w, f, n) + ".log", "w")
            going.append((subprocess.Popen(["tools/gd.sh", "tools/bots.gd", "lab=%d" % CHUNK, "first=%d" % n, "floor=%d" % f,
                                            "out=" + path(w, f, n), *w.split()], cwd=bots.ROOT, stdout=log, stderr=log), path(w, f, n)))
        for g in [g for g in going if g[0].poll() is not None]:
            going.remove(g)
            if not os.path.exists(g[1]) or "ERROR" in open(g[1] + ".log").read():
                sys.exit(open(g[1] + ".log").read()[:2000])
        time.sleep(0.1)

    def read(way, floor):
        return "".join(open(path(way, floor, n)).read() for n in range(0, drops, CHUNK))[:drops]

    def info(way, floor):
        rows = [json.load(open(path(way, floor, n) + ".info")) for n in range(0, drops, CHUNK)]
        return {k: (max if k in ("deepest", "outside") else sum)(r[k] for r in rows) for k in rows[0]}

    for w in dict.fromkeys([base(w) for w in ways] + ways):
        i = [info(w, f) for f in range(3)]
        print("%-70s shattered %s  time-limit %d  nudges a drop %s  seconds a drop %s, board time %s  risk pegs hit a drop %s  shatters a risk peg hit %s  deepest in a peg %.5f  past a wall %.5f" % (
            w, " / ".join("%.1f%%" % (100 * r["shattered"] / drops) for r in i), sum(r["aborted"] for r in i),
            " / ".join("%.2f" % (r["nudges"] / drops) for r in i), " / ".join("%.1f" % (r["shown_s"] / drops) for r in i),
            " / ".join("%.2f" % (r["sim_s"] / drops) for r in i), " / ".join("%.3f" % (r["risk_hits"] / drops) for r in i),
            " / ".join("%.1f%%" % (100 * r["shattered"] / max(1, r["risk_hits"])) for r in i),
            max(r["deepest"] for r in i), max(r["outside"] for r in i)))
    for w in ways:
        cells = []
        for f in range(3):
            a, b = read(base(w), f), read(w, f)
            cells.append((change(a, b, "1"), change(a, b, "s")))
        print("%-44s landed    %s" % (w, "   ".join(c[0] for c in cells)))
        print("%-44s shattered %s" % ("", "   ".join(c[1] for c in cells)))


if __name__ == "__main__":
    main()
