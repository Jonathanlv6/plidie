class_name Det
## Maths that gives the same bits on every platform.
## Only + - * / sqrt floor round on 64-bit floats. Never use Vector2 (32-bit),
## sin(), cos(), pow() or atan2() inside src/sim.

## Snaps numbers read from JSON, so parser rounding can never differ.
static func q(v: float) -> float:
	return roundf(v * 1000000.0) / 1000000.0

static func dsin(a: float) -> float:
	var x := a - TAU * floorf(a / TAU + 0.5)
	if x > PI * 0.5:
		x = PI - x
	elif x < -PI * 0.5:
		x = -PI - x
	var x2 := x * x
	var s := 1.0
	for k in [272.0, 210.0, 156.0, 110.0, 72.0, 42.0, 20.0, 6.0]:
		s = 1.0 - x2 / k * s
	return x * s

static func dcos(a: float) -> float:
	return dsin(a + PI * 0.5)

static func dist(ax: float, ay: float, bx: float, by: float) -> float:
	var dx := bx - ax
	var dy := by - ay
	return sqrt(dx * dx + dy * dy)

## Distance from a point to a segment.
static func seg_dist(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
	var ex := bx - ax
	var ey := by - ay
	var l2 := ex * ex + ey * ey
	var u := 0.0
	if l2 > 0.0:
		u = clampf(((px - ax) * ex + (py - ay) * ey) / l2, 0.0, 1.0)
	return dist(px, py, ax + ex * u, ay + ey * u)
