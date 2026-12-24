class_name FakeSimulator
extends RefCounted
## Seeded made-up drop results for tests and for playing the menus. It knows
## nothing about physics, so win rates from it say nothing about real balance.

const SURVIVAL: Array[float] = [0.86, 0.78, 0.68]


static func simulate(cfg: RulesConfig, spec: DropSpec) -> DropResult:
	var r: RandomNumberGenerator = SeedStream.rng(spec.seed, "fake-drop")
	var out: DropResult = DropResult.new()
	out.drop_id = spec.drop_id
	out.orb_id = spec.orb["id"]
	var filled: Array[String] = []
	for s: String in spec.sockets:
		if spec.sockets[s] != "":
			filled.append(s)
	filled.sort()
	var hits: Dictionary = {}
	var absorb: int = spec.absorb_shatters
	var fuse_extra: float = 0.0
	if not filled.is_empty():
		for i: int in r.randi_range(4, 12):
			var socket: String = filled[r.randi_range(0, filled.size() - 1)]
			var peg: Dictionary = spec.pegs[spec.sockets[socket]]
			out.peg_hits += 1
			hits[socket] = int(hits.get(socket, 0)) + 1
			if int(hits[socket]) > int(peg["max_hits"]):
				continue
			if peg.has("shatter"):
				if r.randf() < float(peg["shatter"]):
					if absorb > 0:
						absorb -= 1
					else:
						out.outcome = DropResult.SHATTERED
						out.cause = "shatter"
						out.duration = 0.5 * out.peg_hits
						return out
				out.risk_pegs_survived += 1
			out.flat_ac += float(peg.get("flat", 0.0))
			out.add_mult += float(peg.get("add", 0.0))
			out.comp_mult *= float(peg.get("comp", 1.0))
			fuse_extra = minf(4.5, fuse_extra + float(peg.get("fuse_s", 0.0)))
	out.duration = r.randf_range(5.0, spec.fuse_s + fuse_extra)
	if float(spec.orb["float"]) >= 0.65 and r.randf() < 0.3:
		var k: int = r.randi_range(2, 4)
		out.split = true
		for i: int in k:
			var piece: DropResult = DropResult.new()
			piece.orb_id = out.orb_id
			piece.share = (1.0 + minf(0.15, 0.05 * (k - 1))) / k
			piece.flat_ac = out.flat_ac + 25.0 * r.randi_range(0, 1)
			piece.add_mult = out.add_mult
			piece.comp_mult = out.comp_mult
			piece.peg_hits = out.peg_hits
			_finish(piece, r, spec.floor_index)
			out.pieces.append(piece)
		return out
	_finish(out, r, spec.floor_index)
	return out


static func _finish(res: DropResult, r: RandomNumberGenerator, floor_index: int) -> void:
	if r.randf() < SURVIVAL[mini(floor_index, SURVIVAL.size() - 1)]:
		res.outcome = DropResult.CHUTE
		res.chute_mult = 1.5 if r.randf() < 0.15 else 1.0
	elif r.randf() < 0.2:
		res.outcome = DropResult.BYPASS
	else:
		res.outcome = DropResult.INCINERATED
		res.cause = "furnace"
		res.miss_distance_mm = r.randf_range(0.5, 60.0)
