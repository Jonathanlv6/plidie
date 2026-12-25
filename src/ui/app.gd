class_name App
extends Control
## Owns the session and the board, and shows the screen for the current state.

signal device_changed()

var cfg: RulesConfig
var session: GameSession
var settings: GameSettings
var board: BoardAdapter
## True while the player uses a gamepad, so that hints name the right buttons.
var using_pad: bool = false
## The guided practice run while it is being played.
var tutorial: Tutorial

var _layer: Control
var _coach: Control
var _overlay: Control
var _toast: PanelContainer
var _toast_text: Label
var _screen: Screen
var _page: String = "title"
var _overlays: Array[Dictionary] = []
## True while the app places the focus itself, which should be silent.
var _moving_focus: bool = false
## Hints on the current screen. They count as read once the player goes on.
var _hints: Array[String] = []
var _heard_banked: int = 0
var _heard_state: String = ""


## Tests pass their own save path, settings path and board.
func configure(save_path: String = "user://save.json", settings_path: String = "user://settings.cfg", with_board: BoardAdapter = null) -> void:
	cfg = RulesConfig.load_default()
	settings = GameSettings.new(settings_path)
	settings.load_file()
	session = GameSession.new(cfg, SaveStore.new(save_path))
	session.save_failed.connect(func(message: String) -> void: toast("Not saved: " + message))
	board = with_board if with_board != null else StageBoard.new(cfg)


func _ready() -> void:
	var broken: String = StageBoard.problem()
	if broken != "":
		_show_broken(broken)
		return
	if cfg == null:
		configure()
	Controls.install()
	get_tree().auto_accept_quit = false
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.color = UiKit.SLATE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_layer = _full_rect()
	_coach = _full_rect()
	_overlay = _full_rect()
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", UiKit.box(Color("3a2f1a"), UiKit.AMBER, 2, 18))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_text = UiKit.label("", 24, UiKit.GOLD)
	_toast.add_child(_toast_text)
	_toast.hide()
	add_child(_toast)
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void:
		if not _moving_focus:
			Sfx.play("ui_move"))
	board.launch_requested.connect(_on_launch_requested)
	board.drop_finished.connect(_on_drop_finished)
	settings.apply_sound()
	settings.apply_window()
	board.set_comfort(settings.screen_shake, settings.reduced_motion)
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.randomize()
	session.open(int(r.randi()) << 20 ^ int(r.randi()))
	if session.run != null and session.run.fit_sockets(board.sockets()):
		session.save()
	go("title")
	match session.load_status:
		SaveStore.RECOVERED: toast("The save was damaged. The last backup was loaded.")
		SaveStore.LOST: toast("The save could not be read. A new one was started, and the old files were kept.")
		SaveStore.NEWER: toast("This save is from a newer version of the game. Progress will not be saved.")
	if session.interrupted_drop:
		toast("The game closed during a drop, so that orb was lost.")
	# A player from before there was a tutorial is asked once.
	if not session.profile.tutorial_done and session.profile.tutorial_saved.is_empty() and (session.run != null or session.profile.runs_started > 0):
		_offer_tutorial()


## Without its board there is no game, so say so instead of starting.
func _show_broken(why: String) -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var c: VBoxContainer = UiKit.card(center, 900, UiKit.RED)
	c.add_child(UiKit.heading("The board can't be loaded", 48, UiKit.RED))
	c.add_child(UiKit.label("A game file is broken: %s. Install the game again. Your save has not been touched." % why, 26, UiKit.IVORY, true))
	var quit: Button = UiKit.button("Quit", get_tree().quit, "Quit")
	c.add_child(quit)
	quit.grab_focus()


func _full_rect() -> Control:
	var c: Control = Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _exit_tree() -> void:
	# Screens without a board leave it outside the tree, where nothing else frees it.
	if board != null and board.get_parent() == null:
		board.queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and session != null and is_inside_tree():
		quit_game()


func _input(event: InputEvent) -> void:
	var pad: bool = event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4)
	var other: bool = event is InputEventKey or event is InputEventMouseButton
	if (pad and not using_pad) or (other and using_pad):
		using_pad = pad
		device_changed.emit()


## Until the player has moved or aimed the launcher once, it asks for attention.
func needs_aim_hint() -> bool:
	return not session.profile.seen.has("aim")


func showing_hint(id: String) -> void:
	if not _hints.has(id):
		_hints.append(id)


func mark_seen(what: String) -> void:
	if not session.profile.seen.has(what):
		session.profile.seen.append(what)
		session.save()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and has_overlay():
		get_viewport().set_input_as_handled()
		Sfx.play("ui_back")
		_overlays[-1]["cancel"].call()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if run() != null and _page == "run" and not has_overlay():
			open_pause()
	elif event.is_action_pressed("ui_cancel") and _page in ["loadout", "collection"]:
		get_viewport().set_input_as_handled()
		Sfx.play("ui_back")
		go("title")


# --- Screens -----------------------------------------------------------------

func go(page: String) -> void:
	_page = page
	if page == "loadout":
		LoadoutScreen.reset(session)
	if run() != null:
		_heard_banked = run().total_banked
		_heard_state = run().state
	Sfx.track("game" if page == "run" else "hub")
	refresh()


func screen_name() -> String:
	return _screen.name if _screen != null else ""


## The run on screen: the practice run during the tutorial.
func run() -> RunState:
	return tutorial.practice.run if tutorial != null else session.run


func current_screen() -> Screen:
	return _screen


## True while an overlay or a tutorial message keeps input off the screen.
func is_blocked() -> bool:
	return has_overlay() or (tutorial != null and tutorial.holds())


## Keeps the focus off the screen while something in front of it has it.
func hold_screen(held: bool) -> void:
	if held:
		_screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	elif not has_overlay() and _screen.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED:
		_screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		_focus_in(_screen, _screen.first_focus)


## Rebuilds the current screen, keeping focus on the same button when it can.
func refresh() -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	var keep: String = String(focused.name) if focused != null and not has_overlay() else ""
	var old_hints: Array[String] = _hints.duplicate()
	var next: Screen = _make_screen()
	next.name = next.get_meta("screen_name")
	var same: bool = _screen != null and _screen.name == next.name
	if not same:
		for id: String in old_hints:
			mark_seen(id)
		_hints.clear()
	if board.get_parent() != null:
		board.get_parent().remove_child(board)
	if _screen != null:
		_layer.remove_child(_screen)
		_screen.queue_free()
	_screen = next
	_layer.add_child(next.setup(self))
	if is_blocked():
		_screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		return
	_focus_in(_screen, keep if same else _screen.first_focus)


func _make_screen() -> Screen:
	var s: Screen
	var id: String = _page
	if _page == "run" and run() != null:
		id = run().state
	match id:
		"loadout": s = LoadoutScreen.new()
		"collection": s = CollectionScreen.new()
		RunState.FLOOR_START: s = FloorStartScreen.new()
		RunState.CHOOSE_ORB, RunState.DROPPING, RunState.DECISION: s = PlayScreen.new()
		RunState.FLOOR_RESULT: s = FloorResultScreen.new()
		RunState.WORKSHOP: s = WorkshopScreen.new()
		RunState.EXTRACT_OR_DESCEND: s = DescendScreen.new()
		RunState.RUN_WON, RunState.RUN_LOST: s = SummaryScreen.new()
		_:
			id = "title"
			s = TitleScreen.new()
	s.set_meta("screen_name", id)
	return s


func _focus_in(root: Node, wanted: String) -> void:
	var target: Control = root.find_child(wanted, true, false) as Control if wanted != "" else null
	if target == null or target.focus_mode == Control.FOCUS_NONE:
		target = _first_focusable(root)
	if target != null:
		_moving_focus = true
		target.grab_focus()
		_moving_focus = false


func _first_focusable(n: Node) -> Control:
	for c: Node in n.get_children():
		if c is Control and not (c as Control).visible:
			continue
		if c is BaseButton and (c as Control).focus_mode == Control.FOCUS_ALL:
			return c
		var deep: Control = _first_focusable(c)
		if deep != null:
			return deep
	return null


## Runs a rules action: saves and redraws on success, explains a refusal.
func act(why: String) -> bool:
	if tutorial != null and why == "":
		tutorial.settle()
		store_tutorial()
	else:
		session.commit(why)
	if why != "":
		Sfx.play("ui_error")
		toast(why.left(1).to_upper() + why.substr(1) + ".")
		return false
	_play_changes()
	refresh()
	return true


## Sounds for what an action led to: credits banked, a floor or a run ending.
func _play_changes() -> void:
	var r: RunState = run()
	if r == null:
		return
	if r.total_banked > _heard_banked:
		Sfx.bank(r.total_banked - _heard_banked)
	_heard_banked = r.total_banked
	if r.state != _heard_state:
		match r.state:
			RunState.FLOOR_RESULT:
				if r.floor_result["cleared"]:
					Sfx.play("floor_cleared")
			RunState.RUN_WON: Sfx.play("run_won")
			RunState.RUN_LOST: Sfx.play("run_lost")
	_heard_state = r.state


func toast(text: String) -> void:
	if _toast == null:
		return
	_toast_text.text = text
	_toast.show()
	_toast.reset_size()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
	get_tree().create_timer(5.0).timeout.connect(func() -> void:
		if _toast_text.text == text:
			_toast.hide())


# --- Drops -------------------------------------------------------------------

func _on_launch_requested(launch: Dictionary) -> void:
	if run() == null or run().state != RunState.CHOOSE_ORB or is_blocked() or not _screen is PlayScreen:
		return
	var id: String = (_screen as PlayScreen).selected
	if tutorial != null:
		tutorial.before_launch()
	if act(run().launch(id, launch)):
		board.start_drop(run().spec_for(id))


## The player's nudge. A tutorial message may be waiting for a certain one.
func nudge(way: Vector2) -> void:
	if run() == null or run().state != RunState.DROPPING or has_overlay():
		return
	if tutorial == null or tutorial.nudge(way):
		board.nudge(way)


func _on_drop_finished(result: DropResult) -> void:
	if run() == null or run().state != RunState.DROPPING:
		return
	var why: String = run().resolve(result)
	if why != "":
		push_error("The board sent an unusable result: " + why)
		# The orb must not be lost to our own fault.
		var safe: DropResult = DropResult.new()
		safe.drop_id = int(run().drop["drop_id"])
		safe.orb_id = run().drop["orb_id"]
		safe.outcome = DropResult.ABORTED
		run().resolve(safe)
	# Settled and saved at once, so leaving now cannot change the outcome. The
	# board stays up for a moment so that the player sees how it ended.
	if tutorial != null:
		store_tutorial()
	else:
		session.commit("")
	if board.linger_s <= 0.0:
		_show_settled()
		return
	if _screen is PlayScreen:
		(_screen as PlayScreen).show_landed()
	get_tree().create_timer(board.linger_s).timeout.connect(_show_settled)


func _show_settled() -> void:
	if run() != null and _page == "run":
		if tutorial != null and run().state != RunState.DROPPING:
			tutorial.settle()
			store_tutorial()
		_play_changes()
		refresh()


# --- Tutorial ----------------------------------------------------------------

## Starts the tutorial, or goes on with one that was left halfway.
func open_tutorial() -> void:
	close_all_overlays()
	tutorial = Tutorial.make(self, session.profile.tutorial_saved)
	_coach.add_child(tutorial)
	store_tutorial()
	go("run")


## Written next to the player's run, which stays as it is.
func store_tutorial() -> void:
	session.profile.tutorial_saved = tutorial.practice.to_dict()
	session.save()


func _close_tutorial() -> void:
	board.cancel_drop()
	board.set_paused(false)
	_coach.remove_child(tutorial)
	tutorial.queue_free()
	tutorial = null


func _end_tutorial() -> void:
	close_all_overlays()
	_close_tutorial()
	session.profile.tutorial_done = true
	session.profile.tutorial_saved = {}
	session.save()


func ask_skip_tutorial() -> void:
	confirm("Skip the tutorial?", "You can play it any time from the title screen.", "Skip it", func() -> void:
		_end_tutorial()
		go("title" if session.run != null else "loadout"), "Keep going")


func finish_tutorial() -> void:
	if tutorial == null or has_overlay():
		return
	var again: bool = session.run != null
	mark_seen("aim")
	open_overlay("You're ready", func(col: VBoxContainer) -> void:
		col.add_child(UiKit.label("Aim, land in the chute, then bank or risk. Reach each floor's target to go on.", 28, UiKit.IVORY, true))
		col.add_child(UiKit.label("From here it counts: an orb the furnace gets is gone. Nothing from practice carries over.", 26, UiKit.MUTED, true))
		col.add_child(UiKit.primary(UiKit.button("Continue my run" if again else "Start my first run" if session.profile.runs_started == 0 else "Start a run", func() -> void:
			_end_tutorial()
			go("run" if again else "loadout"), "StartReal")))
		col.add_child(UiKit.button("Go to the title screen", func() -> void:
			_end_tutorial()
			go("title"), "ToTitle")), func() -> void: pass)


func _offer_tutorial() -> void:
	open_overlay("New: a short tutorial", func(col: VBoxContainer) -> void:
		var text: String = "Learn the game by playing for a few minutes. Practice costs you nothing."
		if session.run != null:
			text += " Your unfinished run will be waiting on the title screen."
		col.add_child(UiKit.label(text, 26, UiKit.IVORY, true))
		col.add_child(UiKit.primary(UiKit.button("Play the tutorial", open_tutorial, "PlayTutorial")))
		col.add_child(UiKit.with_sound(UiKit.button("Not now", _turn_down, "NotNow"), "ui_back")), _turn_down)


func _turn_down() -> void:
	close_overlay()
	session.profile.tutorial_done = true
	session.save()


# --- Overlays ----------------------------------------------------------------

func has_overlay() -> bool:
	return not _overlays.is_empty()


## `fill` gets the column to build into. `cancel` runs on Back.
func open_overlay(title: String, fill: Callable, cancel: Callable, width: int = 760) -> void:
	var back_to: Control = get_viewport().gui_get_focus_owner()
	board.set_paused(true)
	_screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	if has_overlay():
		_overlays[-1]["root"].hide()
	var root: Control = Control.new()
	root.theme = UiKit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.03, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var col: VBoxContainer = UiKit.card(center, width, UiKit.BRASS)
	col.add_child(UiKit.heading(title, 44))
	fill.call(col)
	_overlay.add_child(root)
	_overlays.append({"root": root, "cancel": cancel, "back_to": back_to})
	_focus_in(root, "")


func close_overlay() -> void:
	if not has_overlay():
		return
	var top: Dictionary = _overlays.pop_back()
	_overlay.remove_child(top["root"])
	top["root"].queue_free()
	if has_overlay():
		_overlays[-1]["root"].show()
	else:
		_screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		board.set_paused(tutorial != null and tutorial.stops_board())
		if tutorial != null and tutorial.holds():
			tutorial.show()
			tutorial.take_focus()
			return
	if is_instance_valid(top["back_to"]) and (top["back_to"] as Control).is_visible_in_tree():
		_moving_focus = true
		(top["back_to"] as Control).grab_focus()
		_moving_focus = false
	else:
		_focus_in(_overlays[-1]["root"] if has_overlay() else _screen, "")


func close_all_overlays() -> void:
	while has_overlay():
		close_overlay()


func confirm(title: String, body: String, yes: String, action: Callable, no: String = "Go back") -> void:
	open_overlay(title, func(col: VBoxContainer) -> void:
		col.add_child(UiKit.label(body, 26, UiKit.IVORY, true))
		# The safe answer comes first, so it has the focus.
		col.add_child(UiKit.with_sound(UiKit.button(no, close_overlay, "No"), "ui_back"))
		col.add_child(UiKit.button(yes, func() -> void:
			close_overlay()
			action.call(), "Yes")), close_overlay)


func open_pause() -> void:
	var r: RunState = run()
	open_overlay("Paused", func(col: VBoxContainer) -> void:
		if r.state == RunState.DROPPING and tutorial == null:
			col.add_child(UiKit.label("A drop is in progress. Leaving now loses the orb.", 24, UiKit.RED, true))
		col.add_child(UiKit.with_sound(UiKit.button("Resume", close_overlay), "ui_back"))
		col.add_child(UiKit.button("Settings", open_settings))
		col.add_child(UiKit.button("How to play", open_help, "HowToPlay"))
		if tutorial != null:
			col.add_child(UiKit.button("Skip the tutorial", ask_skip_tutorial, "SkipFromPause"))
		elif r.state == RunState.CHOOSE_ORB or r.state == RunState.FLOOR_START:
			col.add_child(UiKit.button("Give up this run", ask_abandon, "GiveUp"))
		col.add_child(UiKit.button("Go to the title screen", leave_to_title, "ToTitle"))
		col.add_child(UiKit.button("Quit the game", quit_game, "Quit")), close_overlay)


func _top_up_text() -> String:
	var up_to: int = int(run().terms["top_up"]) if run() != null else cfg.whole("run", "top_up")
	var refill: bool = run().terms["refill"] if run() != null else cfg.section("run")["refill"] == true
	if up_to == 0:
		return ""
	return " Free brass orbs %s. They are worth little and never come home." % (
			"take the place of lost and banked ones, so you always have at least %d to drop" % up_to if refill else "fill you up to %d on each floor" % up_to)


func open_help() -> void:
	open_overlay("How to play", func(col: VBoxContainer) -> void:
		for row: Array in [
			["Aim", "Move: %s.  Aim: %s.  Power: %s.  Spin: %s." % [Controls.keys("move", using_pad), Controls.keys("aim", using_pad), Controls.keys("power", using_pad), Controls.keys("spin", using_pad)]],
			["Drop", "Pegs make the drop worth more. Nudge the orb with %s, %s or %s." % [Controls.keys("nudge_left", using_pad), Controls.keys("nudge_right", using_pad), Controls.keys("nudge_up", using_pad)]],
			["Land", "The chute saves the orb and pays you. The furnace destroys it. Red risk pegs pay the most but can shatter it."],
			["Bank or risk", "Bank takes the money. Risk carries the multiplier into that orb's next drop, and you can lose both."],
			["Target", "Bank enough on each floor before the drops run out, or the run ends."],
			["Orbs", "An orb rests after you bank it, until the next floor. Orbs you own are gone for good if you lose them." + _top_up_text()],
			["Between floors", "Improve the board in the workshop, then leave with your money or go deeper."],
			["Words", "AC is Assay Credits, the money. Shards are what is left of a lost orb. Wear runs from 0, like new, to 1."],
		]:
			var h: HBoxContainer = UiKit.row(24)
			var name_label: Label = UiKit.label(row[0], 26, UiKit.GOLD)
			name_label.custom_minimum_size.x = 210
			var text: Label = UiKit.label(row[1], 24, UiKit.IVORY, true)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(name_label)
			h.add_child(text)
			col.add_child(h)
		col.add_child(UiKit.with_sound(UiKit.button("Back", close_overlay), "ui_back")), close_overlay, 1180)


func open_settings() -> void:
	open_overlay("Settings", func(col: VBoxContainer) -> void:
		_volume_row(col, "master", "Volume")
		if Sfx.available():
			_volume_row(col, "music", "Music")
			_volume_row(col, "effects", "Effects")
		var switches: Array[Array] = [["fullscreen", "Fullscreen"], ["screen_shake", "Screen shake"], ["reduced_motion", "Reduced motion"]]
		if Sfx.available():
			switches.append(["calm_sounds", "Calmer sounds"])
		for item: Array in switches:
			var b: CheckButton = CheckButton.new()
			b.text = item[1]
			b.name = String(item[1]).replace(" ", "")
			b.custom_minimum_size.y = 64
			b.button_pressed = settings.get(item[0])
			b.toggled.connect(func(on: bool) -> void:
				settings.set(item[0], on)
				settings.save_file()
				settings.apply_sound()
				Sfx.play("ui_confirm")
				if item[0] == "fullscreen":
					settings.apply_window()
				board.set_comfort(settings.screen_shake, settings.reduced_motion))
			col.add_child(b)
		col.add_child(UiKit.with_sound(UiKit.button("Done", close_overlay), "ui_back")), close_overlay)


func _volume_row(col: VBoxContainer, key: String, title: String) -> void:
	var h: HBoxContainer = UiKit.row()
	var name_label: Label = UiKit.label(title)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value: Label = UiKit.number("%d%%" % roundi(settings.get(key) * 100), 28)
	value.custom_minimum_size.x = 100
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var change: Callable = func(step: float) -> void:
		settings.set(key, clampf(snappedf(settings.get(key) + step, 0.1), 0.0, 1.0))
		settings.apply_sound()
		settings.save_file()
		value.text = "%d%%" % roundi(settings.get(key) * 100)
	var down: Button = UiKit.button("-", change.bind(-0.1), key + "_down")
	var up: Button = UiKit.button("+", change.bind(0.1), key + "_up")
	down.custom_minimum_size.x = 72
	up.custom_minimum_size.x = 72
	down.focus_neighbor_right = NodePath("../" + key + "_up")
	up.focus_neighbor_left = NodePath("../" + key + "_down")
	for c: Control in [name_label, down, value, up]:
		h.add_child(c)
	col.add_child(h)


func ask_abandon() -> void:
	var fine: int = roundi(session.run.floor_banked * cfg.num("run", "miss_fine"))
	var carried: int = session.run.carried.size()
	var body: String = "The run ends as if you missed the target. The fine is %s." % UiKit.ac(fine)
	if carried > 0:
		body += " You also lose %d orb%s with risked value." % [carried, "" if carried == 1 else "s"]
	confirm("Give up this run?", body, "Give up", func() -> void:
		close_all_overlays()
		act(session.run.abandon()))


## Runs `leave` at once, or after a warning when an orb is in the air.
func _warn_then(leave: Callable) -> void:
	if tutorial != null or session.run == null or session.run.state != RunState.DROPPING:
		leave.call()
		return
	var o: OwnedOrb = session.run.orb_by_id(session.run.drop["orb_id"])
	var paid: int = Formulas.shards(cfg, o, "abandoned")
	confirm("Leave during a drop?",
			"This drop already counts. If you leave now, your %s orb (worth %s) is lost for good, with everything it carries.%s" \
			% [cfg.section("materials")[o.material]["name"], UiKit.ac(o.value), " You get %d shards for it." % paid if paid > 0 else ""],
			"Leave and lose the orb", func() -> void:
				board.cancel_drop()
				session.commit(session.run.resolve_interrupted())
				leave.call(), "Keep playing")


func leave_to_title() -> void:
	_warn_then(func() -> void:
		close_all_overlays()
		if tutorial != null:
			store_tutorial()
			_close_tutorial()
		go("title"))


func quit_game() -> void:
	# A second close request while the warning is open changes nothing.
	if has_overlay() and _overlays[-1]["root"].find_child("Yes", true, false) != null:
		return
	_warn_then(func() -> void:
		session.save()
		get_tree().quit())
