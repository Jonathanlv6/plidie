class_name Ball
extends RefCounted
## The moving ball. Plain numbers only.

var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var spin := 0.0      ## rad/s, positive is clockwise on screen.
var angle := 0.0
var coins := 0       ## Always a whole number.
var hits := 0        ## Pegs and bumpers touched so far.
var outcome := ""    ## Empty while moving, then "bucket" or "fire".
var stall_x := 0.0
var stall_y := 0.0
var stall_ticks := 0
var pair_a := -1
var pair_b := -1
var pair_count := 0
var pair_y := 0.0
var contacts := {}   ## Element index -> last contact tick. Looked up, never iterated.

func copy() -> Ball:
	var o := Ball.new()
	o.x = x; o.y = y; o.vx = vx; o.vy = vy; o.spin = spin; o.angle = angle
	o.coins = coins; o.hits = hits; o.outcome = outcome
	o.stall_x = stall_x; o.stall_y = stall_y; o.stall_ticks = stall_ticks
	o.pair_a = pair_a; o.pair_b = pair_b; o.pair_count = pair_count; o.pair_y = pair_y
	o.contacts = contacts.duplicate()
	return o
