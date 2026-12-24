extends SceneTree
## Bot play: whole runs through the real rules and the real board, no window.
## Use tools/bots.py, which starts several of these and adds up the results.
##   tools/gd.sh tools/bots.gd out=FILE bot=beginner runs=100 first=0 seed=1 [targets=40,60,80] [give=ID] [orb=steel:0.2] [never_risk] [no_nudge] [chaser] [rash]
##   What if: [loaners=5] [top_up=5] [refill=1] [drops=4] [wider=0.6] [risk_pegs=0]
## Every run starts with the free brass orbs, no credits and nothing owned.
##
## What each bot does. All stop a floor as soon as its target is met and always go deeper.
## CARELESS  Never touches the launcher, never nudges, always banks. Puts the first free
##           peg in a random spot of the top two rows and buys nothing.
## BEGINNER  Thinks of 5 random aims (launcher 4 to 16, up to 40 degrees, power 8 to 24) and
##           looks only at the dots of each. Takes the one whose dots end nearest the middle,
##           leaving out dots that bounce back up over the launcher. Misses that aim by a random
##           amount (0.3 D, 3 degrees, 1.5 power). Nudges once the orb is past the bumpers (y 18.5)
##           and looks like missing the chute, if one shove (about 3 orb widths) looks about right to fix it.
##           Judges the gap wrong by about one orb width, presses
##           0.2 s late, and goes the wrong way 15% of the time. Banks 95% of the time, else risks. Takes a random free peg, puts
##           it in a random spot of the top two rows, and buys one random peg or relic it can pay for.
## SKILLED   Tries 8 aims, one of them its last good one, on 2 imagined drops each, and the best 3
##           on 4 more. Values landing, and getting closer to the target. The imagined drops have other seeds and other chute positions than the real one, so it knows
##           which aims tend to work, not how this drop will go. Works out where the orb will
##           meet the chute and nudges when that turns a miss into a landing. Banks when that
##           reaches the target. Otherwise it plays out the rest of the floor 300 times in its
##           head, from its own earlier drops, and risks if that gives a better chance.
##           Puts pegs where its good aims hit, and buys pegs, then the Vernier, when it can pay.

const TOP: Array[String] = ["a1", "a2", "a3", "a4", "a5", "a6", "b1", "b2", "b5", "b6"]
const LIKES: Array[String] = ["add_peg", "risk_peg", "mult_peg", "compound_peg"]
const PRACTICE_DROPS: int = 40

var cfg: RulesConfig
var board: StageBoard
var bot: String = "beginner"
var give: String = ""
var orb_kind: String = ""
var never_risk: bool = false
var no_nudge: bool = false
## A beginner that nudges toward where the chute is now and forgets that it moves.
var chaser: bool = false
## A beginner that nudges at every likely miss, also when the shove is too big or too small.
var rash: bool = false
## The beginner's nudging: how far off it judges the gap (D), ticks from seeing to pressing,
## how often it goes the wrong way, and where it starts to look.
var off_by: float = 1.0
var late: int = 24
var wrong: float = 0.15
var look_y: float = 18.5
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var aim: Dictionary = {}
var touched: bool = false
var good_aim: Dictionary = {}
var hits: Dictionary = {}
## Skilled: what its own drops did on each floor, as [landed, multiplier, flat AC].
var memory: Array = [[], [], []]


func _init() -> void:
	var a: Dictionary = {}
	for arg: String in OS.get_cmdline_user_args():
		a[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	cfg = RulesConfig.load_default()
	board = StageBoard.new(cfg)
	bot = a.get("bot", bot)
	give = a.get("give", "")
	orb_kind = a.get("orb", "")
	never_risk = a.has("never_risk")
	no_nudge = a.has("no_nudge")
	chaser = a.has("chaser")
	rash = a.has("rash")
	if a.has("targets"):
		var t: PackedStringArray = str(a["targets"]).split(",")
		for i: int in t.size():
			cfg.floors()[i]["quota"] = int(t[i])
	# What if: other numbers than the game's, to see what a change would do.
	if a.has("loaners"):
		cfg.section("hub")["loaners"] = int(a["loaners"])
	cfg.section("run")["top_up"] = int(a.get("top_up", cfg.section("run")["top_up"]))
	if a.has("refill"):
		cfg.section("run")["refill"] = a["refill"] == "1"
	for f: Dictionary in cfg.floors():
		f["drops"] = int(a.get("drops", f["drops"]))
		f["chute_width"] = float(f["chute_width"]) + float(a.get("wider", "0"))
		f["risk_pegs"] = int(a.get("risk_pegs", f["risk_pegs"]))
		if a.has("risk_pegs"):
			f["board"] = {"risk_pegs": f["risk_pegs"]}
	for key: String in ["off_by", "late", "wrong", "look_y"]:
		if a.has(key):
			set(key, str_to_var(a[key]))
	if a.has("lab"):
		_lab(int(a["lab"]), int(a.get("floor", "0")), float(a.get("wear", "0.5")), int(a.get("way", "-1")))
		return
	var first: int = int(a.get("first", "0"))
	if bot == "skilled":
		_practise(int(a.get("seed", "1")), str(a["out"]).get_base_dir() + "/practice.txt")
	var out: FileAccess = FileAccess.open(a["out"] + ".part", FileAccess.WRITE)
	for i: int in int(a.get("runs", "10")):
		var run_seed: int = SeedStream.derive(int(a.get("seed", "1")), "bots/%d" % (first + i))
		out.store_line(JSON.stringify(_play(run_seed)))
	out.close()
	DirAccess.rename_absolute(a["out"] + ".part", a["out"])
	board.free()
	quit()


func _orbs() -> Array[OwnedOrb]:
	var out: Array[OwnedOrb] = []
	for i: int in cfg.whole("hub", "loaners"):
		var o: OwnedOrb = OwnedOrb.mint_loaner(cfg, i + 1)
		if orb_kind != "":
			o.material = orb_kind.get_slice(":", 0)
			o.surface_float = float(orb_kind.get_slice(":", 1))
			o.value = Formulas.appraise(cfg, o)
		out.append(o)
	return out


func _new_run(run_seed: int) -> RunState:
	rng.seed = SeedStream.derive(run_seed, "bot")
	aim = {"x": 10.0, "angle": 0.0, "speed": 14.0, "spin": 0.0}
	touched = false
	good_aim = {}
	hits = {}
	var run: RunState = RunState.create(cfg, run_seed, board.capabilities(), board.sockets())
	run.commit_hopper(_orbs())
	return run


## The same drops (seed, clock and random aim) nudged in different ways.
func _lab(drops: int, floor_index: int, wear: float, only: int) -> void:
	var run: RunState = _new_run(1)
	run.floor_index = floor_index
	run.begin_floor()
	run.hopper[0].surface_float = wear
	var config: Dictionary = board.config_for(run.spec_for(run.hopper[0].id))
	var plain: Array[bool] = []
	var no_nudges: Array = ["no nudges", "careless"]
	var ways: Array = [["skilled", "skilled"], ["beginner", "beginner"],
		["exact judgement", "beginner", {"off_by": 0.0}], ["never wrong way", "beginner", {"wrong": 0.0}],
		["no delay", "beginner", {"late": 1}], ["exact, right way", "beginner", {"off_by": 0.0, "wrong": 0.0}],
		["perfect, but no delay either", "beginner", {"off_by": 0.0, "wrong": 0.0, "late": 1}],
		["nudges at every miss", "beginner", {"rash": true}], ["toward the chute as it is now", "beginner", {"chaser": true}]]
	ways = [no_nudges, ways[only]] if only >= 0 else [no_nudges] + ways
	for way: Array in ways:
		bot = way[1]
		var saved: int = 0
		var spoiled: int = 0
		var landed: int = 0
		var used: int = 0
		var had: Dictionary = {}
		for key: String in way[2] if way.size() > 2 else {}:
			had[key] = get(key)
			set(key, way[2][key])
		for i: int in drops:
			rng.seed = SeedStream.derive(i, "lab")
			config["seed"] = rng.randi()
			config["clock"] = rng.randi_range(0, 99999)
			var s: BoardSim = BoardSim.new(config)
			s.quiet = true
			s.launch(rng.randf_range(2.0, 18.0), rng.randf_range(-70.0, 70.0), rng.randf_range(5.0, 36.0), rng.randf_range(-36.0, 36.0))
			used += _fall(s, run, false)
			var hit: bool = s.result()["outcome"] == "chute"
			landed += int(hit)
			if way[0] == "no nudges":
				plain.append(hit)
			else:
				saved += int(hit and not plain[i])
				spoiled += int(plain[i] and not hit)
		for key: String in had:
			set(key, had[key])
		print("late %d look %.1f off %.1f wrong %.2f  " % [late, look_y, off_by, wrong] + "%-14s floor %d wear %.2f  landed %.1f%%  saved %d  spoiled %d  nudges a drop %.2f" % [way[0], floor_index + 1, wear, 100.0 * landed / drops, saved, spoiled, float(used) / drops])
	board.free()
	quit()


# --- Whole runs --------------------------------------------------------------

func _play(run_seed: int) -> Dictionary:
	var run: RunState = _new_run(run_seed)
	var floors: Array = []
	var row: Dictionary = {}
	var spent: Array = []
	while not run.is_over():
		match run.state:
			RunState.FLOOR_START:
				if run.floor_index == 1 and give != "":
					_receive(run)
				row = {"orbs": run.hopper.size(), "ledger": run.ledger, "drops": []}
				floors.append(row)
				run.begin_floor()
			RunState.CHOOSE_ORB:
				if run.quota_met():
					run.finish_floor()
				else:
					_drop(run, row)
			RunState.DECISION:
				_decide(run, row)
			RunState.FLOOR_RESULT:
				row.merge({"cleared": run.floor_result["cleared"], "banked": run.floor_result["banked"], "unused": run.floor_result["drops_unused"]})
				run.acknowledge_floor()
			RunState.WORKSHOP:
				_shop(run, spent)
				run.leave_workshop()
			RunState.EXTRACT_OR_DESCEND:
				if run.descend() != "":
					row["stranded"] = true
					run.extract()
	return {"floors": floors, "bought": spent, "net": run.summary["net"], "win": floors.size() == cfg.floor_count() and floors[-1]["cleared"]}


func _drop(run: RunState, row: Dictionary) -> void:
	var o: OwnedOrb = run.usable_orbs()[0]
	for other: OwnedOrb in run.usable_orbs():
		if run.start_mult(other.id) * other.value > run.start_mult(o.id) * o.value:
			o = other
	if run.belt.has("foam"):
		run.arm_foam()
	var config: Dictionary = board.config_for(run.spec_for(o.id))
	config["clock"] = rng.randi_range(0, 99999)
	_choose_aim(config, run, o)
	run.launch(o.id, aim)
	var s: BoardSim = BoardSim.new(config)
	s.launch(aim["x"], aim["angle"], aim["speed"], aim["spin"])
	var nudged: int = _fall(s, run, true)
	var r: DropResult = StageBoard.to_result(s.result(), run.drop["drop_id"])
	var start: float = run.start_mult(o.id)
	var worth: int = roundi(Formulas.raw_yield(cfg, Formulas.base_yield(cfg, o.value), r.flat_ac, r.add_mult, r.comp_mult, r.chute_mult, start))
	var why: String = run.resolve(r)
	assert(why == "")
	if run.state == RunState.DECISION:
		worth = run.decision["bank"]
	row["drops"].append({"paid": run.state == RunState.DECISION or int(run.last_drop["banked"]) > 0, "out": r.outcome if not r.split else "split", "ac": worth, "start": start, "nudges": nudged, "s": r.duration})
	if bot == "skilled":
		_remember(run.floor_index, r)


func _decide(run: RunState, row: Dictionary) -> void:
	var d: Dictionary = row["drops"][-1]
	var do_risk: bool = false
	if run.risk_block() == "" and not never_risk:
		match bot:
			"beginner": do_risk = rng.randf() < 0.05
			"skilled": do_risk = _worth_risking(run)
	d["risked"] = do_risk
	d["open"] = run.risk_block() == "" and run.floor_banked + int(run.decision["bank"]) < run.quota()
	if do_risk:
		run.risk()
	else:
		run.bank()


# --- Aiming ------------------------------------------------------------------

func _choose_aim(config: Dictionary, run: RunState, o: OwnedOrb) -> void:
	match bot:
		"careless":
			aim["angle"] = 5.0 if Pcg32.new(int(BoardSim.normalise(config).seed), 5).next_float() < 0.5 else -5.0
		"beginner":
			var best: float = INF
			var pick: Dictionary = {}
			for i: int in 5:
				var a: Dictionary = {"x": rng.randf_range(4.0, 16.0), "angle": rng.randf_range(-40.0, 40.0), "speed": rng.randf_range(8.0, 24.0), "spin": 0.0}
				var dots: PackedVector2Array = SimTools.preview(config, a["x"], a["angle"], a["speed"], 0.0, int(config["preview_bounces"]))
				var end: Vector2 = dots[-1]
				var off: float = absf(end.x - 10.0) + (100.0 if absf(end.x - float(a["x"])) < 0.5 else 0.0)
				if off < best:
					best = off
					pick = a
			aim = {"x": pick["x"] + rng.randfn(0.0, 0.3), "angle": pick["angle"] + rng.randfn(0.0, 3.0), "speed": pick["speed"] + rng.randfn(0.0, 1.5), "spin": 0.0}
		"skilled":
			_choose_well(config, run, o)


func _choose_well(config: Dictionary, run: RunState, o: OwnedOrb) -> void:
	var need: float = maxf(1.0, run.quota() - run.floor_banked)
	var start: float = run.start_mult(o.id)
	var tries: Array = []
	for i: int in 8:
		var a: Dictionary = {"x": rng.randf_range(3.0, 17.0), "angle": rng.randf_range(-55.0, 55.0), "speed": rng.randf_range(6.0, 30.0), "spin": rng.randf_range(-20.0, 20.0)}
		if i == 0 and not good_aim.is_empty():
			a = good_aim
		tries.append([_imagine(config, run, o, a, start, need, 2), a])
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	tries.resize(3)
	for t: Array in tries:
		t[0] += _imagine(config, run, o, t[1], start, need, 4)
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	aim = tries[0][1]
	good_aim = aim
	_imagine(config, run, o, aim, start, need, 1, hits)


## The worth of an aim over some imagined drops. A landing counts, and so does
## how far it gets toward the target; more than the target adds nothing.
func _imagine(config: Dictionary, run: RunState, o: OwnedOrb, a: Dictionary, start: float, need: float, drops: int, seen: Dictionary = {}) -> float:
	var imagined: Dictionary = config.duplicate()
	var total: float = 0.0
	for k: int in drops:
		imagined["seed"] = rng.randi()
		imagined["clock"] = rng.randi_range(0, 99999)
		var s: BoardSim = BoardSim.new(imagined)
		s.quiet = drops > 1
		s.launch(a["x"], a["angle"], a["speed"], a["spin"])
		_fall(s, run, false, seen)
		var r: Dictionary = s.result()
		if r["outcome"] == "chute" and not r["split"]:
			var pay: float = Formulas.raw_yield(cfg, Formulas.base_yield(cfg, o.value), r["flat_ac"], r["add_mult"], r["comp_mult"], r["chute_mult"], start)
			total += 0.5 + minf(pay / need, 1.0)
	return total


# --- The fall ----------------------------------------------------------------

## Steps the drop to its end, nudging and using items. Returns how many nudges were used.
func _fall(s: BoardSim, run: RunState, real: bool, seen: Dictionary = {}) -> int:
	var before: int = s.nudges_left
	var press_at: int = -1
	var error: float = rng.randfn(0.0, off_by) if bot == "beginner" else 0.0
	var press: BoardSim.Nudge = BoardSim.Nudge.LEFT
	while not s.finished:
		var o: Orb = s.orbs[0]
		if o.outcome == "" and o.held_until < 0 and not no_nudge:
			if bot == "beginner":
				if press_at == s.tick:
					s.nudge(press)
				elif press_at < s.tick and s.nudges_left > 0 and s.tick >= s.nudge_ready and o.y > look_y and o.y < 24.0 and o.vy > 0.0:
					var gap: float = s.chute_x - o.x if chaser else _gap(s, o).x + error
					var reach: float = minf(s.T.nudge_side / o.mass / 0.4, s.T.nudge_max_dv) * maxf(0.0, _gap(s, o).y - late / 120.0)
					if absf(gap) > s.chute_w * 0.5 and (rash or absf(absf(gap) - reach) < s.chute_w * 0.5):
						press_at = s.tick + late
						error = rng.randfn(0.0, off_by)
						press = BoardSim.Nudge.RIGHT if (gap > 0.0) != (rng.randf() < wrong) else BoardSim.Nudge.LEFT
			elif bot == "skilled":
				_steer(s, o)
			if real and bot != "careless":
				_use_items(s, o, run)
		s.step()
		if not real:
			for e: Dictionary in s.events:
				if e["type"] == "impact":
					seen[e["element"]] = int(seen.get(e["element"], 0)) + 1
	return maxi(0, before - s.nudges_left)


## Where the chute will be when the orb gets there, less where the orb will be.
func _gap(s: BoardSim, o: Orb) -> Vector2:
	var g: float = s.T.gravity
	var t: float = (-o.vy + sqrt(maxf(0.0, o.vy * o.vy + 2.0 * g * (s.def.raw.chute.y - o.y)))) / g
	return Vector2(BoardSim.chute_x_at(s.def.raw, s.floor_cfg, s.clock0 + s.tick + t * BoardSim.TICKS) - (o.x + o.vx * t), t)


func _steer(s: BoardSim, o: Orb) -> void:
	if s.nudges_left <= 0 or s.tick < s.nudge_ready or o.y < 18.5 or o.y > 23.0 or o.vy < 0.0:
		return
	var gap: Vector2 = _gap(s, o)
	var push: float = minf(s.T.nudge_side / o.mass / 0.4, s.T.nudge_max_dv) * gap.y
	var half: float = s.chute_w * 0.5 - 0.3
	if absf(gap.x) > half and absf(absf(gap.x) - push) < half:
		s.nudge(BoardSim.Nudge.RIGHT if gap.x > 0.0 else BoardSim.Nudge.LEFT)


func _use_items(s: BoardSim, o: Orb, run: RunState) -> void:
	if run.belt.is_empty():
		return
	if run.belt.has("overcharge") and s.nudges_left == 0:
		run.use_in_drop("overcharge")
		s.command("nudges", 2)
	if run.belt.has("cryo") and s.fuse_left_s() < 2.0:
		run.use_in_drop("cryo")
		s.command("fuse", 3.5)
	if run.belt.has("tether") and o.y > 23.4 and o.vy > 0.0 and absf(_gap(s, o).x) > s.chute_w * 0.5:
		run.use_in_drop("tether")
		s.command("abort")


# --- Bank or risk ------------------------------------------------------------

func _remember(floor_index: int, r: DropResult) -> void:
	var landed: bool = r.outcome == DropResult.CHUTE and not r.split
	memory[floor_index].append([landed, (1.0 + r.add_mult) * r.comp_mult * r.chute_mult, r.flat_ac])


## Plain drops on each floor before the first run, so it has something to go by.
## Kept in a file, because every batch starts with the same ones.
func _practise(seed_value: int, path: String) -> void:
	if FileAccess.file_exists(path):
		memory = str_to_var(FileAccess.get_file_as_string(path))
		return
	for f: int in cfg.floor_count():
		var run: RunState = _new_run(SeedStream.derive(seed_value, "practice/%d" % f))
		run.floor_index = f
		run.begin_floor()
		for i: int in PRACTICE_DROPS:
			var o: OwnedOrb = run.hopper[0]
			var config: Dictionary = board.config_for(run.spec_for(o.id))
			config["seed"] = rng.randi()
			config["clock"] = rng.randi_range(0, 99999)
			_choose_aim(config, run, o)
			var s: BoardSim = BoardSim.new(config)
			s.launch(aim["x"], aim["angle"], aim["speed"], aim["spin"])
			_fall(s, run, false)
			_remember(f, StageBoard.to_result(s.result(), 0))
	var mine: String = "%s.%d" % [path, OS.get_process_id()]
	var f: FileAccess = FileAccess.open(mine, FileAccess.WRITE)
	f.store_string(var_to_str(memory))
	f.close()
	DirAccess.rename_absolute(mine, path)


func _worth_risking(run: RunState) -> bool:
	var need: int = run.quota() - run.floor_banked
	var d: Dictionary = run.decision
	if int(d["bank"]) >= need:
		return false
	var others: Array[float] = []
	for o: OwnedOrb in run.usable_orbs():
		if o.id != d["orb_id"]:
			others.append(run.start_mult(o.id) * Formulas.base_yield(cfg, o.value))
	others.sort()
	others.reverse()
	if run.terms["refill"]:
		while others.size() < run.drops_left:
			others.append(Formulas.base_yield(cfg, OwnedOrb.mint_loaner(cfg, 1).value))
	var base: float = Formulas.base_yield(cfg, run.orb_by_id(d["orb_id"]).value)
	var if_banked: float = _chance(run, others, need - int(d["bank"]))
	var with: Array[float] = others.duplicate()
	with.push_front(base * float(d["carry"]))
	return _chance(run, with, need) > if_banked + 0.02


## How often dropping these orbs in turn and banking each reaches `need`.
func _chance(run: RunState, starts: Array[float], need: float) -> float:
	var past: Array = memory[run.floor_index]
	var good: int = 0
	for i: int in 300:
		var sum: float = 0.0
		for k: int in mini(run.drops_left, starts.size()):
			var m: Array = past[rng.randi_range(0, past.size() - 1)]
			if m[0]:
				sum += (starts[k] + float(m[2])) * float(m[1])
		if sum >= need:
			good += 1
	return good / 300.0


# --- Workshop ----------------------------------------------------------------

func _spot(run: RunState, peg: String) -> String:
	var free: Array[String] = TOP.filter(func(id: String) -> bool: return run.sockets.get(id, "") == "pin")
	if free.is_empty():
		return ""
	if bot != "skilled":
		return free[rng.randi_range(0, free.size() - 1)]
	free.sort_custom(func(a: String, b: String) -> bool: return int(hits.get(a, 0)) > int(hits.get(b, 0)))
	return free[0] if peg != "" else ""


func _receive(run: RunState) -> void:
	if cfg.section("pegs").has(give):
		run.sockets[_spot(run, give)] = give
	elif cfg.section("relics").has(give):
		if not run.relics.has(give):
			run.relics.append(give)
	else:
		run.belt.append(give)


func _shop(run: RunState, spent: Array) -> void:
	var draft: Array = run.workshop["draft"]
	var pick: int = 0
	if bot == "beginner":
		pick = rng.randi_range(0, draft.size() - 1)
	elif bot == "skilled":
		for i: int in draft.size():
			if LIKES.find(draft[i]) < LIKES.find(draft[pick]):
				pick = i
	Workshop.take_draft(run, pick, _spot(run, draft[pick]))
	if bot == "beginner":
		var can: Array = []
		for i: int in run.workshop["pegs"].size():
			if Workshop.cost(run, "swap") <= run.ledger:
				can.append(["peg", i])
		for i: int in run.workshop["relics"].size():
			if int(cfg.section("relics")[run.workshop["relics"][i]]["cost"]) <= run.ledger:
				can.append(["relic", i])
		if not can.is_empty():
			var c: Array = can[rng.randi_range(0, can.size() - 1)]
			if c[0] == "peg":
				spent.append(run.workshop["pegs"][c[1]])
				Workshop.buy_peg(run, c[1], _spot(run, "any"))
			else:
				spent.append(run.workshop["relics"][c[1]])
				Workshop.buy_relic(run, c[1])
	elif bot == "skilled":
		for id: String in LIKES:
			var i: int = (run.workshop["pegs"] as Array).find(id)
			if i >= 0 and Workshop.buy_peg(run, i, _spot(run, id)) == "":
				spent.append(id)
		var v: int = (run.workshop["relics"] as Array).find("vernier")
		if v >= 0 and Workshop.buy_relic(run, v) == "":
			spent.append("vernier")
