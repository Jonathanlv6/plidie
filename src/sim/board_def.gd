class_name BoardDef
extends RefCounted
## A board turned into flat collider arrays plus a lookup grid. Never changes
## during a drop, so previews and replays can share one.

const REACH := 0.75 ## Largest orb radius plus the furthest one sub-step can move, plus slack.

var id := ""
var raw := {}
var width := 20.0
var height := 30.0
var elements: Array[Dictionary] = []   ## Merged element data, in file order.
var index := {}                        ## Element id -> index.
var wall_index := 0
var lip_index := 0
var shutter_index := 0
var tulips: Array[int] = []
var chuckers: Array[int] = []

# One entry per collider. Circles have a == b.
var ax := PackedFloat64Array()
var ay := PackedFloat64Array()
var bx := PackedFloat64Array()
var by := PackedFloat64Array()
var cr := PackedFloat64Array()
var owner := PackedInt32Array()
var grid: Array[PackedInt32Array] = []
var grid_w := 20
var grid_h := 30

## peg_changes maps an element id to a new type, such as {"a3": "mult_peg"}.
## "" removes a peg. The ids of open studs work too, and start empty.
static func build(board_id: String, peg_changes := {}, risk_count := 0) -> BoardDef:
	var d := BoardDef.new()
	d._build(GameData.board(board_id), peg_changes, risk_count)
	return d

func _build(data: Dictionary, peg_changes: Dictionary, risk_count: int) -> void:
	raw = data
	id = data.id
	width = data.width
	height = data.height
	var types := GameData.elements()
	var risk: Array = (data.risk_slots as Array).slice(0, risk_count)
	for e: Dictionary in data.elements:
		var type: String = e.type
		if e.id in risk:
			type = "risk_peg"
		if peg_changes.has(e.id):
			type = peg_changes[e.id] if peg_changes[e.id] != "" else "empty"
		_add(e.id, type, types[type], e)
	for e: Dictionary in data.get("studs", []):
		var type: String = peg_changes.get(e.id, "")
		_add(e.id, type if type != "" else "empty", types[type if type != "" else "empty"], e)
	wall_index = _add("wall", "wall", types.wall, {})
	lip_index = _add("chute_lip", "chute_lip", types.chute_lip, {})
	shutter_index = _add("shutter", "shutter", types.shutter, {})
	_build_grid()

func _add(eid: String, type: String, defaults: Dictionary, e: Dictionary) -> int:
	var m := {"flat_ac": 0.0, "add_mult": 0.0, "comp_mult": 1.0, "one_hit": false, "risk": 0.0, "kick": 0.0, "restitution": 0.5, "friction": 0.1}
	m.merge(defaults, true)
	m.merge(e, true)
	m.id = eid
	m.type = type
	var i := elements.size()
	elements.append(m)
	index[eid] = i
	match m.shape:
		"circle":
			_collider(m.x, m.y, m.x, m.y, m.r, i)
			if type == "tulip":
				tulips.append(i)
		"segment":
			for k in range(1, m.points.size()):
				_collider(m.points[k - 1][0], m.points[k - 1][1], m.points[k][0], m.points[k][1], m.r, i)
		"sensor":
			chuckers.append(i)
	return i

func _collider(x1: float, y1: float, x2: float, y2: float, r: float, i: int) -> void:
	ax.append(x1); ay.append(y1); bx.append(x2); by.append(y2); cr.append(r); owner.append(i)

func _build_grid() -> void:
	grid_w = int(ceilf(width))
	grid_h = int(ceilf(height))
	for gy in grid_h:
		for gx in grid_w:
			var list := PackedInt32Array()
			for c in cr.size():
				# Circle around the cell against the collider: cheap and never misses.
				if Det.seg_dist(gx + 0.5, gy + 0.5, ax[c], ay[c], bx[c], by[c]) <= 0.7072 + cr[c] + REACH:
					list.append(c)
			grid.append(list)

func near(x: float, y: float) -> PackedInt32Array:
	var gx := clampi(int(floorf(x)), 0, grid_w - 1)
	var gy := clampi(int(floorf(y)), 0, grid_h - 1)
	return grid[gy * grid_w + gx]
