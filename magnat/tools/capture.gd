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
	var px: Vector2i = Vector2i(roundi(float(opts.get("w", "390")) * sc), roundi(float(opts.get("h", "844")) * sc))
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
	if opts.has("snow"):
		Weather.forced = float(opts["snow"])
	if opts.has("mist"):
		Weather.forced_mist = float(opts["mist"])
	if opts.has("nohud"):
		(main.get("hud") as Hud).visible = false
	if opts.has("yaw"):
		rig.yaw_deg = float(opts["yaw"])
	if opts.has("hour"):
		(main.get("view") as StationView).set_hour(float(opts["hour"]))
	# Réglages d'un téléphone : --q=0..2 (niveau de détail), --fine= (netteté), avec les ombres de la version web.
	if opts.has("q"):
		var pv: StationView = main.get("view")
		StationView.quality_mode = str(opts["q"])
		StationView.as_phone = true
		pv.set("_fine", float(opts.get("fine", "1")))
		pv.set_quality(int(opts["q"]))
		pv.call("_apply_scale")
	if opts.has("town"):
		_town(main)
	# Quelques secondes de circulation avant l'image.
	for q: int in int(opts.get("run", "0")):
		var sv: StationView = main.get("view")
		for w: int in 4:
			sv._step_cars(0.25)
		if sv.rail != null and sv.rail.visible:
			sv.rail.step(1.0)
	# Images d'attente non dessinées (plus rapide sans carte graphique). Demande --fixed-fps 60 ; à retirer si le jeu gagne des particules GPU.
	var frames: int = int(opts.get("frames", "30"))
	for i: int in frames:
		RenderingServer.render_loop_enabled = i < 2 or i >= frames - 6 or opts.has("live")
		await process_frame
		if opts.has("scroll") and i == 10:
			((main.get("hud") as Hud).get("_scroll") as ScrollContainer).scroll_vertical = int(opts["scroll"])
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	print("draw calls %d  primitives %d  objets %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	print("netteté 3D %.2f  ombres %.0f m" % [root.scaling_3d_scale, (main.get("view") as StationView).sun.directional_shadow_max_distance])
	print("pitch %.1f view %.1f dist %.0f fov %.1f" % [rig.pitch_deg, rig.view_pitch_deg, rig.distance, rig.vertical_fov()])
	print("capture ", out, " -> ", error_string(img.save_png(out)), " ", img.get_size())
	quit()


## Bourg d'essai : rues, ronds-points, navette, train.
func _town(main: Node) -> void:
	var g: Game = main.get("game")
	var c: City = g.city
	g.cash += 9000000
	for r: Array in [[Vector2i(8, 6), Vector2i(18, 6)], [Vector2i(8, 11), Vector2i(18, 11)], [Vector2i(8, 6), Vector2i(8, 11)], [Vector2i(18, 6), Vector2i(18, 11)]]:
		c.build_road(g, r[0] as Vector2i, r[1] as Vector2i)
	for n: Vector2i in [Vector2i(13, 6), Vector2i(13, 11)]:
		c.build_round(g, n)
	var err: String = "aucune place"
	for i: int in [9, 10, 8, 15, 16, 17, 7, 14]:
		for j: int in [6, 11, 8, 7]:
			if err != "":
				err = c.build_rail(g, City.pidx(i, j))
				if err == "":
					print("gare en ", City.center(City.pidx(i, j)))
	if err != "":
		print("gare : ", err)
	else:
		c.rail["left"] = 0
		c.road_version += 1
	err = c.open_line(g, [Vector2i(13, 3), Vector2i(13, 6), Vector2i(18, 8), Vector2i(13, 11)])
	if err != "":
		print("ligne : ", err)
	(main.get("view") as StationView).refresh()
