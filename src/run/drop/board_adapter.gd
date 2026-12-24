class_name BoardAdapter
extends Control
## The one seam between the rules and whatever simulates a drop.

## The player let go. The app commits the drop, saves, then calls start_drop.
signal launch_requested(launch: Dictionary)
## {"pieces": Array, "fuse_left_s": float, "nudges_left": int}. See RunState.live_yield.
signal live_changed(live: Dictionary)
signal drop_finished(result: DropResult)

const ALL_CAPABILITIES: Array[String] = [
	"peg_swap", "peg_add", "peg_remove", "risk_bonus", "fuse_extend", "preview_bounces", "nudge_refill", "tether", "absorb_shatter",
]


## Effects this board really implements. The workshop only offers these.
func capabilities() -> Array[String]:
	return []


## Sockets the workshop may change, with the peg each starts with. Empty means
## the defaults in rules.json.
func sockets() -> Dictionary:
	return {}


## Show the board for the coming drop, before launch.
func prepare(_spec: DropSpec) -> void:
	pass


## The launch button was pressed. Answer with launch_requested.
func request_launch() -> void:
	launch_requested.emit({})


func start_drop(_spec: DropSpec) -> void:
	push_error("start_drop is not implemented")


func use_consumable(_id: String, _numbers: Dictionary) -> void:
	pass


func nudge(_direction: Vector2) -> void:
	pass


func set_paused(_paused: bool) -> void:
	pass


## Leave the current drop without a result.
func cancel_drop() -> void:
	pass


func set_comfort(_screen_shake: bool, _reduced_motion: bool) -> void:
	pass
