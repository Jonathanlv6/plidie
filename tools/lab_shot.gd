extends SceneTree
## Saves pictures of Drop Lab during a real drop. Needs a window.
## Godot --path . --script tools/lab_shot.gd -- folder

func _initialize() -> void:
	seed(11)
	var dir: String = OS.get_cmdline_user_args()[0]
	var lab: Node = load("res://src/lab/drop_lab.tscn").instantiate()
	root.add_child(lab)
	for i in 20: await process_frame
	await _save(dir + "/aim.png")
	lab.stage.launch()
	var t0 := Time.get_ticks_msec()
	var shots := 0
	while lab.stage.mode == BoardStage.Mode.RUNNING and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		if Time.get_ticks_msec() - t0 > 900 * (shots + 1) and shots < 4:
			shots += 1
			await _save(dir + "/fall%d.png" % shots)
	await _save(dir + "/end.png")
	print("fps ", Engine.get_frames_per_second())
	quit()

func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
