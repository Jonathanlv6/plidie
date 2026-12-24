extends TestSuite
## Plays random runs on the fake board. Win rates printed here are PROVISIONAL:
## the fake board has no physics and proves nothing about balance.

const RUNS: int = 5000


func test_random_runs_never_stick_or_duplicate() -> void:
	_play_many("real quotas")


## Easy quotas, so that late floors, full workshops and wins are covered too.
func test_easy_random_runs_reach_every_ending() -> void:
	for f: Dictionary in cfg.floors():
		f["quota"] = 40
	var ends: Dictionary = _play_many("easy quotas")
	for want: String in ["cleared on floor 3", "extracted on floor 1", "extracted on floor 2", "quota missed on floor 3"]:
		ok(int(ends.get(want, 0)) > 50, "'%s' happens often" % want)


func _play_many(label: String) -> Dictionary:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = 20261224
	var p: Profile = Profile.create(cfg, 42)
	var ends: Dictionary = {}
	var longest: int = 0
	for n: int in RUNS:
		if r.randf() < 0.3:
			p.buy_sample()
		var pool: Array[OwnedOrb] = p.vault.duplicate()
		for i: int in 3:
			pool.append(OwnedOrb.mint_loaner(cfg, i + 1))
		var take: int = mini(pool.size(), r.randi_range(3, 5))
		var orbs: Array[OwnedOrb] = []
		for i: int in take:
			orbs.append(pool.pop_at(r.randi_range(0, pool.size() - 1)))
			p.vault.erase(orbs[-1])
		p.runs_started += 1
		var run: RunState = RunState.create(cfg, p.next_run_seed(), BoardAdapter.ALL_CAPABILITIES)
		run.commit_hopper(orbs)
		var steps: int = 0
		while not run.is_over() and steps < 400:
			steps += 1
			_step(run, r)
			var problem: String = _broken(run, take)
			if problem != "":
				ok(false, "run %d step %d in %s: %s" % [n, steps, run.state, problem])
				return ends
			if n % 10 == 0:
				var back: RunState = reload(run)
				if back == null or snapshot(back) != snapshot(run):
					ok(false, "run %d step %d in %s does not reload the same" % [n, steps, run.state])
					return ends
				run = back
		if not run.is_over():
			ok(false, "run %d stuck in %s" % [n, run.state])
			return ends
		longest = maxi(longest, steps)
		var key: String = "%s on floor %d" % [run.summary["reason"], run.summary["floor"]]
		ends[key] = int(ends.get(key, 0)) + 1
		var before: int = p.credits
		p.settle(run)
		eq(p.credits - before, run.ledger - Formulas.heat_tax(cfg, run.ledger), "payout")
		var seen: Dictionary = {}
		for o: OwnedOrb in p.vault:
			if seen.has(o.id):
				ok(false, "orb %s twice in the vault" % o.id)
				return ends
			seen[o.id] = true
	eq(p.vault.filter(func(o: OwnedOrb) -> bool: return o.loaner).size(), 0, "no free orb is ever kept")
	print("     PROVISIONAL fake-board results, random play, %s, %d runs, longest %d steps: %s" % [label, RUNS, longest, ends])
	return ends


func _broken(run: RunState, started_with: int) -> String:
	if run.ledger != run.total_banked - run.total_spent - run.total_fined:
		return "credits do not add up"
	if run.ledger < 0 or run.drops_left < 0:
		return "negative number"
	# Free ones may join on a new floor, but no other orb appears or goes missing.
	var all: Array[OwnedOrb] = run.hopper + run.lost
	if all.size() < started_with or (all.size() > started_with and all.filter(func(o: OwnedOrb) -> bool: return o.loaner).size() < all.size() - started_with):
		return "orb count changed"
	var seen: Dictionary = {}
	for o: OwnedOrb in run.hopper + run.lost:
		if seen.has(o.id):
			return "orb twice"
		seen[o.id] = true
	if not run._consistent():
		return "state is inconsistent"
	return ""


func _step(run: RunState, r: RandomNumberGenerator) -> void:
	match run.state:
		RunState.FLOOR_START:
			eq(run.begin_floor(), "", "begin_floor")
		RunState.CHOOSE_ORB:
			if run.belt.has("foam") and r.randf() < 0.5:
				run.arm_foam()
			if run.quota_met() and r.randf() < 0.5:
				eq(run.finish_floor(), "", "finish_floor")
				return
			if r.randf() < 0.005:
				eq(run.abandon(), "", "abandon")
				return
			var usable: Array[OwnedOrb] = run.usable_orbs()
			eq(run.launch(usable[r.randi_range(0, usable.size() - 1)].id), "", "launch")
		RunState.DROPPING:
			if not run.belt.is_empty() and r.randf() < 0.3:
				run.use_in_drop(run.belt[0])
			if r.randf() < 0.02:
				eq(run.resolve_interrupted(), "", "interrupted")
				return
			var res: DropResult = FakeSimulator.simulate(cfg, run.spec_for(run.drop["orb_id"]))
			if r.randf() < 0.02:
				res.split = false
				res.pieces = []
				res.outcome = DropResult.ABORTED
			eq(run.resolve(res), "", "resolve")
		RunState.DECISION:
			if run.risk_block() != "" or r.randf() < 0.6:
				eq(run.bank(), "", "bank")
			else:
				eq(run.risk(), "", "risk")
		RunState.FLOOR_RESULT:
			eq(run.acknowledge_floor(), "", "acknowledge")
		RunState.WORKSHOP:
			var sockets: Array = run.sockets.keys()
			for i: int in r.randi_range(0, 8):
				var socket: String = sockets[r.randi_range(0, sockets.size() - 1)]
				match r.randi_range(0, 5):
					0: Workshop.take_draft(run, r.randi_range(0, 3), socket)
					1: Workshop.buy_peg(run, r.randi_range(0, 3), socket)
					2: Workshop.remove_peg(run, socket)
					3: Workshop.reroll(run)
					4: Workshop.buy_relic(run, r.randi_range(0, 2))
					5: Workshop.buy_consumable(run, r.randi_range(0, 2))
			eq(run.leave_workshop(), "", "leave")
		RunState.EXTRACT_OR_DESCEND:
			if run.hopper.is_empty() or r.randf() < 0.25:
				eq(run.extract(), "", "extract")
			else:
				eq(run.descend(), "", "descend")
