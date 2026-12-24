class_name BoardSim
extends RefCounted
## One drop on one board, from launch to its last orb finishing.
##
## Pure logic: no nodes, no wall clock, no global random calls. The same config
## and the same inputs give the same bits every time (see tests/run_tests.gd).
## 120 ticks a second, 4 sub-steps a tick, swept collisions.
##
## Use: sim = BoardSim.new(config); sim.launch(x, angle, speed, spin);
##      while not sim.finished: sim.step(); sim.nudge(BoardSim.Nudge.LEFT)
## Read sim.orbs, sim.events (this tick's events) and sim.result().

enum Nudge { LEFT, RIGHT, UP }
enum Fuse { STANDBY, ARMED, WARMING, CRITICAL, LOCKOUT, OVERDRIVE }

const PHYSICS_VERSION := 2   ## Raise this when a change alters any trajectory.
const TICKS := 120
const SUBSTEPS := 4
const DT := 1.0 / 120.0
const H := 1.0 / 480.0
const MAX_TICKS := 7200
const NONE := 2.0

var config := {}
var def: BoardDef
var T := {}
var floor_cfg := {}
var material := {}
var wear := 0.0              ## Surface float, 0 to 1.
var tick := 0
var clock0 := 0              ## Board clock at launch, so the chute keeps its place.
var orbs: Array[Orb] = []
var events: Array[Dictionary] = []
var inputs: Array[Dictionary] = []
var launch_params := {}
var finished := false
var quiet := false           ## True in previews and probes: skips building events.

var fuse_state := Fuse.STANDBY
var fuse_total := 0
var fuse_extended := 0
var armed_tick := -1
var lockout_tick := -1
var critical_tick := -1
var nudges_left := 2
var absorbs_left := 0
var nudge_ready := 0
var spent := PackedByteArray()
var tulip_open_until := -1
var tulip_used := {}
var rng: Pcg32

var chute_x := 0.0
var chute_vx := 0.0
var chute_w := 3.0
var chute_wv := 0.0
var kill_y := 28.4

var _pending: Array[Dictionary] = []
var _split_done := false
# Material and wear, worked out once.
var _m_drag := 1.0
var _m_rest := 1.0
var _m_magnus := 1.0
var _m_grip := 1.0
var _e_orb := 0.7
var _mu_orb := 0.2
var _j_crit := 12.0
var _j_cleave := 0.0
# Sweep results.
var _nx := 0.0
var _ny := 0.0

## config = {board, orb: {id, material, finish, pattern_seed, float},
##   floor: {fuse_s, chute_width, chute_speed, collapse_stage, risk_pegs, nudges},
##   peg_changes: {element_id: type}, risk_bonus, absorb_shatters, seed, clock}.
## Everything has a default. A copy passes `built`, because building a board is slow.
func _init(cfg := {}, built: BoardDef = null) -> void:
	if cfg.is_empty() and Engine.is_editor_hint():
		return
	config = normalise(cfg)
	T = GameData.tuning()
	floor_cfg = config.floor
	def = built if built != null else BoardDef.build(config.board, config.peg_changes, int(floor_cfg.risk_pegs))
	material = GameData.materials()[config.orb.material]
	wear = config.orb.float
	clock0 = int(config.clock)
	rng = Pcg32.new(int(config.seed), 3)
	nudges_left = int(floor_cfg.nudges)
	absorbs_left = int(config.absorb_shatters)
	fuse_total = int(roundf(floor_cfg.fuse_s * TICKS))
	spent.resize(def.elements.size())
	_m_drag = 0.82 if wear < 0.001 else 0.85 + 0.35 * wear
	_m_rest = 1.06 - 0.16 * wear
	_m_magnus = 1.15 - 0.30 * wear
	_m_grip = 0.88 + 0.34 * wear
	_e_orb = material.restitution
	_mu_orb = material.friction
	_j_crit = material.toughness
	_j_cleave = _j_crit * (1.35 - 0.65 * wear)
	_update_machine()

static func normalise(cfg: Dictionary) -> Dictionary:
	var out := {"board": "brass_assay_frame", "seed": 1, "clock": 0, "peg_changes": {}, "risk_bonus": 0.0, "absorb_shatters": 0}
	out.merge(cfg.duplicate(true), true)
	var orb := {"id": "orb", "material": "brass", "finish": "", "pattern_seed": 0, "float": 0.25}
	orb.merge(cfg.get("orb", {}), true)
	out.seed = int(out.seed) & 0xFFFFFFFFFFFF # A replay on disk keeps 53 bits of a number.
	orb.float = Det.q(clampf(orb.float, 0.0, 1.0))
	out.orb = orb
	var fl: Dictionary = GameData.floors()[0].duplicate()
	fl.nudges = GameData.tuning().nudges
	fl.merge(cfg.get("floor", {}), true)
	out.floor = fl
	return out

## Where the chute is at a board clock tick. The view uses this while aiming.
static func chute_x_at(board: Dictionary, floor_data: Dictionary, clock: float) -> float:
	var c: Dictionary = board.chute
	var travel: float = minf(floor_data.chute_travel, c.travel)
	return c.x + travel * Det.dsin(clock * DT * floor_data.chute_speed / travel)

## Chance that this orb shatters on a risk peg, so the screen can show it.
func risk_chance(base := 0.15) -> float:
	return clampf(base * (T.risk_reference_toughness / _j_crit) * (T.risk_float_base + T.risk_float_slope * wear), T.risk_min, T.risk_max)

## Launch values are rounded to fixed steps, so a replay stores them exactly.
func launch(x: float, angle_deg: float, speed: float, spin := 0.0) -> void:
	assert(orbs.is_empty(), "Already launched")
	var p := {
		"x": Det.q(roundf(clampf(x, T.launch_x_min, T.launch_x_max) * 1000.0) / 1000.0),
		"angle": Det.q(roundf(clampf(angle_deg, -T.launch_angle_max, T.launch_angle_max) * 100.0) / 100.0),
		"speed": Det.q(roundf(clampf(speed, T.launch_speed_min, T.launch_speed_max) * 100.0) / 100.0),
		"spin": Det.q(roundf(clampf(spin, -T.launch_spin_max, T.launch_spin_max) * 100.0) / 100.0),
	}
	launch_params = p
	var o := Orb.new()
	# No launcher is perfect. Without this, an orb dropped dead centre on a peg
	# bounces straight up and down for ever. It comes from the drop's seed, so
	# previews and replays have the same wobble. Both parts lean the same way,
	# so they never cancel out.
	var wobble_rng := Pcg32.new(int(config.seed), 4)
	var lean := 1.0 if wobble_rng.next_float() < 0.5 else -1.0
	o.x = clampf(p.x + lean * T.launch_wobble_x * (0.5 + 0.5 * wobble_rng.next_float()), T.launch_x_min, T.launch_x_max)
	o.y = T.launch_y
	var a: float = (p.angle + lean * T.launch_wobble_angle * (0.5 + 0.5 * wobble_rng.next_float())) * PI / 180.0
	o.vx = p.speed * Det.dsin(a)
	o.vy = p.speed * Det.dcos(a)
	o.spin = p.spin
	o.r = T.orb_radius
	o.mass = material.mass
	o.stall_x = o.x
	o.stall_y = o.y
	orbs.append(o)
	_emit({"type": "launch", "orb": 0, "x": o.x, "y": o.y, "speed": p.speed})

## Queues a nudge for the start of the next tick. False if none can be used now.
func nudge(dir: Nudge) -> bool:
	if finished or orbs.is_empty() or nudges_left <= 0 or tick < nudge_ready:
		return false
	nudges_left -= 1
	nudge_ready = tick + int(T.nudge_cooldown_ticks)
	_queue({"tick": tick, "do": "nudge", "value": int(dir)})
	return true

## Item effects during a drop. They are stored in the replay like nudges:
## "fuse" (seconds to add), "nudges" (how many to add), "abort" (pull every orb out).
func command(kind: String, value := 0.0) -> bool:
	if finished or orbs.is_empty() or kind not in ["fuse", "nudges", "abort"]:
		return false
	_queue({"tick": tick, "do": kind, "value": value})
	return true

func _queue(c: Dictionary) -> void:
	_pending.append(c)
	inputs.append(c)

func _run_command(c: Dictionary) -> void:
	match c.do:
		"nudge": _apply_nudge(int(c.value))
		"nudges":
			nudges_left += int(c.value)
			_emit({"type": "nudges_added", "count": int(c.value)})
		"fuse": _emit({"type": "fuse_extended", "seconds": float(_extend_fuse(c.value)) / TICKS})
		"abort":
			for o in orbs:
				if o.outcome == "":
					_emit({"type": "aborted", "orb": o.sim_id, "x": o.x, "y": o.y})
					_end(o, "aborted", "pulled out")

## Adds fuse time, up to the limit for one drop. Returns the ticks added.
func _extend_fuse(seconds: float) -> int:
	var add: int = mini(int(roundf(seconds * TICKS)), int(roundf(T.fuse_extension_max * TICKS)) - fuse_extended)
	fuse_extended += add
	return add

func fuse_left_s() -> float:
	if armed_tick < 0:
		return float(fuse_total) / TICKS
	return maxf(0.0, float(armed_tick + fuse_total + fuse_extended - tick) / TICKS)

func step() -> void:
	if finished or orbs.is_empty():
		return
	events = []
	for c in _pending:
		_run_command(c)
	_pending = []
	_update_machine()
	for s in SUBSTEPS:
		var frac := s * H
		for i in orbs.size(): # Pieces made this sub-step wait for the next one.
			var o := orbs[i]
			if o.outcome == "" and o.held_until < 0:
				_move(o, frac)
		_orb_pairs()
	tick += 1
	var alive := 0
	for o in orbs:
		if o.outcome != "":
			continue
		if o.held_until >= 0 and tick >= o.held_until:
			_release(o)
		if o.held_until < 0:
			_watch_stall(o)
		alive += 1
	if alive == 0:
		_finish()
	elif tick >= MAX_TICKS:
		for o in orbs:
			if o.outcome == "":
				_end(o, "aborted", "time limit")
		_finish()

## A full copy, for previews and the slow-motion probe.
func fork() -> BoardSim:
	var c := BoardSim.new(config, def)
	c.tick = tick
	for o in orbs:
		c.orbs.append(o.copy())
	c.quiet = true
	c.fuse_state = fuse_state; c.fuse_extended = fuse_extended
	c.armed_tick = armed_tick; c.lockout_tick = lockout_tick; c.critical_tick = critical_tick
	c.absorbs_left = absorbs_left; c.nudges_left = nudges_left; c.nudge_ready = nudge_ready
	c.spent = spent.duplicate(); c.tulip_open_until = tulip_open_until; c.tulip_used = tulip_used.duplicate()
	c.rng = rng.copy(); c._pending = _pending.duplicate(); c.finished = finished
	c.launch_params = launch_params; c.inputs = inputs.duplicate(true)
	c._update_machine()
	return c

# --- Machine: fuse, chute, furnace -----------------------------------------

func _update_machine() -> void:
	if armed_tick < 0 and tick >= int(T.arm_ticks):
		_arm()
	var total := fuse_total + fuse_extended
	var st := Fuse.STANDBY
	if armed_tick >= 0:
		var e := tick - armed_tick
		st = Fuse.ARMED
		if e >= total + int(T.overdrive_after_ticks):
			st = Fuse.OVERDRIVE
		elif e >= total:
			st = Fuse.LOCKOUT
		elif e >= int(T.critical_at * total):
			st = Fuse.CRITICAL
		elif e >= int(T.warming_at * total):
			st = Fuse.WARMING
	if st != fuse_state:
		var rising := st > fuse_state # An added fuse can step it back.
		fuse_state = st
		if st == Fuse.CRITICAL and rising:
			critical_tick = tick
		elif st == Fuse.LOCKOUT:
			lockout_tick = tick
		_emit({"type": "fuse", "state": int(st)})
	var clock := clock0 + tick
	chute_x = chute_x_at(def.raw, floor_cfg, clock)
	chute_vx = (chute_x_at(def.raw, floor_cfg, clock + 1) - chute_x) * TICKS
	var w0 := _width_at(tick)
	chute_w = w0
	chute_wv = (_width_at(tick + 1) - w0) * TICKS
	var rise := 0.0
	if critical_tick >= 0 and fuse_state >= Fuse.CRITICAL:
		rise = T.critical_rise * clampf(float(tick - critical_tick) / 60.0, 0.0, 1.0)
	if fuse_state == Fuse.OVERDRIVE:
		rise += T.overdrive_speed * float(tick - armed_tick - total - int(T.overdrive_after_ticks)) * DT
	kill_y = def.raw.furnace.y - rise

func _width_at(t: int) -> float:
	var k := 0.0
	if critical_tick >= 0 and fuse_state >= Fuse.CRITICAL:
		k = clampf(float(t - critical_tick) / 60.0, 0.0, 1.0)
	return floor_cfg.chute_width * (1.0 - (1.0 - T.critical_chute_scale) * k)

func _arm() -> void:
	if armed_tick < 0:
		armed_tick = tick

func shutter_closed() -> bool:
	return fuse_state >= Fuse.LOCKOUT

func bypass_open() -> bool:
	return fuse_state >= Fuse.LOCKOUT and tick - lockout_tick < int(T.bypass_ticks)

func tulips_open() -> bool:
	return tick < tulip_open_until

# --- Motion -----------------------------------------------------------------

func _move(o: Orb, frac: float) -> void:
	# Forces. Lengths are in D, so drag needs the metres-per-D factor.
	var sp := sqrt(o.vx * o.vx + o.vy * o.vy)
	var size := (o.r / 0.5) * (o.r / 0.5)
	var drag: float = 0.5 * T.drag * _m_drag * T.metres_per_d * sp / o.mass
	var lift: float = T.magnus * size * _m_magnus * o.spin / o.mass
	var fx := -drag * o.vx - lift * o.vy
	var fy: float = T.gravity - drag * o.vy + lift * o.vx
	o.vx += fx * H
	o.vy += fy * H
	o.spin *= 1.0 - T.spin_damping * H
	_clamp_speed(o)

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
		var sx := 0.0
		# Walls and ceiling.
		if dx < 0.0 and o.x + dx < o.r:
			var t := maxf(0.0, (o.r - o.x) / dx)
			if t < best:
				best = t; bn_x = 1.0; bn_y = 0.0; bi = def.wall_index
		elif dx > 0.0 and o.x + dx > def.width - o.r:
			var t := maxf(0.0, (def.width - o.r - o.x) / dx)
			if t < best:
				best = t; bn_x = -1.0; bn_y = 0.0; bi = def.wall_index
		if dy < 0.0 and o.y + dy < o.r:
			var t := maxf(0.0, (o.r - o.y) / dy)
			if t < best:
				best = t; bn_x = 0.0; bn_y = 1.0; bi = def.wall_index
		# Fixed colliders near this cell.
		for c in def.near(o.x, o.y):
			var t := _sweep(o.x, o.y, dx, dy, def.ax[c], def.ay[c], def.bx[c], def.by[c], def.cr[c] + o.r)
			if t < best:
				best = t; bn_x = _nx; bn_y = _ny; bi = def.owner[c]
		# The moving chute, seen from its own frame.
		var cy: float = def.raw.chute.y
		if o.y > cy - 2.5 and o.y < cy + 3.5:
			var lr: float = def.raw.chute.lip_r
			var cx := chute_x + chute_vx * t0
			var hw := (chute_w + chute_wv * t0) * 0.5
			var bot: float = cy + def.raw.chute.depth
			var lv := chute_vx - chute_wv * 0.5
			var rv := chute_vx + chute_wv * 0.5
			var lx := cx - hw - lr
			var rx := cx + hw + lr
			var t := _sweep(o.x, o.y, dx - lv * rem, dy, lx, cy, lx, bot, lr + o.r)
			if t < best:
				best = t; bn_x = _nx; bn_y = _ny; bi = def.lip_index; sx = lv
			t = _sweep(o.x, o.y, dx - rv * rem, dy, rx, cy, rx, bot, lr + o.r)
			if t < best:
				best = t; bn_x = _nx; bn_y = _ny; bi = def.lip_index; sx = rv
			if shutter_closed():
				t = _sweep(o.x, o.y, dx - chute_vx * rem, dy, lx, cy, cx, cy - 0.6, 0.1 + o.r)
				if t < best:
					best = t; bn_x = _nx; bn_y = _ny; bi = def.shutter_index; sx = chute_vx
				t = _sweep(o.x, o.y, dx - chute_vx * rem, dy, cx, cy - 0.6, rx, cy, 0.1 + o.r)
				if t < best:
					best = t; bn_x = _nx; bn_y = _ny; bi = def.shutter_index; sx = chute_vx
		if bi < 0:
			o.x += dx
			o.y += dy
			break
		o.x += dx * best
		o.y += dy * best
		_bounce(o, bi, bn_x, bn_y, sx)
		if o.outcome != "":
			return
		t0 += rem * best
		rem *= 1.0 - best
	# Nothing below should ever trigger; it stops a bad board from losing an orb.
	o.x = clampf(o.x, o.r, def.width - o.r)
	o.y = maxf(o.y, o.r)
	o.angle += o.spin * H
	_sensors(o, y_before, frac + H)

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

func _bounce(o: Orb, i: int, nx: float, ny: float, surface_vx: float) -> void:
	var e: Dictionary = def.elements[i]
	var rvx := o.vx - surface_vx
	var vn := -(rvx * nx + o.vy * ny)
	if vn <= 0.0:
		return
	var rest := clampf(sqrt(_e_orb * e.restitution) * _m_rest, T.restitution_min, T.restitution_max)
	if vn < T.settle_speed:
		rest *= vn / T.settle_speed
	var mu := sqrt(_mu_orb * e.friction) * _m_grip
	var dvn := (1.0 + rest) * vn
	# Friction: a solid ball needs 2/7 of the slip to start rolling.
	var tx := -ny
	var ty := nx
	var slip := rvx * tx + o.vy * ty - o.spin * o.r
	var dvt := clampf(-slip * 2.0 / 7.0, -mu * dvn, mu * dvn)
	o.vx += nx * dvn + tx * dvt
	o.vy += ny * dvn + ty * dvt
	o.spin = clampf(o.spin - dvt * 2.5 / o.r, -T.max_spin, T.max_spin)
	var last: int = o.contacts.get(i, -1000)
	o.contacts[i] = tick
	var fresh := tick - last > 6
	var kicked := false
	if e.kick > 0.0 and fresh:
		var k: float = e.kick / o.mass / T.metres_per_d
		o.vx += nx * k
		o.vy += ny * k
		kicked = true
	_clamp_speed(o)
	if not fresh and vn < 4.0:
		return # Rolling or resting, not a new hit.
	var impulse: float = o.mass * dvn * T.metres_per_d
	if i != def.wall_index:
		o.last_element = e.id
	if e.shape == "circle":
		_arm()
		o.peg_hits += 1
	_emit({"type": "impact", "orb": o.sim_id, "element": e.id, "element_type": e.type, "surface": e.surface,
		"material": config.orb.material, "x": o.x - nx * o.r, "y": o.y - ny * o.r, "nx": nx, "ny": ny,
		"speed": vn, "impulse": impulse, "hits": o.peg_hits, "kick": kicked})
	if e.shape == "circle":
		_count_pair(o, i)
		_peg_effect(o, i, e)
		if o.outcome == "" and wear >= T.cleave_float and impulse > _j_cleave:
			_cleave(o, nx, ny)

func _clamp_speed(o: Orb) -> void:
	var s := sqrt(o.vx * o.vx + o.vy * o.vy)
	if s > T.max_speed:
		o.vx *= T.max_speed / s
		o.vy *= T.max_speed / s

# --- Peg effects ------------------------------------------------------------

func _peg_effect(o: Orb, i: int, e: Dictionary) -> void:
	if e.type == "tulip" or spent[i] == 1:
		return
	if e.one_hit:
		spent[i] = 1
	if e.risk > 0.0:
		if rng.next_float() < risk_chance(e.risk):
			if absorbs_left > 0:
				absorbs_left -= 1
				_emit({"type": "shatter_absorbed", "orb": o.sim_id, "element": e.id, "x": o.x, "y": o.y})
			elif wear >= T.cleave_float and o.gen < int(T.max_generation) and rng.next_float() < T.cleave_save_chance:
				o.share *= 0.525
				_emit({"type": "crack", "orb": o.sim_id, "element": e.id, "x": o.x, "y": o.y})
				_split_done = true
			else:
				_emit({"type": "shatter", "orb": o.sim_id, "element": e.id, "x": o.x, "y": o.y})
				_end(o, "shattered", "risk peg")
				return
		else:
			o.risk_survived += 1
			_emit({"type": "risk_survived", "orb": o.sim_id, "element": e.id, "x": o.x, "y": o.y})
	_award(o, e)

func _award(o: Orb, e: Dictionary) -> void:
	if e.flat_ac == 0.0 and e.add_mult == 0.0 and e.comp_mult == 1.0:
		return
	var comp: float = e.comp_mult + (config.risk_bonus if e.risk > 0.0 else 0.0)
	o.flat_ac += e.flat_ac
	o.add_mult += e.add_mult
	o.comp_mult *= comp
	_emit({"type": "score", "orb": o.sim_id, "element": e.id, "element_type": e.type, "x": e.x, "y": e.y,
		"flat_ac": e.flat_ac, "add_mult": e.add_mult, "comp_mult": comp})

func _cleave(o: Orb, nx: float, ny: float) -> void:
	if o.gen >= int(T.max_generation) or o.ignore_until > tick:
		return
	var k := 2
	if wear >= 0.99:
		k = 4
	elif wear >= 0.85:
		k = 3
	var live := 0
	for p in orbs:
		if p.outcome == "":
			live += 1
	if live - 1 + k > int(T.max_pieces) or live - 1 + k > int(T.max_orbs):
		return
	_split_done = true
	var share := o.share * (1.0 + minf(0.15, 0.05 * (k - 1))) / k
	_emit({"type": "cleave", "orb": o.sim_id, "pieces": k, "x": o.x, "y": o.y})
	for j in k:
		var c := o.copy()
		c.sim_id = orbs.size()
		c.parent = o.sim_id
		c.gen = o.gen + 1
		c.share = share
		c.mass = o.mass / k
		c.r = T.sub_orb_radius
		var side: float = -1.0 + 2.0 * j / (k - 1)
		c.vx += -ny * side * T.cleave_speed
		c.vy += nx * side * T.cleave_speed
		c.ignore_until = tick + int(T.cleave_ignore_ticks)
		c.stall_ticks = 0
		orbs.append(c)
	_end(o, "split", "cleave")

func _sensors(o: Orb, y0: float, t: float) -> void:
	if o.outcome != "":
		return
	var down := o.y > y0
	if down:
		for i in def.chuckers:
			var e: Dictionary = def.elements[i]
			if y0 < e.y and o.y >= e.y and absf(o.x - e.x) < e.half_width and spent[i] == 0:
				spent[i] = 1
				var tu: Dictionary = GameData.elements().tulip
				tulip_open_until = tick + int(tu.open_ticks)
				_arm()
				_emit({"type": "chucker", "orb": o.sim_id, "element": e.id, "x": e.x, "y": e.y})
		if tulips_open():
			for i in def.tulips:
				var e: Dictionary = def.elements[i]
				var my: float = e.y - e.r - 0.2
				if y0 < my and o.y >= my and absf(o.x - e.x) < e.open_width * 0.5 and not tulip_used.has(i):
					tulip_used[i] = true
					o.held_until = tick + int(e.hold_ticks)
					o.held_by = i
					o.x = e.x
					o.y = my
					o.vx = 0.0; o.vy = 0.0; o.spin = 0.0
					_emit({"type": "tulip_catch", "orb": o.sim_id, "element": e.id, "x": e.x, "y": e.y})
					_award(o, e)
					return
	var c: Dictionary = def.raw.chute
	var cx := chute_x + chute_vx * t
	var half := chute_w * 0.5
	if down and y0 < c.y and o.y >= c.y:
		o.miss_mm = maxf(0.0, (absf(o.x - cx) - half) * T.mm_per_d)
	if not shutter_closed() and o.y > c.y + 0.35 and o.y < c.y + c.depth and absf(o.x - cx) < half:
		var bull: bool = absf(o.x - cx) <= c.bullseye_half
		o.chute_mult = c.bullseye_mult if bull else c.chute_mult
		_emit({"type": "chute", "orb": o.sim_id, "bullseye": bull, "x": o.x, "y": o.y})
		_end(o, "chute", "bullseye" if bull else "chute")
		return
	var b: Dictionary = def.raw.bypass
	if bypass_open() and o.y > b.y1 and o.y < b.y2:
		var gap := def.width - o.x - o.r if b.side > 0 else o.x - o.r
		if gap < 0.05:
			o.chute_mult = b.mult
			_emit({"type": "bypass", "orb": o.sim_id, "x": o.x, "y": o.y})
			_end(o, "bypass", "bypass slot")
			return
	if o.y >= kill_y:
		_emit({"type": "furnace", "orb": o.sim_id, "x": o.x, "y": o.y, "miss_mm": o.miss_mm})
		_end(o, "incinerated", "furnace")

func _release(o: Orb) -> void:
	var e: Dictionary = def.elements[o.held_by]
	var dir := 1.0 if e.x < def.width * 0.5 else -1.0
	o.held_until = -1
	o.held_by = -1
	o.x = e.x + dir * 0.2
	o.y = e.y + e.r + o.r + 0.1
	o.vx = dir * e.eject_x
	o.vy = e.eject_y
	_emit({"type": "tulip_eject", "orb": o.sim_id, "element": e.id, "x": o.x, "y": o.y})

func _orb_pairs() -> void:
	var n := orbs.size()
	for i in n:
		var a := orbs[i]
		if a.outcome != "" or a.held_until >= 0:
			continue
		for j in range(i + 1, n):
			var b := orbs[j]
			if b.outcome != "" or b.held_until >= 0 or maxi(a.ignore_until, b.ignore_until) > tick:
				continue
			var dx := b.x - a.x
			var dy := b.y - a.y
			var rr := a.r + b.r
			var d2 := dx * dx + dy * dy
			if d2 >= rr * rr or d2 < 0.000001:
				continue
			var d := sqrt(d2)
			var nx := dx / d
			var ny := dy / d
			var total := a.mass + b.mass
			var push := rr - d
			a.x -= nx * push * b.mass / total; a.y -= ny * push * b.mass / total
			b.x += nx * push * a.mass / total; b.y += ny * push * a.mass / total
			var vn := (a.vx - b.vx) * nx + (a.vy - b.vy) * ny
			if vn > 0.0:
				var j_n := (1.0 + _e_orb * _m_rest * 0.9) * vn * a.mass * b.mass / total
				a.vx -= j_n / a.mass * nx; a.vy -= j_n / a.mass * ny
				b.vx += j_n / b.mass * nx; b.vy += j_n / b.mass * ny
				if vn > 2.0:
					_emit({"type": "orb_hit", "orb": a.sim_id, "other": b.sim_id, "x": a.x + nx * a.r, "y": a.y + ny * a.r, "speed": vn, "material": config.orb.material})

# --- Player help and stall guards --------------------------------------------

func _kick(o: Orb, ix: float, iy: float, max_dv := 1000.0) -> void:
	var dvx: float = ix / o.mass / T.metres_per_d
	var dvy: float = iy / o.mass / T.metres_per_d
	o.vx += clampf(dvx, -max_dv, max_dv)
	o.vy += clampf(dvy, -max_dv, max_dv)
	_clamp_speed(o)

func _apply_nudge(dir: int) -> void:
	for o in orbs:
		if o.outcome != "" or o.held_until >= 0:
			continue
		match dir:
			Nudge.LEFT: _kick(o, -T.nudge_side, 0.0, T.nudge_max_dv)
			Nudge.RIGHT: _kick(o, T.nudge_side, 0.0, T.nudge_max_dv)
			Nudge.UP: _kick(o, 0.0, -T.nudge_up, T.nudge_max_dv)
	_emit({"type": "nudge", "dir": dir})

func _watch_stall(o: Orb) -> void:
	var s := sqrt(o.vx * o.vx + o.vy * o.vy)
	if s >= T.stall_speed and o.stall_ticks < int(T.stall_ticks_1) or Det.dist(o.x, o.y, o.stall_x, o.stall_y) >= T.stall_move:
		o.stall_x = o.x
		o.stall_y = o.y
		o.stall_ticks = 0
		return
	o.stall_ticks += 1
	if o.stall_ticks == int(T.stall_ticks_1):
		var dir := 1.0 if (tick + int(config.orb.pattern_seed)) % 2 else -1.0
		var best := 1000.0
		for c in def.near(o.x, o.y):
			var d := Det.seg_dist(o.x, o.y, def.ax[c], def.ay[c], def.bx[c], def.by[c]) - def.cr[c]
			if d < best:
				best = d
				var off := o.x - (def.ax[c] + def.bx[c]) * 0.5
				if absf(off) > 0.001:
					dir = 1.0 if off > 0.0 else -1.0
		_kick(o, dir * T.stall_puff, 0.0)
		_emit({"type": "stall_puff", "orb": o.sim_id, "x": o.x, "y": o.y})
	elif o.stall_ticks >= int(T.stall_ticks_2):
		var dir := 1.0 if o.x < def.width * 0.5 else -1.0
		_kick(o, dir * T.stall_flush * 0.8660254, T.stall_flush * 0.5)
		o.stall_ticks = 0
		_emit({"type": "stall_flush", "orb": o.sim_id, "x": o.x, "y": o.y})

## Stops an orb from bouncing for ever between the same two pegs.
func _count_pair(o: Orb, i: int) -> void:
	if i != o.pair_a and i != o.pair_b:
		o.pair_a = o.pair_b
		o.pair_b = i
		o.pair_count = 1
		o.pair_tick = tick
		o.pair_y = o.y
		return
	o.pair_count += 1
	if o.pair_count >= 6:
		if tick - o.pair_tick <= 216 and o.y - o.pair_y < 0.5:
			o.vx *= 0.5
			_kick(o, 0.0, 1.5)
			_emit({"type": "overload_vent", "orb": o.sim_id, "x": o.x, "y": o.y})
		o.pair_count = 1
		o.pair_tick = tick
		o.pair_y = o.y

# --- Results ----------------------------------------------------------------

func _end(o: Orb, outcome: String, cause: String) -> void:
	o.outcome = outcome
	o.cause = cause
	o.end_tick = tick

func _finish() -> void:
	finished = true
	_emit({"type": "finished"})

func _emit(e: Dictionary) -> void:
	if quiet:
		return
	e.tick = tick
	events.append(e)

func _piece(o: Orb) -> Dictionary:
	return {"orb": o.sim_id, "outcome": o.outcome, "share": o.share, "flat_ac": o.flat_ac, "add_mult": o.add_mult,
		"comp_mult": o.comp_mult, "chute_mult": o.chute_mult, "peg_hits": o.peg_hits, "risk_pegs_survived": o.risk_survived, "miss_distance_mm": o.miss_mm,
		"cause": o.cause, "last_element": o.last_element, "duration": float(o.end_tick) / TICKS}

## Live totals for the display. Safe to call every frame.
func live() -> Dictionary:
	var pieces := []
	for o in orbs:
		if o.outcome != "split":
			pieces.append(_piece(o))
	return {"pieces": pieces, "fuse_left_s": fuse_left_s(), "fuse_state": int(fuse_state), "nudges_left": nudges_left,
		"nudge_wait_s": maxf(0.0, float(nudge_ready - tick) / TICKS), "tulips_open_s": maxf(0.0, float(tulip_open_until - tick) / TICKS)}

## The whole drop. The rules work out the payout; the board never does.
## If "pieces" is not empty, pay each piece by its own numbers times its share.
func result() -> Dictionary:
	assert(finished, "The drop is still running")
	var pieces := []
	var best: Orb = null
	var rank := ["aborted", "incinerated", "shattered", "bypass", "chute"]
	for o in orbs:
		if o.outcome == "split":
			continue
		pieces.append(_piece(o))
		if best == null or rank.find(o.outcome) > rank.find(best.outcome):
			best = o
	var r := _piece(best)
	r.erase("orb")
	r.orb_id = config.orb.id
	r.split = _split_done
	r.orb_intact = not _split_done and best.outcome in ["chute", "bypass", "aborted"]
	r.pieces = pieces if _split_done else []
	r.duration = float(tick) / TICKS
	r.state_hash = state_hash()
	return r

## Hash of the exact bits of every orb. Equal hashes mean an identical drop.
func state_hash() -> String:
	var a := PackedFloat64Array([float(tick), chute_x, kill_y])
	for o in orbs:
		a.append_array(PackedFloat64Array([o.x, o.y, o.vx, o.vy, o.spin, o.angle, o.flat_ac, o.add_mult, o.comp_mult, o.share]))
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(a.to_byte_array())
	return h.finish().hex_encode().left(16)
