class_name TitlePoster
extends Control
## The picture behind the title menu. Add it as the first child of a full-window container: it
## covers the whole window, also outside the container's margins, and darkens the menu's side.

const PICTURE := preload("res://art/title/title.webp")
const SHADE := Color("0d1014")
## Where the shade starts to fade and where it ends, in pixels from the left.
const FADE := Vector2(480.0, 1080.0)
const DARK := 0.93

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw() -> void:
	var area := Rect2(-position, get_parent_area_size())
	var full := PICTURE.get_size()
	var part := area.size / maxf(area.size.x / full.x, area.size.y / full.y)
	draw_texture_rect_region(PICTURE, area, Rect2((full - part) / 2.0, part))
	var x := area.position.x
	_shade(area, x, x + FADE.x, DARK, DARK)
	# Two steps make a softer edge than one straight ramp.
	var middle := lerpf(FADE.x, FADE.y, 0.5)
	_shade(area, x + FADE.x, x + middle, DARK, DARK * 0.42)
	_shade(area, x + middle, x + FADE.y, DARK * 0.42, 0.0)

func _shade(area: Rect2, x1: float, x2: float, a1: float, a2: float) -> void:
	var l := Color(SHADE, a1)
	var r := Color(SHADE, a2)
	draw_polygon([Vector2(x1, area.position.y), Vector2(x2, area.position.y), Vector2(x2, area.end.y), Vector2(x1, area.end.y)], [l, r, r, l])
