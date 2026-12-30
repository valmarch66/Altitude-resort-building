extends SceneTree
## Captures du cycle B (équipements publics, routes, navettes) au format iPhone, sans sauvegarde.
## xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/civic_capture.gd -- out.png --shot=civic [--x= --z= --dist= --yaw= --scale=2]
## shot : civic (tous les équipements autour du centre), site (chantiers), line (ligne et bus), build (catalogue),
## chapel (église), commune (fiche Commune), each=<id> (un équipement seul, en gros plan).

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
	main.set_meta("capture_opts", {"page": "hameau"})
	root.add_child(main)
	for i: int in 4:
		await process_frame
	main.call("capture_setup", {"page": "hameau"})
	var game: Game = main.get("game")
	var view: StationView = main.get("view")
	var hud: Hud = main.get("hud")
	var bm: BuildMode = main.get("build_mode")
	var rig: CameraRig = main.get("rig")
	var c: City = game.city
	var shot: String = String(opts.get("shot", "civic"))
	game.cash += 3000000
	c.tier = maxi(c.tier, 1)
	if shot == "each=casino":
		game.cash += 3000000
		game.casino.file = 0
	# Réseau : une avenue et des rues autour du centre.
	c.build_road(game, Vector2i(9, 13), Vector2i(19, 13), City.ROAD_AVENUE)
	c.build_road(game, Vector2i(13, 10), Vector2i(13, 18))
	c.build_road(game, Vector2i(9, 16), Vector2i(17, 16))
	c.build_road(game, Vector2i(17, 13), Vector2i(17, 18))
	c.build_road(game, Vector2i(9, 13), Vector2i(9, 16))
	var ids: Array[String] = ["mairie", "ecole", "poste", "medical", "pompiers", "tourisme", "parc", "fetes", "gare", "dechets"]
	if shot.begins_with("each="):
		ids = [shot.substr(5)]
	var placed: Dictionary = {}
	for id: String in ids:
		var best: int = -1
		var bd: float = INF
		for p: int in City.parcel_count():
			if c.owner[p] == City.COMMUNE and c.can_build(game, id, p) == "":
				var dd: float = City.center(p).distance_to(Vector2(12, 40))
				if dd < bd:
					bd = dd
					best = p
		if best >= 0 and c.start_build(game, id, best, c.facing(best)) == "":
			placed[id] = best
			if id == "place":
				continue
			if shot != "site":
				(c.civic[str(best)] as Dictionary)["left"] = 0
			else:
				(c.civic[str(best)] as Dictionary)["left"] = int(City.item(id)["days"]) * (1 + placed.size() % 3) / 4
	c._update_demand(game)
	if shot == "line" or shot == "civic":
		c.open_line(game, [Vector2i(9, 13), Vector2i(13, 13), Vector2i(17, 13), Vector2i(17, 16), Vector2i(13, 16)])
	for d: int in 3:
		game.step_day()
	if shot == "chapel":
		for q: int in City.parcel_count():
			if c.feature[q] == City.F_CHAPEL:
				opts["x"] = City.center(q).x
				opts["z"] = City.center(q).y
				if not opts.has("yaw"):
					opts["yaw"] = c.facing(q) + float(opts.get("yoff", "25"))
	view.refresh()
	hud.close_modal()
	hud.clear_toasts()
	var fx: float = float(opts.get("x", "12"))
	var fz: float = float(opts.get("z", "40"))
	if shot.begins_with("each=") and placed.size() > 0:
		var ctr: Vector2 = City.center(int(placed.values()[0]))
		fx = ctr.x
		fz = ctr.y
		var rot: float = float(c.civic_at(int(placed.values()[0])).get("rot", 0.0))
		if not opts.has("yaw"):
			rig.yaw_deg = rot + float(opts.get("yoff", "25"))
		print("rotation ", rot)
	if opts.has("near"):
		rig.min_distance = float(opts["near"])
	rig.focus_on(Vector3(fx, 0.0, fz), float(opts.get("dist", "200")), 0.0)
	if opts.has("yaw"):
		rig.yaw_deg = float(opts["yaw"])
	if opts.has("nohud"):
		hud.visible = false
	if opts.has("hour"):
		StationView.light_mode = "fixed"
		view.set_hour(float(opts["hour"]))
	if shot == "build":
		bm.set_active(true)
		bm.set_tool("build")
		await process_frame
		bm.call("_pick_cat", String(opts.get("cat", "public")))
		var tp: int = -1
		for p2: int in City.parcel_count():
			if c.owner[p2] == City.COMMUNE and c.can_build(game, "ecole", p2) == "" and City.center(p2).distance_to(Vector2(fx, fz)) < 90.0:
				tp = p2
				break
		bm.item_pick = String(opts.get("item", "ecole"))
		var cc: Vector2 = City.center(tp)
		bm.on_map_tap(Vector2(10, 10), Vector3(cc.x, 0.0, cc.y))
	if shot == "transport":
		bm.set_active(true)
		bm.set_tool("line")
		for n: Vector2i in [Vector2i(13, 10), Vector2i(13, 16), Vector2i(17, 18)]:
			var np: Vector2 = City.node_pos(n.x, n.y)
			bm.on_map_tap(Vector2(10, 10), Vector3(np.x, 0.0, np.y))
	if shot == "road":
		bm.set_active(true)
		bm.set_tool("road")
	if shot == "commune":
		for d2: int in 31:
			game.step_day()
		hud.close_modal()
		hud.clear_toasts()
		PagesCity.show_city(hud, game)
	for i: int in int(opts.get("frames", "40")):
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	print("draw calls %d  primitives %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("placés : ", placed)
	print("capture ", out, " -> ", error_string(img.save_png(out)), " ", img.get_size())
	quit()
