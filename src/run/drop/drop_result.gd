class_name DropResult
extends RefCounted
## What a board reports when a drop ends. The only thing the rules read from it.

const CHUTE: String = "chute"
const BYPASS: String = "bypass"
const SHATTERED: String = "shattered"
const INCINERATED: String = "incinerated"
const ABORTED: String = "aborted"
const OUTCOMES: Array[String] = [CHUTE, BYPASS, SHATTERED, INCINERATED, ABORTED]

var drop_id: int = 0
var orb_id: String = ""
var outcome: String = CHUTE
var flat_ac: float = 0.0
var add_mult: float = 0.0
var comp_mult: float = 1.0
var chute_mult: float = 1.0
var duration: float = 0.0
var peg_hits: int = 0
var risk_pegs_survived: int = 0
## Negative when not measured.
var miss_distance_mm: float = -1.0
var cause: String = ""
## True when the orb broke into pieces. The orb is then gone, and each entry in
## `pieces` pays its own numbers times its share.
var split: bool = false
var pieces: Array[DropResult] = []
var share: float = 1.0


## Empty when usable, else the reason it is not.
func problem(cfg: RulesConfig) -> String:
	if not OUTCOMES.has(outcome):
		return "unknown outcome '%s'" % outcome
	for n: float in [flat_ac, add_mult, comp_mult, chute_mult, share]:
		if not is_finite(n) or n < 0.0:
			return "bad number in result"
	if peg_hits < 0 or risk_pegs_survived < 0:
		return "bad count in result"
	if split == pieces.is_empty():
		return "a split needs pieces, and only a split has them"
	if pieces.size() > cfg.whole("split", "max_pieces"):
		return "too many pieces"
	var total: float = 0.0
	for p: DropResult in pieces:
		if p.split:
			return "a piece cannot hold pieces"
		var bad: String = p.problem(cfg)
		if not bad.is_empty():
			return bad
		total += p.share
	if total > cfg.num("split", "max_total_share") + 0.000001:
		return "the pieces add up to too much"
	return ""
