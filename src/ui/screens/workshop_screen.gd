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


## Pick the peg to change on a map of the board.
func _place(mode: String, index: int) -> void:
	var r: RunState = app.run()
	var pegs: Dictionary = app.cfg.section("pegs")
	var new_peg: String = "" if mode == "remove" else r.workshop["draft" if mode == "draft" else "pegs"][index]
	var blocked: Dictionary = {}
	var prices: Dictionary = {}
	for socket: String in r.sockets:
		var now: String = r.sockets[socket]
		prices[socket] = 0 if mode == "draft" else Workshop.cost(r, "remove" if mode == "remove" else Workshop.service_for(r, socket))
		if now == "" and (mode == "remove" or not r.capabilities.has("peg_add")):
			blocked[socket] = "There is no peg here."
		elif mode != "remove" and now == new_peg:
			blocked[socket] = "That peg is already here."
		elif r.ledger < int(prices[socket]):
			blocked[socket] = "You can't pay for this one."
	var choose: Callable = func(socket: String) -> void:
		var why: String
		match mode:
			"draft": why = Workshop.take_draft(r, index, socket)
			"buy": why = Workshop.buy_peg(r, index, socket)
			_: why = Workshop.remove_peg(r, socket)
		if why == "":
			app.close_overlay()
		app.act(why)
	var title: String = "Remove which peg?" if mode == "remove" else "Place the " + pegs[new_peg]["name"]
	app.open_overlay(title, func(col: VBoxContainer) -> void:
		var h: HBoxContainer = UiKit.row(32)
		col.add_child(h)
		var next_floor: Dictionary = app.cfg.floors()[mini(r.floor_index + 1, app.cfg.floor_count() - 1)]
		var map: BoardMap = BoardMap.make(r.sockets, blocked, int(next_floor["risk_pegs"]))
		h.add_child(map)
		var side: VBoxContainer = UiKit.column(14)
		side.custom_minimum_size.x = 480
		h.add_child(side)
		var spot: Label = UiKit.heading("", 36)
		var price: Label = UiKit.number("", 30)
		var note: Label = UiKit.label("", 24, UiKit.RED, true)
		var now_text: Label = UiKit.label("", 24, UiKit.IVORY, true)
		for l: Label in [spot, now_text]:
			side.add_child(l)
		if new_peg != "":
			side.add_child(UiKit.label("New: %s. %s" % [pegs[new_peg]["name"], pegs[new_peg]["text"]], 24, UiKit.GOLD, true))
		side.add_child(price)
		side.add_child(note)
		var look: Callable = func(socket: String) -> void:
			var now: String = r.sockets[socket]
			spot.text = "Peg " + socket.to_upper()
			now_text.text = "Now: %s. %s" % [pegs[now]["name"], pegs[now]["text"]] if now != "" else "Now: an open stud."
			price.text = "Free" if int(prices[socket]) == 0 else UiKit.ac(prices[socket])
			note.text = blocked.get(socket, "")
		map.looked_at.connect(look)
		map.picked.connect(choose)
		# Studs the board data gives no place to.
		var places: Dictionary = BoardMap.places()
		var loose: GridContainer = GridContainer.new()
		loose.columns = 4
		for socket: String in r.sockets:
			if not places.has(socket):
				var b: Button = UiKit.with_sound(UiKit.button(socket.to_upper(), choose.bind(socket), socket, blocked.get(socket, "")), "ui_buy")
				b.custom_minimum_size.x = 100
				b.focus_entered.connect(look.bind(socket))
				loose.add_child(b)
		if loose.get_child_count() > 0:
			side.add_child(UiKit.label("Open studs", 24, UiKit.MUTED))
			side.add_child(loose)
		side.add_child(UiKit.spacer())
		side.add_child(UiKit.label("The map shows the next floor. Its red risk pegs belong to the cabinet and can't be changed.", 22, UiKit.MUTED, true))
		side.add_child(UiKit.with_sound(UiKit.button("Cancel", app.close_overlay), "ui_back"))
		look.call(r.sockets.keys()[0]), app.close_overlay, 1290)


func _leave() -> void:
	var r: RunState = app.run()
	if r.workshop["draft_done"]:
		app.act(r.leave_workshop())
		return
	app.confirm("Leave the free peg?", "You have not picked your free peg. It will be gone once you leave.", "Leave without it",
			func() -> void: app.act(r.leave_workshop()))
