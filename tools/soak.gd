extends SceneTree
## Drops many orbs and prints what happened.
## tools/gd.sh tools/soak.gd 1080 [floor 0-2] [material]   (run materials side by side to save time)
## "chute" is random aim with no nudges. "bot" steers toward the chute with its
## two nudges when low on the board, which is roughly a careful new player.

func bot(s: BoardSim) -> void:
	var o := s.orbs[0]
	if o.outcome != "" or o.y < 18.5 or o.y > 23.0 or o.vy < 0.0:
		return
	# Time to reach the mouth under gravity, then compare the two positions.
	var t := (-o.vy + sqrt(o.vy * o.vy + 80.0 * (s.def.raw.chute.y - o.y))) / 40.0
	var gap := BoardSim.chute_x_at(s.def.raw, s.floor_cfg, s.clock0 + s.tick + t * 120.0) - (o.x + o.vx * t)
	var push: float = minf(s.T.nudge_side / o.mass / 0.4, s.T.nudge_max_dv) * t
	var half := s.chute_w * 0.5 - 0.3
	if absf(gap) > half and absf(absf(gap) - push) < half:
		s.nudge(BoardSim.Nudge.RIGHT if gap > 0.0 else BoardSim.Nudge.LEFT)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 1000
	var floor_i := int(args[1]) if args.size() > 1 else 0
	print("board problems: ", BoardLinter.check(BoardDef.build("brass_assay_frame")))
	var t0 := Time.get_ticks_msec()
	var ticks := 0
	var per: int = n / (18 if args.size() < 3 else 6)
	var sum := {"none": [0, 0, 0, 0], "bot ": [0, 0, 0, 0]} # drops, chute, flushes, never ended
	for mat in (["brass", "steel", "glass"] if args.size() < 3 else [args[2]]):
		for run in [[0.0, false], [0.5, false], [1.0, false], [0.0, true], [0.5, true], [1.0, true]]:
			var wear: float = run[0]
			var rng := Pcg32.new(77, 9)
			var c := {}
			var hits := 0; var dur := 0.0; var worst := 0.0; var ev := {}; var mult := 0.0; var split := 0
			for i in per:
				var s := BoardSim.new({"seed": i, "clock": rng.next_u32() % 100000, "floor": GameData.floors()[floor_i],
					"orb": {"material": mat, "float": wear, "pattern_seed": i % 1000}})
				s.launch(2.0 + 16.0 * rng.next_float(), -70.0 + 140.0 * rng.next_float(), 5.0 + 31.25 * rng.next_float(), -36.0 + 72.0 * rng.next_float())
				while not s.finished:
					if run[1]:
						bot(s)
					s.step()
					for e in s.events:
						if e.type in ["stall_puff", "stall_flush", "overload_vent", "chucker", "tulip_catch", "shatter", "crack"]:
							ev[e.type] = ev.get(e.type, 0) + 1
				ticks += s.tick
				var r := s.result()
				c[r.outcome] = c.get(r.outcome, 0) + 1
				hits += r.peg_hits; dur += r.duration; worst = maxf(worst, r.duration); mult += (1.0 + r.add_mult) * r.comp_mult
				split += int(r.split)
			var m := float(per)
			var tot: Array = sum["bot " if run[1] else "none"]
			tot[0] += per; tot[1] += c.get("chute", 0); tot[2] += ev.get("stall_flush", 0); tot[3] += c.get("aborted", 0)
			print("%s %s %.1f  chute %.0f%%  %s  hits %.1f  mult x%.2f  %.1fs avg %.1fs max  split %d  %s" % ["bot " if run[1] else "none", mat, wear, 100.0 * c.get("chute", 0) / m, c, hits / m, mult / m, dur / m, worst, split, ev])
	for k: String in sum:
		print("TOTAL %s %d drops, %.1f%% reached the chute, %d stall flushes, %d stuck" % [k, sum[k][0], 100.0 * sum[k][1] / sum[k][0], sum[k][2], sum[k][3]])
	var ms := Time.get_ticks_msec() - t0
	print("%d ticks in %d ms = %.1f us a tick" % [ticks, ms, 1000.0 * ms / ticks])
	quit()
