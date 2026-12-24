class_name Controls
extends RefCounted
## Adds the game's input actions, so nothing depends on project settings.


static func install() -> void:
	_add("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_add("nudge_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_LEFT_SHOULDER])
	_add("nudge_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_RIGHT_SHOULDER])
	_add("nudge_up", [KEY_W, KEY_UP], [JOY_BUTTON_Y])
	# The D-pad stays free to move between belt items during a drop.
	_add("belt_1", [KEY_1], [])
	_add("belt_2", [KEY_2], [])
	_add("belt_3", [KEY_3], [])
	_add("ui_accept", [], [JOY_BUTTON_A])
	_add("ui_cancel", [], [JOY_BUTTON_B])


static func _add(action: String, keys: Array[Key], buttons: Array[JoyButton]) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k: Key in keys:
		var e: InputEventKey = InputEventKey.new()
		e.physical_keycode = k
		if not InputMap.action_has_event(action, e):
			InputMap.action_add_event(action, e)
	for b: JoyButton in buttons:
		var e: InputEventJoypadButton = InputEventJoypadButton.new()
		e.button_index = b
		e.device = -1
		if not InputMap.action_has_event(action, e):
			InputMap.action_add_event(action, e)
