class_name DescendScreen
extends Screen


func build() -> void:
	var r: RunState = app.run()
	var next: Dictionary = app.cfg.floors()[r.floor_index + 1]
	var tax: int = Formulas.heat_tax(app.cfg, r.ledger)
	first_focus = "Extract"
	var v: VBoxContainer = UiKit.column(28)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	v.add_child(UiKit.heading("Extract or descend?", 64))
	var h: HBoxContainer = UiKit.row(32)
	v.add_child(h)
	var a: VBoxContainer = _option(h, UiKit.GREEN)
	a.add_child(UiKit.heading("Extract", 44, UiKit.GREEN))
	a.add_child(UiKit.number(UiKit.ac(r.ledger - tax), 48, UiKit.GREEN))
	a.add_child(UiKit.fact("Run credits", UiKit.ac(r.ledger)))
	a.add_child(UiKit.fact("Heat tax", UiKit.ac(-tax)))
	a.add_child(UiKit.fact("Orbs going home", str(r.hopper.size())))
	a.add_child(UiKit.label("The run ends here as a success.", 24, UiKit.IVORY, true))
	if not r.carried.is_empty():
		a.add_child(UiKit.label("%d of your orbs carry risked value. The orbs come home, but that value is given up." % r.carried.size(), 24, UiKit.RED, true))
	a.add_child(UiKit.spacer())
	a.add_child(UiKit.button("Extract with " + UiKit.ac(r.ledger - tax), func() -> void: app.act(r.extract()), "Extract"))
	var b: VBoxContainer = _option(h, UiKit.AMBER)
	b.add_child(UiKit.heading("Descend", 44, UiKit.AMBER))
	b.add_child(UiKit.number("Floor %d: %s" % [r.floor_index + 2, next["name"]], 40, UiKit.AMBER))
	b.add_child(UiKit.fact("Quota", UiKit.ac(int(next["quota"]))))
	b.add_child(UiKit.fact("Drops", str(int(next["drops"]))))
	b.add_child(UiKit.fact("Fuse", "%.1f s" % float(next["fuse_s"])))
	b.add_child(UiKit.label("Your %s stays in the run. Miss the quota and you are fined a quarter of what you bank on that floor, and the run ends." % UiKit.ac(r.ledger), 24, UiKit.IVORY, true))
	b.add_child(UiKit.spacer())
	if r.hopper.is_empty():
		b.add_child(UiKit.label("You have no orbs left to drop.", 24, UiKit.RED))
	b.add_child(UiKit.button("Descend with %d orbs" % r.hopper.size(), func() -> void: app.act(r.descend()), "Descend", "empty" if r.hopper.is_empty() else ""))


func _option(parent: Node, border: Color) -> VBoxContainer:
	var c: VBoxContainer = UiKit.card(parent, 0, border)
	(c.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(c.get_parent() as Control).custom_minimum_size.y = 600
	return c
