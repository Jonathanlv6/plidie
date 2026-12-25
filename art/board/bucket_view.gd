class_name BucketView
extends Node2D
## The green bucket. The back is drawn behind the ball and the front over it.
## The origin is the middle of its mouth.

const GREEN := Color("35c463")
const LIGHT := Color("7be89c")
const DARK := Color("137a37")
const INSIDE := Color("0f6a30")

var px := 50.0
var width := 0.0
var front := true
var _hop := 0.0

static func create(px_per_d: float, is_front: bool) -> BucketView:
	var v := BucketView.new()
	v.px = px_per_d
	v.front = is_front
	v.set_process(false)
	return v

func set_width(w: float) -> void:
	if not is_equal_approx(w, width):
		width = w
		queue_redraw()

func bounce() -> void:
	_hop = 1.0
	set_process(true)

func _process(dt: float) -> void:
	_hop = maxf(0.0, _hop - dt * 2.2)
	scale = Vector2(1.0 + 0.06 * sin(_hop * 12.0) * _hop, 1.0 - 0.14 * sin(_hop * 12.0) * _hop)
	if _hop == 0.0:
		set_process(false)

func _draw() -> void:
	var rim: float = GameData.board().rim_r * px
	var deep: float = GameData.board().bucket_depth * px
	var half := width * px * 0.5 + rim * 2.0
	if not front:
		draw_colored_polygon(PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half * 0.95, deep), Vector2(-half * 0.95, deep)]), INSIDE)
		return
	var top := 0.42 * px
	var body := PackedVector2Array([Vector2(-half, top), Vector2(half, top), Vector2(half * 0.93, deep + rim), Vector2(-half * 0.93, deep + rim)])
	draw_colored_polygon(body, GREEN)
	draw_colored_polygon(PackedVector2Array([Vector2(-half, top), Vector2(half, top), Vector2(half * 0.985, top + 0.2 * px), Vector2(-half * 0.985, top + 0.2 * px)]), LIGHT)
	body.append(body[0])
	draw_polyline(body, DARK, 4.0, true)
	# The two sides are what the ball can bump into.
	for side: float in [-1.0, 1.0]:
		var x := side * (half - rim)
		draw_line(Vector2(x, 0), Vector2(x, top + 0.1 * px), DARK, rim * 2.0, true)
		draw_circle(Vector2(x, 0), rim, DARK, true, -1.0, true)
		draw_circle(Vector2(x, -1), rim * 0.55, LIGHT, true, -1.0, true)
	# Arrows that say: in here.
	for i in range(-1, 2):
		var at := Vector2(i * minf(1.5 * px, half * 0.55), top + 0.32 * px)
		var s := 0.2 * px
		draw_colored_polygon(PackedVector2Array([at + Vector2(-s, 0), at + Vector2(s, 0), at + Vector2(0, s * 1.3)]), Color.WHITE)
