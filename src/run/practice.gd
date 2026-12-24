class_name Practice
extends RefCounted
## The rules side of the tutorial: a run of its own, on the real rules, with an
## easy floor and orbs that come back. The player's profile and run are never
## touched. How the lessons are shown is in src/ui/tutorial.gd.

const RUN_SEED: int = 20261224
const ORBS: int = 3
const ORB_VALUE: int = 40
const TARGET: int = 30
const DROPS: int = 4
const PEGS: Array[String] = ["add_peg", "mult_peg"]
## The top row, which nearly every orb passes.
const PEG_SPOTS: Array[String] = ["a2", "a3", "a4", "a5", "a6"]
## A real floor with real physics, only kinder: a wide, slow chute, no risk pegs, a long timer.
const FLOOR: Dictionary = {"fuse_s": 30.0, "chute_width": 4.0, "board": {"chute_speed": 2.0, "chute_travel": 2.0, "risk_pegs": 0}}

const RETRY: String = "retry"
const MORE_DROPS: String = "more_drops"
const MISSED_PEG: String = "missed_peg"
const MORE_NUDGE: String = "more_nudge"

var cfg: RulesConfig
var run: RunState
## Lessons already given, by name.
var taught: Array[String] = []
## What just happened that needs a word: one of the names above, or "".
var notice: String = ""

var _board_sockets: Dictionary
## The run as it was before the drop in progress.
var _before: Dictionary = {}


static func start(sockets: Dictionary, capabilities: Array[String]) -> Practice:
	var p: Practice = Practice.new()
	p._board_sockets = sockets
	p.cfg = _config()
	p.run = RunState.create(p.cfg, RUN_SEED, capabilities, sockets)
	p.run.commit_hopper(p._orbs())
	p.run.begin_floor()
	return p


## Picks up where `saved` stopped, or starts again if it can't be used.
static func resume(saved: Dictionary, sockets: Dictionary, capabilities: Array[String]) -> Practice:
	var p: Practice = start(sockets, capabilities)
	if not saved.get("run") is Dictionary or not saved.get("taught") is Array:
		return p
	var old: RunState = RunState.from_dict(saved["run"], p.cfg)
	if old == null or old.is_over() or not old.state in [RunState.CHOOSE_ORB, RunState.DECISION, RunState.FLOOR_RESULT, RunState.WORKSHOP]:
		return p
	old.terms = p.run.terms
	p.run = old
	p.run.fit_sockets(sockets)
	for item: Variant in saved["taught"]:
		p.taught.append(str(item))
	return p


static func _config() -> RulesConfig:
	var c: RulesConfig = RulesConfig.load_default()
	var floors: Array = c.floors()
	floors.resize(2)
	c.section("run")["top_up"] = 0
	c.section("run")["refill"] = false
	for f: Dictionary in floors:
		f["name"] = "Practice"
		f["quota"] = TARGET
		f["drops"] = DROPS
		f["risk_pegs"] = 0
		f.merge(FLOOR.duplicate(true), true)
	return c


func _orbs() -> Array[OwnedOrb]:
	var out: Array[OwnedOrb] = []
	for i: int in ORBS:
		var o: OwnedOrb = OwnedOrb.mint_loaner(cfg, i + 1)
		o.value = ORB_VALUE
		out.append(o)
	return out


func has(lesson: String) -> bool:
	return taught.has(lesson)


func teach(lesson: String) -> void:
	if not has(lesson):
		taught.append(lesson)


## For the save. A drop in progress is saved as not yet launched.
func to_dict() -> Dictionary:
	return {"run": _before if not _before.is_empty() else run.to_dict(), "taught": taught.duplicate()}


## True from the launch until `settle` has dealt with how the drop ended.
func is_unsettled() -> bool:
	return not _before.is_empty()


func before_launch() -> void:
	_before = run.to_dict()


## The socket with the player's own peg, or "".
func new_peg() -> String:
	for id: String in run.sockets:
		if run.sockets[id] != _board_sockets.get(id, ""):
			return id
	return ""


func on_second_floor() -> bool:
	return run.floor_index > 0


## Call after every change once a drop is over. Undoes what practice must not
## cost, and passes over the screens the tutorial leaves out.
func settle() -> void:
	if run.state == RunState.DROPPING:
		return
	if not _before.is_empty():
		var before: Dictionary = _before
		_before = {}
		if run.last_drop.get("outcome", "") in ["shattered", "incinerated", "split"]:
			var drop_id: int = run.next_drop_id
			run = RunState.from_dict(before, cfg)
			run.next_drop_id = drop_id
			notice = MISSED_PEG if on_second_floor() and not has("newpeg") else RETRY
			return
		if on_second_floor() and not has("newpeg"):
			notice = MISSED_PEG
	match run.state:
		RunState.FLOOR_RESULT:
			if on_second_floor() or not run.floor_result["cleared"] or not has("nudge"):
				_more_drops()
		RunState.WORKSHOP:
			if run.workshop["draft_done"]:
				run.leave_workshop()
				run.descend()
				run.begin_floor()
			else:
				run.workshop = {"draft": PEGS.duplicate(), "draft_done": false, "rerolls": 0, "pegs": [], "relics": [], "consumables": []}


## The floor ended too early to learn from, so it goes on.
func _more_drops() -> void:
	if notice == "":
		notice = MORE_NUDGE if run.floor_result["cleared"] else MORE_DROPS
	var fine: int = run.floor_result["fine"]
	run.ledger += fine
	run.total_fined -= fine
	run.floor_result = {}
	run.locked.clear()
	run.carried.clear()
	run.hopper = _orbs()
	run.lost.clear()
	run.drops_left = DROPS
	run.state = RunState.CHOOSE_ORB
