class_name DropSpec
extends RefCounted
## Everything a board needs to run one drop. Plain data.

var drop_id: int = 0
var orb: Dictionary = {}
var floor_index: int = 0
var seed: int = 0
var fuse_s: float = 0.0
var chute_width: float = 0.0
var nudges: int = 0
## Socket id to peg id. "" is an empty socket.
var sockets: Dictionary = {}
## Peg id to its numbers, with relic changes already applied.
var pegs: Dictionary = {}
var preview_bounces: int = 1
var absorb_shatters: int = 0
## Added to the multiplier of every risk peg.
var risk_bonus: float = 0.0
## More than usual hangs on this drop: it carries value, or it is the last one.
var high_stakes: bool = false
var base_yield: float = 0.0
var start_mult: float = 1.0
## Aim, power, spin and so on, as the board supplied them at launch.
var launch: Dictionary = {}
## Changes to the board's own floor numbers, such as an easier chute for practice.
var floor_changes: Dictionary = {}
