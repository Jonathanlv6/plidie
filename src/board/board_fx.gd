class_name BoardFx
extends Node2D
## Aim dots, sparks and score pop-ups, drawn over the board. Looks only.

const PX := 32.0

var preview := PackedVector2Array()
var _sparks: Array[Dictionary] = []
var _pops: Array[Dictionary] = []

func burst(x: float, y: float, dir: Vector2, color: Color, count: int, speed: float) -> void:
	for i in count:
		if _sparks.size() > 240:
			return
		var v := (dir.rotated(randf_range(-1.0, 1.0)) * randf_range(0.3, 1.0)) * speed
		_sparks.append({"p": Vector2(x, y) * PX, "v": v * PX, "t": randf_range(0.15, 0.4), "c": color})

func pop(x: float, y: float, text: String, color: Color) -> void:
	_pops.append({"p": Vector2(x, y - 0.6) * PX, "t": 0.9, "s": text, "c": color})

func clear() -> void:
	_sparks.clear()
	_pops.clear()
	preview = PackedVector2Array()

func _process(dt: float) -> void:
	for s in _sparks:
		s.t -= dt
		s.v.y += 40.0 * PX * dt
		s.p += s.v * dt
	for p in _pops:
		p.t -= dt
		p.p.y -= 34.0 * dt
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s.t > 0.0)
	_pops = _pops.filter(func(p: Dictionary) -> bool: return p.t > 0.0)
	queue_redraw()

func _draw() -> void:
	# Dots at even spacing, gold then fading amber.
	var total := 0.0
	for i in range(1, preview.size()):
		total += preview[i].distance_to(preview[i - 1])
	var run := 0.0
	var next := 0.9
	for i in range(1, preview.size()):
		var seg := preview[i].distance_to(preview[i - 1])
		while next <= run + seg and seg > 0.0:
			var k := next / maxf(total, 0.01)
			var at := preview[i - 1].lerp(preview[i], (next - run) / seg) * PX
			var c := Color("ffd98a") if k < 0.6 else Color("f2a93b")
			draw_circle(at, 3.0 - k, Color(c, 1.0 if k < 0.6 else 1.0 - (k - 0.6) * 2.0))
			next += 0.38
		run += seg
	for s in _sparks:
		draw_line(s.p, s.p - s.v * 0.018, Color(s.c, clampf(s.t * 5.0, 0.0, 1.0)), 1.6)
	var f := ThemeDB.fallback_font
	for p in _pops:
		var a := clampf(p.t * 2.0, 0.0, 1.0)
		var w := f.get_string_size(p.s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string_outline(f, p.p - Vector2(w / 2, 0), p.s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, a * 0.8))
		draw_string(f, p.p - Vector2(w / 2, 0), p.s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(p.c, a))
