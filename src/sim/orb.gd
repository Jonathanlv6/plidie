class_name Orb
extends RefCounted
## One moving orb, or one piece of a split orb. Plain numbers only.

var sim_id := 0
var parent := -1
var gen := 0
var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var spin := 0.0      ## rad/s, positive is clockwise on screen.
var angle := 0.0
var r := 0.5
var mass := 1.0
var share := 1.0     ## Part of the original orb's value that this piece carries.
var flat_ac := 0.0
var add_mult := 0.0
var comp_mult := 1.0
var chute_mult := 0.0
var peg_hits := 0
var risk_survived := 0
var outcome := ""    ## Empty while moving.
var cause := ""
var last_element := ""
var end_tick := -1
var miss_mm := -1.0
var held_until := -1
var held_by := -1
var ignore_until := -1
var stall_x := 0.0
var stall_y := 0.0
var stall_ticks := 0
var pair_a := -1
var pair_b := -1
var pair_count := 0
var pair_tick := 0
var pair_y := 0.0
var contacts := {}   ## Element index -> last contact tick. Looked up, never iterated.

func copy() -> Orb:
	var o := Orb.new()
	o.sim_id = sim_id; o.parent = parent; o.gen = gen
	o.x = x; o.y = y; o.vx = vx; o.vy = vy; o.spin = spin; o.angle = angle
	o.r = r; o.mass = mass; o.share = share
	o.flat_ac = flat_ac; o.add_mult = add_mult; o.comp_mult = comp_mult; o.chute_mult = chute_mult
	o.peg_hits = peg_hits; o.risk_survived = risk_survived; o.outcome = outcome; o.cause = cause; o.last_element = last_element
	o.end_tick = end_tick; o.miss_mm = miss_mm
	o.held_until = held_until; o.held_by = held_by; o.ignore_until = ignore_until
	o.stall_x = stall_x; o.stall_y = stall_y; o.stall_ticks = stall_ticks
	o.pair_a = pair_a; o.pair_b = pair_b; o.pair_count = pair_count; o.pair_tick = pair_tick; o.pair_y = pair_y
	o.contacts = contacts.duplicate()
	return o
