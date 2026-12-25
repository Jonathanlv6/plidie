# Art

Everything is generated from code, so it can be changed and rebuilt.

| Path | What it is |
| --- | --- |
| `board/board_art.gd` | `BoardArt`: draws a whole level with its bucket, fire, lit pegs and launcher |
| `board/peg_view.gd`, `board/bucket_view.gd` | One peg, and the bucket |
| `board/*.png` | Pegs, bumper, coin and lock. The origin is the middle, 160 px to 1 D |
| `balls/ball_view.gd` | `BallView`: one rolling ball |
| `balls/ball.gdshader`, `balls/ball_finishes.gd` | 3 materials and 16 finishes. `data/rules.json` picks the ones players can get |
| `fx/fire.gdshader` | The fire |

`BoardArt` only draws, at 50 px to 1 D. Shape and colour both tell things apart: a gold peg is round, a pink peg is a diamond.

Rebuild the pictures with `tools/art/build_sprites.py` (needs Pillow). Peg sizes there must match `data/elements.json`.
