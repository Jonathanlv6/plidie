class_name TitleScreen
extends Screen


func build() -> void:
	add_child(TitlePoster.new())
	var h: HBoxContainer = UiKit.row(80)
	add_child(h)
	var left: VBoxContainer = UiKit.column(18)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.custom_minimum_size.x = 640
	h.add_child(left)
	left.add_child(UiKit.heading(String(ProjectSettings.get_setting("application/config/name")).to_upper(), 104))
	left.add_child(UiKit.label("Get the orb out before the furnace does.", 30, UiKit.MUTED))
	left.add_child(UiKit.label("", 10))
	if app.run() != null:
		left.add_child(UiKit.button("Continue run (floor %d)" % (app.run().floor_index + 1), app.go.bind("run"), "Continue"))
	elif not app.session.profile.tutorial_done:
		# The first time, playing starts with the guided run.
		left.add_child(UiKit.button("Play", app.open_tutorial, "Play"))
	else:
		left.add_child(UiKit.button("New run", app.go.bind("loadout"), "NewRun"))
	if app.run() != null or app.session.profile.tutorial_done:
		left.add_child(UiKit.button("Tutorial" if app.session.profile.tutorial_saved.is_empty() else "Continue the tutorial", app.open_tutorial, "Tutorial"))
	left.add_child(UiKit.button("Collection", app.go.bind("collection")))
	left.add_child(UiKit.button("Settings", app.open_settings))
	left.add_child(UiKit.button("Quit", app.quit_game))
	h.add_child(UiKit.spacer())
	var side: VBoxContainer = UiKit.column()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(side)
	var p: Profile = app.session.profile
	var c: VBoxContainer = UiKit.card(side, 560)
	c.add_child(UiKit.heading("What you own", 36))
	c.add_child(UiKit.fact("Credits", UiKit.ac(p.credits), UiKit.NIXIE))
	c.add_child(UiKit.fact("Shards", str(p.shards), UiKit.NIXIE))
	c.add_child(UiKit.fact("Orbs", str(p.vault.size())))
	c.add_child(UiKit.fact("Runs won", "%d of %d" % [p.runs_won, p.runs_started]))
	c.add_child(UiKit.fact("Best run", UiKit.ac(p.best_net)))
