class_name SeedStream
extends RefCounted
## Independent random streams derived from one seed. Each stream depends only on
## its own key, so using one can never shift another, and nothing needs saving.


static func derive(base_seed: int, key: String) -> int:
	# 64-bit FNV-1a. GDScript integers wrap on overflow, which is what it needs.
	var h: int = -3750763034362895579
	for b: int in ("%d|%s" % [base_seed, key]).to_utf8_buffer():
		h = (h ^ b) * 1099511628211
	return h


static func rng(base_seed: int, key: String) -> RandomNumberGenerator:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = derive(base_seed, key)
	return r


static func weighted(r: RandomNumberGenerator, ids: Array[String], table: Dictionary) -> String:
	var total: float = 0.0
	for id: String in ids:
		total += float(table[id]["weight"])
	var roll: float = r.randf() * total
	for id: String in ids:
		roll -= float(table[id]["weight"])
		if roll < 0.0:
			return id
	return ids[-1]


## Up to `count` different ids.
static func pick_distinct(r: RandomNumberGenerator, ids: Array[String], count: int, table: Dictionary = {}) -> Array[String]:
	var pool: Array[String] = ids.duplicate()
	var out: Array[String] = []
	while out.size() < count and not pool.is_empty():
		var id: String = pool[r.randi_range(0, pool.size() - 1)] if table.is_empty() else weighted(r, pool, table)
		pool.erase(id)
		out.append(id)
	return out
