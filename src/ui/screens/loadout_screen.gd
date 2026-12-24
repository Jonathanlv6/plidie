class_name LoadoutScreen
extends Screen

static var picked: Array[String] = []


func build() -> void:
	var p: Profile = app.session.profile
	var low: int = app.cfg.whole("run", "hopper_min")
	var high: int = app.cfg.whole("run", "hopper_max")
	picked = picked.filter(func(id: String) -> bool: return p.orb_by_id(id) != null)
	if picked.is_empty() and p.vault.size() <= high:
		for o: OwnedOrb in p.vault:
			picked.append(o.id)
	var v: VBoxContainer = UiKit.column(20)
	add_child(v)
	header(v, "Loadout", UiKit.ac(p.credits))
	v.add_child(UiKit.label("Pick %d to %d orbs. An orb is only at risk when you drop it, or when you risk its value and miss the quota." % [low, high], 26, UiKit.MUTED, true))
	if app.session.loaners_given > 0:
		v.add_child(UiKit.label("You were lent %d brass orbs. Loaners pay no shards when lost." % app.session.loaners_given, 24, UiKit.AMBER, true))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var pad: MarginContainer = MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	scroll.add_child(pad)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	pad.add_child(grid)
	for o: OwnedOrb in p.vault:
		var on: bool = picked.has(o.id)
		var b: Button = orb_button(o.to_dict(), o.id, _toggle.bind(o.id), "In the hopper" if on else " ")
		b.toggle_mode = true
		b.button_pressed = on
		grid.add_child(b)
	var foot: HBoxContainer = UiKit.row()
	v.add_child(foot)
	foot.add_child(UiKit.with_sound(UiKit.button("Back", app.go.bind("title")), "ui_back"))
	var price: int = app.cfg.whole("hub", "sample_price")
	foot.add_child(UiKit.with_sound(UiKit.button("Buy a random orb (%s)" % UiKit.ac(price), func() -> void:
		app.session.buy_sample()
		app.refresh(), "Buy", "" if p.credits >= price else "poor"), "ui_buy"))
	foot.add_child(UiKit.spacer())
	foot.add_child(UiKit.number("%d of %d" % [picked.size(), high], 30))
	var ready_to_go: bool = picked.size() >= low and picked.size() <= high
	foot.add_child(UiKit.button("Start the run", _start, "Start", "" if ready_to_go else "count"))
	first_focus = "Start" if ready_to_go else ""


func _toggle(id: String) -> void:
	if picked.has(id):
		picked.erase(id)
	elif picked.size() < app.cfg.whole("run", "hopper_max"):
		picked.append(id)
	else:
		app.toast("The hopper is full.")
	app.refresh()


func _start() -> void:
	var why: String = app.session.start_run(picked, app.board.capabilities(), app.board.sockets())
	if why != "":
		app.toast(why)
		return
	picked = []
	app.go("run")
