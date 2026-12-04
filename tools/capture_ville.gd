extends SceneTree
## Captures de la ville (étape 5) : route d'accès, rond-point, parkings à places, voitures, quartiers.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_ville.gd -- out.png SCENARIO
## SCENARIO : entry (entrée du village, matin), town (vue du village), full (parkings saturés : file),
##            zones (outil Village : quartiers et fantôme), evening (départs du soir).
## Imprime « PERF … » et l'état du trafic.

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "res://out/ville.png"
	var scenario: String = args[1] if args.size() > 1 else "entry"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2")
	OS.set_environment("ALTITUDE_SAVE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_position(Vector2i.ZERO)  # sinon la fenêtre déborde de l'écran (fausse zone sûre)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	# Zone sûre d'iPhone (île dynamique + barre d'accueil), comme tools/capture.gd.
	var ins: Vector4 = Vector4(0.0, 47.0, 0.0, 34.0)
	(main.get("hud") as Hud).simulated_safe_insets = ins
	(main.get("build_bar") as BuildBar).simulated_safe_insets = ins
	(main.get("hud") as Hud).call("_relayout")
	(main.get("build_bar") as BuildBar).call("_relayout")
	for i: int in 5:
		await process_frame
	for n: Node in main.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if (mi is TerrainView or mi is BackdropView) and mi.mesh != null and not (mi.mesh.surface_get_material(0) is ShaderMaterial):
			mi.material_override = SnowSurface.terrain_material()
	var village: Village = main.get("village")
	var hf: Heightfield = main.get("heightfield")
	var sim: ResortSim = main.get("sim")
	var b: BuildController = main.get("build")
	sim.economy.set_money(400000)
	# Domaine minimal pour attirer du monde : le contrôleur pose un télésiège et deux pistes.
	_build_domain(main)
	var c: Vector2 = Heightfield.VILLAGE_CENTER * hf.scale()
	if scenario == "full":
		# Sans lits, l'accès dépend du seul parking de départ (60 places) : il sature dans la matinée.
		for bb: Building in village.buildings.duplicate():
			if BuildingCatalog.category_of(bb.type_id) == BuildingCatalog.CAT_LODGING:
				village.remove(bb.id)
	else:
		for w: Array in [[BuildingCatalog.PARKING, Vector2(42.0, 120.0)], [BuildingCatalog.PARKING, Vector2(-90.0, 120.0)],
				[BuildingCatalog.PARKING, Vector2(-66.0, 168.0)], [BuildingCatalog.RESTAURANT, Vector2(-30.0, -84.0)],
				[BuildingCatalog.RENTAL, Vector2(42.0, -84.0)], [BuildingCatalog.SHOPS, Vector2(-30.0, -48.0)],
				[BuildingCatalog.HOTEL, Vector2(-80.0, 24.0)], [BuildingCatalog.CHALET, Vector2(-70.0, 60.0)],
				[BuildingCatalog.SKATING, Vector2(40.0, 10.0)], [BuildingCatalog.SPA, Vector2(40.0, 60.0)]]:
			var s: Building = village.find_spot(str(w[0]), c + (w[1] as Vector2) * hf.scale(), 0)
			if s != null:
				village.add_building(s)
	var hour: float = {"entry": 9.6, "town": 10.5, "full": 11.8, "zones": 10.5, "evening": 16.3}.get(scenario, 10.0)
	if OS.get_environment("VILLE_HOUR") != "":
		hour = float(OS.get_environment("VILLE_HOUR"))
	main.call("fast_forward_to", hour - 0.5)
	main.call("set_speed", 1)
	var rig: CameraRig = main.get("rig")
	rig.yaw_deg = 0.0
	var focus: Vector2 = c + Vector2(10.0, 105.0)
	var dist: float = 170.0
	match scenario:
		"town", "zones":
			focus = c + Vector2(0.0, 60.0)
			dist = 430.0
			rig.yaw_deg = 0.0
		"full":
			focus = c + Vector2(-10.0, 150.0)
			dist = 160.0
	rig.target = Vector3(focus.x, hf.height_at(focus.x, focus.y), focus.y)
	if OS.get_environment("VILLE_DIST") != "":
		dist = float(OS.get_environment("VILLE_DIST"))
	rig.distance = dist
	if scenario == "zones":
		(main.get("hud") as Hud)._tool_buttons[2].button_pressed = true   # outil Village (cadrage du jeu)
		for i: int in 10:
			await process_frame
		b.select_building_type(BuildingCatalog.HOTEL)
		# Hôtel posé dans le quartier Activités : fantôme orange et conseil « va dans Habitation ».
		var spot: Building = village.find_spot(BuildingCatalog.HOTEL, VillageZones.rect_of(hf, VillageZones.ACTIVITIES).get_center() + Vector2(-60.0, 10.0), 0)
		b.tap_ground(spot.xz)
	var t0: int = Time.get_ticks_msec()
	while sim.clock.minutes < hour * 60.0 and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	main.call("set_speed", 0)
	for i: int in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var tv: TrafficView = (main.get("village_view") as PlayerVillageView).traffic_view
	print("PERF %s draw_calls=%d primitives=%d" % [scenario,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("CAM target=%s dist=%.0f pitch=%.1f" % [str(rig.target), rig.distance, rig.camera.rotation_degrees.x])
	print("TRAFIC heure=%s visiteurs=%d refusés=%.0f voitures=%d en_mouvement=%d file=%d occupées=%d/%d" % [sim.clock.label(),
		sim.visitors_today(), sim.turned_parking_today(), tv.traffic.cars.size(), tv.traffic.moving_count(),
		tv.traffic.queue_length(), tv.traffic.occupied_total(), tv.traffic.capacity()])
	root.get_viewport().get_texture().get_image().save_png(out)
	print("capture ", out)
	quit()


func _build_domain(main: Node) -> void:
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	var ax: Callable = func(d: float, side: float = 0.0) -> Vector2:
		return hf.fall_line(d) + Vector2(side, 0.0)
	(main.get("progression") as Progression)._unlocked["lift_chair"] = true
	b.select_tool("lifts")
	b.set_lift_kind(Lift.Kind.CHAIR)
	b.tap_ground(ax.call(20.0, 40.0))
	b.tap_ground(ax.call(330.0, 40.0))
	b.confirm()
	for pts: Array in [[ax.call(330.0, 0.0), ax.call(210.0, -100.0), ax.call(20.0, -20.0)],
			[ax.call(330.0, 80.0), ax.call(210.0, 130.0), ax.call(20.0, 80.0)]]:
		b.select_tool("pistes")
		for p: Vector2 in pts:
			b.tap_ground(p)
		b.confirm()
	b.select_tool("")
