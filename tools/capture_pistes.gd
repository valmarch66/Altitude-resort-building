extends SceneTree
## Étape 12 (pistes) : captures rapprochées du rendu des pistes et de l'éditeur, téléphone simulé (390×844 pt, ×2).
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_pistes.gd -- out.png SCENARIO
## SCENARIO :
##   detail : une piste par couleur (comme capture_integ « colors »), vue rapprochée sur la rouge et la noire ;
##   editor : outil Pistes, tracé automatique d'une noire, une épingle choisie et élargie, une autre
##            tirée vers un passage trop raide (tronçon rouge hachuré, pentes par tronçon) ;
##   lift   : tracé d'un télésiège (pylônes de hauteur variable, dénivelé et débit dans la barre).
## Variables : CAP_DIST (distance caméra), CAP_YAW (lacet), CAP_PISTE (indice de la piste cadrée).

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "res://out/pistes.png"
	var scenario: String = args[1] if args.size() > 1 else "detail"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2.0")
	OS.set_environment("ALTITUDE_SAVE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_position(Vector2i.ZERO)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	for i: int in 5:
		await process_frame
	for n: Node in main.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if (mi is TerrainView or mi is BackdropView) and mi.mesh != null and not (mi.mesh.surface_get_material(0) is ShaderMaterial):
			mi.material_override = SnowSurface.terrain_material()
	var dom: Domain = main.get("domain")
	if dom != null:
		dom.open_all()
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	var sa: SkiArea = main.get("ski_area")
	var rig: CameraRig = main.get("rig")
	var hud: Hud = main.get("hud")
	b.money = 400000
	(main.get("progression") as Progression)._unlocked["lift_chair"] = true
	var c: int = Heightfield.Lane.CENTER
	var up: Callable = func(d: float, side: float = 0.0, lane: int = Heightfield.Lane.CENTER) -> Vector2:
		return hf.fall_line(d, lane) + Vector2(side, 0.0)
	var lifts: Array = [
		[Lift.Kind.TBAR, up.call(20.0, -120.0, c), up.call(290.0, -120.0, c)],
		[Lift.Kind.CHAIR, up.call(20.0, 60.0, c), up.call(1500.0, 60.0, c)],
		[Lift.Kind.CHAIR, up.call(20.0, 170.0, c), up.call(1440.0, 0.0, Heightfield.Lane.RIGHT)],
	]
	if scenario == "lift":
		lifts.resize(1)
	for l: Array in lifts:
		b.select_tool("lifts")
		b.set_lift_kind(int(l[0]))
		b.tap_ground(l[1])
		b.tap_ground(l[2])
		var lid: int = b.confirm()
		if lid == 0:
			print("remontée refusée : ", b.last_error)
	var log: Array[String] = []
	if scenario == "detail":
		var plan: Array = [[Piste.Difficulty.GREEN, 0], [Piste.Difficulty.RED, 1], [Piste.Difficulty.BLACK, 2]]
		for pl: Array in plan:
			var lift: Lift = sa.lifts[int(pl[1])]
			for sp: Vector2 in sa.start_points(lift):
				b.select_tool("pistes")
				b.set_piste_color(int(pl[0]))
				b.tap_ground(sp)
				var id: int = b.confirm()
				if id > 0:
					log.append("%s %d m large=%d" % [sa.get_piste(id).name, int(sa.get_piste(id).length), int(sa.get_piste(id).mean_width())])
					break
				log.append("échec %d : %s" % [int(pl[0]), b.last_error])
				b.cancel()
		b.select_tool("")
		var pi: int = clampi(int(OS.get_environment("CAP_PISTE")) if OS.get_environment("CAP_PISTE") != "" else 2, 0, sa.pistes.size() - 1)
		var p: Piste = sa.pistes[pi]
		var m: Vector3 = p.path[int(p.path.size() * 0.45)]
		rig.target = m
		rig.distance = 260.0
		rig.yaw_deg = 0.0
	elif scenario == "editor":
		b.select_tool("pistes")
		b.set_piste_color(Piste.Difficulty.RED)
		var lift2: Lift = sa.lifts[1]
		b.tap_ground(sa.start_points(lift2)[1])
		while b.is_routing():
			await process_frame
		log.append("auto %d points, %s" % [b.waypoints.size(), b.last_error])
		# Une épingle au milieu : choisie puis élargie deux fois ; la suivante tirée vers la pente raide.
		var mid: int = b.waypoints.size() / 2
		b.select_pin(mid)
		b.change_width(1)
		b.change_width(1)
		if b.waypoints.size() > 3:
			var k: int = mini(mid + 1, b.waypoints.size() - 2)
			var w: Vector2 = b.waypoints[k]
			var d: Vector2 = Vector2(lift2.top.x - lift2.bottom.x, lift2.top.z - lift2.bottom.z).normalized()
			b._push_history()
			b.move_pin(k, w + Vector2(-d.y, d.x) * 140.0, true)
		log.append("état : %s" % str(b.status().get("error", "")))
		var dp: Piste = b.draft_piste
		var m2: Vector3 = dp.path[int(dp.path.size() * 0.5)]
		rig.target = m2
		rig.distance = 520.0
		rig.yaw_deg = 0.0
	elif scenario == "lift":
		b.select_tool("lifts")
		b.set_lift_kind(Lift.Kind.CHAIR)
		var a: Vector2 = up.call(40.0, 260.0, c)
		var t: Vector2 = up.call(1350.0, 260.0, c)
		b.tap_ground(a)
		b.tap_ground(t)
		var dl: Lift = b.draft_lift
		var hs: Array[int] = []
		for h: float in dl.pylon_heights:
			hs.append(int(round(h)))
		log.append("pylônes %s, %s" % [str(hs), str(b.status().get("info", ""))])
		var mid3: Vector3 = dl.bottom.lerp(dl.top, 0.45)
		rig.target = Vector3(mid3.x, hf.height_at(mid3.x, mid3.z), mid3.z)
		rig.distance = 420.0
		rig.yaw_deg = 75.0
	if OS.get_environment("CAP_DIST") != "":
		rig.distance = float(OS.get_environment("CAP_DIST"))
	if OS.get_environment("CAP_YAW") != "":
		rig.yaw_deg = float(OS.get_environment("CAP_YAW"))
	for i: int in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	print("CAP ", log)
	print("PERF %s draw_calls=%d primitives=%d" % [scenario,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
