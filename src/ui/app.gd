class_name App
extends Control
## Owns the session and settings, and shows one screen at a time with overlays on top.

var session: Session
var settings: GameSettings
var using_pad := false   ## So that tips name the right button.

var _layer: Control
var _overlay: Control
var _toast: PanelContainer
var _toast_text: Label
var _screen: Screen
var _overlays: Array[Dictionary] = []
var _moving_focus := false  ## True while the app places the focus itself, which should be silent.

## Tests pass their own paths.
func configure(save_path := SaveStore.FILE, settings_path := GameSettings.FILE, old_game := SaveStore.OLD_GAME, old_settings := GameSettings.OLD_FILE) -> void:
	settings = GameSettings.new(settings_path)
	settings.load_file(old_settings)
	session = Session.new(SaveStore.new(save_path))
	session.save_failed.connect(func(_why: String) -> void: toast("Your game could not be saved."))
	session.open(old_game)

func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([UiKit.NIGHT, UiKit.NIGHT_LOW])
	g.fill_to = Vector2(0, 1)
	back.texture = g
	add_child(UiKit.full(back))
	if GameData.problem() != "":
		add_child(UiKit.full(UiKit.title("A game file is broken: %s" % GameData.problem(), 50)))
		return
	if session == null:
		configure()
	Controls.install()
	get_tree().auto_accept_quit = false
	_layer = _holder()
	_overlay = _holder()
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", UiKit.box(UiKit.INK, Color.WHITE, 4, 22, 26))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_text = UiKit.label("", 36, Color.WHITE)
	_toast.add_child(_toast_text)
	_toast.hide()
	add_child(_toast)
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void:
		if not _moving_focus:
			Sfx.play("ui_move"))
	settings.apply_sound()
	settings.apply_window()
	go("title")
	if session.after_old_game:
		toast("This game is new. Your old one is safe.")
	elif session.load_status == SaveStore.LOST:
		toast("Your save was broken. This is a new one.")
	elif session.load_status == SaveStore.NEWER:
		toast("Please update the game to save.")

func _holder() -> Control:
	var c := UiKit.full(Control.new())
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and session != null and is_inside_tree():
		quit_game()

func _input(event: InputEvent) -> void:
	var pad: bool = event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)
	var other: bool = event is InputEventKey or event is InputEventMouseButton
	if (pad and not using_pad) or (other and using_pad):
		using_pad = pad
		if _screen != null:
			_screen.device_changed()

func _unhandled_input(event: InputEvent) -> void:
	if _screen == null:
		return
	var esc := event.is_action_pressed("pause")
	var cancel := event.is_action_pressed("ui_cancel")
	if not esc and not cancel:
		return
	get_viewport().set_input_as_handled()
	if has_overlay():
		Sfx.play("ui_back")
		close_overlay()
	elif esc and _screen is PlayScreen:
		open_pause()
	elif not _screen is PlayScreen:
		if _screen is BallsScreen:
			Sfx.play("ui_back")
		_screen.back()

# --- Screens -------------------------------------------------------------------

func go(page: String) -> void:
	close_all_overlays()
	_toast.hide()
	if _screen != null:
		_layer.remove_child(_screen)
		_screen.queue_free()
	Sfx.tense(false)
	Sfx.track("game" if page == "play" else "hub")
	match page:
		"play": _screen = PlayScreen.new()
		"balls": _screen = BallsScreen.new()
		_: _screen = TitleScreen.new()
	_layer.add_child(_screen)
	_screen.setup(self)
	focus_in(_screen, _screen.first_focus)

func screen() -> Screen:
	return _screen

## Goes on with the game in progress, or starts one.
func play() -> void:
	if session.game == null or session.game.phase == GameState.WON:
		new_game()
	else:
		go("play")

func new_game() -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	session.new_game(r.randi())
	go("play")

func quit_game() -> void:
	session.save()
	get_tree().quit()

func focus_in(root: Node, wanted := "") -> void:
	var target: Control = root.find_child(wanted, true, false) if wanted != "" else null
	if target == null:
		target = _first_button(root)
	if target != null:
		_moving_focus = true
		target.grab_focus()
		_moving_focus = false

func _first_button(n: Node) -> Control:
	for c in n.get_children():
		if c is CanvasItem and not c.visible or c.is_queued_for_deletion():
			continue
		if c is BaseButton and c.focus_mode == Control.FOCUS_ALL:
			return c
		var deep := _first_button(c)
		if deep != null:
			return deep
	return null

func toast(text: String) -> void:
	if _toast == null:
		return
	_toast_text.text = text
	_toast.show()
	_toast.reset_size()
	_toast.position = Vector2((size.x - _toast.size.x) / 2.0, size.y - _toast.size.y - 40)
	get_tree().create_timer(4.5).timeout.connect(func() -> void:
		if is_instance_valid(_toast) and _toast_text.text == text:
			_toast.hide())

# --- Overlays --------------------------------------------------------------------

func has_overlay() -> bool:
	return not _overlays.is_empty()

func top_overlay() -> Control:
	return _overlays[-1].root if has_overlay() else null

## `fill` gets the column to build into. The screen below stands still.
func open_overlay(title: String, fill: Callable) -> void:
	var back_to := get_viewport().gui_get_focus_owner()
	_screen.process_mode = Node.PROCESS_MODE_DISABLED
	_screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	if has_overlay():
		_overlays[-1].root.hide()
	var root := UiKit.full(Control.new())
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.07, 0.2, 0.72)
	root.add_child(UiKit.full(shade))
	var centre := UiKit.full(CenterContainer.new())
	root.add_child(centre)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PAPER, UiKit.INK, 6, 46, 36))
	centre.add_child(p)
	var col := UiKit.column(20)
	col.custom_minimum_size.x = 720
	p.add_child(col)
	col.add_child(UiKit.label(title, 72))
	fill.call(col)
	_overlay.add_child(root)
	_overlays.append({"root": root, "back_to": back_to})
	focus_in(root)

func close_overlay() -> void:
	if not has_overlay():
		return
	var top: Dictionary = _overlays.pop_back()
	_overlay.remove_child(top.root)
	top.root.queue_free()
	if has_overlay():
		_overlays[-1].root.show()
	else:
		_screen.process_mode = Node.PROCESS_MODE_INHERIT
		_screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(top.back_to) and top.back_to.is_visible_in_tree():
		_moving_focus = true
		top.back_to.grab_focus()
		_moving_focus = false

func close_all_overlays() -> void:
	while has_overlay():
		close_overlay()

func open_pause() -> void:
	open_overlay("Paused", func(col: VBoxContainer) -> void:
		col.add_child(UiKit.big(UiKit.button("Go on", close_overlay, "GoOn", "ui_back")))
		col.add_child(UiKit.button("Settings", open_settings, "Settings"))
		col.add_child(UiKit.button("Start over", _ask_start_over, "StartOver"))
		col.add_child(UiKit.button("Title screen", go.bind("title"), "Title")))

func _ask_start_over() -> void:
	open_overlay("Start over?", func(col: VBoxContainer) -> void:
		col.add_child(UiKit.label("You go back to level 1.", 44, UiKit.SOFT))
		col.add_child(UiKit.big(UiKit.button("No, go back", close_overlay, "No", "ui_back")))
		col.add_child(UiKit.button("Yes, start over", new_game, "Yes")))

func open_settings() -> void:
	open_overlay("Settings", func(col: VBoxContainer) -> void:
		for item: Array in [["master", "Volume"], ["music", "Music"], ["effects", "Sounds"]]:
			_volume_row(col, item[0], item[1])
		for item: Array in [["fullscreen", "Full screen"], ["screen_shake", "Screen shake"], ["calm_sounds", "Softer sounds"]]:
			_switch(col, item[0], item[1])
		var tips := UiKit.button("Show tips again", func() -> void:
			session.seen.clear()
			session.save()
			toast("The tips are back."), "Tips")
		col.add_child(tips)
		col.add_child(UiKit.big(UiKit.button("Done", close_overlay, "Done", "ui_back"))))

func _switch(col: VBoxContainer, key: String, title: String) -> void:
	var b := UiKit.button("", func() -> void: pass, key)
	var show := func() -> void:
		var on: bool = settings.get(key)
		b.text = "%s: %s" % [title, "On" if on else "Off"]
		UiKit.paint(b, "Button", UiKit.BLUE if on else Color("7f8fae"), Color("1b4fae") if on else Color("55658a"))
	show.call()
	b.pressed.connect(func() -> void:
		settings.set(key, not settings.get(key))
		settings.save_file()
		settings.apply_sound()
		if key == "fullscreen":
			settings.apply_window()
		if _screen is PlayScreen:
			(_screen as PlayScreen).board.stage.shake_scale = 1.0 if settings.screen_shake else 0.0
		show.call())
	b.custom_minimum_size.y = 80
	col.add_child(b)

func _volume_row(col: VBoxContainer, key: String, title: String) -> void:
	var h := UiKit.row()
	var l := UiKit.label(title, 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var value := UiKit.label("", 40)
	value.custom_minimum_size.x = 110
	var show := func() -> void: value.text = str(roundi(settings.get(key) * 10))
	show.call()
	var buttons: Array[Button] = []
	for step: float in [-0.1, 0.1]:
		var b := UiKit.button("-" if step < 0 else "+", func() -> void:
			settings.set(key, clampf(snappedf(settings.get(key) + step, 0.1), 0.0, 1.0))
			settings.apply_sound()
			settings.save_file()
			show.call(), key + ("_down" if step < 0 else "_up"))
		b.custom_minimum_size = Vector2(96, 80)
		buttons.append(b)
	h.add_child(buttons[0])
	h.add_child(value)
	h.add_child(buttons[1])
	col.add_child(h)
