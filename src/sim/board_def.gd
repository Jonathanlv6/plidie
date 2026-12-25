class_name BoardDef
extends RefCounted
## One level's board as flat collider arrays plus a lookup grid. Never changes
## during a drop, so previews and copies can share one.

const REACH := 0.75 ## Ball radius, plus the furthest one sub-step can move, plus slack.
const MARKS := {"o": "peg", "G": "gold", "P": "pink", "X": "bumper"}

var raw := {}
var width := 0.0
var height := 0.0
var elements: Array[Dictionary] = []
var index := {}                        ## Element id -> index.
var wall_index := 0
var rim_index := 0

# One entry per collider. Circles have a == b.
var ax := PackedFloat64Array()
var ay := PackedFloat64Array()
var bx := PackedFloat64Array()
var by := PackedFloat64Array()
var cr := PackedFloat64Array()
var owner := PackedInt32Array()
var grid: Array[PackedInt32Array] = []
var grid_w := 0
var grid_h := 0

## The pegs and bumpers of a level: [{id, type, x, y}]. Ids look like "r2c5" and mean
## the same place on every level.
static func cells(level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var b := GameData.board()
	var rows: Array = GameData.levels()[level].rows
	for r in rows.size():
		var row: String = rows[r]
		var first := 1 if row.length() == 10 else 2
		for i in row.length():
			if MARKS.has(row[i]):
				var c := first + 2 * i
				out.append({"id": "r%dc%d" % [r, c], "type": MARKS[row[i]],
					"x": Det.q(b.first_x + b.half_step * c), "y": Det.q(b.first_y + b.row_step * r)})
	return out

## changes maps a peg's id to its new type, such as {"r2c5": "big_gold"}.
## The last one is kept, because most drops use the same board as the one before.
static func build(level: int, changes := {}) -> BoardDef:
	var key := [level, changes, GameData.levels()[level].rows].hash()
	if _last == null or key != _last_key:
		_last = BoardDef.new()
		_last._build(level, changes)
		_last_key = key
	return _last

static var _last: BoardDef
static var _last_key := 0

func _build(level: int, changes: Dictionary) -> void:
	raw = GameData.board()
	width = raw.width
	height = raw.height
	for e in cells(level):
		_add(e.id, changes.get(e.id, e.type), e)
	for i in raw.ramps.size():
		_add("ramp%d" % i, "ramp", {"points": raw.ramps[i]})
	wall_index = _add("wall", "wall", {})
	rim_index = _add("rim", "rim", {})
	_build_grid()

func _add(id: String, type: String, place: Dictionary) -> int:
	var m := {"coins": 0.0, "times": 1.0, "every_hit": false, "kick": 0.0}
	m.merge(place, true)
	m.merge(GameData.elements()[type], true)
	m.id = id
	m.type = type
	var i := elements.size()
	elements.append(m)
	index[id] = i
	if m.shape == "circle":
		_collider(m.x, m.y, m.x, m.y, m.r, i)
	elif m.shape == "segment":
		_collider(m.points[0][0], m.points[0][1], m.points[1][0], m.points[1][1], m.r, i)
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
