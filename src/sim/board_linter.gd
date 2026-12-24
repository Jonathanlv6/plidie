class_name BoardLinter
## Geometry rules every board must pass. Returns a list of problems.

const MIN_GAP := 1.35
const MAX_BLOCKED_GAP := 0.60

static func check(d: BoardDef) -> PackedStringArray:
	var bad := PackedStringArray()
	var n := d.cr.size()
	for i in n:
		var a := d.elements[d.owner[i]]
		for j in range(i + 1, n):
			if d.owner[i] == d.owner[j]:
				continue
			var b := d.elements[d.owner[j]]
			if [a.type, b.type] == ["gate_post", "gate_post"]:
				continue # The gate throat has its own size, checked below.
			_gap(bad, _seg_seg(d, i, j) - d.cr[i] - d.cr[j], a.id, b.id)
		if a.shape == "circle":
			_gap(bad, minf(d.ax[i], d.width - d.ax[i]) - d.cr[i], a.id, "wall")
			if Det.seg_dist(d.ax[i], d.ay[i], 2.0, 1.5, 18.0, 1.5) - d.cr[i] < 1.75:
				bad.append("%s is inside the launch bay" % a.id)
		elif d.ay[i] > 2.0 and not _is_underside(d, i):
			var slope := absf(atan2(d.by[i] - d.ay[i], absf(d.bx[i] - d.ax[i])))
			if rad_to_deg(slope) < 12.0:
				bad.append("%s is flatter than 12 degrees" % a.id)
	for i in d.chuckers:
		if d.elements[i].half_width * 2.0 < MIN_GAP:
			bad.append("%s is too narrow" % d.elements[i].id)
	# The chute at both ends of its track, at its widest.
	var c: Dictionary = d.raw.chute
	var half := 1.5 + 2.0 * float(c.lip_r)
	_gap(bad, c.x - c.travel - half, "chute", "wall")
	for i in n:
		if d.elements[d.owner[i]].type == "cheek":
			continue
		var y := maxf(d.ay[i], d.by[i])
		if y < c.y:
			for k in 41:
				var cx: float = c.x + c.travel * (k / 20.0 - 1.0)
				for lx: float in [cx - 1.5 - c.lip_r, cx + 1.5 + c.lip_r]:
					var g: float = Det.seg_dist(lx, c.y, d.ax[i], d.ay[i], d.bx[i], d.by[i]) - c.lip_r - d.cr[i]
					if g < MIN_GAP:
						bad.append("%s is %.2f D from the chute lip" % [d.elements[d.owner[i]].id, g])
	return bad

## True if another part of the same element covers this one from above.
static func _is_underside(d: BoardDef, i: int) -> bool:
	for j in d.cr.size():
		if j != i and d.owner[j] == d.owner[i] and d.ay[j] + d.by[j] < d.ay[i] + d.by[i]:
			return true
	return false

static func _gap(bad: PackedStringArray, g: float, a: String, b: String) -> void:
	if g < MIN_GAP - 0.0001 and g > MAX_BLOCKED_GAP:
		bad.append("%s and %s are %.2f D apart (needs %.2f or more)" % [a, b, g, MIN_GAP])

static func _seg_seg(d: BoardDef, i: int, j: int) -> float:
	# Good enough here: board segments never cross.
	var m := Det.seg_dist(d.ax[i], d.ay[i], d.ax[j], d.ay[j], d.bx[j], d.by[j])
	m = minf(m, Det.seg_dist(d.bx[i], d.by[i], d.ax[j], d.ay[j], d.bx[j], d.by[j]))
	m = minf(m, Det.seg_dist(d.ax[j], d.ay[j], d.ax[i], d.ay[i], d.bx[i], d.by[i]))
	return minf(m, Det.seg_dist(d.bx[j], d.by[j], d.ax[i], d.ay[i], d.bx[i], d.by[i]))
