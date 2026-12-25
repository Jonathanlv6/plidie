class_name TestSuite
extends RefCounted

var tree: SceneTree
var checks: int = 0
var failures: Array[String] = []
var cfg: RulesConfig = RulesConfig.load_default()


func ok(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)


func eq(got: Variant, want: Variant, label: String) -> void:
	checks += 1
	if got != want:
		failures.append("%s: got %s, want %s" % [label, str(got).left(300), str(want).left(300)])


func near(got: float, want: float, label: String) -> void:
	checks += 1
	if absf(got - want) > 0.000001 * maxf(1.0, absf(want)):
		failures.append("%s: got %f, want %f" % [label, got, want])


func orb(id: String, value: int = 200, loaner: bool = false) -> OwnedOrb:
	var o: OwnedOrb = OwnedOrb.new()
	o.id = id
	o.material = "steel"
	o.finish = "mill_scale"
	o.value = value
	o.loaner = loaner
	return o


func new_run(count: int = 3, value: int = 200, seed_value: int = 7) -> RunState:
	var orbs: Array[OwnedOrb] = []
	for i: int in count:
		orbs.append(orb("o%d" % i, value))
	var run: RunState = RunState.create(cfg, seed_value, BoardAdapter.ALL_CAPABILITIES)
	run.commit_hopper(orbs)
	run.begin_floor()
	return run


func result(run: RunState, outcome: String, flat: float = 0.0, add: float = 0.0, comp: float = 1.0) -> DropResult:
	var r: DropResult = DropResult.new()
	r.drop_id = run.drop["drop_id"]
	r.orb_id = run.drop["orb_id"]
	r.outcome = outcome
	r.flat_ac = flat
	r.add_mult = add
	r.comp_mult = comp
	return r


## Launches an orb and lands it. Leaves the decision open for a chute.
func play(run: RunState, orb_id: String, outcome: String = "chute", comp: float = 1.0) -> void:
	eq(run.launch(orb_id), "", "launch")
	eq(run.resolve(result(run, outcome, 0.0, 0.0, comp)), "", "resolve")


## Clears the current floor with one big drop, leaving the floor result open.
func clear_floor(run: RunState) -> void:
	if run.state == RunState.FLOOR_START:
		run.begin_floor()
	play(run, run.usable_orbs()[0].id, "chute", 100.0)
	run.bank()
	if run.state == RunState.CHOOSE_ORB:
		eq(run.finish_floor(), "", "finish_floor")


func to_workshop(run: RunState) -> void:
	clear_floor(run)
	run.acknowledge_floor()


func snapshot(run: RunState) -> String:
	return JSON.stringify(run.to_dict(), "", true, true)


func reload(run: RunState) -> RunState:
	return RunState.from_dict(SaveStore.decode(SaveStore.encode(run.to_dict())), cfg)


func temp_store(name: String) -> SaveStore:
	remove_files(temp_path(name).get_file())
	return SaveStore.new(temp_path(name))


## Per process, so that runs from several checkouts don't share files.
static func temp_path(name: String) -> String:
	return "user://test-%d-%s.json" % [OS.get_process_id(), name]


static func remove_files(prefix: String) -> void:
	for f: String in DirAccess.get_files_at("user://"):
		if f.begins_with(prefix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))


## Three drops a floor and no refills, for tests that need a floor to run out quickly.
func short_floors() -> void:
	cfg.section("run")["refill"] = false
	for f: Dictionary in cfg.floors():
		f["drops"] = 3
