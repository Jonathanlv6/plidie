class_name BoardArt
extends Node2D
## All the art for one cabinet. It only draws: it never reads or changes the simulation.
## Local units are pixels, with the playfield's top left corner at (0, 0) and PX pixels per D.
## Every position passed in is in D. Add orbs to `orbs`, which draws between the back and front layers.
## Layers go by tree order, not z_index, so that a cabinet inside a UI panel stays above the panel and below any menu.
##
##   var art := BoardArt.new()
##   art.setup(board_json, {"a3": "mult_peg"})     # second argument: element types that changed
##   art.set_machine(chute_x, chute_width, shutter_closed, kill_y, heat)   # every frame
##   art.hit("b3")                                 # flash on impact
##   art.set_spent("b3", true)                     # a used one-hit peg goes dark

const PX := 32.0
const DIR := "res://art/"
const PEG_PPD := 128.0

## element type -> [sprite, starts lit, glow colour, glow radius in D]
const LOOK := {
	"pin": ["pin", false, Color("ffd98a"), 0.55],
	"add_peg": ["add", true, Color("ffca70"), 0.6],
	"mult_peg": ["mult", true, Color("f2a93b"), 0.95],
	"compound_peg": ["compound", true, Color("9cc4ff"), 0.95],
	"chain_peg": ["chain", true, Color("f2a93b"), 0.9],
	"refresh_peg": ["refresh", true, Color("4da67b"), 1.0],
	"bell_peg": ["bell", false, Color("ffd98a"), 1.1],
	"mirror_peg": ["mirror", false, Color("cfe4ff"), 0.9],
	"risk_peg": ["risk", true, Color("e0433e"), 1.0],
	"magnet_peg": ["magnet", true, Color("38b6c8"), 1.2],
	"hazard_peg": ["hazard", true, Color("e0433e"), 1.0],
	"bumper": ["bumper", false, Color("ffb04a"), 2.4],
	"small_bumper": ["small_bumper", false, Color("ffb04a"), 1.7],
	"gate_post": ["gate_post", false, Color("ffd98a"), 0.6],
	"chucker": ["chucker", true, Color("4da67b"), 1.1],
	"tulip": ["tulip_base", false, Color("5fd39c"), 1.6],
}

var orbs := Node2D.new()   ## Orbs go in here: in front of the pegs, behind the chute's face
var pegs := {}      ## id -> {node, lit, glow, base, level}
var _back := Node2D.new()
var _front := Node2D.new()
var _petals: Array[Dictionary] = []
var _chute: Node2D
var _chute_back: Node2D
var _chute_front: Node2D
var _posts: Array[Node2D] = []
var _shutter: Sprite2D
var _fire: ColorRect
var _underglow: Sprite2D
var _bypass: Sprite2D
var _launcher: Node2D
var _barrel: Node2D
var _board := {}
var _tulips_open := false
static var _glow_tex: GradientTexture2D

func _init() -> void:
	for layer: Node2D in [_back, orbs, _front]:
		add_child(layer)

func setup(board: Dictionary, types := {}, title := "") -> void:
	_board = board
	var w: float = board.width
	var h: float = board.height
	_sprite("board/backplate", 64, Vector2(w, h) / 2, _back)
	var lamp := _glow(Color(1.0, 0.72, 0.42, 0.085), 15.0, _back)
	lamp.position = Vector2(w / 2, 5.0) * PX
	_sprite("board/furnace_back", 64, Vector2(w / 2, 28.25), _back)
	_fire = ColorRect.new()
	_fire.size = Vector2(w, 5.5) * PX
	_fire.position = Vector2(0, 24.5) * PX
	_fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = load(DIR + "fx/furnace_fire.gdshader")
	_fire.material = fm
	_back.add_child(_fire)
	_underglow = _glow(Color(1.0, 0.28, 0.08, 0.15), 11.0, _back)
	_underglow.position = Vector2(w / 2, h) * PX
	_underglow.scale.y *= 0.55
	_sprite("board/chute_track", 96, Vector2(w / 2, board.chute.y + 1.0), _back)
	_sprite("board/rails", 80, Vector2(w, h) / 2, _back)
	var b: Dictionary = board.get("bypass", {})
	if b:
		_bypass = _sprite("board/bypass", 128, Vector2(w if b.side > 0 else 0.0, (b.y1 + b.y2) / 2), _back)
		_bypass.flip_h = b.side < 0
	var gates: Array = board.elements.filter(func(e: Dictionary) -> bool: return e.type == "chucker")
	for e: Dictionary in gates + board.elements.filter(func(e: Dictionary) -> bool: return e.type != "chucker") + board.get("studs", []): # Gate hangers go behind their posts
		var type: String = types.get(e.id, e.get("type", "empty")) # Studs have no type of their own
		if type == "empty":
			_sprite("pegs/stud", PEG_PPD, Vector2(e.x, e.y), _back)
		elif LOOK.has(type):
			_add_peg(e.id, type, Vector2(e.x, e.y))
	_build_chute()
	_sprite("board/furnace_front", 96, Vector2(w / 2, 28.25), _front)
	_build_launcher()
	_sprite("board/frame", 80, Vector2(w, h) / 2, _front)
	if title:
		var l := Label.new()
		l.text = title.to_upper()
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", Color("e5b94e"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(7.9, 0.8) * PX
		l.position = Vector2(w / 2 - 3.95, -1.52) * PX
		_front.add_child(l)
	set_machine(board.chute.x, 3.0, false, board.furnace.y, 0.2)

# --- Every frame ---

## heat is 0 to 1: how close the furnace is to closing the drop.
func set_machine(chute_x: float, chute_w: float, shutter_closed: bool, kill_y: float, heat: float) -> void:
	for n: Node2D in [_chute_back, _chute_front]:
		n.position.x = chute_x * PX
		n.get_child(0).scale.x = PX / PEG_PPD * (chute_w + 0.44) / 3.44
	_shutter.visible = shutter_closed
	_shutter.scale.x = PX / PEG_PPD * (chute_w + 0.44) / 3.44
	for i in 2:
		_posts[i].position.x = (float(i) * 2.0 - 1.0) * (chute_w * 0.5 + 0.22) * PX
	var fm: ShaderMaterial = _fire.material
	# The coal bed's surface follows the kill line. 24.5 and 5.5 are the fire quad's top and height.
	fm.set_shader_parameter("level", clampf((30.0 - kill_y) / 5.5 / 0.62, 0.1, 1.0))
	fm.set_shader_parameter("heat", clampf(heat, 0.0, 1.0))
	_underglow.modulate.a = 0.6 + 2.2 * clampf(heat, 0.0, 1.0)

func set_launcher(x: float, y: float, angle_deg: float, shown := true) -> void:
	_launcher.visible = shown
	_launcher.position = Vector2(x, y) * PX
	_barrel.rotation = -deg_to_rad(angle_deg)

# --- When something happens ---

func hit(id: String) -> void:
	if pegs.has(id):
		pegs[id].level = 1.6

func set_spent(id: String, spent: bool) -> void:
	if pegs.has(id):
		pegs[id].base = 0.0 if spent else pegs[id].start

func reset() -> void:
	for id: String in pegs:
		pegs[id].base = pegs[id].start
	set_tulips(false)
	set_bypass(false)

func set_tulips(open: bool) -> void:
	_tulips_open = open
	for p in _petals:
		pegs[p.id].base = 1.0 if open else 0.0

func set_bypass(open: bool) -> void:
	if _bypass:
		_bypass.texture = _tex("board/bypass_open" if open else "board/bypass")

func _process(dt: float) -> void:
	for id: String in pegs:
		var p: Dictionary = pegs[id]
		if p.level == p.base:
			continue
		p.level = move_toward(lerpf(p.level, p.base, 1.0 - exp(-7.0 * dt)), p.base, dt * 0.15)
		_show_level(p)
	for p in _petals:
		var target: float = p.side * (deg_to_rad(47.0) if _tulips_open else 0.0)
		if not is_equal_approx(p.node.rotation, target):
			p.node.rotation = lerp_angle(p.node.rotation, target, 1.0 - exp(-14.0 * dt))
			p.lit.modulate.a = absf(p.node.rotation) / deg_to_rad(47.0)

# --- Building ---

func _add_peg(id: String, type: String, at: Vector2) -> void:
	var look: Array = LOOK[type]
	var n := Node2D.new()
	n.position = at * PX
	_back.add_child(n)
	if type == "tulip":
		for side in [-1.0, 1.0]:
			var hinge := Node2D.new()
			hinge.position = Vector2(side * 0.36, -0.30) * PX
			hinge.scale.x = -side
			n.add_child(hinge)
			_sprite("pegs/tulip_petal", PEG_PPD, Vector2.ZERO, hinge)
			_petals.append({"id": id, "node": hinge, "side": side, "lit": _sprite("pegs/tulip_petal_lit", PEG_PPD, Vector2.ZERO, hinge)})
			_petals[-1].lit.modulate.a = 0.0
	_sprite("pegs/" + look[0], PEG_PPD, Vector2.ZERO, n)
	var start := 1.0 if look[1] else 0.0
	var lit := _sprite("pegs/" + look[0] + "_lit", PEG_PPD, Vector2.ZERO, n)
	var c: Color = look[2]
	var glow := _glow(Color(c, 0.34), look[3], n)
	if type == "chucker":
		glow.position.y = -0.62 * PX
	pegs[id] = {"node": n, "lit": lit, "glow": glow, "start": start, "base": start, "level": start}
	_show_level(pegs[id])

func _show_level(p: Dictionary) -> void:
	p.lit.modulate.a = clampf(p.level, 0.0, 1.0)
	p.glow.modulate.a = p.level

func _build_chute() -> void:
	var y: float = _board.chute.y * PX
	_chute_back = Node2D.new()
	_chute_back.position.y = y
	_back.add_child(_chute_back)
	_sprite("board/chute_back", PEG_PPD, Vector2.ZERO, _chute_back)
	_chute_front = Node2D.new()
	_chute_front.position.y = y
	_front.add_child(_chute_front)
	_sprite("board/chute_front", PEG_PPD, Vector2.ZERO, _chute_front)
	_glow(Color(1.0, 0.75, 0.3, 0.13), 2.6, _chute_front).position.y = 0.9 * PX
	_shutter = _sprite("board/shutter", PEG_PPD, Vector2.ZERO, _chute_front)
	for i in 2:
		_posts.append(_sprite("board/chute_post", PEG_PPD, Vector2.ZERO, _chute_front))

func _build_launcher() -> void:
	_launcher = Node2D.new()
	_front.add_child(_launcher)
	_sprite("board/launcher_carriage", PEG_PPD, Vector2.ZERO, _launcher)
	_barrel = _sprite("board/launcher_barrel", PEG_PPD, Vector2.ZERO, _launcher)
	_launcher.position = Vector2(_board.width / 2, 1.5) * PX

func _tex(path: String) -> Texture2D:
	return load(DIR + path + ".png")

func _sprite(path: String, ppd: float, at: Vector2, parent: Node) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex(path)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.scale = Vector2.ONE * PX / ppd
	s.position = at * PX
	parent.add_child(s)
	return s

func _glow(color: Color, radius: float, parent: Node) -> Sprite2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 128
		_glow_tex.height = 128
	var s := Sprite2D.new()
	s.texture = _glow_tex
	s.self_modulate = color
	s.scale = Vector2.ONE * radius * 2.0 * PX / 128.0
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = m
	parent.add_child(s)
	return s
