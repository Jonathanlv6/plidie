class_name GameData
## Loads and caches the JSON in res://data. All balance numbers live there.

const FILES: Array[String] = ["tuning", "elements", "levels", "rules"]

static var _cache := {}

static func load_json(path: String) -> Dictionary:
	if not _cache.has(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert(parsed is Dictionary, "Bad JSON: " + path)
		_cache[path] = _snap(parsed)
	return _cache[path]

static func _snap(v: Variant) -> Variant:
	if v is float:
		return Det.q(v)
	if v is Array:
		return (v as Array).map(_snap)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _snap(v[k])
		return out
	return v

static func tuning() -> Dictionary:
	return load_json("res://data/tuning.json")

static func elements() -> Dictionary:
	return load_json("res://data/elements.json")

static func board() -> Dictionary:
	return load_json("res://data/levels.json").board

static func levels() -> Array:
	return load_json("res://data/levels.json").levels

static func rules() -> Dictionary:
	return load_json("res://data/rules.json")

## Why the game cannot start, or "".
static func problem() -> String:
	for file in FILES:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
		if not data is Dictionary or (data as Dictionary).is_empty():
			return "data/%s.json" % file
	return ""
