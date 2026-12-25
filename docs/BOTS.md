# Bot play

Numbers from three scripted players, not from people. What each one does is at the top of `tools/bots.gd`.
Run it with `tools/bots.py GAMES SEED`. The same version, games and seed give the same numbers.

The aim: a beginner clears level 1 on one try about 90% of the time, falling to about 65% on level 6. Skilled play does
clearly better, never pushing clearly worse, and neither keeping nor doubling is always right.

## The six levels (physics version 4, seed 11, not used for choosing the numbers)

200 games each. The margin is up to 7 points. After a missed level the bot moves on, with a prize like everyone.

| Cleared on one try | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| goal | 25 | 35 | 40 | 45 | 50 | 55 |
| never pushes | 64% | 67% | 32% | 34% | 25% | 27% |
| beginner | 92% | 88% | 74% | 74% | 68% | 68% |
| skilled | 99% | 98% | 94% | 95% | 99% | 98% |

- Balls land in the bucket 27 to 35% of the time without pushes, 51 to 57% for the beginner and 48 to 68% for skilled play.
- Later levels don't get harder for skilled play, because its prizes build up.
- A drop takes about 4.4 seconds of game time, without the slow time.

## Keep or double it?

The same 200 beginner games, always choosing the same:

| Cleared on one try | 3 | 4 | 5 | 6 | average |
|---|---|---|---|---|---|
| always keep | 75% | 74% | 69% | 65% | 71% |
| always double | 67% | 62% | 70% | 69% | 67% |
| a coin toss | 74% | 74% | 68% | 68% | 71% |

A doubled ball lands 23 to 30% of the time when always doubling. That is with a bucket 0.42 times as wide (`double_bucket`). At 0.62,
with other goals, always doubling did better on all four levels.

## Settings tried first

With goals 25, 40, 50, 60, 75, 90 and narrower buckets, a beginner who always kept cleared 60, 57, 47 and 40% of levels
3 to 6 (200 games, seed 2).
