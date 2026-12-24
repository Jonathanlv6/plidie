extends SceneTree
## Plays real drops behind the art and saves frames. Needs a window, so do not pass --headless.
##   godot --path . -s tools/art/board_shot.gd -- out_dir [outlines] [tulips]

var art: BoardArt
var sim: BoardSim
var views := {}
var last := {}
var outline: Node2D
var vp: SubViewport

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0]
	vp = SubViewport.new()
	vp.size = Vector2i(1560, 2160)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	await process_frame
	vp.canvas_transform = Transform2D(0.0, Vector2(2, 2), 0.0, Vector2(140, 118))
	var bg := ColorRect.new()
	bg.color = Color("0b0d10"); bg.position = Vector2(-100, -100); bg.size = Vector2(900, 1300); bg.z_index = -50
	vp.add_child(bg)
	var shots := [
		{"cfg": {"orb": {"material": "steel", "finish": "case_hardened", "pattern_seed": 661, "float": 0.01}, "seed": 3, "clock": 200}, "x": 9.2, "a": 8.0, "at": [0, 90, 200]},
		{"cfg": {"orb": {"material": "glass", "finish": "mill_scale", "pattern_seed": 42, "float": 0.92}, "seed": 5, "floor": {"fuse_s": 3.0, "risk_pegs": 6}}, "x": 10.0, "a": 0.0, "at": [160, 520]},
	]
	for i in shots.size():
		await _drop(shots[i], dir + "/board_%d" % i, args.has("outlines"))
	quit()

func _drop(s: Dictionary, out: String, outlines: bool) -> void:
	if art: art.queue_free()
	views = {}; last = {}
	sim = BoardSim.new(s.cfg)
	var types := {}
	for e in sim.def.elements: types[e.id] = e.type
	art = BoardArt.new()
	art.setup(sim.def.raw, types, sim.def.raw.name)
	vp.add_child(art)
	if outlines:
		var o := Node2D.new()
		o.z_index = 60
		o.draw.connect(_outline.bind(o))
		art.add_child(o)
		outline = o
	sim.launch(s.x, s.a, 14.0)
	art.set_launcher(s.x, 1.5, s.a)
	var end: int = s.at[-1]
	for t in end + 1:
		if t > 0 and not sim.finished:
			sim.step()
			for e in sim.events:
				if e.type == "impact": art.hit(e.element)
				if e.type == "chucker": art.set_tulips(true)
		if OS.get_cmdline_user_args().has("tulips"): art.set_tulips(true)
		_sync(s.cfg.orb)
		if t in s.at:
			for f in 24: # Let glows and petals settle
				await process_frame
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png("%s_%d.png" % [out, t])

func _sync(orb: Dictionary) -> void:
	var heat := 0.15 + 0.2 * sim.fuse_state
	art.set_machine(sim.chute_x, sim.chute_w, sim.shutter_closed(), sim.kill_y, heat)
	if outline: outline.queue_redraw()
	art.set_bypass(sim.bypass_open())
	for i in sim.spent.size():
		if sim.spent[i]: art.set_spent(sim.def.elements[i].id, true)
	for o in sim.orbs:
		if not views.has(o.sim_id):
			views[o.sim_id] = OrbView.create(orb.material, orb.finish, orb.pattern_seed, orb.float, o.r * BoardArt.PX)
			art.orbs.add_child(views[o.sim_id])
			last[o.sim_id] = [Vector2(o.x, o.y), o.angle]
		var v: OrbView = views[o.sim_id]
		v.visible = o.outcome == ""
		v.position = Vector2(o.x, o.y) * BoardArt.PX
		v.roll_by((Vector2(o.x, o.y) - last[o.sim_id][0]) * BoardArt.PX, o.angle - last[o.sim_id][1])
		last[o.sim_id] = [Vector2(o.x, o.y), o.angle]

## Real colliders in green, to check that the art matches them.
func _outline(o: Node2D) -> void:
	var d := sim.def
	var k := BoardArt.PX
	for i in d.cr.size():
		var a := Vector2(d.ax[i], d.ay[i]) * k
		var b := Vector2(d.bx[i], d.by[i]) * k
		_capsule(o, a, b, d.cr[i] * k)
	var c: Dictionary = d.raw.chute
	for side in [-1.0, 1.0]:
		var x: float = sim.chute_x + side * (sim.chute_w * 0.5 + c.lip_r)
		_capsule(o, Vector2(x, c.y) * k, Vector2(x, c.y + c.depth) * k, c.lip_r * k)
	o.draw_line(Vector2(0, sim.kill_y) * k, Vector2(20, sim.kill_y) * k, Color.RED, 1.0)
	o.draw_rect(Rect2(Vector2.ZERO, Vector2(20, 30) * k), Color.GREEN, false, 1.0)

func _capsule(o: Node2D, a: Vector2, b: Vector2, r: float) -> void:
	var g := Color(0.2, 1.0, 0.3)
	o.draw_arc(a, r, 0, TAU, 48, g, 1.0)
	if a != b:
		var n := (b - a).normalized().orthogonal() * r
		o.draw_arc(b, r, 0, TAU, 48, g, 1.0)
		o.draw_line(a + n, b + n, g, 1.0)
		o.draw_line(a - n, b - n, g, 1.0)
