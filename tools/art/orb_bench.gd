extends SceneTree
## GPU time for the most orbs the game allows (60), at 4K size, with cracks. Needs a window.

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 1920)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var orbs: Array[OrbView] = []
	for with_orbs in [false, true]:
		if with_orbs:
			for i in 60:
				var o := OrbView.create("brass", OrbFinishes.IDS[i % 16], i, 0.9, 32.0)
				o.position = Vector2(80 + (i % 10) * 120, 100 + (i / 10) * 300)
				vp.add_child(o)
				orbs.append(o)
		for i in 60: await process_frame
		var t := Time.get_ticks_usec()
		for i in 300:
			for o in orbs: o.roll_by(Vector2(3, 2), 0.02)
			await process_frame
		print("%d orbs: %.2f ms a frame" % [orbs.size(), (Time.get_ticks_usec() - t) / 300000.0])
	quit()
