class_name PlayScreen
extends Screen
## The board with its gauges, and the bank or risk choice on top of it.

static var _last_pick: String = ""

var selected: String = ""

## Belt items usable in this drop, in button order.
var _usable: Array[String] = []
var _live: Label
var _fuse: Label
var _nudges: Label
var _live_title: Label
var _sliders: Dictionary = {}
var _launcher: LauncherControls
var _aim_start: Dictionary = {}
var _hint: Label
var _go: Button


func build() -> void:
	var r: RunState = app.run()
	var h: HBoxContainer = UiKit.row(36)
	add_child(h)
	if r.state == RunState.CHOOSE_ORB:
		var usable: Array[String] = []
		for o: OwnedOrb in r.usable_orbs():
			usable.append(o.id)
		selected = _last_pick if usable.has(_last_pick) else usable[0]
	elif r.state == RunState.DROPPING:
		selected = r.drop["orb_id"]
	else:
		selected = r.decision["orb_id"]
	_build_left(h, r)
	if r.state == RunState.DECISION:
		_build_decision(h, r)
		return
	app.board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	app.board.clip_contents = true
	h.add_child(app.board)
	if r.state == RunState.CHOOSE_ORB:
		app.board.prepare(r.spec_for(selected))
		_aim_start = app.board.aim()
		_show_aim()
		if app.board is StageBoard:
			_launcher = LauncherControls.make(app)
			app.board.add_child(_launcher)
		_build_picker(h, r)
	else:
		app.board.live_changed.connect(_on_live)
		_build_dropping(h, r)


func _exit_tree() -> void:
	if _launcher != null:
		_launcher.queue_free()


func _build_left(parent: Node, r: RunState) -> void:
	var v: VBoxContainer = UiKit.column(18)
	v.custom_minimum_size.x = 430
	parent.add_child(v)
	if app.tutorial != null:
		v.add_child(UiKit.label("Tutorial", 24, UiKit.MUTED))
	else:
		v.add_child(UiKit.label("Floor %d of %d" % [r.floor_index + 1, r.cfg.floor_count()], 24, UiKit.MUTED))
	v.add_child(UiKit.heading(r.floor_data()["name"], 48))
	var q: VBoxContainer = UiKit.card(v)
	q.get_parent().name = "TargetCard"
	q.add_child(UiKit.fact("Target", UiKit.ac(r.quota())))
	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size.y = 26
	bar.show_percentage = false
	bar.max_value = r.quota()
	bar.value = r.floor_banked
	q.add_child(bar)
	q.add_child(UiKit.fact("Banked so far", UiKit.ac(r.floor_banked), UiKit.GREEN if r.quota_met() else UiKit.NIXIE))
	if r.quota_met():
		q.add_child(UiKit.label("Target reached", 24, UiKit.GREEN))
	var c: VBoxContainer = UiKit.card(v)
	c.add_child(UiKit.fact("Credits this run", UiKit.ac(r.ledger), UiKit.NIXIE))
	c.add_child(UiKit.fact("Drops left", str(r.drops_left)))
	var f: HBoxContainer = UiKit.fact("Time left", "%.1f s" % float(r.floor_data()["fuse_s"]))
	_fuse = f.get_child(1)
	c.add_child(f)
	if not r.relics.is_empty():
		var names: Array[String] = []
		for id: String in r.relics:
			names.append(app.cfg.section("relics")[id]["name"])
		var list: Label = UiKit.label("Relics: " + ", ".join(names), 22, UiKit.MUTED, true)
		list.max_lines_visible = 2
		list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(list)
	if r.state == RunState.CHOOSE_ORB:
		_build_aim(v)
	v.add_child(UiKit.spacer())
	v.add_child(UiKit.button("Pause", app.open_pause))


func _build_picker(parent: Node, r: RunState) -> void:
	first_focus = "Launch"
	var v: VBoxContainer = UiKit.column(14)
	v.custom_minimum_size.x = 540
	parent.add_child(v)
	v.add_child(UiKit.heading("Choose an orb", 40))
	var list: VBoxContainer = UiKit.column(12)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad: MarginContainer = MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(pad)
	pad.add_child(list)
	v.add_child(scroll)
	if int(r.last_drop.get("stepped_in", 0)) > 0:
		var news: Label = UiKit.label("A free brass orb took its place.", 24, UiKit.GREEN, true)
		news.name = "SteppedIn"
		v.add_child(news)
		v.move_child(news, 1)
	# The ones that can be dropped come first.
	var resting: Array[OwnedOrb] = r.hopper.filter(func(o: OwnedOrb) -> bool: return r.locked.has(o.id))
	for o: OwnedOrb in r.usable_orbs() + resting:
		var locked: bool = r.locked.has(o.id)
		var note: String = "Starts at %s" % UiKit.ac(roundi(Formulas.base_yield(app.cfg, o.value) * r.start_mult(o.id)))
		if r.carried.has(o.id):
			note += ", carrying x%.2f" % float(r.carried[o.id])
		if locked:
			note = "Safe. Back in play next floor."
		var b: Button = orb_button(o.to_dict(), o.id, _pick.bind(o.id), note, locked)
		b.toggle_mode = true
		b.button_pressed = o.id == selected
		list.add_child(b)
	if not app.board.aim().is_empty() and app.needs_aim_hint() and app.tutorial == null:
		_hint = UiKit.label("Move the launcher or drag the arrow first. Every spot bounces differently.", 24, UiKit.GOLD, true)
		v.add_child(_hint)
	if r.belt.has("foam") or r.foam_armed:
		v.add_child(UiKit.button("Shatter-Foam ready" if r.foam_armed else "Use Shatter-Foam Coat", func() -> void: app.act(r.arm_foam()), "Foam", "armed" if r.foam_armed else ""))
	if r.quota_met():
		v.add_child(UiKit.button("Finish the floor", func() -> void: app.act(r.finish_floor()), "Finish"))
	if app.cfg == r.cfg and int(r.floor_data().get("risk_pegs", 0)) > 0:
		hint(v, "risk_peg", "Red risk pegs double the drop, but one hit in seven or so shatters the orb.")
	if not r.belt.is_empty():
		hint(v, "belt", "You have belt items. Their buttons appear during a drop, or here if they are used before one.")
	if not r.carried.is_empty():
		hint(v, "carrying", "This orb carries its multiplier into the next drop. Lose it, or miss the target, and that is gone too.")
	_go = UiKit.primary(UiKit.button("Launch", app.board.request_launch))
	_go.add_theme_font_size_override("font_size", 40)
	_go.custom_minimum_size.y = 104
	v.add_child(_go)
	app.device_changed.connect(_name_launch)
	_name_launch()


func _name_launch() -> void:
	_go.text = "Launch   (%s)" % Controls.keys("launch", app.using_pad)


## The same four settings as on the launcher, as sliders for small changes.
func _build_aim(parent: Node) -> void:
	if app.board.aim().is_empty():
		return
	var c: VBoxContainer = UiKit.card(parent)
	c.add_theme_constant_override("separation", 6)
	c.add_child(UiKit.label("Fine tuning", 24, UiKit.MUTED))
	var limits: Dictionary = app.board.aim_limits()
	for row: Array in [["x", "Move", 0.1], ["angle", "Aim", 1.0], ["speed", "Power", 0.25], ["spin", "Spin", 1.0]]:
		var key: String = row[0]
		var h: HBoxContainer = UiKit.row(14)
		var name_label: Label = UiKit.label(row[1], 24)
		name_label.custom_minimum_size.x = 110
		var bar: HSlider = HSlider.new()
		bar.name = "aim_" + key
		bar.min_value = limits[key][0]
		bar.max_value = limits[key][1]
		bar.step = row[2]
		bar.custom_minimum_size.y = 40
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value: Label = UiKit.number("", 24)
		value.custom_minimum_size.x = 84
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for n: Control in [name_label, bar, value]:
			h.add_child(n)
		c.add_child(h)
		_sliders[key] = [bar, value]
		bar.value_changed.connect(func(to: float) -> void: app.board.set_aim({key: to}))
	app.board.aim_changed.connect(_show_aim)


func _show_aim() -> void:
	var a: Dictionary = app.board.aim()
	if a.is_empty():
		return
	if app.needs_aim_hint() and (absf(a["x"] - _aim_start["x"]) > 0.3 or absf(a["angle"] - _aim_start["angle"]) > 3.0):
		app.mark_seen("aim")
		if _hint != null:
			_hint.hide()
	for key: String in _sliders:
		(_sliders[key][0] as HSlider).set_value_no_signal(a[key])
		(_sliders[key][1] as Label).text = ("%+.0f" if key in ["angle", "spin"] else "%.1f") % float(a[key])


func _pick(id: String) -> void:
	_last_pick = id
	app.refresh()


func _build_dropping(parent: Node, r: RunState) -> void:
	var v: VBoxContainer = UiKit.column(18)
	v.custom_minimum_size.x = 540
	parent.add_child(v)
	var y: VBoxContainer = UiKit.card(v, 0, UiKit.BRASS)
	y.get_parent().name = "ValueCard"
	_live_title = UiKit.label("If it lands now", 24, UiKit.MUTED, true)
	y.add_child(_live_title)
	_live = UiKit.number(UiKit.ac(r.live_yield([{}])), 64)
	y.add_child(_live)
	var o: OwnedOrb = r.orb_by_id(selected)
	var c: VBoxContainer = UiKit.card(v)
	c.add_child(UiKit.label("Orb at risk", 24, UiKit.RED))
	c.add_child(orb_row(o.to_dict()))
	if r.carried.has(o.id):
		c.add_child(UiKit.label("Carrying x%.2f" % float(r.carried[o.id]), 24, UiKit.AMBER))
	for id: String in r.belt:
		var item: Dictionary = app.cfg.section("consumables")[id]
		if item["timing"] == "drop" and not _usable.has(id):
			_usable.append(id)
			v.add_child(UiKit.button("%d: %s (%d)" % [_usable.size(), item["name"], r.belt.count(id)], _use.bind(id), id))
	v.add_child(UiKit.spacer())
	_build_nudges(v, r)


## Shown only while the orb falls, when it can be used.
func _build_nudges(parent: Node, r: RunState) -> void:
	var c: VBoxContainer = UiKit.card(parent, 0, UiKit.BRASS)
	var f: HBoxContainer = UiKit.fact("Nudges left", str(r.spec_for(selected).nudges), UiKit.NIXIE)
	_nudges = f.get_child(1)
	c.add_child(f)
	c.add_child(UiKit.label("Push the falling orb a little.", 24, UiKit.MUTED, true))
	var h: HBoxContainer = UiKit.row(12)
	c.add_child(h)
	var ways: Array[Array] = [["nudge_left", "←", Vector2.LEFT], ["nudge_up", "↑", Vector2.UP], ["nudge_right", "→", Vector2.RIGHT]]
	var name_keys: Callable = func() -> void:
		for i: int in ways.size():
			(h.get_child(i) as Button).text = "%s  %s" % [ways[i][1], Controls.keys(ways[i][0], app.using_pad)]
	for way: Array in ways:
		var b: Button = UiKit.button("", app.nudge.bind(way[2]), way[0])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 72
		h.add_child(b)
	name_keys.call()
	app.device_changed.connect(name_keys)


## The drop is settled; say how it ended while the board is still up.
func show_landed() -> void:
	var r: RunState = app.run()
	if _live == null:
		return
	if r.state == RunState.DECISION:
		_live_title.text = "Into the chute"
		_live.text = UiKit.ac(r.decision["bank"])
	else:
		_live_title.text = drop_line(app.cfg, r.last_drop)
		_live.text = UiKit.ac(r.last_drop["banked"])


func _use(id: String) -> void:
	var r: RunState = app.run()
	if r.state != RunState.DROPPING:
		return
	var useless: String = app.board.item_block(id)
	if useless != "":
		app.toast(useless.left(1).to_upper() + useless.substr(1) + ".")
		return
	var why: String = r.use_in_drop(id)
	app.session.commit(why)
	if why != "":
		app.toast(why)
		return
	app.refresh()
	app.board.use_consumable(id, app.cfg.section("consumables")[id])


func _on_live(live: Dictionary) -> void:
	_live.text = UiKit.ac(app.run().live_yield(live["pieces"]))
	_fuse.text = "%.1f s" % float(live["fuse_left_s"])
	_nudges.text = str(live["nudges_left"])


## Before the buttons see it, so that the arrow keys nudge instead of moving focus.
func _input(event: InputEvent) -> void:
	if app.run() != null and app.run().state == RunState.CHOOSE_ORB and not app.is_blocked() and event.is_action_pressed("launch"):
		get_viewport().set_input_as_handled()
		app.board.request_launch()
		return
	if app.run() == null or app.run().state != RunState.DROPPING or app.has_overlay():
		return
	for pair: Array in [["nudge_left", Vector2.LEFT], ["nudge_right", Vector2.RIGHT], ["nudge_up", Vector2.UP]]:
		if event.is_action_pressed(pair[0]):
			app.nudge(pair[1])
			get_viewport().set_input_as_handled()
			return
	for i: int in _usable.size():
		if event.is_action_pressed("belt_%d" % (i + 1)):
			get_viewport().set_input_as_handled()
			_use(_usable[i])
			return


func _build_decision(parent: Node, r: RunState) -> void:
	first_focus = "Bank"
	var d: Dictionary = r.decision
	var o: OwnedOrb = r.orb_by_id(d["orb_id"])
	var v: VBoxContainer = UiKit.column(24)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(v)
	v.add_child(UiKit.heading("In the chute", 56))
	v.add_child(orb_row(o.to_dict()))
	var h: HBoxContainer = UiKit.row(28)
	v.add_child(h)
	var after: int = r.floor_banked + int(d["bank"])
	var b: VBoxContainer = _option(h, UiKit.GREEN)
	b.get_parent().name = "BankCard"
	b.add_child(UiKit.heading("Bank it", 44, UiKit.GREEN))
	b.add_child(UiKit.number("+" + UiKit.ac(d["bank"]), 48, UiKit.GREEN))
	b.add_child(UiKit.fact("Floor total after", "%s of %s" % [after, UiKit.ac(r.quota())], UiKit.GREEN if after >= r.quota() else UiKit.IVORY))
	b.add_child(UiKit.label(bank_text(r, o), 24, UiKit.IVORY, true))
	b.add_child(UiKit.spacer())
	b.add_child(UiKit.button("Bank " + UiKit.ac(d["bank"]), func() -> void: app.act(r.bank()), "Bank"))
	var block: String = r.risk_block()
	var k: VBoxContainer = _option(h, UiKit.RED if block == "" else UiKit.BRASS_DIM)
	k.get_parent().name = "RiskCard"
	k.add_child(UiKit.heading("Risk it", 44, UiKit.AMBER))
	k.add_child(UiKit.number("x%.2f next drop" % float(d["carry"]), 48, UiKit.AMBER))
	k.add_child(UiKit.fact("Next drop starts at", UiKit.ac(d["next_base"]), UiKit.AMBER))
	k.add_child(UiKit.fact("Banked now", UiKit.ac(0)))
	if int(d["flat"]) > 0:
		k.add_child(UiKit.label("Only the multiplier carries over. The %s in flat credits from this drop is given up." % UiKit.ac(d["flat"]), 24, UiKit.IVORY, true))
	else:
		k.add_child(UiKit.label("Only the multiplier carries over. Flat credits from a drop never do.", 24, UiKit.IVORY, true))
	var paid: int = Formulas.shards(app.cfg, o, "furnace")
	k.add_child(UiKit.label("Lose the next drop, or miss the target, and you lose the orb (worth %s) and everything it carries.%s" % [UiKit.ac(o.value), " You would get about %d shards." % paid if paid > 0 else ""], 24, UiKit.RED, true))
	k.add_child(UiKit.spacer())
	if block != "":
		k.add_child(UiKit.label("Not possible: %s." % block, 24, UiKit.MUTED, true))
	k.add_child(UiKit.button("Risk the orb", func() -> void: app.act(r.risk()), "Risk", block))


## What banking means for the orb. A free one only comes back in runs without refills.
static func bank_text(r: RunState, o: OwnedOrb) -> String:
	var text: String = "The orb is safe. It sits out the rest of this floor and is back on the next one."
	if o.loaner and r.terms["refill"]:
		text = "The orb has done its work."
	return text + (" A free brass orb takes its place." if r.is_replaced(o.id) else "")


func _option(parent: Node, border: Color) -> VBoxContainer:
	var c: VBoxContainer = UiKit.card(parent, 0, border)
	(c.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(c.get_parent() as Control).custom_minimum_size.y = 620
	return c
