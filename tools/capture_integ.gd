extends SceneTree
## Vérification d'intégration de bout en bout sur téléphone simulé (390×844 pt, ×2), avec capture.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_integ.gd -- out.png SCENARIO
## SCENARIO :
##   start    : la scène telle qu'au lancement ;
##   resort   : construit par le contrôleur 1 télésiège + 2 pistes + 2 bâtiments, simule ~1/2 journée,
##              puis joue quelques secondes à ×3 (skieurs, « +N » dorés, compteur) et cadre la station ;
##   village  : idem, puis ouvre l'outil Village (cartes) et pose un fantôme (type : INTEG_BUILDING, défaut école) ;
##   sheet    : idem, puis touche un bâtiment sans outil (fiche du bâtiment).
## Imprime « PERF draw_calls=… primitives=… » (vue station) et l'état de la station.

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "res://out/integ.png"
	var scenario: String = args[1] if args.size() > 1 else "resort"
	var sc: float = 2.0
	OS.set_environment("ALTITUDE_SCREEN_SCALE", str(sc))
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
	# Neige (SnowSurface) : tant que TerrainView.make_material() ne la renvoie pas encore (intégration
	# chez le propriétaire du relief), la capture l'applique elle-même au relief et au décor.
	# INTEG_SNOW=off : rendu d'origine (captures « avant »).
	if OS.get_environment("INTEG_SNOW") != "off":
		for n: Node in main.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			var is_relief: bool = mi is TerrainView or mi is BackdropView
			if is_relief and mi.mesh != null and not (mi.mesh.surface_get_material(0) is ShaderMaterial):
				mi.material_override = SnowSurface.terrain_material()
	if scenario.begins_with("tuto"):
		await _tutorial_flow(main, scenario)
	elif scenario != "start":
		_build_resort(main)
		# Heure visée atteinte après le jeu : avance jusqu'à 0,6 h avant, joue, puis pause et complète
		# (sous llvmpipe une image dure longtemps : jouer à ×2 dépassait l'heure, voire la journée).
		var target: float = float(OS.get_environment("INTEG_HOUR")) if OS.get_environment("INTEG_HOUR") != "" else 12.0
		main.call("fast_forward_to", target - 0.6)
		main.call("set_speed", 1)
		_frame_station(main)
		for i: int in 150:   # ~ quelques secondes de jeu : recettes, textes flottants, compteur
			await process_frame
		main.call("set_speed", 0)
		main.call("fast_forward_to", target)
	var b: BuildController = main.get("build")
	var hud: Hud = main.get("hud")
	var village: Village = main.get("village")
	match scenario:
		"village":
			hud._tool_buttons[2].button_pressed = true
			for i: int in 10:
				await process_frame
			var want: String = OS.get_environment("INTEG_BUILDING") if OS.get_environment("INTEG_BUILDING") != "" else BuildingCatalog.SCHOOL
			b.select_building_type(want)
			var spot: Building = village.find_spot(want, village.buildings[0].xz + Vector2(0.0, 40.0), 0)
			if spot != null:
				b.tap_ground(spot.xz)
		"evening":
			main.call("fast_forward_to", 17.6)
			print("SOIR vitesse=%d bilan_ouvert=%s jours=%d" % [int(main.get("speed")), str((main.get("day_report") as DayReport).is_open()), int(main.get("days_completed"))])
		"sheet":
			hud.clear_tool()
			b.select_tool("")
			b.tap_ground(village.buildings[0].xz)
	for i: int in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var sim: ResortSim = main.get("sim")
	print("PERF %s draw_calls=%d primitives=%d" % [scenario,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("ETAT jour=%d heure=%s argent=%d présents=%d visiteurs_jour=%d étoiles=%d bâtiments=%d skieurs_visibles=%d textes=%d" % [
		sim.clock.day, sim.clock.label(), sim.economy.money, sim.present(), sim.visitors_today(), (main.get("progression") as Progression).tier(),
		village.buildings.size(), (main.get("skier_view") as SkierView).visible_count(),
		(main.get("floating") as FloatingText).shown_count])
	root.get_viewport().get_texture().get_image().save_png(out)
	print("capture ", out)
	quit()


## Démarrage neuf : bulle 1 → « C'est parti » → Remontées → (tuto1 : capture de la bulle « téléski »)
## → téléski posé près du village → (tuto2 : objectif atteint, bulle suivante).
func _tutorial_flow(main: Node, scenario: String) -> void:
	var tut: Tutorial = main.get("tutorial")
	var hud: Hud = main.get("hud")
	var b: BuildController = main.get("build")
	var village: Village = main.get("village")
	tut.notify("next")
	hud._tool_buttons[1].button_pressed = true
	for i: int in 20:
		await process_frame
	print("TUTO étape ", tut.current_id())
	if scenario == "tuto1":
		return
	var z: Rect2 = village.buildable_rect()
	var bottom: Vector2 = Vector2(z.get_center().x, z.position.y - 25.0)
	b.tap_ground(bottom)
	b.tap_ground(bottom + Vector2(0.0, -320.0))
	print("TUTO téléski=%d %s" % [b.confirm(), b.last_error])
	for i: int in 25:
		await process_frame
	var prog: Progression = main.get("progression")
	print("TUTO étape ", tut.current_id(), " objectif ", prog.current().get("id", ""), " faits ", prog.done_count(),
		" argent ", b.money, " indice « ", prog.hint_text(), " »")


func _build_resort(main: Node) -> void:
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	var s: float = hf.world_size()
	var ax: Callable = func(v: float, du: float = 0.0) -> Vector2:
		return Vector2((Heightfield.combe_axis_u(v) + du) * s, v * s)
	var log: Array[String] = []
	# Démonstration : le télésiège est normalement débloqué par l'objectif « Premier téléski ».
	(main.get("progression") as Progression)._unlocked["lift_chair"] = true
	b.select_tool("lifts")
	b.set_lift_kind(Lift.Kind.CHAIR)
	b.tap_ground(ax.call(0.80, 0.02))
	b.tap_ground(ax.call(0.64, 0.02))
	log.append("télésiège=%d %s" % [b.confirm(), b.last_error])
	var pistes: Array = [
		[ax.call(0.64, 0.0), ax.call(0.70, -0.05), ax.call(0.80, -0.01)],
		[ax.call(0.64, 0.04), ax.call(0.70, 0.07), ax.call(0.80, 0.04)],
	]
	for pts: Array in pistes:
		b.select_tool("pistes")
		for p: Vector2 in pts:
			b.tap_ground(p)
		var err: String = b.last_error
		log.append("piste=%d %s" % [b.confirm(), err])
	var village: Village = main.get("village")
	b.select_tool("village")
	for t: String in [BuildingCatalog.RENTAL, BuildingCatalog.SCHOOL]:
		b.select_building_type(t)
		var spot: Building = village.find_spot(t, village.buildings[0].xz + Vector2(-30.0, 20.0), 0)
		if spot != null:
			b.tap_ground(spot.xz)
		log.append("%s=%d %s" % [t, b.confirm(), b.last_error])
	b.select_tool("")
	print("CONSTRUIT ", log, " argent ", b.money)


func _frame_station(main: Node) -> void:
	var rig: CameraRig = main.get("rig")
	var hf: Heightfield = main.get("heightfield")
	var s: float = hf.world_size()
	var z: float = s * 0.74
	var x: float = Heightfield.combe_axis_u(0.74) * s
	# INTEG_DIST : distance caméra (m) ; < 300 = vue proche, cadrée sur le bas des pistes et la gare aval.
	var dist: float = float(OS.get_environment("INTEG_DIST")) if OS.get_environment("INTEG_DIST") != "" else 520.0
	if dist < 300.0:
		z = s * 0.77
		x = Heightfield.combe_axis_u(0.77) * s
	rig.target = Vector3(x, hf.height_at(x, z), z)
	rig.distance = dist
	rig.yaw_deg = 10.0
