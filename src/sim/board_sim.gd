class_name BoardSim
extends RefCounted
## One drop on one level, from the launcher to the bucket or the fire.
##
## Pure logic: no nodes, no wall clock, no global random calls. The same config
## and the same inputs give the same bits every time (see tests/run_tests.gd).
## 120 ticks a second, 4 sub-steps a tick, swept collisions.
##
## Use: sim = BoardSim.new(config); sim.launch(x)
##      while not sim.finished: sim.step(); sim.push(-1)
## Read sim.ball, sim.events (this tick's events) and sim.result().

const PHYSICS_VERSION := 4   ## Raise this when a change alters any path.
const TICKS := 120
const SUBSTEPS := 4
const DT := 1.0 / 120.0
const H := 1.0 / 480.0
const NONE := 2.0

var config := {}
var def: BoardDef
var T := {}
var tick := 0
var ball: Ball
var events: Array[Dictionary] = []
var inputs: Array[Dictionary] = []
var launch_x := 0.0
var finished := false
var quiet := false           ## True in previews and copies: skips building events.
var pushes_left := 0
var push_ready := 0
var spent := PackedByteArray() ## Pegs that already gave their coins in this drop.
var bucket_x := 0.0
var bucket_vx := 0.0
var bucket_w := 0.0

var _pending: Array[int] = []
# Sweep results.
var _nx := 0.0
var _ny := 0.0

## config = {level (from 0), changes: {peg id: type}, bucket (width), travel, speed,
##   pushes, coins (what the ball starts with), seed, clock}. Everything has a default.
## A copy passes `built`, because building a board is slow.
func _init(cfg := {}, built: BoardDef = null) -> void:
	config = normalise(cfg)
	T = GameData.tuning()
	def = built if built != null else BoardDef.build(int(config.level), config.changes)
	pushes_left = int(config.pushes)
	bucket_w = config.bucket
	spent.resize(def.elements.size())
	_move_bucket()

static func normalise(cfg: Dictionary) -> Dictionary:
	var level: Dictionary = GameData.levels()[int(cfg.get("level", 0))]
	var out := {"level": 0, "changes": {}, "bucket": level.bucket, "travel": level.travel, "speed": level.speed,
		"pushes": GameData.rules().pushes, "coins": 0, "seed": 1, "clock": 0}
	out.merge(cfg.duplicate(true), true)
	out.seed = int(out.seed) & 0xFFFFFFFFFFFF # A file keeps 53 bits of a number.
	out.bucket = Det.q(out.bucket)
	# A wide bucket travels less, so that it never meets the ramps.
	out.travel = Det.q(maxf(0.5, minf(out.travel, GameData.board().bucket_room - out.bucket * 0.5)))
	return out

## Where the bucket is at a board clock tick. The view uses this while aiming.
static func bucket_at(cfg: Dictionary, clock: float) -> float:
	return GameData.board().width * 0.5 + cfg.travel * Det.dsin(clock * DT * cfg.speed / cfg.travel)

## The launcher's furthest left and right.
static func launch_range() -> Vector2:
	var m: float = GameData.tuning().launch_margin
	return Vector2(m, GameData.board().width - m)

## Rounded to fixed steps, so a replay stores it exactly.
func launch(x: float) -> void:
	assert(ball == null, "Already launched")
	launch_x = Det.q(roundf(clampf(x, T.launch_margin, def.width - T.launch_margin) * 1000.0) / 1000.0)
	# Without a wobble, a ball dropped dead centre on a peg bounces straight up and
	# down for ever. It comes from the drop's seed, so the dotted path has it too.
	var r := Pcg32.new(int(config.seed), 4)
	var lean := 1.0 if r.next_float() < 0.5 else -1.0
	ball = Ball.new()
	ball.x = launch_x + lean * T.wobble_x * (0.5 + 0.5 * r.next_float())
	ball.y = T.launch_y
	ball.vx = lean * T.wobble_vx * (0.5 + 0.5 * r.next_float())
	ball.vy = T.launch_speed
	ball.coins = int(config.coins)
	ball.stall_x = ball.x
	ball.stall_y = ball.y
	_emit({"type": "launch", "x": ball.x, "y": ball.y})

func can_push() -> bool:
	return not finished and ball != null and pushes_left > 0 and tick >= push_ready

## Pushes the ball left (-1) or right (1) at the start of the next tick.
func push(dir: int) -> bool:
	if not can_push():
		return false
	pushes_left -= 1
	push_ready = tick + int(T.push_wait_ticks)
	_pending.append(dir)
	inputs.append({"tick": tick, "dir": dir})
	return true

func step() -> void:
	if finished or ball == null:
		return
	events = []
	for dir in _pending:
		# The ball always ends up going the way the player pushed, whatever it did before.
		ball.vx = (minf(ball.vx, 0.0) if dir < 0 else maxf(ball.vx, 0.0)) + dir * T.push_speed
		_clamp_speed()
		_emit({"type": "push", "dir": dir, "x": ball.x, "y": ball.y})
	_pending.clear()
	_move_bucket()
	for s in SUBSTEPS:
		if ball.outcome == "":
			_move(s * H)
	tick += 1
	if ball.outcome == "":
		_watch_stall()
		if tick >= int(T.max_ticks):
			_end("fire")
	if ball.outcome != "":
		finished = true
		_emit({"type": "finished"})

## A full copy, for looking ahead.
func fork() -> BoardSim:
	var c := BoardSim.new(config, def)
	c.quiet = true
	c.tick = tick
	c.ball = ball.copy()
	c.launch_x = launch_x
	c.finished = finished
	c.pushes_left = pushes_left
	c.push_ready = push_ready
	c.spent = spent.duplicate()
	c.inputs = inputs.duplicate(true)
	c._pending = _pending.duplicate()
	c._move_bucket()
	return c

func _move_bucket() -> void:
	var clock := int(config.clock) + tick
	bucket_x = bucket_at(config, clock)
	bucket_vx = (bucket_at(config, clock + 1) - bucket_x) * TICKS

# --- Motion -----------------------------------------------------------------

func _move(frac: float) -> void:
	var o := ball
	var r: float = T.ball_radius
	var drag: float = T.drag * sqrt(o.vx * o.vx + o.vy * o.vy)
	o.vx -= drag * o.vx * H
	o.vy += (T.gravity - drag * o.vy) * H
	o.spin *= 1.0 - T.spin_damping * H
	_clamp_speed()

	# A ball that is still up here after a long time passes through the pegs.
	var free := tick >= int(T.free_ticks)
	var y_before := o.y
	var rem := H
	var t0 := frac
	for hop in 5:
		var dx := o.vx * rem
		var dy := o.vy * rem
		var best := NONE
		var bn_x := 0.0
		var bn_y := 0.0
		var bi := -1
		var surface := 0.0
		if dx < 0.0 and o.x + dx < r:
			best = maxf(0.0, (r - o.x) / dx); bn_x = 1.0; bi = def.wall_index
		elif dx > 0.0 and o.x + dx > def.width - r:
			best = maxf(0.0, (def.width - r - o.x) / dx); bn_x = -1.0; bi = def.wall_index
		if dy < 0.0 and o.y + dy < r:
			var t := maxf(0.0, (r - o.y) / dy)
			if t < best:
				best = t; bn_x = 0.0; bn_y = 1.0; bi = def.wall_index
		for c in def.near(o.x, o.y):
			if free and def.elements[def.owner[c]].shape == "circle":
				continue
			var t := _sweep(o.x, o.y, dx, dy, def.ax[c], def.ay[c], def.bx[c], def.by[c], def.cr[c] + r)
			if t < best:
				best = t; bn_x = _nx; bn_y = _ny; bi = def.owner[c]
		# The moving bucket's sides, seen from its own frame.
		var top: float = def.raw.bucket_y
		if o.y > top - 2.0:
			var lip: float = def.raw.rim_r
			var out := bucket_w * 0.5 + lip
			for side: float in [-1.0, 1.0]:
				var sx := bucket_x + bucket_vx * t0 + side * out
				var t := _sweep(o.x, o.y, dx - bucket_vx * rem, dy, sx, top, sx, top + def.raw.bucket_depth, lip + r)
				if t < best:
					best = t; bn_x = _nx; bn_y = _ny; bi = def.rim_index; surface = bucket_vx
		if bi < 0:
			o.x += dx
			o.y += dy
			break
		o.x += dx * best
		o.y += dy * best
		_bounce(bi, bn_x, bn_y, surface)
		t0 += rem * best
		rem *= 1.0 - best
	# Nothing below should ever trigger; it stops a bad board from losing a ball.
	o.x = clampf(o.x, r, def.width - r)
	o.y = maxf(o.y, r)
	o.angle += o.spin * H
	_check_end(y_before, frac + H)

## Earliest contact of a moving point with a capsule of radius r, as a fraction
## of the move. Returns NONE for no hit. Leaves the surface normal in _nx, _ny.
func _sweep(px: float, py: float, dx: float, dy: float, x1: float, y1: float, x2: float, y2: float, r: float) -> float:
	var best := _sweep_circle(px, py, dx, dy, x1, y1, r)
	if x1 == x2 and y1 == y2:
		return best
	var kx := _nx
	var ky := _ny
	var t := _sweep_circle(px, py, dx, dy, x2, y2, r)
	if t < best:
		best = t; kx = _nx; ky = _ny
	var ex := x2 - x1
	var ey := y2 - y1
	var l := sqrt(ex * ex + ey * ey)
	var nx := -ey / l
	var ny := ex / l
	var d := (px - x1) * nx + (py - y1) * ny
	if d < 0.0:
		d = -d; nx = -nx; ny = -ny
	var vn := dx * nx + dy * ny
	if vn < 0.0 and d + vn < r:
		t = maxf(0.0, (d - r) / -vn)
		var u := ((px + dx * t - x1) * ex + (py + dy * t - y1) * ey) / (l * l)
		if u >= 0.0 and u <= 1.0 and t < best:
			best = t; kx = nx; ky = ny
	_nx = kx
	_ny = ky
	return best

func _sweep_circle(px: float, py: float, dx: float, dy: float, cx: float, cy: float, r: float) -> float:
	var mx := px - cx
	var my := py - cy
	var b := mx * dx + my * dy
	if b >= 0.0:
		return NONE
	var c := mx * mx + my * my - r * r
	var t := 0.0
	if c > 0.0:
		var a := dx * dx + dy * dy
		var disc := b * b - a * c
		if disc < 0.0:
			return NONE
		t = (-b - sqrt(disc)) / a
		if t > 1.0:
			return NONE
	var hx := mx + dx * t
	var hy := my + dy * t
	var l := sqrt(hx * hx + hy * hy)
	if l < 0.000000001:
		return NONE
	_nx = hx / l
	_ny = hy / l
	return t

func _bounce(i: int, nx: float, ny: float, surface_vx: float) -> void:
	var o := ball
	var e: Dictionary = def.elements[i]
	var r: float = T.ball_radius
	var rvx := o.vx - surface_vx
	var vn := -(rvx * nx + o.vy * ny)
	if vn <= 0.0:
		return
	var rest: float = minf(e.bounce, T.bounce_max)
	if vn < T.settle_speed:
		rest *= vn / T.settle_speed
	var dvn := (1.0 + rest) * vn
	# Friction: a solid ball needs 2/7 of the slip to start rolling.
	var tx := -ny
	var ty := nx
	var slip := rvx * tx + o.vy * ty - o.spin * r
	var dvt := clampf(-slip * 2.0 / 7.0, -e.friction * dvn, e.friction * dvn)
	o.vx += nx * dvn + tx * dvt
	o.vy += ny * dvn + ty * dvt
	o.spin = clampf(o.spin - dvt * 2.5 / r, -T.max_spin, T.max_spin)
	var last: int = o.contacts.get(i, -1000)
	o.contacts[i] = tick
	var fresh := tick - last > 6
	var kicked: bool = e.kick > 0.0 and fresh
	if kicked:
		o.vx += nx * e.kick
		o.vy += ny * e.kick
	_clamp_speed()
	if not fresh and vn < 3.0:
		return # Rolling or resting, not a new hit.
	if e.shape == "circle":
		o.hits += 1
	_emit({"type": "impact", "element": e.id, "element_type": e.type, "surface": e.surface,
		"x": o.x - nx * r, "y": o.y - ny * r, "nx": nx, "ny": ny,
		"speed": vn, "impulse": dvn * T.impulse_per_speed, "hits": o.hits, "kick": kicked})
	if e.shape == "circle":
		_count_pair(i)
		_score(i, e)

func _clamp_speed() -> void:
	var s := sqrt(ball.vx * ball.vx + ball.vy * ball.vy)
	if s > T.max_speed:
		ball.vx *= T.max_speed / s
		ball.vy *= T.max_speed / s

# --- Coins ------------------------------------------------------------------

func _score(i: int, e: Dictionary) -> void:
	if spent[i] == 1:
		return
	if e.times > 1.0:
		if ball.coins == 0:
			return # Nothing to double yet, so the peg waits.
		ball.coins *= int(e.times)
	else:
		ball.coins += int(e.coins)
	if not e.every_hit:
		spent[i] = 1
	_emit({"type": "score", "element": e.id, "element_type": e.type, "x": e.x, "y": e.y,
		"add": int(e.coins), "times": int(e.times), "coins": ball.coins})

func _check_end(y0: float, t: float) -> void:
	var o := ball
	var top: float = def.raw.bucket_y
	var bx := bucket_x + bucket_vx * t
	if o.y > y0 and o.y > top + 0.3 and o.y < top + def.raw.bucket_depth and absf(o.x - bx) < bucket_w * 0.5:
		_end("bucket")
	elif o.y >= def.raw.fire_y:
		_end("fire")

func _end(outcome: String) -> void:
	ball.outcome = outcome
	_emit({"type": outcome, "x": ball.x, "y": ball.y, "coins": ball.coins})

# --- Stuck balls ---------------------------------------------------------------

func _watch_stall() -> void:
	var o := ball
	if Det.dist(o.x, o.y, o.stall_x, o.stall_y) >= T.stall_move:
		o.stall_x = o.x
		o.stall_y = o.y
		o.stall_ticks = 0
		return
	o.stall_ticks += 1
	if o.stall_ticks >= int(T.stall_ticks):
		o.stall_ticks = 0
		var dir := 1.0 if o.x < def.width * 0.5 else -1.0
		o.vx += dir * T.stall_kick
		o.vy -= T.stall_kick * 0.5
		_emit({"type": "freed", "x": o.x, "y": o.y})

## Stops a ball from bouncing for ever between the same two pegs.
func _count_pair(i: int) -> void:
	var o := ball
	if i != o.pair_a and i != o.pair_b:
		o.pair_a = o.pair_b
		o.pair_b = i
		o.pair_count = 1
		o.pair_y = o.y
		return
	o.pair_count += 1
	if o.pair_count >= 6:
		if o.y - o.pair_y < 0.5:
			o.vx += (1.0 if o.x < def.width * 0.5 else -1.0) * T.stall_kick
			_emit({"type": "freed", "x": o.x, "y": o.y})
		o.pair_count = 1
		o.pair_y = o.y

# --- Results ------------------------------------------------------------------

func _emit(e: Dictionary) -> void:
	if quiet:
		return
	e.tick = tick
	events.append(e)

func result() -> Dictionary:
	assert(finished, "The drop is still running")
	return {"outcome": ball.outcome, "coins": ball.coins, "hits": ball.hits, "duration": float(tick) / TICKS, "hash": state_hash()}

## Hash of the ball's exact bits. Equal hashes mean an identical drop.
func state_hash() -> String:
	var a := PackedFloat64Array([float(tick), bucket_x, ball.x, ball.y, ball.vx, ball.vy, ball.spin, ball.angle, float(ball.coins)])
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(a.to_byte_array())
	return h.finish().hex_encode().left(16)
