class_name RulesConfig
extends RefCounted
## Every tuning number, read from data/rules.json.

const DEFAULT_PATH: String = "res://data/rules.json"

var data: Dictionary = {}


static func load_default() -> RulesConfig:
	var cfg: RulesConfig = from_text(FileAccess.get_file_as_string(DEFAULT_PATH))
	cfg._add_board_numbers()
	return cfg


## Fuses and peg effects live in the board's own data, so they are read from
## there instead of being kept twice.
func _add_board_numbers() -> void:
	var board_floors: Array = GameData.floors()
	for i: int in floor_count():
		floors()[i].merge(board_floors[mini(i, board_floors.size() - 1)])
	for id: String in section("pegs"):
		var peg: Dictionary = section("pegs")[id]
		var e: Dictionary = GameData.elements()[id]
		peg["flat"] = float(e.get("flat_ac", 0.0))
		peg["add"] = float(e.get("add_mult", 0.0))
		peg["comp"] = float(e.get("comp_mult", 1.0))
		peg["max_hits"] = 1 if e.get("one_hit", false) else 99
		if float(e.get("risk", 0.0)) > 0.0:
			peg["shatter"] = float(e["risk"])
		peg["text"] = _peg_text(peg)


static func _peg_text(peg: Dictionary) -> String:
	var parts: Array[String] = []
	if peg["flat"] > 0.0:
		parts.append("+%d AC" % int(peg["flat"]))
	if peg["add"] > 0.0:
		parts.append("+%.2f multiplier" % peg["add"])
	if peg["comp"] != 1.0:
		parts.append("x%.2f yield" % peg["comp"])
	var text: String = " and ".join(parts) + (", once per drop." if peg["max_hits"] == 1 else " per hit.")
	if peg.has("shatter"):
		text += " The orb may shatter."
	return text


static func from_text(text: String) -> RulesConfig:
	var parsed: Variant = JSON.parse_string(text)
	assert(parsed is Dictionary, "rules.json is not a JSON object")
	var cfg: RulesConfig = RulesConfig.new()
	cfg.data = parsed
	return cfg


func section(name: String) -> Dictionary:
	return data[name]


func num(section_name: String, key: String) -> float:
	return float(section(section_name)[key])


func whole(section_name: String, key: String) -> int:
	return int(section(section_name)[key])


func floors() -> Array:
	return data["run"]["floors"]


func floor_count() -> int:
	return floors().size()


## Catalogue ids of a kind whose board needs are all met, in a stable order.
func available(kind: String, capabilities: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id: String in section(kind):
		var ok: bool = true
		for need: String in section(kind)[id]["needs"]:
			if not capabilities.has(need):
				ok = false
		if ok:
			out.append(id)
	out.sort()
	return out
