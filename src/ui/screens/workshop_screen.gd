class_name WorkshopScreen
extends Screen


func build() -> void:
	var r: RunState = app.run()
	var w: Dictionary = r.workshop
	first_focus = "draft0"
	var v: VBoxContainer = UiKit.column(16)
	add_child(v)
	header(v, "Workshop", UiKit.ac(r.ledger))
	v.add_child(UiKit.label("Spending here never undoes quota progress. It does lower what you take home.", 24, UiKit.MUTED, true))
	var h: HBoxContainer = UiKit.row(24)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var a: VBoxContainer = _section(h, "Free peg: pick one" if not w["draft_done"] else "Free peg: done")
	for i: int in w["draft"].size():
		var id: String = w["draft"][i]
		_offer(a, app.cfg.section("pegs")[id], "Free", "draft%d" % i, _place.bind("draft", i), w["draft_done"])
	var b: VBoxContainer = _section(h, "Pegs for sale")
	var swap: int = Workshop.cost(r, "swap")
	for i: int in w["pegs"].size():
		var id: String = w["pegs"][i]
		_offer(b, {} if id == "" else app.cfg.section("pegs")[id], UiKit.ac(swap), "peg%d" % i, _place.bind("buy", i), id == "" or r.ledger < swap)
	var c: VBoxContainer = _section(h, "Relics %d/%d" % [r.relics.size(), app.cfg.whole("workshop", "relic_max")])
	_items(c, r, "relics", r.relics.size() >= app.cfg.whole("workshop", "relic_max"))
	var d: VBoxContainer = _section(h, "Belt %d/%d" % [r.belt.size(), app.cfg.whole("workshop", "consumable_max")])
	_items(d, r, "consumables", r.belt.size() >= app.cfg.whole("workshop", "consumable_max"))
	var foot: HBoxContainer = UiKit.row()
	v.add_child(foot)
	var reroll: int = Workshop.cost(r, "reroll")
	foot.add_child(UiKit.with_sound(UiKit.button("New stock (%s)" % UiKit.ac(reroll), func() -> void: app.act(Workshop.reroll(r)), "Reroll", "" if r.ledger >= reroll else "poor"), "ui_buy"))
	if r.capabilities.has("peg_remove"):
		var remove: int = Workshop.cost(r, "remove")
		foot.add_child(UiKit.button("Remove a peg (%s)" % UiKit.ac(remove), _place.bind("remove", 0), "Remove", "" if r.ledger >= remove else "poor"))
	foot.add_child(UiKit.spacer())
	foot.add_child(UiKit.button("Leave the workshop", _leave, "Leave"))
	if w["draft_done"]:
		first_focus = "Leave"


func _section(parent: Node, title: String) -> VBoxContainer:
	var c: VBoxContainer = UiKit.card(parent)
	(c.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(c.get_parent() as Control).size_flags_stretch_ratio = 1.0
	(c.get_parent() as Control).custom_minimum_size.x = 380
	c.add_child(UiKit.heading(title, 30))
	return c


func _offer(parent: Node, item: Dictionary, price: String, id: String, action: Callable, block: bool) -> void:
	if item.is_empty():
		parent.add_child(UiKit.label("Sold", 24, UiKit.MUTED))
		return
	var b: Button = UiKit.button("", action, id, "blocked" if block else "")
	b.custom_minimum_size.y = 200
	var v: VBoxContainer = UiKit.column(4)
	v.add_child(UiKit.label(item["name"], 25, UiKit.GOLD))
	var text: Label = UiKit.label(item["text"], 22, UiKit.IVORY, true)
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(text)
	v.add_child(UiKit.number(price, 24))
	if block:
		v.modulate.a = 0.55
	UiKit.fill_button(b, v)
	if id.begins_with("relics") or id.begins_with("consumables"):
		UiKit.with_sound(b, "ui_buy")
	parent.add_child(b)


func _items(parent: Node, r: RunState, kind: String, full: bool) -> void:
	for i: int in r.workshop[kind].size():
		var id: String = r.workshop[kind][i]
		var item: Dictionary = {} if id == "" else app.cfg.section(kind)[id]
		var price: int = int(item.get("cost", 0))
		var buy: Callable = func() -> void:
			app.act(Workshop.buy_relic(r, i) if kind == "relics" else Workshop.buy_consumable(r, i))
		_offer(parent, item, UiKit.ac(price), "%s%d" % [kind, i], buy, full or r.ledger < price)


## Pick the socket for a peg, or the peg to remove.
func _place(mode: String, index: int) -> void:
	var r: RunState = app.run()
	var pegs: Dictionary = app.cfg.section("pegs")
	var new_peg: String = "" if mode == "remove" else r.workshop["draft" if mode == "draft" else "pegs"][index]
	var title: String = "Remove which peg?" if mode == "remove" else "Place the " + pegs[new_peg]["name"]
	app.open_overlay(title, func(col: VBoxContainer) -> void:
		var grid: GridContainer = GridContainer.new()
		grid.columns = 4
		for socket: String in r.sockets:
			var now: String = r.sockets[socket]
			var note: String = pegs[now]["name"] if now != "" else "Open stud"
			var price: int = 0 if mode == "draft" else Workshop.cost(r, "remove" if mode == "remove" else Workshop.service_for(r, socket))
			var block: bool = r.ledger < price or (now == "" if mode == "remove" else now == new_peg)
			if now == "" and not r.capabilities.has("peg_add"):
				block = true
			var b: Button = UiKit.button("%s\n%s" % [socket.to_upper(), note], func() -> void:
				var why: String
				match mode:
					"draft": why = Workshop.take_draft(r, index, socket)
					"buy": why = Workshop.buy_peg(r, index, socket)
					_: why = Workshop.remove_peg(r, socket)
				if why == "":
					app.close_overlay()
				app.act(why), socket, "blocked" if block else "")
			UiKit.with_sound(b, "ui_buy")
			if price > 0:
				b.text += "\n" + UiKit.ac(price)
			b.custom_minimum_size = Vector2(300, 116)
			b.add_theme_font_size_override("font_size", 22)
			grid.add_child(b)
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(1290, 640)
		scroll.follow_focus = true
		var pad: MarginContainer = MarginContainer.new()
		for side: String in ["left", "right", "top", "bottom"]:
			pad.add_theme_constant_override("margin_" + side, 10)
		pad.add_child(grid)
		scroll.add_child(pad)
		col.add_child(scroll)
		col.add_child(UiKit.with_sound(UiKit.button("Cancel", app.close_overlay), "ui_back")), app.close_overlay, 1340)


func _leave() -> void:
	var r: RunState = app.run()
	if r.workshop["draft_done"]:
		app.act(r.leave_workshop())
		return
	app.confirm("Leave the free peg?", "You have not picked your free peg. It will be gone once you leave.", "Leave without it",
			func() -> void: app.act(r.leave_workshop()))
