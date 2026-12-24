class_name SimTools
## Things built on top of BoardSim: aim preview, slow-motion probe, replays.

## The start of the real path: one bounce (or more, with an upgrade) plus a
## short stub, never the full drop.
static func preview(config: Dictionary, x: float, angle: float, speed: float, spin: float, bounces := 1) -> PackedVector2Array:
	var T := GameData.tuning()
	var sim := BoardSim.new(config)
	sim.launch(x, angle, speed, spin)
	var pts := PackedVector2Array()
	var o := sim.orbs[0]
	var length := 0.0
	var stub := -1
	var longest: float = T.preview_length + 3.0 * (bounces - 1)
	var left := bounces
	pts.append(Vector2(o.x, o.y))
	while not sim.finished and length < longest and stub != 0:
		var px := o.x
		var py := o.y
		sim.step()
		length += Det.dist(px, py, o.x, o.y)
		pts.append(Vector2(o.x, o.y))
		if stub > 0:
			stub -= 1
		else:
			for e in sim.events:
				if e.type == "impact":
					left -= 1
				if left == 0:
					stub = int(T.preview_stub_ticks)
		if o.outcome != "":
			break
	return pts

## True if an orb falling through the lower board is about to pass close to a
## chute lip. Runs a copy ahead, so it cannot affect the drop.
static func photo_finish(sim: BoardSim) -> bool:
	var T := GameData.tuning()
	var near_zone := false
	for o in sim.orbs:
		if o.outcome == "" and o.y >= 20.5 and o.vy > 2.5:
			near_zone = true
	if not near_zone or sim.finished:
		return false
	var f := sim.fork()
	var cy: float = sim.def.raw.chute.y
	for i in int(T.slowmo_probe_ticks):
		f.step()
		for o in f.orbs:
			if absf(o.y - cy) < 1.0:
				for lip in [f.chute_x - f.chute_w * 0.5, f.chute_x + f.chute_w * 0.5]:
					if Det.dist(o.x, o.y, lip, cy) < T.slowmo_distance:
						return true
		if f.finished:
			break
	return false

## True when an orb will be down at the chute's mouth within `finish_window_s`
## if nobody nudges it. This is when the stage slows time. It runs a copy ahead,
## so an orb that is about to bounce back up doesn't count. `was` keeps it on a
## little longer, so it doesn't flicker.
static func near_chute(sim: BoardSim, was := false) -> bool:
	var window: float = sim.T.finish_window_s * (1.25 if was else 1.0)
	var mouth: float = sim.def.raw.chute.y
	var close := PackedInt32Array()
	for o in sim.orbs:
		if o.outcome != "" or o.held_until >= 0 or o.y > mouth:
			continue
		if (-o.vy + sqrt(o.vy * o.vy + 2.0 * sim.T.gravity * (mouth - o.y))) / sim.T.gravity <= window:
			close.append(o.sim_id)
	if close.is_empty() or sim.finished:
		return false
	var f := sim.fork()
	for i in int(window * BoardSim.TICKS):
		f.step()
		for id in close:
			if f.orbs[id].y >= mouth:
				return true
		if f.finished:
			break
	return false

static func make_replay(sim: BoardSim) -> Dictionary:
	return {"format": 1, "physics": BoardSim.PHYSICS_VERSION, "config": sim.config, "launch": sim.launch_params,
		"inputs": sim.inputs, "ticks": sim.tick, "hash": sim.state_hash()}

## Starts a replay. Call replay_inputs before every step.
static func open_replay(r: Dictionary) -> BoardSim:
	var sim := BoardSim.new(r.config)
	sim.launch(r.launch.x, r.launch.angle, r.launch.speed, r.launch.spin)
	return sim

static func replay_inputs(sim: BoardSim, r: Dictionary) -> void:
	for i: Dictionary in r.inputs:
		if int(i.tick) == sim.tick:
			if i["do"] == "nudge":
				sim.nudge(int(i.value))
			else:
				sim.command(i["do"], i.value)

## Runs a replay to its end. Returns true if every bit matched.
static func verify(r: Dictionary) -> bool:
	if int(r.physics) != BoardSim.PHYSICS_VERSION:
		return false
	var sim := open_replay(r)
	while not sim.finished and sim.tick < int(r.ticks):
		replay_inputs(sim, r)
		sim.step()
	return sim.state_hash() == r.hash
