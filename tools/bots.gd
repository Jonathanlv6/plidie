extends SceneTree
## Scripted players, to measure how hard each level is. Run tools/bots.py, which adds up the results.
##
## All of them play by GameState's real rules and see only what a person sees: the
## dotted path, the ball, the bucket. None of them looks ahead with the simulation.
##   never     drops anywhere and never pushes
##   beginner  drops anywhere half of the time, or else roughly above a good peg. Pushes only in the slow time
##             above the bucket: reacts in 0.35 s, misjudges by about one ball, goes the wrong way 1 time in 10.
##             Keeps or doubles by a coin toss, and takes any prize
##   skilled   looks at the dotted path from 14 places and takes the best first peg. Reacts in 0.2 s, misjudges by
##             a third of a ball, also pushes away from the sides higher up. Doubles when keeping would leave
##             too much to do. Prefers pegs as prizes and puts them in the middle
## choice=keep or choice=double replaces the choice. goals=20,40,... bucket=0.6 travel=1.2 try other numbers.

const LEARN := {"never": [0.0, 0.0, 0.0], "beginner": [0.35, 1.0, 0.1], "skilled": [0.2, 0.35, 0.0]}

var bot := "beginner"
var choice := ""
var rng := RandomNumberGenerator.new()

func _init() -> void:
	var a := {"seed": "1", "first": "0", "runs": "10", "out": ""}
	for arg in OS.get_cmdline_user_args():
		a[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	bot = a.get("bot", bot)
	choice = a.get("choice", "")
	if a.has("goals"):
		for i in 6: GameData.levels()[i].goal = float(a.goals.split(",")[i])
	if a.has("widths"):
		for i in 6: GameData.levels()[i].bucket = float(a.widths.split(",")[i])
	if a.has("bucket"):
		GameData.rules().double_bucket = float(a.bucket)
	var f := FileAccess.open(a.out, FileAccess.WRITE)
	for i in int(a.runs):
		var id := int(a.first) + i
		rng.seed = hash([int(a.seed), id, bot])
		f.store_line(JSON.stringify(game(SeedStream.derive(int(a.seed), "bots/%d" % id))))
	f.close()
	quit()

func game(seed_value: int) -> Array:
	var g := GameState.create(seed_value)
	var levels := []
	while true:
		var row := {"drops": 0, "landed": 0, "coins": [], "seconds": 0.0, "doubled": 0, "saved": 0, "asked": 0}
		while g.phase in [GameState.AIM, GameState.CHOOSE]:
			if g.phase == GameState.CHOOSE:
				row.asked += 1
				if _wants_double(g):
					g.double_it()
				else:
					g.keep()
			else:
				var doubled := g.doubling
				g.launch()
				var sim := drop(g)
				row.drops += 1
				row.seconds += sim.tick / 120.0
				if doubled:
					row.doubled += 1
					row.saved += int(sim.ball.outcome == "bucket")
				elif sim.ball.outcome == "bucket":
					row.landed += 1
					row.coins.append(sim.ball.coins)
				g.land(sim.ball.outcome, sim.ball.coins)
		row.clear = g.phase == GameState.CLEARED
		row.bar = g.bar
		levels.append(row)
		# One try at each level. After a miss the bot moves on, with a prize like everyone.
		g.phase = GameState.CLEARED
		if g.last_level():
			return levels
		g.go_on()
		g.pick(_prize(g))
		while g.phase == GameState.PLACE:
			g.place(_spot(g))
	return levels

func _wants_double(g: GameState) -> bool:
	if choice != "":
		return choice == "double"
	if bot != "skilled":
		return rng.randf() < 0.5
	return g.hand < float(g.goal() - g.bar) / maxf(1.0, g.balls * 0.6)

func _prize(g: GameState) -> String:
	if bot == "skilled":
		for id in ["gold", "pink"]:
			if id in g.offers:
				return id
	return g.offers[rng.randi() % g.offers.size()]

func _spot(g: GameState) -> String:
	var free := g.free_pegs()
	if bot != "skilled":
		return free[rng.randi() % free.size()]
	var best := ""
	var cost := 1.0e9
	for e in BoardDef.cells(g.level):
		var c := absf(e.x - 14.25) + absf(e.y - 9.0) + rng.randf()
		if e.id in free and c < cost:
			best = e.id
			cost = c
	return best

# --- One drop ---------------------------------------------------------------

func drop(g: GameState) -> BoardSim:
	var cfg := g.drop_config()
	cfg.clock = rng.randi() % 3000
	var sim := BoardSim.new(cfg)
	sim.launch(_aim(cfg, sim.def))
	var skill: Array = LEARN[bot]
	var wait := -1.0
	var way := 0
	var error := rng.randfn(0.0, skill[1])
	var slow := false
	while not sim.finished:
		if bot != "never" and sim.pushes_left > 0 and sim.tick % 3 == 0:
			slow = SimTools.near_bucket(sim, slow)
			if way != 0:
				# Real seconds: in slow time less of the drop goes by.
				wait -= 3.0 / 120.0 / (sim.T.slow_scale if slow else 1.0)
				if wait <= 0.0:
					sim.push(way)
					way = 0
			elif sim.can_push():
				way = _judge(sim, error, slow)
				if way != 0:
					wait = skill[0]
					if rng.randf() < skill[2]:
						way = -way
		sim.step()
	return sim

func _aim(cfg: Dictionary, def: BoardDef) -> float:
	var span := BoardSim.launch_range()
	if bot == "never" or (bot == "beginner" and rng.randf() < 0.5):
		return rng.randf_range(span.x, span.y)
	var good: Array[Dictionary] = def.elements.filter(func(e: Dictionary) -> bool: return e.type in ["gold", "big_gold", "pink"])
	if bot == "beginner":
		return clampf(good[rng.randi() % good.size()].x + rng.randfn(0.0, 0.8), span.x, span.y)
	var best := 14.25
	var most := -1.0e9
	for i in 14:
		var x := lerpf(span.x + 3.0, span.y - 3.0, (i + rng.randf()) / 14.0)
		var path := SimTools.path(cfg, x, def)
		var end := path[path.size() - 1]
		var worth := -0.15 * absf(end.x - 14.25)
		for e in good:
			var far := Vector2(e.x, e.y).distance_to(end)
			var value := 10.0 if e.type == "big_gold" else 5.0 if e.type == "gold" else 3.0
			worth += value if far < 1.2 else value * 0.25 if far < 3.5 and e.y > end.y else 0.0
		if worth > most:
			most = worth
			best = x
	return best

## Which way to push now, or 0. Judges by eye: where the ball will come down if it falls freely.
func _judge(sim: BoardSim, error: float, slow: bool) -> int:
	var o := sim.ball
	var g: float = sim.T.gravity
	if not slow:
		if bot == "skilled" and o.y > 6.0 and o.vy > 0.0 and absf(o.x - 14.25) > 8.5 and sim.pushes_left >= 2:
			return 1 if o.x < 14.25 else -1
		return 0
	var t := (-o.vy + sqrt(maxf(0.0, o.vy * o.vy + 2.0 * g * (sim.def.raw.bucket_y - o.y)))) / g
	var target := sim.bucket_x + sim.bucket_vx * t
	var off := o.x + o.vx * t + error - target
	var half := sim.bucket_w * 0.5 - 0.2
	if absf(off) < half:
		return 0
	var way := -1 if off > 0.0 else 1
	if bot == "skilled":
		var after: float = off + (way * sim.T.push_speed + (minf(o.vx, 0.0) if way < 0 else maxf(o.vx, 0.0)) - o.vx) * t
		if absf(after) > absf(off): # Too late or too far: a push would make it worse.
			return 0
	return way
