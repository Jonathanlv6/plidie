class_name CollectionScreen
extends Screen

static var show_lost: bool = false


func build() -> void:
	var p: Profile = app.session.profile
	first_focus = "Back"
	var orbs: Array[Dictionary] = []
	if show_lost:
		orbs = p.lost_log
	else:
		for o: OwnedOrb in p.vault + (app.run().hopper if app.run() != null else [] as Array[OwnedOrb]):
			if not o.loaner:
				orbs.append(o.to_dict())
		orbs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["value"]) > int(b["value"]))
	var v: VBoxContainer = UiKit.column(20)
	add_child(v)
	header(v, "Collection", "%d orbs" % orbs.size())
	var tabs: HBoxContainer = UiKit.row()
	v.add_child(tabs)
	for t: Array in [["Owned", false], ["Lost", true]]:
		var b: Button = UiKit.button(t[0], func() -> void:
			show_lost = t[1]
			app.refresh())
		b.toggle_mode = true
		b.button_pressed = show_lost == t[1]
		b.custom_minimum_size.x = 200
		tabs.add_child(b)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "List"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad: MarginContainer = MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	pad.add_child(grid)
	scroll.add_child(pad)
	for o: Dictionary in orbs:
		var note: String = "Drops %d   Extracted %d   Earned %s" % [o["drops"], o["extractions"], UiKit.ac(o["earned"])]
		grid.add_child(orb_button(o, o["id"], func() -> void: pass, note))
	if orbs.is_empty():
		grid.add_child(UiKit.label("Nothing here yet.", 26, UiKit.MUTED))
	v.add_child(UiKit.with_sound(UiKit.button("Back", app.go.bind("title")), "ui_back"))
