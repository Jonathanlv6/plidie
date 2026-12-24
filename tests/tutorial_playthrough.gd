extends "res://tests/real_playthrough.gd"
## The tutorial on the real board, from the title to the first run: played
## through, failed, skipped, left and resumed at every step, replayed, and
## offered to an older save. tools/ui_playthrough.sh 1280x800 tutorial

const STEPS: Array[String] = [
	"move", "aim", "launch", "pegs", "chute", "nudge", "choice", "target", "again", "finish", "clear", "pick", "aim_at_peg", "newpeg",
]

## Lesson -> its words, as they were on screen.
var said: Dictionary = {}
## "mouse", "keys" or "pad".
var device: String = "keys"


func _skip_tutorial() -> void:
	pass


func _play() -> void:
	rng.seed = 4
	_set_up("tutorial")
	Engine.time_scale = 3.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _open()
	await _look("title_first_time")
	var before: String = _own()
	_ok(not app.session.profile.tutorial_done, "a new player has not had the tutorial")
	await _press("Play")
	_ok(app.tutorial != null and app.run().state == RunState.CHOOSE_ORB, "Play goes straight to the board")
	await _finish_all("keys")
	_ok(app.has_overlay(), "the tutorial ends with a hand-over")
	await _look("ready")
	_ok(_own() == before, "practice changed nothing the player owns")
	await _press("StartReal")
	_at("loadout")
	_ok(app.tutorial == null and app.session.profile.tutorial_done and app.session.profile.tutorial_saved.is_empty(), "done is remembered")
	await _back()
	await _look("title_after")
	# Again from the title, failing whatever can fail, with the gamepad only.
	await _press("Tutorial")
	await _fail_all()
	await _finish_all("pad")
	await _press("ToTitle")
	_at("title")
	# With an unfinished run of the player's own, which must survive.
	await _press("NewRun")
	await _press("Start")
	var mine: String = str(app.session.run.to_dict())
	await _key(KEY_ESCAPE)
	await _press("ToTitle")
	await _press("Tutorial")
	await _finish_all("mouse")
	await _press("StartReal")
	_ok(app.run().state == RunState.FLOOR_START and str(app.session.run.to_dict()) == mine, "the unfinished run waited")
	await _key(KEY_ESCAPE)
	await _press("ToTitle")
	await _leave_everywhere()
	await _old_save(mine)
	for step: String in STEPS:
		_ok(said.has(step) or said.has(step + "_pad") or said.has(step + "_mouse"), "lesson '%s' was shown" % step)
	print("\nLESSONS")
	for id: String in said:
		print("  ", id, ": ", said[id])
	print("\n%d checks, %d screens, %d problems" % [checks, visited.size(), problems.size()])
	for p: String in problems:
		print("  ", p)
	app.queue_free()
	await _wait(4)
	_clean_up()
	quit(0 if problems.is_empty() else 1)


## Everything the player has, without the marks of what they have seen.
func _own() -> String:
	var d: Dictionary = app.session.profile.to_dict()
	for k: String in ["seen", "tutorial_done", "tutorial_saved"]:
		d.erase(k)
	return str(d) + str(app.session.run.to_dict() if app.session.run != null else {})


func _coach() -> Control:
	return app.tutorial.find_child("Bubble", true, false)


## Waits for the next lesson, or for "" when the tutorial is over.
func _lesson() -> String:
	var until: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < until:
		if app.tutorial == null or app.has_overlay():
			return ""
		var id: String = app.tutorial.lesson()
		if id != "" and _coach().visible:
			return id
		if app.run().state == RunState.DECISION and not app.tutorial.practice.is_unsettled() and app.tutorial.practice.has("choice") \
				and not (app.tutorial.practice.on_second_floor() and app.tutorial.practice.has("newpeg")):
			return "decide"
		await process_frame
	_ok(false, "no lesson in %s" % app.run().state)
	return ""


func _finish_all(with: String) -> void:
	device = with
	var count: int = 0
	var done: Array[String] = []
	while count < 120:
		count += 1
		var id: String = await _lesson()
		done.append(id)
		if id == "":
			break
		await _see(id)
		await _do(id)
	_ok(app.has_overlay() and app._overlays[-1]["root"].find_child("StartReal", true, false) != null, "the tutorial can be finished by %s, after %d steps ending %s" % [with, count, done.slice(-8)])


func _see(id: String) -> void:
	if id == "decide":
		return
	await _wait(2)
	if app.tutorial == null or app.tutorial.lesson() != id:
		return
	var key: String = id + ("" if device == "keys" else "_" + device)
	if not said.has(key):
		said[key] = app.tutorial._text.text
		await _look("step_" + key)
		var b: Rect2 = _coach().get_global_rect()
		_ok(root.get_visible_rect().encloses(b), "%s: the message is on screen" % id)
		var at: Rect2 = app.tutorial._target()
		_ok(at.size == Vector2.ZERO or not b.intersects(at), "%s: the message covers what it describes" % id)
		_ok(said[key].length() > 20 and not said[key].contains("%"), "%s: words '%s'" % [id, said[key]])


## Does what a lesson asks for, with the chosen device.
func _do(id: String, want: String = "chute") -> void:
	var t: Tutorial = app.tutorial
	if t.holds():
		_ok(root.gui_get_focus_owner() == t._got_it, "%s: Got it has the focus" % id)
		_ok(_stage().paused, "%s: the board waits" % id)
		await _use(t._got_it)
		_ok(app.tutorial == null or t.lesson() != id, "%s: Got it goes on" % id)
		return
	match id:
		"move":
			match device:
				"keys": await _hold(KEY_D, 14)
				"pad": await _hold_pad(JOY_BUTTON_RIGHT_SHOULDER, 14)
				"mouse": await _mouse(_board_at(Vector2(14.0 if float(app.board.aim()["x"]) < 10.0 else 6.0, 12.0)), MOUSE_BUTTON_MASK_RIGHT, MOUSE_BUTTON_RIGHT)
		"aim":
			match device:
				"keys": await _hold(KEY_Q, 14)
				"pad":
					await _axis(JOY_AXIS_RIGHT_X, -1.0)
					await _wait(14)
					await _axis(JOY_AXIS_RIGHT_X, 0.0)
				"mouse":
					var to: Vector2 = Vector2(5.0 if float(app.board.aim()["angle"]) > -20.0 else 17.0, 9.0)
					await _mouse(_board_at(to), MOUSE_BUTTON_MASK_LEFT, MOUSE_BUTTON_LEFT)
		"launch", "again", "aim_at_peg":
			await _send(id, want)
			return
		"nudge":
			var left: bool = t._wanted == Vector2.LEFT
			var sim: BoardSim = _stage().sim
			var tick: int = sim.tick
			# The other way does nothing.
			await _key(KEY_D if left else KEY_A)
			_ok(sim.tick == tick and t._wanted != Vector2.ZERO, "only the nudge that is asked for counts")
			var used: int = sim.nudges_left
			match device:
				"keys": await _key(KEY_LEFT if left else KEY_RIGHT)
				"pad": await _pad(JOY_BUTTON_LEFT_SHOULDER if left else JOY_BUTTON_RIGHT_SHOULDER)
				"mouse": await _use(_top().find_child("nudge_left" if left else "nudge_right", true, false))
			_ok(sim.nudges_left == used - 1, "the nudge was used")
			while app.run().state == RunState.DROPPING:
				await process_frame
			_ok(app.run().state == RunState.DECISION, "the nudge that was asked for lands the orb")
			return
		"choice":
			var risk: Button = _top().find_child("Risk", true, false)
			await _use(risk if device == "pad" and not risk.disabled else _top().find_child("Bank", true, false))
		"decide": await _use(_top().find_child("Bank", true, false))
		"finish": await _use(_top().find_child("Finish", true, false))
		"clear": await _use(_top().find_child("Next", true, false))
		"pick":
			await _use(_top().find_child("draft1" if device == "pad" else "draft0", true, false))
			await _look("place_peg")
			await _use(_top().find_child("a4", true, false))
	await _wait(3)


## The message sits over the screen, so its buttons count as part of it.
func _check_reach(title: String, top: Node) -> void:
	if app.tutorial == null or app.has_overlay():
		super(title, top)
	elif not app.tutorial.holds():
		var at: Control = root.gui_get_focus_owner()
		_ok(at != null and top.is_ancestor_of(at), "%s: the screen has the focus" % title)


func _board_at(at: Vector2) -> Vector2:
	return _stage().get_global_transform() * (at * BoardStage.PX)


## Launches so that the drop does what the step needs. The very first drop is
## left as the player aimed it.
func _send(id: String, want: String) -> void:
	if id == "aim_at_peg":
		_stage().paused = true
		var plan: Dictionary = _find_peg(want == "chute")
		_ok(not plan.is_empty(), "an aim %s the new peg" % ("reaches" if want == "chute" else "misses"))
		app.board.set_aim(plan)
	elif want != "chute" or not app.tutorial.practice.has("nudge"):
		_stage().paused = true
		var plan: Dictionary = _find("incinerated")
		app.board.set_aim(plan["aim"])
	# The chute stands still until the launch, so the drop goes as found.
	await _use(_top().find_child("Launch", true, false))
	if not app.is_blocked():
		_stage().paused = false
	_at("dropping")


func _find_peg(hit: bool) -> Dictionary:
	var spec: DropSpec = app.run().spec_for((app._screen as PlayScreen).selected)
	var config: Dictionary = (app.board as StageBoard).config_for(spec)
	config["clock"] = int(_stage()._clock)
	var peg: String = app.tutorial.practice.new_peg()
	for i: int in 400:
		var aim: Dictionary = {"x": rng.randf_range(2.0, 18.0), "angle": rng.randf_range(-60.0, 60.0), "speed": rng.randf_range(5.0, 30.0), "spin": 0.0}
		var sim: BoardSim = BoardSim.new(config)
		sim.launch(aim["x"], aim["angle"], aim["speed"], 0.0)
		var touched: bool = false
		while not sim.finished:
			sim.step()
			for e: Dictionary in sim.events:
				touched = touched or (e["type"] == "score" and e["element"] == peg)
		if touched == hit:
			return aim
	return {}


## Presses a button the way the chosen device does.
func _use(b: Control) -> void:
	if b == null:
		_ok(false, "no button on %s for %s" % [app.screen_name(), app.tutorial.lesson() if app.tutorial != null else "-"])
		return
	if device == "mouse":
		await _mouse(b.get_global_rect().get_center(), MOUSE_BUTTON_MASK_LEFT, MOUSE_BUTTON_LEFT)
		await _wait(3)
		return
	if b.focus_mode != Control.FOCUS_NONE:
		b.grab_focus()
	await _wait(2)
	_ok(root.gui_get_focus_owner() == b, "'%s' takes focus, not %s, in %s, lesson '%s'" % [b.name, root.gui_get_focus_owner(), app.run().state, app.tutorial.lesson() if app.tutorial != null else "-"])
	if device == "pad":
		await _pad(JOY_BUTTON_A)
	else:
		await _key(KEY_ENTER)
	await _wait(3)


func _hold_pad(button: JoyButton, frames: int) -> void:
	for down: bool in [true, false]:
		var e: InputEventJoypadButton = InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(frames if down else 2)


# --- Going wrong -------------------------------------------------------------

## Loses orbs, runs out of drops and misses the new peg. Each time it goes on.
func _fail_all() -> void:
	device = "pad"
	var p: Practice = app.tutorial.practice
	var losses: int = 0
	for i: int in 60:
		var id: String = await _lesson()
		await _see(id)
		if id == "nudge" or losses >= 3:
			break
		if id == Practice.RETRY:
			losses += 1
			_ok(app.run().hopper.size() == Practice.ORBS and app.run().lost.is_empty(), "practice orbs come back")
			_ok(app.run().drops_left == Practice.DROPS, "and so does the drop")
		# Before the nudge lesson, a landing drop is never asked for.
		if id == "launch":
			p.teach("nudge")
		await _do(id, "incinerated")
	_ok(losses >= 3, "lost three practice orbs, %d" % losses)
	p.taught.erase("nudge")
	# The last drop banks too little.
	app.run().drops_left = 1
	app.run().terms["targets"][app.run().floor_index] = 5000
	app.refresh()
	p.teach("nudge")
	for i: int in 30:
		var id: String = await _lesson()
		await _see(id)
		if id == Practice.MORE_DROPS:
			_ok(app.run().state == RunState.CHOOSE_ORB and app.run().drops_left == Practice.DROPS, "a missed target gives more drops")
			_ok(app.run().total_fined == 0, "without a fine")
			break
		if id in ["again", "launch"]:
			_stage().paused = true
			var plan: Dictionary = _find("chute")
			app.board.set_aim(plan["aim"])
			await _use(_top().find_child("Launch", true, false))
			_stage().paused = false
			continue
		await _do(id)
	_ok(said.has(Practice.MORE_DROPS + "_pad"), "running out of drops is explained")
	app.run().terms["targets"][app.run().floor_index] = Practice.TARGET
	p.taught.erase("nudge")
	# On the second floor, a drop that never touches the new peg.
	for i: int in 80:
		var id: String = await _lesson()
		await _see(id)
		if id == "aim_at_peg":
			break
		await _do(id)
	await _do("aim_at_peg", "incinerated")
	for i: int in 6:
		var id: String = await _lesson()
		await _see(id)
		await _do(id)
		if id == Practice.MISSED_PEG:
			break
	_ok(said.has(Practice.MISSED_PEG + "_pad"), "missing the new peg is explained")


# --- Leaving -----------------------------------------------------------------

## At every step: close the game and come back to the same place, then skip.
func _leave_everywhere() -> void:
	device = "keys"
	for step: String in STEPS:
		app.session.profile.tutorial_done = false
		app.session.profile.tutorial_saved = {}
		app.session.run = null
		app.go("title")
		await _press("Play")
		var id: String = ""
		for i: int in 200:
			id = await _lesson()
			if id == step:
				break
			if id == "":
				# Banking the last orb ends the floor without the Finish button.
				app._end_tutorial()
				app.session.profile.tutorial_done = false
				app.open_tutorial()
				continue
			await _do(id)
		_ok(id == step, "got to '%s'" % step)
		var own: String = _own()
		app.queue_free()
		await _wait(4)
		await _open()
		_at("title")
		_ok(not app.session.interrupted_drop and _own() == own, "%s: closing the game costs nothing" % step)
		await _press("Play")
		id = await _lesson()
		var in_drop: bool = step in ["pegs", "chute", "nudge", "newpeg"]
		_ok(id == step or in_drop and id in ["again", "launch", "aim_at_peg", "target"], "%s: came back to '%s'" % [step, id])
		# Skipping, from the message or from the pause menu.
		if STEPS.find(step) % 2 == 0:
			app.tutorial._skip.pressed.emit()
			await _wait(2)
		else:
			await _key(KEY_ESCAPE)
			await _press("SkipFromPause")
		await _press("No")
		_ok(app.tutorial != null, "%s: skipping can be taken back" % step)
		while app.has_overlay():
			await _back()
		app.tutorial._skip.pressed.emit()
		await _wait(2)
		await _press("Yes")
		_at("loadout")
		_ok(app.tutorial == null and app.session.profile.tutorial_done and not _stage().paused, "%s: skipped" % step)
		_ok(_own() == own, "%s: skipping costs nothing" % step)


## A save from before the tutorial, with an unfinished run.
func _old_save(run_before: String) -> void:
	app.go("title")
	await _press("NewRun")
	await _press("Start")
	run_before = str(app.session.run.to_dict())
	var old: Dictionary = {"profile": app.session.profile.to_dict(), "run": app.session.run.to_dict()}
	for k: String in ["seen", "tutorial_done", "tutorial_saved"]:
		old["profile"].erase(k)
	for choice: String in ["NotNow", "PlayTutorial"]:
		app.session.store.write(old)
		app.queue_free()
		await _wait(4)
		await _open()
		_ok(app.has_overlay(), "an older save is offered the tutorial")
		await _look("offer")
		await _press(choice)
		if choice == "PlayTutorial":
			_ok(app.tutorial != null, "it starts")
			await _key(KEY_ESCAPE)
			await _look("pause_tutorial")
			await _press("HowToPlay")
			await _look("how_to_play")
			await _back()
			await _press("ToTitle")
		_at("title")
		_ok(str(app.session.run.to_dict()) == run_before, "the unfinished run is still there")
		_ok(_top().find_child("Continue", true, false) != null and _top().find_child("Tutorial", true, false) != null, "both can be chosen")
