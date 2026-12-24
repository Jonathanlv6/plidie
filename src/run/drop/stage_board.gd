class_name StageBoard
extends BoardAdapter
## The real board: joins the run rules to BoardStage.

## The cabinet with its frame, in D.
const VIEW: Rect2 = Rect2(-2, -2, 24, 34)
## Seconds the last moment of a drop stays on screen.
const LINGER: float = 1.1
## How fast held keys and sticks move each part of the aim, per second.
const AIM_SPEED: Dictionary = {"x": 7.0, "angle": 60.0, "speed": 14.0, "spin": 30.0}
const WHEEL_STEP: float = 0.5
## Seconds the launcher keeps humming after the power last changed.
const HUM: float = 0.3
## Off centre, so that the first drop doesn't bounce straight up and down on one peg.
const FIRST_AIM: Dictionary = {"x": 7.6, "angle": 15.0, "speed": 12.0, "spin": 0.0}
## How far the aim arrow reaches at the lowest and highest power, in D.
const REACH: Vector2 = Vector2(3.4, 10.0)
const GRAB: float = 1.3

var cfg: RulesConfig
var stage: BoardStage = BoardStage.new()

var _spec: DropSpec
var _active: bool = false
var _paused: bool = false
var _hum_left: float = 0.0
## What the held left button does: "aim", "move" or "".
var _drag: String = ""


func _init(config: RulesConfig) -> void:
	cfg = config
	linger_s = LINGER
	add_child(stage)
	set_aim(FIRST_AIM)
	stage.drop_updated.connect(func(live: Dictionary) -> void:
		if _active:
			live_changed.emit(live))
	stage.drop_finished.connect(_on_finished)
	resized.connect(_fit)


## A point of the board, given in D, in this control's own pixels.
func point(at: Vector2) -> Vector2:
	return stage.position + at * unit()


## Pixels per D.
func unit() -> float:
	return BoardStage.PX * stage.scale.x


## Length of the aim arrow for a power from 0 to 1.
static func reach(power: float) -> float:
	return lerpf(REACH.x, REACH.y, power)


func _fit() -> void:
	var px: float = BoardStage.PX
	var s: float = minf(size.x / (VIEW.size.x * px), size.y / (VIEW.size.y * px))
	stage.scale = Vector2.ONE * s
	stage.position = size * 0.5 - VIEW.get_center() * px * s


## Why the board cannot be used, or "".
static func problem() -> String:
	for file: String in ["boards/%s" % BOARD, "elements", "floors", "materials", "tuning"]:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
		if not data is Dictionary or (data as Dictionary).is_empty():
			return "data/%s.json is missing or damaged" % file
	return ""


# --- What the rules ask ------------------------------------------------------

func capabilities() -> Array[String]:
	return ALL_CAPABILITIES


## Every ordinary peg, and the open studs. The slots the floors fill with risk pegs are the
## cabinet's own and stay as they are.
func sockets() -> Dictionary:
	var out: Dictionary = {}
	var data: Dictionary = GameData.board(BOARD)
	for e: Dictionary in data["elements"]:
		if cfg.section("pegs").has(e["type"]) and not (data["risk_slots"] as Array).has(e["id"]):
			out[e["id"]] = e["type"]
	for e: Dictionary in data["studs"]:
		out[e["id"]] = ""
	return out


func config_for(spec: DropSpec) -> Dictionary:
	var floor_numbers: Dictionary = GameData.floors()[mini(spec.floor_index, GameData.floors().size() - 1)].duplicate()
	floor_numbers["fuse_s"] = spec.fuse_s
	floor_numbers["chute_width"] = spec.chute_width
	floor_numbers["nudges"] = spec.nudges
	var changes: Dictionary = {}
	var first: Dictionary = sockets()
	for id: String in spec.sockets:
		if first.has(id) and spec.sockets[id] != first[id]:
			changes[id] = spec.sockets[id]
	return {
		"board": BOARD, "seed": spec.seed, "floor": floor_numbers, "peg_changes": changes, "high_stakes": spec.high_stakes,
		"risk_bonus": spec.risk_bonus, "absorb_shatters": spec.absorb_shatters, "preview_bounces": spec.preview_bounces,
		"orb": {
			"id": spec.orb["id"], "material": spec.orb["material"], "finish": spec.orb["finish"],
			"pattern_seed": int(spec.orb["pattern_seed"]), "float": float(spec.orb["float"]),
		},
	}


func prepare(spec: DropSpec) -> void:
	_spec = spec
	_active = false
	stage.prepare(config_for(spec))


func request_launch() -> void:
	if stage.mode == BoardStage.Mode.AIMING and not _paused:
		launch_requested.emit(aim())


func start_drop(spec: DropSpec) -> void:
	if stage.mode != BoardStage.Mode.AIMING or _spec == null or _spec.drop_id != spec.drop_id or _spec.orb["id"] != spec.orb["id"]:
		prepare(spec)
	_spec = spec
	if not spec.launch.is_empty():
		set_aim(spec.launch)
	_active = true
	_set_hum(0.0)
	if not stage.launch():
		push_error("The board did not launch")


func nudge(direction: Vector2) -> void:
	if _active and not _paused:
		stage.nudge(BoardSim.Nudge.LEFT if direction.x < 0.0 else BoardSim.Nudge.RIGHT if direction.x > 0.0 else BoardSim.Nudge.UP)


func item_block(id: String) -> String:
	if id == "cryo" and stage.sim.fuse_extended >= roundi(float(GameData.tuning()["fuse_extension_max"]) * BoardSim.TICKS):
		return "the fuse can't be slowed any more in this drop"
	return ""


func use_consumable(id: String, numbers: Dictionary) -> void:
	if not _active:
		return
	match id:
		"cryo": stage.command("fuse", float(numbers["fuse_s"]))
		"overcharge": stage.command("nudges", int(numbers["nudges"]))
		"tether": stage.command("abort")


func set_paused(paused: bool) -> void:
	_paused = paused
	_set_hum(0.0)
	stage.paused = paused


func cancel_drop() -> void:
	_active = false
	stage.cancel()
	_set_hum(0.0)


func set_comfort(screen_shake: bool, reduced_motion: bool) -> void:
	stage.shake_scale = 1.0 if screen_shake and not reduced_motion else 0.0
	stage.slowmo_enabled = not reduced_motion


# --- Aiming ------------------------------------------------------------------

func aim() -> Dictionary:
	return stage.aim.duplicate()


func set_aim(to: Dictionary) -> void:
	var a: Dictionary = stage.aim.duplicate()
	var power: float = a["speed"]
	a.merge(to, true)
	stage.set_aim(a["x"], a["angle"], a["speed"], a["spin"])
	if stage.aim["speed"] != power and _can_aim():
		_set_hum(HUM)
	aim_changed.emit()


func aim_limits() -> Dictionary:
	var t: Dictionary = GameData.tuning()
	return {
		"x": [t["launch_x_min"], t["launch_x_max"]], "angle": [-t["launch_angle_max"], t["launch_angle_max"]],
		"speed": [t["launch_speed_min"], t["launch_speed_max"]], "spin": [-t["launch_spin_max"], t["launch_spin_max"]],
	}


## The launcher only sounds while its power is changing.
func _set_hum(seconds: float) -> void:
	_hum_left = seconds
	var limits: Array = aim_limits()["speed"]
	Sfx.charge(clampf(inverse_lerp(limits[0], limits[1], stage.aim["speed"]), 0.05, 1.0) if seconds > 0.0 else 0.0)


func _can_aim() -> bool:
	return stage.mode == BoardStage.Mode.AIMING and not _paused and is_visible_in_tree()


func _process(delta: float) -> void:
	if _hum_left > 0.0:
		_hum_left -= delta
		if _hum_left <= 0.0:
			_set_hum(0.0)
	if not _can_aim():
		return
	var fine: float = 0.2 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	var change: Dictionary = {}
	for key: String in AIM_SPEED:
		var push: float = Input.get_axis("aim_%s_down" % key, "aim_%s_up" % key)
		if push != 0.0:
			change[key] = float(stage.aim[key]) + push * float(AIM_SPEED[key]) * fine * delta
	if not change.is_empty():
		set_aim(change)


## Drag on the board to point the arrow there: further away is more power. Drag
## the launcher itself, or use the right button, to move it.
func _gui_input(event: InputEvent) -> void:
	if not _can_aim() or not event is InputEventMouse:
		return
	var at: Vector2 = (((event as InputEventMouse).position - stage.position) / stage.scale) / BoardStage.PX
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		set_aim({"speed": float(stage.aim["speed"]) + (WHEEL_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else -WHEEL_STEP)})
		accept_event()
	elif (event as InputEventMouse).button_mask & MOUSE_BUTTON_MASK_LEFT:
		var way: Vector2 = at - Vector2(stage.aim["x"], GameData.tuning()["launch_y"])
		if event is InputEventMouseButton:
			_drag = "move" if way.length() < GRAB else "aim"
		if _drag == "move":
			set_aim({"x": at.x})
		elif _drag == "aim":
			var limits: Array = aim_limits()["speed"]
			set_aim({
				"angle": rad_to_deg(atan2(way.x, maxf(way.y, 0.01))),
				"speed": lerpf(limits[0], limits[1], clampf(inverse_lerp(REACH.x, REACH.y, way.length()), 0.0, 1.0)),
			})
		accept_event()
	elif (event as InputEventMouse).button_mask & MOUSE_BUTTON_MASK_RIGHT:
		set_aim({"x": at.x})
		accept_event()


# --- What the board reports --------------------------------------------------

func _on_finished(result: Dictionary) -> void:
	if not _active:
		return
	_active = false
	drop_finished.emit(to_result(result, _spec.drop_id))


static func to_result(r: Dictionary, drop_id: int) -> DropResult:
	var out: DropResult = _numbers(r)
	out.drop_id = drop_id
	out.orb_id = r["orb_id"]
	out.duration = r["duration"]
	out.split = r["split"]
	for p: Dictionary in r["pieces"]:
		var piece: DropResult = _numbers(p)
		piece.orb_id = out.orb_id
		out.pieces.append(piece)
	return out


static func _numbers(r: Dictionary) -> DropResult:
	var out: DropResult = DropResult.new()
	out.outcome = r["outcome"]
	out.cause = r["cause"]
	out.share = r["share"]
	out.flat_ac = r["flat_ac"]
	out.add_mult = r["add_mult"]
	out.comp_mult = r["comp_mult"]
	out.chute_mult = r["chute_mult"]
	out.peg_hits = r["peg_hits"]
	out.risk_pegs_survived = r["risk_pegs_survived"]
	out.miss_distance_mm = r["miss_distance_mm"]
	return out
