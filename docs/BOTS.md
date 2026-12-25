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

Skilled play won 52.0% of 300 runs (margin 5.7), clearing 89.3, 81.0 and 71.9%.
Careless play does as well as a beginner, and one landed orb is usually enough for a floor.

## Six drops, refills and stronger nudges (stage B, seed 1200, not used for choosing the numbers)

Physics version 3. Targets 70 / 125 / 260, six drops a floor. While drops are left, a free brass orb takes the
place of a banked or lost one, so drops are the limit. The bots now react in real seconds and use the slow time
above the chute. Beginner and careless 1,000 runs each, skilled 250. The margin on
runs won is 2.5 points, and 6 for skilled.

| | beginner before | beginner after | careless before | careless after | skilled before | skilled after |
|---|---|---|---|---|---|---|
| floor 1 cleared | 76.5% | 79.8% | 77.5% | 79.9% | 89.3% | 91.2% |
| floor 2 cleared, of those who got there | 61.3% | 60.3% | 63.1% | 58.3% | 81.0% | 83.3% |
| floor 3 cleared, of those who got there | 48.2% | 43.9% | 49.9% | 41.6% | 71.9% | 75.8% |
| whole run won | 22.6% | 21.1% | 24.4% | 19.4% | 52.0% | 57.6% |

- Before is targets 15 / 20 / 35, three drops, no refills (seed 900, physics version 2). The bots nudge differently
  in the two columns, so compare the results and not the bots.
- Careless play still does about as well as a beginner. The launcher's first aim, straight down the middle, is a
  good one. A tuning sample of 300 runs showed a gap on floors 2 and 3, but the fresh seeds did not.
- A beginner needs two or more landings for 62% of clears on floor 1, 60% on floor 2 and 52% on floor 3.
- Half of a beginner's runs take under 4.6 minutes, the longest tenth from 6.5. This counts the slow time, but the
  time to aim and to read the screens is a guess.
- Other settings tried, 300 runs each (seed 11), won by beginner and careless: 4 drops 45 / 75 / 140, 17% and 15%.
  5 drops 60 / 95 / 175, 24% and 18%. 6 drops 70 / 100 / 170, 33% and 24%. With fewer drops, more floors are
  cleared by one lucky landing.

### Is risking worth it?

A risk gives up what the drop earned, for a better start on the orb's next drop. In the runs above, in AC:

| | risks | given up | extra earned by the next drop | net | came out ahead |
|---|---|---|---|---|---|
| beginner, who risks at random | 174 | 120 | 124 | +4 (margin 81) | 24% |
| skilled, who risks when it helps the floor | 42 | 29 | 98 | +69 (margin 62) | 43% |

So a random risk is about even with a big spread, and a well chosen one, after a small landing, gains.

## What a nudge is worth

`tools/nudge_lab.py 2000 ...`: the same 2,000 drops on each floor with and without nudges, random aim, half-worn orbs,
physics version 3. Reaction 0.3 s. Margins are about 2 points for landing.

| landed on floor 1 / 2 / 3 | brass | glass |
|---|---|---|
| no nudges | 43.8 / 30.8 / 24.2% | 35.2 / 26.9 / 17.6% |
| well timed, by a careful player | 56.5 / 42.5 / 35.2% | 56.5 / 41.1 / 31.6% |
| both nudges right at the start | 40.5 / 27.4 / 24.8% | 36.9 / 23.1 / 15.2% |

- The beginner bot, off by a whole orb width and wrong way 15% of the time, gains 5 to 7 points with brass.
- With the older, weaker nudges the careful player gained 0 to 3 points, because time slowed too late.
- Well-timed nudges add no more than 0.5 points of shatters. Both at the start add 2 to 3 points with glass and 0 to
  1 with brass, mostly because the orb hits more risk pegs. The chance for each hit stays the same.
