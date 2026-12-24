class_name Pcg32
extends RefCounted
## Small seeded random stream (PCG32). Give each purpose its own stream id, so
## a cosmetic roll can never change a gameplay roll.

var state := 0
var inc := 1

func _init(seed_value := 0, stream := 0) -> void:
	inc = (stream << 1) | 1
	state = 0
	next_u32()
	state += seed_value
	next_u32()

func next_u32() -> int:
	var old := state
	state = old * 6364136223846793005 + inc
	# Logical (unsigned) shifts on a signed 64-bit int.
	var a := (old >> 18) & 0x3FFFFFFFFFFF
	var x := (((a ^ old) >> 27) & 0x1FFFFFFFFF) & 0xFFFFFFFF
	var rot := (old >> 59) & 31
	return ((x >> rot) | (x << ((32 - rot) & 31))) & 0xFFFFFFFF

## Uniform in [0, 1).
func next_float() -> float:
	return float(next_u32()) / 4294967296.0

func copy() -> Pcg32:
	var c := Pcg32.new()
	c.state = state
	c.inc = inc
	return c
