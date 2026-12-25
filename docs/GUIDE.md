# Working on PliDie

## Rules

- This repo is meant to be public. Commit only code, data, art and sound made for the game, or whose license allows it. Record the source of any art or sound in `art/CREDITS.md` or `audio/CREDITS.md`. No design research, and no text copied from it.
- One worktree each. Don't work in someone else's checkout: `git worktree add ../plidie-<part> -b <branch>`. This version lives on the branch `full-version`, and `main` holds the simple version. Merge to `full-version` in small steps, with the tests passing, and never merge the two into each other.
- Saves: this version uses `user://save.json` and `user://settings.cfg`. The simple version shares the folder and uses `user://simple_save.json` and `user://simple_settings.cfg`, which must never be written, renamed or removed here.
- Numbers live in `data/`, not in code.
- Nothing in `src/sim/` may use `Vector2` maths, `sin`, `cos`, `pow`, `randf`, nodes or the clock. That keeps drops identical everywhere. Use `Det` and `Pcg32`.
- If a change alters any trajectory, raise `BoardSim.PHYSICS_VERSION` and update the golden hashes (the test prints the new ones).

## Layout

| Path | What it is | Owner |
| --- | --- | --- |
| `data/` | All tuning: physics, orb materials, element types, floors, boards | everyone |
| `src/sim/` | The physics and one drop's logic. No nodes | core |
| `src/board/` | `BoardStage`: runs a drop in real time and draws it | core |
| `src/lab/` | Drop Lab: a small scene to try the board alone | core |
| `src/run/`, `src/ui/` | Run rules, economy, saving, menus, in-game display | rules |
| `art/` | Sprites, shaders, Blender sources | art |
| `audio/` | Sounds, music, the audio manager | sound |
| `tests/`, `tools/` | Tests and command-line tools | everyone |

## Run and test

```sh
tools/gd.sh tests/run_tests.gd      # all core tests; ends with an exit code
tools/gd.sh tools/soak.gd 900 0 brass   # many drops on floor 0-2: extraction rates and stalls
Godot --path . --script tools/lab_shot.gd -- folder   # pictures of a real drop (opens a window)
Godot --path .                          # the game, from the title screen (src/ui/app.tscn)
Godot --path . src/lab/drop_lab.tscn    # Drop Lab, the board alone, for testing
tools/gd.sh tests/run_rules_tests.gd [name]   # run rules, saving, and every workshop item on the real board
tools/bots.py 300 1                     # bot play: how often three kinds of player clear each floor (docs/BOTS.md)
tools/nudge_lab.py 1000 "react=0.3"     # the same drops with and without nudges
tools/ui_playthrough.sh 1280x800        # every screen on a stand-in board (tests/support/, never in the game)
tools/ui_playthrough.sh 1280x800 real   # complete runs on the real board. Pictures go to build/shots
tools/ui_playthrough.sh 1280x800 tutorial   # the tutorial: played, failed, skipped, left, replayed
# A window that loses focus cancels a click halfway. For checks without pictures use:
#   Godot --headless --path . --script tests/tutorial_playthrough.gd -- 1280x800
```

`tools/gd.sh` finds Godot in /Applications. Set `GODOT` to use another path. After adding or pulling scripts, run Godot with `--headless --path . --import` once so class names are found.

Extraction targets: about 55 to 70% on the first floor and 35 to 48% on the third, for the soak tool's `bot`, which nudges but does not aim.

## Units

Everything on the board is in D: 1 D is one orb diameter, or 32 px at 1080p. The field is 20 x 30 D, the origin is the top left, and y points down. Speeds are D/s, angles are degrees from straight down (positive is right), spin is rad/s (positive is clockwise). Impulses are N*s, masses kg. The simulation runs at 120 ticks a second with 4 sub-steps.

## BoardStage, the part everyone connects to

`BoardStage` (`src/board/board_stage.gd`) is a `Node2D`. Its origin is the board's top left corner.

```gdscript
stage.prepare(config)                       # shows the board and the loaded orb
stage.set_aim(x, angle, speed, spin)        # shows the aim preview
stage.launch()
stage.nudge(BoardSim.Nudge.LEFT)            # LEFT, RIGHT, UP. False if not available
stage.command("fuse", 3.5)                  # items: "fuse" seconds, "nudges" count, "abort"
stage.play_replay(replay, speed)            # such as stage.last_replay
stage.paused = true
stage.cancel()                              # leave the drop with no result
```

Every launch gets a tiny wobble (`launch_wobble_x`, `launch_wobble_angle` in `data/tuning.json`), so an orb never bounces straight up and down on one peg. It comes from the drop's seed, so the preview and replays include it. `launch_params` keeps the aim as the player set it. Until the player changes the aim, each drop starts tilted 5 degrees to a side picked by its seed. After that, their aim is kept between drops.

| Signal | When |
| --- | --- |
| `impact(event: Dictionary)` | An orb hit something. Made for sound and sparks |
| `board_event(event: Dictionary)` | Every event, including impacts |
| `drop_updated(live: Dictionary)` | Each frame during a drop. For the display |
| `drop_finished(result: Dictionary)` | Once, after every split piece has finished |
| `replay_finished()` | A replay ended. Replays send events but never `drop_finished` |

Settings to expose: `stage.shake_scale` (0 to 1) and `stage.slowmo_enabled`.

Time slows on every drop just before an orb gets down to the chute, so a person can time a nudge. In `data/tuning.json`, `finish_scale` is the speed (1 turns it off), `finish_window_s` is how much of the drop's own time it covers, and `finish_max_s` is the most real seconds one drop may use. It is separate from `slowmo_enabled`, which is the deeper slow motion with a zoom on high stakes drops. Both slow only the clock, never the physics steps, so seeds and replays are not affected. `SimTools.near_chute(sim)` tells a bot when it is on: a reaction of 0.2 real seconds costs only `0.2 * finish_scale` of the drop's time there. Both send one `slowmo` event when time slows and one when it is normal again.

### config (rules to board)

Every key is optional.

```gdscript
{
  "board": "brass_assay_frame",
  "orb": {"id": "any", "material": "brass", "finish": "", "pattern_seed": 0, "float": 0.25},
  "floor": {},                            # overrides one entry of data/floors.json
  "peg_changes": {"a3": "mult_peg"},      # element id -> type in data/elements.json. "" removes it.
                                          # Studs (s1 to s4, "studs" in the board file) start empty
  "risk_bonus": 0.0,                      # added to every risk peg's multiplier
  "absorb_shatters": 0,                   # how many failed risk pegs the orb survives
  "preview_bounces": 1,
  "seed": 1,                              # decides risk peg rolls
  "high_stakes": false                    # allows the deep slow motion with a zoom
}
```

### impact event

| Key | Type | Meaning |
| --- | --- | --- |
| `material` | String | Orb material: `brass`, `steel`, `glass` |
| `surface` | String | `brass`, `coin`, `bronze`, `silver`, `glass`, `bumper`, `wood`, `iron`, `lip`, `shutter` |
| `element`, `element_type` | String | Such as `b3`, `mult_peg` |
| `impulse` | float | N*s. About 0.5 is soft, 5 firm, 15 very hard |
| `speed` | float | Speed into the surface, D/s, up to 60 |
| `x`, `y` | float | Contact point in D. For stereo: `x / 20 * 2 - 1` |
| `nx`, `ny` | float | Direction from the surface to the orb |
| `hits` | int | Peg hits by this orb so far, for rising pitch |
| `orb` | int | Which orb or piece, from 0 |
| `kick` | bool | A bumper fired |
| `tick` | int | 120 a second, from launch |

Rolling contact does not send impacts.

### Other events

All have `type` and `tick`; most have `orb`, `x`, `y`.

`launch` (speed), `score` (element, element_type, flat_ac, add_mult, comp_mult), `chucker` (the star gate, opens the tulips), `tulip_catch`, `tulip_eject`, `risk_survived`, `shatter`, `crack` (risk peg failed but the orb lived), `cleave` (pieces), `orb_hit` (other, speed), `nudge` (dir), `fuse` (state: 0 standby, 1 armed, 2 warming, 3 critical, 4 lockout, 5 overdrive), `chute` (bullseye), `bypass`, `furnace` (miss_mm), `stall_puff`, `stall_flush`, `overload_vent`, `fuse_extended` (seconds), `nudges_added` (count), `shatter_absorbed`, `aborted`, `finished`. The stage also sends `slowmo` (on) through `board_event`.

### drop_updated (live)

`fuse_left_s`, `fuse_state`, `nudges_left`, `nudge_wait_s`, `tulips_open_s`, and `pieces`: one entry per orb with `outcome` (empty while moving), `share`, `flat_ac`, `add_mult`, `comp_mult`, `chute_mult`, `peg_hits`.

### drop_finished (result)

`orb_id`, `outcome` (`chute`, `bypass`, `shattered`, `incinerated`, `aborted`), `flat_ac`, `add_mult`, `comp_mult`, `chute_mult`, `duration` (seconds), `peg_hits`, `risk_pegs_survived`, `miss_distance_mm` (-1 if it never reached the chute's height), `cause`, `last_element`, `share`, `orb_intact` (false if lost or split, true if aborted), `split`, `pieces`, `state_hash`.

The board never works out a payout. One orb's yield is `(base + flat_ac) * (1 + add_mult) * comp_mult * chute_mult * share`. `add_mult` starts at 0 and `comp_mult` at 1. When `pieces` is not empty, add up the pieces that got out and ignore the top-level multipliers.

## For art

Sprites have their origin at the collider's centre, at 32 px per D for 1080p (render larger and scale down). Sizes come from `data/elements.json` and the board file:

- Radii in D: pin 0.22, add peg 0.28, mult peg 0.30, compound peg 0.30, risk peg 0.32, gate post 0.22, small bumper 0.75, centre bumper 1.10, tulip body 0.60 (mouth opens to 3.0).
- The chute mouth is `chute_width` between the lips (3.2, 2.6 and 2.35 D by floor, 15% narrower when critical). Lips have radius 0.22 and the sides go down 1.4 D. Make the left side, right side and shutter separate, because the width changes while it runs.
- The furnace kills at y 28.4. It rises 1 D when critical, then keeps rising in overdrive.

`BoardStage` draws the board with `BoardArt` and the orbs with `OrbView` (see `art/README.md`). After moving a rail in the board file, run `tools/art/build_art.sh rails furnace_front`.

## Why our own physics

The Godot Rapier add-on (v0.36.2) was tested first. It runs on Godot 4.8, and its solver iterations are real sub-steps: free fall matched 4 sub-steps. But it combines the bounce of two surfaces by its own rule, not the one this game needs, it was not built to run ahead for an exact aim preview, and it adds about 110 MB of zipped binaries. The board only needs circles against circles and lines, so a small solver does it with exact control. If we ever need stacking or complex bodies, Rapier is the tested fallback.

## Tutorial, free orbs and hints

- The tutorial plays on the normal screens. `src/run/practice.gd` holds its run and undoes losses. `src/ui/tutorial.gd` picks the lesson, points at things and has all the words. Everything it shows is a real drop: the nudge it asks for is found by simulating the rest of the drop on a copy.
- `App.run()` is the run on screen, so the practice run during the tutorial. The player's own is `app.session.run`.
- The profile remembers `tutorial_done`, `tutorial_saved` (left halfway) and `seen` (hints and actions that need no more explaining). Older saves without them load.
- Every run can start with three free brass orbs. They have ids like `loaner-1`, exist for that run only, and never reach the vault.
- Drops are the limit on a floor, not orbs. While drops are left, `RunState._after_drop` adds free orbs until `top_up` (3) can be dropped. A banked free orb leaves the run, an orb of the player's own rests until the next floor, and a lost one is gone. Screens that count orbs going home use `own_orbs`.
- A run keeps the rules it started with in `RunState.terms` (targets, drops, `top_up`, `refill`), so changing `data/rules.json` only affects new runs. Runs saved before `terms` existed get `FIRST_TERMS`. `tests/rules/saves/` has a real save of each kind.
- `Screen.hint(parent, id, text)` explains something new once.
