class_name GameSession
extends RefCounted
## The profile plus the run in progress, saved together after every change so
## an orb or credit can never be in both places.

signal changed
signal save_failed(message: String)

var cfg: RulesConfig
var store: SaveStore
var profile: Profile
var run: RunState
var load_status: String = ""
var interrupted_drop: bool = false


func _init(config: RulesConfig, save_store: SaveStore) -> void:
	cfg = config
	store = save_store


## Loads, or starts a new profile. A drop cut off by quitting is settled as lost.
func open(new_seed: int) -> void:
	var got: Dictionary = store.read(_acceptable)
	load_status = got["status"]
	interrupted_drop = false
	run = null
	if got["data"].is_empty():
		profile = Profile.create(cfg, new_seed)
	else:
		profile = Profile.from_dict(got["data"]["profile"], cfg)
		if got["data"]["run"] is Dictionary:
			run = RunState.from_dict(got["data"]["run"], cfg)
	if run != null and run.state == RunState.DROPPING:
		interrupted_drop = true
		run.resolve_interrupted()
	save()


func _acceptable(d: Dictionary) -> bool:
	if not d.get("profile") is Dictionary or not d.has("run"):
		return false
	var p: Profile = Profile.from_dict(d["profile"], cfg)
	if p == null:
		return false
	if d["run"] == null:
		return true
	if not d["run"] is Dictionary:
		return false
	var r: RunState = RunState.from_dict(d["run"], cfg)
	if r == null:
		return false
	for o: OwnedOrb in r.hopper + r.lost:
		if p.orb_by_id(o.id) != null:
			return false
	return true


func save() -> bool:
	var ok: bool = store.write({"profile": profile.to_dict(), "run": run.to_dict() if run != null else null})
	if not ok:
		save_failed.emit(store.last_error)
	changed.emit()
	return ok


## Saves when `why` reports success, and passes it on.
func commit(why: String) -> String:
	if why.is_empty():
		save()
	return why


func buy_sample() -> String:
	if run != null:
		return "finish the run first"
	var why: String = profile.buy_sample()
	return commit(why)


## The free orbs offered for the next run, whatever the player owns.
func loaners() -> Array[OwnedOrb]:
	var out: Array[OwnedOrb] = []
	for i: int in cfg.whole("hub", "loaners"):
		out.append(OwnedOrb.mint_loaner(cfg, i + 1))
	return out


func _loaner(id: String) -> OwnedOrb:
	for o: OwnedOrb in loaners():
		if o.id == id:
			return o
	return null


func start_run(orb_ids: Array[String], capabilities: Array[String], sockets: Dictionary = {}) -> String:
	if run != null:
		return "a run is already open"
	var orbs: Array[OwnedOrb] = []
	for id: String in orb_ids:
		var o: OwnedOrb = _loaner(id) if id.begins_with(OwnedOrb.LOANER_PREFIX) else profile.orb_by_id(id)
		if o == null:
			return "that orb is not in the vault"
		orbs.append(o)
	var fresh: RunState = RunState.create(cfg, profile.next_run_seed(), capabilities, sockets)
	var why: String = fresh.commit_hopper(orbs)
	if not why.is_empty():
		return why
	for o: OwnedOrb in orbs:
		profile.vault.erase(o)
	profile.runs_started += 1
	run = fresh
	return commit("")


## Moves a finished run into the profile.
func close_run() -> String:
	if run == null or not run.is_over():
		return "the run is not over"
	profile.settle(run)
	run = null
	return commit("")
