class_name Tutorial
extends Control
## The guided first run. It plays on the normal screens with a `Practice` run,
## and points at one thing at a time. A lesson ends when the player does what it
## asks for, never on a timer.

const BUBBLE: float = 500.0
const EDGE: float = 24.0
const CHECK_TICKS: int = 8

var app: App
var practice: Practice

var _now: Dictionary = {}
var _bubble: PanelContainer
var _text: Label
var _got_it: Button
var _skip: Button
var _shield: Control
var _aim_from: Dictionary = {}
## The nudge that is asked for, or zero.
var _wanted: Vector2 = Vector2.ZERO
var _checked: int = 0
var _lands_alone: bool = false
var _peg_score: Dictionary = {}


static func make(owner_app: App, saved: Dictionary) -> Tutorial:
	var t: Tutorial = Tutorial.new()
	t.app = owner_app
	t.name = "Tutorial"
	t.practice = Practice.resume(saved, owner_app.board.sockets(), owner_app.board.capabilities())
	t.theme = UiKit.theme()
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t._build()
	return t


func _build() -> void:
	# Keeps clicks off the screen while a message has to be read first.
	_shield = Control.new()
	_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shield)
	_bubble = PanelContainer.new()
	_bubble.name = "Bubble"
	_bubble.add_theme_stylebox_override("panel", UiKit.box(Color("2b2413"), UiKit.GOLD, 3, 22))
	_bubble.custom_minimum_size.x = BUBBLE
	add_child(_bubble)
	var v: VBoxContainer = UiKit.column(16)
	_bubble.add_child(v)
	_text = UiKit.label("", 28, UiKit.IVORY, true)
	_text.name = "Lesson"
	v.add_child(_text)
	var h: HBoxContainer = UiKit.row(14)
	v.add_child(h)
	_got_it = UiKit.primary(UiKit.button("Got it", _next, "GotIt"))
	_got_it.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_got_it)
	h.add_child(UiKit.spacer())
	_skip = UiKit.with_sound(UiKit.button("Skip the tutorial", app.ask_skip_tutorial, "SkipTutorial"), "ui_back")
	_skip.add_theme_font_size_override("font_size", 22)
	h.add_child(_skip)


func _ready() -> void:
	app.device_changed.connect(func() -> void:
		if not _now.is_empty():
			_text.text = _words(_now["id"]))
	if app.board is StageBoard:
		(app.board as StageBoard).stage.board_event.connect(_on_board_event)


func _exit_tree() -> void:
	if app.board is StageBoard and (app.board as StageBoard).stage.board_event.is_connected(_on_board_event):
		(app.board as StageBoard).stage.board_event.disconnect(_on_board_event)


## True while a message has to be read before the game goes on.
func holds() -> bool:
	return not _now.is_empty() and bool(_now["read"])


## True while the board must stand still.
func stops_board() -> bool:
	return holds() or _wanted != Vector2.ZERO


func lesson() -> String:
	return _now.get("id", "")


# --- What the app reports ----------------------------------------------------

func before_launch() -> void:
	for id: String in ["move", "aim", "launch"]:
		practice.teach(id)
	practice.before_launch()
	_checked = 0
	_lands_alone = false
	_peg_score = {}


## After every change in the practice run.
func settle() -> void:
	if lesson() == "choice" and practice.run.state != RunState.DECISION:
		practice.teach("choice")
	practice.settle()
	_wanted = Vector2.ZERO
	_aim_from = {}


## Takes the nudge the player was asked for. Any other waits.
func nudge(way: Vector2) -> bool:
	if _wanted == Vector2.ZERO:
		return not holds()
	if way != _wanted:
		return false
	_wanted = Vector2.ZERO
	practice.teach("nudge")
	_show({})
	app.board.set_paused(false)
	return true


func _on_board_event(e: Dictionary) -> void:
	if e["type"] == "score" and _peg_score.is_empty() and practice.on_second_floor() and e["element"] == practice.new_peg():
		_peg_score = e


# --- Choosing the lesson -----------------------------------------------------

func _process(_delta: float) -> void:
	visible = not app.has_overlay()
	if not visible:
		return
	if not holds():
		var next: Dictionary = _choose()
		if next.get("id", "") != lesson():
			_show(next)
	_place()
	queue_redraw()


## {"id", "read": the game waits for "Got it", "at": the rectangle to point at}
func _choose() -> Dictionary:
	var r: RunState = practice.run
	# The board stays up for a moment after a drop. Wait for the next screen.
	if r.state != RunState.DROPPING and practice.is_unsettled():
		return {}
	if r.state != RunState.DROPPING and practice.on_second_floor() and practice.has("newpeg"):
		app.finish_tutorial.call_deferred()
		return {}
	match r.state:
		RunState.CHOOSE_ORB:
			return _choose_aiming(r)
		RunState.DROPPING:
			return _choose_dropping(r)
		RunState.DECISION:
			if not practice.has("choice"):
				return _lesson("choice", false, _spot.bind(["BankCard", "RiskCard"]))
		RunState.FLOOR_RESULT:
			return _lesson("clear", false, _spot.bind(["Next"]))
		RunState.WORKSHOP:
			return _lesson("pick", false, _spot.bind(["draft0", "draft1"]))
	return {}


func _lesson(id: String, read: bool, at: Callable) -> Dictionary:
	return {"id": id, "read": read, "at": at}


func _choose_aiming(r: RunState) -> Dictionary:
	if practice.notice != "":
		return _lesson(practice.notice, true, Callable())
	if practice.on_second_floor():
		return _lesson("aim_at_peg", false, _peg_rect)
	if not practice.has("launch"):
		var a: Dictionary = app.board.aim()
		if _aim_from.is_empty():
			_aim_from = a
		if not a.is_empty():
			if absf(a["x"] - _aim_from["x"]) > 0.3:
				practice.teach("move")
			if absf(a["angle"] - _aim_from["angle"]) > 3.0:
				practice.teach("aim")
		if not practice.has("move"):
			return _lesson("move", false, _launcher_rect)
		if not practice.has("aim"):
			return _lesson("aim", false, _aim_rect)
		return _lesson("launch", false, _spot.bind(["Launch"]))
	if practice.has("choice") and not practice.has("target"):
		return _lesson("target", true, _spot.bind(["TargetCard"]))
	if r.quota_met() and practice.has("nudge"):
		return _lesson("finish", false, _spot.bind(["Finish"]))
	return _lesson("again", false, _spot.bind(["Launch"]))


func _choose_dropping(r: RunState) -> Dictionary:
	if practice.on_second_floor():
		if not _peg_score.is_empty() and not practice.has("newpeg"):
			return _lesson("newpeg", true, _peg_rect)
		return {}
	if _wanted != Vector2.ZERO:
		return _now
	if not app.board is StageBoard:
		return {}
	var sim: BoardSim = (app.board as StageBoard).stage.sim
	if sim == null or sim.finished or sim.orbs.is_empty():
		return {}
	var worth: int = r.live_yield(sim.live()["pieces"])
	if not practice.has("pegs"):
		return _lesson("pegs", true, _spot.bind(["ValueCard"])) if worth > r.live_yield([{}]) else {}
	if not practice.has("chute"):
		return _lesson("chute", true, _chute_rect) if sim.orbs[0].y > 9.5 else {}
	if not practice.has("nudge") and sim.orbs[0].y > 11.0 and sim.tick - _checked >= CHECK_TICKS:
		_wanted = _useful_nudge(sim)
		_checked = sim.tick
		if _wanted != Vector2.ZERO:
			return _lesson("nudge", false, _spot.bind(["nudge_left" if _wanted == Vector2.LEFT else "nudge_right"]))
	return {}


## Plays the rest of the drop ahead on copies. The way in which a nudge right
## now turns a miss into a landing, or zero. The real drop is left alone.
func _useful_nudge(sim: BoardSim) -> Vector2:
	if _checked == 0:
		_lands_alone = _lands(sim.fork())
	if _lands_alone:
		return Vector2.ZERO
	for pair: Array in [[BoardSim.Nudge.LEFT, Vector2.LEFT], [BoardSim.Nudge.RIGHT, Vector2.RIGHT]]:
		var ahead: BoardSim = sim.fork()
		if ahead.nudge(pair[0]) and _lands(ahead):
			return pair[1]
	return Vector2.ZERO


static func _lands(sim: BoardSim) -> bool:
	while not sim.finished:
		sim.step()
	return sim.result()["outcome"] == "chute"


# --- Words -------------------------------------------------------------------

func _words(id: String) -> String:
	var r: RunState = practice.run
	var pad: bool = app.using_pad
	match id:
		"move": return "This launcher drops your orb. Move it left or right: %s." % ("press LB or RB" if pad else "hold A or D, or press its arrows")
		"aim": return "Now point it: %s. The dots show where the orb goes first." % ("push the right stick" if pad else "drag the yellow arrow, or hold Q or E")
		"launch": return "Drop the orb: press %s." % ("A on Launch" if pad else "Launch, or Space")
		"pegs": return "Every peg the orb hits makes this drop worth more. AC is money here, short for Assay Credits."
		"chute": return "Land in this moving chute and you keep the orb and get paid. The furnace below destroys it."
		"nudge": return "This one is going to miss the chute. Nudge it %s: press %s." % [
				"left" if _wanted == Vector2.LEFT else "right", Controls.keys("nudge_left" if _wanted == Vector2.LEFT else "nudge_right", pad)]
		"choice": return "It landed! Bank pays you %s now, and this orb is done for the floor. Risk pays nothing now, but this orb's next drop starts at %s instead of %s." % [
				UiKit.ac(r.decision["bank"]), UiKit.ac(r.decision["next_base"]), UiKit.ac(roundi(Formulas.base_yield(practice.cfg, Practice.ORB_VALUE)))]
		"target":
			if r.quota_met():
				return "Each floor has a target to bank before your drops run out. This one is %s, and you already have %s." % [UiKit.ac(r.quota()), UiKit.ac(r.floor_banked)]
			return "Each floor has a target: bank %s before your drops run out. You have %s and %d drops left." % [
				UiKit.ac(r.quota()), UiKit.ac(r.floor_banked), r.drops_left]
		"again":
			if r.quota_met():
				return "You reached the target. Drop once more to try a nudge."
			return "Drop another orb. You need %s more." % UiKit.ac(r.quota() - r.floor_banked)
		"finish": return "You reached the target. Finish the floor to keep what you banked."
		"clear": return "Floor cleared. Next is the workshop, where you improve the board."
		"pick": return "Pick one free peg, then choose where it goes. It stays on the board for the rest of the run."
		"aim_at_peg": return "Your new peg is on the board. Point the dots at it, then launch."
		"newpeg":
			var peg: Dictionary = practice.cfg.section("pegs")[r.sockets[practice.new_peg()]]
			if float(_peg_score["flat_ac"]) > 0.0:
				return "There it is: your %s just added %s to this drop." % [peg["name"], UiKit.ac(roundi(_peg_score["flat_ac"]))]
			return "There it is: your %s just raised this drop's multiplier by %.2f." % [peg["name"], float(_peg_score["add_mult"])]
		Practice.RETRY: return "The furnace got that one. In a real run the orb is gone and the drop is used up. Here you get both back. Try again."
		Practice.MORE_DROPS: return "Your drops ran out before you reached the target. That ends a real run. Here you get %d more." % Practice.DROPS
		Practice.MORE_NUDGE: return "You reached the target. There is one more thing to try, so here are more drops."
		Practice.MISSED_PEG: return "The orb missed your new peg. Point the dots at it and try again."
	return ""


# --- Showing it --------------------------------------------------------------

func _show(lesson_now: Dictionary) -> void:
	var held: bool = stops_board()
	_now = lesson_now
	_bubble.visible = not _now.is_empty()
	_shield.visible = holds()
	if app.board != null and (held or stops_board()):
		app.board.set_paused(stops_board())
	if _now.is_empty():
		return
	_text.text = _words(_now["id"])
	# Saved at every step, so that a crash comes back to it too.
	app.store_tutorial()
	_got_it.visible = holds()
	_bubble.reset_size()
	Sfx.play("ui_move")
	take_focus()


## A message that waits holds the focus. Otherwise the screen keeps it.
func take_focus() -> void:
	app.hold_screen(holds())
	if holds():
		_got_it.grab_focus()
	elif lesson() == "finish":
		# Launch would have the focus, and pressing it is not what is asked.
		(app.current_screen().find_child("Finish", true, false) as Control).grab_focus()


func _next() -> void:
	var id: String = lesson()
	if practice.notice == id:
		practice.notice = ""
	practice.teach(id)
	app.store_tutorial()
	_now = {}
	_show(_choose())
	if not stops_board():
		app.board.set_paused(false)
	take_focus()


func _spot(names: Array) -> Rect2:
	var out: Rect2 = Rect2()
	for id: String in names:
		var c: Control = app.current_screen().find_child(id, true, false) as Control
		if c != null and c.is_visible_in_tree():
			out = c.get_global_rect() if out.size == Vector2.ZERO else out.merge(c.get_global_rect())
	return out


func _on_board(from: Vector2, to: Vector2) -> Rect2:
	var b: StageBoard = app.board as StageBoard
	if b == null or not b.is_inside_tree():
		return Rect2()
	var a: Vector2 = b.global_position + b.point(from)
	return Rect2(a, b.global_position + b.point(to) - a)


func _launcher_rect() -> Rect2:
	var x: float = app.board.aim().get("x", 10.0)
	return _on_board(Vector2(x - 3.3, -0.9), Vector2(x + 3.3, 2.9))


func _aim_rect() -> Rect2:
	var a: Dictionary = app.board.aim()
	if a.is_empty():
		return Rect2()
	var limits: Array = app.board.aim_limits()["speed"]
	var angle: float = deg_to_rad(a["angle"])
	var tip: Vector2 = Vector2(a["x"], 1.5) + Vector2(sin(angle), cos(angle)) * StageBoard.reach(inverse_lerp(limits[0], limits[1], a["speed"]))
	return _on_board(tip - Vector2(1.3, 1.3), tip + Vector2(1.3, 1.3))


func _chute_rect() -> Rect2:
	var sim: BoardSim = (app.board as StageBoard).stage.sim
	var y: float = sim.def.raw["chute"]["y"]
	return _on_board(Vector2(sim.chute_x - sim.chute_w * 0.5 - 0.5, y - 0.6), Vector2(sim.chute_x + sim.chute_w * 0.5 + 0.5, y + 2.3))


func _peg_rect() -> Rect2:
	var at: Vector2 = BoardMap.places().get(practice.new_peg(), Vector2.ZERO)
	return _on_board(at - Vector2(0.9, 0.9), at + Vector2(0.9, 0.9)) if at != Vector2.ZERO else Rect2()


func _target() -> Rect2:
	return (_now["at"] as Callable).call() if not _now.is_empty() and (_now["at"] as Callable).is_valid() else Rect2()


## Beside what it describes: next to the board for things on it, otherwise
## above or below, whichever has the room.
func _place() -> void:
	if _now.is_empty():
		return
	var at: Rect2 = _target()
	var s: Vector2 = _bubble.size
	if at.size == Vector2.ZERO:
		_bubble.position = (size - s) * Vector2(0.5, 0.4)
		return
	var to: Vector2
	var middle: Vector2 = at.get_center()
	if middle.x > size.x * 0.28 and middle.x < size.x * 0.66 and at.size.x < size.x * 0.4:
		# On the board. The column on the right has room.
		to = Vector2(size.x * 0.665, middle.y - s.y * 0.5)
		# What the drop is worth stays in sight.
		if practice.run.state == RunState.DROPPING:
			to.y = maxf(to.y, size.y * 0.43)
	elif middle.x <= size.x * 0.28:
		to = Vector2(at.end.x + EDGE, at.position.y)
	elif at.size.y > size.y * 0.45:
		to = Vector2(size.x - s.x - EDGE * 2.0, EDGE)
	elif at.size.x > size.x * 0.4:
		to = Vector2(middle.x - s.x * 0.5, at.end.y + EDGE * 2.0)
	elif at.position.y > s.y + EDGE * 2.0:
		to = Vector2(middle.x - s.x * 0.5, at.position.y - s.y - EDGE)
	else:
		to = Vector2(middle.x - s.x * 0.5, at.end.y + EDGE)
	# What stands on the right is explained there, off the board.
	if middle.x > size.x * 0.66 and at.size.x < size.x * 0.4:
		to.x = maxf(to.x, size.x * 0.68)
	_bubble.position = to.clamp(Vector2.ONE * EDGE, size - s - Vector2.ONE * EDGE)


func _draw() -> void:
	if _now.is_empty():
		return
	var at: Rect2 = _target()
	if holds():
		_shade(at.grow(8.0) if at.size != Vector2.ZERO else Rect2())
	if at.size == Vector2.ZERO:
		return
	var box: Rect2 = at.grow(8.0)
	draw_rect(box, UiKit.GOLD, false, 5.0)
	# A line from the message to the thing, when they are apart.
	var b: Rect2 = _bubble.get_rect()
	if not b.grow(EDGE + 10.0).intersects(box):
		var from: Vector2 = b.get_center().clamp(b.position, b.end)
		from.x = b.position.x if box.end.x < b.position.x else b.end.x if box.position.x > b.end.x else from.x
		draw_line(from, Vector2(clampf(from.x, box.position.x, box.end.x), clampf(from.y, box.position.y, box.end.y)), UiKit.GOLD, 4.0, true)


## Darkens everything but the thing being explained.
func _shade(hole: Rect2) -> void:
	var tone: Color = Color(0.02, 0.025, 0.03, 0.5)
	if hole.size == Vector2.ZERO:
		draw_rect(Rect2(Vector2.ZERO, size), tone)
		return
	draw_rect(Rect2(0, 0, size.x, hole.position.y), tone)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), tone)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), tone)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), tone)
