extends Node
## Plays every sound and all music. Add as the autoload "Audio".
##
## It connects itself to a BoardStage when one enters the tree, using the stage's
## impact and board_event signals. See docs/AUDIO.md for the other calls.
## It only listens. It never touches the simulation, its random numbers or
## Engine.time_scale, and it keeps its own real-time clock.

## A sound was started. For captions, tests and tuning.
signal sound_played(sound: String, x: float)

const CONFIG_PATH := "res://audio/audio_config.tres"
const BUSES: Array[String] = ["Music", "Ambience", "SFX", "Chimes", "UI", "Focus"]
const PAN_STEPS := 5
const SILENT := -80.0
const STEMS: Array[String] = ["aiming", "flight", "heat"]

var config: AudioConfig
var calm_mode := false
var board_x0 := 0.0                    ## Left edge of the board, in the same units as event x.

var _rng := RandomNumberGenerator.new()
var _streams := {}
var _user_db := {}
var _muted := {}
var _duck := {}                        ## Bus -> current slow-motion duck in dB.
var _filters := {}
var _chimes: Array[AudioStreamPlayer] = []
var _bodies: Array[AudioStreamPlayer] = []
var _surfaces: Array[AudioStreamPlayer] = []
var _oneshots: Array[AudioStreamPlayer] = []
var _loops := {}
var _stems: AudioStreamSynchronized
var _game_player: AudioStreamPlayer
var _hub_player: AudioStreamPlayer
var _stem_level := {"aiming": 1.0, "flight": 0.0, "heat": 0.0}
var _stem_target := {"aiming": 1.0, "flight": 0.0, "heat": 0.0}
var _track := ""
var _track_level := {"hub": 0.0, "game": 0.0}
var _draft_level := 0.0
var _draft_target := 0.0
var _klaxon_rate := 0.0
var _klaxon_next := 0.0
var _queue: Array[Dictionary] = []
var _last_hit := {}
var _milestones_done := {}
var _slowmo_until := 0.0
var _slowmo_players: Array[AudioStreamPlayer] = []
var _now := 0.0                        ## Real milliseconds, advanced once a frame.
var _stage: Object
var _in_drop := false
var _own_track := false                ## The board started the music, not the menus.
var _fuse_state := 0
var _bank_until := 0.0
var _warned := {}

## Counters for tests and tuning.
var stats := {"body": 0, "surface": 0, "chime": 0, "chime_overflow": 0, "retrigger_blocked": 0, "dropped": 0, "peak_chimes": 0}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	config = load(CONFIG_PATH)
	_rng.randomize()
	_make_buses()
	_chimes = _pool(config.chime_voices)
	_bodies = _pool(config.body_voices)
	_surfaces = _pool(config.surface_voices)
	_oneshots = _pool(16)
	_load_all()
	_make_music()
	get_tree().node_added.connect(connect_stage)

# --- Events from the game ------------------------------------------------------

func connect_stage(stage: Object) -> void:
	if stage == null or not (stage.has_signal("impact") and stage.has_signal("board_event")):
		return
	_stage = stage
	if stage.is_connected("impact", on_impact):
		return
	stage.connect("impact", on_impact)
	stage.connect("board_event", on_board_event)
	if _track == "":
		set_track("game")
		_own_track = true
	if stage is Node:
		stage.tree_exited.connect(_on_stage_left.bind(stage), CONNECT_DEFERRED)

## The app takes the board out and puts it straight back when it redraws a screen.
## That is why this runs deferred and looks again.
func _on_stage_left(stage: Variant) -> void:
	if is_instance_valid(stage) and (stage != _stage or stage.is_inside_tree()):
		return
	_stage = null
	end_drop()
	if _own_track:
		set_track("")

## Unknown materials and surfaces fall back to brass.
func on_impact(e: Dictionary) -> void:
	if not _in_drop:          # replays send no launch event
		start_drop()
	impact(str(e.get("material", "")), str(e.get("surface", "")), str(e.get("element_type", "")), float(e.get("impulse", 0.0)),
		float(e.get("x", NAN)), int(e.get("hits", 0)), "%s:%s" % [e.get("orb", 0), e.get("element", "")])

## board_event repeats every impact, so those are skipped here. Types with no sound are ignored.
## A "chute" event plays the orb landing. The bells need the payout: call bank().
func on_board_event(e: Dictionary) -> void:
	var x := float(e.get("x", NAN))
	if e.get("type", "") in ["chute", "bypass", "furnace", "shatter", "aborted"]:
		end_slowmo()          # the outcome lands at full level
	match str(e.get("type", "")):
		"impact":
			pass
		"orb_hit":
			# Orb pairs carry speed, not impulse. Mass is close to 1, so speed in m/s stands in for it.
			impact(str(e.get("material", "")), "orb", "", float(e.get("speed", 0.0)) * 0.4, x, 0, "%s+%s" % [e.get("orb", 0), e.get("other", 0)])
		"fuse":
			set_fuse(int(e.get("state", 0)))
		"launch":
			start_drop()
			play("release", x)
		"slowmo":
			if e.get("on", false):
				start_slowmo()
			else:
				end_slowmo()
		"aborted":
			end_drop()
			play(config.game_events["aborted"], x)
		"finished":
			end_drop()
		var type:
			var s: String = config.game_events.get(type, "")
			if s.begins_with("@"):
				play_sequence(s.substr(1), x)
			elif s != "":
				play(s, x)

## Call once when a drop starts, before its impacts.
func start_drop() -> void:
	_in_drop = true
	_milestones_done.clear()
	_last_hit.clear()
	stop_loop("charge")
	set_flight(true)

## hits is how many scoring pegs this orb has struck, counting this one.
func impact(material: String, surface: String, element: String, impulse: float, x := NAN, hits := 0, key := "") -> void:
	var now := _now
	if key != "":
		if now - float(_last_hit.get(key, -100000.0)) < config.retrigger_ms:
			stats.retrigger_blocked += 1
			return
		_last_hit[key] = now
	var level := impact_db(impulse)
	var body_extra := 0.0
	if hits > 0 and element in config.chime_elements:
		if not _chime(hits, x):
			body_extra = config.chime_overflow_db
	elif element in config.hazard_elements:
		play("hazard_tritone", x)
	var strength := strength_of(impulse)
	var mat: String = config.bodies.get(material, "brass")
	# The recordings differ in loudness by strength. Cancel that so level follows impulse smoothly.
	var fix: float = config.strength_loudness["hard"] - config.strength_loudness[strength]
	if _voice(_bodies, _pick("body/%s_%s" % [mat, strength]), level + fix + config.body_db + body_extra, x, "SFX",
			1.0 + _rng.randf_range(-config.body_pitch_random, config.body_pitch_random)):
		stats.body += 1
	var surf: String = config.surfaces.get(surface, "brass_pin")
	if calm_mode and surf == "risk_peg":
		surf = "risk_peg_calm"
	if _voice(_surfaces, _pick("surface/" + surf), level + config.surface_db + body_extra, x, "SFX"):
		stats.surface += 1
	sound_played.emit("hit_" + surf, x)

func strength_of(impulse: float) -> String:
	if impulse >= config.strength_steps[1]:
		return "hard"
	return "medium" if impulse >= config.strength_steps[0] else "soft"

func impact_db(impulse: float) -> float:
	var t := clampf(log(maxf(impulse, 0.0001) / config.impulse_min) / log(config.impulse_max / config.impulse_min), 0.0, 1.0)
	return lerpf(config.quiet_db, 0.0, t)

func _chime(hits: int, x: float) -> bool:
	if config.milestones.has(hits) and not _milestones_done.has(hits):
		_milestones_done[hits] = true
		play(config.milestones[hits], x)
	var free := _free(_chimes)
	if free == null:
		stats.chime_overflow += 1
		return false
	_start(free, _streams["chime"][mini(hits, config.chime_count) - 1], 0.0, x, "Chimes", 1.0)
	stats.chime += 1
	stats.peak_chimes = maxi(stats.peak_chimes, _chimes.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size())
	return true

# --- Named sounds ------------------------------------------------------------------

func play(sound: String, x := NAN, extra_db := 0.0) -> AudioStreamPlayer:
	if calm_mode:
		sound = config.calm.get(sound, sound)
	if sound in config.after_bank and _now < _bank_until:
		_queue.append({"at": _bank_until, "sound": sound, "x": x})      # let the bells finish first
		return null
	if not config.sounds.has(sound):
		_warn_once("Audio: no sound named '%s'" % sound)
		return null
	var s: Dictionary = config.sounds[sound]
	var p := _free(_oneshots)
	if p == null:
		p = _oldest(_oneshots)
	sound_played.emit(sound, x)
	_start(p, _pick(sound), float(s.get("db", 0.0)) + extra_db, x, s.get("bus", "SFX"), 1.0)
	return p

func play_sequence(sequence: String, x := NAN, tier := 1) -> void:
	var now := _now
	for step: Array in config.sequences[sequence]:
		_queue.append({"at": now + float(step[0]) * 1000.0, "sound": String(step[1]).format({"tier": tier}), "x": x})
	_run_queue(now)

func payout_tier(payout: float) -> int:
	var tier := 1
	for step in config.payout_tiers:
		if payout >= step:
			tier += 1
	return tier

## The whole cash-in: clunk, clack, bells, split-flap, stamp, and coins if it is big.
func bank(payout: float, x := NAN) -> void:
	end_slowmo()
	var tier := payout_tier(payout)
	_bank_until = _now + 1000.0
	play_sequence("bank", x, tier)
	if tier >= config.coin_rattle_tier:
		_queue.append({"at": _now + 320.0, "sound": "coins", "x": x})

func start_loop(sound: String, level_db := 0.0) -> void:
	var p: AudioStreamPlayer = _loops[sound]
	p.volume_db = float(config.sounds[sound].get("db", 0.0)) + level_db
	if not p.playing:
		p.play()

func stop_loop(sound: String) -> void:
	_loops[sound].stop()

## 0 to 1. The ratchet runs faster as the spring tightens.
func set_charge(amount: float) -> void:
	if amount <= 0.0:
		stop_loop("charge")
		return
	start_loop("charge", lerpf(-8.0, 0.0, amount))
	_loops["charge"].pitch_scale = lerpf(0.8, 1.35, amount)

# --- Music and furnace ---------------------------------------------------------------

## "hub", "game" or "" for none.
func set_track(track: String) -> void:
	_own_track = false
	if track == _track:
		return
	_track = track
	if track == "game" and _track_level.game <= 0.0:
		_game_player.play()
	if track == "hub" and _track_level.hub <= 0.0:
		_hub_player.play()
	if track == "game":
		start_loop("furnace_idle")
	else:
		stop_loop("furnace_idle")
		set_fuse(0)

func set_flight(on: bool) -> void:
	_stem_target.flight = 1.0 if on else 0.0

func set_heat(amount: float) -> void:
	_stem_target.heat = clampf(amount, 0.0, 1.0)

func set_fuse(state: int) -> void:
	var f: Dictionary = config.fuse_levels.get(state, config.fuse_levels[0])
	set_heat(f.heat)
	_draft_target = f.draft
	if f.klaxon > 0.0 and _klaxon_rate <= 0.0:
		_klaxon_next = _now
	_klaxon_rate = f.klaxon
	if f.has("enter") and state > _fuse_state:      # an added fuse can step it back
		play(f.enter)
	_fuse_state = state

## Call when the last orb is done.
func end_drop() -> void:
	_in_drop = false
	stop_loop("charge")
	set_flight(false)
	set_fuse(0)
	end_slowmo()

# --- Slow motion -----------------------------------------------------------------------

func start_slowmo() -> void:
	if _slowmo_until > 0:
		return
	_slowmo_until = _now + config.slowmo_max_s * 1000.0
	for s in config.slowmo_sounds:
		_slowmo_players.append(play(s))

func end_slowmo() -> void:
	if _slowmo_until == 0.0:
		return
	_slowmo_until = 0.0
	for p in _slowmo_players:
		if p and p.bus == &"Focus":
			p.stop()
	_slowmo_players.clear()

func is_slowmo() -> bool:
	return _slowmo_until > 0

# --- Settings ----------------------------------------------------------------------------

## bus is Master, Music, SFX, Chimes, Ambience or UI. volume is 0 to 1.
## SFX also sets the chimes. To set those apart, set Chimes afterwards.
func set_volume(bus: String, volume: float) -> void:
	_user_db[bus] = linear_to_db(maxf(volume, 0.0001))
	_muted[bus] = volume <= 0.001
	if bus == "SFX":
		for b in ["Focus", "Chimes"]:
			_user_db[b] = _user_db["SFX"]
			_muted[b] = _muted["SFX"]
	_apply_buses()

func _exit_tree() -> void:
	for p in find_children("*", "AudioStreamPlayer", false, false):
		p.stop()
		p.stream = null
	# Lets the mixer let go, or Godot reports leaks when quitting. With a sound device it
	# mixes about every 11 ms. Without one, as in tests, only every 91 ms.
	OS.delay_msec(200 if AudioServer.get_driver_name() == "Dummy" else 60)

# --- Internals -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	# Real seconds, so slow motion never stretches a fade. Built from delta, so Movie Maker stays in step too.
	var real := delta / Engine.time_scale if Engine.time_scale > 0.0 else 1.0 / maxf(Engine.get_frames_per_second(), 30.0)
	_now += real * 1000.0
	var now := _now
	var dt := minf(real, 0.1)
	# Starting a new drop in the middle of one sends no "finished" event.
	if _in_drop and is_instance_valid(_stage) and _stage is BoardStage and _stage.mode in [BoardStage.Mode.EMPTY, BoardStage.Mode.AIMING]:
		end_drop()
	if _slowmo_until > 0 and now >= _slowmo_until:
		end_slowmo()
	_run_queue(now)
	var held: bool = is_instance_valid(_stage) and _stage.get("paused") == true
	if _klaxon_rate > 0.0 and now >= _klaxon_next and not held:
		play("klaxon")
		_klaxon_next = now + 1000.0 / _klaxon_rate
	_fade_slowmo(dt)
	for i in STEMS.size():
		var s := STEMS[i]
		_stem_level[s] = move_toward(_stem_level[s], _stem_target[s], dt / config.stem_fade)
		_stems.set_sync_stream_volume(i, _fade_db(_stem_level[s]) + float(config.stem_db.get(s, 0.0)))
	for t: String in _track_level:
		var was: float = _track_level[t]
		_track_level[t] = move_toward(was, 1.0 if t == _track else 0.0, dt / config.track_fade)
		var p := _hub_player if t == "hub" else _game_player
		p.volume_db = _fade_db(_track_level[t])
		if was > 0.0 and _track_level[t] == 0.0:
			p.stop()
	_draft_level = move_toward(_draft_level, 0.0 if held else _draft_target, dt / (0.3 if held else 2.5))
	if _draft_level > 0.0:
		start_loop("furnace_draft", _fade_db(_draft_level))
		_loops["furnace_draft"].pitch_scale = lerpf(0.85, 1.25, _draft_level)
	elif _loops["furnace_draft"].playing:
		stop_loop("furnace_draft")

func _run_queue(now: float) -> void:
	var due := _queue.filter(func(q: Dictionary) -> bool: return q.at <= now)
	if due.is_empty():
		return
	_queue = _queue.filter(func(q: Dictionary) -> bool: return q.at > now)
	for q: Dictionary in due:
		play(q.sound, q.x)

func _fade_slowmo(dt: float) -> void:
	var on := is_slowmo()
	for bus: String in config.slowmo_duck_db:
		var full: float = config.slowmo_duck_db[bus]
		_duck[bus] = move_toward(_duck.get(bus, 0.0), full if on else 0.0, absf(full) * dt / config.slowmo_fade)
	for bus: String in _filters:
		var f: AudioEffectLowPassFilter = _filters[bus]
		var k := clampf(dt / config.slowmo_fade, 0.0, 1.0)
		f.cutoff_hz = exp(lerpf(log(f.cutoff_hz), log(config.slowmo_lowpass_hz if on else 20000.0), k))
		var idx := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_effect_enabled(idx, 0, on or f.cutoff_hz < 19000.0)
	_apply_buses()

func _apply_buses() -> void:
	for bus: String in BUSES + ["Master"]:
		var i := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_volume_db(i, float(config.bus_db.get(bus, 0.0)) + float(_user_db.get(bus, 0.0)) + float(_duck.get(bus, 0.0)))
		AudioServer.set_bus_mute(i, _muted.get(bus, false))

func _make_buses() -> void:
	for b in BUSES:
		_add_bus(b, "Master")
	for b in ["Music", "Ambience"]:
		var f := AudioEffectLowPassFilter.new()
		f.cutoff_hz = 20000.0
		f.db = AudioEffectFilter.FILTER_12DB
		var i := AudioServer.get_bus_index(b)
		AudioServer.add_bus_effect(i, f, 0)
		AudioServer.set_bus_effect_enabled(i, 0, false)
		_filters[b] = f
	for b in ["SFX", "Chimes"]:
		for k in PAN_STEPS:
			var p := AudioEffectPanner.new()
			p.pan = (k * 2.0 / (PAN_STEPS - 1) - 1.0) * config.pan_width
			_add_bus("%sPan%d" % [b, k], b)
			AudioServer.add_bus_effect(AudioServer.get_bus_index("%sPan%d" % [b, k]), p)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = config.limiter_ceiling_db
	AudioServer.add_bus_effect(0, lim)
	_apply_buses()

func _add_bus(bus: String, send: String) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, send)

func _pan_bus(bus: String, x: float) -> String:
	if is_nan(x) or bus not in ["SFX", "Chimes"]:
		return bus
	var u := clampf((x - board_x0) / config.board_width, 0.0, 1.0)
	return "%sPan%d" % [bus, roundi(u * (PAN_STEPS - 1))]

func _pool(n: int) -> Array[AudioStreamPlayer]:
	var out: Array[AudioStreamPlayer] = []
	for i in n:
		var p := AudioStreamPlayer.new()
		add_child(p)
		out.append(p)
	return out

func _free(pool: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	for p in pool:
		if not p.playing:
			return p
	return null

func _oldest(pool: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	var best := pool[0]
	for p in pool:
		if int(p.get_meta("t", 0)) < int(best.get_meta("t", 0)):
			best = p
	return best

## A full pool gives up its quietest voice, or drops the new hit if that is quieter still.
func _voice(pool: Array[AudioStreamPlayer], s: AudioStream, level: float, x: float, bus: String, pitch := 1.0) -> bool:
	var p := _free(pool)
	if p == null:
		p = pool[0]
		for q in pool:
			if q.volume_db < p.volume_db:
				p = q
		if p.volume_db >= level:
			stats.dropped += 1
			return false
	_start(p, s, level, x, bus, pitch)
	return true

func _start(p: AudioStreamPlayer, s: AudioStream, level: float, x: float, bus: String, pitch: float) -> void:
	p.stop()
	p.stream = s
	p.volume_db = level
	p.pitch_scale = pitch
	p.bus = _pan_bus(bus, x)
	p.set_meta("t", Time.get_ticks_usec())
	p.play()

func _pick(id: String) -> AudioStream:
	var a: Array = _streams.get(id, [])
	if a.is_empty():
		_warn_once("Audio: nothing loaded for '%s'" % id)
		return null
	return a[_rng.randi() % a.size()]

func _warn_once(text: String) -> void:
	if not _warned.has(text):
		_warned[text] = true
		push_error(text)

func _load(path: String) -> AudioStream:
	var s: AudioStream = load("res://audio/" + path)
	if s == null:
		_warn_once("Audio: missing file " + path)
	return s

func _variants(base: String, n: int) -> Array:
	return range(1, n + 1).map(func(i: int) -> AudioStream: return _load("%s_%d.wav" % [base, i]))

func _load_all() -> void:
	for m: String in config.bodies.values():
		for s in ["soft", "medium", "hard"]:
			_streams["body/%s_%s" % [m, s]] = _variants("impacts/body/%s_%s" % [m, s], 5)
	for s: String in config.surfaces.values():
		_streams["surface/" + s] = _variants("impacts/surface/" + s, 5)
	_streams["surface/risk_peg_calm"] = _variants("calm/risk_peg_calm", 5)
	_streams["chime"] = range(1, config.chime_count + 1).map(func(i: int) -> AudioStream: return _load("chimes/chime_%02d.wav" % i))
	for id: String in config.sounds:
		var d: Dictionary = config.sounds[id]
		_streams[id] = _variants(d.file, d.n) if d.has("n") else [_load(d.file + ".wav")]
		if d.get("loop", false):
			var w: AudioStreamWAV = _streams[id][0].duplicate()
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = roundi(w.get_length() * w.mix_rate)
			var p := AudioStreamPlayer.new()
			p.stream = w
			p.bus = d.get("bus", "SFX")
			add_child(p)
			_loops[id] = p

func _make_music() -> void:
	_stems = AudioStreamSynchronized.new()
	_stems.stream_count = STEMS.size()
	for i in STEMS.size():
		var s: AudioStreamOggVorbis = _load("music/stem_%s.ogg" % STEMS[i])
		s.loop = true
		_stems.set_sync_stream(i, s)
		_stems.set_sync_stream_volume(i, SILENT)
	var hub: AudioStreamOggVorbis = _load("music/hub_loop.ogg")
	hub.loop = true
	_game_player = _music_player(_stems)
	_hub_player = _music_player(hub)

func _music_player(s: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = "Music"
	p.volume_db = SILENT
	add_child(p)
	return p

func _fade_db(level: float) -> float:
	return SILENT if level <= 0.0 else maxf(linear_to_db(sin(level * PI * 0.5)), SILENT)
