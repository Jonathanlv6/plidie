extends TestSuite


func session(name: String, fresh: bool = true) -> GameSession:
	var store: SaveStore = temp_store(name) if fresh else SaveStore.new(temp_path(name))
	var s: GameSession = GameSession.new(cfg, store)
	s.open(1234)
	return s


func put(path: String, bytes: PackedByteArray) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


## The same file with one character of its body changed.
func flipped(bytes: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = bytes.duplicate()
	var at: int = bytes.get_string_from_utf8().find('"body":"') + 200
	out[at] = 65 if out[at] != 65 else 66
	return out


func ids(s: GameSession) -> Array[String]:
	var out: Array[String] = []
	for o: OwnedOrb in s.profile.vault:
		out.append(o.id)
	return out


func test_new_profile() -> void:
	var s: GameSession = session("new")
	eq(s.load_status, SaveStore.EMPTY, "no save yet")
	eq(s.profile.vault.map(func(o: OwnedOrb) -> String: return o.material), ["brass", "steel", "glass"], "starter orbs")
	eq(session("new", false).load_status, SaveStore.OK_LOADED, "saved at once")


func test_start_moves_orbs_and_close_returns_them() -> void:
	var s: GameSession = session("move")
	var all: Array[String] = ids(s)
	ok(s.start_run(["ghost", all[0], all[1]] as Array[String], []) != "", "unknown orb")
	eq(s.profile.vault.size(), 3, "vault untouched")
	eq(s.start_run(all, BoardAdapter.ALL_CAPABILITIES), "", "start")
	eq(s.profile.vault.size(), 0, "moved out")
	ok(s.start_run(all, []) != "", "no second run")
	ok(s.buy_sample() != "", "no buying mid-run")
	ok(s.close_run() != "", "not over")
	s.run.begin_floor()
	s.run.abandon()
	s.run.acknowledge_floor()
	s.save()
	s = session("move", false)
	eq(s.run.state, RunState.RUN_LOST, "the summary survives a reload")
	eq(s.close_run(), "", "close")
	eq(ids(s), all, "all back")
	ok(s.close_run() != "", "cannot be paid twice")


func test_quitting_mid_drop_loses_the_orb() -> void:
	var s: GameSession = session("quit")
	s.start_run(ids(s), BoardAdapter.ALL_CAPABILITIES)
	s.commit(s.run.begin_floor())
	var id: String = s.run.hopper[0].id
	s.commit(s.run.launch(id))
	s = session("quit", false)
	ok(s.interrupted_drop, "reported")
	eq(s.run.orb_by_id(id), null, "lost")
	eq(session("quit", false).interrupted_drop, false, "settled only once")


const FREE: Array[String] = ["loaner-1", "loaner-2", "loaner-3"]


## Whatever the player owns, three free orbs start a run, and they never pile up.
func test_every_run_can_start_with_three_free_orbs() -> void:
	var s: GameSession = session("loan")
	s.profile.vault.clear()
	s.profile.credits = 0
	s.save()
	for i: int in 6:
		s = session("loan", false)
		eq(s.profile.vault.size(), 0, "nothing owned")
		eq(s.start_run(FREE, []), "", "run %d starts" % i)
		for o: OwnedOrb in s.run.hopper:
			ok(o.loaner and o.material == "brass", "a free brass orb")
		s.run.begin_floor()
		while s.run.state != RunState.FLOOR_RESULT:
			s.run.launch(s.run.usable_orbs()[0].id)
			s.run.resolve_interrupted()
		s.run.acknowledge_floor()
		eq(s.close_run(), "", "run %d ends" % i)
		eq(s.profile.shards, 0, "free orbs pay no shards")
		eq(s.profile.lost_log.size(), 0, "and are not mourned")


func test_free_orbs_do_not_come_home() -> void:
	var s: GameSession = session("home")
	s.profile.credits = 5000
	var mine: String = s.profile.vault[0].id
	var both: Array[String] = [mine]
	both.append_array(FREE)
	eq(s.start_run(both, []), "", "free and owned orbs together")
	eq(s.run.hopper.size(), 4, "four orbs")
	clear_floor(s.run)
	s.run.acknowledge_floor()
	s.run.leave_workshop()
	s.run.extract()
	s.close_run()
	eq(s.profile.vault.filter(func(o: OwnedOrb) -> bool: return o.loaner).size(), 0, "no free orb kept")


func test_old_saves_lose_only_their_loaners() -> void:
	var s: GameSession = session("oldloan")
	var old: OwnedOrb = OwnedOrb.mint_loaner(cfg, 1)
	old.id = "orb-000077"
	s.profile.vault.append(old)
	s.save()
	s = session("oldloan", false)
	eq(s.load_status, SaveStore.OK_LOADED, "loads")
	eq(s.profile.vault.size(), 3, "the owned orbs stay")
	eq(s.start_run(FREE, []), "", "a run starts")


func test_damaged_file_falls_back_to_backup() -> void:
	var s: GameSession = session("bad")
	s.profile.credits = 500
	s.save()
	s.profile.credits = 600
	s.save()
	var good: PackedByteArray = FileAccess.get_file_as_bytes(s.store.path)
	var damaged: Array[PackedByteArray] = [
		PackedByteArray(), "not json".to_utf8_buffer(), "[]".to_utf8_buffer(), good.slice(0, good.size() / 2),
		flipped(good), PackedByteArray([0, 255, 254, 3]),
		'{"version":1,"checksum":"x","body":"{}"}'.to_utf8_buffer(), '{"version":"one"}'.to_utf8_buffer(),
	]
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(s.store.path + ".bak")
	for i: int in damaged.size():
		put(s.store.path, damaged[i])
		put(s.store.path + ".bak", backup)
		var back: GameSession = session("bad", false)
		eq(back.load_status, SaveStore.RECOVERED, "case %d" % i)
		eq(back.profile.credits, 500, "case %d credits" % i)


func test_valid_file_with_senseless_content_falls_back() -> void:
	var s: GameSession = session("sense")
	s.profile.credits = 500
	s.save()
	s.store.write({"profile": {"vault": 3}, "run": null})
	eq(session("sense", false).profile.credits, 500, "backup used")


func test_both_files_damaged_starts_over_and_keeps_them() -> void:
	var s: GameSession = session("both")
	put(s.store.path, "x".to_utf8_buffer())
	put(s.store.path + ".bak", "y".to_utf8_buffer())
	var back: GameSession = session("both", false)
	eq(back.load_status, SaveStore.LOST, "status")
	eq(back.profile.vault.size(), 3, "new profile")
	var kept: int = 0
	for f: String in DirAccess.get_files_at("user://"):
		if f.begins_with(temp_path("both").get_file()) and f.contains("damaged"):
			kept += 1
	eq(kept, 2, "damaged files set aside")


func test_crash_between_renames() -> void:
	var s: GameSession = session("crash")
	s.profile.credits = 700
	s.save()
	var newest: PackedByteArray = FileAccess.get_file_as_bytes(s.store.path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(s.store.path))
	put(s.store.path + ".tmp", newest)
	eq(session("crash", false).profile.credits, 700, "the finished temp file is used")


func test_newer_save_is_never_overwritten() -> void:
	var s: GameSession = session("newer")
	var text: String = '{"version":99,"body":"future"}'
	put(s.store.path, text.to_utf8_buffer())
	s = session("newer", false)
	eq(s.load_status, SaveStore.NEWER, "status")
	eq(s.save(), false, "saving refused")
	eq(FileAccess.get_file_as_string(s.store.path), text, "file untouched")


func test_unwritable_path_reports_failure() -> void:
	var store: SaveStore = SaveStore.new("user://no-such-folder/save.json")
	eq(store.write({}), false, "fails")
	ok(store.last_error != "", "says why")


func test_orb_in_two_places_is_refused() -> void:
	var s: GameSession = session("twin")
	s.start_run(ids(s), [])
	s.profile.vault.append(s.run.hopper[0])
	s.save()
	var back: GameSession = session("twin", false)
	var seen: Dictionary = {}
	for o: OwnedOrb in back.profile.vault + (back.run.hopper if back.run != null else [] as Array[OwnedOrb]):
		ok(not seen.has(o.id), "one copy of %s" % o.id)
		seen[o.id] = true


func test_fractions_survive_saving_exactly() -> void:
	var s: GameSession = session("exact")
	for i: int in 500:
		s.profile.vault.append(OwnedOrb.mint(cfg, 5, 1000 + i))
	s.save()
	var back: GameSession = session("exact", false)
	eq(back.profile.to_dict(), s.profile.to_dict(), "every number is identical")


func test_old_finish_names_still_load() -> void:
	for pair: Array in [["fade", "anodized_fade"], ["marble", "marble_swirl"], ["thermal_burn", "thermal_burn"]]:
		var d: Dictionary = orb("a").to_dict()
		d["finish"] = pair[0]
		eq(OwnedOrb.from_dict(d, cfg).finish, pair[1], pair[0])


## Only checks something once the art is in the project.
func test_finishes_exist_in_the_art() -> void:
	ok(true, "ran")
	if not ResourceLoader.exists("res://art/orbs/orb_finishes.gd"):
		return
	var ids: Array = (load("res://art/orbs/orb_finishes.gd") as GDScript).get_script_constant_map()["IDS"]
	for id: String in cfg.section("finishes"):
		ok(ids.has(id), "art has %s" % id)
