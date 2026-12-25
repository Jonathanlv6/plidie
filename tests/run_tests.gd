extends SceneTree
## Core tests. tools/gd.sh tests/run_tests.gd

## Exact results of fixed drops. The same on every platform. If you changed the
## physics on purpose, raise BoardSim.PHYSICS_VERSION and paste the new values.
const GOLDEN := { "brass": "5a6e0f4764e889d9", "steel": "2b99538c4e3ae793", "glass": "94eb1a2cdd295fea", "worn": "27567ad0768eb6a8" }

var fails := 0
var checks := 0

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL  ", what)

func drop(cfg := {}, x := 9.0, a := 12.0, s := 14.0, w := 5.0, nudges := {}) -> BoardSim:
	var sim := BoardSim.new(cfg)
	sim.launch(x, a, s, w)
	while not sim.finished:
		if nudges.has(sim.tick):
			sim.nudge(nudges[sim.tick])
		sim.step()
	return sim

func _init() -> void:
	for t: Callable in [maths, geometry, free_fall, bounce_rule, spin_curve, tunnelling, determinism, golden, replays, forks, preview, fuse, nudges, worn_orbs, risk, items, results, stalls, untouched_launch, dead_centre, stage, slow_finish]:
		var before := fails
		t.call()
		print("%s  %s" % ["ok  " if fails == before else "BAD ", t.get_method()])
	print("%d checks, %d failed" % [checks, fails])
	quit(1 if fails else 0)

func maths() -> void:
	var worst := 0.0
	for i in 2000:
		var a := -20.0 + i * 0.02
		worst = maxf(worst, absf(Det.dsin(a) - sin(a)))
		worst = maxf(worst, absf(Det.dcos(a) - cos(a)))
	ok(worst < 1e-9, "sine error %s" % worst)
	var r := Pcg32.new(42, 54)
	# Published PCG32 reference output for this seed and stream.
	ok([r.next_u32(), r.next_u32(), r.next_u32()] == [0xa15c02b7, 0x7b47f409, 0xba1d3330], "PCG32 reference values")

func geometry() -> void:
	for f: Dictionary in GameData.floors():
		var bad := BoardLinter.check(BoardDef.build("brass_assay_frame", {}, int(f.risk_pegs)))
		ok(bad.is_empty(), "board problems: %s" % bad)

func free_fall() -> void:
	var s := BoardSim.new({"orb": {"float": 0.0}})
	s.launch(10.0, 0.0, 5.0)
	for i in 30:
		s.step()
	# 0.25 s: 5 * 0.25 + 40 * 0.25^2 / 2 = 2.5, less a little drag.
	ok(absf(s.orbs[0].y - 1.5 - 2.5) < 0.05, "fell %.3f" % (s.orbs[0].y - 1.5))

func bounce_rule() -> void:
	var s := BoardSim.new({"orb": {"material": "brass", "float": 0.375}})
	s.launch(10.0, 0.0, 5.0)
	var o := s.orbs[0]
	o.spin = 0.0; o.vx = 0.0; o.vy = 20.0
	s._bounce(o, s.def.index.a4, 0.0, -1.0, 0.0)
	ok(absf(o.vy + 20.0 * sqrt(0.74 * 0.62)) < 0.001, "bounce speed %.3f" % o.vy)

func spin_curve() -> void:
	# Clockwise spin on a falling orb must push it left on screen (F = spin x v).
	var a := BoardSim.new(); a.launch(10.0, 0.0, 14.0, 30.0)
	var b := BoardSim.new(); b.launch(10.0, 0.0, 14.0, -30.0)
	for s: BoardSim in [a, b]: # Take out the launcher's wobble, to compare the spin alone.
		s.orbs[0].x = 10.0; s.orbs[0].vx = 0.0; s.orbs[0].vy = 14.0
	for i in 12:
		a.step(); b.step()
	ok(a.orbs[0].x < 9.999 and b.orbs[0].x > 10.001, "spin curves the path")
	ok(absf((a.orbs[0].x - 10.0) + (b.orbs[0].x - 10.0)) < 1e-9, "and does so evenly")

func tunnelling() -> void:
	# Full speed at every fixed collider from many directions; never end up inside one.
	var s := BoardSim.new({"floor": {"risk_pegs": 0}})
	s.launch(10.0, 0.0, 5.0)
	var o := s.orbs[0]
	var deepest := 0.0
	for shot in 500:
		var a := shot * 0.7
		var c := shot % s.def.cr.size()
		o.x = clampf(s.def.ax[c] - 2.5 * cos(a), 0.6, 19.4)
		o.y = clampf(s.def.ay[c] - 2.5 * sin(a), 0.6, 22.0)
		if depth(s, o) > 0.0:
			continue
		o.vx = 60.0 * cos(a); o.vy = 60.0 * sin(a)
		for i in 40:
			s._move(o, 0.0)
			if o.outcome != "" or o.held_until >= 0:
				o.outcome = ""; o.held_until = -1
				break
			deepest = maxf(deepest, depth(s, o))
	ok(deepest < 0.001, "went %.5f D inside a collider" % deepest)

func depth(s: BoardSim, o: Orb) -> float:
	var d := 0.0
	for c in s.def.cr.size():
		d = maxf(d, o.r + s.def.cr[c] - Det.seg_dist(o.x, o.y, s.def.ax[c], s.def.ay[c], s.def.bx[c], s.def.by[c]))
	return d

func determinism() -> void:
	var first := ""
	for i in 20:
		var h := drop({"seed": 9, "clock": 333}, 6.5, -20.0, 22.0, 18.0, {150: 0, 300: 1}).state_hash()
		if first == "":
			first = h
		ok(h == first, "run %d differs" % i)

func golden_cases() -> Dictionary:
	return {
		"brass": drop({"seed": 1}).state_hash(),
		"steel": drop({"seed": 2, "clock": 500, "orb": {"material": "steel", "float": 0.001}}, 4.0, 40.0, 30.0, -20.0, {200: 1}).state_hash(),
		"glass": drop({"seed": 3, "floor": GameData.floors()[2], "orb": {"material": "glass", "float": 0.5}}, 14.0, -33.0, 25.0, 30.0).state_hash(),
		"worn": drop({"seed": 4, "orb": {"material": "brass", "float": 0.995}}, 10.0, 3.0, 36.0).state_hash(),
	}

func golden() -> void:
	var got := golden_cases()
	if got != GOLDEN:
		print("      new values: ", got)
	ok(got == GOLDEN, "results changed")

func replays() -> void:
	for i in 25:
		var s := drop({"seed": i, "clock": i * 97, "orb": {"float": i / 25.0, "pattern_seed": i}}, 3.0 + i * 0.5, -60.0 + i * 5.0, 6.0 + i, i - 12.0, {120: 0, 260: 2})
		# Through text and back, as if saved to disk.
		var r: Dictionary = JSON.parse_string(JSON.stringify(SimTools.make_replay(s), "", true, true))
		ok(SimTools.verify(r), "replay %d" % i)
		ok(JSON.stringify(r).length() < 3000, "replay size")

func forks() -> void:
	var a := BoardSim.new({"seed": 5}); a.launch(8.0, 5.0, 12.0)
	for i in 200: a.step()
	var b := a.fork()
	for i in 60: b.step()
	var before := a.state_hash()
	ok(before == a.state_hash() and a.tick <= 200, "a fork leaves the original alone")
	for i in 60: a.step()
	ok(a.state_hash() == b.state_hash(), "a fork takes the same path")

func preview() -> void:
	var cfg := {"seed": 8}
	var pts := SimTools.preview(cfg, 7.0, 25.0, 20.0, 10.0)
	var s := BoardSim.new(cfg); s.launch(7.0, 25.0, 20.0, 10.0)
	var same := true
	for i in range(1, pts.size()):
		s.step()
		same = same and pts[i] == Vector2(s.orbs[0].x, s.orbs[0].y)
	ok(same and pts.size() > 10, "the preview is the real path")

func fuse() -> void:
	var s := BoardSim.new({"floor": {"fuse_s": 2.0}})
	s.launch(10.0, 0.0, 5.0)
	var seen := {}
	while not s.finished:
		s.orbs[0].x = 10.0; s.orbs[0].y = 3.0; s.orbs[0].vx = 0.0; s.orbs[0].vy = 0.0 # Hold it up.
		s.step()
		seen[s.fuse_state] = s.tick
		if s.tick > 6000: break
	ok(seen.size() >= 5 and seen.has(BoardSim.Fuse.OVERDRIVE), "all fuse states, got %s" % seen)
	ok(s.finished and s.result().outcome == "incinerated", "the furnace always ends the drop")
	var e := BoardSim.new()
	e._extend_fuse(3.0); e._extend_fuse(3.0)
	ok(e.fuse_extended == 540, "extensions stop at 4.5 s")

func nudges() -> void:
	var s := BoardSim.new(); s.launch(10.0, 0.0, 5.0)
	s.step()
	var v := s.orbs[0].vx
	ok(s.nudge(BoardSim.Nudge.RIGHT), "first nudge")
	ok(not s.nudge(BoardSim.Nudge.RIGHT), "blocked while cooling down")
	s.step()
	ok(absf(s.orbs[0].vx - v - s.T.nudge_side / 1.06 / 0.4) < 0.05, "nudge speed")
	for i in 102: s.step()
	ok(s.nudge(BoardSim.Nudge.UP), "second nudge")
	for i in 110: s.step()
	ok(not s.nudge(BoardSim.Nudge.LEFT), "only two")

func worn_orbs() -> void:
	var split := 0
	for i in 60:
		var s := drop({"seed": i, "orb": {"float": 0.9}}, 4.0 + i * 0.2, 0.0, 36.0)
		var r := s.result()
		if r.split:
			split += 1
			var total := 0.0
			for p: Dictionary in r.pieces: total += p.share
			ok(total <= 1.1501 * 1.1001 and not r.orb_intact, "pieces never carry too much value: %.3f" % total)
			ok(s.orbs.size() < 40, "piece count")
	ok(split > 10, "worn orbs split (%d of 60)" % split)
	for i in 60:
		ok(not drop({"seed": i, "orb": {"float": 0.6}}, 4.0 + i * 0.2, 0.0, 36.0).result().split, "sound orbs never split")

func risk() -> void:
	ok(absf(BoardSim.new({"orb": {"material": "brass", "float": 0.5}}).risk_chance() - 0.15 * 12.5 / 17.2) < 1e-6, "risk chance")
	ok(BoardSim.new({"orb": {"material": "glass"}}).risk_chance() > BoardSim.new({"orb": {"material": "steel"}}).risk_chance(), "glass is riskier")

func items() -> void:
	var base := BoardSim.new({"floor": {"risk_pegs": 0}})
	var gone := BoardSim.new({"floor": {"risk_pegs": 0}, "peg_changes": {"a4": "", "s1": "mult_peg", "s2": "pin"}})
	ok(gone.def.cr.size() == base.def.cr.size() + 1, "one peg removed, two added")
	ok(gone.def.index == base.def.index, "ids keep their places")
	for type in ["pin", "add_peg", "mult_peg", "compound_peg", "risk_peg"]:
		var full := {}
		for st: Dictionary in base.def.raw.studs: full[st.id] = type
		ok(BoardLinter.check(BoardDef.build("brass_assay_frame", full)).is_empty(), "%s fits every stud" % type)
	# A risk peg that always fails: absorbed once, then fatal.
	for absorb: int in [1, 0]:
		var s := BoardSim.new({"peg_changes": {"a4": "risk_peg"}, "absorb_shatters": absorb, "risk_bonus": 0.25})
		s.launch(10.0, 0.0, 5.0)
		var e: Dictionary = s.def.elements[s.def.index.a4].duplicate()
		e.risk = 1000.0
		s.T = s.T.duplicate(); s.T.risk_max = 1.0
		s._peg_effect(s.orbs[0], s.def.index.a4, e)
		ok((s.orbs[0].outcome == "") == (absorb == 1), "absorb %d" % absorb)
		if absorb: ok(s.orbs[0].comp_mult == 2.25, "risk bonus pays")
	# Commands work mid-drop, and replay exactly.
	var s := BoardSim.new({"seed": 6}); s.launch(8.0, 4.0, 14.0)
	while not s.finished:
		if s.tick == 100: s.command("fuse", 3.5)
		if s.tick == 110: s.command("nudges", 2)
		if s.tick == 120: s.nudge(BoardSim.Nudge.LEFT)
		s.step()
	ok(s.fuse_extended == 420 and s.nudges_left == 3, "fuse and nudges added")
	ok(SimTools.verify(JSON.parse_string(JSON.stringify(SimTools.make_replay(s), "", true, true))), "commands replay")
	var a := BoardSim.new(); a.launch(8.0, 4.0, 14.0)
	for i in 50: a.step()
	a.command("abort"); a.step()
	ok(a.finished and a.result().outcome == "aborted" and a.result().orb_intact, "abort brings the orb home")
	ok(SimTools.preview({}, 8.0, 4.0, 14.0, 0.0, 2).size() > SimTools.preview({}, 8.0, 4.0, 14.0, 0.0).size(), "longer preview")

func results() -> void:
	var r := drop().result()
	for k in ["orb_id", "outcome", "flat_ac", "add_mult", "comp_mult", "chute_mult", "duration", "peg_hits", "miss_distance_mm", "cause", "last_element", "share", "orb_intact", "split", "pieces", "state_hash"]:
		ok(r.has(k), "result has " + k)
	var s := BoardSim.new({"peg_changes": {"a4": "compound_peg"}})
	ok(s.def.elements[s.def.index.a4].type == "compound_peg", "peg changes apply")

func stalls() -> void:
	# Many drops; every one must end well before the time limit.
	var rng := Pcg32.new(5, 5)
	var worst := 0.0
	for i in 150:
		var s := drop({"seed": i, "clock": rng.next_u32() % 9999, "floor": GameData.floors()[i % 3], "orb": {"material": ["brass", "steel", "glass"][i % 3], "float": rng.next_float()}},
			2.0 + 16.0 * rng.next_float(), -70.0 + 140.0 * rng.next_float(), 5.0 + 31.0 * rng.next_float(), -36.0 + 72.0 * rng.next_float())
		var r := s.result()
		worst = maxf(worst, r.duration)
		ok(r.outcome != "aborted", "drop %d hit the time limit" % i)
	ok(worst < 40.0, "longest drop %.1f s" % worst)

## Seconds until the orb is clear of the peg straight below the launcher, or 99.
func time_in_column(s: BoardSim) -> float:
	var from: float = s.launch_params.x
	while not s.finished:
		s.step()
		if absf(s.orbs[0].x - from) > 0.7:
			return s.tick / 120.0
	return 99.0

## The launch screen with nothing changed. The aim comes from the stage, as in the game.
func untouched_launch() -> void:
	var paths := {}
	var sides := {}
	var slowest := 0.0
	for i in 60:
		var st := BoardStage.new()
		st.prepare({"seed": i * 7919 - (1 << 60), "clock": i * 31, "floor": GameData.floors()[i % 3], "orb": {"material": ["brass", "steel", "glass"][i / 3 % 3], "float": 0.2}})
		sides[signf(st.aim.angle)] = true
		st.launch()
		var s := st.sim
		slowest = maxf(slowest, time_in_column(s))
		var path := ""
		while not s.finished:
			for e in s.events:
				if e.type == "impact" and path.length() < 18:
					path += e.element + " "
			s.step()
		paths[path] = true
		ok(s.result().outcome != "aborted" and s.result().duration < 25.0, "untouched drop %d ends in time" % i)
		ok(SimTools.verify(JSON.parse_string(JSON.stringify(SimTools.make_replay(s), "", true, true))), "untouched drop %d replays, with a full size seed" % i)
		st.free()
	ok(slowest < 0.5, "an untouched orb scatters at once, slowest %.2f s" % slowest)
	ok(sides.size() == 2, "it goes to both sides")
	ok(paths.size() >= 30, "untouched drops differ: %d paths in 60" % paths.size())
	var st := BoardStage.new()
	st.prepare({"seed": 1})
	st.set_aim(7.0, 0.0, 20.0)
	for i in 10: st.prepare({"seed": i})
	ok(st.aim.x == 7.0 and st.aim.angle == 0.0 and st.aim.speed == 20.0, "the player's own aim is kept")
	st.free()

## Straight down on the middle of every peg in the top row: no endless bouncing.
func dead_centre() -> void:
	var slowest := 0.0
	for x: float in [2.2, 4.8, 7.4, 10.0, 12.6, 15.2, 17.8]:
		for m in ["brass", "steel", "glass"]:
			for power in [5.0, 14.0, 36.0]:
				for i in 4:
					var s := BoardSim.new({"seed": i * 101, "orb": {"material": m}})
					s.launch(x, 0.0, power)
					slowest = maxf(slowest, time_in_column(s))
	ok(slowest < 2.0, "slowest to leave a peg hit dead centre: %.2f s" % slowest)

func stage() -> void:
	var st := BoardStage.new()
	var got := {"impact": 0, "live": 0, "done": []}
	st.impact.connect(func(_e: Dictionary) -> void: got.impact += 1)
	st.drop_updated.connect(func(_l: Dictionary) -> void: got.live += 1)
	st.drop_finished.connect(func(r: Dictionary) -> void: got.done.append(r))
	st.prepare({"seed": 3, "high_stakes": true})
	st.set_aim(9.0, 10.0, 15.0, 0.0)
	for i in 30: st._process(1.0 / 60.0)
	ok(st.fx.preview.size() > 5, "aim preview shows")
	ok(st.launch() and not st.launch(), "launches once")
	for i in 6000:
		st._process(1.0 / 144.0 if i % 2 else 1.0 / 50.0) # Uneven frames.
	ok(got.done.size() == 1 and got.impact > 0 and got.live > 0, "signals fired: %s" % [got.done.size()])
	ok(SimTools.verify(st.last_replay), "frame rate does not change the drop")
	var ended := [false]
	st.replay_finished.connect(func() -> void: ended[0] = true)
	st.play_replay(st.last_replay)
	for i in 4000: st._process(1.0 / 60.0)
	ok(ended[0] and st.sim.state_hash() == got.done[0].state_hash and got.done.size() == 1, "replay matches")
	st.free()

## Plays one drop through the stage at 60 frames a second. Nudges at the first frame after each given tick.
func staged(i: int, slow: bool, nudge_at := []) -> Dictionary:
	var st := BoardStage.new()
	var seen := {"on": 0, "off": 0, "slow_s": 0.0, "real_s": 0.0, "is_on": false}
	st.board_event.connect(func(e: Dictionary) -> void:
		if e.type == "slowmo":
			seen["on" if e.on else "off"] += 1
			seen.is_on = e.on)
	st.finish_slow_enabled = slow
	st.prepare({"seed": i * 37, "clock": i * 131, "floor": GameData.floors()[i % 3], "orb": {"material": ["brass", "steel", "glass"][i % 3], "float": 0.4 if i % 4 else 0.95}})
	st.set_aim(3.0 + i * 0.7, -30.0 + i * 3.0, 10.0 + i * 0.5, 0.0)
	st.launch()
	var left := nudge_at.duplicate()
	while st.mode == BoardStage.Mode.RUNNING:
		if not left.is_empty() and st.sim.tick >= left[0]:
			left.pop_front()
			st.nudge(BoardSim.Nudge.LEFT)
		st._process(1.0 / 60.0)
		seen.real_s += 1.0 / 60.0
		if seen.is_on: seen.slow_s += 1.0 / 60.0
	seen.hash = st.sim.state_hash()
	seen.ticks = st.sim.tick
	seen.outcome = st.sim.result().outcome
	seen.replay = st.last_replay
	st.free()
	return seen

## Time slows above the chute on every drop. Only the clock: the drop itself stays the same, bit for bit.
func slow_finish() -> void:
	var added := 0.0
	var slowed := 0
	for i in 20:
		var a := staged(i, false)
		var b := staged(i, true)
		ok(a.on == 0 and a.hash == b.hash and a.ticks == b.ticks, "drop %d is the same with and without it" % i)
		ok(b.on == b.off, "drop %d ends its slow time" % i)
		ok(b.slow_s <= GameData.tuning().finish_max_s + 0.2, "drop %d is slow for %.2f s" % [i, b.slow_s])
		if b.outcome in ["chute", "incinerated"]:
			ok(b.on >= 1, "drop %d slows down before it lands" % i)
			slowed += 1
		added += b.real_s - a.real_s
		# Nudged in slow time: the replay plays at any speed and matches.
		var c := staged(i, true, [100, 260])
		ok(SimTools.verify(JSON.parse_string(JSON.stringify(c.replay, "", true, true))), "nudged drop %d replays" % i)
	ok(slowed >= 10, "enough drops reach the chute's height: %d" % slowed)
	ok(added / 20.0 < 1.2, "it adds %.2f s to a drop on average" % (added / 20.0))
