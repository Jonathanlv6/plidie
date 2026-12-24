class_name FloorResultScreen
extends Screen


func build() -> void:
	var r: RunState = app.run()
	var f: Dictionary = r.floor_result
	first_focus = "Next"
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	var tone: Color = UiKit.GREEN if f["cleared"] else UiKit.RED
	var c: VBoxContainer = UiKit.card(center, 900, tone)
	c.add_child(UiKit.heading("Floor cleared" if f["cleared"] else "Target missed", 64, tone))
	if f["reason"] == "no usable orbs":
		c.add_child(UiKit.label("You ran out of orbs to drop, so the floor ended early.", 24, UiKit.MUTED, true))
	var last: Dictionary = r.last_drop
	if not last.is_empty():
		c.add_child(UiKit.label("Last drop: " + drop_line(app.cfg, last), 24, UiKit.MUTED, true))
	c.add_child(UiKit.fact("Banked on this floor", UiKit.ac(f["banked"]), tone))
	c.add_child(UiKit.fact("Target", UiKit.ac(f["quota"])))
	if int(f["fine"]) > 0:
		c.add_child(UiKit.fact("Fine", UiKit.ac(-int(f["fine"])), UiKit.RED))
	c.add_child(UiKit.fact("Credits this run", UiKit.ac(r.ledger), UiKit.NIXIE))
	for o: Dictionary in f["forfeited"]:
		c.add_child(UiKit.label("Lost with its risked value: %s, worth %s" % [orb_title(app.cfg, o), UiKit.ac(o["value"])], 24, UiKit.RED, true))
	var next: String = "Go to the workshop"
	if not f["cleared"] or r.is_final_floor():
		next = "See the run summary"
	c.add_child(UiKit.button(next, func() -> void: app.act(r.acknowledge_floor()), "Next"))
