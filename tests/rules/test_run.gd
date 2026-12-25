extends TestSuite


func test_hopper_limits() -> void:
	for n: int in [0, 2, 6]:
		var orbs: Array[OwnedOrb] = []
		for i: int in n:
			orbs.append(orb("o%d" % i))
		var run: RunState = RunState.create(cfg, 1, [])
		ok(run.commit_hopper(orbs) != "", "%d orbs refused" % n)
		eq(run.state, RunState.LOADOUT, "still in loadout")
	var twin: OwnedOrb = orb("same")
	ok(RunState.create(cfg, 1, []).commit_hopper([twin, twin, orb("x")]) != "", "same orb twice")
	eq(new_run(5).hopper.size(), 5, "5 orbs accepted")


func test_floor_numbers() -> void:
	var run: RunState = new_run()
	var want: Array = [[70, 6, 16.0], [125, 6, 14.0], [260, 6, 12.5]]
	for i: int in 3:
		run.floor_index = i
		eq([run.quota(), run.drops_on(i), float(run.floor_data()["fuse_s"])], want[i], "floor %d" % i)


func test_floor_count_is_configurable() -> void:
	cfg.data["run"]["floors"] = cfg.floors().slice(0, 1)
	var run: RunState = new_run()
	clear_floor(run)
	run.acknowledge_floor()
	eq(run.state, RunState.RUN_WON, "one floor run is won after floor 1")


func test_bank_pays_and_locks() -> void:
	short_floors()
	var run: RunState = new_run()
	play(run, "o0", "chute", 4.0)
	eq(run.decision["bank"], 200, "50 x 4")
	eq(run.bank(), "", "bank")
	eq([run.ledger, run.floor_banked], [200, 200], "credited")
	ok(run.launch("o0") != "", "locked this floor")
	eq(run.drops_left, 2, "a refused launch costs nothing")
	play(run, "o1", "chute", 4.0)
	run.bank()
	run.finish_floor()
	run.acknowledge_floor()
	run.leave_workshop()
	run.descend()
	run.begin_floor()
	eq(run.launch("o0"), "", "usable on the next floor")


func test_risk_carries() -> void:
	var run: RunState = new_run()
	play(run, "o0", "chute", 4.0)
	near(run.decision["carry"], 3.125, "carry shown")
	eq(run.risk(), "", "risk")
	eq([run.ledger, run.floor_banked], [0, 0], "banks nothing")
	play(run, "o0", "chute", 4.0)
	eq(run.decision["bank"], 625, "worked example")
	near(run.decision["m_run"], 12.5, "chained multiplier")
	run.bank()
	ok(run.carried.is_empty(), "carry is spent")


func test_carry_survives_to_next_floor() -> void:
	short_floors()
	var run: RunState = new_run()
	play(run, "o0", "chute", 10.0)
	run.bank()
	play(run, "o1")
	run.bank()
	play(run, "o2", "chute", 4.0)
	eq(run.risk(), "", "risk on the last drop with the quota met")
	eq(run.state, RunState.FLOOR_RESULT, "floor over")
	run.acknowledge_floor()
	run.leave_workshop()
	run.descend()
	run.begin_floor()
	near(run.start_mult("o2"), 3.125, "still carried")


func test_missed_quota_forfeits_carried_orb() -> void:
	short_floors()
	cfg.floors()[0]["quota"] = 250
	var run: RunState = new_run()
	play(run, "o0", "chute", 2.0)
	run.risk()
	play(run, "o1", "chute", 2.0)
	run.bank()
	play(run, "o2", "incinerated")
	eq(run.state, RunState.FLOOR_RESULT, "over")
	eq(run.floor_result["cleared"], false, "missed")
	eq(run.floor_result["fine"], 25, "25% of 100")
	eq(run.ledger, 75, "rest kept")
	eq(run.hopper.map(func(o: OwnedOrb) -> String: return o.id), ["o1"], "only the banked orb is kept")
	run.acknowledge_floor()
	eq(run.state, RunState.RUN_LOST, "run lost")
	eq(run.summary["net"], 75, "paid out")


func test_fine_only_touches_this_floor() -> void:
	var run: RunState = new_run()
	to_workshop(run)
	var kept: int = run.ledger
	run.leave_workshop()
	run.descend()
	run.begin_floor()
	play(run, "o0", "chute", 8.0)
	run.bank()
	eq(run.abandon(), "", "abandon")
	eq(run.ledger, kept + 300, "400 less 25%")


func test_undropped_orbs_are_kept_on_failure() -> void:
	short_floors()
	var run: RunState = new_run(5)
	for id: String in ["o0", "o1", "o2"]:
		play(run, id, "shattered")
	eq(run.state, RunState.FLOOR_RESULT, "over")
	run.acknowledge_floor()
	eq(run.summary["orbs_kept"], 2, "undropped kept")
	eq(run.summary["shards"], 3 * Formulas.shards(cfg, orb("x"), "shatter"), "shards paid")


func test_risk_is_blocked_when_pointless() -> void:
	short_floors()
	var run: RunState = new_run()
	play(run, "o0", "incinerated")
	play(run, "o1", "incinerated")
	play(run, "o2")
	ok(run.risk() != "", "last drop with the quota unmet")
	eq(run.state, RunState.DECISION, "decision stays open")
	run = new_run()
	run.floor_index = 2
	run.floor_banked = 5000
	run.drops_left = 1
	play(run, "o0")
	ok(run.risk() != "", "last drop of the last floor")
	eq(run.bank(), "", "banking still works")


func test_running_out_of_orbs_ends_the_floor() -> void:
	short_floors()
	cfg.data["run"]["floors"][0]["drops"] = 9
	var run: RunState = new_run()
	play(run, "o0", "incinerated")
	play(run, "o1", "chute", 9.0)
	run.bank()
	play(run, "o2", "incinerated")
	eq(run.state, RunState.FLOOR_RESULT, "ends early")
	eq(run.floor_result["cleared"], true, "quota still counts")
	eq(run.floor_result["reason"], "no usable orbs", "reason")
	eq(run.floor_result["drops_unused"], 6, "unused drops")


func test_cannot_descend_without_orbs() -> void:
	cfg.section("run")["top_up"] = 0
	var run: RunState = new_run()
	to_workshop(run)
	run.leave_workshop()
	run.hopper.clear()
	ok(run.descend() != "", "refused")
	eq(run.extract(), "", "can extract")


func test_win_and_extract() -> void:
	var run: RunState = new_run()
	for i: int in 3:
		clear_floor(run)
		run.acknowledge_floor()
		if i < 2:
			run.leave_workshop()
			run.descend()
	eq(run.state, RunState.RUN_WON, "won after floor 3")
	eq(run.summary["gross"], 15000, "three drops of 5000")
	eq(run.summary["tax"], Formulas.heat_tax(cfg, 15000), "taxed")
	run = new_run()
	to_workshop(run)
	run.leave_workshop()
	run.extract()
	eq([run.state, run.summary["reason"]], [RunState.RUN_WON, "extracted"], "extracted")


func test_finish_floor_needs_quota() -> void:
	var run: RunState = new_run()
	ok(run.finish_floor() != "", "refused at 0")


func test_bypass_banks_a_quarter() -> void:
	var run: RunState = new_run()
	play(run, "o0", "bypass", 4.0)
	eq(run.ledger, 50, "quarter of 200")
	eq(run.state, RunState.CHOOSE_ORB, "no decision")
	ok(run.locked.has("o0"), "locked like a banked orb")


func test_abort_saves_the_orb_for_nothing() -> void:
	var run: RunState = new_run()
	play(run, "o0", "chute", 4.0)
	run.risk()
	play(run, "o0", "aborted", 4.0)
	eq(run.ledger, 0, "no credits")
	ok(run.orb_by_id("o0") != null, "orb kept")
	ok(run.carried.is_empty(), "carry gone")


func test_results_are_accepted_once_and_only_for_this_drop() -> void:
	var run: RunState = new_run()
	run.launch("o0")
	var r: DropResult = result(run, "chute", 0.0, 0.0, 4.0)
	r.drop_id += 1
	ok(run.resolve(r) != "", "wrong drop id")
	r.drop_id -= 1
	r.orb_id = "o1"
	ok(run.resolve(r) != "", "wrong orb")
	r.orb_id = "o0"
	r.comp_mult = NAN
	ok(run.resolve(r) != "", "not a number")
	r.comp_mult = -1.0
	ok(run.resolve(r) != "", "negative")
	r.comp_mult = 4.0
	r.outcome = "eaten"
	ok(run.resolve(r) != "", "unknown outcome")
	r.outcome = "chute"
	eq(run.resolve(r), "", "good")
	ok(run.resolve(r) != "", "second time")
	run.bank()
	ok(run.resolve(r) != "", "after banking")
	eq(run.ledger, 200, "paid once")


func piece(outcome: String, share: float, comp: float = 1.0) -> DropResult:
	var p: DropResult = DropResult.new()
	p.outcome = outcome
	p.share = share
	p.comp_mult = comp
	return p


func test_split_pays_pieces_and_uses_up_the_orb() -> void:
	var run: RunState = new_run()
	run.launch("o0")
	var r: DropResult = result(run, "chute")
	r.split = true
	r.pieces = [piece("chute", 0.36, 4.0), piece("bypass", 0.36, 4.0), piece("incinerated", 0.36, 4.0)]
	eq(run.resolve(r), "", "resolve")
	eq(run.ledger, 72 + 18, "own numbers times share, and a quarter for the bypass")
	eq(run.orb_by_id("o0"), null, "orb is gone")
	eq(run.shards, roundi(Formulas.shards(cfg, orb("x"), "shatter") * 0.28), "shards for the share that was lost")
	eq(run.state, RunState.CHOOSE_ORB, "no decision for a split")


func test_cracked_orb_pays_half_and_half() -> void:
	var run: RunState = new_run()
	run.launch("o0")
	var r: DropResult = result(run, "chute")
	r.split = true
	r.pieces = [piece("chute", 0.525, 2.0)]
	eq(run.resolve(r), "", "one piece is allowed")
	eq(run.ledger, 53, "52.5% of 100")
	eq(run.shards, roundi(Formulas.shards(cfg, orb("x"), "shatter") * 0.475), "shards for the other half")


func test_split_limits() -> void:
	var run: RunState = new_run()
	run.launch("o0")
	var r: DropResult = result(run, "chute")
	r.split = true
	ok(run.resolve(r) != "", "split without pieces")
	for i: int in 17:
		r.pieces.append(piece("chute", 0.05))
	ok(run.resolve(r) != "", "17 pieces")
	r.pieces = [piece("chute", 0.7), piece("chute", 0.7)]
	ok(run.resolve(r) != "", "shares add up to too much")
	r.split = false
	r.pieces = [piece("chute", 0.5)]
	ok(run.resolve(r) != "", "pieces without a split")


func test_interrupted_drop_is_a_loss() -> void:
	short_floors()
	var run: RunState = new_run()
	play(run, "o0", "chute", 4.0)
	run.risk()
	run.launch("o0")
	run = reload(run)
	eq(run.state, RunState.DROPPING, "still dropping")
	eq(run.resolve_interrupted(), "", "settled")
	eq(run.orb_by_id("o0"), null, "orb lost")
	eq(run.drops_left, 1, "drop spent")
	ok(run.shards > 0, "shards paid")


func test_relic_effects() -> void:
	var run: RunState = new_run()
	run.relics = ["double_ledger", "salvage_dynamo", "vernier", "mirror_lens"]
	run.launch("o0")
	var r: DropResult = result(run, "chute", 0.0, 0.0, 4.0)
	r.risk_pegs_survived = 2
	run.resolve(r)
	near(run.decision["carry"], 3.875, "70% kept")
	near(run.risk_bonus, 0.5, "lens grew twice")
	near(run.effective_pegs()["risk_peg"]["comp"], 2.5, "pins stronger")
	run.risk()
	eq(run.spec_for("o0").nudges, 3, "extra nudge on the risked orb")
	eq(run.spec_for("o1").nudges, 2, "not on others")
	eq(run.spec_for("o1").preview_bounces, 2, "longer preview")
	play(run, "o1", "incinerated")
	near(run.start_mult("o2"), 2.0, "dynamo")
	near(run.start_mult("o0"), 7.75, "dynamo and carry multiply")
	run.launch("o2")
	eq(run.live_yield([{"peg_hits": 1}]), 150, "live display counts the first hit")
	r = result(run, "chute")
	r.peg_hits = 1
	run.resolve(r)
	eq(run.decision["bank"], 150, "and so does the payout")


func test_consumables() -> void:
	var run: RunState = new_run()
	run.belt = ["foam", "cryo", "foam"]
	eq(run.arm_foam(), "", "arm")
	ok(run.arm_foam() != "", "only one at a time")
	eq(run.spec_for("o0").absorb_shatters, 1, "sent to the board")
	ok(run.use_in_drop("cryo") != "", "not before launch")
	run.launch("o0")
	eq(run.spec_for("o0").absorb_shatters, 1, "still there mid-drop")
	ok(run.use_in_drop("foam") != "", "foam is not a mid-drop item")
	eq(run.use_in_drop("cryo"), "", "cryo")
	ok(run.use_in_drop("cryo") != "", "used up")
	run.resolve(result(run, "chute"))
	eq(run.foam_armed, false, "foam is spent by the drop")
	eq(run.belt, ["foam"] as Array[String], "one left")


## Tries every action in every state. Refused ones must change nothing.
func test_every_action_in_every_state() -> void:
	var allowed: Dictionary = {
		"loadout": ["commit_hopper"], "floor_start": ["begin_floor", "abandon"],
		"choose_orb": ["launch", "arm_foam", "finish_floor", "abandon"],
		"dropping": ["resolve", "resolve_interrupted", "use_in_drop"], "decision": ["bank", "risk"],
		"floor_result": ["acknowledge_floor"],
		"workshop": ["leave_workshop", "take_draft", "buy_peg", "remove_peg", "reroll", "buy_relic", "buy_consumable"],
		"extract_or_descend": ["extract", "descend"], "run_won": [], "run_lost": [],
	}
	var actions: Dictionary = {
		"commit_hopper": func(r: RunState) -> String: return r.commit_hopper([orb("a"), orb("b"), orb("c")]),
		"begin_floor": func(r: RunState) -> String: return r.begin_floor(),
		"abandon": func(r: RunState) -> String: return r.abandon(),
		"launch": func(r: RunState) -> String: return r.launch("o1"),
		"arm_foam": func(r: RunState) -> String: return r.arm_foam(),
		"finish_floor": func(r: RunState) -> String: return r.finish_floor(),
		"resolve": func(r: RunState) -> String:
			var d: DropResult = DropResult.new()
			d.drop_id = int(r.drop.get("drop_id", 1))
			d.orb_id = r.drop.get("orb_id", "o0")
			return r.resolve(d),
		"resolve_interrupted": func(r: RunState) -> String: return r.resolve_interrupted(),
		"use_in_drop": func(r: RunState) -> String: return r.use_in_drop("cryo"),
		"bank": func(r: RunState) -> String: return r.bank(),
		"risk": func(r: RunState) -> String: return r.risk(),
		"acknowledge_floor": func(r: RunState) -> String: return r.acknowledge_floor(),
		"leave_workshop": func(r: RunState) -> String: return r.leave_workshop(),
		"take_draft": func(r: RunState) -> String: return Workshop.take_draft(r, 0, "s1"),
		"buy_peg": func(r: RunState) -> String: return Workshop.buy_peg(r, 0, "s1"),
		"remove_peg": func(r: RunState) -> String: return Workshop.remove_peg(r, "a1"),
		"reroll": func(r: RunState) -> String: return Workshop.reroll(r),
		"buy_relic": func(r: RunState) -> String: return Workshop.buy_relic(r, 0),
		"buy_consumable": func(r: RunState) -> String: return Workshop.buy_consumable(r, 0),
		"extract": func(r: RunState) -> String: return r.extract(),
		"descend": func(r: RunState) -> String: return r.descend(),
	}
	eq(allowed.size(), RunState.STATES.size(), "every state is covered")
	for state: String in allowed:
		for action: String in actions:
			var run: RunState = in_state(state)
			eq(run.state, state, "setup")
			var before: String = snapshot(run)
			var why: String = actions[action].call(run)
			if allowed[state].has(action):
				eq(why, "", "%s in %s" % [action, state])
				ok(snapshot(run) != before, "%s in %s did something" % [action, state])
			else:
				ok(why != "", "%s refused in %s" % [action, state])
				eq(snapshot(run), before, "%s in %s left no trace" % [action, state])


func in_state(state: String) -> RunState:
	if state == "loadout":
		return RunState.create(cfg, 7, BoardAdapter.ALL_CAPABILITIES)
	var run: RunState = new_run()
	run.belt = ["foam", "cryo"]
	if state == "floor_start":
		run.state = RunState.FLOOR_START
	elif state == "run_lost":
		run.abandon()
		run.acknowledge_floor()
	elif state != "choose_orb":
		run.launch("o0")
		if state != "dropping":
			run.resolve(result(run, "chute", 0.0, 0.0, 100.0))
	if state == "choose_orb":
		play(run, "o0", "chute", 100.0)
		run.bank()
	if state in ["floor_result", "workshop", "extract_or_descend", "run_won"]:
		run.bank()
		run.finish_floor()
	if state in ["workshop", "extract_or_descend", "run_won"]:
		run.acknowledge_floor()
	if state in ["extract_or_descend", "run_won"]:
		run.leave_workshop()
	if state == "run_won":
		run.extract()
	return run


func test_reload_in_every_state() -> void:
	for state: String in RunState.STATES:
		var run: RunState = in_state(state)
		var back: RunState = reload(run)
		ok(back != null, "%s loads" % state)
		if back != null:
			eq(snapshot(back), snapshot(run), "%s is unchanged" % state)


func test_damaged_run_data_is_refused() -> void:
	var good: Dictionary = in_state("dropping").to_dict()
	var edits: Array[Callable] = [
		func(d: Dictionary) -> void: d["state"] = "flying",
		func(d: Dictionary) -> void: d["ledger"] = -5,
		func(d: Dictionary) -> void: d["ledger"] = "lots",
		func(d: Dictionary) -> void: d["floor_index"] = 9,
		func(d: Dictionary) -> void: d["hopper"].append(d["hopper"][0]),
		func(d: Dictionary) -> void: d["hopper"] = null,
		func(d: Dictionary) -> void: d["hopper"][0]["material"] = "cheese",
		func(d: Dictionary) -> void: d["drop"] = {},
		func(d: Dictionary) -> void: d["relics"] = ["nope"],
		func(d: Dictionary) -> void: d["sockets"]["a1"] = "nope",
		func(d: Dictionary) -> void: d["carried"] = {"ghost": 2.0},
		func(d: Dictionary) -> void: d["state"] = "workshop",
		func(d: Dictionary) -> void: d["state"] = "decision",
		func(d: Dictionary) -> void: d["state"] = "run_won",
	]
	for i: int in edits.size():
		var d: Dictionary = good.duplicate(true)
		edits[i].call(d)
		eq(RunState.from_dict(d, cfg), null, "edit %d refused" % i)
