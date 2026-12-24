class_name UiKit
extends RefCounted
## Colours, the shared theme, and small builders used by every screen.

const VAULT: Color = Color("0b0d10")
const SLATE: Color = Color("14181d")
const FELT: Color = Color("1e242b")
const FELT_LIGHT: Color = Color("2a323b")
const BRASS_DIM: Color = Color("8c7a5b")
const BRASS: Color = Color("c89b3c")
const AMBER: Color = Color("f2a93b")
const NIXIE: Color = Color("ff8c24")
const GOLD: Color = Color("ffd166")
const IVORY: Color = Color("ede6d3")
const MUTED: Color = Color("b3ab99")
const GREEN: Color = Color("6cc79a")
const RED: Color = Color("ff7a70")

const MATERIAL_COLORS: Dictionary = {"brass": Color("d8a441"), "steel": Color("b9c4cf"), "glass": Color("9fe3e0")}
const FINISH_COLORS: Dictionary = {
	"mill_scale": Color("6d675c"), "case_hardened": Color("2e86ab"), "anodized_fade": Color("e84a9e"), "marble_swirl": Color("efe8d8"),
	"thermal_burn": Color("7b5ea7"), "damascus": Color("8a8f98"),
}

static var _theme: Theme
static var _title: FontVariation
static var _mono: Font


static func title_font() -> Font:
	if _title == null:
		_title = FontVariation.new()
		_title.base_font = load("res://art/fonts/oswald/Oswald-Variable.ttf")
		_title.variation_opentype = {"wght": 600}
		_title.spacing_glyph = 2
	return _title


static func mono_font() -> Font:
	if _mono == null:
		_mono = load("res://art/fonts/ibm_plex_mono/IBMPlexMono-SemiBold.ttf")
	return _mono


static func box(fill: Color, border: Color, width: int = 2, pad: int = 20, radius: int = 6) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t: Theme = Theme.new()
	t.default_font = load("res://art/fonts/ibm_plex_sans/IBMPlexSans-Variable.ttf")
	t.default_font_size = 26
	t.set_color("font_color", "Label", IVORY)
	for kind: String in ["Button", "CheckButton"]:
		t.set_stylebox("normal", kind, box(FELT, BRASS_DIM, 2, 14))
		t.set_stylebox("hover", kind, box(FELT_LIGHT, BRASS, 2, 14))
		t.set_stylebox("pressed", kind, box(Color("3a2f1a"), AMBER, 2, 14))
		t.set_stylebox("hover_pressed", kind, box(Color("46391f"), AMBER, 2, 14))
		t.set_stylebox("disabled", kind, box(SLATE, Color("3a3f45"), 2, 14))
		var ring: StyleBoxFlat = box(Color.TRANSPARENT, GOLD, 4, 14, 9)
		ring.draw_center = false
		ring.set_expand_margin_all(5)
		t.set_stylebox("focus", kind, ring)
		t.set_color("font_color", kind, IVORY)
		t.set_color("font_hover_color", kind, GOLD)
		t.set_color("font_focus_color", kind, GOLD)
		t.set_color("font_pressed_color", kind, GOLD)
		t.set_color("font_hover_pressed_color", kind, GOLD)
		t.set_color("font_disabled_color", kind, Color("8d8778"))
	t.set_stylebox("panel", "PanelContainer", box(FELT, BRASS_DIM))
	t.set_stylebox("background", "ProgressBar", box(VAULT, BRASS_DIM, 2, 0))
	t.set_stylebox("fill", "ProgressBar", box(BRASS, BRASS, 0, 0))
	t.set_constant("separation", "VBoxContainer", 14)
	t.set_constant("separation", "HBoxContainer", 20)
	t.set_constant("h_separation", "GridContainer", 18)
	t.set_constant("v_separation", "GridContainer", 18)
	_theme = t
	return t


static func label(text: String, size: int = 26, color: Color = IVORY, wrap: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func heading(text: String, size: int = 56, color: Color = BRASS) -> Label:
	var l: Label = label(text, size, color)
	l.add_theme_font_override("font", title_font())
	return l


static func number(text: String, size: int = 34, color: Color = NIXIE) -> Label:
	var l: Label = label(text, size, color)
	l.add_theme_font_override("font", mono_font())
	return l


static func button(text: String, action: Callable, id: String = "", block: String = "") -> Button:
	var b: Button = Button.new()
	b.text = text
	b.name = id if id != "" else text.validate_node_name()
	b.custom_minimum_size = Vector2(0, 64)
	b.disabled = block != ""
	b.focus_mode = Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL
	# Before the action, which may free this button.
	b.pressed.connect(func() -> void: Sfx.play(b.get_meta("sound", "ui_confirm")))
	b.pressed.connect(action)
	return b


## The one button a screen is waiting for.
static func primary(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", box(AMBER, GOLD, 2, 14))
	b.add_theme_stylebox_override("hover", box(GOLD, IVORY, 3, 14))
	b.add_theme_stylebox_override("pressed", box(BRASS, IVORY, 3, 14))
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, VAULT)
	return b


static func with_sound(b: Button, sound: String) -> Button:
	b.set_meta("sound", sound)
	return b


## Puts `content` in a button and keeps the button tall enough for it.
static func fill_button(b: Button, content: Control) -> void:
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	var least: float = b.custom_minimum_size.y
	content.minimum_size_changed.connect(func() -> void:
		b.custom_minimum_size.y = maxf(least, content.get_combined_minimum_size().y + 28.0))
	b.add_child(content)


static func column(sep: int = 14) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func row(sep: int = 20) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


## A panel holding a column. Add children to the returned column.
static func card(parent: Node, width: int = 0, border: Color = BRASS_DIM) -> VBoxContainer:
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(FELT, border, 2, 24))
	p.custom_minimum_size.x = width
	parent.add_child(p)
	var v: VBoxContainer = column()
	p.add_child(v)
	return v


## "Name ........ value" on one line.
static func fact(name: String, value: String, color: Color = IVORY) -> HBoxContainer:
	var h: HBoxContainer = row()
	var l: Label = label(name, 24, MUTED)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(number(value, 26, color))
	return h


static func spacer() -> Control:
	var c: Control = Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func ac(amount: int) -> String:
	var digits: String = str(absi(amount))
	var out: String = ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return ("-" if amount < 0 else "") + digits + out + " AC"
