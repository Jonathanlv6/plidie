extends SceneTree
## Drops many orbs and prints what happened.
## godot --headless --path . --script tools/soak.gd -- 2000 [floor 0-2]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 1000
	var floor_i := int(args[1]) if args.size() > 1 else 0
	print("board problems: ", BoardLinter.check(BoardDef.build("brass_assay_frame")))
	var t0 := Time.get_ticks_msec()
	var ticks := 0
	for mat in ["brass", "steel", "glass"]:
		for wear in [0.0, 0.5, 1.0]:
			var rng := Pcg32.new(77, 9)
			var c := {}
			var hits := 0; var dur := 0.0; var worst := 0.0; var ev := {}; var mult := 0.0; var split := 0
			for i in n / 9:
				var s := BoardSim.new({"seed": i, "clock": rng.next_u32() % 100000, "floor": GameData.floors()[floor_i],
					"orb": {"material": mat, "float": wear, "pattern_seed": i % 1000}})
				s.launch(2.0 + 16.0 * rng.next_float(), -70.0 + 140.0 * rng.next_float(), 5.0 + 31.25 * rng.next_float(), -36.0 + 72.0 * rng.next_float())
				while not s.finished:
					s.step()
					for e in s.events:
						if e.type in ["stall_puff", "stall_flush", "overload_vent", "chucker", "tulip_catch", "shatter", "crack"]:
							ev[e.type] = ev.get(e.type, 0) + 1
				ticks += s.tick
				var r := s.result()
				c[r.outcome] = c.get(r.outcome, 0) + 1
				hits += r.peg_hits; dur += r.duration; worst = maxf(worst, r.duration); mult += (1.0 + r.add_mult) * r.comp_mult
				split += int(r.split)
			var m := float(n / 9)
			print("%s %.1f  chute %.0f%%  %s  hits %.1f  mult x%.2f  %.1fs avg %.1fs max  split %d  %s" % [mat, wear, 100.0 * c.get("chute", 0) / m, c, hits / m, mult / m, dur / m, worst, split, ev])
	var ms := Time.get_ticks_msec() - t0
	print("%d ticks in %d ms = %.1f us a tick" % [ticks, ms, 1000.0 * ms / ticks])
	quit()
