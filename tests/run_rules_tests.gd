extends SceneTree
## Runs every test_* method in tests/rules/test_*.gd.
## tools/gd.sh tests/run_rules_tests.gd [name-filter ...]


func _initialize() -> void:
	var passed: int = 0
	var failed: Array[String] = []
	var filters: PackedStringArray = OS.get_cmdline_user_args()
	var files: PackedStringArray = DirAccess.get_files_at("res://tests/rules")
	files.sort()
	for file: String in files:
		if not file.begins_with("test_") or not file.ends_with(".gd"):
			continue
		var script: GDScript = load("res://tests/rules/" + file)
		if script == null or not script.can_instantiate():
			failed.append(file + " (does not load)")
			continue
		for m: Dictionary in script.get_script_method_list():
			var full: String = "%s:%s" % [file.get_basename(), m["name"]]
			if not String(m["name"]).begins_with("test_") or not _wanted(full, filters):
				continue
			var suite: TestSuite = script.new()
			suite.tree = self
			await suite.call(m["name"])
			if suite.checks == 0:
				suite.failures.append("made no checks")
			if suite.failures.is_empty():
				passed += 1
				print("PASS ", full, " (", suite.checks, " checks)")
			else:
				failed.append(full)
				print("FAIL ", full)
				for f: String in suite.failures.slice(0, 5):
					print("     ", f)
	TestSuite.remove_files("test-%d-" % OS.get_process_id())
	print("\n%d passed, %d failed" % [passed, failed.size()])
	for f: String in failed:
		print("  failed: ", f)
	quit(0 if failed.is_empty() and passed > 0 else 1)


func _wanted(full: String, filters: PackedStringArray) -> bool:
	if filters.is_empty():
		return true
	for f: String in filters:
		if full.contains(f):
			return true
	return false
