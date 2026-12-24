extends Node2D
## A place to try the board alone, without the run rules.

const HELP := "Move: A D (hold Shift for fine)\nAim: mouse\nPower: wheel or W S\nSpin: Q E\nLaunch: click or Space\nNudge in flight: arrow keys\n\nMaterial: 1 2 3\nWear: 4\nFloor: F\nReplay: P (slow: O)\nNew drop: R"
const OUTCOMES := {"chute": "BANKED", "bypass": "SAVED BY THE BYPASS", "shattered": "SHATTERED", "incinerated": "BURNED", "aborted": "TIME LIMIT"}

var stage := BoardStage.new()
var info := Label.new()
var help := Label.new()
var banner := Label.new()
var x := 10.0
var speed := 14.0
var spin := 0.0
var material_id := "brass"
var wear := 0.05
var floor_i := 0
var drops := 0
var banked := 0

func _ready() -> void:
	stage.position = Vector2(640, 84)
	add_child(stage)
	for l: Label in [info, help, banner]:
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", Color("d9c9a3"))
		add_child(l)
	info.position = Vector2(80, 140)
	help.position = Vector2(1420, 140)
	help.text = HELP
	banner.position = Vector2(80, 620)
	banner.add_theme_font_size_override("font_size", 30)
	stage.drop_finished.connect(_on_finished)
	_new_drop()

func _new_drop() -> void:
	banner.text = ""
	var fl: Dictionary = GameData.floors()[floor_i]
	stage.prepare({"seed": randi() % 1000000, "floor": fl, "high_stakes": true,
		"orb": {"id": "lab", "material": material_id, "finish": "", "pattern_seed": randi() % 1000, "float": wear}})

func _on_finished(r: Dictionary) -> void:
	drops += 1
	if r.outcome in ["chute", "bypass"]:
		banked += 1
	banner.text = OUTCOMES[r.outcome]
	if r.outcome == "incinerated" and r.miss_distance_mm >= 0.0:
		banner.text += "\nMissed by %.1f mm" % r.miss_distance_mm
	if r.split:
		banner.text += "\nSplit into %d" % r.pieces.size()
	banner.text += "\n\nR for a new drop"

func _process(dt: float) -> void:
	var fine := 0.15 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	x = clampf(x + (int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A))) * dt * 8.0 * fine, 2.0, 18.0)
	speed = clampf(speed + (int(Input.is_key_pressed(KEY_W)) - int(Input.is_key_pressed(KEY_S))) * dt * 14.0 * fine, 5.0, 36.25)
	spin = clampf(spin + (int(Input.is_key_pressed(KEY_E)) - int(Input.is_key_pressed(KEY_Q))) * dt * 30.0 * fine, -36.0, 36.0)
	if stage.mode == BoardStage.Mode.AIMING:
		var to := stage.get_local_mouse_position() / BoardStage.PX - Vector2(x, 1.5)
		var angle := rad_to_deg(atan2(to.x, maxf(to.y, 0.01)))
		var a := stage.aim
		if a.x != x or absf(a.angle - angle) > 0.02 or a.speed != speed or a.spin != spin:
			stage.set_aim(x, angle, speed, spin)
	var live := stage.sim.live()
	var t := "%s, wear %.2f, floor %d\nPower %.1f   Spin %+.0f\n\nFuse %.1f s\nNudges %d\n" % [GameData.materials()[material_id].name, wear, floor_i + 1, speed, spin, live.fuse_left_s, live.nudges_left]
	for p: Dictionary in live.pieces:
		t += "\n+%d   x%.2f   x%.2f   hits %d" % [int(p.flat_ac), 1.0 + p.add_mult, p.comp_mult, p.peg_hits]
	t += "\n\nBanked %d of %d" % [banked, drops]
	info.text = t

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if not stage.launch() and stage.mode == BoardStage.Mode.DONE:
					_new_drop()
			MOUSE_BUTTON_WHEEL_UP: speed = minf(speed + 0.5, 36.25)
			MOUSE_BUTTON_WHEEL_DOWN: speed = maxf(speed - 0.5, 5.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE: stage.launch()
			KEY_LEFT: stage.nudge(BoardSim.Nudge.LEFT)
			KEY_RIGHT: stage.nudge(BoardSim.Nudge.RIGHT)
			KEY_UP: stage.nudge(BoardSim.Nudge.UP)
			KEY_R: _new_drop()
			KEY_1, KEY_2, KEY_3:
				material_id = ["brass", "steel", "glass"][e.keycode - KEY_1]
				_new_drop()
			KEY_4:
				wear = {0.05: 0.4, 0.4: 0.7, 0.7: 0.95}.get(wear, 0.05)
				_new_drop()
			KEY_F:
				floor_i = (floor_i + 1) % GameData.floors().size()
				_new_drop()
			KEY_P, KEY_O:
				if not stage.last_replay.is_empty() and stage.mode != BoardStage.Mode.RUNNING:
					banner.text = "REPLAY"
					stage.play_replay(stage.last_replay, 1.0 if e.keycode == KEY_P else 0.3)
