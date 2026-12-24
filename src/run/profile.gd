class_name Profile
extends RefCounted
## What the player keeps between runs.

const LOST_LOG_MAX: int = 50

var cfg: RulesConfig
var profile_seed: int = 0
var next_serial: int = 1
var runs_started: int = 0
var runs_won: int = 0
var floors_cleared: int = 0
var best_net: int = 0
var credits: int = 0
var shards: int = 0
var vault: Array[OwnedOrb] = []
## The most recent lost orbs, newest first.
var lost_log: Array[Dictionary] = []
## Things the player has been shown or has done once, so they are not explained again.
var seen: Array[String] = []
## The tutorial was finished, skipped or turned down once.
var tutorial_done: bool = false
## A tutorial that was left halfway. See Practice.to_dict.
var tutorial_saved: Dictionary = {}


static func create(config: RulesConfig, seed_value: int) -> Profile:
	var p: Profile = Profile.new()
	p.cfg = config
	p.profile_seed = seed_value
	for m: String in config.section("hub")["starter_materials"]:
		p.vault.append(OwnedOrb.mint_material(config, seed_value, p._serial(), m))
	return p


func orb_by_id(orb_id: String) -> OwnedOrb:
	for o: OwnedOrb in vault:
		if o.id == orb_id:
			return o
	return null


func buy_sample() -> String:
	var price: int = cfg.whole("hub", "sample_price")
	if credits < price:
		return "not enough credits"
	credits -= price
	vault.push_front(OwnedOrb.mint(cfg, profile_seed, _serial()))
	return ""


func next_run_seed() -> int:
	return SeedStream.derive(profile_seed, "run/%d" % runs_started)


## Takes a finished run's orbs, credits and shards. Loaners stay behind. Call once per run.
func settle(run: RunState) -> void:
	credits += int(run.summary["net"])
	shards += int(run.summary["shards"])
	best_net = maxi(best_net, int(run.summary["net"]))
	floors_cleared += run.floor_index + (1 if run.summary["won"] else 0)
	if run.summary["won"]:
		runs_won += 1
	for o: OwnedOrb in run.hopper:
		if not o.loaner:
			vault.append(o)
	for o: OwnedOrb in run.lost:
		if o.loaner:
			continue
		lost_log.push_front(o.to_dict())
	if lost_log.size() > LOST_LOG_MAX:
		lost_log.resize(LOST_LOG_MAX)


func _serial() -> int:
	next_serial += 1
	return next_serial - 1


const _INTS: Array[String] = [
	"next_serial", "runs_started", "runs_won", "floors_cleared", "best_net", "credits", "shards",
]


func to_dict() -> Dictionary:
	var d: Dictionary = {
		"profile_seed": str(profile_seed), "lost_log": lost_log.duplicate(true), "seen": seen.duplicate(),
		"tutorial_done": tutorial_done, "tutorial_saved": tutorial_saved.duplicate(true),
		"vault": vault.map(func(o: OwnedOrb) -> Dictionary: return o.to_dict()),
	}
	for k: String in _INTS:
		d[k] = get(k)
	return d


static func from_dict(d: Dictionary, config: RulesConfig) -> Profile:
	var p: Profile = Profile.new()
	p.cfg = config
	if not d.get("profile_seed") is String or not d.get("vault") is Array or not d.get("lost_log") is Array:
		return null
	p.profile_seed = String(d["profile_seed"]).to_int()
	for k: String in _INTS:
		if not (d.get(k) is int or d.get(k) is float) or int(d[k]) < 0:
			return null
		p.set(k, int(d[k]))
	# Older saves have no such list.
	if d.get("seen") is Array:
		for item: Variant in d["seen"]:
			p.seen.append(str(item))
	p.tutorial_done = d.get("tutorial_done") == true
	if d.get("tutorial_saved") is Dictionary:
		p.tutorial_saved = d["tutorial_saved"]
	var ids: Dictionary = {}
	for item: Variant in d["vault"]:
		var o: OwnedOrb = OwnedOrb.from_dict(item, config) if item is Dictionary else null
		if o == null or ids.has(o.id):
			return null
		ids[o.id] = true
		# Older versions kept loaners here. Every run now brings its own.
		if not o.loaner:
			p.vault.append(o)
	for item: Variant in d["lost_log"]:
		if not item is Dictionary:
			return null
		p.lost_log.append(item)
	return p
