class_name BoardMap
extends Control
## A small picture of the cabinet's pegs, with a button on every peg the
## workshop may change.

signal looked_at(socket: String)
signal picked(socket: String)

## The part of the board that is shown, in D.
const VIEW: Rect2 = Rect2(0.0, 3.4, 20.0, 20.0)
const SCALE: float = 36.0
const SPOT: float = 1.8


## Element ids that have a place on the map.
static func places() -> Dictionary:
	var out: Dictionary = {}
	var data: Dictionary = GameData.board(BoardAdapter.BOARD)
	for e: Dictionary in data["elements"] + data["studs"]:
		if e.has("x"):
			out[e["id"]] = Vector2(e["x"], e["y"])
	return out


## `blocked` maps the sockets that cannot be picked to the reason.
static func make(sockets: Dictionary, blocked: Dictionary, risk_pegs: int) -> BoardMap:
	var m: BoardMap = BoardMap.new()
	m.custom_minimum_size = VIEW.size * SCALE
	m.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	m.clip_contents = true
	var data: Dictionary = GameData.board(BoardAdapter.BOARD)
	var types: Dictionary = sockets.duplicate()
	for id: String in (data["risk_slots"] as Array).slice(0, risk_pegs):
		types[id] = "risk_peg"
	var art: BoardArt = BoardArt.new()
	var shown: Dictionary = data.duplicate()
	shown["elements"] = data["elements"] + data["studs"]
	art.setup(shown, types)
	art.set_launcher(0.0, 0.0, 0.0, false)
	art.scale = Vector2.ONE * SCALE / BoardArt.PX
	art.position = -VIEW.position * SCALE
	# The art uses z from -20 to 25. Lift it above the panel behind.
	art.z_index = 30
	m.add_child(art)
	var at: Dictionary = places()
	for id: String in sockets:
		if at.has(id):
			m._add_spot(id, (at[id] - VIEW.position) * SCALE, blocked.has(id), sockets[id] == "")
	return m


func _add_spot(id: String, at: Vector2, block: bool, empty: bool) -> void:
	var b: Button = UiKit.button("", func() -> void: picked.emit(id), id, "blocked" if block else "")
	UiKit.with_sound(b, "ui_buy")
	b.custom_minimum_size = Vector2.ONE * SPOT * SCALE
	b.size = b.custom_minimum_size
	b.position = at - b.size * 0.5
	b.z_index = 60
	b.add_theme_stylebox_override("normal", _ring(Color(UiKit.GOLD, 0.55), 2))
	b.add_theme_stylebox_override("hover", _ring(UiKit.GOLD, 3))
	b.add_theme_stylebox_override("pressed", _ring(UiKit.AMBER, 6))
	b.add_theme_stylebox_override("disabled", _ring(Color(UiKit.MUTED, 0.16), 2))
	b.add_theme_stylebox_override("focus", _ring(UiKit.IVORY, 6))
	b.focus_entered.connect(func() -> void: looked_at.emit(id))
	b.mouse_entered.connect(func() -> void:
		if block:
			looked_at.emit(id)
		else:
			b.grab_focus())
	add_child(b)
	if empty:
		var hole: Panel = Panel.new()
		hole.size = Vector2.ONE * 20.0
		hole.position = b.size * 0.5 - hole.size * 0.5
		hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hole.add_theme_stylebox_override("panel", UiKit.box(UiKit.VAULT, UiKit.BRASS, 3, 0, 10))
		b.add_child(hole)


static func _ring(color: Color, width: int) -> StyleBoxFlat:
	var s: StyleBoxFlat = UiKit.box(Color.TRANSPARENT, color, width, 0, int(SPOT * SCALE * 0.5))
	s.draw_center = false
	return s
