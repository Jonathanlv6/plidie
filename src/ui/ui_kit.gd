class_name UiKit
extends RefCounted
## Colours, the shared theme, and small builders used by every screen.
## No text is smaller than SMALL.

const SMALL := 30
const NIGHT := Color("1d3a75")
const NIGHT_LOW := Color("12275a")
const PAPER := Color("ffffff")
const INK := Color("1b2b4d")
const SOFT := Color("4a5f8c")
const YELLOW := Color("ffd21f")
const YELLOW_DARK := Color("b56a00")
const GREEN := Color("35c463")
const GREEN_DARK := Color("137a37")
const PINK := Color("ff5cac")
const ORANGE := Color("ff8a3c")
const BLUE := Color("3f8cff")

static var _theme: Theme
static var _bold: FontVariation

static func font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = load("res://art/fonts/ibm_plex_sans/IBMPlexSans-Variable.ttf")
		_bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	return _bold

## Text with its middle at `at`, and an edge around it so it reads on any colour.
static func draw_centred(on: CanvasItem, text: String, at: Vector2, size: int, color: Color, edge: Color, edge_width: int) -> void:
	var f := font()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var from := at + Vector2(-w / 2.0, size * 0.36) # Digits are 0.7 of the size high.
	on.draw_string_outline(f, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge_width, edge)
	on.draw_string(f, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

static func box(fill: Color, border: Color, width: int = 0, pad: int = 20, radius: int = 22) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.set_content_margin_all(pad)
	return s

## A button face with a thick lower edge, like a real key.
static func key(fill: Color, edge: Color, pressed := false) -> StyleBoxFlat:
	var s := box(fill, edge, 4, 16, 22)
	s.border_width_bottom = 5 if pressed else 12
	s.content_margin_bottom = 16 if pressed else 24
	s.content_margin_top = 24 if pressed else 16
	s.content_margin_left = 34
	s.content_margin_right = 34
	return s

static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 34
	t.set_color("font_color", "Label", INK)
	paint(t, "Button", BLUE, Color("1b4fae"))
	t.set_constant("separation", "VBoxContainer", 20)
	t.set_constant("separation", "HBoxContainer", 24)
	_theme = t
	return t

## Sets every state of a button type, on a theme or on one button.
static func paint(on: Object, type: String, fill: Color, edge: Color, text: Color = Color.WHITE) -> void:
	var ring := box(Color.TRANSPARENT, YELLOW, 7, 0, 30)
	ring.draw_center = false
	ring.set_expand_margin_all(9)
	var boxes := {"normal": key(fill, edge), "hover": key(fill.lightened(0.18), edge), "pressed": key(fill.darkened(0.1), edge, true),
		"hover_pressed": key(fill.darkened(0.1), edge, true), "disabled": key(Color("a9b7d0"), Color("7f8fae")), "focus": ring}
	for k: String in boxes:
		if on is Theme: on.set_stylebox(k, type, boxes[k])
		else: on.add_theme_stylebox_override(k, boxes[k])
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		if on is Theme: on.set_color(k, type, text)
		else: on.add_theme_color_override(k, text)

static func label(text: String, size: int = 34, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", maxi(size, SMALL))
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

## Big white words with a dark edge, for on top of the board or the background.
static func title(text: String, size: int = 84, color: Color = Color.WHITE) -> Label:
	var l := label(text, size, color)
	l.add_theme_constant_override("outline_size", roundi(size * 0.28))
	l.add_theme_color_override("font_outline_color", INK)
	return l

static func button(text: String, action: Callable, id: String, sound: String = "ui_confirm") -> Button:
	var b := Button.new()
	b.text = text
	b.name = id
	b.custom_minimum_size = Vector2(0, 92)
	# Before the action, which may free this button.
	b.pressed.connect(func() -> void: Sfx.play(sound))
	b.pressed.connect(action)
	return b

## The one button a screen is waiting for.
static func big(b: Button, fill: Color = GREEN, edge: Color = GREEN_DARK) -> Button:
	paint(b, "Button", fill, edge)
	b.add_theme_font_size_override("font_size", 46)
	b.custom_minimum_size = Vector2(380, 112)
	return b

static func column(gap: int = 20) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	return v

static func row(gap: int = 24) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	return h

static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

## A picture drawn by a node, such as a peg or a ball, with a size a container understands.
static func picture(node: Node2D, size: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(node)
	node.position = size / 2.0
	c.resized.connect(func() -> void: node.position = c.size / 2.0)
	return c
