class_name SimTools
## Things built on top of BoardSim: the dotted path, slow time, replays.

## The real path down to the first thing the ball touches, and never further.
## `built` is the level's board, so that moving the launcher stays quick.
static func path(config: Dictionary, x: float, built: BoardDef = null) -> PackedVector2Array:
	var sim := BoardSim.new(config, built)
	sim.launch(x)
	var pts := PackedVector2Array([Vector2(sim.ball.x, sim.ball.y)])
	while not sim.finished:
		sim.step()
		pts.append(Vector2(sim.ball.x, sim.ball.y))
		for e in sim.events:
			if e.type == "impact":
				return pts
	return pts

## True when the ball will be down at the bucket within `slow_window_s` if nobody
## pushes it. The stage slows time then, so that a push can be aimed. It runs a
## copy ahead, so a ball about to bounce back up doesn't count. `was` keeps it on
## a little longer, so it doesn't flicker.
static func near_bucket(sim: BoardSim, was := false) -> bool:
	var window: float = sim.T.slow_window_s * (1.25 if was else 1.0)
	var mouth: float = sim.def.raw.bucket_y
	var o := sim.ball
	if sim.finished or o.y > mouth:
		return false
	if (-o.vy + sqrt(o.vy * o.vy + 2.0 * sim.T.gravity * (mouth - o.y))) / sim.T.gravity > window:
		return false
	var f := sim.fork()
	for i in int(window * BoardSim.TICKS):
		f.step()
		if f.ball.y >= mouth:
			return true
		if f.finished:
			break
	return false

static func make_replay(sim: BoardSim) -> Dictionary:
	return {"physics": BoardSim.PHYSICS_VERSION, "config": sim.config, "x": sim.launch_x, "inputs": sim.inputs, "hash": sim.state_hash()}

## Plays a replay to its end. True if every bit matched.
static func verify(r: Dictionary) -> bool:
	if int(r.physics) != BoardSim.PHYSICS_VERSION:
		return false
	var sim := BoardSim.new(r.config)
	sim.launch(r.x)
	while not sim.finished:
		for i: Dictionary in r.inputs:
			if int(i.tick) == sim.tick:
				sim.push(int(i.dir))
		sim.step()
	return sim.state_hash() == r.hash
