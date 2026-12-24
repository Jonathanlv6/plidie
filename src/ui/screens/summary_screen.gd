class_name SummaryScreen
extends Screen


func build() -> void:
	var s: Dictionary = app.run().summary
	first_focus = "Done"
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	var tone: Color = UiKit.GREEN if s["won"] else UiKit.RED
	var c: VBoxContainer = UiKit.card(center, 900, tone)
	var title: String = "Run lost"
	if s["won"]:
		title = "Cabinet cleared" if s["reason"] == "cleared" else "You got out"
	c.add_child(UiKit.heading(title, 64, tone))
	c.add_child(UiKit.label("Reached floor %d of %d" % [s["floor"], app.cfg.floor_count()], 26, UiKit.MUTED))
	c.add_child(UiKit.fact("Banked", UiKit.ac(s["banked"])))
	c.add_child(UiKit.fact("Spent in the workshop", UiKit.ac(-int(s["spent"]))))
	c.add_child(UiKit.fact("Fines", UiKit.ac(-int(s["fined"]))))
	c.add_child(UiKit.fact("Heat tax", UiKit.ac(-int(s["tax"]))))
	c.add_child(UiKit.fact("Credits taken home", UiKit.ac(s["net"]), UiKit.NIXIE))
	c.add_child(UiKit.fact("Shards from lost orbs", str(s["shards"]), UiKit.NIXIE))
	c.add_child(UiKit.fact("Own orbs kept", str(s["orbs_kept"]), UiKit.GREEN))
	c.add_child(UiKit.fact("Own orbs lost", str(s["orbs_lost"]), UiKit.RED if int(s["orbs_lost"]) > 0 else UiKit.IVORY))
	c.add_child(UiKit.button("Return to the vault", func() -> void:
		var why: String = app.session.close_run()
		if why != "":
			app.toast(why)
		app.go("title"), "Done"))
