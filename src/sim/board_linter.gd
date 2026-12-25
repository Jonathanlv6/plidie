class_name BoardLinter
## Rules every level's board must pass, so that a ball can never be trapped.

const MIN_GAP := 1.3

static func check(d: BoardDef) -> PackedStringArray:
	var bad := PackedStringArray()
	var n := d.cr.size()
	for i in n:
		var a := d.elements[d.owner[i]]
		for j in range(i + 1, n):
			_gap(bad, _apart(d, i, j) - d.cr[i] - d.cr[j], a.id, d.elements[d.owner[j]].id)
		if a.shape == "circle":
			_gap(bad, minf(d.ax[i], d.width - d.ax[i]) - d.cr[i], a.id, "wall")
			if d.ay[i] - d.cr[i] - float(GameData.tuning().launch_y) < 1.0:
				bad.append("%s is too close to the launcher" % a.id)
		elif absf(d.by[i] - d.ay[i]) / absf(d.bx[i] - d.ax[i]) < 0.2:
			bad.append("%s is too flat" % a.id)
	return bad

## The bucket must stay between the ramps, at its widest and furthest out.
static func check_bucket(d: BoardDef, bucket: float, travel: float) -> PackedStringArray:
	var bad := PackedStringArray()
	var rim: float = d.raw.rim_r
	for i in d.cr.size():
		if d.elements[d.owner[i]].type == "ramp":
			var tip := minf(d.bx[i], d.width - d.bx[i])
			var left := d.width * 0.5 - travel - bucket * 0.5 - rim * 2.0
			_gap(bad, Det.dist(tip, d.by[i], left + rim, d.raw.bucket_y) - rim - d.cr[i], "bucket", d.elements[d.owner[i]].id)
	return bad

static func _gap(bad: PackedStringArray, g: float, a: String, b: String) -> void:
	if g < MIN_GAP - 0.0001:
		bad.append("%s and %s are %.2f D apart (needs %.2f)" % [a, b, g, MIN_GAP])

static func _apart(d: BoardDef, i: int, j: int) -> float:
	# Good enough here: ramps never cross.
	return minf(minf(Det.seg_dist(d.ax[i], d.ay[i], d.ax[j], d.ay[j], d.bx[j], d.by[j]), Det.seg_dist(d.bx[i], d.by[i], d.ax[j], d.ay[j], d.bx[j], d.by[j])),
		minf(Det.seg_dist(d.ax[j], d.ay[j], d.ax[i], d.ay[i], d.bx[i], d.by[i]), Det.seg_dist(d.bx[j], d.by[j], d.ax[i], d.ay[i], d.bx[i], d.by[i])))
