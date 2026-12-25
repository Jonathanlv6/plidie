extends "res://tests/ui_playthrough.gd"
## Complete runs in the real game: real board, real screens, real input events.
## Aims are found by simulating the coming drop, so each run can go where the
## check needs it. Pictures go to build/shots/real.
## tools/ui_playthrough.sh 1280x800 real

## Drop id of the current run -> how often it ended.
var ended: Dictionary = {}
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _open() -> void:
	app = App.new()
	app.configure(save_path, settings_path)
	root.add_child(app)
	app.board.drop_finished.connect(func(r: DropResult) -> void:
		ended[r.drop_id] = int(ended.get(r.drop_id, 0)) + 1)
	_skip_tutorial()
	await _wait(4)


func _play() -> void:
	rng.seed = 4
	_set_up("real")
	Engine.time_scale = 3.0
	await _open()
	_ok(app.board is StageBoard, "a player gets the real board")
	_at("title")
	await _winning_run()
	await _losing_run()
	print("\n%d checks, %d screens, %d problems" % [checks, visited.size(), problems.size()])
	for p: String in problems:
		print("  ", p)
	# Closed from a screen without a board and from a drop: neither may leak.
	app.queue_free()
	await _wait(4)
	_clean_up()
	quit(0 if problems.is_empty() else 1)


func _start(count: int) -> void:
	ended.clear()
	await _press("NewRun")
	if count > 3:
		# Owned orbs instead of the free ones.
		while not LoadoutScreen.picked.is_empty():
			await _press(LoadoutScreen.picked[-1])
		for i: int in count:
			await _press(app.session.profile.vault[i].id)
	_ok(LoadoutScreen.picked.size() == count, "%d orbs loaded" % count)
	await _press("Start")
	await _press("Begin")
	_at("choose_orb")


func _winning_run() -> void:
	# Two spare orbs, so that three floors can be played.
	for i: int in 2:
		app.session.profile.vault.append(OwnedOrb.mint(app.cfg, 3, 500 + i))
	await _start(5)
	await _look("choose_orb")
	await _check_aiming()
	await _drop_for("chute", "dropping")
	_at("decision")
	await _look("decision")
	await _press("Risk")
	_ok(app.run().carried.size() == 1, "value is carried")
	await _look("choose_orb_carrying")
	for floor_number: int in app.cfg.floor_count():
		while app.run().state == RunState.CHOOSE_ORB:
			if app.run().quota_met():
				await _press("Finish")
				break
			await _drop_for("best", "floor_%d_drop" % (floor_number + 1))
			if app.run().state == RunState.DECISION:
				await _bank()
		_ok(app.run().floor_result.get("cleared", false), "floor %d cleared with %d of %d" % [floor_number + 1, app.run().floor_banked, app.run().quota()])
		await _look("floor_%d_result" % (floor_number + 1))
		await _press("Next")
		if app.run().state != RunState.WORKSHOP:
			break
		await _workshop(floor_number)
		await _press("Leave")
		if app.has_overlay():
			await _press("Yes")
		await _press("Descend")
		await _press("Begin")
	_at("run_won")
	await _look("summary_won")
	var before: int = app.session.profile.credits
	var net: int = app.run().summary["net"]
	await _press("Done")
	_ok(app.session.profile.credits == before + net, "the summary's credits reach the vault")
	_check_ended()


func _workshop(floor_number: int) -> void:
	await _look("workshop_%d" % (floor_number + 1))
	var r: RunState = app.run()
	await _press("draft0")
	await _look("place_peg_%d" % (floor_number + 1))
	var peg: String = r.workshop["draft"][0]
	if floor_number > 0:
		# The second visit removes a peg as well.
		await _press("c1")
		_ok(r.sockets["c1"] == peg, "free peg placed")
		if r.ledger >= Workshop.cost(r, "remove"):
			await _press("Remove")
			await _press("a1")
			_ok(r.sockets["a1"] == "", "peg removed")
			await _press("Remove")
			await _look("map_after_removing")
			await _back()
		return
	# Arrow keys move over the map, and hovering looks at a peg.
	(_top().find_child("a3", true, false) as Control).grab_focus()
	await _wait(2)
	await _key(KEY_RIGHT)
	_ok(root.gui_get_focus_owner().name == "a4", "arrow right goes from a3 to a4, got %s" % root.gui_get_focus_owner().name)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_ok(String(root.gui_get_focus_owner().name).left(1) in ["b", "c", "d"], "D-pad down goes to a lower row, got %s" % root.gui_get_focus_owner().name)
	var spot: Control = _top().find_child("s1", true, false)
	await _mouse(spot.get_global_rect().get_center(), 0, MOUSE_BUTTON_NONE)
	_ok(root.gui_get_focus_owner() == spot, "hovering a stud highlights it")
	await _look("place_peg_hover")
	await _pad(JOY_BUTTON_A)
	_ok(r.sockets["s1"] == peg, "free peg placed on a stud")
	for i: int in 3:
		var b: Button = _top().find_child("consumables%d" % i, true, false) as Button
		if b != null and not b.disabled:
			await _press(String(b.name))
			break
	await _look("workshop_used")


func _losing_run() -> void:
	# One landing would do otherwise.
	app.cfg.floors()[0]["quota"] = 5000
	app.cfg.floors()[0]["drops"] = 3
	await _start(3)
	# The run's seed decides the risk pegs, so look for a drop that shatters.
	var tries: int = 0
	_stage().paused = true
	while _find("shattered", 40).is_empty() and tries < 60:
		tries += 1
		app.run().run_seed += 1
		app.refresh()
	await _drop_for("shattered", "shatter")
	_ok(app.run().lost.size() == 1 and app.run().hopper.size() == 3, "a shattered orb is gone and a free one steps in")
	await _look("choose_orb_stepped_in")
	_at("choose_orb")
	# Leaving during a drop, by the menu.
	await _launch({"x": 9.0, "angle": 0.0, "speed": 8.0, "spin": 0.0})
	await _seconds(0.4)
	await _press("Pause")
	var tick: int = _stage().sim.tick
	await _seconds(1.0)
	_ok(_stage().sim.tick == tick, "the pause menu stops the drop")
	await _look("pause_mid_drop")
	await _press("ToTitle")
	await _look("quit_warning")
	await _press("Yes")
	_at("title")
	_ok(app.run().lost.size() == 2, "leaving lost the orb")
	await _press("Continue")
	_ok(app.run().lost.size() == 2 and app.run().hopper.size() == 3 and app.run().drops_left == 1, "and only that orb")
	# A closed window right after the orb landed keeps the result.
	var saved: Dictionary = await _drop_for("chute", "", false)
	app.queue_free()
	await _wait(4)
	await _open()
	await _press("Continue")
	_at("decision")
	_ok(app.run().decision["bank"] == saved["bank"], "the landed value survived a reload")
	await _look("decision_after_reload")
	await _bank()
	_at("floor_result")
	await _look("quota_missed")
	await _press("Next")
	_at("run_lost")
	await _look("summary_lost")
	await _press("Done")
	# A crash during a drop: the save already holds the launch.
	await _start(3)
	await _launch({"x": 9.0, "angle": 0.0, "speed": 8.0, "spin": 0.0})
	# Soon, because one drop in a hundred is over within a second.
	await _seconds(0.4)
	_ok(app.run().state == RunState.DROPPING, "the orb is still falling")
	app.queue_free()
	await _wait(4)
	await _open()
	_ok(app.session.interrupted_drop, "the cut off drop is noticed")
	_ok(app.run().lost.size() == 1 and app.run().hopper.size() == 3 and app.run().drops_left == app.run().drops_on(0) - 1, "a crash costs exactly the orb in the air")
	await _look("title_after_crash")
	await _press("Continue")
	await _press("Pause")
	await _press("GiveUp")
	await _press("Yes")
	await _press("Next")
	_at("run_lost")
	await _press("Done")


# --- Drops -------------------------------------------------------------------

func _stage() -> BoardStage:
	return (app.board as StageBoard).stage


func _seconds(s: float) -> void:
	await create_timer(s).timeout


## Simulates many aims for the coming drop with the board's clock held still.
func _find(want: String, most: int = 1500) -> Dictionary:
	var run: RunState = app.run()
	var spec: DropSpec = run.spec_for((app._screen as PlayScreen).selected)
	var config: Dictionary = (app.board as StageBoard).config_for(spec)
	config["clock"] = int(_stage()._clock)
	var best: Dictionary = {}
	for i: int in most:
		var aim: Dictionary = {
			"x": rng.randf_range(2.0, 18.0), "angle": rng.randf_range(-70.0, 70.0),
			"speed": rng.randf_range(5.0, 36.0), "spin": rng.randf_range(-36.0, 36.0),
		}
		var sim: BoardSim = BoardSim.new(config)
		sim.launch(aim["x"], aim["angle"], aim["speed"], aim["spin"])
		while not sim.finished:
			sim.step()
		var r: Dictionary = sim.result()
		if r["split"] or r["outcome"] != ("chute" if want == "best" else want):
			continue
		var pays: float = Formulas.raw_yield(app.cfg, spec.base_yield, r["flat_ac"], r["add_mult"], r["comp_mult"], r["chute_mult"], spec.start_mult)
		if best.is_empty() or pays > best["pays"]:
			best = {"aim": aim, "pays": pays, "hash": r["state_hash"]}
		if want != "best" or (i > 250 and run.floor_banked + pays >= run.quota()):
			break
	return best


func _launch(aim: Dictionary) -> int:
	app.board.set_aim(aim)
	var id: int = app.run().next_drop_id
	await _press("Launch")
	_at("dropping")
	return id


## Plays a drop with the wanted ending. With `wait` off it returns as soon as
## the drop is settled, while the board is still on screen.
func _drop_for(want: String, title: String, wait: bool = true) -> Dictionary:
	_stage().paused = true
	var plan: Dictionary = _find(want)
	if plan.is_empty():
		_ok(false, "no aim gives '%s'" % want)
		return {}
	var id: int = await _launch(plan["aim"])
	_stage().paused = false
	if title != "" and not visited.has(title):
		var until: int = Time.get_ticks_msec() + 1300
		while app.run().state == RunState.DROPPING and Time.get_ticks_msec() < until:
			await process_frame
		if app.run().state == RunState.DROPPING:
			app.board.set_paused(true)
			await _look(title)
			app.board.set_paused(false)
	var tries: int = 0
	while app.run().state == RunState.DROPPING and tries < 6000:
		tries += 1
		await process_frame
	var screen: PlayScreen = app._screen as PlayScreen
	_ok(int(ended.get(id, 0)) == 1, "drop %d ended once" % id)
	_ok(_stage().sim.state_hash() == plan["hash"], "the drop on screen went as simulated")
	var run: RunState = app.run()
	var pays: int = int(run.decision["bank"]) if run.state == RunState.DECISION else int(run.last_drop["banked"])
	_ok(screen._live.text == UiKit.ac(pays), "the board shows %s, the rules say %d" % [screen._live.text, pays])
	if want != "shattered":
		_ok(pays == roundi(plan["pays"]), "paid %d, expected %.2f" % [pays, plan["pays"]])
	if not wait:
		return {"bank": pays}
	await _wait(2)
	if title != "" and not visited.has(title + "_landed"):
		await _look(title + "_landed")
	await _seconds(app.board.linger_s + 0.3)
	_ok(not app._screen is PlayScreen or app._screen != screen, "the next screen came up")
	return {"bank": pays}


## Banks, and checks that every number on the way is the same one.
func _bank() -> void:
	var run: RunState = app.run()
	var amount: int = run.decision["bank"]
	var ledger: int = run.ledger
	var banked: int = run.floor_banked
	var fined: int = run.total_fined
	_ok((_top().find_child("Bank", true, false) as Button).text == "Bank " + UiKit.ac(amount), "the button shows the amount")
	await _press("Bank")
	_ok(run.ledger == ledger + amount - (run.total_fined - fined) and run.floor_banked == banked + amount, "exactly that much was banked")
	var shown: Array[String] = []
	var all: Array[Control] = []
	_all(app._screen, all)
	for c: Control in all:
		if c is Label:
			shown.append((c as Label).text)
	_ok(shown.has(UiKit.ac(run.floor_banked)) and shown.has(UiKit.ac(run.ledger)), "the next screen shows %d banked and %d credits" % [run.floor_banked, run.ledger])


func _check_ended() -> void:
	for id: int in ended:
		_ok(ended[id] == 1, "drop %d ended %d times" % [id, ended[id]])


# --- Aiming ------------------------------------------------------------------

func _check_aiming() -> void:
	var board: StageBoard = app.board
	var start: Dictionary = board.aim()
	_ok(absf(start["angle"]) == BoardStage.FIRST_TILT and not _stage()._aim_touched, "the board tilts the launcher until the player aims")
	app.refresh()
	await _wait(3)
	_ok(not _stage()._aim_touched and app.needs_aim_hint(), "building the screen again is not aiming")
	var slider: HSlider = _top().find_child("aim_angle", true, false)
	_ok(absf(slider.value - float(start["angle"])) < 0.01, "the slider shows the tilt")
	for pair: Array in [[KEY_D, "x"], [KEY_E, "angle"], [KEY_W, "speed"], [KEY_C, "spin"]]:
		var before: float = board.aim()[pair[1]]
		await _hold(pair[0], 6)
		_ok(board.aim()[pair[1]] > before, "key raises " + pair[1])
	for pair: Array in [[JOY_AXIS_RIGHT_X, "angle"], [JOY_AXIS_TRIGGER_RIGHT, "speed"]]:
		var before: float = board.aim()[pair[1]]
		await _axis(pair[0], 1.0)
		await _wait(6)
		await _axis(pair[0], 0.0)
		_ok(board.aim()[pair[1]] > before, "stick raises " + pair[1])
	board.set_aim(start)
	var loader: Vector2 = _stage().get_global_transform() * (Vector2(start["x"], GameData.tuning()["launch_y"]) * BoardStage.PX)
	await _mouse(loader, MOUSE_BUTTON_MASK_LEFT, MOUSE_BUTTON_LEFT)
	_ok(is_equal_approx(board.aim()["angle"], start["angle"]) and is_equal_approx(board.aim()["speed"], start["speed"]), "pressing the launcher keeps the aim")
	var ways: Control = app.board.find_child("move_right", true, false)
	_ok(ways != null and app.board.find_child("power_gauge", true, false) != null, "the controls are on the launcher")
	await _mouse((app.board.find_child("power_gauge", true, false) as Control).get_global_rect().get_center(), MOUSE_BUTTON_MASK_LEFT, MOUSE_BUTTON_LEFT)
	_ok(absf(inverse_lerp(board.aim_limits()["speed"][0], board.aim_limits()["speed"][1], board.aim()["speed"]) - 0.5) < 0.06, "the power gauge sets half power")
	var origin: Vector2 = _stage().get_global_transform() * (Vector2(4.0, 12.0) * BoardStage.PX)
	await _mouse(origin, MOUSE_BUTTON_MASK_LEFT, MOUSE_BUTTON_LEFT)
	_ok(board.aim()["angle"] < 0.0, "dragging to the left aims left")
	await _mouse(origin, MOUSE_BUTTON_MASK_RIGHT, MOUSE_BUTTON_RIGHT)
	_ok(absf(board.aim()["x"] - 4.0) < 0.1, "right-drag moves the launcher, x %.2f" % board.aim()["x"])
	_ok(not app.needs_aim_hint(), "the reminder goes once the player has aimed")
	board.set_aim({"speed": start["speed"]})
	var power: float = board.aim()["speed"]
	await _mouse(origin, 0, MOUSE_BUTTON_WHEEL_UP)
	_ok(board.aim()["speed"] > power, "the wheel adds power")
	var bar: HSlider = _top().find_child("aim_x", true, false)
	bar.grab_focus()
	await _wait(2)
	var at: float = board.aim()["x"]
	await _key(KEY_RIGHT)
	_ok(board.aim()["x"] > at, "arrow keys move a slider")
	_ok(absf(bar.value - float(board.aim()["x"])) < 0.02, "the slider shows the aim")
	await _look("aiming")
	board.set_aim(start)


func _hold(code: Key, frames: int) -> void:
	for down: bool in [true, false]:
		var e: InputEventKey = InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(frames)


func _axis(axis: JoyAxis, value: float) -> void:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await _wait(2)


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e: InputEventJoypadButton = InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(2)


## Moves the mouse to a point, pressing and releasing `button` there if given.
func _mouse(at: Vector2, mask: int, button: MouseButton) -> void:
	var p: Vector2 = root.get_final_transform() * at
	var events: Array[InputEventMouse] = []
	if button != MOUSE_BUTTON_NONE:
		for down: bool in [true, false]:
			var e: InputEventMouseButton = InputEventMouseButton.new()
			e.button_index = button
			e.pressed = down
			e.button_mask = mask if down else 0
			events.append(e)
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.button_mask = mask
	events.insert(mini(1, events.size()), move)
	for e: InputEventMouse in events:
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await _wait(2)
