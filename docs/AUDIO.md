# Audio guide

Nobody has listened to this audio yet. It has been measured, not judged by ear.

- Levels and mappings: `audio/audio_config.tres`. Change numbers there, not in code.
- Player: `audio/audio_manager.gd`, the autoload `Audio`. It only listens. It cannot change physics, timing or the simulation's random numbers.
- Scripts that make the sounds: `tools/audio/`. Files and their origin: `audio/CREDITS.md`.
- Check: `tools/audio_test.sh`, about 20 seconds.

## Using it

| When | Call |
|---|---|
| A board appears | Nothing. `Audio` finds any node with the `impact` and `board_event` signals and connects itself, unless the node has the meta `silent` |
| Everything in the menus | `Sfx` in `src/ui/sfx.gd`, which also works without audio |
| Coins go into the bar | `Sfx.bank(coins)` |
| A ball is doubled | `Sfx.tense(true)` adds the tense music layer |

`game_events` in the config says which event plays what: `launch`, `push`, `bucket`, `fire` and `freed`. The coin bells depend on the number of coins, so they come from `bank`.

Some sounds keep their older names, such as `floor_cleared` for a finished level and `run_lost` for running out of balls.

## Rules the mix follows

- An impact is two sounds: the ball's body (random pitch, plus or minus 4%) and the surface (never repitched).
- Chimes are exactly tuned and never repitched. The note comes from the ball's `hits`. Hit 14 and later hold D6.
- At most 10 chimes sound at once. Extra hits play quieter bodies instead.
- The three music layers centre on D and avoid F and F#, because the chimes use both. They must stay exactly the same length: 3,072,000 samples at 48 kHz (24 bars at 90 BPM).
- Slow time above the bucket ducks the music. Its sound lasts at most 3.2 real seconds, even if nobody ends it.
