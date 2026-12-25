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
	eq(new_run().terms, {"targets": [7, 7, 7], "drops": [9, 9, 9], "top_up": 1, "refill": false}, "a new run gets the new rules")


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
	run = RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), cfg)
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
