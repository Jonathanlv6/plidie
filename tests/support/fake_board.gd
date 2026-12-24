class_name FakeBoard
extends BoardAdapter
## Stand-in for the real board: plays a made-up result as a short animation.

var cfg: RulesConfig
## Seconds a drop takes on screen.
var play_time: float = 4.0

var _spec: DropSpec
var _result: DropResult
var _time: float = 0.0
var _paused: bool = false
var _nudges: int = 0
var _view: Control


func _init(config: RulesConfig) -> void:
	cfg = config
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	add_child(_view)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func capabilities() -> Array[String]:
	return ALL_CAPABILITIES


func prepare(spec: DropSpec) -> void:
	_spec = spec
	_result = null
	_view.queue_redraw()


func start_drop(spec: DropSpec) -> void:
	_spec = spec
	_result = FakeSimulator.simulate(cfg, spec)
	_time = 0.0
	_nudges = spec.nudges


func use_consumable(id: String, numbers: Dictionary) -> void:
	if _result == null:
		return
	if id == "overcharge":
		_nudges += int(numbers["nudges"])
	elif id == "tether":
		_result.outcome = DropResult.ABORTED
		_result.split = false
		_result.pieces = []
		_time = play_time


func nudge(_direction: Vector2) -> void:
	if _result != null and _nudges > 0 and not _paused:
		_nudges -= 1


func set_paused(paused: bool) -> void:
	_paused = paused


func cancel_drop() -> void:
	_result = null


func _process(delta: float) -> void:
	if _result == null or _paused:
		return
	_time += delta
	var t: float = clampf(_time / play_time, 0.0, 1.0)
	var piece: Dictionary = {
		"flat_ac": _result.flat_ac * t, "add_mult": _result.add_mult * t,
		"comp_mult": lerpf(1.0, _result.comp_mult, t), "peg_hits": roundi(_result.peg_hits * t),
	}
	live_changed.emit({"pieces": [piece], "fuse_left_s": _spec.fuse_s * (1.0 - t * 0.8), "nudges_left": _nudges})
	_view.queue_redraw()
	if t >= 1.0:
		var done: DropResult = _result
		_result = null
		drop_finished.emit(done)


func _draw_view() -> void:
	var s: Vector2 = _view.size
	_view.draw_style_box(UiKit.box(UiKit.VAULT, UiKit.BRASS, 4, 8), Rect2(Vector2.ZERO, s))
	for y: int in 9:
		for x: int in 7 - y % 2:
			var p: Vector2 = Vector2((x + 0.5 + 0.5 * (y % 2)) / 7.0 * s.x, s.y * (0.16 + 0.075 * y))
			_view.draw_circle(p, 7.0, UiKit.BRASS_DIM, true, -1.0, true)
	_view.draw_rect(Rect2(s.x * 0.4, s.y * 0.85, s.x * 0.2, 14), UiKit.GOLD)
	_view.draw_rect(Rect2(0, s.y * 0.95, s.x, s.y * 0.05), Color("6b2410"))
	_view.draw_string(UiKit.mono_font(), Vector2(0, 40), "PLACEHOLDER BOARD", HORIZONTAL_ALIGNMENT_CENTER, s.x, 22, UiKit.MUTED)
	if _spec == null:
		return
	var t: float = clampf(_time / play_time, 0.0, 1.0) if _result != null else 0.0
	var at: Vector2 = Vector2(s.x * (0.5 + 0.28 * sin(t * 11.0) * t * (1.0 - t) * 4.0), s.y * (0.08 + 0.77 * t))
	_view.draw_circle(at, 18.0, UiKit.MATERIAL_COLORS[_spec.orb["material"]], true, -1.0, true)
	_view.draw_arc(at, 18.0, 0.0, TAU, 32, UiKit.IVORY, 2.0, true)
