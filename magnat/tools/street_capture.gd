extends SceneTree
## Captures « iPhone » de la rue témoin.
## xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/street_capture.gd -- dossier 7.6,12.5,20.5
##   [--scale=2] [--ui] [--style=0] [--cover=0.7] [--fall=0] [--cam=x,y,z,lacet,inclinaison,distance]

func _initialize() -> void:
	var pos: Array[String] = []
	var o: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			o[kv[0]] = kv[1] if kv.size() > 1 else "1"
		else:
			pos.append(a)
	var sc: float = float(o.get("scale", "2"))
	var px: Vector2i = Vector2i(roundi(390.0 * sc), roundi(844.0 * sc))
	DisplayServer.window_set_size(px)
	root.size = px
	RenderingServer.render_loop_enabled = false     # seules les dernières images avant chaque capture sont dessinées
	var st: Node = (load("res://scenes/street.tscn") as PackedScene).instantiate()
	root.add_child(st)
	await process_frame
	var v: StreetView = st.get("view")
	var ui: StreetUi = st.get("ui")
	while ui.get("_load") != null and is_instance_valid(ui.get("_load")):
		await process_frame
	ui.visible = o.has("ui")
	if o.has("cam"):
		var c: PackedStringArray = String(o["cam"]).split(",")
		v.cam.view(Vector3(float(c[0]), float(c[1]), float(c[2])), float(c[3]), float(c[4]), float(c[5]), true)
	v.set_style(int(o.get("style", "0")))
	v.cycle.cover = float(o.get("cover", "0.7"))
	v.cycle.fall = float(o.get("fall", "0"))
	for h: String in pos[1].split(","):
		ui.call("_set_hour", float(h), false)
		RenderingServer.render_loop_enabled = true
		for i: int in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		RenderingServer.render_loop_enabled = false
		var f: String = "%s/%s%s.png" % [pos[0], String(o.get("name", "rue_")), h.replace(".", "h")]
		img.save_png(f)
		print(f, "  appels %d  triangles %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
