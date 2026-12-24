extends SceneTree
## Saves a sheet of every finish. Needs a window, so do not pass --headless.
##   godot --path . -s tools/art/orb_sheet.gd -- out.png

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else "user://orbs.png"
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 1180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color("14181d"); bg.size = vp.size
	vp.add_child(bg)
	for f in 16:
		var x := 50.0 + f * 100.0
		var id := OrbFinishes.IDS[f]
		var rows := [["brass", 123, 0.02], ["brass", 500, 0.02], ["brass", 123, 0.3], ["brass", 123, 0.6], ["brass", 123, 0.95],
			["steel", 42, 0.05], ["glass", 42, 0.05], ["glass", 42, 0.8]]
		for r in rows.size():
			_orb(vp, rows[r][0], id, rows[r][1], rows[r][2], Vector2(x, 55 + r * 100), 44.0)
		var c: Array = OrbFinishes.CHASE.get(id, {}).keys()
		for k in mini(2, c.size()):
			_orb(vp, "steel", id, c[k * (c.size() - 1)], 0.0004, Vector2(x, 865 + k * 100), 44.0)
		for k in 3: # Real play size, 1x and 2x, and a split piece
			_orb(vp, "brass", id, 123, 0.05, Vector2(x - 28 + k * 34, 1070), [16.0, 8.8, 8.8][k])
		_orb(vp, "brass", id, 123, 0.05, Vector2(x, 1130), 32.0)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()

func _orb(vp: Node, m: String, f: String, s: int, w: float, at: Vector2, r: float) -> void:
	var v := OrbView.create(m, f, s, w, r)
	v.position = at
	vp.add_child(v)
