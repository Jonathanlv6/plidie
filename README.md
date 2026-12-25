# PliDie, full version

A physics game about dropping precious orbs through a brass machine and getting them out before the furnace does. Built in Godot 4.8.

Aim, set power and spin, launch, and nudge the orb as it falls. Land in the moving chute, then bank the orb's credits or risk them for more. Miss, and it burns. A run has three floors with a target on each, and a workshop in between.

There are two versions of PliDie:

| Version | Branch | What it is |
| --- | --- | --- |
| Simple | [`main`](https://github.com/Jonathanlv6/plidie) | Six short levels: drop a ball, collect coins, fill the bar. Easy to pick up |
| Full (this one) | [`full-version`](https://github.com/Jonathanlv6/plidie/tree/full-version) | Orbs to collect, a workshop, risk and longer runs |

## Play

1. Get Godot 4.8 from [godotengine.org](https://godotengine.org/download).
2. Get this version: `git clone -b full-version https://github.com/Jonathanlv6/plidie.git plidie-full`
3. Open that folder in Godot and press Run. The first run offers a tutorial.

| | Mouse and keyboard | Gamepad |
| --- | --- | --- |
| Move the launcher | A D | LB RB |
| Aim | Drag, or Q E | Right stick |
| Power | W S | LT RT |
| Spin | Z C | X Y |
| Launch | Space | A |
| Nudge left, right, up | A, D, W | LB, RB, Y |
| Pause | Esc | Start |

Each version keeps its own save, so you can play both on one computer.

Work on it: read [docs/GUIDE.md](docs/GUIDE.md). To try the board alone, open `src/lab/drop_lab.tscn` and press Run Current Scene.
