class_name GameData
## Loads and caches the JSON in res://data. All balance numbers live there.

static var _cache := {}

static func load_json(path: String) -> Dictionary:
	if not _cache.has(path):
		var text := FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text)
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

static func materials() -> Dictionary:
	return load_json("res://data/materials.json")

static func elements() -> Dictionary:
	return load_json("res://data/elements.json")

static func floors() -> Array:
	return load_json("res://data/floors.json").floors

static func board(id: String) -> Dictionary:
	return load_json("res://data/boards/%s.json" % id)
