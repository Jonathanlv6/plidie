class_name Sfx
extends RefCounted
## The one place that talks to the audio manager. Does nothing when it is absent.


static func _audio() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Audio") if tree != null else null


static func available() -> bool:
	return _audio() != null


static func _tell(method: String, args: Array) -> void:
	var a: Node = _audio()
	if a != null and a.is_node_ready() and a.has_method(method):
		a.callv(method, args)


static func play(sound: String) -> void:
	_tell("play", [sound])


static func bank(credits: int) -> void:
	_tell("bank", [float(credits)])


static func track(name: String) -> void:
	_tell("set_track", [name])


## The launcher's power, 0 to 1. 0 is silent.
static func charge(amount: float) -> void:
	_tell("set_charge", [amount])


static func calm(on: bool) -> void:
	var a: Node = _audio()
	if a != null:
		a.set("calm_mode", on)


## kind is master, music or effects.
static func volume(kind: String, amount: float) -> void:
	if available():
		for bus: String in {"master": ["Master"], "music": ["Music"], "effects": ["SFX", "Ambience", "UI"]}[kind]:
			_tell("set_volume", [bus, amount])
	elif kind == "master":
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(amount, 0.0001)))
		AudioServer.set_bus_mute(0, amount <= 0.0)
