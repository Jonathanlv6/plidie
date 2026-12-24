extends TestSuite


func shop(ledger: int = 100000, seed_value: int = 7) -> RunState:
	var run: RunState = new_run(3, 200, seed_value)
	to_workshop(run)
	run.ledger = ledger
	return run


func test_costs_rise() -> void:
	var run: RunState = shop()
	var spent: Array[int] = []
	for i: int in 3:
		spent.append(Workshop.cost(run, "swap"))
		Workshop.buy_peg(run, i, "a%d" % (i + 1))
	eq(spent, [120, 160, 200] as Array[int], "swaps")
	eq(100000 - run.ledger, 480, "charged")
	Workshop.reroll(run)
	eq(Workshop.cost(run, "reroll"), 85, "second reroll")
	eq(Workshop.cost(run, "add"), 160, "first add")
	Workshop.buy_peg(run, 0, "s1")
	eq(Workshop.cost(run, "add"), 210, "second add")
	eq(Workshop.remove_peg(run, "b5"), "", "remove")
	eq(Workshop.cost(run, "remove"), 135, "second removal")
	eq(run.sockets["b5"], "", "socket is empty")
	ok(Workshop.remove_peg(run, "b5") != "", "nothing left to remove")


func test_rerolls_reset_each_floor_but_services_do_not() -> void:
	var run: RunState = shop()
	Workshop.reroll(run)
	Workshop.buy_peg(run, 0, "a1")
	run.leave_workshop()
	run.descend()
	to_workshop(run)
	eq(Workshop.cost(run, "reroll"), 50, "reroll reset")
	eq(Workshop.cost(run, "swap"), 160, "swap not reset")


func test_spending_leaves_quota_progress() -> void:
	var run: RunState = shop(5000)
	var progress: int = run.floor_banked
	Workshop.buy_peg(run, 0, "a1")
	ok(run.ledger < 5000, "spent")
	eq(run.floor_banked, progress, "progress untouched")


func test_poor_player_is_refused_cleanly() -> void:
	var run: RunState = shop(10)
	var before: String = snapshot(run)
	for why: String in [Workshop.buy_peg(run, 0, "a1"), Workshop.remove_peg(run, "a1"), Workshop.reroll(run),
			Workshop.buy_relic(run, 0), Workshop.buy_consumable(run, 0)]:
		ok(why != "", "refused")
	eq(snapshot(run), before, "nothing changed")
	eq(Workshop.take_draft(run, 0, "s1"), "", "the free peg is still free")
	eq(run.ledger, 10, "free")
	ok(Workshop.take_draft(run, 1, "s2") != "", "only one")


func test_bad_places_and_offers() -> void:
	var run: RunState = shop()
	ok(Workshop.buy_peg(run, 0, "nowhere") != "", "unknown socket")
	ok(Workshop.buy_peg(run, -1, "a1") != "", "negative index")
	ok(Workshop.buy_peg(run, 9, "a1") != "", "index too high")
	eq(Workshop.buy_peg(run, 0, "a1"), "", "good")
	ok(Workshop.buy_peg(run, 0, "a2") != "", "sold out")


func test_limits() -> void:
	var run: RunState = shop()
	run.belt = ["cryo", "cryo", "cryo"]
	ok(Workshop.buy_consumable(run, 0) != "", "belt full")
	cfg.data["workshop"]["relic_max"] = 1
	eq(Workshop.buy_relic(run, 0), "", "first relic")
	ok(Workshop.buy_relic(run, 1) != "", "relic limit")


func test_same_seed_same_offers() -> void:
	for s: int in 200:
		var a: RunState = shop(100000, s)
		var b: RunState = shop(100000, s)
		eq(a.workshop, b.workshop, "seed %d" % s)
		# Spending and extra rerolls on floor 1 must not change floor 2 pegs.
		Workshop.reroll(a)
		Workshop.reroll(a)
		Workshop.buy_consumable(a, 0)
		for run: RunState in [a, b]:
			run.leave_workshop()
			run.descend()
			to_workshop(run)
		eq(a.workshop, b.workshop, "floor 2, seed %d" % s)


func test_offers_are_distinct_and_unowned() -> void:
	for s: int in 300:
		var run: RunState = shop(100000, s)
		run.relics = ["vernier"]
		Workshop.reroll(run)
		for k: String in ["draft", "pegs", "relics", "consumables"]:
			var seen: Dictionary = {}
			for id: String in run.workshop[k]:
				if seen.has(id) or id == "pin" or (k == "relics" and id == "vernier"):
					ok(false, "bad offer %s in %s" % [id, k])
				seen[id] = true
		ok(run.workshop["draft"].size() == 3, "three free pegs")


func test_only_effects_the_board_has_are_offered() -> void:
	var run: RunState = shop()
	run.capabilities = ["peg_swap"]
	for i: int in 30:
		run.workshop["rerolls"] = i
		Workshop._stock(run, run.workshop)
		for id: String in run.workshop["pegs"]:
			ok(id in ["add_peg", "mult_peg", "compound_peg", "risk_peg"], "peg %s" % id)
		for id: String in run.workshop["relics"]:
			ok(id in ["double_ledger", "salvage_dynamo"], "relic %s" % id)
		eq(run.workshop["consumables"], [], "no consumables")
	ok(Workshop.buy_peg(run, 0, "s1") != "", "no bolt-ons on this board")
	ok(Workshop.remove_peg(run, "a1") != "", "no removals on this board")
	run.capabilities = []
	eq(Workshop.open(run)["draft_done"], true, "no draft when no pegs work")


func test_every_need_is_a_known_capability() -> void:
	for kind: String in ["pegs", "relics", "consumables"]:
		for id: String in cfg.section(kind):
			for need: String in cfg.section(kind)[id]["needs"]:
				ok(BoardAdapter.ALL_CAPABILITIES.has(need), "%s needs %s" % [id, need])
	ok(true, "checked")
