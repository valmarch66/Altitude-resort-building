extends SceneTree
## Captures de l'hôtellerie (étape 8, lot G), portrait 390 × 844 (×2).
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_hotel.gd -- out.png SCENARIO
## SCENARIO : pills (village et pastilles d'occupation, après deux nuits), panel (panneau Hébergement),
##            marketing (panneau Marketing), report (bilan du soir).

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "res://out/hotel.png"
	var scenario: String = args[1] if args.size() > 1 else "pills"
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
	sim.economy.set_money(400000)
	_build_domain(main)
	var c: Vector2 = Heightfield.VILLAGE_CENTER * hf.scale()
	for w: Array in [[BuildingCatalog.PARKING, Vector2(42.0, 120.0), 1], [BuildingCatalog.PARKING, Vector2(-90.0, 120.0), 1],
			[BuildingCatalog.RESTAURANT, Vector2(-30.0, -84.0), 2], [BuildingCatalog.RENTAL, Vector2(42.0, -84.0), 1],
			[BuildingCatalog.HOTEL, Vector2(-80.0, 24.0), 3], [BuildingCatalog.CHALET, Vector2(-70.0, 60.0), 1],
			[BuildingCatalog.CHALET, Vector2(-40.0, 66.0), 2], [BuildingCatalog.RESIDENCE, Vector2(10.0, 40.0), 1],
			[BuildingCatalog.LUXURY_HOTEL, Vector2(60.0, 20.0), 1], [BuildingCatalog.SHOPS, Vector2(-30.0, -48.0), 1]]:
		var s: Building = village.find_spot(str(w[0]), c + (w[1] as Vector2) * hf.scale(), 0)
		if s != null:
			s.level = int(w[2])
			village.add_building(s)
	var lod: Array[Building] = sim.lodgings()
	if lod.size() > 1:
		sim.set_lodging_service(lod[0].id, "breakfast", true)
		sim.set_lodging_price(lod[lod.size() - 1].id, 150)   # luxe trop cher : moins rempli
	sim.launch_campaign("national")
	# Deux journées complètes, vite : de vraies nuits passées (pastilles colorées, séjours).
	var report: DayReport = main.get("day_report")
	for d: int in 2:
		main.call("set_speed", 3)
		var day0: int = sim.clock.day
		var t0: int = Time.get_ticks_msec()
		while sim.clock.day == day0 and Time.get_ticks_msec() - t0 < 120000:
			sim.step(30.0)
			await process_frame
			if report.is_open() and scenario != "report":
				report.call("_on_next")
		if report.is_open() and d == 0:
			report.call("_on_next")
	main.call("fast_forward_to", 11.0)
	main.call("set_speed", 0)
	var rig: CameraRig = main.get("rig")
	rig.yaw_deg = 0.0
	var focus: Vector2 = Vector2.ZERO
	for lb: Building in sim.lodgings():
		focus += lb.xz / float(sim.lodgings().size())
	for n: String in ["toast", "tutorial"]:
		var o: Object = main.get(n)
		if o is CanvasLayer:
			(o as CanvasLayer).visible = false
	rig.target = Vector3(focus.x, hf.height_at(focus.x, focus.y), focus.y)
	rig.distance = float(OS.get_environment("HOTEL_DIST")) if OS.get_environment("HOTEL_DIST") != "" else 260.0
	var panel: HotelPanel = main.get("hotel_panel")
	match scenario:
		"panel":
			panel.open_tab(HotelPanel.TAB_LODGING)
		"marketing":
			panel.open_tab(HotelPanel.TAB_MARKETING)
		"report":
			if not report.is_open() and not sim.economy.last_report.is_empty():
				report.show_report(sim.economy.last_report, {"stars": 1})
			report.call("_rebuild")
	for i: int in 40:
		await process_frame
	if scenario == "report":
		var sc: ScrollContainer = report.get("_scroll")
		sc.scroll_vertical = int(OS.get_environment("HOTEL_SCROLL")) if OS.get_environment("HOTEL_SCROLL") != "" else 2000
		for i: int in 5:
			await process_frame
	await RenderingServer.frame_post_draw
	var ov: Dictionary = sim.lodging_overview()
	print("HOTEL rate=%d%% beds=%d occupied=%d revenue=%d" % [int(ov["rate"]), int(ov["beds"]), int(ov["occupied"]), int(ov["revenue"])])
	for r: Dictionary in ov["rows"]:
		print("  %s : %d/%d lits = %d %% · nuit %d · recette %d" % [r["name"], r["occupied"], r["beds"], r["rate"], r["price"], r["revenue"]])
	print("REPORT ", sim.economy.last_report.get("revenue", {}), " basket ", sim.economy.last_report.get("basket", {}))
	print("PERF draw_calls=%d" % RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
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
