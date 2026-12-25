class_name BallFinishes
extends RefCounted
## The 16 finishes the ball shader can draw, and the pattern seeds with a named look. Looks only.

const IDS: Array[String] = ["mill_scale", "thermal_burn", "verdigris", "anodized_patina", "damascus", "widmanstatten",
	"obsidian", "case_hardened", "anodized_fade", "marble_swirl", "kintsugi", "slag_gilded", "holofoil", "bismuth",
	"doppler", "void_glass"]
const MATERIALS: Array[String] = ["brass", "steel", "glass"]

## finish id -> pattern seed -> shader variant
const CHASE := {
	"thermal_burn": {295: 1},
	"damascus": {1: 1, 101: 1, 505: 1},
	"case_hardened": {661: 1, 387: 1, 670: 1,
		179: 2, 955: 2, 151: 2, 321: 2, 592: 2, 905: 2,
		78: 3, 784: 3},
	"anodized_fade": {412: 1, 575: 1, 897: 1, 763: 2},
	"marble_swirl": {412: 1, 16: 1, 146: 1},
	"kintsugi": {808: 1, 888: 1},
	"doppler": {0: 1, 417: 1, 610: 1, 425: 1,
		415: 2, 416: 3, 418: 4},
	"void_glass": {0: 1, 7: 1, 404: 1, 777: 1, 999: 1},
}

## Sets every look parameter on a ball material. The same seed always gives the same ball.
static func apply(mat: ShaderMaterial, material: String, finish: String, pattern_seed: int, wear: float) -> void:
	var f := maxi(IDS.find(finish), 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (pattern_seed + 1)
	mat.set_shader_parameter("base_material", maxi(MATERIALS.find(material), 0))
	mat.set_shader_parameter("finish", f)
	mat.set_shader_parameter("chase", CHASE.get(IDS[f], {}).get(pattern_seed, 0))
	mat.set_shader_parameter("seed_offset", Vector3(rng.randf(), rng.randf(), rng.randf()) * 40.0 + Vector3.ONE * 3.0)
	mat.set_shader_parameter("seed_rand", Vector4(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	mat.set_shader_parameter("wear", clampf(wear, 0.0, 1.0))
