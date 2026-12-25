extends SceneTree
## Headless audio check: tools/audio_test.sh
## Captures the real Master output, so levels here include buses, pans and the limiter.

## Stands in for BoardStage: same signals, same event keys.
class Stage extends Node2D:
	signal impact(event: Dictionary)
	signal board_event(event: Dictionary)

const EVENT_TYPES := ["launch", "impact", "push", "freed", "score", "finished", "slowmo"]
## The end of a drop is an event named after it.
const ENDS := ["bucket", "fire"]

var audio: Node
var stage := Stage.new()
var cap: AudioEffectCapture
var fails := 0
var done := false

func _initialize() -> void:
	audio = root.get_node_or_null("Audio")
	if audio == null:
		audio = load("res://audio/audio_manager.gd").new()
		audio.name = "Audio"
		root.add_child(audio)
	_run.call_deferred()

func _finalize() -> void:
	if not done:
		push_error("audio test was cut short. Run tools/audio_test.sh")

func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout

func record(s: float) -> Dictionary:
	cap.clear_buffer()
	var frames := PackedVector2Array()
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end:
		await process_frame
		frames.append_array(cap.get_buffer(cap.get_frames_available()))
	var peak := 0.0
	var l := 0.0
	var r := 0.0
	for f in frames:
		peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
		l += f.x * f.x
		r += f.y * f.y
	var n := maxf(frames.size(), 1)
	return {"n": frames.size(), "peak_db": linear_to_db(maxf(peak, 1e-6)), "rms_db": 10.0 * log((l + r) / n + 1e-12) / log(10.0), "l": l, "r": r}

func hit(el: int, type: String, impulse: float, x: float, hits: int, mat := "brass") -> Dictionary:
	return {"element": "e%d" % el, "element_type": type, "surface": type, "material": mat, "x": x, "y": 5.0, "impulse": impulse, "hits": hits, "tick": 0}

func playing(pool: Array) -> int:
	return pool.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size()

func _run() -> void:
	await process_frame
	cap = AudioEffectCapture.new()
	cap.buffer_length = 1.0
	AudioServer.add_bus_effect(0, cap)
	check(AudioServer.get_bus_effect(0, AudioServer.get_bus_effect_count(0) - 2) is AudioEffectHardLimiter, "limiter on Master")
	for b in ["Music", "SFX", "Chimes", "Ambience", "UI", "Focus"]:
		check(AudioServer.get_bus_index(b) > 0, "bus " + b)
	check(audio._warned.is_empty(), "every configured file loads")

	audio.connect_stage(null)
	var other := Node.new()
	audio.connect_stage(other)
	other.free()
	root.add_child(stage)
	audio.connect_stage(stage)
	check(stage.impact.get_connections().size() == 1 and stage.board_event.get_connections().size() == 1, "connects itself to a stage, once, and ignores other nodes")
	var picks := [0.5, 5.0, 15.0].map(func(j: float) -> String: return audio.strength_of(j))
	check(picks == ["soft", "medium", "hard"], "impulse 0.5, 5 and 15 pick %s" % [picks])
	var dbs := [0.5, 5.0, 15.0].map(func(j: float) -> float: return snappedf(audio.impact_db(j), 0.1))
	check(dbs[0] < -15.0 and dbs[1] > -8.0 and dbs[1] < -3.0 and dbs[2] == 0.0, "impulse 0.5, 5 and 15 play at %s dB" % [dbs])
	var used := {}
	for sf in ["peg", "gold", "pink", "bumper", "wood", "rim"]:
		var id: String = audio.config.surfaces.get(sf, "")
		if audio._streams.get("surface/" + id, []).size() == 5:
			used[id] = true
	check(used.size() == 6, "all six board surfaces have their own sound")

	var prev := -INF
	var rising := true
	for j in [0.1, 0.5, 1.0, 2.4, 2.6, 5.0, 6.9, 7.1, 14.0, 40.0]:
		var d: float = audio.impact_db(j)
		rising = rising and d >= prev and d <= 0.0
		prev = d
	check(rising, "level rises with impulse and never passes 0 dB")

	stage.impact.emit(hit(1, "peg", 8.0, 0.5, 1))
	var a := await record(0.4)
	check(a.n > 5000, "output is really being mixed (%d frames)" % a.n)
	check(a.l > a.r * 2.0, "a hit on the left sounds on the left")
	stage.impact.emit(hit(2, "peg", 8.0, 28.0, 2))
	a = await record(0.4)
	check(a.r > a.l * 2.0, "a hit on the right sounds on the right")

	var before: int = audio.stats.body
	stage.impact.emit(hit(3, "peg", 5.0, 9.0, 3))
	stage.impact.emit(hit(3, "peg", 5.0, 9.0, 3))
	check(audio.stats.body == before + 1 and audio.stats.retrigger_blocked == 1, "same peg cannot retrigger at once")
	await wait(2.1)

	var chimes_ok := true
	for h in [1, 13, 14, 15, 40]:
		stage.impact.emit(hit(100 + h, "peg", 5.0, 9.0, h))
		var want: AudioStream = audio._streams["chime"][mini(h, 14) - 1]
		chimes_ok = chimes_ok and audio._chimes.any(func(p: AudioStreamPlayer) -> bool: return p.playing and p.stream == want and p.pitch_scale == 1.0)
	check(chimes_ok, "chimes climb, hold D6 from hit 14, and are never repitched")
	await wait(2.1)

	# 60 hits at once, over running music.
	check(audio._track == "game", "game music starts with the board")
	audio.set_flight(true)
	audio.set_heat(1.0)
	await wait(1.0)
	audio.stats.peak_chimes = 0
	var chime0: int = audio.stats.chime
	var over0: int = audio.stats.chime_overflow
	var mats := ["brass", "steel", "glass"]
	var burst: Array = []
	for i in 60:
		burst.append(hit(200 + i, ["peg", "pink", "bumper"][i % 3], 2.0 + i % 11, i / 3.0, 5 + i % 12, mats[i % 3]))
	var t0 := Time.get_ticks_usec()
	for e: Dictionary in burst:
		stage.impact.emit(e)
	var us := Time.get_ticks_usec() - t0
	check(playing(audio._chimes) <= 10 and audio.stats.chime - chime0 == 10 and audio.stats.chime_overflow - over0 == 30, "60 hits at once: 10 chimes sound, 30 fall back to quiet bodies")
	check(playing(audio._bodies) <= 14 and playing(audio._surfaces) <= 14, "60 hits at once: body and surface voices stay in their limits")
	a = await record(0.8)
	check(a.peak_db <= -1.9, "60 hits at once: Master peak %.2f dBFS, under the limiter" % a.peak_db)
	check(us < 8000, "60 hits at once handled in %.2f ms of game time" % (us / 1000.0))

	# Repeated bursts, far more than one ball can make.
	for k in 20:
		var more: Array = []
		for i in 60:
			more.append(hit(1000 + k * 60 + i, "peg", 1.0 + (i * 7 + k) % 13, (i * 3) % 20, 1 + k, mats[i % 3]))
		for e: Dictionary in more:
			stage.impact.emit(e)
		await wait(0.05)
	check(audio.stats.peak_chimes <= 10, "1,200 more hits in a second: never more than %d chimes" % audio.stats.peak_chimes)

	var lens := {}
	for i in 3:
		lens[audio._stems.get_sync_stream(i).get_length()] = true
	check(lens.size() == 1, "music layers report the same length in Godot")
	audio.set_heat(0.0)
	audio.set_flight(false)
	await wait(1.0)
	check(audio._stem_level.flight == 0.0 and audio._stem_level.heat == 0.0 and audio._stem_level.aiming == 1.0, "layers fade out on time")
	audio.set_flight(true)
	Engine.time_scale = 0.22
	await wait(0.8)
	check(audio._stem_level.flight == 1.0, "fades run in real time while the game is slowed")
	await wait(1.0)

	var normal := await record(0.6)
	var began := Time.get_ticks_msec()
	stage.board_event.emit({"type": "slowmo", "on": true, "tick": 1})
	await wait(0.35)
	check(audio._filters.Music.cutoff_hz < 700.0 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) < -15.0, "slow motion: 650 Hz low-pass and duck are on")
	check(audio._oneshots.any(func(p: AudioStreamPlayer) -> bool: return p.playing and p.bus == &"Focus"), "slow motion: heartbeat and breath are playing")
	while audio.is_slowmo():
		await process_frame
	var took := Time.get_ticks_msec() - began
	check(took <= audio.config.slowmo_max_s * 1000.0 + 50.0, "slow motion ends by itself after %d ms, with nobody ending it" % took)
	await wait(0.5)
	check(audio._filters.Music.cutoff_hz > 15000.0 and absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) + 3.0) < 0.1, "music returns to full level and bandwidth")
	check(Engine.time_scale == 0.22, "audio leaves the time scale alone")
	Engine.time_scale = 1.0

	audio.bank(20.0, 10.0)
	check(audio.payout_tier(5) == 1 and audio.payout_tier(10) == 2 and audio.payout_tier(20) == 3 and audio.payout_tier(99) == 4, "payout tiers")
	check(audio._queue.size() == 2, "the bells and the coins are queued")
	await wait(1.2)
	check(audio._queue.is_empty(), "bank sequence finishes on time")

	stage.board_event.emit({"type": "slowmo", "on": true, "tick": 1})
	stage.board_event.emit({"type": "slowmo", "on": false, "tick": 2})
	check(not audio.is_slowmo(), "the board can end slow motion early")
	var known := {}
	for f in ["res://src/sim/board_sim.gd", "res://src/board/board_stage.gd"]:
		var re := RegEx.create_from_string("[{]\"type\": \"([a-z_]+)\"")
		for m in re.search_all(FileAccess.get_file_as_string(f)):
			known[m.get_string(1)] = true
	check(known.size() == EVENT_TYPES.size() and EVENT_TYPES.all(func(t: String) -> bool: return known.has(t)), "the board sends the %d event types the audio was written for" % EVENT_TYPES.size())
	# Every event that should make a sound makes the right one.
	for t: String in audio.config.game_events:
		var heard: Array[String] = []
		var listen := func(sound: String, _x: float) -> void: heard.append(sound)
		audio.sound_played.connect(listen)
		stage.board_event.emit({"type": t, "x": 5.0, "y": 5.0})
		audio.sound_played.disconnect(listen)
		check(t in EVENT_TYPES + ENDS and heard == [audio.config.game_events[t]], "%s plays %s" % [t, heard])
	# Every sound the game asks for by name exists, and every sound listed is used.
	var asked := {}
	for f in ["app", "board_view", "hud", "party", "screen", "ui_kit", "screens/title_screen", "screens/balls_screen", "screens/play_screen"]:
		for line in FileAccess.get_file_as_string("res://src/ui/%s.gd" % f).split("\n"):
			for m in RegEx.create_from_string("\"([a-z_]+)\"").search_all(line):
				if "Sfx.play" in line or (m.get_string(1).begins_with("ui_") and not InputMap.has_action(m.get_string(1))):
					asked[m.get_string(1)] = true
	for name: String in asked:
		check(audio.config.sounds.has(name), "the menus' sound %s exists" % name)
	# The app removes and re-adds the board while a drop is running.
	stage.board_event.emit({"type": "launch", "x": 9.0, "y": 1.0})
	root.remove_child(stage)
	root.add_child(stage)
	await wait(0.1)
	check(audio._stage == stage and audio._in_drop and audio._track == "game", "moving the board to a new screen does not cut the drop or the music")
	stage.board_event.emit({"type": "finished"})
	audio.bank(20.0)
	audio.play("floor_cleared")
	check(audio._queue.any(func(q: Dictionary) -> bool: return q.sound == "floor_cleared"), "a result sound waits for the bank bells")
	await wait(1.2)
	audio.set_volume("SFX", 0.5)
	check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Chimes")) + 7.02) < 0.1, "the effects volume also turns down the chimes")
	audio.set_volume("SFX", 1.0)
	audio.calm_mode = true
	audio.play("whoosh")
	check(audio._oneshots.any(func(p: AudioStreamPlayer) -> bool: return p.playing and p.stream in audio._streams["air_puff"]), "calm option swaps the fire")
	audio.calm_mode = false

	var n1: int = audio.stats.body
	var both := hit(8000, "peg", 5.0, 3.0, 0)
	both.type = "impact"
	audio.config.retrigger_ms = -1
	stage.impact.emit(both)
	stage.board_event.emit(both)
	audio.config.retrigger_ms = 45
	check(audio.stats.body == n1 + 1, "an impact sent on both signals plays once")
	var n0: int = audio.stats.body
	var odd := hit(9000, "peg", 5.0, 3.0, 0)
	odd.merge({"material": "cheese", "surface": "moss", "element_type": "mystery"}, true)
	stage.impact.emit(odd)
	stage.impact.emit({})
	stage.board_event.emit({"type": "brand_new", "x": 2.0})
	stage.board_event.emit({})
	check(audio.stats.body == n0 + 2 and audio._warned.is_empty(), "unknown materials, surfaces and events fall back quietly")
	audio.set_volume("Music", 0.0)
	audio.set_track("")
	await wait(2.2)
	check(not audio._game_player.playing, "music stops after its fade")
	check(audio._warned.is_empty(), "no audio errors in the whole run")
	done = true
	print("%d failures" % fails)
	quit(1 if fails else 0)
