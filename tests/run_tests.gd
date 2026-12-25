extends SceneTree
## Physics and board tests. tools/gd.sh tests/run_tests.gd

## Exact results of fixed drops. The same on every platform. If you changed the
## physics on purpose, raise BoardSim.PHYSICS_VERSION and paste the new values.
const GOLDEN := { "plain": "7c560772105b9e32", "pushed": "925bfb0b40c9a2f0", "bumpers": "2fcb8d4b1a896463", "changed": "f0d12034604ec229" }

var fails := 0
var checks := 0

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL  ", what)

func drop(cfg := {}, x := 9.0, pushes := {}) -> BoardSim:
	var sim := BoardSim.new(cfg)
	sim.launch(x)
	while not sim.finished:
		if pushes.has(sim.tick):
			sim.push(pushes[sim.tick])
		sim.step()
	return sim

func _init() -> void:
	for t: Callable in [maths, geometry, free_fall, bounce_rule, tunnelling, determinism, golden, replays, forks, path, pushes, coins, pink, bumpers, outcomes, start_coins, skins, stuck, dead_centre, stage, slow_time]:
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
	ok(worst < 1e-9, "sine error %s" % worst)
	var r := Pcg32.new(42, 54)
	# Published PCG32 reference output for this seed and stream.
	ok([r.next_u32(), r.next_u32(), r.next_u32()] == [0xa15c02b7, 0x7b47f409, 0xba1d3330], "PCG32 reference values")

## Any peg may become a big one, so every level is checked with all of them big.
func geometry() -> void:
	ok(GameData.levels().size() == 6, "six levels")
	for i in GameData.levels().size():
		var level: Dictionary = GameData.levels()[i]
		var all := {}
		var plain := 0
		for e in BoardDef.cells(i):
			if e.type != "bumper":
				all[e.id] = "big_gold"
			if e.type == "peg":
				plain += 1
		ok(plain >= 15, "level %d has room for five prizes of pegs, has %d" % [i + 1, plain])
		var bad := BoardLinter.check(BoardDef.build(i, all))
		ok(bad.is_empty(), "level %d: %s" % [i + 1, bad])
		var widest := BoardSim.normalise({"level": i, "bucket": level.bucket + i * GameData.rules().prizes.bucket.wider})
		bad = BoardLinter.check_bucket(BoardDef.build(i), widest.bucket, widest.travel)
		ok(bad.is_empty(), "level %d, widest bucket: %s" % [i + 1, bad])
		for row: String in level.rows:
			ok(row.length() in [9, 10], "level %d row length" % (i + 1))
	ok(not BoardLinter.check(BoardDef.build(3, {"r0c1": "bumper"})).is_empty(), "the check finds a bad board")

func free_fall() -> void:
	var s := BoardSim.new()
	s.launch(10.0)
	for i in 30:
		s.step()
	var want: float = s.T.launch_speed * 0.25 + s.T.gravity * 0.03125
	ok(absf(s.ball.y - s.T.launch_y - want) < 0.05, "fell %.3f" % (s.ball.y - s.T.launch_y))

func bounce_rule() -> void:
	var s := BoardSim.new()
	s.launch(10.0)
	s.ball.vx = 0.0; s.ball.vy = 20.0
	s._bounce(s.def.index.r0c1, 0.0, -1.0, 0.0)
	ok(absf(s.ball.vy + 20.0 * 0.68) < 0.001, "bounce speed %.3f" % s.ball.vy)

func tunnelling() -> void:
	# Full speed at every fixed collider from many directions; never end up inside one.
	var s := BoardSim.new({"level": 5})
	s.launch(10.0)
	var o := s.ball
	var deepest := 0.0
	for shot in 500:
		var a := shot * 0.7
		var c := shot % s.def.cr.size()
		o.x = clampf(s.def.ax[c] - 2.5 * cos(a), 0.6, s.def.width - 0.6)
		o.y = clampf(s.def.ay[c] - 2.5 * sin(a), 0.6, 15.0)
		if depth(s) > 0.0:
			continue
		o.vx = 40.0 * cos(a); o.vy = 40.0 * sin(a)
		for i in 40:
			s._move(0.0)
			if o.outcome != "":
				o.outcome = ""
				break
			deepest = maxf(deepest, depth(s))
	ok(deepest < 0.001, "went %.5f D inside a collider" % deepest)

func depth(s: BoardSim) -> float:
	var d := 0.0
	for c in s.def.cr.size():
		d = maxf(d, 0.5 + s.def.cr[c] - Det.seg_dist(s.ball.x, s.ball.y, s.def.ax[c], s.def.ay[c], s.def.bx[c], s.def.by[c]))
	return d

func determinism() -> void:
	var first := ""
	for i in 20:
		var h := drop({"level": 3, "seed": 9, "clock": 333}, 6.5, {90: 1, 200: -1}).state_hash()
		if first == "":
			first = h
		ok(h == first, "run %d differs" % i)

func golden() -> void:
	var got := {
		"plain": drop({"seed": 1}).state_hash(),
		"pushed": drop({"level": 1, "seed": 2, "clock": 500}, 14.0, {80: 1, 190: -1}).state_hash(),
		"bumpers": drop({"level": 3, "seed": 3}, 8.0).state_hash(),
		"changed": drop({"level": 5, "seed": 4, "bucket": 3.4, "coins": 18, "changes": {"r1c4": "big_gold", "r3c10": "pink"}}, 20.0).state_hash(),
	}
	if got != GOLDEN:
		print("      new values: ", got)
	ok(got == GOLDEN, "results changed")

func replays() -> void:
	for i in 25:
		var s := drop({"level": i % 6, "seed": i, "clock": i * 97, "coins": i}, 2.0 + i, {60: -1, 160: 1})
		# Through text and back, as if saved to disk.
		ok(SimTools.verify(JSON.parse_string(JSON.stringify(SimTools.make_replay(s), "", true, true))), "replay %d" % i)

func forks() -> void:
	var a := BoardSim.new({"level": 4, "seed": 5}); a.launch(8.0)
	for i in 100: a.step()
	a.push(1)
	var b := a.fork()
	var before := a.state_hash()
	for i in 60: b.step()
	ok(before == a.state_hash(), "a copy leaves the original alone")
	for i in 60: a.step()
	ok(a.state_hash() == b.state_hash(), "a copy takes the same path")

func path() -> void:
	for i in 12:
		var cfg := {"level": i % 6, "seed": 8 + i}
		var pts := SimTools.path(cfg, 2.0 + i * 2.0)
		var s := BoardSim.new(cfg); s.launch(2.0 + i * 2.0)
		var same := true
		var touched := false
		for k in range(1, pts.size()):
			ok(not touched, "the path stops at the first touch")
			s.step()
			same = same and pts[k] == Vector2(s.ball.x, s.ball.y)
			touched = s.events.any(func(e: Dictionary) -> bool: return e.type == "impact")
		ok(same and (touched or s.finished) and pts.size() > 10, "the dotted path is the real path")

func pushes() -> void:
	for dir: int in [-1, 1]:
		for before: float in [-7.0, 0.0, 7.0]:
			var s := BoardSim.new(); s.launch(14.0)
			s.step()
			s.ball.vx = before
			ok(s.push(dir), "first push")
			ok(not s.push(dir), "blocked for a moment after a push")
			s.step()
			ok(s.ball.vx * dir > s.T.push_speed - 0.2, "the ball goes the way it was pushed: %.1f" % s.ball.vx)
	var t := BoardSim.new({"pushes": 3}); t.launch(14.0)
	var used := 0
	for i in 200:
		used += int(t.push(1 if i % 2 else -1))
		t.ball.y = 2.0 # Hold it up.
		t.step()
	ok(used == 3 and t.pushes_left == 0, "an extra push gives three")
	ok(BoardSim.new().pushes_left == 2, "two pushes a ball")

## A ball resting against one peg, to test what the peg gives.
func touch(s: BoardSim, id: String) -> void:
	var i: int = s.def.index[id]
	s.ball.contacts.clear()
	s.ball.vx = 0.0; s.ball.vy = 5.0
	s._bounce(i, 0.0, -1.0, 0.0)

func coins() -> void:
	var s := BoardSim.new({"changes": {"r0c5": "big_gold"}}); s.launch(10.0)
	for step: Array in [["r0c1", 1], ["r0c1", 1], ["r0c3", 6], ["r0c3", 6], ["r0c5", 16], ["r0c7", 17]]:
		touch(s, step[0])
		ok(s.ball.coins == step[1], "%s: %d coins, want %d" % [step[0], s.ball.coins, step[1]])
	for i in 60: # The sum of everything shown is what the ball carries.
		var sim := BoardSim.new({"level": i % 6, "seed": i}); sim.launch(2.0 + i * 0.4)
		var sum := 0
		var seen := {}
		while not sim.finished:
			sim.step()
			for e in sim.events:
				if e.type == "score":
					sum = sum * e.times if e.times > 1 else sum + e.add
					ok(e.element_type == "bumper" or not seen.has(e.element), "a peg counts once")
					seen[e.element] = true
					ok(e.coins == sum and e.coins is int, "the count is a whole number and adds up")
		ok(sim.result().coins == sum, "drop %d ends with what it showed" % i)

func pink() -> void:
	var s := BoardSim.new({"level": 1}); s.launch(10.0)
	touch(s, "r2c5")
	ok(s.ball.coins == 0 and s.spent[s.def.index.r2c5] == 0, "a pink peg waits while the ball has no coins")
	touch(s, "r1c4")
	touch(s, "r2c5")
	touch(s, "r2c5")
	ok(s.ball.coins == 10, "x2 once: %d" % s.ball.coins)

func bumpers() -> void:
	var s := BoardSim.new({"level": 3}); s.launch(10.0)
	touch(s, "r1c6")
	ok(s.ball.vy < -12.0, "a strong bounce: %.1f" % s.ball.vy)
	touch(s, "r1c6")
	ok(s.ball.coins == 2, "+1 for every bounce")

func outcomes() -> void:
	var seen := {}
	for i in 60:
		var s := drop({"level": i % 6, "seed": i, "clock": i * 50}, 2.0 + i * 0.4)
		seen[s.result().outcome] = true
		var inside := absf(s.ball.x - s.bucket_x) < s.bucket_w * 0.5
		ok((s.result().outcome == "bucket") == (inside and s.ball.y < 18.4), "the end matches what is seen, drop %d" % i)
	ok(seen.size() == 2 and seen.has("bucket") and seen.has("fire"), "bucket or fire, nothing else: %s" % seen)

func start_coins() -> void:
	var a := drop({"seed": 12, "coins": 36})
	var b := drop({"seed": 12})
	ok(a.result().coins == b.result().coins + 36, "a doubled ball starts with its coins")

func skins() -> void:
	var a := drop({"seed": 12, "skin": "brass"})
	ok(a.state_hash() == drop({"seed": 12, "skin": "space"}).state_hash(), "all balls move the same")

func stuck() -> void:
	# Many drops; every one must end well before the time limit.
	var worst := 0.0
	var long := 0
	for i in 400:
		var s := drop({"level": i % 6, "seed": i, "clock": i * 31}, 1.6 + fmod(i * 1.37, 25.3), {40 + i % 90: 1 if i % 2 else -1})
		worst = maxf(worst, s.result().duration)
		long += int(s.result().duration > 12.0)
	ok(worst < 18.0, "longest drop %.1f s" % worst)
	ok(long < 8, "%d of 400 drops take more than 12 s" % long)
	# Held in place, the ball is freed; let go after a long time, it falls through the pegs.
	var s := BoardSim.new(); s.launch(10.0)
	var freed := false
	while s.tick < int(s.T.free_ticks):
		s.ball.x = 10.0; s.ball.y = 3.0; s.ball.vx = 0.0; s.ball.vy = 0.0
		s.step()
		freed = freed or s.events.any(func(e: Dictionary) -> bool: return e.type == "freed")
	while not s.finished:
		s.step()
	ok(freed, "a ball that does not move gets a kick")
	ok(s.tick < int(s.T.free_ticks) + 400, "and an old ball falls out")

## Straight down on the middle of every peg in the top row: no endless bouncing.
func dead_centre() -> void:
	var slowest := 0.0
	for e in BoardDef.cells(0):
		if e.y < 5.0:
			for i in 8:
				var s := BoardSim.new({"seed": i * 101}); s.launch(e.x)
				while not s.finished and absf(s.ball.x - e.x) < 1.0:
					s.step()
				slowest = maxf(slowest, s.tick / 120.0)
	ok(slowest < 4.0, "slowest to leave a peg hit dead centre: %.2f s" % slowest)

func stage() -> void:
	var st := BoardStage.new()
	var got := {"impact": 0, "score": 0, "done": []}
	st.impact.connect(func(_e: Dictionary) -> void: got.impact += 1)
	st.board_event.connect(func(e: Dictionary) -> void: got.score += int(e.type == "score"))
	st.drop_finished.connect(func(r: Dictionary) -> void: got.done.append(r))
	st.prepare({"seed": 3})
	st.set_x(9.0)
	for i in 30: st._process(1.0 / 60.0)
	ok(st.fx.path.size() > 5, "the dotted path shows")
	ok(st.launch() and not st.launch(), "launches once")
	for i in 6000:
		st._process(1.0 / 144.0 if i % 2 else 1.0 / 50.0) # Uneven frames.
	ok(got.done.size() == 1 and got.impact > 0 and got.score > 0, "signals fired: %s" % got)
	ok(SimTools.verify(SimTools.make_replay(st.sim)), "frame rate does not change the drop")
	st.prepare({"seed": 4})
	ok(st.x == 9.0, "the launcher stays where the player put it")
	st.free()

## Plays one drop through the stage at 60 frames a second.
func staged(i: int, slow: bool) -> Dictionary:
	var st := BoardStage.new()
	var seen := {"on": 0, "off": 0, "slow_s": 0.0, "is_on": false}
	st.board_event.connect(func(e: Dictionary) -> void:
		if e.type == "slowmo":
			seen["on" if e.on else "off"] += 1
			seen.is_on = e.on)
	st.slow_enabled = slow
	st.prepare({"level": i % 6, "seed": i * 37, "clock": i * 131})
	st.set_x(3.0 + i)
	st.launch()
	while st.mode == BoardStage.Mode.RUNNING:
		st._process(1.0 / 60.0)
		if seen.is_on: seen.slow_s += 1.0 / 60.0
	seen.hash = st.sim.state_hash()
	st.free()
	return seen

## Time slows above the bucket on every drop. Only the clock: the drop itself stays the same, bit for bit.
func slow_time() -> void:
	for i in 20:
		var a := staged(i, false)
		var b := staged(i, true)
		ok(a.on == 0 and a.hash == b.hash, "drop %d is the same with and without it" % i)
		ok(b.on >= 1 and b.on == b.off, "drop %d slows down before it lands, and ends its slow time" % i)
		ok(b.slow_s <= GameData.tuning().slow_max_s + 0.2, "drop %d is slow for %.2f s" % [i, b.slow_s])
