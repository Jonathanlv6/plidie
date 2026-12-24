# Bot play

Numbers from three scripted players, not from people. What each one does is at the top of `tools/bots.gd`.
Run it with `tools/bots.py RUNS SEED`. The same version, runs and seed give the same numbers.

## First measurement (main 762751f, physics version 2, seed 100, 1,000 runs each)

Targets 250 / 650 / 1600, three free brass orbs a run, three drops a floor.

| | careless | beginner |
|---|---|---|
| floor 1 cleared | 5.2% | 5.0% |
| floor 2 cleared, of those who got there | 0 of 52 | 0 of 50 |
| orbs landed in the chute, floor 1 | 42.5% | 42.0% |
| AC for a landed drop on floor 1, middle | 49 | 39 |
| orbs ran out before the drops, floor 2 | 40.4% | 52.0% |

The beginner in this table had two faults, since corrected: it drew a new judgement error on every tick,
and it did not allow for its own delay or for how far one nudge pushes the orb.

## Lower targets and free orbs (stage A, seed 900, not used for choosing the numbers)

Targets 15 / 20 / 35, three drops a floor, orbs filled up to three on each floor. 1,000 runs each. The margin is
about 3 points on floor 1 and up to 5 on floor 3.

| | beginner before | beginner after | careless before | careless after |
|---|---|---|---|---|
| floor 1 cleared | 4.4% | 76.5% | 5.9% | 77.5% |
| floor 2 cleared, of those who got there | 1 of 44 | 61.3% | 1 of 59 | 63.1% |
| floor 3 cleared, of those who got there | 0 of 1 | 48.2% | 0 of 1 | 49.9% |
| whole run won | 0% | 22.6% | 0% | 24.4% |

Careless play does as well as a beginner, and one landed orb is usually enough for a floor.

## What a nudge is worth

The same 1,000 drops on floor 1, half-worn brass, random aim (`tools/gd.sh tools/bots.gd lab=1000 way=N`):
no nudges land 42.9%, a well-timed nudge 57 to 58%, the beginner with a 0.2 s reaction about 42%,
with 0.05 s 45 to 48%.
