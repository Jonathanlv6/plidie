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
	c.add_child(UiKit.heading("Floor cleared" if f["cleared"] else "Quota missed", 64, tone))
	if f["reason"] == "no usable orbs":
		c.add_child(UiKit.label("You ran out of orbs to drop, so the floor ended early.", 24, UiKit.MUTED, true))
	var last: Dictionary = r.last_drop
	if not last.is_empty():
		c.add_child(UiKit.label(_last_line(last), 24, UiKit.MUTED, true))
	c.add_child(UiKit.fact("Banked on this floor", UiKit.ac(f["banked"]), tone))
	c.add_child(UiKit.fact("Quota", UiKit.ac(f["quota"])))
	if int(f["fine"]) > 0:
		c.add_child(UiKit.fact("Fine", UiKit.ac(-int(f["fine"])), UiKit.RED))
	c.add_child(UiKit.fact("Run credits", UiKit.ac(r.ledger), UiKit.NIXIE))
	for o: Dictionary in f["forfeited"]:
		c.add_child(UiKit.label("Lost with its risked value: %s, worth %s" % [orb_title(app.cfg, o), UiKit.ac(o["value"])], 24, UiKit.RED, true))
	var next: String = "Go to the workshop"
	if not f["cleared"] or r.is_final_floor():
		next = "See the run summary"
	c.add_child(UiKit.button(next, func() -> void: app.act(r.acknowledge_floor()), "Next"))


func _last_line(d: Dictionary) -> String:
	var who: String = orb_title(app.cfg, d["orb"])
	match d["outcome"]:
		"split": return "Last drop: %s split. %d of %d pieces got out for %s." % [who, d["split_saved"], d["split"], UiKit.ac(d["banked"])]
		"shattered": return "Last drop: %s shattered. You got %d shards." % [who, d["shards"]]
		"incinerated":
			if float(d["miss_distance_mm"]) >= 0.0:
				return "Last drop: %s burned, %.1f mm from the chute. You got %d shards." % [who, d["miss_distance_mm"], d["shards"]]
			return "Last drop: %s burned. You got %d shards." % [who, d["shards"]]
		"bypass": return "Last drop: %s left by the side bypass for %s." % [who, UiKit.ac(d["banked"])]
		"aborted": return "Last drop: %s was pulled out safely for 0 AC." % who
	return "Last drop: %s banked %s." % [who, UiKit.ac(d["banked"])] if int(d["banked"]) > 0 else "Last drop: %s kept its value at risk." % who
