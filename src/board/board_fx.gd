class_name BoardFx
extends Node2D
## The dotted path, sparks and "+5" pop-ups, drawn over the board. Looks only.

const PX := BoardArt.PX

var path := PackedVector2Array()
var _sparks: Array[Dictionary] = []
var _pops: Array[Dictionary] = []

func burst(x: float, y: float, dir: Vector2, color: Color, count: int, speed: float) -> void:
	for i in count:
		if _sparks.size() > 200:
			return
		var v := (dir.rotated(randf_range(-1.0, 1.0)) * randf_range(0.3, 1.0)) * speed
		_sparks.append({"p": Vector2(x, y) * PX, "v": v * PX, "t": randf_range(0.2, 0.5), "c": color})

func pop(x: float, y: float, text: String, color: Color, edge: Color, size: int) -> void:
	_pops.append({"p": Vector2(x, y - 0.7) * PX, "t": 1.0, "s": text, "c": color, "e": edge, "z": size})

func _process(dt: float) -> void:
	for s in _sparks:
		s.t -= dt
		s.v.y += 26.0 * PX * dt
		s.p += s.v * dt
	for p in _pops:
		p.t -= dt
		p.p.y -= 50.0 * dt
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s.t > 0.0)
	_pops = _pops.filter(func(p: Dictionary) -> bool: return p.t > 0.0)
	queue_redraw()

func _draw() -> void:
	var run := 0.0
	var next := 0.95
	for i in range(1, path.size()):
		var seg := path[i].distance_to(path[i - 1])
		while next <= run + seg and seg > 0.0:
			var at := path[i - 1].lerp(path[i], (next - run) / seg) * PX
			draw_circle(at, 8.0, Color("1f4f91"), true, -1.0, true)
			draw_circle(at, 5.0, Color.WHITE, true, -1.0, true)
			next += 0.52
		run += seg
	for s in _sparks:
		draw_circle(s.p, 2.0 + 7.0 * s.t, Color(s.c, clampf(s.t * 5.0, 0.0, 1.0)), true, -1.0, true)
	for p in _pops:
		var a := clampf(p.t * 3.0, 0.0, 1.0)
		var grow := 1.0 + 0.5 * clampf((p.t - 0.85) / 0.15, 0.0, 1.0)
		UiKit.draw_centred(self, p.s, p.p, roundi(p.z * grow), Color(p.c, a), Color(p.e, a), 12)
