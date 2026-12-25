class_name SaveStore
extends RefCounted
## Versioned save file, written to a temp file then renamed, with one backup.
## The full version of the game (tag full-version-2026-12-25) has its own save.json,
## which this version never touches.

const FILE: String = "user://simple_save.json"
const OLD_GAME: String = "user://save.json"

const VERSION: int = 1
const OK_LOADED: String = "loaded"
const EMPTY: String = "empty"
const RECOVERED: String = "recovered"
const LOST: String = "lost"
const NEWER: String = "newer"

var path: String
var last_error: String = ""
## Set when the file comes from a newer game, so it is never overwritten.
var read_only: bool = false


func _init(file_path: String = FILE) -> void:
	path = file_path


func write(data: Dictionary) -> bool:
	last_error = ""
	if read_only:
		last_error = "the save is from a newer version of the game"
		return false
	var body: String = encode(data)
	var text: String = JSON.stringify({"version": VERSION, "checksum": body.sha256_text(), "body": body})
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "cannot write the save: %s" % error_string(FileAccess.get_open_error())
		return false
	f.store_string(text)
	f.flush()
	var wrote: Error = f.get_error()
	f.close()
	if wrote != OK or FileAccess.get_file_as_string(tmp) != text:
		last_error = "the save did not write fully"
		return false
	# Only a good file may become the backup.
	if _read(path)["status"] == OK_LOADED:
		DirAccess.rename_absolute(_abs(path), _abs(path + ".bak"))
	var moved: Error = DirAccess.rename_absolute(_abs(tmp), _abs(path))
	if moved != OK:
		last_error = "cannot replace the save: %s" % error_string(moved)
		return false
	return true


## {"status": String, "data": Dictionary}. `accept` checks that the data makes sense.
func read(accept: Callable = Callable()) -> Dictionary:
	read_only = false
	var any_file: bool = false
	for candidate: String in [path, path + ".tmp", path + ".bak"]:
		var got: Dictionary = _read(candidate)
		if got["status"] == NEWER:
			read_only = true
			return got
		if got["status"] == EMPTY:
			continue
		if got["status"] == OK_LOADED and (not accept.is_valid() or accept.call(got["data"])):
			if candidate != path:
				got["status"] = RECOVERED
			return got
		if candidate != path + ".tmp":
			any_file = true
			_set_aside(candidate)
	return {"status": LOST if any_file else EMPTY, "data": {}}


func _set_aside(file: String) -> void:
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-")
	var target: String = "%s.damaged-%s" % [file, stamp]
	var n: int = 1
	while FileAccess.file_exists(target):
		n += 1
		target = "%s.damaged-%s-%d" % [file, stamp, n]
	DirAccess.rename_absolute(_abs(file), _abs(target))


func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {"status": EMPTY, "data": {}}
	var bad: Dictionary = {"status": LOST, "data": {}}
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(file)
	if bytes.is_empty() or bytes.has(0):
		return bad
	var json: JSON = JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return bad
	var outer: Dictionary = json.data
	if not outer.get("version") is float and not outer.get("version") is int:
		return bad
	if int(outer["version"]) > VERSION:
		return {"status": NEWER, "data": {}}
	if not outer.get("body") is String or String(outer["body"]).sha256_text() != outer.get("checksum"):
		return bad
	var data: Variant = decode(outer["body"])
	return {"status": OK_LOADED, "data": data} if data is Dictionary else bad


## Binary, because Godot's JSON reader can change the last digit of a fraction.
static func encode(data: Dictionary) -> String:
	return Marshalls.raw_to_base64(var_to_bytes(data))


static func decode(body: String) -> Variant:
	var bytes: PackedByteArray = Marshalls.base64_to_raw(body)
	return bytes_to_var(bytes) if bytes.size() >= 4 else null


static func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)
