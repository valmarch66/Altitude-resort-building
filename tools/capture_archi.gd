extends SceneTree
## Captures de l'étape 12 (architecture) : nouveaux bâtiments, personnalisation, hôtels à étoiles.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_archi.gd -- out.png SCENARIO
## SCENARIO : village (vue du village enrichi), hotels (gros plan des hôtels), sheet (fiche : Personnaliser),
##            panel (panneau Hébergement d'un palace). Variables : ARCHI_DIST, ARCHI_YAW, ARCHI_PITCH.

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "res://out/archi.png"
	var scenario: String = args[1] if args.size() > 1 else "village"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2")
	OS.set_environment("ALTITUDE_SAVE", "off")
	OS.set_environment("ALTITUDE_DOMAIN", "open")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_position(Vector2i.ZERO)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.get("hotel_panel") == null:
		await process_frame
	var ins: Vector4 = Vector4(0.0, 47.0, 0.0, 34.0)
	(main.get("hud") as Hud).simulated_safe_insets = ins
	(main.get("build_bar") as BuildBar).simulated_safe_insets = ins
	(main.get("hud") as Hud).call("_relayout")
	(main.get("build_bar") as BuildBar).call("_relayout")
	for n: Node in main.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if (mi is TerrainView or mi is BackdropView) and mi.mesh != null and not (mi.mesh.surface_get_material(0) is ShaderMaterial):
			mi.material_override = SnowSurface.terrain_material()
	var village: Village = main.get("village")
	var hf: Heightfield = main.get("heightfield")
	var sim: ResortSim = main.get("sim")
	sim.economy.set_money(5000000)
	var c: Vector2 = Heightfield.VILLAGE_CENTER * hf.scale()
	# [type, décalage, niveau, personnalisation]
	var plan: Array = [
		[BuildingCatalog.HOTEL_GRAND, Vector2(-60.0, 30.0), 3, {"stars": 6, "floors": 1, "amen": ["restaurant", "spa", "pool", "valet", "ski_in"]}],
		[BuildingCatalog.HOTEL_LODGE, Vector2(10.0, 30.0), 2, {"stars": 4, "amen": ["restaurant", "spa"], "terrace": true}],
		[BuildingCatalog.HOTEL_BOUTIQUE, Vector2(-30.0, 60.0), 3, {"style": "savoyard", "shutter": 2}],
		[BuildingCatalog.CHALET_LUXURY, Vector2(30.0, 62.0), 3, {"roof": "slate"}],
		[BuildingCatalog.CHALET_FAMILY, Vector2(-70.0, 70.0), 2, {"facade": "wood", "fcolor": 2, "shutter": 3, "balcony": true}],
		[BuildingCatalog.CHALET, Vector2(-90.0, 50.0), 2, {"style": "contemporary", "roof": "metal", "floors": 1}],
		[BuildingCatalog.APARTMENTS, Vector2(70.0, 30.0), 2, {"facade": "render", "fcolor": 1}],
		[BuildingCatalog.SECOND_HOME, Vector2(60.0, 66.0), 2, {}],
		[BuildingCatalog.TOWN_HALL, Vector2(-30.0, -60.0), 3, {}],
		[BuildingCatalog.BISTRO, Vector2(20.0, -60.0), 2, {"terrace": true}],
		[BuildingCatalog.BAKERY, Vector2(44.0, -60.0), 2, {}],
		[BuildingCatalog.BOUTIQUE, Vector2(-66.0, -60.0), 3, {"standing": "prestige"}],
		[BuildingCatalog.GOURMET, Vector2(-30.0, -96.0), 2, {}],
		[BuildingCatalog.POLICE, Vector2(70.0, -60.0), 2, {}],
		[BuildingCatalog.BUS_STATION, Vector2(-40.0, 126.0), 2, {}],
		[BuildingCatalog.PARKING_COVERED, Vector2(40.0, 130.0), 2, {}],
		[BuildingCatalog.ICE_RINK, Vector2(120.0, 30.0), 2, {}],
		[BuildingCatalog.POOL, Vector2(110.0, 70.0), 3, {}],
	]
	var ids: Array[int] = []
	for w: Array in plan:
		var s: Building = village.find_spot(str(w[0]), c + (w[1] as Vector2) * hf.scale(), 0)
		if s == null:
			print("pas de place : ", w[0])
			continue
		s.level = int(w[2])
		s.custom = (w[3] as Dictionary).duplicate(true)
		if village.add_building(s) > 0:
			ids.append(s.id)
	sim.hotel.reputation[str(ids[0])] = 82.0
	main.call("fast_forward_to", 11.0 if scenario != "night" else 19.5)
	main.call("set_speed", 0)
	for n: String in ["toast", "tutorial"]:
		var o: Object = main.get(n)
		if o is CanvasLayer:
			(o as CanvasLayer).visible = false
	var rig: CameraRig = main.get("rig")
	var focus: Vector2 = c + Vector2(0.0, 30.0) * hf.scale()
	var dist: float = 330.0
	match scenario:
		"hotels", "night", "sheet":
			var g: Building = village.get_building(ids[0])
			focus = g.xz + Vector2(30.0, 10.0)
			dist = 150.0
		"panel":
			dist = 300.0
	rig.yaw_deg = float(OS.get_environment("ARCHI_YAW")) if OS.get_environment("ARCHI_YAW") != "" else 0.0
	if OS.get_environment("ARCHI_PITCH") != "":
		rig.set("pitch_deg", float(OS.get_environment("ARCHI_PITCH")))
	rig.target = Vector3(focus.x, hf.height_at(focus.x, focus.y), focus.y)
	rig.distance = float(OS.get_environment("ARCHI_DIST")) if OS.get_environment("ARCHI_DIST") != "" else dist
	var b: BuildController = main.get("build")
	match scenario:
		"sheet":
			b.open_sheet(ids[5])
			var sh: BuildingSheet = main.get("sheet")
			sh.set("_custom_open", true)
			sh.set("_pending", ["roof", "slate"])
			sh.call("_fill")
			sh.call("_place")
		"panel":
			(main.get("hotel_panel") as HotelPanel).open_tab(HotelPanel.TAB_LODGING, ids[0])
	for i: int in 60:
		await process_frame
	if scenario == "panel":
		var sc: ScrollContainer = (main.get("hotel_panel") as HotelPanel).get("_scroll")
		if sc != null:
			sc.scroll_vertical = 900
		for i: int in 5:
			await process_frame
	await RenderingServer.frame_post_draw
	for r: Dictionary in sim.lodging_overview()["rows"]:
		print("  %s : %d lits · %d★ · nuit %d · personnel %d · %s" % [r["name"], r["beds"], r["stars"], r["price"], r["staff"], r["clientele"]])
	print("PERF draw_calls=%d" % RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	root.get_viewport().get_texture().get_image().save_png(out)
	print("capture ", out)
	quit()
