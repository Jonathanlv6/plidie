extends TestSuite
## Every workshop item and every number that crosses from the rules to the real
## board and back, checked on the real simulation.

var board: StageBoard


func open_board() -> void:
	board = StageBoard.new(cfg)
	board.size = Vector2(720, 1000)
	tree.root.add_child(board)


func close_board() -> void:
	tree.root.remove_child(board)
	board.free()


## A run on the real board, ready to drop.
func real_run(run_seed: int = 5) -> RunState:
	var run: RunState = RunState.create(cfg, run_seed, board.capabilities(), board.sockets())
	var orbs: Array[OwnedOrb] = []
	for i: int in 5:
		var o: OwnedOrb = OwnedOrb.mint(cfg, 9, 40 + i)
		o.material = "brass"
		o.surface_float = 0.2
		o.id = "o%d" % i
		orbs.append(o)
	run.commit_hopper(orbs)
	run.begin_floor()
	return run


func launch(run: RunState, id: String = "o0", aim: Dictionary = {"x": 9.0, "angle": 5.0, "speed": 12.0, "spin": 0.0}) -> void:
	board.prepare(run.spec_for(id))
	eq(run.launch(id, aim), "", "launch")
	board.start_drop(run.spec_for(id))


func step(seconds: float) -> void:
	for i: int in ceili(seconds * 30.0):
		board.stage._process(1.0 / 30.0)


## Plays to the end and returns every result the adapter sent.
func finish() -> Array[DropResult]:
	var got: Array[DropResult] = []
	var take: Callable = func(r: DropResult) -> void: got.append(r)
	board.drop_finished.connect(take)
	var tries: int = 0
	while got.is_empty() and tries < 6000:
		tries += 1
		board.stage._process(1.0 / 30.0)
	step(1.0)
	board.drop_finished.disconnect(take)
	return got


func types() -> Dictionary:
	var out: Dictionary = {}
	for e: Dictionary in board.stage.sim.def.elements:
		out[e["id"]] = e["type"]
	return out


func test_sockets_are_real_pegs_and_never_risk_slots() -> void:
	open_board()
	var data: Dictionary = GameData.board(BoardAdapter.BOARD)
	var sockets: Dictionary = board.sockets()
	ok(sockets.size() > 20, "plenty of pegs")
	for id: String in data["risk_slots"]:
		ok(not sockets.has(id), "risk slot %s" % id)
	for id: String in sockets:
		ok(BoardMap.places().has(id), "%s has a place on the map" % id)
	close_board()


func test_swap_add_and_remove_reach_the_board() -> void:
	open_board()
	var run: RunState = real_run()
	board.prepare(run.spec_for("o0"))
	eq(types()["a3"], "pin", "before")
	eq(types()["s1"], "empty", "stud before")
	for peg: String in ["add_peg", "mult_peg", "compound_peg", "risk_peg"]:
		run.sockets["a3"] = peg
		run.sockets["s1"] = peg
		run.sockets["d2"] = ""
		board.prepare(run.spec_for("o0"))
		eq(types()["a3"], peg, "swapped")
		eq(types()["s1"], peg, "added")
		eq(types()["d2"], "empty", "removed")
	close_board()


func test_floor_numbers_reach_the_board() -> void:
	open_board()
	var run: RunState = real_run()
	for i: int in cfg.floor_count():
		run.floor_index = i
		board.prepare(run.spec_for("o0"))
		var f: Dictionary = board.stage.sim.floor_cfg
		for key: String in ["fuse_s", "chute_width", "chute_speed", "chute_travel", "risk_pegs"]:
			eq(float(f[key]), float(GameData.floors()[i][key]), "floor %d %s" % [i + 1, key])
	close_board()


func test_double_ledger_gives_a_risked_orb_a_nudge() -> void:
	open_board()
	var run: RunState = real_run()
	run.relics.append("double_ledger")
	board.prepare(run.spec_for("o0"))
	eq(board.stage.sim.nudges_left, 2, "plain orb")
	run.carried["o0"] = 1.5
	board.prepare(run.spec_for("o0"))
	eq(board.stage.sim.nudges_left, 3, "risked orb")
	close_board()


func test_cryo_and_overcharge() -> void:
	open_board()
	var run: RunState = real_run()
	launch(run)
	step(0.5)
	var c: Dictionary = cfg.section("consumables")
	var whole: int = board.stage.sim.fuse_extended
	board.use_consumable("cryo", c["cryo"])
	step(0.1)
	eq(board.stage.sim.fuse_extended - whole, 420, "3.5 s")
	eq(board.item_block("cryo"), "", "a second one still helps")
	board.use_consumable("cryo", c["cryo"])
	step(0.1)
	eq(board.stage.sim.fuse_extended, 540, "4.5 s is the most")
	ok(board.item_block("cryo") != "", "a third would be wasted")
	var before: int = board.stage.sim.nudges_left
	board.use_consumable("overcharge", c["overcharge"])
	step(0.1)
	eq(board.stage.sim.nudges_left, before + 2, "two more nudges")
	close_board()


func test_tether_keeps_the_orb_and_pays_nothing() -> void:
	short_floors()
	open_board()
	var run: RunState = real_run()
	launch(run)
	step(1.0)
	board.use_consumable("tether", cfg.section("consumables")["tether"])
	var got: Array[DropResult] = finish()
	eq(got.size(), 1, "one result")
	eq(got[0].outcome, DropResult.ABORTED, "outcome")
	eq(run.resolve(got[0]), "", "accepted")
	eq(run.ledger, 0, "pays nothing")
	ok(run.orb_by_id("o0") != null, "orb kept")
	eq(run.drops_left, 2, "the drop is used up")
	close_board()


## Finds a run whose first drop shatters, then plays the same drop with foam.
func test_foam_absorbs_a_shatter() -> void:
	open_board()
	var found: int = 0
	for s: int in 400:
		var run: RunState = real_run(s)
		for id: String in ["a3", "a4", "b3", "b4", "c3", "d3", "d4"]:
			run.sockets[id] = "risk_peg"
		var plain: Dictionary = outcome_of(run)
		if plain["outcome"] != "shattered":
			continue
		run.belt.append("foam")
		eq(run.arm_foam(), "", "armed")
		var saved: Dictionary = outcome_of(run)
		ok(saved["duration"] > plain["duration"], "the orb went on after the first shatter")
		found += 1
		if found == 5:
			break
	eq(found, 5, "shatters found")
	close_board()


func outcome_of(run: RunState) -> Dictionary:
	var sim: BoardSim = BoardSim.new(board.config_for(run.spec_for("o0")))
	sim.launch(9.5, 0.0, 12.0)
	while not sim.finished:
		sim.step()
	return sim.result()


func test_mirror_lens_raises_risk_pegs_on_the_board() -> void:
	open_board()
	var found: bool = false
	for s: int in 200:
		var run: RunState = real_run(s)
		run.relics.append("mirror_lens")
		run.sockets["a4"] = "risk_peg"
		run.risk_bonus = 0.25
		var sim: BoardSim = BoardSim.new(board.config_for(run.spec_for("o0")))
		sim.launch(10.0, 0.0, 12.0)
		while not sim.finished:
			sim.step()
			for e: Dictionary in sim.events:
				if e["type"] == "score" and e["element"] == "a4":
					near(e["comp_mult"], 2.25, "2.0 + 0.25")
					found = true
		if found:
			break
	ok(found, "a risk peg was survived")
	close_board()


func test_vernier_shows_a_second_bounce() -> void:
	open_board()
	var run: RunState = real_run()
	var lengths: Array[int] = []
	for relic: bool in [false, true]:
		if relic:
			run.relics.append("vernier")
		board.prepare(run.spec_for("o0"))
		board.set_aim({"x": 10.2, "angle": 0.0, "speed": 20.0, "spin": 0.0})
		step(0.1)
		lengths.append(board.stage.fx.preview.size())
	ok(lengths[1] > lengths[0], "longer preview: %s" % [lengths])
	close_board()


func test_every_drop_ends_once_and_the_shown_number_is_paid() -> void:
	open_board()
	var chutes: int = 0
	var splits: int = 0
	for s: int in 40:
		var run: RunState = real_run(s)
		run.orb_by_id("o0").surface_float = 0.2 if s % 4 else 0.9
		var shown: Array[int] = [0]
		var watch: Callable = func(live: Dictionary) -> void: shown[0] = run.live_yield(live["pieces"])
		board.live_changed.connect(watch)
		launch(run, "o0", {"x": 5.0 + s * 0.25, "angle": 0.0, "speed": 10.0, "spin": 0.0})
		var got: Array[DropResult] = finish()
		board.live_changed.disconnect(watch)
		eq(got.size(), 1, "one result for drop %d" % s)
		eq(run.resolve(got[0]), "", "accepted")
		if got[0].split:
			splits += 1
			ok(run.orb_by_id("o0") == null, "a split orb is gone")
		elif got[0].outcome == DropResult.CHUTE:
			chutes += 1
			ok(absi(int(run.decision["bank"]) - roundi(shown[0] * got[0].chute_mult)) <= 1, "shown %d, paid %d, chute x%.1f" % [shown[0], run.decision["bank"], got[0].chute_mult])
	ok(chutes > 5 and splits > 2, "both kinds seen: %d chutes, %d splits" % [chutes, splits])
	close_board()


func test_cancel_sends_no_result() -> void:
	open_board()
	launch(real_run())
	step(1.0)
	board.cancel_drop()
	var got: Array[DropResult] = []
	board.drop_finished.connect(func(r: DropResult) -> void: got.append(r))
	step(20.0)
	eq(got.size(), 0, "silent")
	close_board()


func test_pause_stops_the_drop() -> void:
	open_board()
	launch(real_run())
	step(0.5)
	board.set_paused(true)
	var tick: int = board.stage.sim.tick
	step(2.0)
	eq(board.stage.sim.tick, tick, "frozen")
	board.set_paused(false)
	step(0.5)
	ok(board.stage.sim.tick > tick, "goes on")
	close_board()


func test_a_save_with_old_socket_ids_still_works() -> void:
	open_board()
	var run: RunState = real_run()
	run.sockets = {"a1": "mult_peg", "a2": "pin", "b2": "risk_peg", "u1": "add_peg", "u2": ""}
	run = reload(run)
	ok(run != null, "the save loads")
	ok(run.fit_sockets(board.sockets()), "fitted")
	eq(run.sockets.keys(), board.sockets().keys(), "only the board's own sockets")
	eq(run.sockets["a1"], "mult_peg", "a peg that still has a place is kept")
	ok(not run.fit_sockets(board.sockets()), "nothing more to change")
	board.prepare(run.spec_for("o0"))
	eq(types()["a1"], "mult_peg", "on the board")
	close_board()


func test_the_board_data_is_whole() -> void:
	eq(StageBoard.problem(), "", "no problem")
