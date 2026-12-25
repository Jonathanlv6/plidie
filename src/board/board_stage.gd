class_name BoardStage
extends Node2D
## Plays a drop in real time: steps BoardSim at a fixed rate, moves the art
## between steps, and passes on what happened. Never changes the simulation.
## The interface is described in docs/GUIDE.md.

signal impact(event: Dictionary)
signal board_event(event: Dictionary)
signal drop_finished(result: Dictionary)

## SHOWING is a board to look at or to place pegs on, with no ball.
enum Mode { EMPTY, SHOWING, AIMING, RUNNING, DONE }

const PX := BoardArt.PX
const DT := BoardSim.DT
const COLORS := {
	"peg": [Color.WHITE, Color("1f4f91"), 34], "gold": [Color("ffd21f"), Color("6b3a00"), 46], "big_gold": [Color("ffb300"), Color("7a1f00"), 60],
	"pink": [Color("ff5cac"), Color("6d0540"), 60], "bumper": [Color("b592ff"), Color("35107a"), 38],
}

var shake_scale := 1.0        ## 0 turns shake off.
var paused := false
var slow_enabled := true      ## Slower time just above the bucket, so that a push can be aimed. Part of the game, not an effect.
var teach_slow := false       ## Very slow time while the first push is explained.
var mode := Mode.EMPTY
var config := {}
var sim: BoardSim
var art: BoardArt
var fx: BoardFx
var x := 0.0                  ## Where the launcher is. Kept between drops.

var _world: Node2D
var _view: BallView
var _count: Node2D
var _prev := []
var _drawn := []
var _acc := 0.0
var _clock := 0.0             ## Board clock in ticks. The bucket keeps moving while the player aims.
var _freeze := 0.0
var _shake := 0.0
var _path_dirty := false
var _slow := false
var _slow_left := 0.0
var _scale := 1.0

func _init() -> void:
	x = GameData.board().width * 0.5
	_world = Node2D.new()
	add_child(_world)

## Shows the board with a ball in the launcher, ready to aim.
func prepare(cfg := {}) -> void:
	show_board(cfg)
	mode = Mode.AIMING
	var skin: Dictionary = Skins.by_id(str(cfg.get("skin", "")))
	_view = Skins.view(skin, sim.T.ball_radius * PX)
	art.balls.add_child(_view)
	_count = Node2D.new()
	_count.draw.connect(_draw_count)
	art.balls.add_child(_count)
	config.material = skin.material
	_place_ball(Vector2(x, sim.T.launch_y))
	_path_dirty = true

## Shows the board alone.
func show_board(cfg := {}) -> void:
	config = BoardSim.normalise(cfg)
	_clock = fposmod(_clock, 1000000.0)
	config.clock = int(_clock)
	sim = BoardSim.new(config)
	if art != null:
		art.queue_free()
	_view = null
	_acc = 0.0
	_freeze = 0.0
	_shake = 0.0
	_slow = false
	_slow_left = sim.T.slow_max_s
	_scale = 1.0
	art = BoardArt.new()
	art.setup(sim.def)
	art.set_bucket(sim.bucket_x, sim.bucket_w)
	art.set_launcher(x, false)
	_world.add_child(art)
	fx = BoardFx.new()
	art.add_child(fx)
	mode = Mode.SHOWING

func set_x(to: float) -> void:
	var span := BoardSim.launch_range()
	to = clampf(to, span.x, span.y)
	if to != x:
		x = to
		_path_dirty = true

func launch() -> bool:
	if mode != Mode.AIMING:
		return false
	config.clock = int(_clock)
	sim = BoardSim.new(config, sim.def)
	sim.launch(x)
	fx.path = PackedVector2Array()
	mode = Mode.RUNNING
	_remember()
	_drawn = _prev
	_dispatch(sim.events)
	return true

func push(dir: int) -> bool:
	return mode == Mode.RUNNING and not paused and sim.push(dir)

## Leaves the current drop without a result.
func cancel() -> void:
	if art != null:
		art.queue_free()
		art = null
	mode = Mode.EMPTY

func _process(dt: float) -> void:
	if mode == Mode.EMPTY or paused:
		return
	if mode == Mode.RUNNING:
		_advance(minf(dt, 0.1))
	else:
		_clock += dt * BoardSim.TICKS
		art.set_bucket(BoardSim.bucket_at(config, _clock), sim.bucket_w)
	if mode == Mode.AIMING:
		if _path_dirty:
			_path_dirty = false
			fx.path = SimTools.path(config, x, sim.def)
			_place_ball(Vector2(x, sim.T.launch_y))
	art.set_launcher(x, mode in [Mode.AIMING, Mode.RUNNING, Mode.DONE])
	_shake = maxf(0.0, _shake - dt * (12.0 + _shake * 10.0))
	_world.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * shake_scale

func _advance(dt: float) -> void:
	if _freeze > 0.0:
		_freeze -= dt
		return
	if _slow:
		_slow_left -= dt
	# Only the clock slows down. Every physics step stays the same size.
	_scale = move_toward(_scale, 0.06 if teach_slow else sim.T.slow_scale if _slow else 1.0, dt / 0.08)
	_acc += dt * _scale
	while _acc >= DT and not sim.finished and _freeze <= 0.0:
		_acc -= DT
		_remember()
		sim.step()
		_dispatch(sim.events)
		if sim.tick % 3 == 0:
			_set_slow(slow_enabled and _slow_left > 0.0 and SimTools.near_bucket(sim, _slow))
	_draw_state(clampf(_acc / DT, 0.0, 1.0))
	if sim.finished:
		_set_slow(false)
		_clock = config.clock + sim.tick
		mode = Mode.DONE
		drop_finished.emit(sim.result())

func _set_slow(on: bool) -> void:
	if on != _slow:
		_slow = on
		board_event.emit({"type": "slowmo", "on": on, "tick": sim.tick})

func _remember() -> void:
	_prev = [Vector2(sim.ball.x, sim.ball.y), sim.ball.angle]

func _place_ball(at: Vector2) -> void:
	_view.position = at * PX
	_count.position = at * PX

func _draw_state(alpha: float) -> void:
	art.set_bucket(sim.bucket_x, sim.bucket_w)
	var at: Vector2 = _prev[0].lerp(Vector2(sim.ball.x, sim.ball.y), alpha)
	var turn := lerpf(_prev[1], sim.ball.angle, alpha)
	_view.roll_by((at - _drawn[0]) * PX, turn - _drawn[1])
	_place_ball(at)
	_drawn = [at, turn]
	_view.visible = sim.ball.outcome == ""
	_count.visible = _view.visible

## How many coins the ball in play carries.
func coins() -> int:
	return sim.ball.coins if sim != null and sim.ball != null else int(config.get("coins", 0))

func _draw_count() -> void:
	var text := str(coins())
	UiKit.draw_centred(_count, text, Vector2.ZERO, 34 if text.length() < 3 else 27, Color.WHITE, Color("1b2b4d"), 12)

func _dispatch(events: Array[Dictionary]) -> void:
	for e in events:
		match str(e.type):
			"impact":
				if art.pegs.has(e.element):
					art.pegs[e.element].hit()
				var power := clampf(e.impulse / 12.0, 0.0, 1.0)
				fx.burst(e.x, e.y, Vector2(e.nx, e.ny), COLORS[e.element_type][0] if COLORS.has(e.element_type) else Color.WHITE, 2 + int(power * 5.0), 3.0 + power * 8.0)
				if e.kick:
					_freeze = maxf(_freeze, 0.03)
					_shake = maxf(_shake, 5.0)
				e.material = config.get("material", "brass")
				impact.emit(e)
			"score":
				var c: Array = COLORS[e.element_type]
				fx.pop(e.x, e.y, "x%d" % e.times if e.times > 1 else "+%d" % e.add, c[0], c[1], c[2])
				if e.element_type != "bumper":
					art.pegs[e.element].set_spent(true)
				_count.queue_redraw()
				if e.element_type in ["big_gold", "pink"]:
					_freeze = maxf(_freeze, 0.04)
			"push":
				fx.burst(e.x - e.dir * 0.5, e.y, Vector2(-e.dir, 0), Color.WHITE, 12, 9.0)
				_shake = maxf(_shake, 3.0)
			"bucket":
				fx.burst(e.x, e.y - 0.4, Vector2.UP, Color("ffd21f"), 24, 13.0)
				art.cheer()
			"fire":
				fx.burst(e.x, e.y - 0.6, Vector2.UP, Color("ff7a1e"), 24, 11.0)
				art.flare()
				_shake = maxf(_shake, 5.0)
		board_event.emit(e)
