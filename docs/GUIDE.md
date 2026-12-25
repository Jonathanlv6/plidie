# Working on PliDie

The whole game in one sentence: drop the ball, hit pegs for coins, land in the bucket to keep them, and fill the bar before your balls run out. A ten year old should get it without reading. Anything new has to pass that test.

## Rules

- This repo is public. Commit only code, data, art and sound made for the game, or whose license allows it. Record the source of any art or sound in `art/CREDITS.md` or `audio/CREDITS.md`. No design research, and no text copied from it.
- One worktree each. Don't work in someone else's checkout: `git worktree add ../plidie-<part> -b <branch>`. This version lives on `main`, and the branch `full-version` holds the full version. Merge to `main` in small steps, with the tests passing, and never merge the two into each other.
- Numbers live in `data/`, not in code.
- Nothing in `src/sim/` may use `Vector2` maths, `sin`, `cos`, `pow`, `randf`, nodes or the clock. That keeps drops identical everywhere. Use `Det` and `Pcg32`. (`SimTools.path` returns `Vector2`s, for display only.)
- If a change alters any path, raise `BoardSim.PHYSICS_VERSION` and update the golden hashes (the test prints the new ones). Changing a level's bucket or pegs changes some hashes too, without a new version.
- One word for each thing, everywhere: ball, coins, keep, double it, bucket, fire, push, level, pick a prize, gold peg, pink peg, bumper. At most 8 words in a message, and no text under 26 px. The tests check this.
- Every screen works with mouse, keyboard and gamepad.

## Layout

| Path | What it is |
| --- | --- |
| `data/levels.json` | The board's shape and the six levels: goal, bucket, pegs |
| `data/rules.json` | Balls, pushes, prizes, doubling, ball looks |
| `data/elements.json`, `data/tuning.json` | What each peg does, and the physics |
| `src/sim/` | The physics and one drop. No nodes |
| `src/board/` | `BoardStage`: runs a drop in real time and draws it |
| `src/game/` | `GameState` (the rules of a game, no nodes), `Session` (what is saved), `SaveStore`, `Skins` |
| `src/ui/` | Screens, the bar, tips, input |
| `art/`, `audio/` | See `art/README.md` and `docs/AUDIO.md` |
| `tests/`, `tools/` | Tests and command-line tools |

## Run and test

```sh
Godot --path .                          # the game
tools/gd.sh tests/run_tests.gd          # physics, board and golden hashes, about 20 s
tools/gd.sh tests/run_rules_tests.gd    # rules, saving, prizes, tips and words, a few seconds
tools/ui_playthrough.sh                 # every screen with real key, mouse and pad events, no window
tools/ui_playthrough.sh 1280x800        # the same in a window, with pictures in build/shots
tools/audio_test.sh                     # sound, about 20 s
tools/bots.py 200 1                     # how hard each level is (docs/BOTS.md)
```

These use an empty home in `build/home`, so they never see a player's saves. `tools/gd.sh` finds Godot in /Applications. Set `GODOT` to use another path. After adding or pulling scripts, run Godot with `--headless --path . --import` once so class names are found.

## The rules of the game

- Six balls a level. The level ends at once when the bar is full. Out of balls: try the same level again, with an empty bar and every prize kept.
- Each peg pays once a drop: +1, gold +5, big gold +10, pink x2. A pink peg waits while the ball has no coins. A bumper pays +1 on every bounce.
- Two pushes a drop, left or right. A push always sends the ball the way you pushed.
- Bucket: the ball's coins go into the bar. Fire: only that ball's coins are gone. Nothing a player owns is ever lost.
- From level 3, a landing that doesn't fill the bar asks: keep, or double it. Doubling is a free drop that starts with twice the coins and has a smaller bucket. It can be repeated.
- After each level, one of three free prizes. New pegs go on the next level's board and come along to later levels, to the same place or the nearest plain peg.
- Closing the game in the middle of a drop gives the ball back.
- The physics frees a stuck ball by itself: a small kick, and after 14 seconds it falls through the pegs.

## Units

Everything on the board is in D: 1 D is one ball across, 50 px at 1080p. The board is 28.5 x 19.3 D, the origin is the top left, and y points down. Speeds are D/s. The simulation runs at 120 ticks a second with 4 sub-steps.

Peg ids are `r{row}c{column}` and mean the same place on every level.

## BoardStage

A `Node2D` with its origin at the board's top left corner.

```gdscript
stage.prepare(config)      # the board with a ball in the launcher
stage.show_board(config)   # the board alone
stage.set_x(x)             # moves the launcher. Kept between drops
stage.launch()
stage.push(-1)             # -1 left, 1 right. False if not possible now
stage.paused = true
```

`config` comes from `GameState.drop_config()`. Every key is optional: `level` (from 0), `changes` (peg id to type), `bucket` (width), `pushes`, `coins` (to start with), `seed`, `skin`.

| Signal | When |
| --- | --- |
| `impact(event)` | The ball hit something. Made for sound and sparks |
| `board_event(event)` | Every event, including impacts |
| `drop_finished(result)` | Once. `outcome` is `bucket` or `fire`, and `coins` is what the ball carried |

Events have `type` and `tick`: `launch`, `impact` (element_type, surface, material, impulse, x, y, hits), `score` (add, times, coins), `push` (dir), `freed`, `bucket`, `fire`, `finished`. The stage adds `slowmo` (on).

Time slows just above the bucket so that a person can aim a push. Only the clock slows, never the physics steps, so results don't depend on it.

## Saves

This version saves to `user://simple_save.json` and `user://simple_settings.cfg`. The full version's `user://save.json` and `user://settings.cfg` must never be written, renamed or removed. Its volume settings are read once, as the starting values.

## Why our own physics

The Godot Rapier add-on was tested first. It combines the bounce of two surfaces by its own rule, was not built to run ahead for an exact dotted path, and adds about 110 MB. The board only needs one circle against circles and lines, so a small solver does it with exact control.
