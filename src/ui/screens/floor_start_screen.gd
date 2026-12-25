class_name FloorStartScreen
extends Screen


func build() -> void:
	var r: RunState = app.run()
	var f: Dictionary = r.floor_data()
	first_focus = "Begin"
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	var c: VBoxContainer = UiKit.card(center, 860, UiKit.BRASS)
	c.add_child(UiKit.label("Floor %d of %d" % [r.floor_index + 1, app.cfg.floor_count()], 28, UiKit.MUTED))
	c.add_child(UiKit.heading(f["name"], 72))
	c.add_child(UiKit.fact("Target to bank", UiKit.ac(r.quota()), UiKit.NIXIE))
	c.add_child(UiKit.fact("Drops", str(r.drops_left)))
	c.add_child(UiKit.fact("Time per drop", "%.1f s" % float(f["fuse_s"])))
	c.add_child(UiKit.fact("Orbs loaded", str(r.hopper.size())))
	if r.terms["refill"]:
		c.add_child(UiKit.label("Free brass orbs take the place of lost and banked ones, so you always have at least %d to drop." % r.terms["top_up"], 24, UiKit.IVORY, true))
	if not r.carried.is_empty():
		c.add_child(UiKit.fact("Orbs carrying risked value", str(r.carried.size()), UiKit.AMBER))
	c.add_child(UiKit.label("Miss the target and the run ends. A quarter of this floor's credits are fined, and orbs carrying risked value are lost.", 24, UiKit.MUTED, true))
	c.add_child(UiKit.button("Begin", func() -> void: app.act(r.begin_floor())))
