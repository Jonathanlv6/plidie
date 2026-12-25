extends SceneTree
## Plays through every screen with real key, mouse and gamepad events, checks the
## layout of each, and saves pictures when there is a window. See tools/ui_playthrough.sh.

const DIR := "res://build/test"

var app: App
var problems: Array[String] = []
var checks := 0
var folder := ""
var looked := {}
var heard := {}

func _initialize() -> void:
	_play.call_deferred()

func _play() -> void:
	if not OS.get_user_data_dir().contains("/build/home/"):
		print("Run this with tools/ui_playthrough.sh, so that it cannot touch real saves.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + f))
	if DisplayServer.get_name() != "headless":
		folder = ProjectSettings.globalize_path("res://build/shots/%dx%d" % [root.size.x, root.size.y])
		DirAccess.make_dir_recursive_absolute(folder)
	Engine.time_scale = 3.0
	var audio := root.get_node_or_null("Audio")
	if audio != null:
		audio.sound_played.connect(func(s: String, _x: float) -> void: heard[s] = heard.get(s, 0) + 1)
	# A save of the full version: it must still be there, bit for bit, at the end.
	var old := FileAccess.open(DIR + "/old.json", FileAccess.WRITE)
	old.store_string("the full version's save")
	old.close()
	await _open()
	await _wait(0.6)
	ok(app._toast.visible and app._toast_text.text.contains("Your old one is safe"), "the first start says the old game is safe")
	await _look("title_first")
	await _wait(5.0)
	await _title_and_settings()
	await _level_one()
	await _later_levels()
	await _endings()
	await _reopen()
	ok(FileAccess.get_file_as_string(DIR + "/old.json") == "the full version's save", "the old save is untouched")
	if audio != null:
		for s in ["ui_move", "ui_confirm", "ui_back", "ui_buy", "floor_cleared", "run_won", "run_lost", "release", "nudge", "hopper", "whoosh"]:
			ok(heard.has(s), "the sound %s was never played" % s)
		ok(audio._warned.is_empty(), "audio problems: %s" % audio._warned)
	print("%d checks, %d screens, %d problems" % [checks, looked.size(), problems.size()])
	for p in problems:
		print("  ", p)
	app.queue_free()
	await process_frame
	quit(1 if problems.size() > 0 else 0)

# --- The parts ----------------------------------------------------------------

func _title_and_settings() -> void:
	at("title")
	await _look("title")
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	ok(_focus() == "Settings", "the arrow keys move through the title, at %s" % _focus())
	await _key(KEY_ENTER)
	await _look("settings")
	await _press("master_down")
	ok(is_equal_approx(app.settings.master, 0.7), "volume went down")
	await _press("master_up")
	await _press("screen_shake")
	ok(not app.settings.screen_shake, "screen shake is off")
	await _key(KEY_ESCAPE)
	ok(not app.has_overlay() and _focus() == "Settings", "Esc closes the settings")
	await _press("Balls")
	await _look("balls")
	await _press("steel")
	ok(app.session.skin == "brass", "a locked ball can't be picked")
	await _pad(JOY_BUTTON_B)
	at("title")

func _level_one() -> void:
	await _press("Play")
	at("play")
	await _wait(1.6)
	tip("Move the ball, then click!")
	await _look("level_1")
	# No tip may cover the ball, wherever the launcher is.
	var span := BoardSim.launch_range()
	for id: String in Tips.TEXT:
		if id == "choose" or id == "push":
			continue
		_screen()._show_tip(id)
		for i in 21:
			_stage().set_x(lerpf(span.x, span.y, i / 20.0))
			_screen()._seat_bubble()
			var b := _screen().board
			var ball := Rect2(b.position + b.point(Vector2(_stage().x, 1.45)), Vector2.ZERO).grow(0.5 * BoardStage.PX * _stage().scale.x)
			var bubble := Rect2(_screen()._bubble.position, _screen()._bubble.size)
			ok(not bubble.intersects(ball) and app.get_viewport_rect().encloses(bubble), "tip %s covers the ball or leaves the window at %.0f" % [id, _stage().x])
	_stage().set_x(14.0)
	_screen()._show_tip("move")
	await _pad(JOY_BUTTON_DPAD_LEFT)
	tip("Move the ball, then press A!")
	# The three ways to move and drop.
	var from := _stage().x
	await _hold(KEY_LEFT, 0.3)
	ok(_stage().x < from - 1.0, "keys move the launcher")
	from = _stage().x
	await _stick(1.0, 0.3)
	ok(_stage().x > from + 1.0, "the stick moves the launcher")
	await _mouse_to(Vector2(9.0, 8.0))
	ok(absf(_stage().x - 9.0) < 0.2, "the launcher follows the mouse: %.1f" % _stage().x)
	await _click(Vector2(9.0, 8.0))
	ok(_stage().mode == BoardStage.Mode.RUNNING, "a click drops the ball")
	for i in 200:
		if _screen().tip == "push": break
		await process_frame
	tip("Press left or right to push the ball!")
	await _wait(0.5)
	await _look("first_push")
	var tick := _stage().sim.tick
	await _wait(1.0)
	ok(_stage().sim.tick - tick < 40, "time nearly stops while the push is explained")
	await _key(KEY_RIGHT)
	ok(_stage().sim.pushes_left == 1 and _screen().tip == "", "one push used, and the tip is gone")
	await _wait(0.1)
	await _look("falling")
	# These first drops go where they like. They must not fill the bar yet.
	GameData.levels()[0].goal += 500.0
	await _finish()
	ok(app.session.game.balls == 5, "one ball used")
	# Pushes with the mouse and the pad.
	await _wait(0.4)
	_stage().set_x(14.0)
	await _pad(JOY_BUTTON_A)
	ok(_stage().mode == BoardStage.Mode.RUNNING, "A drops the ball")
	await _wait(0.4)
	await _click(Vector2(2.0, 6.0))
	await _wait(0.4)
	await _stick(1.0, 0.1)
	ok(_stage().sim.inputs.map(func(i: Dictionary) -> int: return i.dir) == [-1, 1], "a click on the left and the stick push: %s" % [_stage().sim.inputs])
	await _finish()
	_screen()._show_tip("") # It may be showing already, and the next drop would mark it as read.
	app.session.seen.erase("fire")
	GameData.levels()[0].goal -= 500.0
	app.session.game.bar = 0
	await _drop("fire")
	tip("Fire! This ball's coins are gone.")
	await _look("after_fire")
	# Run out of balls.
	app.session.game.bar = 0
	while app.session.game.phase == GameState.AIM:
		await _drop("fire")
	ok(app.session.game.phase == GameState.OUT, "out of balls")
	await _wait(0.3)
	await _look("out_of_balls")
	await _key(KEY_SPACE)
	ok(app.session.game.phase == GameState.AIM and app.session.game.balls == 6 and app.session.game.level == 0, "Try again starts the same level")
	await _wait(1.5)
	await _look("level_1_again")
	# Pause.
	await _key(KEY_ESCAPE)
	await _look("pause")
	await _press("StartOver")
	await _look("start_over")
	await _press("No")
	await _press("Title")
	at("title")
	await _press("Play")
	ok(app.session.game.balls == 6, "Play goes on with the game")
	await _wait(1.5)
	await _drop("bucket", 1, app.session.game.goal() - 1)
	ok(app.session.game.bar > 0, "coins are kept")
	await _fill()
	await _look("level_done")
	ok(app.session.open_skins().has("steel"), "finishing level 1 opens a ball")
	await _press("Next")
	await _look("prizes")

func _later_levels() -> void:
	# Level 2: put gold pegs on the board, with keys and the mouse.
	await _prize("gold")
	await _look("place_gold")
	var before: String = _screen().board.cursor
	await _key(KEY_UP)
	ok(_screen().board.cursor != before, "keys move between the pegs")
	await _key(KEY_ENTER)
	ok(app.session.game.place_left == 2, "a peg was placed with the keys")
	await _pad(JOY_BUTTON_DPAD_LEFT)
	await _pad(JOY_BUTTON_A)
	ok(app.session.game.place_left == 1, "and with the pad")
	await _look("place_last")
	var free := app.session.game.free_pegs()
	await _click(_screen().board._where(free[0]))
	ok(app.session.game.phase == GameState.AIM and app.session.game.pegs.size() == 3, "and with the mouse")
	await _wait(2.4)
	tip("Pink pegs double the ball's coins!")
	await _look("level_2")
	await _fill()
	await _press("Next")
	await _prize("bucket")
	await _wait(1.5)
	await _look("level_3")
	ok(app.session.game.pegs.size() == 3, "the gold pegs came along")
	# Level 3: keep or double.
	await _drop("bucket", 1, app.session.game.goal() - 1)
	ok(app.session.game.phase == GameState.CHOOSE, "level 3 asks to keep or double")
	tip("Double it? The bucket gets smaller!")
	await _look("keep_or_double")
	var hand := app.session.game.hand
	var balls := app.session.game.balls
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	await _wait(0.4)
	ok(app.session.game.doubling and _stage().coins() == hand * 2 and app.session.game.balls == balls, "a free ball with twice the coins")
	ok(_stage().sim.bucket_w < 5.0, "and a smaller bucket")
	tip("Miss the bucket and these coins are gone!")
	await _look("doubled_drop")
	await _drop("fire")
	ok(app.session.game.bar == 0 and app.session.game.balls == balls, "missing costs those coins and no ball")
	await _drop("bucket", 1, app.session.game.goal() - 1)
	hand = app.session.game.hand
	await _press("Keep")
	await _wait(1.5)
	ok(app.session.game.bar == hand, "Keep puts them in the bar")
	await _fill()
	await _press("Next")
	await _prize("push")
	await _wait(1.5)
	tip("Bumpers bounce the ball: +1 coin!")
	await _look("level_4")
	ok(_stage().sim.pushes_left == 3, "three pushes now")
	await _fill()
	await _press("Next")
	await _prize("pink")
	await _look("place_pink")
	while app.session.game.phase == GameState.PLACE:
		await _key(KEY_ENTER)
	await _wait(2.4)
	await _look("level_5")
	await _fill()
	await _press("Next")
	await _prize("gold")
	while app.session.game.phase == GameState.PLACE:
		await _key(KEY_ENTER)
	await _wait(2.4)
	await _look("level_6")

func _endings() -> void:
	await _fill()
	await _look("level_6_done")
	await _press("Next")
	await _wait(0.8)
	await _look("won")
	ok(app.session.games_won == 1, "one game won")
	await _press("Title")
	await _press("Balls")
	await _press("rainbow")
	ok(app.session.skin == "rainbow", "an open ball can be picked")
	await _look("balls_open")
	await _key(KEY_ESCAPE)
	await _press("Play")
	ok(app.session.game.level == 0 and app.session.game.pegs.is_empty(), "after winning, Play starts a new game")
	await _wait(1.5)
	await _look("another_ball")

## Closing the game in the middle of a drop costs nothing.
func _reopen() -> void:
	await _drop("bucket", 1, app.session.game.goal() - 1)
	var bar := app.session.game.bar
	var balls := app.session.game.balls
	await _wait(1.5)
	await _key(KEY_SPACE)
	ok(_stage().mode == BoardStage.Mode.RUNNING, "a ball is falling")
	app.session.save()
	app.queue_free()
	await process_frame
	await _open()
	await _wait(0.3)
	ok(not app._toast.visible, "no message on a normal start")
	ok(app.session.skin == "rainbow", "the ball is remembered")
	await _press("Play")
	ok(app.session.game.bar == bar and app.session.game.balls == balls, "the falling ball is back in the launcher")
	# The board stands still while paused.
	await _wait(0.3)
	await _key(KEY_SPACE)
	await _wait(0.2)
	await _pad(JOY_BUTTON_START)
	var tick := _stage().sim.tick
	await _wait(0.5)
	ok(app.has_overlay() and _stage().sim.tick == tick, "the ball waits while paused")
	await _pad(JOY_BUTTON_B)
	await _wait(0.2)
	ok(_stage().sim.tick > tick, "and falls on")
	await _finish()

# --- Helpers ------------------------------------------------------------------

func _open() -> void:
	app = load("res://src/ui/app.tscn").instantiate()
	app.configure(DIR + "/save.json", DIR + "/settings.cfg", DIR + "/old.json", DIR + "/none.cfg")
	root.add_child(app)
	current_scene = app
	await process_frame

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		problems.append(what)
		print("PROBLEM  ", what)

func at(screen: String) -> void:
	ok(app.screen().name == screen, "at %s, expected %s" % [app.screen().name, screen])

func tip(text: String) -> void:
	ok(_screen()._bubble.visible and _screen()._bubble_text.text == text, "tip '%s', expected '%s'" % [_screen()._bubble_text.text, text])

func _screen() -> PlayScreen:
	return app.screen() as PlayScreen

func _stage() -> BoardStage:
	return _screen().board.stage

func _focus() -> String:
	var f := root.gui_get_focus_owner()
	return String(f.name) if f != null else ""

func _wait(seconds: float) -> void:
	var until := seconds
	while until > 0.0:
		await process_frame
		until -= root.get_process_delta_time()

func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _key(code: Key) -> void:
	await process_frame
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		_send(e)
		await process_frame
		await process_frame

func _hold(code: Key, seconds: float) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	_send(e)
	await _wait(seconds)
	e = e.duplicate()
	e.pressed = false
	_send(e)
	await process_frame

func _pad(button: JoyButton) -> void:
	await process_frame
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		_send(e)
		await process_frame
		await process_frame

func _stick(to: float, seconds: float) -> void:
	await process_frame
	for v: float in [to, 0.0]:
		var e := InputEventJoypadMotion.new()
		e.axis = JOY_AXIS_LEFT_X
		e.axis_value = v
		_send(e)
		await _wait(seconds)

func _pixel(on_board: Vector2) -> Vector2:
	var b := _screen().board
	return root.get_final_transform() * (b.global_position + b.point(on_board))

func _mouse_to(on_board: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _pixel(on_board)
	e.global_position = e.position
	_send(e)
	await process_frame

func _click(on_board: Vector2) -> void:
	await _mouse_to(on_board)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = _pixel(on_board)
		e.global_position = e.position
		e.pressed = down
		_send(e)
		await process_frame

## Presses a button by name with the mouse.
func _press(id: String) -> void:
	var from: Node = app.top_overlay() if app.has_overlay() else app.screen()
	var b := from.find_child(id, true, false) as Button
	ok(b != null and b.is_visible_in_tree() and not b.disabled, "no button %s on %s" % [id, app.screen().name])
	if b == null:
		return
	var p := root.get_final_transform() * b.get_global_rect().get_center()
	for step in 3:
		var e: InputEventMouse = InputEventMouseMotion.new() if step == 0 else InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		if step > 0:
			(e as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
			(e as InputEventMouseButton).pressed = step == 1
		_send(e)
		await process_frame
	await process_frame

## Plays the falling ball to its end, and waits for what comes next.
func _finish() -> void:
	for i in 4000:
		if _stage().mode != BoardStage.Mode.RUNNING:
			break
		_stage()._process(0.02)
	await _wait(1.5)

## A real drop with a known end: tries places and moments on copies of the coming drop.
## The seed of the game differs each time, so to keep the bar from filling up, limit the coins.
func _drop(outcome: String, least := 0, most := 9999) -> void:
	await _wait(0.3)
	var game := app.session.game
	for i in 400:
		var cfg := game.drop_config()
		cfg.clock = i * 13
		var x := 2.0 + fmod(i * 3.7, 24.0)
		var s := BoardSim.new(cfg, _stage().sim.def)
		s.quiet = true
		s.launch(x)
		while not s.finished:
			s.step()
		if s.ball.outcome == outcome and s.ball.coins >= least and s.ball.coins <= most:
			_stage().set_x(x)
			_stage()._clock = cfg.clock
			var ended := [""]
			_stage().drop_finished.connect(func(r: Dictionary) -> void: ended[0] = r.outcome, CONNECT_ONE_SHOT)
			_screen().board.dropped.emit()
			ok(_stage().mode == BoardStage.Mode.RUNNING, "the ball drops (%s, stage %d)" % [game.phase, _stage().mode])
			app.session.mark_seen("push")
			await _finish()
			ok(ended[0] == outcome, "ended as planned")
			return
	ok(false, "no drop ends in the %s with %d to %d coins" % [outcome, least, most])

## Fills the bar with one more ball.
func _fill() -> void:
	app.session.game.bar = app.session.game.goal() - 1
	await _drop("bucket", 1)
	ok(app.session.game.phase == GameState.CLEARED, "the level ends at once when the bar is full")
	await _wait(1.0)

func _prize(id: String) -> void:
	await _wait(0.2)
	if id not in app.session.game.offers:
		app.session.game.offers[0] = id
		_screen()._show_phase()
		await process_frame
	await _press("Prize_" + id)

## Checks every word on the screen, and takes a picture.
func _look(what: String) -> void:
	await process_frame
	await process_frame
	looked[what] = true
	var view := app.get_viewport_rect().grow(1)
	for n: Control in app.find_children("*", "Control", true, false):
		if not n.is_visible_in_tree() or not (n is Label or n is Button):
			continue
		var r := n.get_global_rect()
		ok(view.encloses(r), "%s: '%s' is outside the window" % [what, n.text if n.text != "" else n.name])
		ok(n.get_theme_font_size("font_size") >= 26, "%s: '%s' is too small" % [what, n.text])
		ok(n.text.split(" ", false).size() <= 9, "%s: '%s' is too long" % [what, n.text])
		for word in ["orb", "chute", "furnace", "credits", "shard", "AC", "nudge", "floor", "bank", "risk", "quota"]:
			ok(not (" " + n.text.to_lower() + " ").contains(" " + word.to_lower() + " "), "%s: '%s' uses the old word %s" % [what, n.text, word])
	if app.screen() is PlayScreen and _screen()._bubble.visible:
		ok(_screen()._bubble.position.x >= 0, "%s: the tip fits" % what)
	if folder != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [folder, what])
