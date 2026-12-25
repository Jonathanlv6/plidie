extends SceneTree
## Tests of the game's rules, saving, tips and balls. tools/gd.sh tests/run_rules_tests.gd

const DIR := "res://build/test-rules"

var fails := 0
var checks := 0

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL  ", what)

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for t: Callable in [a_drop, bar_fills, out_of_balls, no_double_early, keeping, doubling, last_ball, prizes, placing, pegs_come_along,
			six_levels, seeds, saved_every_step, bad_games, saves, damaged_saves, old_game, settings, balls_open, tips, words]:
		for f in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + f))
		var before := fails
		t.call()
		print("%s  %s" % ["ok  " if fails == before else "BAD ", t.get_method()])
	print("%d checks, %d failed" % [checks, fails])
	quit(1 if fails else 0)

func at_level(level: int) -> GameState:
	var g := GameState.create(7)
	g.level = level
	g._start_level()
	return g

func drop(g: GameState, coins: int, outcome := "bucket") -> void:
	ok(g.launch(), "a ball can drop")
	ok(not g.launch(), "one at a time")
	ok(g.land(outcome, coins), "it lands")

## Through the save format and back.
func copy(g: GameState) -> GameState:
	return GameState.from_dict(SaveStore.decode(SaveStore.encode(g.to_dict())))

# --- The rules -----------------------------------------------------------------

func a_drop() -> void:
	var g := GameState.create(7)
	ok(g.phase == GameState.AIM and g.level == 0 and g.balls == 6 and g.balls_waiting() == 5 and g.goal() == int(GameData.levels()[0].goal), "a new game")
	ok(not g.keep() and not g.double_it() and not g.retry() and not g.go_on() and not g.pick("gold") and not g.place("r0c1") and not g.land("bucket", 5), "nothing else is possible now")
	drop(g, 7)
	ok(g.bar == 7 and g.balls == 5 and g.phase == GameState.AIM, "coins from the bucket go into the bar")
	drop(g, 9, "fire")
	ok(g.bar == 7 and g.balls == 4 and g.phase == GameState.AIM, "the fire takes only that ball's coins")
	var c := g.drop_config()
	ok(c.pushes == 2 and c.coins == 0 and c.level == 0, "two pushes, and coins start at 0")

func bar_fills() -> void:
	for level in 6:
		var g := at_level(level)
		drop(g, g.goal())
		ok(g.phase == GameState.CLEARED and g.balls == 5, "level %d ends at once when the bar is full" % (level + 1))

func out_of_balls() -> void:
	var g := at_level(1)
	g.wider = 1
	g.pegs = {"r0c1": "pink"}
	for i in 6:
		drop(g, 1)
	ok(g.phase == GameState.OUT and g.bar == 6, "out of balls with 6 coins")
	ok(g.retry() and g.phase == GameState.AIM and g.balls == 6 and g.bar == 0, "Try again starts the level over")
	ok(g.level == 1 and g.wider == 1 and g.pegs == {"r0c1": "pink"}, "with every prize kept")

func no_double_early() -> void:
	for level in 2:
		var g := at_level(level)
		drop(g, 5)
		ok(g.phase == GameState.AIM and g.bar == 5, "level %d keeps by itself" % (level + 1))
	var g := at_level(2)
	drop(g, 0)
	ok(g.phase == GameState.AIM, "no question about 0 coins")

func keeping() -> void:
	var g := at_level(2)
	drop(g, 18)
	ok(g.phase == GameState.CHOOSE and g.bar == 0 and g.hand == 18, "the choice")
	ok(not g.launch(), "no drop before choosing")
	ok(g.keep() and g.bar == 18 and g.phase == GameState.AIM and g.balls == 5, "kept")

func doubling() -> void:
	var g := at_level(2)
	drop(g, 5)
	g.keep()
	drop(g, 18)
	var normal := g.bucket()
	ok(g.double_it() and g.phase == GameState.AIM and g.balls == 4 and g.balls_waiting() == 4, "doubling uses no ball")
	var c := g.drop_config()
	ok(c.coins == 36 and c.bucket < normal, "36 coins and a smaller bucket")
	drop(g, 40, "fire")
	ok(g.bar == 5 and g.balls == 4 and g.hand == 0 and not g.doubling and g.phase == GameState.AIM, "a miss costs those coins only")
	ok(g.drop_config().coins == 0 and is_equal_approx(g.bucket(), normal), "the next ball is a normal one")
	drop(g, 10)
	g.double_it()
	drop(g, 22)
	ok(g.phase == GameState.CHOOSE and g.hand == 22 and g.balls == 3, "it may be doubled again")
	g.double_it()
	drop(g, 46)
	ok(g.phase == GameState.CLEARED, "a doubled ball can fill the bar")

func last_ball() -> void:
	var g := at_level(3)
	for i in 5:
		drop(g, 0, "fire")
	drop(g, 20)
	ok(g.phase == GameState.CHOOSE and g.balls == 0, "the last ball may be doubled too")
	var again := copy(g)
	again.double_it()
	ok(copy(again) != null, "and saved while it waits")
	drop(again, 45, "fire")
	ok(again.phase == GameState.OUT, "a miss there is the end of the try")
	g.keep()
	ok(g.phase == GameState.OUT and g.bar == 20, "keeping too, if it is not enough")

func prizes() -> void:
	var seen := {}
	for i in 40:
		var g := GameState.create(i)
		drop(g, 99)
		ok(g.go_on() and g.phase == GameState.PRIZE and g.offers.size() == 3, "three prizes")
		for id in g.offers:
			ok(g.offers.count(id) == 1, "all different")
			seen[id] = true
		ok(copy(g).offers == g.offers, "the same three after opening the game again")
	ok(seen.size() == 4, "every prize turns up")
	var g := GameState.create(1)
	drop(g, 99)
	g.go_on()
	g.offers = ["bucket", "push", "gold"]
	ok(not g.pick("pink"), "only what is offered")
	ok(g.pick("bucket") and g.phase == GameState.AIM and g.level == 1 and g.balls == 6 and g.bar == 0, "on to level 2")
	ok(is_equal_approx(g.bucket(), GameData.levels()[1].bucket + GameData.rules().prizes.bucket.wider), "with a bigger bucket")
	drop(g, 99)
	g.go_on()
	g.offers = ["push"]
	g.pick("push")
	ok(g.drop_config().pushes == 3 and g.bucket() > GameData.levels()[2].bucket, "one more push, and the bucket stays big")

func placing() -> void:
	var g := GameState.create(1)
	drop(g, 99)
	g.go_on()
	g.offers = ["gold"]
	g.pick("gold")
	ok(g.phase == GameState.PLACE and g.place_left == 3 and g.level == 1, "the pegs go on the next level's board")
	ok(not g.place("r0c7") and not g.place("nowhere"), "only plain pegs can be picked")
	for e in BoardDef.cells(3):
		if e.type == "bumper":
			ok(e.id not in at_level(3).free_pegs(), "never a bumper")
	var free := g.free_pegs()
	ok(g.place(free[0]) and not g.place(free[0]), "each peg once")
	g = copy(g)
	ok(g.place_left == 2 and g.pegs.size() == 1, "saved half way")
	g.place(free[1])
	g.place(free[2])
	ok(g.phase == GameState.AIM and g.pegs.values() == ["big_gold", "big_gold", "big_gold"], "then the level starts")
	var def := BoardDef.build(1, g.drop_config().changes)
	ok(def.elements[def.index[free[0]]].coins == 10.0, "they give 10 coins on the board")

func pegs_come_along() -> void:
	for start in 5:
		var g := at_level(start)
		var free := g.free_pegs()
		for i in mini(free.size(), 3 * start):
			g.pegs[free[i * 7 % free.size()]] = "big_gold" if i % 2 else "pink"
		var had := g.pegs.values()
		drop(g, 999)
		g.go_on()
		g.offers = ["push"]
		g.pick("push")
		had.sort()
		var have := g.pegs.values()
		have.sort()
		ok(have == had, "all %d pegs come along to level %d" % [had.size(), start + 2])
		ok(copy(g) != null, "on plain pegs only")

func six_levels() -> void:
	var g := GameState.create(3)
	for level in 6:
		ok(g.level == level, "level %d" % (level + 1))
		drop(g, 999)
		ok(g.go_on(), "go on")
		if level < 5:
			g.offers = ["gold"]
			g.pick("gold")
			while g.phase == GameState.PLACE:
				g.place(g.free_pegs()[0])
	ok(g.phase == GameState.WON and g.pegs.size() == 15, "won, with 15 gold pegs")

func seeds() -> void:
	var a := GameState.create(5)
	var b := GameState.create(5)
	var seen := {}
	for i in 5:
		ok(a.drop_config() == b.drop_config(), "the same game gives the same drops")
		seen[a.drop_config().seed] = true
		drop(a, 1)
		drop(b, 1)
	ok(seen.size() == 5, "every drop differs")

# --- Saving ----------------------------------------------------------------------

func saved_every_step() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 30:
		var g := GameState.create(i)
		for step in 60:
			var c := copy(g)
			if g.phase == GameState.DROP:
				ok(c != null and c.phase == GameState.AIM and c.balls == g.balls and c.bar == g.bar and c.drop_config() == g.drop_config(), "closing during a drop gives the ball back")
			else:
				ok(c != null and c.to_dict() == g.to_dict(), "saved and loaded in %s" % g.phase)
			match g.phase:
				GameState.AIM: g.launch()
				GameState.DROP: g.land("bucket" if rng.randf() < 0.6 else "fire", rng.randi() % 30)
				GameState.CHOOSE: g.keep() if rng.randf() < 0.5 else g.double_it()
				GameState.CLEARED: g.go_on()
				GameState.PRIZE: g.pick(g.offers[rng.randi() % 3])
				GameState.PLACE: g.place(g.free_pegs()[0])
				GameState.OUT: g.retry()

func bad_games() -> void:
	var good := at_level(2).to_dict()
	ok(GameState.from_dict(good) != null, "a good one loads")
	for change: Array in [["phase", "decision"], ["phase", 3], ["level", 6], ["level", -1], ["level", "2"], ["balls", 99], ["balls", 0], ["pegs", {"r9c9": "pink"}],
			["pegs", {"r1c10": "big_gold"}], ["pegs", {"r0c1": "bumper"}], ["pegs", 4], ["seed", "x"], ["offers", ["orb"]], ["offers", null], ["phase", "place"], ["phase", "prize"]]:
		var d := good.duplicate(true)
		d[change[0]] = change[1]
		ok(GameState.from_dict(d) == null, "refused: %s" % [change])
	ok(GameState.from_dict({}) == null and GameState.from_dict({"state": "decision", "hopper": []}) == null, "and a run of the old game")

func session(old := "") -> Session:
	var s := Session.new(SaveStore.new(DIR + "/save.json"))
	s.open(old)
	return s

func saves() -> void:
	var s := session()
	ok(s.game == null and s.skin == "brass" and s.load_status == SaveStore.EMPTY, "a first start")
	s.new_game(11)
	s.game.launch()
	s.game.land("bucket", 6)
	s.best_level = 2
	s.skin = "glass"
	s.mark_seen("move")
	s.mark_seen("move")
	s.save()
	var t := session()
	ok(t.game.bar == 6 and t.game.seed_value == 11 and t.skin == "glass" and t.seen == ["move"] and t.best_level == 2, "all of it comes back")
	var d := t.to_dict()
	d.game.pegs = {"gone": "pink"}
	d.skin = "space"
	t.store.write(d)
	var u := session()
	ok(u.game == null and u.best_level == 2 and u.skin == "brass", "a game that no longer fits is dropped, and the rest stays")

func put(file: String, text: String) -> void:
	var f := FileAccess.open(DIR + "/" + file, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func damaged_saves() -> void:
	for junk in ["", "{", "[]", "{\"version\": 1}", "{\"version\": 1, \"checksum\": \"x\", \"body\": \"y\"}"]:
		var s := session()
		s.games_won = 2
		s.save()
		s.save()
		put("save.json", junk)
		s = session()
		ok(s.load_status == SaveStore.RECOVERED and s.games_won == 2, "the backup steps in after '%s'" % junk)
	put("save.json", "x")
	put("save.json.bak", "x")
	ok(session().load_status == SaveStore.LOST, "both broken: a new save, without a crash")
	put("save.json", "{\"version\": 99}")
	var n := session()
	ok(n.load_status == SaveStore.NEWER and not n.save(), "a newer save is left alone")
	ok(FileAccess.get_file_as_string(DIR + "/save.json") == "{\"version\": 99}", "exactly as it was")

func old_game() -> void:
	ok(SaveStore.FILE != SaveStore.OLD_GAME and GameSettings.FILE != GameSettings.OLD_FILE, "this version has its own files")
	for text in ["", "broken", JSON.stringify({"version": 1, "checksum": "a", "body": "b"})]:
		for f in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/" + f))
		put("old.json", text)
		var s := session(DIR + "/old.json")
		ok(s.after_old_game and s.game == null, "the player is told once")
		s.new_game(1)
		ok(not session(DIR + "/old.json").after_old_game, "and not again")
		ok(FileAccess.get_file_as_string(DIR + "/old.json") == text, "the old save is not touched")
	# Nothing in the game's code may name the old save except to look whether it is there.
	var uses := 0
	for file in ["src/ui/app.gd", "src/game/session.gd", "src/game/save_store.gd", "src/ui/game_settings.gd"]:
		uses += FileAccess.get_file_as_string("res://" + file).count("OLD_GAME")
	ok(uses == 2, "the old save is named once, and handed on once")

func settings() -> void:
	put("old.cfg", "[settings]\nmaster=0.3\nmusic=\"loud\"\ncalm_sounds=true\nreduced_motion=true\n")
	var s := GameSettings.new(DIR + "/new.cfg")
	s.load_file(DIR + "/old.cfg")
	ok(is_equal_approx(s.master, 0.3) and is_equal_approx(s.music, 0.8) and s.calm_sounds, "the volume comes from the old game")
	s.master = 0.6
	s.save_file()
	var t := GameSettings.new(DIR + "/new.cfg")
	t.load_file(DIR + "/old.cfg")
	ok(is_equal_approx(t.master, 0.6), "until this one has its own")
	ok(FileAccess.get_file_as_string(DIR + "/old.cfg").contains("0.3"), "the old file is not touched")

# --- Balls and words ------------------------------------------------------------------

func balls_open() -> void:
	ok(Skins.open_ids(0, 0) == ["brass"], "one ball at first")
	var before := 1
	for level in range(1, 6):
		ok(Skins.open_ids(level, 0).size() == before + 1, "finishing level %d opens one" % level)
		before += 1
	ok(Skins.open_ids(6, 3).size() == Skins.all().size(), "all of them after three games")
	var s := session()
	s.new_game(1)
	s.game.launch()
	s.game.land("bucket", 999)
	ok(s.level_done() == ["steel"] and s.level_done().is_empty(), "each opens once")
	s.game.level = 5
	s.level_done()
	ok(s.games_won == 1 and "crystal" in s.open_skins(), "winning a game opens another")
	for k: Dictionary in Skins.all():
		ok(k.material in BallFinishes.MATERIALS and (not k.has("finish") or k.finish in BallFinishes.IDS), "%s can be drawn" % k.name)

func tips() -> void:
	var seen: Array[String] = []
	var g := at_level(0)
	var order := []
	while Tips.for_aim(g, seen, false) != "":
		order.append(Tips.for_aim(g, seen, false))
		seen.append(order[-1])
	ok(order == ["move", "bucket", "gold", "bar"], "level 1 explains %s" % [order])
	ok(Tips.for_aim(g, seen, true) == "fire", "the fire after the first miss")
	ok(Tips.for_aim(at_level(1), seen, false) == "pink", "level 2 explains pink pegs")
	seen.append("pink")
	ok(Tips.for_aim(at_level(2), seen, false) == "", "level 3 waits for the first landing")
	ok(Tips.for_aim(at_level(3), seen, false) == "bumper", "level 4 explains bumpers")
	g = at_level(1)
	g.pegs = {g.free_pegs()[0]: "big_gold"}
	ok(Tips.for_aim(g, seen, false) == "big_gold", "a new kind of peg is explained")

func words() -> void:
	for id: String in Tips.TEXT:
		for pad: bool in [false, true]:
			var n := Tips.text(id, pad).split(" ").size()
			ok(n <= 8, "%s has %d words" % [id, n])
	# One word for each thing. Looks at every text in quotes in the menus.
	var text := RegEx.create_from_string("\"([A-Z][^\"]* [^\"]*)\"")
	var old := RegEx.create_from_string("(?i)\\b(orbs?|chute|furnace|credits|shards?|nudges?|floors?|vault|quota|bullseye|risk|bank)\\b")
	for dir in ["res://src/ui", "res://src/ui/screens"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				for m in text.search_all(FileAccess.get_file_as_string(dir + "/" + f)):
					ok(old.search(m.get_string(1)) == null, "%s: '%s' uses an old word" % [f, m.get_string(1)])
