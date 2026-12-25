class_name BoardArt
extends Node2D
## Draws one level: board, pegs, ramps, fire, bucket and launcher. Looks only.
## Local units are pixels, PX to a D, with the board's top left corner at (0, 0).

const PX := 50.0
const SKY := Color("cfeafc")
const DOT := Color("bcdff6")
const FRAME := Color("ffffff")
const RAMP := Color("5b7fb4")
const RAMP_EDGE := Color("2b4f86")
const FIRE_TOP := 17.0

var balls := Node2D.new()   ## The ball goes in here: in front of the pegs, behind the bucket's front.
var pegs := {}              ## id -> PegView
var _board := {}
var _bucket_back: BucketView
var _bucket_front: BucketView
var _launcher := Node2D.new()
var _fire: ShaderMaterial
var _heat := 0.0

func setup(def: BoardDef) -> void:
	_board = def.raw
	var w := def.width * PX
	var h := def.height * PX
	var back := Node2D.new()
	back.draw.connect(_draw_back.bind(back, w, h))
	add_child(back)
	var fire := ColorRect.new()
	fire.position = Vector2(0, FIRE_TOP * PX)
	fire.size = Vector2(w, h - FIRE_TOP * PX)
	fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fire = ShaderMaterial.new()
	_fire.shader = load("res://art/fx/fire.gdshader")
	_fire.set_shader_parameter("aspect", fire.size.x / fire.size.y)
	fire.material = _fire
	add_child(fire)
	for e in def.elements:
		if e.shape == "circle":
			var p := PegView.create(e.type, PX)
			p.position = Vector2(e.x, e.y) * PX
			add_child(p)
			pegs[e.id] = p
	_bucket_back = BucketView.create(PX, false)
	add_child(_bucket_back)
	add_child(balls)
	_bucket_front = BucketView.create(PX, true)
	add_child(_bucket_front)
	_launcher.draw.connect(_draw_launcher)
	add_child(_launcher)
	var frame := Node2D.new()
	frame.draw.connect(func() -> void:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.border_color = FRAME
		box.set_border_width_all(12)
		box.set_corner_radius_all(26)
		box.corner_detail = 12
		frame.draw_style_box(box, Rect2(-12, -12, w + 24, h + 24)))
	add_child(frame)

func set_bucket(x: float, width: float) -> void:
	for b: BucketView in [_bucket_back, _bucket_front]:
		b.position = Vector2(x, _board.bucket_y) * PX
		b.set_width(width)

func set_launcher(x: float, shown: bool) -> void:
	_launcher.visible = shown
	_launcher.position.x = x * PX

## The fire leaps up for a moment.
func flare() -> void:
	_heat = 1.0

func cheer() -> void:
	_bucket_front.bounce()
	_bucket_back.bounce()

func _process(dt: float) -> void:
	if _heat > 0.0:
		_heat = maxf(0.0, _heat - dt * 1.4)
		_fire.set_shader_parameter("heat", _heat)

func _draw_back(on: Node2D, w: float, h: float) -> void:
	on.draw_rect(Rect2(-3, -3, w + 6, h + 6), SKY)
	for y in 7:
		for x in 10:
			on.draw_circle(Vector2(x * 2.7 + (2.1 if y % 2 else 0.75), y * 2.7 + 1.0) * PX, 0.45 * PX, DOT, true, -1.0, true)
	for r: Array in _board.ramps:
		var a := Vector2(r[0][0], r[0][1]) * PX
		var b := Vector2(r[1][0], r[1][1]) * PX
		var wide: float = GameData.elements().ramp.r * PX
		on.draw_colored_polygon(PackedVector2Array([a, b, Vector2(a.x, b.y + 0.5 * PX)]), RAMP)
		on.draw_line(b, Vector2(a.x, b.y + 0.5 * PX), RAMP_EDGE, 3.0, true)
		on.draw_line(a, b, RAMP_EDGE, wide * 2.0, true)
		on.draw_circle(b, wide, RAMP_EDGE, true, -1.0, true)

func _draw_launcher() -> void:
	# A slot along the top with a friendly blue holder for the ball.
	var y: float = GameData.tuning().launch_y * PX
	var box := StyleBoxFlat.new()
	box.bg_color = Color("ff8a3c")
	box.border_color = Color("a8480a")
	box.set_border_width_all(4)
	box.corner_radius_bottom_left = 16
	box.corner_radius_bottom_right = 16
	_launcher.draw_style_box(box, Rect2(-0.95 * PX, -4, 1.9 * PX, y - 0.62 * PX + 4))
	for side: float in [-1.0, 1.0]:
		var arrow := PackedVector2Array([Vector2(side * 1.85, 1.45) * PX, Vector2(side * 1.2, 1.05) * PX, Vector2(side * 1.2, 1.85) * PX])
		_launcher.draw_colored_polygon(arrow, Color("ff8a3c"))
		arrow.append(arrow[0])
		_launcher.draw_polyline(arrow, Color("a8480a"), 4.0, true)
