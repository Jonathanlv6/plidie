class_name GameSettings
extends RefCounted
## Player preferences, kept apart from the save so a damaged one costs nothing.

const FILE := "user://simple_settings.cfg"
## The full version's settings. Only read, and only before this version has its own.
const OLD_FILE := "user://settings.cfg"

const LEVELS: Array[String] = ["master", "music", "effects"]
const SWITCHES: Array[String] = ["calm_sounds", "fullscreen", "screen_shake"]

var path: String
var master := 0.8
var music := 0.8
var effects := 1.0
var calm_sounds := false
var fullscreen := false
var screen_shake := true

func _init(file_path: String = FILE) -> void:
	path = file_path

func load_file(old_path: String = OLD_FILE) -> void:
	var f := ConfigFile.new()
	if f.load(path) != OK and f.load(old_path) != OK:
		return
	for k in LEVELS:
		var v: Variant = f.get_value("settings", k, get(k))
		if v is float or v is int:
			set(k, clampf(float(v), 0.0, 1.0))
	for k in SWITCHES:
		set(k, f.get_value("settings", k, get(k)) == true)

func save_file() -> void:
	var f := ConfigFile.new()
	for k in LEVELS + SWITCHES:
		f.set_value("settings", k, get(k))
	f.save(path)

func apply_sound() -> void:
	for k in LEVELS:
		Sfx.volume(k, get(k))
	Sfx.calm(calm_sounds)

func apply_window() -> void:
	if (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
