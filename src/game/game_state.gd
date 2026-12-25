class_name GameState
extends RefCounted
## One game: six levels, the prizes won on the way, and what may happen next.
## Knows nothing about nodes or files. Nothing the player owns is ever taken away.

const AIM := "aim"          ## A ball is in the launcher.
const DROP := "drop"        ## It is falling.
const CHOOSE := "choose"    ## It landed: keep the coins, or double them?
const CLEARED := "cleared"  ## The bar is full.
const PRIZE := "prize"      ## Pick one of three.
const PLACE := "place"      ## Put the new pegs on the next level's board.
const OUT := "out"          ## Out of balls.
const WON := "won"          ## All six levels done.

var phase := AIM
var seed_value := 1
var level := 0              ## From 0.
var bar := 0                ## Coins kept on this level.
var balls := 0              ## Balls left, with the one in play.
var drops := 0              ## Drops so far in this game. Each has its own seed.
var hand := 0               ## Coins that landed and wait for the choice.
var doubling := false       ## The ball in play is a free one with doubled coins.
var pegs := {}              ## The player's own pegs on this level: peg id -> type.
var wider := 0              ## How many times "big bucket" was picked.
var extra_pushes := 0
var offers: Array[String] = []
var place_type := ""
var place_left := 0

static func create(new_seed: int) -> GameState:
	var g := GameState.new()
	g.seed_value = new_seed
	g._start_level()
	return g

func goal() -> int:
	return int(GameData.levels()[level].goal)

func last_level() -> bool:
	return level == GameData.levels().size() - 1

func pushes() -> int:
	return int(GameData.rules().pushes) + extra_pushes

func bucket() -> float:
	return (GameData.levels()[level].bucket + wider * GameData.rules().prizes.bucket.wider) * (GameData.rules().double_bucket if doubling else 1.0)

func can_double() -> bool:
	return level + 1 >= int(GameData.rules().double_from_level) and hand > 0

## Balls that still wait: the pictures at the top of the screen.
func balls_waiting() -> int:
	return balls - (1 if phase in [AIM, DROP] and not doubling else 0)

## What the board needs for the coming drop.
func drop_config() -> Dictionary:
	return {"level": level, "changes": pegs.duplicate(), "bucket": bucket(), "pushes": pushes(),
		"coins": hand * 2 if doubling else 0, "seed": SeedStream.derive(seed_value, "drop/%d" % drops)}

# --- What the player does. Each returns false when it is not possible now. ---

func launch() -> bool:
	if phase != AIM:
		return false
	phase = DROP
	return true

## The ball reached the bucket or the fire with this many coins.
func land(outcome: String, coins: int) -> bool:
	if phase != DROP:
		return false
	drops += 1
	if not doubling:
		balls -= 1
	doubling = false
	hand = 0
	if outcome != "bucket":
		_next_ball()
		return true
	hand = coins
	if bar + hand >= goal() or not can_double():
		_keep()
	else:
		phase = CHOOSE
	return true

func keep() -> bool:
	if phase != CHOOSE:
		return false
	_keep()
	return true

func double_it() -> bool:
	if phase != CHOOSE:
		return false
	doubling = true
	phase = AIM
	return true

func _keep() -> void:
	bar += hand
	hand = 0
	if bar >= goal():
		phase = CLEARED
	else:
		_next_ball()

func _next_ball() -> void:
	phase = AIM if balls > 0 else OUT

## The same level again, with every prize kept.
func retry() -> bool:
	if phase != OUT:
		return false
	_start_level()
	return true

## From the celebration to the prizes, or to the end.
func go_on() -> bool:
	if phase != CLEARED:
		return false
	if last_level():
		phase = WON
		return true
	offers.clear()
	for id: String in GameData.rules().prizes:
		offers.append(id)
	offers.remove_at(Pcg32.new(SeedStream.derive(seed_value, "prize/%d" % level)).next_u32() % offers.size())
	phase = PRIZE
	return true

func pick(id: String) -> bool:
	if phase != PRIZE or id not in offers:
		return false
	var prize: Dictionary = GameData.rules().prizes[id]
	offers.clear()
	level += 1
	_carry_pegs()
	if id == "bucket":
		wider += 1
	elif id == "push":
		extra_pushes += 1
	_start_level()
	if prize.has("place"):
		place_type = prize.place
		place_left = mini(int(prize.count), free_pegs().size())
		phase = PLACE if place_left > 0 else AIM
	return true

## Plain pegs that may be turned into better ones.
func free_pegs() -> Array[String]:
	var out: Array[String] = []
	for e in BoardDef.cells(level):
		if e.type == "peg" and not pegs.has(e.id):
			out.append(e.id)
	return out

func place(id: String) -> bool:
	if phase != PLACE or id not in free_pegs():
		return false
	pegs[id] = place_type
	place_left -= 1
	if place_left <= 0:
		phase = AIM
	return true

func _start_level() -> void:
	bar = 0
	hand = 0
	balls = int(GameData.rules().balls)
	doubling = false
	phase = AIM

## The player's pegs come along to the next level: to the same place if there is a
## plain peg, or else to the nearest one.
func _carry_pegs() -> void:
	var old := pegs
	pegs = {}
	var before := {}
	for e in BoardDef.cells(level - 1):
		before[e.id] = e
	for id: String in old:
		var best := ""
		var near := 1.0e9
		for e in BoardDef.cells(level):
			var d := Det.dist(e.x, e.y, before[id].x, before[id].y)
			if e.type == "peg" and not pegs.has(e.id) and d < near:
				best = e.id
				near = d
		if best != "":
			pegs[best] = old[id]

# --- Saving ---

const _WHOLE: Array[String] = ["level", "bar", "balls", "drops", "hand", "wider", "extra_pushes", "place_left"]

## A ball in the air is saved as still waiting, so closing the game costs nothing.
func to_dict() -> Dictionary:
	var d := {"phase": AIM if phase == DROP else phase, "seed": seed_value, "doubling": doubling, "pegs": pegs.duplicate(),
		"offers": offers.duplicate(), "place_type": place_type}
	for k in _WHOLE:
		d[k] = get(k)
	return d

## Null if the data makes no sense, also after the levels have been changed.
static func from_dict(d: Dictionary) -> GameState:
	var g := GameState.new()
	if d.get("phase") not in [AIM, CHOOSE, CLEARED, PRIZE, PLACE, OUT, WON] or not d.get("seed") is int or not d.get("pegs") is Dictionary or not d.get("offers") is Array:
		return null
	g.phase = d.phase
	g.seed_value = d.seed
	for k in _WHOLE:
		if not d.get(k) is int or d[k] < 0:
			return null
		g.set(k, d[k])
	if g.level >= GameData.levels().size() or g.balls > int(GameData.rules().balls):
		return null
	g.doubling = d.get("doubling") == true
	for id: Variant in d.pegs:
		if d.pegs[id] not in ["big_gold", "pink"] or id not in g.free_pegs():
			return null
		g.pegs[id] = d.pegs[id]
	for id: Variant in d.offers:
		if not GameData.rules().prizes.has(id):
			return null
		g.offers.append(id)
	g.place_type = str(d.get("place_type", ""))
	if (g.phase == PRIZE and g.offers.is_empty()) or (g.phase == PLACE and (g.place_type not in ["big_gold", "pink"] or g.place_left <= 0)) or (g.phase in [AIM, CHOOSE] and g.balls == 0 and not g.doubling and g.hand == 0):
		return null
	return g
