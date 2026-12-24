extends TestSuite
## The tutorial's own run: nothing in it can be lost, and it never blocks.


func practice() -> Practice:
	return Practice.start(cfg.section("board")["sockets"], BoardAdapter.ALL_CAPABILITIES)


## One drop, with everything the app does around it.
func drop(p: Practice, outcome: String, flat: float = 0.0) -> void:
	p.before_launch()
	eq(p.run.launch(p.run.usable_orbs()[0].id), "", "launches")
	var r: DropResult = DropResult.new()
	r.drop_id = p.run.drop["drop_id"]
	r.orb_id = p.run.drop["orb_id"]
	r.outcome = outcome
	r.flat_ac = flat
	eq(p.run.resolve(r), "", "resolves")
	p.settle()


func test_lost_orbs_come_back() -> void:
	var p: Practice = practice()
	for i: int in 20:
		drop(p, "incinerated")
		eq([p.run.state, p.run.hopper.size(), p.run.drops_left, p.notice], [RunState.CHOOSE_ORB, 3, Practice.DROPS, Practice.RETRY], "loss %d is undone" % i)


func test_a_missed_target_goes_on() -> void:
	var p: Practice = practice()
	p.run.terms["targets"][0] = 100
	p.teach("nudge")
	for i: int in 3:
		drop(p, "chute")
		p.run.bank()
		p.settle()
	eq([p.run.state, p.run.drops_left, p.notice], [RunState.CHOOSE_ORB, Practice.DROPS, Practice.MORE_DROPS], "more drops")
	eq([p.run.floor_banked, p.run.ledger, p.run.total_fined], [30, 30, 0], "what was banked stays")


func test_workshop_leads_to_the_second_floor() -> void:
	var p: Practice = practice()
	p.teach("nudge")
	drop(p, "chute", 200.0)
	p.run.bank()
	p.run.finish_floor()
	p.settle()
	p.run.acknowledge_floor()
	p.settle()
	eq(p.run.workshop["draft"], Practice.PEGS, "two free pegs")
	eq(Workshop.take_draft(p.run, 0, "a4"), "", "placed")
	p.settle()
	eq([p.run.state, p.on_second_floor(), p.new_peg()], [RunState.CHOOSE_ORB, true, "a4"], "straight to the next drop")
	drop(p, "incinerated")
	eq([p.run.sockets["a4"], p.notice], ["add_peg", Practice.MISSED_PEG], "the peg stays for another try")


func test_resumes_and_survives_bad_data() -> void:
	var p: Practice = practice()
	p.teach("move")
	p.before_launch()
	p.run.launch(p.run.usable_orbs()[0].id)
	var back: Practice = Practice.resume(p.to_dict(), cfg.section("board")["sockets"], BoardAdapter.ALL_CAPABILITIES)
	eq([back.run.state, back.run.drops_left, back.has("move")], [RunState.CHOOSE_ORB, Practice.DROPS, true], "a drop in progress is taken back")
	for bad: Dictionary in [{}, {"run": 3, "taught": []}, {"run": {"state": "x"}, "taught": []}]:
		eq(Practice.resume(bad, cfg.section("board")["sockets"], BoardAdapter.ALL_CAPABILITIES).run.state, RunState.CHOOSE_ORB, "starts again")


func test_practice_numbers_stay_out_of_the_real_game() -> void:
	practice()
	eq(RulesConfig.load_default().floors()[0]["quota"], cfg.floors()[0]["quota"], "the real target")
	eq(cfg.floor_count(), 3, "the real floors")
