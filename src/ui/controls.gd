class_name Controls
extends RefCounted
## Adds the game's input actions, so nothing depends on project settings.


## What to press, for the device in use: [mouse and keyboard, gamepad].
const KEYS: Dictionary = {
	"move": ["A D", "LB RB"], "aim": ["drag or Q E", "right stick"], "power": ["W S", "LT RT"], "spin": ["Z C", "X Y"],
	"launch": ["Space", "A"], "nudge_left": ["A", "LB"], "nudge_right": ["D", "RB"], "nudge_up": ["W", "Y"],
	"belt": ["1 to 3", "D-pad, then A"], "pause": ["Esc", "Start"],
}


static func keys(what: String, pad: bool) -> String:
	return KEYS[what][1 if pad else 0]


static func install() -> void:
	_add("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_add("nudge_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_LEFT_SHOULDER])
	_add("nudge_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_RIGHT_SHOULDER])
	_add("nudge_up", [KEY_W, KEY_UP], [JOY_BUTTON_Y])
	# The D-pad stays free to move between belt items during a drop.
	_add("belt_1", [KEY_1], [])
	_add("belt_2", [KEY_2], [])
	_add("belt_3", [KEY_3], [])
	# Aiming. The arrow keys, the D-pad and the left stick stay with the menus.
	_add("aim_x_down", [KEY_A], [JOY_BUTTON_LEFT_SHOULDER])
	_add("aim_x_up", [KEY_D], [JOY_BUTTON_RIGHT_SHOULDER])
	_add("aim_angle_down", [KEY_Q], [])
	_add("aim_angle_up", [KEY_E], [])
	_add("aim_speed_down", [KEY_S], [])
	_add("aim_speed_up", [KEY_W], [])
	_add("aim_spin_down", [KEY_Z], [JOY_BUTTON_X])
	_add("aim_spin_up", [KEY_C], [JOY_BUTTON_Y])
	_add("launch", [KEY_SPACE], [])
	_axis("aim_angle_down", JOY_AXIS_RIGHT_X, -1.0)
	_axis("aim_angle_up", JOY_AXIS_RIGHT_X, 1.0)
	_axis("aim_speed_down", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_axis("aim_speed_up", JOY_AXIS_TRIGGER_RIGHT, 1.0)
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


static func _axis(action: String, axis: JoyAxis, way: float) -> void:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = way
	e.device = -1
	if not InputMap.action_has_event(action, e):
		InputMap.action_add_event(action, e)
