# Audio guide

Nobody has listened to this audio yet. It has been measured, not judged by ear.

- Levels and mappings: `audio/audio_config.tres`. Change numbers there, not in code.
- Player: `audio/audio_manager.gd`, the autoload `Audio`. It only listens. It cannot change physics, timing or the simulation's random numbers.
- Scripts that make the sounds: `tools/audio/`. Files and their origin: `audio/CREDITS.md`.
- Checks: `tools/audio_test.sh` (the manager), `tools/audio_lab.sh` (real drops in Drop Lab, recorded and measured), and `tests/audio_menus.gd` (every menu with real audio)

## Using it

| When | Call |
|---|---|
| Board added to the scene | Nothing. `Audio` finds any node with the `impact` and `board_event` signals and connects itself. Game music starts unless a track is already playing, and stops when the board leaves |
| Changing music | `Audio.set_track("hub")`, `Audio.set_track("game")` or `Audio.set_track("")` |
| Pulling the launcher, 0 to 1 | `Audio.set_charge(amount)` |
| Payout banked | `Audio.bank(credits, x)` |
| Perfect-condition reveal | `Audio.play_sequence("reveal")` |
| Results and menus. In the menus, use `Sfx` in `src/ui/sfx.gd`, which works without audio too | `Audio.play("floor_cleared")`, `"run_won"`, `"run_lost"`, `"ui_move"`, `"ui_confirm"`, `"ui_back"`, `"ui_buy"`, `"ui_error"` |
| Settings | `Audio.set_volume("Music", 0.8)`, `Audio.calm_mode = true` |

The `chute` event plays the orb landing in the hopper. The bells depend on the payout, so call `Audio.bank()` for those.

These events make no sound of their own: `score` (its impact already played), `finished`, and `fuse` states 0 and 1.

## Rules the mix follows

- An impact is two sounds: the orb's body (random pitch, plus or minus 4%) and the surface (never repitched).
- Chimes are exactly tuned and never repitched. The note comes from the orb's `hits`. Hit 14 and later hold D6.
- At most 10 chimes sound at once. Extra hits play quieter bodies instead.
- The gameplay layers centre on D and avoid F and F#, because the chimes use both.
- The three gameplay layers must stay exactly the same length: 3,072,000 samples at 48 kHz (24 bars at 90 BPM). Beat 1 is 25 ms in.
- Slow motion plays once on nearly every drop, for about a second and a half just above the chute. Its sound lasts at most 3.2 real seconds, even if nobody ends it.
