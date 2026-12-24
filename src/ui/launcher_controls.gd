class_name LauncherControls
extends Control
## The launcher's controls, drawn on the launcher itself: arrows to move it, an
## aim arrow to drag, a power gauge and a spin dial. Lies over the board while
## the player aims. The board does the aiming; this shows it and passes it on.

const ARROW: float = 54.0
const PANEL: Vector2 = Vector2(192, 144)
const PULSE: float = 1.1

var app: App
var board: StageBoard

var _left: Button
var _right: Button
var _move: Label
var _aim: Label
var _panel: PanelContainer
var _power_keys: Label
var _spin_keys: Label
var _gauge: Control
var _dial: Control
var _on_right: bool = true
var _time: float = 0.0


static func make(owner_app: App) -> LauncherControls:
	var c: LauncherControls = LauncherControls.new()
	c.app = owner_app
	c.board = owner_app.board as StageBoard
	c.name = "LauncherControls"
	c.theme = UiKit.theme()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c._left = c._arrow("move_left", -1.0)
	c._right = c._arrow("move_right", 1.0)
	c._move = c._chip()
	c._aim = c._chip()
	c._build_panel()
	return c


func _arrow(id: String, way: float) -> Button:
	var b: Button = Button.new()
	b.name = id
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2.ONE * ARROW
	b.add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.VAULT, 0.88), UiKit.GOLD, 3, 0, 27))
	b.add_theme_stylebox_override("hover", UiKit.box(Color("3a2f1a"), UiKit.GOLD, 4, 0, 27))
	b.add_theme_stylebox_override("pressed", UiKit.box(UiKit.BRASS, UiKit.IVORY, 4, 0, 27))
	b.draw.connect(func() -> void:
		var m: Vector2 = b.size * 0.5
		b.draw_colored_polygon([m + Vector2(way * 12, 0), m + Vector2(way * -7, -12), m + Vector2(way * -7, 12)], UiKit.IVORY))
	add_child(b)
	return b


func _chip() -> Label:
	var l: Label = UiKit.label("", 22)
	l.add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.VAULT, 0.88), Color.TRANSPARENT, 0, 6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.VAULT, 0.88), UiKit.BRASS_DIM, 2, 9))
	_panel.custom_minimum_size = PANEL
	add_child(_panel)
	var v: VBoxContainer = UiKit.column(4)
	_panel.add_child(v)
	var top: HBoxContainer = UiKit.row(6)
	v.add_child(top)
	top.add_child(UiKit.label("Power", 22))
	top.add_child(UiKit.spacer())
	_power_keys = UiKit.label("", 21, UiKit.MUTED)
	top.add_child(_power_keys)
	_gauge = Control.new()
	_gauge.name = "power_gauge"
	_gauge.custom_minimum_size.y = 28
	_gauge.draw.connect(_draw_gauge)
	_gauge.gui_input.connect(_on_gauge_input)
	v.add_child(_gauge)
	var low: HBoxContainer = UiKit.row(6)
	v.add_child(low)
	var words: VBoxContainer = UiKit.column(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	low.add_child(words)
	_spin_keys = UiKit.label("", 22)
	words.add_child(_spin_keys)
	words.add_child(UiKit.label("optional", 21, UiKit.MUTED))
	_dial = Control.new()
	_dial.name = "spin_dial"
	_dial.custom_minimum_size = Vector2(56, 56)
	_dial.draw.connect(_draw_dial)
	_dial.gui_input.connect(_on_dial_input)
	low.add_child(_dial)


func _ready() -> void:
	app.device_changed.connect(_show_keys)
	_show_keys()
	_place()


func _show_keys() -> void:
	_move.text = "Move  " + Controls.keys("move", app.using_pad)
	_aim.text = "Aim  " + Controls.keys("aim", app.using_pad)
	_power_keys.text = Controls.keys("power", app.using_pad)
	_spin_keys.text = "Spin  " + Controls.keys("spin", app.using_pad)
	for l: Label in [_move, _aim]:
		l.reset_size()


## 0 to 1 inside the limits of one part of the aim.
func _share(key: String) -> float:
	var limits: Array = board.aim_limits()[key]
	return inverse_lerp(limits[0], limits[1], float(board.aim()[key]))


func _process(delta: float) -> void:
	_time += delta
	for pair: Array in [[_left, -1.0], [_right, 1.0]]:
		if (pair[0] as Button).button_pressed:
			board.set_aim({"x": float(board.aim()["x"]) + float(pair[1]) * float(StageBoard.AIM_SPEED["x"]) * delta})
	_place()
	queue_redraw()
	_gauge.queue_redraw()
	_dial.queue_redraw()


func _place() -> void:
	var x: float = board.aim()["x"]
	var here: Vector2 = board.point(Vector2(x, GameData.tuning()["launch_y"]))
	var unit: float = board.unit()
	_left.position = here + Vector2(-2.2 * unit, 0) - _left.size * 0.5
	_right.position = here + Vector2(2.2 * unit, 0) - _right.size * 0.5
	_move.position = Vector2(here.x - _move.size.x * 0.5, board.point(Vector2(0, -0.35)).y - _move.size.y * 0.5)
	# The gauges sit on the side with more room, and switch late so they don't flicker.
	if x > 10.3:
		_on_right = false
	elif x < 9.7:
		_on_right = true
	var gap: float = 2.2 * unit + ARROW * 0.5 + 8.0
	_panel.position = Vector2(here.x + gap if _on_right else here.x - gap - _panel.size.x, board.point(Vector2(0, -0.1)).y)
	var tip: Vector2 = _tip()
	var side: float = 1.0 if float(board.aim()["angle"]) >= 0.0 else -1.0
	# Near a wall the label moves to the arrow's other side instead of over its tip.
	var ahead: float = tip.x + side * (30.0 + _aim.size.x)
	if ahead < board.point(Vector2.ZERO).x or ahead > board.point(Vector2(20, 0)).x:
		side = -side
	_aim.position = tip + Vector2(26.0 if side > 0.0 else -26.0 - _aim.size.x, -_aim.size.y * 0.5)
	_aim.position.x = clampf(_aim.position.x, board.point(Vector2.ZERO).x, board.point(Vector2(20, 0)).x - _aim.size.x)
	# Step aside when the arrow points under the gauges.
	var crossed: bool = false
	for i: int in 9:
		crossed = crossed or _panel.get_rect().has_point(here.lerp(tip, i / 8.0))
	_panel.modulate.a = 0.45 if crossed else 1.0
	_aim.visible = not crossed


func _tip() -> Vector2:
	var angle: float = deg_to_rad(board.aim()["angle"])
	return board.point(Vector2(board.aim()["x"], GameData.tuning()["launch_y"]) + Vector2(sin(angle), cos(angle)) * StageBoard.reach(_share("speed")))


func _draw() -> void:
	var angle: float = deg_to_rad(board.aim()["angle"])
	var way: Vector2 = Vector2(sin(angle), cos(angle))
	var here: Vector2 = board.point(Vector2(board.aim()["x"], GameData.tuning()["launch_y"])) + way * board.unit() * 1.5
	var tip: Vector2 = _tip()
	# Two thin rails, so that the predicted path shows between and around them.
	for side: float in [-9.0, 9.0]:
		var off: Vector2 = way.orthogonal() * side
		draw_line(here + off, tip - way * 20.0 + off, Color(UiKit.GOLD, 0.75), 3.0, true)
	var across: Vector2 = way.orthogonal()
	draw_colored_polygon([tip + way * 12.0, tip - way * 20.0 + across * 17.0, tip - way * 20.0 - across * 17.0], UiKit.GOLD)
	if not app.needs_aim_hint() or app.tutorial != null:
		return
	var wave: float = 1.0 if app.settings.reduced_motion else 0.5 + 0.5 * sin(_time / PULSE * TAU)
	for c: Vector2 in [_left.position + _left.size * 0.5, _right.position + _right.size * 0.5, tip]:
		draw_arc(c, 36.0 + 10.0 * wave, 0.0, TAU, 40, Color(UiKit.IVORY, 0.35 + 0.65 * wave), 5.0, true)


func _draw_gauge() -> void:
	var power: float = _share("speed")
	var w: float = _gauge.size.x / 10.0
	for i: int in 10:
		var lit: bool = power * 10.0 > i + 0.05 or i == 0
		var tone: Color = UiKit.GREEN.lerp(UiKit.NIXIE, i / 9.0) if lit else Color("3a3f45")
		var high: float = lerpf(0.45, 1.0, i / 9.0) * _gauge.size.y
		_gauge.draw_rect(Rect2(i * w + 1.5, _gauge.size.y - high, w - 3.0, high), tone)


func _draw_dial() -> void:
	var c: Vector2 = _dial.size * 0.5
	_dial.draw_arc(c, 24.0, 0.0, TAU, 40, UiKit.BRASS, 3.0, true)
	var turn: float = (_share("spin") - 0.5) * TAU * 0.75
	_dial.draw_line(c, c + Vector2(sin(turn), -cos(turn)) * 20.0, UiKit.IVORY, 4.0, true)
	_dial.draw_arc(c, 24.0, -PI / 2, -PI / 2 + turn, 24, UiKit.NIXIE, 6.0, true)


func _on_gauge_input(event: InputEvent) -> void:
	if _held(event):
		var limits: Array = board.aim_limits()["speed"]
		board.set_aim({"speed": lerpf(limits[0], limits[1], clampf((event as InputEventMouse).position.x / _gauge.size.x, 0.0, 1.0))})


func _on_dial_input(event: InputEvent) -> void:
	if _held(event):
		var to: Vector2 = (event as InputEventMouse).position - _dial.size * 0.5
		var limits: Array = board.aim_limits()["spin"]
		var turn: float = atan2(to.x, -to.y) / (TAU * 0.75)
		board.set_aim({"spin": 0.0 if absf(turn) < 0.04 else lerpf(limits[0], limits[1], clampf(turn + 0.5, 0.0, 1.0))})


func _held(event: InputEvent) -> bool:
	return event is InputEventMouse and (event as InputEventMouse).button_mask & MOUSE_BUTTON_MASK_LEFT != 0
