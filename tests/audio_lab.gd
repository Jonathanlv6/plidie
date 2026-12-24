extends SceneTree
## Plays one real drop in Drop Lab, records Master, and checks which sounds fired.
## Use: tools/audio_lab.sh   (runs every scenario, then measures the recordings)
## Scenarios are "<material>_<outcome>", with "_slow" added for a slow-motion finish.

var name_ := ""
var lab: Node
var stage: BoardStage
var audio: Node
var cap: AudioEffectCapture
var frames := PackedVector2Array()
var recording := false
var events: Array[Dictionary] = []
var sounds: Array[Dictionary] = []
var impacts := 0
var impact_copies := 0
var result := {}
var fails := 0

func check(ok: bool, what: String) -> void:
	print("%s  %s: %s" % ["ok  " if ok else "FAIL", name_, what])
	fails += 0 if ok else 1

func _initialize() -> void:
	name_ = OS.get_cmdline_user_args()[0]
	Engine.max_fps = 60
	_run.call_deferred()

func drain() -> void:
	if recording:
		frames.append_array(cap.get_buffer(cap.get_frames_available()))

func at() -> float:
	return (frames.size() + cap.get_frames_available()) / AudioServer.get_mix_rate()

func wait(s: float) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end:
		await process_frame
		drain()

## Runs the drop without a stage, to know its outcome and exact final state in advance.
func rehearse(cfg: Dictionary, x: float, angle: float, speed: float, want: String, slow: bool) -> Dictionary:
	var sim := BoardSim.new(cfg)
	sim.launch(x, angle, speed, 0.0)
	var slowed := false
	while not sim.finished:
		sim.step()
		if slow and not slowed and sim.tick % 6 == 0 and SimTools.photo_finish(sim):
			slowed = true
	var r := sim.result()
	return r if r.outcome == want and slowed == slow and r.peg_hits >= 6 and not r.split else {}

func _run() -> void:
	var parts := name_.split("_")
	var slow := parts.size() > 2
	audio = root.get_node("Audio")
	seed(hash(name_))
	change_scene_to_file("res://src/lab/drop_lab.tscn")
	await process_frame
	await process_frame
	lab = current_scene
	stage = lab.stage
	check(audio._stage == stage, "audio connected itself to the board in Drop Lab")
	check(audio._game_player.playing and audio._track == "game", "game music started")
	stage.slowmo_enabled = slow
	lab.material_id = parts[0]
	lab.floor_i = 2 if parts[1] == "shattered" else 0
	var plan := {}
	var aim := []
	var tries := 0
	while plan.is_empty() and tries < 900:
		lab._new_drop()
		stage.config.clock = int(stage._clock)
		for i in 6:
			tries += 1
			aim = [randf_range(4.0, 16.0), randf_range(-35.0, 35.0), randf_range(9.0, 24.0)]
			plan = rehearse(stage.config, aim[0], aim[1], aim[2], parts[1], slow)
			if not plan.is_empty():
				break
	check(not plan.is_empty(), "found a drop with this outcome (%d tries)" % tries)
	if plan.is_empty():
		quit(1)
		return
	cap = AudioEffectCapture.new()
	cap.buffer_length = 2.0
	AudioServer.add_bus_effect(0, cap)
	stage.impact.connect(func(_e: Dictionary) -> void: impacts += 1)
	stage.board_event.connect(func(e: Dictionary) -> void:
		if e.type == "impact":
			impact_copies += 1
		events.append({"t": at(), "type": e.type, "tick": e.tick, "surface": e.get("surface", ""), "impulse": e.get("impulse", 0.0), "state": e.get("state", -1), "on": e.get("on", false)}))
	stage.drop_finished.connect(func(r: Dictionary) -> void: result = r)
	audio.sound_played.connect(func(s: String, x: float) -> void: sounds.append({"t": at(), "sound": s, "x": 0.0 if is_nan(x) else x}))
	for k: String in audio.stats:
		audio.stats[k] = 0
	recording = true
	# A little lead-in before the launch. The paused board keeps the chute where the plan needs it.
	stage.paused = true
	await wait(0.5)
	stage.paused = false
	var clock: int = stage.config.clock
	# Same frame as the plan, so the chute is exactly where the rehearsal had it.
	stage.set_aim(aim[0], aim[1], aim[2], 0.0)
	check(int(stage._clock) == clock and stage.launch(), "launched the planned drop")
	var limit := Time.get_ticks_msec() + 45000
	while result.is_empty() and Time.get_ticks_msec() < limit:
		await process_frame
		drain()
	await wait(2.5)
	recording = false

	var st: Dictionary = audio.stats
	var count := func(s: String) -> int: return sounds.filter(func(p: Dictionary) -> bool: return p.sound == s).size()
	var sent := func(t: String) -> int: return events.filter(func(p: Dictionary) -> bool: return p.type == t).size()
	check(result.get("outcome", "") == parts[1], "outcome %s" % result.get("outcome", "none"))
	check(result.get("state_hash", "") == plan.state_hash, "live drop with audio matches the plain simulation bit for bit (%s)" % plan.state_hash)
	var hits := sounds.filter(func(p: Dictionary) -> bool: return p.sound.begins_with("hit_")).size()
	check(impacts > 0 and impacts == impact_copies and hits == impacts, "%d impacts, %d impact sounds" % [impacts, hits])
	check(st.dropped == 0 and st.retrigger_blocked == 0, "no impact lost to voice limits")
	check(count.call("release") == 1, "launch sound once")
	check(count.call("hopper") == sent.call("chute") + sent.call("bypass"), "chute sound %d" % count.call("hopper"))
	check(count.call("whoosh") == sent.call("furnace") and count.call("grate") == sent.call("furnace"), "furnace sounds %d" % count.call("whoosh"))
	check(count.call("shatter") == sent.call("shatter"), "shatter sound %d" % count.call("shatter"))
	var on := events.filter(func(p: Dictionary) -> bool: return p.type == "slowmo" and p.on)
	if parts[1] != "shattered":
		check(on.size() >= 1 and count.call("heartbeat") == on.size() and not audio.is_slowmo(), "slow motion: %d on, heartbeat each time, ended" % on.size())
	else:
		check(count.call("heartbeat") == on.size() and not audio.is_slowmo(), "slow motion sounds only with slow motion")
	check(not audio._in_drop and audio._stem_target.flight == 0.0 and audio._klaxon_rate == 0.0, "drop layers and alarm switched off after the drop")
	check(audio._warned.is_empty(), "no audio errors")
	DirAccess.make_dir_recursive_absolute("res://build/audio_lab")
	var pcm := PackedByteArray()
	pcm.resize(frames.size() * 8)
	for i in frames.size():
		pcm.encode_float(i * 8, frames[i].x)
		pcm.encode_float(i * 8 + 4, frames[i].y)
	var f := FileAccess.open("res://build/audio_lab/%s.f32" % name_, FileAccess.WRITE)
	f.store_buffer(pcm)
	f = FileAccess.open("res://build/audio_lab/%s.json" % name_, FileAccess.WRITE)
	f.store_string(JSON.stringify({"rate": AudioServer.get_mix_rate(), "discarded": cap.get_discarded_frames(), "events": events, "sounds": sounds, "result": result}, " "))
	current_scene.queue_free()
	audio.queue_free()
	await wait(0.3)
	print("finished %s, %d failures" % [name_, fails])
	quit(1 if fails else 0)
