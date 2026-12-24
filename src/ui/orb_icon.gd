class_name OrbIcon
extends Control
## An orb, drawn by the art's OrbView when it is in the project, else a plain disc.

const VIEW: String = "res://art/orbs/orb_view.gd"
const FINISHES: String = "res://art/orbs/orb_finishes.gd"

var orb: Dictionary = {}
var _view: Node2D


## The name of a special pattern, or "".
static func pattern_name(data: Dictionary) -> String:
	if not ResourceLoader.exists(FINISHES):
		return ""
	return load(FINISHES).chase_name(data["finish"], int(data["pattern_seed"]))


static func make(data: Dictionary, size_px: int = 72) -> OrbIcon:
	var i: OrbIcon = OrbIcon.new()
	i.orb = data
	i.custom_minimum_size = Vector2(size_px, size_px)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(VIEW):
		i._view = load(VIEW).create(data["material"], data["finish"], int(data["pattern_seed"]), float(data["float"]), size_px * 0.46)
		i.add_child(i._view)
		i.resized.connect(func() -> void: i._view.position = i.size * 0.5)
	return i


func _draw() -> void:
	if _view != null:
		return
	var r: float = minf(size.x, size.y) * 0.5 - 2.0
	var c: Vector2 = size * 0.5
	var base: Color = UiKit.MATERIAL_COLORS.get(orb.get("material", ""), UiKit.BRASS)
	draw_circle(c, r, base.darkened(0.35), true, -1.0, true)
	draw_circle(c, r * 0.86, base, true, -1.0, true)
	if orb.get("finish", "mill_scale") != "mill_scale":
		var turn: float = float(orb.get("pattern_seed", 0)) * 0.7
		draw_arc(c, r * 0.55, turn, turn + 3.6, 24, UiKit.FINISH_COLORS.get(orb["finish"], base), r * 0.42, true)
	draw_circle(c + Vector2(-r, -r) * 0.32, r * 0.17, Color(1, 1, 1, 0.75), true, -1.0, true)
	draw_arc(c, r, 0.0, TAU, 48, UiKit.IVORY, 2.0, true)
