class_name Controls
extends RefCounted
## Adds the game's input actions, so nothing depends on project settings.

static func install() -> void:
	_add("left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER], -1.0, JOY_AXIS_LEFT_X)
	_add("right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER], 1.0, JOY_AXIS_LEFT_X)
	_add("up", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], -1.0, JOY_AXIS_LEFT_Y)
	_add("down", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], 1.0, JOY_AXIS_LEFT_Y)
	_add("drop", [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_A])
	_add("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_add("ui_accept", [], [JOY_BUTTON_A])
	_add("ui_cancel", [], [JOY_BUTTON_B])
	for way: String in ["left", "right", "up", "down"]:
		_add("ui_" + way, [{"left": KEY_A, "right": KEY_D, "up": KEY_W, "down": KEY_S}[way]], [])

static func _add(action: String, keys: Array, buttons: Array, way := 0.0, axis: JoyAxis = JOY_AXIS_LEFT_X) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.5)
	var events: Array[InputEvent] = []
	for k: Key in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		events.append(e)
	for b: JoyButton in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		events.append(e)
	if way != 0.0:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = way
		events.append(e)
	for e in events:
		e.device = -1
		if not InputMap.action_has_event(action, e):
			InputMap.action_add_event(action, e)
