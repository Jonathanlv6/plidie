# Bot play

Numbers from three scripted players, not from people. What each one does is at the top of `tools/bots.gd`.
Run it with `tools/bots.py RUNS SEED`. The same version, runs and seed give the same numbers.

## First measurement (main 0de98a1, physics version 2, seed 100, 1,000 runs each)

Targets 250 / 650 / 1600, three free brass orbs a run, three drops a floor.

| | careless | beginner |
|---|---|---|
| floor 1 cleared | 5.2% | 5.0% |
| floor 2 cleared, of those who got there | 0 of 52 | 0 of 50 |
| orbs landed in the chute, floor 1 | 42.5% | 42.0% |
| AC for a landed drop on floor 1, middle | 49 | 39 |
| orbs ran out before the drops, floor 2 | 40.4% | 52.0% |

The beginner is being checked: nudging does not help it yet, and it should.
