class_name RunState
extends RefCounted
## One run, from loadout to its end. Every action returns "" when it worked or
## the reason it was refused; a refused action changes nothing.

const LOADOUT: String = "loadout"
const FLOOR_START: String = "floor_start"
const CHOOSE_ORB: String = "choose_orb"
const DROPPING: String = "dropping"
const DECISION: String = "decision"
const FLOOR_RESULT: String = "floor_result"
const WORKSHOP: String = "workshop"
const EXTRACT_OR_DESCEND: String = "extract_or_descend"
const RUN_WON: String = "run_won"
const RUN_LOST: String = "run_lost"
const STATES: Array[String] = [
	LOADOUT, FLOOR_START, CHOOSE_ORB, DROPPING, DECISION, FLOOR_RESULT, WORKSHOP, EXTRACT_OR_DESCEND, RUN_WON, RUN_LOST,
]

## The rules before runs kept their own. Only for unfinished runs from then.
const FIRST_TERMS: Dictionary = {"targets": [250, 650, 1600], "drops": [3, 3, 3], "top_up": 0, "refill": false}

var cfg: RulesConfig
## What the run started with, so that tuning never changes a run halfway: the target
## and the drops of each floor, up to how many orbs free ones are added, and whether
## they also take the place of a lost or banked orb during a floor.
var terms: Dictionary = {"targets": [], "drops": [], "top_up": 0, "refill": false}
var capabilities: Array[String] = []

var state: String = LOADOUT
var run_seed: int = 0
var floor_index: int = 0
var drops_left: int = 0
## Credits held by the run. Workshop spending comes out of this only.
var ledger: int = 0
## Credits banked on this floor. Never reduced by spending.
var floor_banked: int = 0
var total_banked: int = 0
var total_spent: int = 0
var total_fined: int = 0
var shards: int = 0
var next_drop_id: int = 1
## The number of the last free orb that joined.
var free_orbs: int = 0

## Surviving orbs in this run.
var hopper: Array[OwnedOrb] = []
var lost: Array[OwnedOrb] = []
## OwnedOrb ids that cannot drop again this floor.
var locked: Array[String] = []
## OwnedOrb id to the start multiplier it carries.
var carried: Dictionary = {}
var losses_this_floor: int = 0

var sockets: Dictionary = {}
var relics: Array[String] = []
var belt: Array[String] = []
var foam_armed: bool = false
var risk_bonus: float = 0.0
## How often each workshop service was bought this run.
var bought: Dictionary = {"swap": 0, "add": 0, "remove": 0}

## The committed drop while DROPPING.
var drop: Dictionary = {}
## Both options with exact numbers while DECISION.
var decision: Dictionary = {}
var last_drop: Dictionary = {}
var floor_result: Dictionary = {}
var workshop: Dictionary = {}
var summary: Dictionary = {}


## `board_sockets` maps each changeable socket to the peg it starts with.
static func create(config: RulesConfig, seed_value: int, caps: Array[String], board_sockets: Dictionary = {}) -> RunState:
	var run: RunState = RunState.new()
	run.cfg = config
	run.run_seed = seed_value
	for f: Dictionary in config.floors():
		run.terms["targets"].append(int(f["quota"]))
		run.terms["drops"].append(int(f["drops"]))
	run.terms["top_up"] = config.whole("run", "top_up")
	run.terms["refill"] = config.section("run")["refill"] == true
	run.capabilities = caps.duplicate()
	run.sockets = board_sockets.duplicate() if not board_sockets.is_empty() else config.section("board")["sockets"].duplicate()
	return run


## Matches a saved run to the board's own list of sockets. Keeps the pegs of
## sockets that still exist. True if anything changed.
func fit_sockets(board_sockets: Dictionary) -> bool:
	if board_sockets.is_empty():
		return false
	var fitted: Dictionary = board_sockets.duplicate()
	for id: String in fitted:
		fitted[id] = sockets.get(id, fitted[id])
	if fitted == sockets:
		return false
	sockets = fitted
	return true


# --- Reading -----------------------------------------------------------------

func is_over() -> bool:
	return state == RUN_WON or state == RUN_LOST


func floor_data() -> Dictionary:
	return cfg.floors()[floor_index]


func quota(on_floor: int = floor_index) -> int:
	return terms["targets"][on_floor]


func drops_on(on_floor: int) -> int:
	return terms["drops"][on_floor]


## Free orbs that join on entering the next floor.
func free_orbs_due() -> int:
	return maxi(0, int(terms["top_up"]) - hopper.size())


func is_final_floor() -> bool:
	return floor_index >= cfg.floor_count() - 1


func quota_met() -> bool:
	return floor_banked >= quota()


func orb_by_id(orb_id: String) -> OwnedOrb:
	for o: OwnedOrb in hopper:
		if o.id == orb_id:
			return o
	return null


## How many of these are the player's, not free ones.
## Whether a free orb takes this one's place when it is banked or lost now.
func is_replaced(orb_id: String) -> bool:
	var rest: int = usable_orbs().filter(func(o: OwnedOrb) -> bool: return o.id != orb_id).size()
	return terms["refill"] and drops_left > 0 and rest < int(terms["top_up"])


func own_orbs(orbs: Array[OwnedOrb]) -> int:
	return orbs.filter(func(o: OwnedOrb) -> bool: return not o.loaner).size()


func usable_orbs() -> Array[OwnedOrb]:
	var out: Array[OwnedOrb] = []
	for o: OwnedOrb in hopper:
		if not locked.has(o.id):
			out.append(o)
	return out


func start_mult(orb_id: String) -> float:
	var per_loss: float = 0.0
	if relics.has("salvage_dynamo"):
		per_loss = float(cfg.section("relics")["salvage_dynamo"]["loss_start_mult"])
	return float(carried.get(orb_id, 1.0)) * (1.0 + per_loss * losses_this_floor)


func risk_keep() -> float:
	if relics.has("double_ledger"):
		return float(cfg.section("relics")["double_ledger"]["risk_keep"])
	return cfg.num("risk", "keep")


## Peg numbers with relic changes applied.
func effective_pegs() -> Dictionary:
	var pegs: Dictionary = cfg.section("pegs").duplicate(true)
	for id: String in pegs:
		if pegs[id].has("shatter"):
			pegs[id]["comp"] = float(pegs[id]["comp"]) + risk_bonus
	return pegs


## What a drop of this orb would hand to the board.
func spec_for(orb_id: String) -> DropSpec:
	var o: OwnedOrb = orb_by_id(orb_id)
	if o == null:
		return null
	var s: DropSpec = DropSpec.new()
	s.drop_id = int(drop["drop_id"]) if state == DROPPING else next_drop_id
	s.orb = o.to_dict()
	s.floor_index = floor_index
	s.seed = SeedStream.derive(run_seed, "drop/%d" % s.drop_id)
	s.fuse_s = float(floor_data()["fuse_s"])
	s.chute_width = float(floor_data()["chute_width"])
	s.nudges = cfg.whole("run", "nudges")
	s.floor_changes = floor_data().get("board", {})
	if carried.has(orb_id) and relics.has("double_ledger"):
		s.nudges += int(cfg.section("relics")["double_ledger"]["risk_nudges"])
	s.sockets = sockets.duplicate()
	s.pegs = effective_pegs()
	if relics.has("vernier"):
		s.preview_bounces = int(cfg.section("relics")["vernier"]["preview_bounces"])
	s.risk_bonus = risk_bonus
	s.absorb_shatters = int(cfg.section("consumables")["foam"]["absorb"]) if foam_armed else 0
	s.base_yield = Formulas.base_yield(cfg, o.value)
	s.start_mult = start_mult(orb_id)
	s.high_stakes = carried.has(orb_id) or drops_left == (0 if state == DROPPING else 1)
	s.launch = drop.get("launch", {}) if state == DROPPING else {}
	return s


## Yield if every piece still in play reached a plain chute now. Each piece is
## {share, flat_ac, add_mult, comp_mult, peg_hits, outcome}; missing keys are neutral.
func live_yield(pieces: Array) -> int:
	if state != DROPPING:
		return 0
	var o: OwnedOrb = orb_by_id(drop["orb_id"])
	var y0: float = Formulas.base_yield(cfg, o.value)
	var total: float = 0.0
	for p: Dictionary in pieces:
		if p.get("outcome", "") in [DropResult.SHATTERED, DropResult.INCINERATED, DropResult.ABORTED]:
			continue
		total += float(p.get("share", 1.0)) * Formulas.raw_yield(cfg, y0, float(p.get("flat_ac", 0.0)),
				float(p.get("add_mult", 0.0)) + _first_hit_add(int(p.get("peg_hits", 0))), float(p.get("comp_mult", 1.0)), 1.0, start_mult(o.id))
	return roundi(total)


## Why risking is not offered right now, or "".
func risk_block() -> String:
	if state != DECISION:
		return "no decision is open"
	if drops_left > 0:
		return ""
	if not quota_met():
		return "no drops left and the target is not reached"
	if is_final_floor():
		return "there is no later drop to carry into"
	return ""


# --- Run flow ----------------------------------------------------------------

func commit_hopper(orbs: Array[OwnedOrb]) -> String:
	if state != LOADOUT:
		return _illegal("commit_hopper")
	if orbs.size() < cfg.whole("run", "hopper_min") or orbs.size() > cfg.whole("run", "hopper_max"):
		return "pick %d to %d orbs" % [cfg.whole("run", "hopper_min"), cfg.whole("run", "hopper_max")]
	var seen: Dictionary = {}
	for o: OwnedOrb in orbs:
		if seen.has(o.id):
			return "the same orb was picked twice"
		seen[o.id] = true
	hopper = orbs.duplicate()
	_enter_floor(0)
	return ""


func begin_floor() -> String:
	if state != FLOOR_START:
		return _illegal("begin_floor")
	state = CHOOSE_ORB
	return ""


func arm_foam() -> String:
	if state != CHOOSE_ORB:
		return _illegal("arm_foam")
	if foam_armed or not belt.has("foam"):
		return "no Shatter-Foam Coat to use"
	belt.erase("foam")
	foam_armed = true
	return ""


## Commits the drop. Save before the board starts moving.
func launch(orb_id: String, launch_data: Dictionary = {}) -> String:
	if state != CHOOSE_ORB:
		return _illegal("launch")
	if orb_by_id(orb_id) == null:
		return "that orb is not in the hopper"
	if locked.has(orb_id):
		return "that orb is locked until the next floor"
	drop = {"drop_id": next_drop_id, "orb_id": orb_id, "launch": launch_data.duplicate(true)}
	next_drop_id += 1
	drops_left -= 1
	orb_by_id(orb_id).drops += 1
	state = DROPPING
	return ""


func use_in_drop(consumable_id: String) -> String:
	if state != DROPPING:
		return _illegal("use_in_drop")
	if not belt.has(consumable_id):
		return "not on the belt"
	if cfg.section("consumables")[consumable_id]["timing"] != "drop":
		return "that is used before launch"
	belt.erase(consumable_id)
	return ""


func resolve(result: DropResult) -> String:
	if state != DROPPING:
		return _illegal("resolve")
	if result.drop_id != int(drop["drop_id"]) or result.orb_id != drop["orb_id"]:
		return "result is for another drop"
	var bad: String = result.problem(cfg)
	if not bad.is_empty():
		return bad
	var o: OwnedOrb = orb_by_id(result.orb_id)
	var start: float = start_mult(o.id)
	var add: float = result.add_mult + _first_hit_add(result.peg_hits)
	var y0: float = Formulas.base_yield(cfg, o.value)
	carried.erase(o.id)
	foam_armed = false
	drop = {}
	if relics.has("mirror_lens"):
		risk_bonus += result.risk_pegs_survived * float(cfg.section("relics")["mirror_lens"]["risk_bonus"])
	last_drop = {
		"orb": o.to_dict(), "outcome": result.outcome, "cause": result.cause, "peg_hits": result.peg_hits,
		"miss_distance_mm": result.miss_distance_mm, "banked": 0, "shards": 0, "lost_yield": 0,
		"split": result.pieces.size(), "split_saved": 0,
	}
	if result.split:
		_settle_pieces(o, y0, start, result.pieces)
		_remove_orb(o)
		_after_drop()
		return ""
	match result.outcome:
		DropResult.CHUTE:
			o.extractions += 1
			var amount: int = roundi(Formulas.raw_yield(cfg, y0, result.flat_ac, add, result.comp_mult, result.chute_mult, start))
			var m_run: float = Formulas.run_mult(add, result.comp_mult, result.chute_mult, start)
			var next_mult: float = Formulas.carry(cfg, m_run, risk_keep())
			decision = {"orb_id": o.id, "bank": amount, "m_run": m_run, "carry": next_mult, "next_base": roundi(y0 * next_mult), "flat": roundi(result.flat_ac)}
			state = DECISION
		DropResult.BYPASS:
			o.extractions += 1
			var saved: int = roundi(Formulas.raw_yield(cfg, y0, result.flat_ac, add, result.comp_mult, cfg.num("yield", "bypass_mult"), start))
			_bank_orb(o, saved)
			_after_drop()
		DropResult.ABORTED:
			_bank_orb(o, 0)
			_after_drop()
		_:
			last_drop["lost_yield"] = roundi(Formulas.raw_yield(cfg, y0, result.flat_ac, add, result.comp_mult, 1.0, start))
			var cause: String = "shatter" if result.outcome == DropResult.SHATTERED else "furnace"
			if result.cause == "abandoned":
				cause = "abandoned"
			_lose_orb(o, cause)
			losses_this_floor += 1
			_after_drop()
	return ""


## A drop cut off by quitting counts as a loss.
func resolve_interrupted() -> String:
	if state != DROPPING:
		return _illegal("resolve_interrupted")
	var r: DropResult = DropResult.new()
	r.drop_id = drop["drop_id"]
	r.orb_id = drop["orb_id"]
	r.outcome = DropResult.INCINERATED
	r.cause = "abandoned"
	return resolve(r)


func bank() -> String:
	if state != DECISION:
		return _illegal("bank")
	var o: OwnedOrb = orb_by_id(decision["orb_id"])
	var amount: int = decision["bank"]
	decision = {}
	_bank_orb(o, amount)
	_after_drop()
	return ""


func risk() -> String:
	if state != DECISION:
		return _illegal("risk")
	var why: String = risk_block()
	if not why.is_empty():
		return why
	carried[decision["orb_id"]] = decision["carry"]
	decision = {}
	_after_drop()
	return ""


## Stop dropping once the quota is met.
func finish_floor() -> String:
	if state != CHOOSE_ORB:
		return _illegal("finish_floor")
	if not quota_met():
		return "the target is not reached"
	_end_floor("stopped")
	return ""


## Give up the run. Same as missing the quota.
func abandon() -> String:
	if state != FLOOR_START and state != CHOOSE_ORB:
		return _illegal("abandon")
	_fail_floor("abandoned")
	return ""


func acknowledge_floor() -> String:
	if state != FLOOR_RESULT:
		return _illegal("acknowledge_floor")
	if not floor_result["cleared"]:
		_end_run(RUN_LOST, floor_result["reason"])
	elif is_final_floor():
		_end_run(RUN_WON, "cleared")
	else:
		workshop = Workshop.open(self)
		state = WORKSHOP
	return ""


func leave_workshop() -> String:
	if state != WORKSHOP:
		return _illegal("leave_workshop")
	workshop = {}
	state = EXTRACT_OR_DESCEND
	return ""


func extract() -> String:
	if state != EXTRACT_OR_DESCEND:
		return _illegal("extract")
	_end_run(RUN_WON, "extracted")
	return ""


func descend() -> String:
	if state != EXTRACT_OR_DESCEND:
		return _illegal("descend")
	if hopper.is_empty() and free_orbs_due() == 0:
		return "no orbs left to drop"
	_enter_floor(floor_index + 1)
	return ""


# --- Inside ------------------------------------------------------------------

func _illegal(action: String) -> String:
	return "%s is not allowed in %s" % [action, state]


func _first_hit_add(peg_hits: int) -> float:
	if peg_hits > 0 and relics.has("vernier"):
		return float(cfg.section("relics")["vernier"]["first_hit_add"])
	return 0.0


func _enter_floor(index: int) -> void:
	floor_index = index
	drops_left = drops_on(index)
	floor_banked = 0
	losses_this_floor = 0
	locked.clear()
	floor_result = {}
	last_drop = {}
	_add_free_orbs(free_orbs_due())
	state = FLOOR_START


func _add_free_orbs(count: int) -> void:
	for i: int in count:
		free_orbs += 1
		while (hopper + lost).any(func(o: OwnedOrb) -> bool: return o.id == OwnedOrb.LOANER_PREFIX + str(free_orbs)):
			free_orbs += 1
		hopper.append(OwnedOrb.mint_loaner(cfg, free_orbs))


func _bank(amount: int) -> void:
	ledger += amount
	floor_banked += amount
	total_banked += amount


func _bank_orb(o: OwnedOrb, amount: int) -> void:
	_bank(amount)
	o.earned += amount
	last_drop["banked"] = amount
	if o.loaner and terms["refill"]:
		# Its place goes to a new one.
		hopper.erase(o)
	else:
		locked.append(o.id)


func _remove_orb(o: OwnedOrb) -> void:
	carried.erase(o.id)
	hopper.erase(o)
	lost.append(o)


func _lose_orb(o: OwnedOrb, cause: String) -> void:
	var paid: int = Formulas.shards(cfg, o, cause)
	shards += paid
	last_drop["shards"] = paid
	_remove_orb(o)


## Pieces that got out pay their share. Shards cover the share that did not.
func _settle_pieces(o: OwnedOrb, y0: float, start: float, pieces: Array[DropResult]) -> void:
	var paid: int = 0
	var saved: int = 0
	var share_left: float = 1.0
	for p: DropResult in pieces:
		if p.outcome != DropResult.CHUTE and p.outcome != DropResult.BYPASS:
			continue
		var chute: float = p.chute_mult if p.outcome == DropResult.CHUTE else cfg.num("yield", "bypass_mult")
		paid += roundi(p.share * Formulas.raw_yield(cfg, y0, p.flat_ac, p.add_mult + _first_hit_add(p.peg_hits), p.comp_mult, chute, start))
		saved += 1
		share_left -= p.share
	var piece_shards: int = roundi(Formulas.shards(cfg, o, "shatter") * clampf(share_left, 0.0, 1.0))
	_bank(paid)
	shards += piece_shards
	last_drop["outcome"] = "split"
	last_drop["banked"] = paid
	last_drop["shards"] = piece_shards
	last_drop["split_saved"] = saved


func _after_drop() -> void:
	if terms["refill"] and drops_left > 0:
		last_drop["stepped_in"] = maxi(0, int(terms["top_up"]) - usable_orbs().size())
		_add_free_orbs(last_drop["stepped_in"])
	if drops_left <= 0:
		_end_floor("drops used")
	elif usable_orbs().is_empty():
		_end_floor("no usable orbs")
	else:
		state = CHOOSE_ORB


func _end_floor(reason: String) -> void:
	if quota_met():
		foam_armed = false
		floor_result = {
			"cleared": true, "reason": reason, "banked": floor_banked, "quota": quota(), "fine": 0,
			"forfeited": [], "drops_unused": drops_left,
		}
		state = FLOOR_RESULT
	else:
		_fail_floor("quota missed")


func _fail_floor(reason: String) -> void:
	var fine: int = roundi(floor_banked * cfg.num("run", "miss_fine"))
	ledger -= fine
	total_fined += fine
	var forfeited: Array[Dictionary] = []
	for o: OwnedOrb in hopper.duplicate():
		if carried.has(o.id):
			forfeited.append(o.to_dict())
			shards += Formulas.shards(cfg, o, "confiscated")
			_remove_orb(o)
	foam_armed = false
	floor_result = {
		"cleared": false, "reason": reason, "banked": floor_banked, "quota": quota(), "fine": fine,
		"forfeited": forfeited, "drops_unused": drops_left,
	}
	state = FLOOR_RESULT


func _end_run(final_state: String, reason: String) -> void:
	var tax: int = Formulas.heat_tax(cfg, ledger)
	summary = {
		"won": final_state == RUN_WON, "reason": reason, "floor": floor_index + 1, "gross": ledger, "tax": tax,
		"net": ledger - tax, "banked": total_banked, "spent": total_spent, "fined": total_fined, "shards": shards,
		"orbs_kept": own_orbs(hopper), "orbs_lost": own_orbs(lost),
	}
	carried.clear()
	locked.clear()
	state = final_state


# --- Saving ------------------------------------------------------------------

const _INTS: Array[String] = [
	"floor_index", "drops_left", "ledger", "floor_banked", "total_banked", "total_spent", "total_fined", "shards",
	"next_drop_id", "losses_this_floor",
]
const _DICTS: Array[String] = [
	"carried", "sockets", "bought", "drop", "decision", "last_drop", "floor_result", "workshop", "summary",
]


func to_dict() -> Dictionary:
	var d: Dictionary = {
		"state": state, "run_seed": str(run_seed), "capabilities": capabilities.duplicate(),
		"hopper": hopper.map(func(o: OwnedOrb) -> Dictionary: return o.to_dict()),
		"lost": lost.map(func(o: OwnedOrb) -> Dictionary: return o.to_dict()),
		"locked": locked.duplicate(), "relics": relics.duplicate(), "belt": belt.duplicate(),
		"free_orbs": free_orbs, "foam_armed": foam_armed, "risk_bonus": risk_bonus, "terms": terms.duplicate(true),
	}
	for k: String in _INTS:
		d[k] = get(k)
	for k: String in _DICTS:
		d[k] = (get(k) as Dictionary).duplicate(true)
	return d


## Null when the data does not describe a valid run.
static func from_dict(d: Dictionary, config: RulesConfig) -> RunState:
	var run: RunState = RunState.new()
	run.cfg = config
	if not STATES.has(d.get("state")) or not d.get("run_seed") is String:
		return null
	run.state = d["state"]
	run.run_seed = String(d["run_seed"]).to_int()
	for k: String in _INTS:
		if not (d.get(k) is int or d.get(k) is float) or int(d[k]) < 0:
			return null
		run.set(k, int(d[k]))
	for k: String in _DICTS:
		if not d.get(k) is Dictionary:
			return null
		run.set(k, (d[k] as Dictionary).duplicate(true))
	for k: String in ["capabilities", "locked", "relics", "belt"]:
		if not d.get(k) is Array:
			return null
		var typed: Array[String] = []
		for item: Variant in d[k]:
			if not item is String:
				return null
			typed.append(item)
		run.set(k, typed)
	var saved: Variant = d.get("terms", FIRST_TERMS)
	if not saved is Dictionary or not (saved.get("top_up") is int or saved.get("top_up") is float):
		return null
	run.terms["top_up"] = int(saved["top_up"])
	run.terms["refill"] = saved.get("refill") == true
	for k: String in ["targets", "drops"]:
		if not saved.get(k) is Array or saved[k].size() < config.floor_count():
			return null
		for n: Variant in saved[k]:
			if not (n is int or n is float) or int(n) < 1:
				return null
			run.terms[k].append(int(n))
	var seen: Dictionary = {}
	for k: String in ["hopper", "lost"]:
		if not d.get(k) is Array:
			return null
		var orbs: Array[OwnedOrb] = []
		for item: Variant in d[k]:
			var o: OwnedOrb = OwnedOrb.from_dict(item, config) if item is Dictionary else null
			if o == null or seen.has(o.id):
				return null
			seen[o.id] = true
			orbs.append(o)
		run.set(k, orbs)
	run.foam_armed = d.get("foam_armed") == true
	run.free_orbs = maxi(0, int(d.get("free_orbs", 0)))
	run.risk_bonus = float(d.get("risk_bonus", 0.0))
	return run if run._consistent() else null


func _consistent() -> bool:
	if floor_index >= cfg.floor_count():
		return false
	for r: String in relics:
		if not cfg.section("relics").has(r):
			return false
	for c: String in belt:
		if not cfg.section("consumables").has(c):
			return false
	for s: String in sockets:
		if not sockets[s] is String or (sockets[s] != "" and not cfg.section("pegs").has(sockets[s])):
			return false
	for id: String in carried:
		if orb_by_id(id) == null:
			return false
	match state:
		DROPPING:
			return drop.get("drop_id") is int and drop.get("orb_id") is String and orb_by_id(drop["orb_id"]) != null
		DECISION:
			return decision.has_all(["orb_id", "bank", "carry"]) and orb_by_id(decision["orb_id"]) != null
		CHOOSE_ORB:
			return drops_left > 0 and not usable_orbs().is_empty()
		FLOOR_RESULT:
			return floor_result.get("cleared") is bool
		WORKSHOP:
			return workshop.has_all(["draft", "pegs", "relics", "consumables", "rerolls"])
		RUN_WON, RUN_LOST:
			return summary.has_all(["net", "shards", "won"])
	return true

