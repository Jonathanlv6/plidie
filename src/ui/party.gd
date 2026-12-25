class_name Party
extends Control
## Coins that fly into the bar, and confetti. Looks only.

signal arrived()

const COLORS: Array[Color] = [Color("ffd21f"), Color("ff5cac"), Color("35c463"), Color("3f8cff"), Color("ff8a3c"), Color("b592ff")]

var _coin: Texture2D = load("res://art/board/coin.png")
var _flying: Array[Dictionary] = []
var _paper: Array[Dictionary] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(Control.PRESET_FULL_RECT)

func fly(from: Vector2, to: Vector2, count: int) -> void:
	for i in mini(count, 16):
		_flying.append({"a": from + Vector2(randf_range(-40, 40), 0), "b": to, "t": -0.045 * i, "bend": randf_range(-260, 260), "last": i == mini(count, 16) - 1})

func confetti() -> void:
	for i in 150:
		_paper.append({"p": Vector2(randf() * size.x, randf_range(-size.y * 0.7, -20)), "v": Vector2(randf_range(-70, 70), randf_range(330, 620)),
			"c": COLORS[i % COLORS.size()], "a": randf() * TAU, "s": randf_range(-6, 6), "w": randf_range(12, 24)})

func _process(dt: float) -> void:
	var landed := false
	for c in _flying:
		c.t += dt / 0.55
		landed = landed or (c.last and c.t >= 1.0)
	_flying = _flying.filter(func(c: Dictionary) -> bool: return c.t < 1.0)
	for c in _paper:
		c.p += c.v * dt
		c.a += c.s * dt
	_paper = _paper.filter(func(c: Dictionary) -> bool: return c.p.y < size.y + 40)
	queue_redraw()
	if landed:
		arrived.emit()

func _draw() -> void:
	for c in _flying:
		if c.t > 0.0:
			var t: float = c.t * c.t * (3.0 - 2.0 * c.t)
			var at: Vector2 = c.a.lerp(c.b, t) + Vector2(c.bend * sin(t * PI), 0)
			draw_texture_rect(_coin, Rect2(at - Vector2.ONE * 30, Vector2.ONE * 60), false)
	for c in _paper:
		draw_set_transform(c.p, c.a, Vector2(1.0, 0.35 + 0.65 * absf(sin(c.a * 1.7))))
		draw_rect(Rect2(-c.w / 2, -c.w / 3, c.w, c.w * 0.66), c.c)
	draw_set_transform(Vector2.ZERO)
