extends SceneTree
## Plays through every screen on the fake board with real key, gamepad and mouse
## events, checks the layout of each, and saves pictures to build/shots.
## Godot --path . --resolution 1280x800 --script tests/ui_playthrough.gd


var app: App
## Per process, so several runs can go at once, also from other checkouts.
var save_path: String
var settings_path: String
var problems: Array[String] = []
var checks: int = 0
var visited: Dictionary = {}
var turn: int = 0
var folder: String
var heard: Array[String] = []


func _initialize() -> void:
	_play.call_deferred()


func _play() -> void:
	_set_up("")
	await _open()
	await _look("title")
	await _press("Settings")
	await _look("settings")
	await _press("Reducedmotion")
	_ok(app.settings.reduced_motion, "reduced motion turned on")
	await _press("master_down")
	_ok(is_equal_approx(app.settings.master, 0.7), "volume went down")
	await _back()
	_ok(not app.has_overlay(), "Back closes the settings")
	await _press("Collection")
	await _look("collection")
	await _press("Lost")
	await _look("collection_empty")
	await _press("Owned")
	await _back()
	_at("title")
	# A bigger vault and a rich, easy run, so that every screen is reached.
	for i: int in 4:
		app.session.profile.vault.append(OwnedOrb.mint(app.cfg, 3, 500 + i))
	app.session.profile.credits = 60
	for f: Dictionary in app.cfg.floors():
		f["quota"] = 40
		f["drops"] = 3
	await _press("NewRun")
	await _look("loadout")
	await _press("Buy")
	_ok(app.session.profile.vault.size() == 8, "bought an orb")
	_ok(LoadoutScreen.picked.size() == 3 and app._screen.first_focus == "Start", "three free orbs are loaded and Start is ready")
	await _press("loaner-1")
	for i: int in 3:
		await _press(app.session.profile.vault[i].id)
	await _look("loadout_picked")
	await _press("Start")
	await _look("floor_start")
	_ok(not app.session.profile.seen.has("workshop"), "nothing is explained before it appears")
	await _press("Begin")
	app.run().belt = ["foam", "cryo", "tether"]
	app.refresh()
	await _look("choose_orb")
	await _press("Foam")
	_ok(app.run().foam_armed, "foam armed")
	await _key(KEY_ESCAPE)
	await _look("pause")
	await _press("HowToPlay")
	await _look("how_to_play")
	var help: Array = _top().find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_ok(help.any(func(t: String) -> bool: return t.contains("at least %d to drop" % app.cfg.whole("run", "top_up"))), "How to play says that free orbs step in")
	await _back()
	_ok(_top().find_child("HowToPlay", true, false) != null, "Back returns to the pause menu")
	await _press("GiveUp")
	await _look("give_up")
	await _back()
	await _back()
	await _drop(_result("chute", 75.0, 0.6, 1.25), true)
	_at("decision")
	await _look("decision")
	await _press("Risk")
	_ok(app.run().carried.size() == 1, "value is carried")
	await _look("choose_orb_carrying")
	await _drop(_result("chute", 5000.0))
	await _press("Bank")
	await _look("choose_orb_quota_met")
	await _drop(_result("incinerated"))
	_at("floor_result")
	await _look("floor_cleared")
	await _press("Next")
	_ok(_top().find_child("Hint_workshop", true, false) != null, "the first workshop is explained")
	await _look("workshop")
	await _press("draft0")
	await _look("place_peg")
	await _press("s1")
	_ok(app.run().workshop["draft_done"], "free peg placed")
	await _press("peg0")
	await _press("a1")
	await _press("relics0")
	await _press("consumables0")
	await _press("Reroll")
	await _press("Remove")
	await _look("remove_peg")
	await _press("a2")
	_ok(app.run().sockets["a2"] == "", "peg removed")
	await _look("workshop_used")
	await _press("Leave")
	_ok(app.session.profile.seen.has("workshop") and _top().find_child("Hint_descend", true, false) != null, "then the next new thing is")
	await _look("extract_or_descend")
	await _press("Descend")
	await _press("Begin")
	# Quit to the title and come back.
	await _press("Pause")
	await _press("ToTitle")
	await _look("title_with_run")
	await _press("Continue")
	# Leaving mid-drop warns first, and staying keeps the drop.
	await _press("Launch")
	await _wait(6)
	_at("dropping")
	await _press("Pause")
	await _look("pause_mid_drop")
	await _press("ToTitle")
	await _look("quit_warning")
	await _press("No")
	await _back()
	_at("dropping")
	app.quit_game()
	await _wait(3)
	_ok(app.has_overlay(), "closing the window mid-drop warns")
	var gone: int = app.run().lost.size()
	await _press("No")
	await _press("Pause")
	await _press("ToTitle")
	await _press("Yes")
	_at("title")
	_ok(app.run().lost.size() == gone + 1, "leaving mid-drop lost the orb")
	await _press("Continue")
	await _drop(_result("chute", 9000.0))
	await _press("Bank")
	if app.run().state == RunState.CHOOSE_ORB:
		await _press("Finish")
	await _press("Next")
	await _press("Leave")
	await _look("leave_free_peg")
	await _press("Yes")
	_ok(_top().find_child("Hint_descend", true, false) == null, "a hint shows only once")
	await _press("Descend")
	await _press("Begin")
	await _drop(_result("chute", 60.0))
	if app.run().risk_block() == "":
		await _press("Bank")
	if app.run().state == RunState.CHOOSE_ORB:
		await _press("Finish")
	await _press("Next")
	_at("run_won")
	await _look("summary_won")
	await _press("Done")
	_at("title")
	# A lost run, reopened from disk while its last choice is blocked.
	for f: Dictionary in app.cfg.floors():
		f["quota"] = 250
		f["drops"] = 3
	await _press("NewRun")
	await _press("Start")
	await _press("Begin")
	_ok(_top().find_child("SteppedIn", true, false) == null, "nobody has stepped in yet")
	await _drop(_result("incinerated"))
	_ok(_top().find_child("SteppedIn", true, false) != null, "the player is told that a free orb stepped in")
	await _look("choose_orb_stepped_in")
	# The fullest list: five orbs of your own resting beside three free ones.
	var full: RunState = app.run()
	for i: int in 5:
		var o: OwnedOrb = OwnedOrb.mint(app.cfg, 4, 700 + i)
		full.hopper.push_front(o)
		full.locked.append(o.id)
	full.carried[full.usable_orbs()[0].id] = 3.1
	app.refresh()
	await _look("choose_orb_full")
	full.hopper = full.usable_orbs()
	full.locked.clear()
	full.carried.clear()
	app.refresh()
	await _drop(_result("incinerated"))
	await _drop(_result("chute"))
	await _look("decision_blocked")
	app.queue_free()
	await _wait(3)
	await _open()
	await _press("Continue")
	_at("decision")
	await _press("Bank")
	await _look("quota_missed")
	await _press("Next")
	_at("run_lost")
	await _look("summary_lost")
	await _press("Done")
	await _press("Collection")
	await _press("Lost")
	await _look("collection_lost")
	_check_heard()
	print("\n%d checks, %d screens, %d problems" % [checks, visited.size(), problems.size()])
	for p: String in problems:
		print("  ", p)
	_clean_up()
	quit(0 if problems.is_empty() else 1)


func _set_up(kind: String) -> void:
	# Without a window Godot ignores --resolution, so the size comes after "--".
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		root.size = Vector2i(int(args[0].get_slice("x", 0)), int(args[0].get_slice("x", 1)))
	save_path = "user://ui-test-%d-save.json" % OS.get_process_id()
	settings_path = "user://ui-test-%d-settings.cfg" % OS.get_process_id()
	_clean_up()
	if root.get_node_or_null("Audio") == null and not OS.has_environment("NO_AUDIO"):
		var stand_in: Node = AudioStandIn.new()
		stand_in.name = "Audio"
		root.add_child(stand_in)
		heard = stand_in.heard
	folder = "res://build/shots/%s%dx%d/" % [kind + "-" if kind != "" else "", root.size.x, root.size.y]
	DirAccess.make_dir_recursive_absolute(folder)


func _clean_up() -> void:
	for ext: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + ext))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))


class AudioStandIn extends Node:
	var calm_mode: bool = false
	var heard: Array[String] = []

	func play(sound: String) -> void:
		heard.append(sound)

	func bank(credits: float) -> void:
		heard.append("bank %d" % int(credits))

	func set_track(track: String) -> void:
		heard.append("track " + track)

	func set_volume(bus: String, amount: float) -> void:
		heard.append("volume %s %.1f" % [bus, amount])


## With the stand-in, checks that everything the game should say was said.
func _check_heard() -> void:
	if heard.is_empty():
		return
	for want: String in ["track hub", "track game", "ui_move", "ui_confirm", "ui_back", "ui_buy", "floor_cleared", "run_won", "run_lost", "volume Master 0.7"]:
		_ok(heard.has(want), "sound '%s' was never asked for" % want)
	_ok(heard.count("run_won") == 1 and heard.count("run_lost") == 1, "results play once")
	var banks: int = heard.filter(func(h: String) -> bool: return h.begins_with("bank")).size()
	_ok(banks == 4, "4 payouts, heard %d" % banks)


## These runs are about the game after the tutorial, which has its own test.
func _skip_tutorial() -> void:
	app.session.profile.tutorial_done = true
	app.close_all_overlays()
	app.refresh()


func _open() -> void:
	app = App.new()
	app.configure(save_path, settings_path, FakeBoard.new(RulesConfig.load_default()))
	(app.board as FakeBoard).play_time = 0.6
	root.add_child(app)
	_skip_tutorial()
	await _wait(4)


# --- Playing -----------------------------------------------------------------

func _wait(frames: int) -> void:
	for i: int in frames:
		await process_frame


## Launches, then swaps in the result this step needs.
func _drop(res: DropResult, look: bool = false) -> void:
	await _press("Launch")
	_at("dropping")
	var spec: Dictionary = app.run().drop
	res.drop_id = spec["drop_id"]
	res.orb_id = spec["orb_id"]
	(app.board as FakeBoard)._result = res
	if look:
		await _wait(12)
		await _key(KEY_LEFT)
		_ok((app.board as FakeBoard)._nudges == 1, "an arrow key nudges")
		await _key(KEY_1)
		_ok(not app.run().belt.has("cryo"), "a number key uses a belt item")
		app.board.set_paused(true)
		await _look("dropping")
		app.board.set_paused(false)
	var tries: int = 0
	while app.run().state == RunState.DROPPING and tries < 1200:
		tries += 1
		await process_frame
	_ok(app.run().state != RunState.DROPPING, "the drop ended")
	await _wait(3)


func _result(outcome: String, flat: float = 0.0, add: float = 0.0, comp: float = 1.0) -> DropResult:
	var r: DropResult = DropResult.new()
	r.outcome = outcome
	r.flat_ac = flat
	r.add_mult = add
	r.comp_mult = comp
	r.peg_hits = 6
	if outcome == "incinerated":
		r.miss_distance_mm = 4.2
	return r


func _top() -> Node:
	return app._overlays[-1]["root"] if app.has_overlay() else app._screen


## Uses a button by keyboard, gamepad and mouse in turn.
func _press(id: String) -> void:
	var b: Button = _top().find_child(id, true, false) as Button
	if b == null or b.disabled:
		_ok(false, "no usable button '%s' on %s" % [id, app.screen_name()])
		return
	turn += 1
	b.grab_focus()
	await _wait(2)
	_ok(root.gui_get_focus_owner() == b, "'%s' takes focus" % id)
	match turn % 3:
		0:
			await _key(KEY_ENTER)
		1:
			for down: bool in [true, false]:
				var e: InputEventJoypadButton = InputEventJoypadButton.new()
				e.button_index = JOY_BUTTON_A
				e.pressed = down
				Input.parse_input_event(e)
				await _wait(2)
		2:
			var at: Vector2 = root.get_final_transform() * b.get_global_rect().get_center()
			for down: bool in [true, false]:
				var e: InputEventMouseButton = InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = down
				e.position = at
				e.global_position = at
				Input.parse_input_event(e)
				await _wait(2)
	await _wait(2)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e: InputEventKey = InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(2)


func _back() -> void:
	for down: bool in [true, false]:
		var e: InputEventJoypadButton = InputEventJoypadButton.new()
		e.button_index = JOY_BUTTON_B
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(2)


# --- Checking ----------------------------------------------------------------

func _ok(good: bool, what: String) -> void:
	checks += 1
	if not good:
		problems.append(what)
		print("PROBLEM ", what)


func _at(want: String) -> void:
	_ok(app.screen_name() == want, "expected %s, on %s" % [want, app.screen_name()])


func _look(title: String) -> void:
	await _wait(3)
	visited[title] = true
	app._toast.hide()
	await _wait(2)
	var top: Node = _top()
	_check_layout(title, top)
	_check_reach(title, top)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder + title + ".png")


func _all(n: Node, out: Array[Control]) -> void:
	for c: Node in n.get_children():
		if c is Control and (c as Control).is_visible_in_tree():
			out.append(c)
			_all(c, out)


func _check_layout(title: String, top: Node) -> void:
	var view: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
	var all: Array[Control] = []
	_all(top, all)
	for c: Control in all:
		var r: Rect2 = c.get_global_rect()
		var scroller: bool = false
		var p: Node = c.get_parent()
		while p != null and p != top:
			if p is ScrollContainer:
				scroller = true
			p = p.get_parent()
		if not scroller and not view.encloses(r) and not app.board.is_ancestor_of(c):
			_ok(false, "%s: %s '%s' leaves the window: %s" % [title, c.get_class(), _text(c), r])
		if c is Label:
			var l: Label = c
			_ok(l.get_minimum_size().y <= l.size.y + 1.0 and (l.autowrap_mode != TextServer.AUTOWRAP_OFF or l.get_minimum_size().x <= l.size.x + 1.0), "%s: text is cut: '%s'" % [title, l.text])
			_ok(l.get_theme_font_size("font_size") >= 21 or l.text == "", "%s: text too small: '%s'" % [title, l.text])
			var words: String = l.text.to_lower()
			for bad: String in ["bet ", "wager", "cash out", "gambl", "casino", "jackpot"]:
				_ok(not words.contains(bad), "%s: wording '%s'" % [title, l.text])
		var parent: Control = c.get_parent() as Control
		if parent is Button:
			_ok(c.get_combined_minimum_size().y <= parent.size.y - 20.0, "%s: content overflows button %s" % [title, parent.name])
		if parent is VBoxContainer or parent is HBoxContainer or parent is GridContainer:
			for other: Node in parent.get_children():
				if other is Control and other != c and (other as Control).visible and other.get_index() > c.get_index():
					_ok(not r.intersection((other as Control).get_global_rect()).get_area() > 4.0, "%s: '%s' overlaps '%s'" % [title, _text(c), _text(other)])


func _text(n: Node) -> String:
	return String(n.get("text")).left(30) if n is Label or n is Button else String(n.name)


## Every usable button must be reachable from the first with the arrow keys.
func _check_reach(title: String, top: Node) -> void:
	var start: Control = root.gui_get_focus_owner()
	if start == null or not top.is_ancestor_of(start):
		_ok(false, "%s: nothing has focus" % title)
		return
	var seen: Dictionary = {start: true}
	var queue: Array[Control] = [start]
	while not queue.is_empty():
		var c: Control = queue.pop_front()
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var n: Control = c.find_valid_focus_neighbor(side)
			if n != null and not seen.has(n):
				seen[n] = true
				queue.append(n)
				_ok(top.is_ancestor_of(n), "%s: focus escapes to %s" % [title, n.name])
	var all: Array[Control] = []
	_all(top, all)
	if OS.has_environment("REACH"):
		for c: Control in all:
			if c is BaseButton and c.focus_mode == Control.FOCUS_ALL:
				print(title, " ", c.name, " ", c.get_global_rect(), " U:", c.find_valid_focus_neighbor(SIDE_TOP), " D:", c.find_valid_focus_neighbor(SIDE_BOTTOM), " R:", c.find_valid_focus_neighbor(SIDE_RIGHT))
	for c: Control in all:
		if c is BaseButton and c.focus_mode == Control.FOCUS_ALL:
			_ok(seen.has(c), "%s: arrows cannot reach '%s'" % [title, c.name])
