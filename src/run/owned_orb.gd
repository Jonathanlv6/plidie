class_name OwnedOrb
extends RefCounted
## One owned or loaned orb.

const LOANER_PREFIX: String = "loaner-"

var id: String = ""
var material: String = ""
var finish: String = ""
var pattern_seed: int = 0
var surface_float: float = 0.0
var value: int = 0
var loaner: bool = false
var drops: int = 0
var extractions: int = 0
var earned: int = 0


static func mint(cfg: RulesConfig, profile_seed: int, serial: int) -> OwnedOrb:
	var r: RandomNumberGenerator = SeedStream.rng(profile_seed, "mint/%d" % serial)
	var materials: Array[String] = []
	materials.assign(cfg.section("materials").keys())
	return _roll(cfg, r, serial, SeedStream.weighted(r, materials, cfg.section("materials")))


static func mint_material(cfg: RulesConfig, profile_seed: int, serial: int, material_id: String) -> OwnedOrb:
	return _roll(cfg, SeedStream.rng(profile_seed, "mint/%d" % serial), serial, material_id)


## One of the free orbs every run may start with. It exists for that run only.
static func mint_loaner(cfg: RulesConfig, number: int) -> OwnedOrb:
	var o: OwnedOrb = OwnedOrb.new()
	o.id = LOANER_PREFIX + str(number)
	o.material = cfg.section("hub")["loaner_material"]
	o.finish = "mill_scale"
	o.surface_float = cfg.num("hub", "loaner_float")
	o.value = int(cfg.section("materials")[o.material]["base"])
	o.loaner = true
	return o


static func _roll(cfg: RulesConfig, r: RandomNumberGenerator, serial: int, material_id: String) -> OwnedOrb:
	var o: OwnedOrb = OwnedOrb.new()
	o.id = "orb-%06d" % serial
	o.material = material_id
	var finishes: Array[String] = []
	for id: String in cfg.section("finishes"):
		if cfg.section("finishes")[id]["suits"].has(material_id):
			finishes.append(id)
	o.finish = SeedStream.weighted(r, finishes, cfg.section("finishes"))
	o.pattern_seed = r.randi_range(0, 999)
	var brackets: Array = cfg.data["float_brackets"]
	var total: float = 0.0
	for b: Array in brackets:
		total += float(b[2])
	var roll: float = r.randf() * total
	var raw: float = 1.0
	for b: Array in brackets:
		roll -= float(b[2])
		if roll < 0.0:
			raw = lerpf(float(b[0]), float(b[1]), r.randf())
			break
	var f: Dictionary = cfg.section("finishes")[o.finish]
	o.surface_float = clampf(lerpf(float(f["float_min"]), float(f["float_max"]), raw), 0.0, 1.0)
	o.value = Formulas.appraise(cfg, o)
	return o


func to_dict() -> Dictionary:
	return {
		"id": id, "material": material, "finish": finish, "pattern_seed": pattern_seed, "float": surface_float,
		"value": value, "loaner": loaner, "drops": drops, "extractions": extractions, "earned": earned,
	}


## Null when the data does not describe a valid orb.
static func from_dict(d: Dictionary, cfg: RulesConfig) -> OwnedOrb:
	if not (d.get("id") is String and d.get("loaner") is bool):
		return null
	var finish_id: Variant = cfg.section("old_finish_ids").get(d.get("finish"), d.get("finish"))
	if not cfg.section("materials").has(d.get("material")) or not cfg.section("finishes").has(finish_id):
		return null
	var o: OwnedOrb = OwnedOrb.new()
	o.id = d["id"]
	o.material = d["material"]
	o.finish = finish_id
	o.pattern_seed = int(d.get("pattern_seed", 0))
	o.surface_float = float(d.get("float", 0.0))
	o.value = int(d.get("value", 0))
	o.loaner = d["loaner"]
	o.drops = int(d.get("drops", 0))
	o.extractions = int(d.get("extractions", 0))
	o.earned = int(d.get("earned", 0))
	if o.id.is_empty() or o.value < 0 or o.surface_float < 0.0 or o.surface_float > 1.0 or o.pattern_seed < 0 or o.pattern_seed > 999:
		return null
	return o
