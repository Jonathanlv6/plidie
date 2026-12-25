class_name LoadoutScreen
extends Screen

static var picked: Array[String] = []


## The free orbs are loaded every time this screen opens.
static func reset(session: GameSession) -> void:
	picked.clear()
	for o: OwnedOrb in session.loaners():
		picked.append(o.id)


func build() -> void:
	var p: Profile = app.session.profile
	var low: int = app.cfg.whole("run", "hopper_min")
	var high: int = app.cfg.whole("run", "hopper_max")
	var all: Array[OwnedOrb] = app.session.loaners() + p.vault
	var v: VBoxContainer = UiKit.column(20)
	add_child(v)
	header(v, "Choose your orbs", UiKit.ac(p.credits))
	v.add_child(UiKit.label(_intro(high), 26, UiKit.MUTED, true))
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
	for o: OwnedOrb in all:
		var on: bool = picked.has(o.id)
		var b: Button = orb_button(o.to_dict(), o.id, _toggle.bind(o.id), "Loaded" if on else " ")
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
	var start: Button = UiKit.button("Start the run", _start, "Start", "" if ready_to_go else "count")
	foot.add_child(UiKit.primary(start) if ready_to_go else start)
	# Orb cards scrolled under these buttons would otherwise catch the arrow keys.
	var order: Array[Button] = []
	for n: Node in foot.get_children():
		if n is Button and (n as Button).focus_mode == Control.FOCUS_ALL:
			order.append(n)
	for i: int in order.size() - 1:
		order[i].focus_neighbor_right = order[i].get_path_to(order[i + 1])
		order[i + 1].focus_neighbor_left = order[i + 1].get_path_to(order[i])
	first_focus = "Start" if ready_to_go else ""


func _toggle(id: String) -> void:
	if picked.has(id):
		picked.erase(id)
	elif picked.size() < app.cfg.whole("run", "hopper_max"):
		picked.append(id)
	else:
		app.toast("You can take %d orbs. Take one out first." % app.cfg.whole("run", "hopper_max"))
	app.refresh()


func _start() -> void:
	var why: String = app.session.start_run(picked, app.board.capabilities(), app.board.sockets())
	if why != "":
		app.toast(why)
		return
	app.go("run")


func _intro(high: int) -> String:
	var free: int = app.cfg.whole("hub", "loaners")
	var more: String = "Swap in orbs you own" + (", or add more, up to %d." % high if free < high else ".")
	var refill: String = " When one is banked or lost, another takes its place." if app.cfg.section("run")["refill"] else ""
	return "%d free brass orbs are loaded, so you can start right away.%s %s" % [free, refill, more]
