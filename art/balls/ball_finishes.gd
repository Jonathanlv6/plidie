class_name BallFinishes
extends RefCounted
## The 16 finishes the ball shader can draw, and the pattern seeds with a named look.
## Looks only: prices and odds belong to the rules.

const IDS: Array[String] = ["mill_scale", "thermal_burn", "verdigris", "anodized_patina", "damascus", "widmanstatten",
	"obsidian", "case_hardened", "anodized_fade", "marble_swirl", "kintsugi", "slag_gilded", "holofoil", "bismuth",
	"doppler", "void_glass"]
const NAMES: Array[String] = ["Mill-Scale Raw", "Thermal Burn", "Oxide Verdigris", "Anodized Patina", "Damascus Acid-Etch",
	"Widmanstätten Etch", "Obsidian Fracture", "Case Hardened", "Anodized Fade", "Marble Swirl", "Kintsugi Gold-Crack",
	"Slag-Gilded Foil", "Holofoil", "Bismuth Hopper", "Doppler", "Void Glass"]
const MATERIALS: Array[String] = ["brass", "steel", "glass"]

## finish id -> pattern seed -> [shader variant, name]
const CHASE := {
	"thermal_burn": {295: [1, "Peacock Blue"]},
	"damascus": {1: [1, "Bullseye"], 101: [1, "Bullseye"], 505: [1, "Bullseye"]},
	"case_hardened": {661: [1, "Abyss Blue Gem"], 387: [1, "Abyss Blue Gem"], 670: [1, "Abyss Blue Gem"],
		179: [2, "Blue Gem"], 955: [2, "Blue Gem"], 151: [2, "Blue Gem"], 321: [2, "Blue Gem"], 592: [2, "Blue Gem"], 905: [2, "Blue Gem"],
		78: [3, "Gold Gem"], 784: [3, "Gold Gem"]},
	"anodized_fade": {412: [1, "Full Fade"], 575: [1, "Full Fade"], 897: [1, "Full Fade"], 763: [2, "Crimson-Violet"]},
	"marble_swirl": {412: [1, "Fire & Ice"], 16: [1, "Fire & Ice"], 146: [1, "Fire & Ice"]},
	"kintsugi": {808: [1, "Sovereign Gold-Web"], 888: [1, "Sovereign Gold-Web"]},
	"doppler": {0: [1, "Black Pearl"], 417: [1, "Black Pearl"], 610: [1, "Black Pearl"], 425: [1, "Black Pearl"],
		415: [2, "Ruby"], 416: [3, "Sapphire"], 418: [4, "Emerald"]},
	"void_glass": {0: [1, "Event Horizon"], 7: [1, "Event Horizon"], 404: [1, "Event Horizon"], 777: [1, "Event Horizon"], 999: [1, "Event Horizon"]},
}

## Accepts a finish id or a display name. Anything unknown draws as raw metal.
static func index_of(finish: String) -> int:
	var i := IDS.find(finish)
	if i < 0:
		i = NAMES.find(finish)
	return maxi(i, 0)

static func chase_name(finish: String, pattern_seed: int) -> String:
	var entry: Array = CHASE.get(IDS[index_of(finish)], {}).get(pattern_seed, [])
	return entry[1] if entry else ""

## Sets every look parameter on an ball material. The same seed always gives the same ball.
static func apply(mat: ShaderMaterial, material: String, finish: String, pattern_seed: int, wear: float) -> void:
	var f := index_of(finish)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (pattern_seed + 1)
	mat.set_shader_parameter("base_material", maxi(MATERIALS.find(material), 0))
	mat.set_shader_parameter("finish", f)
	mat.set_shader_parameter("chase", CHASE.get(IDS[f], {}).get(pattern_seed, [0])[0])
	mat.set_shader_parameter("seed_offset", Vector3(rng.randf(), rng.randf(), rng.randf()) * 40.0 + Vector3.ONE * 3.0)
	mat.set_shader_parameter("seed_rand", Vector4(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	mat.set_shader_parameter("wear", clampf(wear, 0.0, 1.0))
