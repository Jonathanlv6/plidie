class_name BoardView
extends Control
## Fits the board into the space it gets, and turns mouse, keys and pad into play.

signal dropped()
signal pushed(dir: int)
signal placed(id: String)

const AROUND := 0.5       ## Space around the board, in D.
const MOVE_SPEED := 13.0  ## How fast held keys and sticks move the launcher, D/s.

var stage := BoardStage.new()
var placing := false      ## The player picks pegs, not a place to drop.
var free: Array[String] = []
var cursor := ""          ## The peg that would be picked now.
var mark := ""            ## Peg type to point at, or "bucket".

var _over := Node2D.new()
var _time := 0.0
var _fresh := 0.0         ## Seconds since the last drop, so a double click never pushes.

func _init() -> void:
	name = "Board"
	add_child(stage)
	stage.add_child(_over)
	_over.draw.connect(_draw_over)
	resized.connect(_fit)

func _fit() -> void:
	var b := GameData.board()
	var full := Vector2(b.width + AROUND * 2.0, b.height + AROUND * 2.0) * BoardStage.PX
	var s := minf(size.x / full.x, size.y / full.y)
	stage.scale = Vector2.ONE * s
	stage.position = (size - full * s) / 2.0 + Vector2.ONE * AROUND * BoardStage.PX * s

## A place on the board, given in D, in this control's own pixels.
func point(at: Vector2) -> Vector2:
	return stage.position + at * BoardStage.PX * stage.scale.x

func board_at(pixel: Vector2) -> Vector2:
	return (pixel - stage.position) / stage.scale.x / BoardStage.PX

func start_placing(pegs: Array[String]) -> void:
	placing = true
	free = pegs
	if cursor not in free:
		cursor = _nearest(Vector2(GameData.board().width / 2.0, 8.0), 1000.0)

func _where(id: String) -> Vector2:
	var e: Dictionary = stage.sim.def.elements[stage.sim.def.index[id]]
	return Vector2(e.x, e.y)

func _nearest(at: Vector2, within: float) -> String:
	var best := ""
	for id in free:
		var d := _where(id).distance_to(at)
		if d < within:
			best = id
			within = d
	return best

## Moves the cursor to the closest peg in a direction.
func _step_cursor(way: Vector2) -> void:
	var from := _where(cursor)
	var best := ""
	var cost := 1.0e9
	for id in free:
		var d := _where(id) - from
		var along := d.dot(way)
		var c := along + 2.5 * absf(d.dot(way.orthogonal()))
		if along > 0.1 and c < cost:
			best = id
			cost = c
	if best != "":
		cursor = best
		Sfx.play("ui_move")

func _process(dt: float) -> void:
	_time += dt
	_fresh += dt
	_over.queue_redraw()
	stage.move_child(_over, -1)
	if placing:
		for way: Array in [["left", Vector2.LEFT], ["right", Vector2.RIGHT], ["up", Vector2.UP], ["down", Vector2.DOWN]]:
			if Input.is_action_just_pressed(way[0]) and cursor != "":
				_step_cursor(way[1])
	elif stage.mode == BoardStage.Mode.AIMING:
		var way := Input.get_axis("left", "right")
		if way != 0.0:
			stage.set_x(stage.x + way * MOVE_SPEED * dt)
	elif stage.mode == BoardStage.Mode.RUNNING:
		for dir: int in [-1, 1]:
			if Input.is_action_just_pressed("left" if dir < 0 else "right") and _fresh > 0.12:
				pushed.emit(dir)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("drop") and (placing or stage.mode == BoardStage.Mode.AIMING):
		get_viewport().set_input_as_handled()
		_act()

func _act() -> void:
	if placing:
		if cursor != "":
			placed.emit(cursor)
	elif stage.mode == BoardStage.Mode.AIMING:
		_fresh = 0.0
		dropped.emit()

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var at := board_at((event as InputEventMouse).position)
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if placing:
		var over := _nearest(at, 1.4)
		if over != "":
			cursor = over
			if click:
				_act()
	elif stage.mode == BoardStage.Mode.AIMING:
		stage.set_x(at.x)
		if click:
			_act()
	elif stage.mode == BoardStage.Mode.RUNNING and click and _fresh > 0.25:
		pushed.emit(-1 if at.x < stage.sim.ball.x else 1)
	if click:
		accept_event()

func _draw_over() -> void:
	var px := BoardStage.PX
	var beat := 0.5 + 0.5 * sin(_time * 6.0)
	if stage.mode == BoardStage.Mode.EMPTY:
		return
	if placing:
		for id in free:
			_over.draw_arc(_where(id) * px, (0.44 + 0.06 * beat) * px, 0, TAU, 32, Color("ffb300"), 5.0, true)
		if cursor != "":
			_over.draw_arc(_where(cursor) * px, 0.85 * px, 0, TAU, 40, Color("1b2b4d"), 14.0, true)
			_over.draw_arc(_where(cursor) * px, 0.85 * px, 0, TAU, 40, Color.WHITE, 7.0, true)
	elif mark == "bucket":
		var at := Vector2(BoardSim.bucket_at(stage.config, stage._clock), GameData.board().bucket_y - 0.9 - 0.35 * beat) * px
		for grow: float in [9.0, 0.0]:
			var s := 0.75 * px + grow
			_over.draw_colored_polygon(PackedVector2Array([at + Vector2(-s, -s * 0.7 - grow * 0.4), at + Vector2(s, -s * 0.7 - grow * 0.4), at + Vector2(0, s * 0.6 + grow * 0.4)]), Color("1b2b4d") if grow > 0.0 else Color("35c463"))
	elif mark != "":
		for e in stage.sim.def.elements:
			if e.type == mark:
				_over.draw_arc(Vector2(e.x, e.y) * px, (e.r + 0.2 + 0.12 * beat) * px, 0, TAU, 40, Color("1b2b4d"), 6.0, true)
