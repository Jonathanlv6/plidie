class_name BoardStage
extends Node2D
## Plays a drop in real time: steps BoardSim at a fixed rate, moves the art
## between steps, and passes on what happened. Never changes the simulation.
## The interface is described in docs/GUIDE.md.

signal impact(event: Dictionary)
signal board_event(event: Dictionary)
signal drop_updated(live: Dictionary)
signal drop_finished(result: Dictionary)
signal replay_finished()

enum Mode { EMPTY, AIMING, RUNNING, REPLAY, DONE }

## Until the player aims, each drop starts tilted this much, to a side picked by its seed.
const FIRST_TILT := 5.0
const PX := 32.0
const DT := BoardSim.DT
## Freeze in seconds, shake in pixels.
const FREEZE := {"risk_survived": [0.048, 6.0], "shatter": [0.075, 11.0], "chute": [0.055, 5.0], "furnace": [0.0, 7.0], "cleave": [0.048, 6.0], "crack": [0.048, 6.0], "nudge": [0.0, 5.0], "stall_flush": [0.0, 3.0]}
const SPARKS := {"brass": Color("ffd98a"), "steel": Color("dfe9ff"), "glass": Color("a8fff4")}

var shake_scale := 1.0         ## For a settings slider. 0 turns shake off.
var paused := false
var slowmo_enabled := true     ## The deep slow motion with its zoom. For a settings switch.
var finish_slow_enabled := true ## Slower time just above the chute, so a nudge can be timed. Part of the game, not an effect.
var mode := Mode.EMPTY
var config := {}
var sim: BoardSim
var art: BoardArt
var fx: BoardFx
var last_replay := {}
var aim := {"x": 10.0, "angle": 0.0, "speed": 14.0, "spin": 0.0}

var _world: Node2D
var _views := {}
var _prev := {}
var _drawn := {}
var _acc := 0.0
var _clock := 0.0              ## Board clock in ticks. The chute keeps moving while you aim.
var _freeze := 0.0
var _shake := 0.0
var _aim_dirty := false
var _aim_touched := false
var _slow := false
var _slow_left := 0.0
var _slow_wait := 0.0
var _finish := false           ## An orb is about to reach the chute.
var _finish_left := 0.0        ## Real seconds of it this drop may still use.
var _slow_told := false
var _scale := 1.0
var _zoom := 0.0
var _replay := {}
var _replay_speed := 1.0

func _ready() -> void:
	_make_world()

func _make_world() -> void:
	if _world == null:
		_world = Node2D.new()
		add_child(_world)

## Shows the board with this orb loaded, ready to aim.
func prepare(cfg := {}) -> void:
	_make_world()
	config = BoardSim.normalise(cfg)
	_clock = fposmod(_clock, 1000000.0)
	config.clock = int(_clock)
	_open(BoardSim.new(config))
	mode = Mode.AIMING
	if not _aim_touched:
		aim.angle = FIRST_TILT if Pcg32.new(config.seed, 5).next_float() < 0.5 else -FIRST_TILT
	_add_view(0, Vector2(aim.x, sim.T.launch_y), sim.T.orb_radius)
	_aim_dirty = true

func set_aim(x: float, angle: float, speed: float, spin := 0.0) -> void:
	var T := GameData.tuning()
	var before := aim
	aim = {"x": clampf(x, T.launch_x_min, T.launch_x_max), "angle": clampf(angle, -T.launch_angle_max, T.launch_angle_max),
		"speed": clampf(speed, T.launch_speed_min, T.launch_speed_max), "spin": clampf(spin, -T.launch_spin_max, T.launch_spin_max)}
	_aim_touched = _aim_touched or aim != before
	_aim_dirty = true

func launch() -> bool:
	if mode != Mode.AIMING:
		return false
	config.clock = int(_clock)
	sim = BoardSim.new(config)
	sim.launch(aim.x, aim.angle, aim.speed, aim.spin)
	fx.preview = PackedVector2Array()
	mode = Mode.RUNNING
	_remember()
	_dispatch(sim.events)
	return true

func nudge(dir: BoardSim.Nudge) -> bool:
	return mode == Mode.RUNNING and sim.nudge(dir)

## Item effects during a drop: "fuse" (seconds), "nudges" (count), "abort".
func command(kind: String, value := 0.0) -> bool:
	return mode == Mode.RUNNING and sim.command(kind, value)

## Leaves the current drop without a result.
func cancel() -> void:
	if art != null:
		art.queue_free()
		art = null
	mode = Mode.EMPTY

func play_replay(replay: Dictionary, speed := 1.0) -> void:
	_replay = replay
	_replay_speed = speed
	config = replay.config
	_open(SimTools.open_replay(replay))
	mode = Mode.REPLAY
	_remember()

func _open(s: BoardSim) -> void:
	sim = s
	if art != null:
		art.queue_free()
	_views = {}
	_prev = {}
	_drawn = {}
	_acc = 0.0
	_freeze = 0.0
	_shake = 0.0
	_slow = false
	_slow_wait = 0.0
	_finish = false
	_finish_left = sim.T.finish_max_s
	_slow_told = false
	_scale = 1.0
	_zoom = 0.0
	var types := {}
	for e in sim.def.elements:
		types[e.id] = e.type
	art = BoardArt.new()
	art.setup(sim.def.raw, types, sim.def.raw.name)
	_world.add_child(art)
	fx = BoardFx.new()
	art.add_child(fx)

func _process(dt: float) -> void:
	if mode == Mode.EMPTY or paused:
		return
	match mode:
		Mode.AIMING:
			_clock += dt * BoardSim.TICKS
			if _aim_dirty:
				_aim_dirty = false
				fx.preview = SimTools.preview(config, aim.x, aim.angle, aim.speed, aim.spin, int(config.get("preview_bounces", 1)))
			_views[0].position = Vector2(aim.x, sim.T.launch_y) * PX
			art.set_machine(BoardSim.chute_x_at(sim.def.raw, sim.floor_cfg, _clock), sim.chute_w, false, sim.kill_y, 0.1)
		Mode.RUNNING, Mode.REPLAY:
			_advance(minf(dt, 0.1))
	art.set_launcher(sim.launch_params.get("x", aim.x), sim.T.launch_y, sim.launch_params.get("angle", aim.angle))
	_shake = maxf(0.0, _shake - dt * (12.0 + _shake * 10.0))
	var jolt := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * shake_scale
	# Zoom toward the lowest orb during slow motion.
	var zoom: float = 1.0 + (sim.T.slowmo_zoom - 1.0) * _zoom
	var focus := Vector2(sim.chute_x, sim.def.raw.chute.y) * PX
	_world.scale = Vector2.ONE * zoom
	_world.position = focus * (1.0 - zoom) + jolt

func _advance(dt: float) -> void:
	if _freeze > 0.0:
		_freeze -= dt
		return
	_slow_wait = maxf(0.0, _slow_wait - dt)
	if _slow:
		_slow_left -= dt
		if _slow_left <= 0.0:
			_set_slow(false)
	if _finish:
		_finish_left -= dt
	# Only the clock slows down. Every physics step stays the same size.
	_scale = move_toward(_scale, sim.T.slowmo_scale if _slow else sim.T.finish_scale if _finish else 1.0, dt / 0.08)
	_zoom = move_toward(_zoom, 1.0 if _slow else 0.0, dt / 0.08)
	_acc += dt * _scale * (_replay_speed if mode == Mode.REPLAY else 1.0)
	while _acc >= DT and not sim.finished and _freeze <= 0.0:
		_acc -= DT
		_remember()
		if mode == Mode.REPLAY:
			SimTools.replay_inputs(sim, _replay)
		sim.step()
		_dispatch(sim.events)
		if mode == Mode.RUNNING and sim.tick % 3 == 0:
			_finish = finish_slow_enabled and _finish_left > 0.0 and not sim.finished and SimTools.near_chute(sim, _finish)
		if mode == Mode.RUNNING and slowmo_enabled and config.get("high_stakes", false) and not _slow and _slow_wait <= 0.0 and sim.tick % 6 == 0:
			if SimTools.photo_finish(sim):
				_set_slow(true)
	if sim.finished:
		_slow = false
		_finish = false
	_tell_slow()
	_draw_state(clampf(_acc / DT, 0.0, 1.0))
	drop_updated.emit(sim.live())
	if sim.finished:
		_clock = sim.clock0 + sim.tick
		if mode == Mode.REPLAY:
			mode = Mode.DONE
			replay_finished.emit()
		else:
			mode = Mode.DONE
			last_replay = SimTools.make_replay(sim)
			drop_finished.emit(sim.result())

func _set_slow(on: bool) -> void:
	_slow = on
	_slow_left = sim.T.slowmo_max_s
	if not on:
		_slow_wait = sim.T.slowmo_cooldown_s

## One event when time slows, for either reason, and one when it is normal again.
func _tell_slow() -> void:
	if _slow_told != (_slow or _finish):
		_slow_told = not _slow_told
		board_event.emit({"type": "slowmo", "on": _slow_told, "tick": sim.tick})

func _remember() -> void:
	for o in sim.orbs:
		_prev[o.sim_id] = [o.x, o.y, o.angle]

func _add_view(id: int, at: Vector2, r: float) -> void:
	var orb: Dictionary = config.orb
	var v := OrbView.create(orb.material, orb.finish, int(orb.pattern_seed), orb.float, r * PX)
	v.position = at * PX
	art.orbs.add_child(v)
	_views[id] = v

func _draw_state(alpha: float) -> void:
	art.set_machine(sim.chute_x, sim.chute_w, sim.shutter_closed(), sim.kill_y, 0.1 + 0.18 * int(sim.fuse_state))
	art.set_bypass(sim.bypass_open())
	art.set_tulips(sim.tulips_open())
	for i in sim.spent.size():
		if sim.spent[i] == 1:
			art.set_spent(sim.def.elements[i].id, true)
	for o in sim.orbs:
		var p: Array = _prev.get(o.sim_id, [o.x, o.y, o.angle])
		var at := Vector2(lerpf(p[0], o.x, alpha), lerpf(p[1], o.y, alpha))
		var turn := lerpf(p[2], o.angle, alpha)
		if not _views.has(o.sim_id):
			_add_view(o.sim_id, at, o.r)
		var last: Array = _drawn.get(o.sim_id, [at, turn])
		var v: OrbView = _views[o.sim_id]
		v.visible = o.outcome == ""
		v.position = at * PX
		v.roll_by((at - last[0]) * PX, turn - last[1])
		_drawn[o.sim_id] = [at, turn]

func _dispatch(events: Array[Dictionary]) -> void:
	for e in events:
		var type: String = e.type
		if type == "impact":
			art.hit(e.element)
			var power := clampf(e.impulse / 12.0, 0.0, 1.0)
			if e.element_type != "wall" or power > 0.3:
				fx.burst(e.x, e.y, Vector2(e.nx, e.ny), SPARKS.get(e.material, Color.WHITE), 1 + int(power * 7.0), 4.0 + power * 14.0)
			_shake = maxf(_shake, 0.8 + power * 1.5)
			if e.kick:
				_freeze = maxf(_freeze, 0.032)
				_shake = maxf(_shake, 4.5)
			impact.emit(e)
		elif type == "score":
			if e.flat_ac > 0.0:
				fx.pop(e.x, e.y, "+%d" % int(e.flat_ac), Color("ffe2a0"))
			elif e.comp_mult > 1.0:
				fx.pop(e.x, e.y, "x%.2f" % e.comp_mult, Color("ff9d8a"))
			elif e.add_mult >= 0.1:
				fx.pop(e.x, e.y, "+%.2fx" % e.add_mult, Color("ffc15e"))
				_freeze = maxf(_freeze, 0.018)
		elif type in ["shatter", "cleave", "crack"]:
			for i in 3:
				fx.burst(e.x, e.y, Vector2.UP.rotated(TAU * i / 3.0), Color("ffffff"), 10, 14.0)
		elif type == "chute":
			fx.burst(e.x, e.y, Vector2.UP, Color("ffd98a"), 26, 16.0)
		elif type == "furnace":
			fx.burst(e.x, e.y, Vector2.UP, Color("ff7a2e"), 26, 13.0)
		if FREEZE.has(type):
			_freeze = maxf(_freeze, FREEZE[type][0])
			_shake = maxf(_shake, FREEZE[type][1])
		board_event.emit(e)
