extends "res://tests/ui_playthrough.gd"
## The full menu playthrough, but listening to the real audio manager instead of the stand-in.
## Godot --headless --path . --script tests/audio_menus.gd

var played := {}
var tracks := {}
var reached := false

func _finalize() -> void:
	if not reached:
		push_error("the audio checks never ran")

func _initialize() -> void:
	var audio := root.get_node("Audio")
	audio.sound_played.connect(func(s: String, _x: float) -> void: played[s] = played.get(s, 0) + 1)
	process_frame.connect(func() -> void: tracks[audio._track] = true)
	super()

func _check_heard() -> void:
	# The playthrough is faster than the bells, so the last sounds may still be waiting their turn.
	for q: Dictionary in root.get_node("Audio")._queue:
		played[q.sound] = played.get(q.sound, 0) + 1
	for want: String in ["ui_move", "ui_confirm", "ui_back", "ui_buy", "floor_cleared", "run_won", "run_lost"]:
		_ok(played.has(want), "sound '%s' was never played" % want)
	_ok(played.get("run_won", 0) == 1 and played.get("run_lost", 0) == 1, "results play once")
	var bells := 0
	for tier in [1, 2, 3, 4]:
		bells += int(played.get("kaching_%d" % tier, 0))
	_ok(bells == 4, "4 payouts, heard %d" % bells)
	_ok(tracks.has("hub") and tracks.has("game"), "hub and game music")
	_ok(root.get_node("Audio")._warned.is_empty(), "audio errors: %s" % [root.get_node("Audio")._warned])
	_ok(played.size() > 6, "the real manager was used")
	print("audio in the menus: ", played)
	reached = true
