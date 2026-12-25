class_name PegView
extends Node2D
## One peg or bumper. Also used as the picture on a prize card.

const DIR := "res://art/board/"
## type -> [picture's width in D, what is written on it, its colour, the colour around it]
const LOOK := {
	"peg": [1.0, "", Color.WHITE, Color.WHITE],
	"gold": [1.6, "+5", Color("6b3a00"), Color("fff0b0")],
	"big_gold": [1.8, "+10", Color("7a1f00"), Color("fff4c8")],
	"pink": [1.8, "x2", Color.WHITE, Color("8a0a54")],
	"bumper": [2.6, "", Color.WHITE, Color.WHITE],
}

var type := "peg"
var px := 50.0
var spent := false
var _pop := 0.0
var _texture: Texture2D

static func create(peg_type: String, px_per_d: float) -> PegView:
	var v := PegView.new()
	v.type = peg_type
	v.px = px_per_d
	v.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	v._texture = load(DIR + peg_type + ".png")
	v.set_process(false)
	return v

func hit() -> void:
	_pop = 1.0
	set_process(true)

func set_spent(on: bool) -> void:
	if spent != on:
		spent = on
		queue_redraw()

func _process(dt: float) -> void:
	_pop = maxf(0.0, _pop - dt * 4.0)
	scale = Vector2.ONE * (1.0 + 0.35 * _pop * _pop)
	if _pop == 0.0:
		set_process(false)
	queue_redraw()

func _draw() -> void:
	var look: Array = LOOK[type]
	var w: float = look[0] * px
	# A used peg stays, but pale: it still bounces and gives nothing more.
	var shade := Color(1, 1, 1, 0.38) if spent else Color.WHITE
	draw_texture_rect(_texture, Rect2(-w / 2, -w / 2, w, w), false, shade)
	if _pop > 0.0:
		draw_circle(Vector2.ZERO, w * 0.36, Color(1, 1, 1, _pop * 0.6), true, -1.0, true)
	if look[1] != "" and not spent:
		var size := roundi(px * (0.62 if look[1].length() < 3 else 0.54))
		UiKit.draw_centred(self, look[1], Vector2(0, 0), size, look[2], look[3], roundi(px * 0.1))
