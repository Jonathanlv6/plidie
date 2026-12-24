class_name Screen
extends MarginContainer
## Base for every full screen. Subclasses fill `build`.

var app: App
## Name of the button that gets focus first.
var first_focus: String = ""


func setup(owner_app: App) -> Screen:
	app = owner_app
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		add_theme_constant_override("margin_" + side, 72)
	for side: String in ["top", "bottom"]:
		add_theme_constant_override("margin_" + side, 44)
	build()
	return self


func build() -> void:
	pass


## A one-time explanation, shown the first time something new appears.
## True when it is shown.
func hint(parent: Node, id: String, text: String) -> bool:
	if app.tutorial != null or app.session.profile.seen.has(id):
		return false
	app.showing_hint(id)
	var p: PanelContainer = PanelContainer.new()
	p.name = "Hint_" + id
	p.add_theme_stylebox_override("panel", UiKit.box(Color("2b2413"), UiKit.GOLD, 2, 14))
	parent.add_child(p)
	p.add_child(UiKit.label(text, 24, UiKit.IVORY, true))
	return true


## Title on the left, something small on the right.
func header(parent: Node, title: String, note: String = "") -> void:
	var h: HBoxContainer = UiKit.row()
	h.add_child(UiKit.heading(title))
	h.add_child(UiKit.spacer())
	if note != "":
		var n: Label = UiKit.number(note, 30)
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.size_flags_vertical = Control.SIZE_EXPAND_FILL
		h.add_child(n)
	h.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(h)


static func orb_title(cfg: RulesConfig, o: Dictionary) -> String:
	return cfg.section("materials")[o["material"]]["name"] + (" (free)" if o["loaner"] else "")


static func orb_detail(cfg: RulesConfig, o: Dictionary) -> String:
	var special: String = OrbIcon.pattern_name(o)
	return "%s%s\nPattern #%03d   Wear %.4f" % [cfg.section("finishes")[o["finish"]]["name"], ": " + special if special != "" else "", o["pattern_seed"], o["float"]]


## Icon, name, details and value side by side.
func orb_row(o: Dictionary, icon: int = 92) -> HBoxContainer:
	var h: HBoxContainer = UiKit.row(16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(OrbIcon.make(o, icon))
	var v: VBoxContainer = UiKit.column(2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiKit.label(orb_title(app.cfg, o), 25, UiKit.GOLD))
	v.add_child(UiKit.label(orb_detail(app.cfg, o), 21, UiKit.MUTED))
	v.add_child(UiKit.number("Worth " + UiKit.ac(o["value"]), 22, UiKit.IVORY))
	h.add_child(v)
	return h


## A button that holds an orb row.
func orb_button(o: Dictionary, id: String, action: Callable, note: String = "", block: bool = false) -> Button:
	var b: Button = UiKit.button("", action, id, "blocked" if block else "")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = UiKit.column(2)
	v.add_child(orb_row(o))
	if note != "":
		v.add_child(UiKit.label(note, 21, UiKit.MUTED if block else UiKit.AMBER))
	if block:
		v.modulate.a = 0.6
	UiKit.fill_button(b, v)
	return b


## How a drop ended, in one sentence.
static func drop_line(cfg: RulesConfig, d: Dictionary) -> String:
	var who: String = orb_title(cfg, d["orb"])
	var got: String = " You got %d shards." % d["shards"] if int(d["shards"]) > 0 else ""
	match d["outcome"]:
		"split": return "%s split. %d of %d pieces got out for %s." % [who, d["split_saved"], d["split"], UiKit.ac(d["banked"])]
		"shattered": return "%s shattered.%s" % [who, got]
		"incinerated":
			if float(d["miss_distance_mm"]) >= 0.0:
				return "%s burned, %.1f mm from the chute.%s" % [who, d["miss_distance_mm"], got]
			return "%s burned.%s" % [who, got]
		"bypass": return "%s left by the side bypass for %s." % [who, UiKit.ac(d["banked"])]
		"aborted": return "%s was pulled out safely for 0 AC." % who
	return "%s banked %s." % [who, UiKit.ac(d["banked"])] if int(d["banked"]) > 0 else "%s kept its value at risk." % who
