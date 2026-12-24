# Art

Everything is generated from code, so it can be changed and rebuilt.

| Path | What it is |
| --- | --- |
| `board/board_art.gd` | `BoardArt`: draws a whole cabinet, with its moving chute, fire, lit pegs and tulips |
| `board/*.png`, `pegs/*.png` | Sprites. Each origin is the collider's centre |
| `pegs/stud.png` | An open stud: drawn wherever the type is `empty`, so also where a peg was removed |
| `title/title.webp`, `title/title_poster.gd` | The picture behind the title menu, and `TitlePoster`, which fits it to the window |
| `orbs/orb_view.gd` | `OrbView`: one rolling orb |
| `orbs/orb.gdshader` | 3 materials, 16 finishes, pattern seeds, wear and cracks |
| `orbs/orb_finishes.gd` | `OrbFinishes`: finish ids, names, and the seeds with a named look |
| `fx/furnace_fire.gdshader` | The furnace fire |

## Use

```gdscript
var art := BoardArt.new()          # child of the stage, at (0, 0)
art.setup(board_json, types, "Brass Assay Frame")   # types: element id -> current type
art.set_machine(chute_x, chute_w, shutter_closed, kill_y, heat)   # each frame, heat 0 to 1
art.set_launcher(x, y, angle, visible)
art.hit(element_id)                # flash
art.set_spent(element_id, true)    # a used peg goes dark
art.set_tulips(open); art.set_bypass(open); art.reset()

var orb := OrbView.create("steel", "case_hardened", 661, 0.01, radius_px)
art.orbs.add_child(orb)            # drawn between the back and front layers
orb.position = Vector2(o.x, o.y) * BoardArt.PX
orb.roll_by(movement_px, change_in_angle)
```

`BoardArt` only draws. `tools/art/board_shot.gd` is a complete example that plays real drops.

## Rebuild and check

```sh
tools/art/build_art.sh                 # every sprite
tools/art/build_art.sh pin rails       # only these
tools/art/build_art.sh title           # the title picture
godot --path . -s tools/art/orb_sheet.gd -- sheet.png          # every finish
godot --path . -s tools/art/board_shot.gd -- folder outlines   # board, with the real colliders on top
godot --path . -s tools/art/orb_bench.gd                       # frame time with 60 orbs
```

Rails and furnace cheeks are modelled from `data/boards/brass_assay_frame.json`, so rebuild `rails furnace_front` after moving them. Peg radii are in `build_pegs.py` and must match `data/elements.json`.
