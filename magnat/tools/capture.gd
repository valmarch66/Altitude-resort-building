extends SceneTree
## Capture « iPhone » 390×844 pt (échelle 2 par défaut), sans sauvegarde.
## xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/capture.gd -- out.png [--dist=560] [--x=0] [--z=-40] [--summer] [--frames=30] [--scale=2]

func _initialize() -> void:
	var pos: Array[String] = []
	var opts: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
		else:
			pos.append(a)
	var out: String = pos[0] if pos.size() > 0 else "user://cap.png"
	var sc: float = float(opts.get("scale", "2"))
	OS.set_environment("MAGNAT_SAVE", "off")
	var px: Vector2i = Vector2i(roundi(390.0 * sc), roundi(844.0 * sc))
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set_meta("capture_opts", opts)
	root.add_child(main)
	for i: int in 4:
		await process_frame
	var rig: CameraRig = main.get("rig")
	rig.focus_on(Vector3(float(opts.get("x", "0")), 0.0, float(opts.get("z", "-40"))), float(opts.get("dist", "560")), 0.0)
	if opts.has("yaw"):
		rig.yaw_deg = float(opts["yaw"])
	if opts.has("hour"):
		StationView.light_mode = "fixed"
	if opts.has("summer"):
		(main.get("view") as StationView).set_summer(1.0)
	if main.has_method("capture_setup"):
		main.call("capture_setup", opts)
	if opts.has("summer"):
		main.set("_summer", 1.0)
		(main.get("view") as StationView).set_summer(1.0)
	if opts.has("nohud"):
		(main.get("hud") as Hud).visible = false
	if opts.has("yaw"):
		rig.yaw_deg = float(opts["yaw"])
	if opts.has("hour"):
		(main.get("view") as StationView).set_hour(float(opts["hour"]))
	for i: int in int(opts.get("frames", "30")):
		await process_frame
		if opts.has("scroll") and i == 10:
			((main.get("hud") as Hud).get("_scroll") as ScrollContainer).scroll_vertical = int(opts["scroll"])
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	print("draw calls %d  primitives %d  objets %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	print("pitch %.1f view %.1f dist %.0f fov %.1f" % [rig.pitch_deg, rig.view_pitch_deg, rig.distance, rig.vertical_fov()])
	print("capture ", out, " -> ", error_string(img.save_png(out)), " ", img.get_size())
	quit()
