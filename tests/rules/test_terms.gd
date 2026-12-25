extends TestSuite
## A run keeps the rules it started with, and free orbs fill it up.


func started(top_up: int) -> RunState:
	cfg.section("run")["top_up"] = top_up
	var run: RunState = new_run()
	return run


func test_a_run_keeps_its_rules() -> void:
	var run: RunState = started(3)
	var kept: Dictionary = run.terms.duplicate(true)
	var text: Dictionary = JSON.parse_string(JSON.stringify(run.to_dict()))
	for f: Dictionary in cfg.floors():
		f["quota"] = 7
		f["drops"] = 9
	cfg.section("run")["top_up"] = 1
	eq(run.terms, kept, "while it is open")
	run = RunState.from_dict(text, cfg)
	eq(run.terms, kept, "and after a reload")
	eq(run.quota(), int(kept["targets"][0]), "target")
	eq(new_run().terms, {"targets": [7, 7, 7], "drops": [9, 9, 9], "top_up": 1, "refill": cfg.section("run")["refill"]}, "a new run gets the new rules")


func test_runs_from_before_keep_the_first_rules() -> void:
	var d: Dictionary = started(3).to_dict()
	d.erase("terms")
	eq(RunState.from_dict(d, cfg).terms, RunState.FIRST_TERMS, "first rules")
	for bad: Variant in [3, {}, {"targets": [1], "drops": [3, 3, 3], "top_up": 0}, {"targets": [1, 0, 1], "drops": [3, 3, 3], "top_up": 0}]:
		d["terms"] = bad
		eq(RunState.from_dict(d, cfg), null, "refused: %s" % [bad])


func test_free_orbs_fill_up() -> void:
	var run: RunState = started(3)
	var own: OwnedOrb = run.hopper[0]
	run.lost.append(OwnedOrb.mint_loaner(cfg, 1))
	run.hopper = [own]
	run.state = RunState.EXTRACT_OR_DESCEND
	eq(run.free_orbs_due(), 2, "two are due")
	eq(run.descend(), "", "deeper")
	eq(run.hopper.map(func(o: OwnedOrb) -> String: return o.id), [own.id, "loaner-2", "loaner-3"], "new ids")
	eq([run.hopper[1].loaner, Formulas.shards(cfg, run.hopper[1], "furnace")], [true, 0], "worth no shards")
	run.hopper.clear()
	run.state = RunState.EXTRACT_OR_DESCEND
	eq(run.descend(), "", "even with none left")
	eq(run.hopper.size(), 3, "three again")
	run = started(0)
	run.hopper.clear()
	run.state = RunState.EXTRACT_OR_DESCEND
	ok(run.descend() != "", "not without the rule")
	run = started(3)
	run.hopper.append_array([orb("x"), orb("y")])
	run.state = RunState.EXTRACT_OR_DESCEND
	run.descend()
	ok(run.hopper.all(func(o: OwnedOrb) -> bool: return not o.loaner), "none when there are enough")


func test_refills_during_a_floor() -> void:
	cfg.section("run")["refill"] = true
	for f: Dictionary in cfg.floors():
		f["quota"] = 100000
		f["drops"] = 5
	var run: RunState = started(3)
	var own: OwnedOrb = run.hopper[0]
	play(run, own.id, "chute", 1.0)
	run.bank()
	eq([run.hopper.size(), run.usable_orbs().size(), run.locked], [4, 3, [own.id]], "an own orb rests and a free one steps in")
	var free: OwnedOrb = run.usable_orbs()[-1]
	play(run, free.id, "chute", 1.0)
	run.bank()
	ok(not run.hopper.has(free) and not run.lost.has(free), "a banked free orb is gone, not lost")
	eq(run.usable_orbs().size(), 3, "three to drop")
	eq(run.shards, 0, "no shards so far")
	var again: OwnedOrb = run.usable_orbs()[-1]
	ok(again.id != free.id, "a new id")
	play(run, again.id, "incinerated")
	eq([run.shards, run.usable_orbs().size()], [0, 3], "a lost free orb pays nothing")
	run = RunState.from_dict(SaveStore.decode(SaveStore.encode(run.to_dict())), cfg)
	eq([run.terms["refill"], run.free_orbs], [true, 3], "kept in the save")
	play(run, run.usable_orbs()[-1].id, "chute", 1.0)
	eq(run.risk(), "", "risk")
	eq(run.usable_orbs().size(), 3, "a risked orb keeps its place")


## Runs saved before refills existed say nothing about them.
func test_no_refill_when_the_save_does_not_say() -> void:
	var d: Dictionary = started(3).to_dict()
	d["terms"].erase("refill")
	d.erase("free_orbs")
	cfg.section("run")["refill"] = true
	var run: RunState = RunState.from_dict(d, cfg)
	eq([run.terms["refill"], run.free_orbs], [false, 0], "as it started")
	play(run, run.hopper[0].id, "incinerated")
	eq(run.hopper.size(), 2, "nothing steps in")


## Free orbs can't be turned into anything but the pay of a drop.
func test_refills_make_nothing_to_keep() -> void:
	cfg.section("run")["refill"] = true
	for f: Dictionary in cfg.floors():
		f["quota"] = 100000
		f["drops"] = 6
	cfg.section("run")["top_up"] = 3
	var orbs: Array[OwnedOrb] = []
	for i: int in 3:
		orbs.append(OwnedOrb.mint_loaner(cfg, i + 1))
	var run: RunState = RunState.create(cfg, 7, BoardAdapter.ALL_CAPABILITIES)
	run.commit_hopper(orbs)
	run.begin_floor()
	for i: int in 6:
		play(run, run.usable_orbs()[0].id, ["incinerated", "shattered", "aborted"][i % 3])
		if run.state == RunState.DECISION:
			run.bank()
	run.acknowledge_floor()
	eq([run.state, run.shards, run.ledger, run.summary["orbs_kept"], run.summary["orbs_lost"]], [RunState.RUN_LOST, 0, 0, 0, 0], "six lost or pulled out")
	var p: Profile = Profile.create(cfg, 1)
	var before: Array = [p.vault.size(), p.credits, p.shards]
	p.settle(run)
	eq([p.vault.size(), p.credits, p.shards], before, "nothing reaches the vault")


## Six drops and refills, but targets that nothing here reaches.
func refilling(own: int) -> RunState:
	cfg.section("run")["refill"] = true
	cfg.section("run")["top_up"] = 3
	for f: Dictionary in cfg.floors():
		f["quota"] = 100000
		f["drops"] = 6
	return new_run(own)


func own_ids(orbs: Array[OwnedOrb]) -> Array:
	return orbs.filter(func(o: OwnedOrb) -> bool: return not o.loaner).map(func(o: OwnedOrb) -> String: return o.id)


func test_refills_stop_with_the_last_drop() -> void:
	var run: RunState = refilling(3)
	for i: int in 5:
		play(run, run.usable_orbs()[0].id, "incinerated")
		eq([run.usable_orbs().size(), int(run.last_drop["stepped_in"])], [3, 1], "one steps in after drop %d" % (i + 1))
	ok(run.is_replaced(run.usable_orbs()[0].id), "the screen would say so before the last drop")
	run.launch(run.usable_orbs()[0].id)
	ok(not run.is_replaced(run.drop["orb_id"]), "not on the last drop")
	run.resolve(result(run, "incinerated"))
	eq([run.state, run.hopper.size()], [RunState.FLOOR_RESULT, 2], "none after the last drop")
	eq([run.drops_left, run.floor_result["cleared"]], [0, false], "drops are the limit")


func test_full_tray_of_own_orbs() -> void:
	var run: RunState = refilling(5)
	for i: int in 2:
		ok(not run.is_replaced("o%d" % i), "no need yet")
		play(run, "o%d" % i, "incinerated")
		eq([run.hopper.size(), run.last_drop["stepped_in"]], [4 - i, 0], "own orbs are enough")
	ok(run.is_replaced("o2"), "now it is")
	play(run, "o2", "chute", 1.0)
	run.bank()
	eq([run.usable_orbs().size(), run.locked, own_ids(run.hopper)], [3, ["o2"], ["o2", "o3", "o4"]], "the banked one rests, a free one steps in")
	eq(run.shards, 2 * Formulas.shards(cfg, orb("x"), "furnace"), "only own orbs leave shards")


func test_refill_beside_a_risked_orb() -> void:
	var run: RunState = refilling(3)
	play(run, "o0", "chute", 4.0)
	eq([run.risk(), int(run.last_drop["stepped_in"])], ["", 0], "a risked orb stays, so nobody steps in")
	play(run, "o1", "incinerated")
	near(run.start_mult("o0"), 3.125, "still carried after a refill")
	near(run.start_mult(run.usable_orbs()[-1].id), 1.0, "the new one carries nothing")
	play(run, "o0", "incinerated")
	eq([run.carried.is_empty(), run.usable_orbs().size()], [true, 3], "losing it takes the value along")
	var free: OwnedOrb = run.usable_orbs()[-1]
	play(run, free.id, "chute", 4.0)
	eq(run.risk(), "", "a free orb can be risked too")
	for i: int in 2:
		play(run, run.usable_orbs()[0].id, "incinerated")
	eq([run.state, run.floor_result["forfeited"].size()], [RunState.FLOOR_RESULT, 1], "a missed target takes the risked free orb")
	eq(run.shards, 3 * Formulas.shards(cfg, orb("x"), "furnace"), "it leaves no shards")


func test_quitting_mid_drop_with_refills() -> void:
	for id: String in ["o0", "free"]:
		var run: RunState = refilling(3)
		play(run, "o1", "incinerated")
		if id == "free":
			id = run.usable_orbs()[-1].id
		var paid: int = run.shards
		run.launch(id)
		run = RunState.from_dict(SaveStore.decode(SaveStore.encode(run.to_dict())), cfg)
		eq([run.state, run.hopper.size(), run.resolve_interrupted()], [RunState.DROPPING, 3, ""], "settled after a reload")
		ok(run.orb_by_id(id) == null, "the orb is lost")
		eq([run.drops_left, run.usable_orbs().size()], [4, 3], "one drop used, one orb steps in")
		eq(run.shards > paid, id == "o0", "shards only for an own orb")
		var ids: Dictionary = {}
		for o: OwnedOrb in run.hopper + run.lost:
			ids[o.id] = true
		eq(ids.size(), run.hopper.size() + run.lost.size(), "no id twice")


## Real saves, written in the middle of floor 1 by the versions of the game before
## free orbs filled up (762751f) and before they stepped in during a floor (26f43c5).
func test_saves_from_older_versions() -> void:
	for want: Array in [["run_before_terms", [250, 650, 1600], 0], ["run_three_drops", [15, 20, 35], 3]]:
		var run: RunState = RunState.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/rules/saves/%s.json" % want[0])), cfg)
		eq(run.terms, {"targets": want[1], "drops": [3, 3, 3], "top_up": want[2], "refill": false}, want[0])
		eq([run.state, run.drops_left, run.hopper.size(), run.locked], [RunState.CHOOSE_ORB, 1, 2, ["own"]], "where it stopped")
		run.floor_banked = 5000
		play(run, "loaner-2", "incinerated")
		eq([run.state, run.floor_result["cleared"], run.hopper.size()], [RunState.FLOOR_RESULT, true, 1], "nobody steps in")
		run.acknowledge_floor()
		run.leave_workshop()
		run.descend()
		run.begin_floor()
		eq([run.quota(), run.drops_left, run.hopper.size()], [want[1][1], 3, maxi(1, want[2])], "floor 2 by the old rules")
