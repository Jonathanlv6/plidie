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
	# An empty place shows the stud that a peg screws into.
	for id: String in types:
		if types[id] == "":
			types[id] = "empty"
	art.setup(data, types)
	art.set_launcher(0.0, 0.0, 0.0, false)
	art.scale = Vector2.ONE * SCALE / BoardArt.PX
	art.position = -VIEW.position * SCALE
	m.add_child(art)
	var at: Dictionary = places()
	for id: String in sockets:
		if at.has(id):
			m._add_spot(id, (at[id] - VIEW.position) * SCALE, blocked.has(id))
	m._link_spots()
	return m


## Arrow keys go to the nearest usable peg in their direction. A spot with no
## neighbour on a side keeps Godot's own choice, which leads off the map.
func _link_spots() -> void:
	var spots: Array[Button] = []
	for c: Node in get_children():
		if c is Button and not (c as Button).disabled:
			spots.append(c)
	var ways: Dictionary = {SIDE_LEFT: Vector2.LEFT, SIDE_RIGHT: Vector2.RIGHT, SIDE_TOP: Vector2.UP, SIDE_BOTTOM: Vector2.DOWN}
	for b: Button in spots:
		for side: Side in ways:
			var best: Button = null
			var least: float = INF
			for other: Button in spots:
				var gap: Vector2 = other.position - b.position
				var along: float = gap.dot(ways[side])
				var across: float = absf(gap.dot((ways[side] as Vector2).orthogonal()))
				if along > SCALE * 0.5 and across <= along * 1.5 and along + 2.0 * across < least:
					least = along + 2.0 * across
					best = other
			if best != null:
				b.set_focus_neighbor(side, NodePath("../" + String(best.name)))


func _add_spot(id: String, at: Vector2, block: bool) -> void:
	var b: Button = UiKit.button("", func() -> void: picked.emit(id), id, "blocked" if block else "")
	UiKit.with_sound(b, "ui_buy")
	b.custom_minimum_size = Vector2.ONE * SPOT * SCALE
	b.size = b.custom_minimum_size
	b.position = at - b.size * 0.5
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


static func _ring(color: Color, width: int) -> StyleBoxFlat:
	var s: StyleBoxFlat = UiKit.box(Color.TRANSPARENT, color, width, 0, int(SPOT * SCALE * 0.5))
	s.draw_center = false
	return s
