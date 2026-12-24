class_name GameSettings
extends RefCounted
## Player preferences, kept apart from the save so a damaged one costs nothing.

var path: String
var master: float = 0.8
var music: float = 0.8
var effects: float = 1.0
var calm_sounds: bool = false
var fullscreen: bool = false
var screen_shake: bool = true
var reduced_motion: bool = false


func _init(file_path: String = "user://settings.cfg") -> void:
	path = file_path


func load_file() -> void:
	var f: ConfigFile = ConfigFile.new()
	if f.load(path) != OK:
		return
	for k: String in ["master", "music", "effects"]:
		set(k, clampf(float(f.get_value("settings", k, get(k))), 0.0, 1.0))
	calm_sounds = f.get_value("settings", "calm_sounds", calm_sounds) == true
	fullscreen = f.get_value("settings", "fullscreen", fullscreen) == true
	screen_shake = f.get_value("settings", "screen_shake", screen_shake) == true
	reduced_motion = f.get_value("settings", "reduced_motion", reduced_motion) == true


func save_file() -> void:
	var f: ConfigFile = ConfigFile.new()
	for k: String in ["master", "music", "effects", "calm_sounds", "fullscreen", "screen_shake", "reduced_motion"]:
		f.set_value("settings", k, get(k))
	f.save(path)


func apply_sound() -> void:
	for k: String in ["master", "music", "effects"]:
		Sfx.volume(k, get(k))
	Sfx.calm(calm_sounds)


func apply_window() -> void:
	var want: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) != fullscreen:
		DisplayServer.window_set_mode(want)
