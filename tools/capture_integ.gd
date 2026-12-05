extends SceneTree
## Vérification d'intégration de bout en bout sur téléphone simulé (390×844 pt, ×2), avec capture.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_integ.gd -- out.png SCENARIO
## SCENARIO :
##   start    : la scène telle qu'au lancement ;
##   resort   : construit par le contrôleur 1 télésiège + 2 pistes + 2 bâtiments, simule ~1/2 journée,
##              puis joue quelques secondes à ×3 (skieurs, « +N » dorés, compteur) et cadre la station ;
##   village  : idem, puis ouvre l'outil Village (cartes) et pose un fantôme (type : INTEG_BUILDING, défaut école) ;
##   sheet    : idem, puis touche un bâtiment sans outil (fiche du bâtiment) ;
##   colors   : une piste de chaque couleur (téléski + verte, long téléski du secteur gauche + bleue, télésiège + rouge, télésiège + noire),
##              tracées par le contrôleur sur les repères du relief, vue d'ensemble de la station ;
##   far      : idem, vue lointaine (distance maximale).
##   many     : mêmes remontées, puis une piste tracée automatiquement depuis chaque départ libre (couleurs
##              en alternance) : vérifie l'absence de tresse (anti-tresse, jonctions) ;
##   zones    : une piste par couleur, Snowpark sur la verte et Stade sur la rouge, outil Pistes ouvert sur « Park » ;
##   focus    : idem, puis touche le télésiège central sans outil (sa chaîne en avant, le reste estompé).
##   lifts6   : étape 6, télécabine + téléphérique + tapis débutant (tout débloqué), vue sur les deux lignes ;
##   town6    : étape 6, nouveaux bâtiments du village (navettes, résidence, luxe, aquatique, après-ski,
##              magasin de sport, secours) + restaurant d'altitude près de la gare du haut, vue du village.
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
		if scenario == "lifts6" or scenario == "town6":
			_build_step6(main, scenario)
		elif scenario == "sites":
			_build_site(main)
		elif scenario == "raccord" or scenario == "liftup":
			_build_raccord(main, scenario == "liftup")
		elif scenario == "colors" or scenario == "far" or scenario == "many" or scenario == "focus" or scenario == "zones" or scenario == "snow":
			_build_colors(main, scenario == "many" or scenario == "focus")
			if scenario == "zones":
				_build_zones(main)
		else:
			_build_resort(main)
		if scenario == "queue" or scenario == "newpiste" or scenario == "liftsheet":
			# Étape 11 : vent fort sur le télésiège en marche lente (débit ÷ 2) : une file se forme.
			var qsim: ResortSim = main.get("sim")
			var qsa: SkiArea = main.get("ski_area")
			qsim.ops.base_kmh = float(OS.get_environment("INTEG_WIND")) if OS.get_environment("INTEG_WIND") != "" else 48.0
			qsim.ops.hourly.clear()
			for ql: Lift in qsa.lifts:
				ql.wind_slow = true
		# Heure visée atteinte après le jeu : avance jusqu'à 0,6 h avant, joue, puis pause et complète
		# (sous llvmpipe une image dure longtemps : jouer à ×2 dépassait l'heure, voire la journée).
		var target: float = float(OS.get_environment("INTEG_HOUR")) if OS.get_environment("INTEG_HOUR") != "" else 12.0
		main.call("fast_forward_to", target - 0.6)
		main.call("set_speed", 1)
		_frame_station(main, scenario)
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
		"snow":
			# Étape 6 : fin de saison sans neige, pistes fermées (grisées), canons sur la première, outil Canons.
			var ssim: ResortSim = main.get("sim")
			for i: int in ssim.snow.low.size():
				ssim.snow.low[i] = 5.0
				ssim.snow.high[i] = 60.0
			var sa3: SkiArea = main.get("ski_area")
			ssim.economy.set_money(ssim.economy.money + 50000)
			ssim.install_cannons(sa3.pistes[0].id)
			main.call("_refresh_snow_views")
			hud._tool_buttons[0].button_pressed = true
			for i: int in 10:
				await process_frame
			b.set_piste_color(BuildController.SNOW_CHOICE)
			if sa3.pistes.size() > 1:
				var pp: Piste = sa3.pistes[1]
				b.tap_ground(Vector2(pp.path[pp.path.size() / 2].x, pp.path[pp.path.size() / 2].z))
		"zones":
			hud._tool_buttons[0].button_pressed = true
			for i: int in 10:
				await process_frame
			b.set_piste_color(BuildController.ZONE_CHOICE)
		"raccord":
			hud._tool_buttons[0].button_pressed = true
			for i: int in 10:
				await process_frame
			_frame_station(main, scenario)
		"liftup":
			var sa4: SkiArea = main.get("ski_area")
			hud.clear_tool()
			b.select_tool("")
			b.focus_at(Vector2(sa4.lifts[0].top.x, sa4.lifts[0].top.z))
		"focus":
			var sa2: SkiArea = main.get("ski_area")
			if sa2.lifts.size() > 1:
				b.focus_at(Vector2(sa2.lifts[1].top.x, sa2.lifts[1].top.z))
		"queue", "newpiste", "liftsheet":
			# Étape 11 : chicane et pastille à la gare aval, fiche de la remontée (file, vent, confort).
			var qsa2: SkiArea = main.get("ski_area")
			var ql2: Lift = qsa2.lifts[0]
			var qrig: CameraRig = main.get("rig")
			hud.clear_tool()
			b.select_tool("")
			if scenario != "queue":
				b.open_lift_sheet(ql2.id)
			if scenario == "newpiste":
				b.lift_sheet.press("new_piste")
				for i: int in 60:
					await process_frame
			if scenario != "newpiste":
				var dd: Vector2 = Vector2(ql2.top.x - ql2.bottom.x, ql2.top.z - ql2.bottom.z).normalized()
				var back: float = 25.0 if scenario == "queue" else -70.0   # fiche ouverte : gare en haut de l'écran
				qrig.target = ql2.bottom + Vector3(-dd.y, 0.0, dd.x) * 10.0 + Vector3(dd.x, 0.0, dd.y) * back
				qrig.distance = float(OS.get_environment("INTEG_DIST")) if OS.get_environment("INTEG_DIST") != "" else (95.0 if scenario == "queue" else 150.0)
				qrig.yaw_deg = float(OS.get_environment("INTEG_YAW")) if OS.get_environment("INTEG_YAW") != "" else rad_to_deg(atan2(dd.x, dd.y)) + 200.0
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
	# d = mètres au-dessus du pied du versant (secteur central), side = décalage en x.
	var ax: Callable = func(d: float, side: float = 0.0) -> Vector2:
		return hf.fall_line(d) + Vector2(side, 0.0)
	var log: Array[String] = []
	# Démonstration : le télésiège est normalement débloqué par l'objectif « Premier téléski ».
	(main.get("progression") as Progression)._unlocked["lift_chair"] = true
	b.select_tool("lifts")
	b.set_lift_kind(Lift.Kind.CHAIR)
	b.tap_ground(ax.call(20.0, 40.0))
	b.tap_ground(ax.call(330.0, 40.0))
	log.append("télésiège=%d %s" % [b.confirm(), b.last_error])
	var pistes: Array = [
		[ax.call(330.0, 0.0), ax.call(210.0, -100.0), ax.call(20.0, -20.0)],
		[ax.call(330.0, 80.0), ax.call(210.0, 130.0), ax.call(20.0, 80.0)],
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


## Une piste de chaque couleur, sur les repères du relief (Heightfield.fall_line / suggest_run).
func _build_colors(main: Node, many: bool = false) -> void:
	# Secteurs achetables : la démonstration des quatre couleurs ouvre tout le domaine
	# (INTEG_DOMAIN=locked : garde les secteurs fermés, pour voir le voile et les panneaux).
	var dom: Domain = main.get("domain")
	if dom != null and OS.get_environment("INTEG_DOMAIN") != "locked":
		dom.open_all()
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	b.money = 400000
	(main.get("progression") as Progression)._unlocked["lift_chair"] = true
	var c: int = Heightfield.Lane.CENTER
	var r: int = Heightfield.Lane.RIGHT
	var up: Callable = func(d: float, side: float = 0.0, lane: int = Heightfield.Lane.CENTER) -> Vector2:
		return hf.fall_line(d, lane) + Vector2(side, 0.0)
	var log: Array[String] = []
	var lifts: Array = [
		[Lift.Kind.TBAR, up.call(20.0, -120.0, c), up.call(290.0, -120.0, c)],
		[Lift.Kind.CHAIR, up.call(20.0, 60.0, c), up.call(1500.0, 60.0, c)],
		[Lift.Kind.CHAIR, up.call(20.0, 170.0, c), up.call(1440.0, 0.0, r)],
		[Lift.Kind.TBAR, up.call(20.0, 0.0, Heightfield.Lane.LEFT), up.call(880.0, 0.0, Heightfield.Lane.LEFT)],
	]
	for l: Array in lifts:
		b.select_tool("lifts")
		b.set_lift_kind(int(l[0]))
		b.tap_ground(l[1])
		b.tap_ground(l[2])
		log.append("remontée=%d %s" % [b.confirm(), b.last_error])
	# Une piste par couleur, tracée automatiquement (comme le joueur : choix de la couleur, toucher un
	# départ de la remontée) : verte du téléski du village, bleue du téléski du secteur gauche, rouge du
	# télésiège central, noire du télésiège du secteur droit.
	var sa: SkiArea = main.get("ski_area")
	var plan: Array = [[Piste.Difficulty.GREEN, 0], [Piste.Difficulty.BLUE, 3], [Piste.Difficulty.RED, 1], [Piste.Difficulty.BLACK, 2]]
	for pl: Array in plan:
		if int(pl[1]) >= sa.lifts.size():
			continue
		var lift: Lift = sa.lifts[int(pl[1])]
		var id: int = 0
		var err: String = ""
		for sp: Vector2 in sa.start_points(lift):
			b.select_tool("pistes")
			b.set_piste_color(int(pl[0]))
			b.tap_ground(sp)
			err = b.last_error
			id = b.confirm()
			if id > 0:
				break
			b.cancel()
		var pi: Piste = sa.get_piste(id)
		log.append("piste=%d %s %s" % [id, Piste.difficulty_name(pi.difficulty) if pi != null else "-", err])
	if many:
		var t0: int = Time.get_ticks_msec()
		var n: int = 0
		for lift: Lift in sa.lifts:
			var sps: PackedVector2Array = sa.start_points(lift)
			for k: int in sps.size():
				if sa.piste_at_start(sps[k]) != null:
					continue
				for c2: int in 4:
					b.select_tool("pistes")
					b.set_piste_color((k + c2 + lift.id) % 4)
					b.tap_ground(sps[k])
					if b.confirm() > 0:
						n += 1
						break
					b.cancel()
		log.append("auto=%d en %d ms, total pistes=%d" % [n, Time.get_ticks_msec() - t0, sa.pistes.size()])
	b.select_tool("")
	print("CONSTRUIT ", log, " argent ", b.money)


## Étape 10 (sites, ALTITUDE_SITE=<id>) : une remontée par bande de difficulté du site (couloir suggéré)
## et une piste de la couleur tracée automatiquement depuis son départ.
func _build_site(main: Node) -> void:
	(main.get("domain") as Domain).open_all()
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	b.money = 3000000
	(main.get("progression") as Progression)._unlocked["lift_chair"] = true
	var sa: SkiArea = main.get("ski_area")
	var log: Array[String] = []
	for dif: int in 4:
		if not hf.has_band(dif):
			continue
		var band: Vector2 = hf.band(dif)
		var lane: int = hf.suggest_lane[dif]
		var side: float = 70.0 if dif % 2 == 0 else -70.0
		var lo: Vector2 = hf.fall_line(maxf(band.x - 40.0, 20.0), lane) + Vector2(side, 0.0)
		var hi: Vector2 = hf.fall_line(band.y + 30.0, lane) + Vector2(side, 0.0)
		b.select_tool("lifts")
		b.set_lift_kind(Lift.Kind.TBAR if dif == 0 else Lift.Kind.CHAIR)
		b.tap_ground(lo)
		b.tap_ground(hi)
		var lid: int = b.confirm()
		log.append("remontée %s=%d %s" % [Piste.difficulty_name(dif), lid, b.last_error])
		if lid <= 0:
			b.cancel()
			continue
		var lift: Lift = sa.lifts[sa.lifts.size() - 1]
		var id: int = 0
		for sp: Vector2 in sa.start_points(lift):
			b.select_tool("pistes")
			b.set_piste_color(dif)
			b.tap_ground(sp)
			id = b.confirm()
			if id > 0:
				break
			b.cancel()
		var pi: Piste = sa.get_piste(id)
		log.append("piste=%d %s" % [id, Piste.difficulty_name(pi.difficulty) if pi != null else "-"])
	b.select_tool("")
	if OS.get_environment("INTEG_WEATHER") == "sunny":   # vue lisible du relief (sans averse)
		(main.get("sim") as ResortSim).events.weather_today = ResortEvents.Weather.SUNNY
	print("SITE ", hf.site_id, " ", log)


## Étape 8 (raccord) : un télésiège, 6+ pistes tracées depuis son aire de départ, un embranchement ;
## liftup : en plus, télésiège amélioré (débrayable 6 places, moteur renforcé).
func _build_raccord(main: Node, upgrade: bool) -> void:
	var dom: Domain = main.get("domain")
	if dom != null:
		dom.open_all()
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	b.money = 3000000
	(main.get("progression") as Progression)._unlocked["lift_chair"] = true
	var top_d: float = Heightfield.difficulty_band(Piste.Difficulty.RED, Heightfield.Lane.CENTER).y - 130.0
	b.select_tool("lifts")
	b.set_lift_kind(Lift.Kind.CHAIR)
	b.tap_ground(hf.fall_line(20.0) + Vector2(60.0, 0.0))
	b.tap_ground(hf.fall_line(top_d) + Vector2(60.0, 0.0))
	var lid: int = b.confirm()
	var sa: SkiArea = main.get("ski_area")
	var l: Lift = sa.get_lift(lid)
	var log: Array[String] = ["télésiège=%d %s" % [lid, b.last_error]]
	if l == null:
		print("CONSTRUIT ", log)
		return
	var t: Vector2 = Vector2(l.top.x, l.top.z)
	var n: int = 0
	var br: int = 0
	for k: int in 12:
		if n >= 1 and br == 0:
			br = _raccord_branch(b, sa)
		if n >= 7:
			break
		for c: int in [1, 2, 3]:
			b.select_tool("pistes")
			b.set_piste_color(c)
			b.tap_ground(t + Vector2.from_angle(TAU * float(k) / 12.0) * 40.0)
			if b.confirm() > 0:
				n += 1
				break
			b.cancel()
	log.append("pistes de la gare=%d" % n)
	log.append("embranchement=%d (de %d)" % [br, sa.get_piste(br).branch_of if br > 0 else 0])
	if upgrade:
		log.append("amélioré %d %d %d" % [b.upgrade_lift(lid, "capacity"), b.upgrade_lift(lid, "capacity"), b.upgrade_lift(lid, "speed")])
	b.select_tool("")
	print("CONSTRUIT ", log)


## Embranchement : toucher une piste existante (à 25-50 % de sa longueur), puis une couleur.
func _raccord_branch(b: BuildController, sa: SkiArea) -> int:
	for p: Piste in sa.pistes.duplicate():
		for f: float in [0.4, 0.5, 0.3, 0.6]:
			var q: Vector3 = p.path[int(p.path.size() * f)]
			for c2: int in [1, 2, 3, 0]:
				b.select_tool("pistes")
				b.set_piste_color(c2)
				b.tap_ground(Vector2(q.x, q.z))
				var id: int = b.confirm()
				if id > 0 and sa.get_piste(id).branch_of != 0:
					return id
				print("embranchement refusé : ", b.last_error)
				b.cancel()
	return 0


## Étape 6 : nouvelles remontées (et bâtiments pour town6), tout débloqué, argent illimité.
func _build_step6(main: Node, scenario: String) -> void:
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	var village: Village = main.get("village")
	b.money = 2000000
	var prog: Progression = main.get("progression")
	for f: String in ObjectiveCatalog.LOCKABLE:
		prog._unlocked[f] = true
	var c: int = Heightfield.Lane.CENTER
	var up: Callable = func(d: float, side: float = 0.0, lane: int = Heightfield.Lane.CENTER) -> Vector2:
		return hf.fall_line(d, lane) + Vector2(side, 0.0)
	var log: Array[String] = []
	var lifts: Array = [
		[Lift.Kind.GONDOLA, up.call(20.0, 70.0, c), up.call(1400.0, 70.0, c)],
		[Lift.Kind.CABLE_CAR, up.call(20.0, 0.0, Heightfield.Lane.RIGHT), up.call(1900.0, 0.0, Heightfield.Lane.RIGHT)],
		[Lift.Kind.CARPET, up.call(20.0, -150.0, c), up.call(110.0, -150.0, c)],
	]
	for l: Array in lifts:
		b.select_tool("lifts")
		b.set_lift_kind(int(l[0]))
		b.tap_ground(l[1])
		b.tap_ground(l[2])
		log.append("remontée=%d %s" % [b.confirm(), b.last_error])
	if scenario == "town6":
		var c0: Vector2 = village.buildings[0].xz
		for t: String in [BuildingCatalog.SHUTTLE, BuildingCatalog.RESIDENCE, BuildingCatalog.LUXURY_HOTEL,
				BuildingCatalog.AQUATIC, BuildingCatalog.APRES_SKI, BuildingCatalog.SPORT_SHOP, BuildingCatalog.FIRST_AID]:
			var spot: Building = village.find_spot(t, VillageZones.target_for(hf, t, c0), 0)
			if spot != null:
				spot.level = 3
				log.append("%s=%d" % [t, village.add_building(spot)])
		var sa: SkiArea = main.get("ski_area")
		if not sa.lifts.is_empty():
			var top: Lift = sa.lifts[0]
			var dir: Vector2 = Vector2(top.top.x - top.bottom.x, top.top.z - top.bottom.z).normalized()
			for d: float in [40.0, 55.0, 70.0]:
				for side: float in [-1.0, 1.0]:
					var xz: Vector2 = Vector2(top.top.x, top.top.z) + dir.orthogonal() * side * d
					var alt: Building = Building.create(BuildingCatalog.ALTITUDE_RESTAURANT, xz, 0, 3)
					if village.add_building(alt) > 0:
						log.append("altitude=%d" % alt.id)
						break
				if village.count_type(BuildingCatalog.ALTITUDE_RESTAURANT) > 0:
					break
	b.select_tool("")
	print("CONSTRUIT ", log)


func _build_zones(main: Node) -> void:
	var b: BuildController = main.get("build")
	var sa: SkiArea = main.get("ski_area")
	for p: Piste in sa.pistes:
		var k: int = SpecialZone.Kind.SNOWPARK if p.difficulty <= Piste.Difficulty.BLUE else SpecialZone.Kind.GS_STADIUM
		if p.difficulty == Piste.Difficulty.BLACK or p.difficulty == Piste.Difficulty.BLUE:
			continue
		b.select_tool("pistes")
		b.set_piste_color(BuildController.ZONE_CHOICE + k)
		var q: Vector3 = p.path[p.path.size() / 2]
		b.tap_ground(Vector2(q.x, q.z))
		print("ZONE ", b.confirm(), " ", b.status().get("error", ""))
	b.select_tool("")


func _frame_station(main: Node, scenario: String = "") -> void:
	var rig: CameraRig = main.get("rig")
	var hf: Heightfield = main.get("heightfield")
	rig.yaw_deg = 10.0
	var sa6: SkiArea = main.get("ski_area")
	if (scenario == "lifts6" and sa6.lifts.size() >= 2) or (OS.get_environment("INTEG_LIFT") != "" and sa6.lifts.size() >= 1):
		# INTEG_LIFT : index de la remontée cadrée (0 télécabine, 1 téléphérique, 2 tapis), INTEG_T : point du câble.
		var li: int = clampi(int(OS.get_environment("INTEG_LIFT")) if OS.get_environment("INTEG_LIFT") != "" else 0, 0, sa6.lifts.size() - 1)
		var tt: float = float(OS.get_environment("INTEG_T")) if OS.get_environment("INTEG_T") != "" else 0.97
		var a: Vector3 = sa6.lifts[li].point_on_cable(tt)
		if OS.get_environment("INTEG_LIFT") == "both":   # milieu entre télécabine et téléphérique
			a = sa6.lifts[0].point_on_cable(tt).lerp(sa6.lifts[1].point_on_cable(tt), 0.5)
		rig.target = Vector3(a.x, hf.height_at(a.x, a.z), a.z)
		rig.distance = float(OS.get_environment("INTEG_DIST")) if OS.get_environment("INTEG_DIST") != "" else 120.0
		rig.yaw_deg = float(OS.get_environment("INTEG_YAW")) if OS.get_environment("INTEG_YAW") != "" else 200.0
		return
	if scenario == "raccord" or scenario == "liftup":
		var lr: Lift = sa6.lifts[0]
		var tp: Vector3 = lr.top if scenario == "raccord" else lr.point_on_cable(0.93)
		rig.target = Vector3(tp.x, hf.height_at(tp.x, tp.z), tp.z) + (Vector3(0.0, 0.0, 200.0) if scenario == "raccord" else Vector3.ZERO)
		rig.distance = float(OS.get_environment("INTEG_DIST")) if OS.get_environment("INTEG_DIST") != "" else (560.0 if scenario == "raccord" else 70.0)
		rig.yaw_deg = 0.0 if scenario == "raccord" else 160.0
		return
	if scenario == "town6":
		# Cadré sur les nouveaux bâtiments du village (barycentre des bâtiments de l'étape 6, hors montagne).
		var vc: Vector2 = Vector2.ZERO
		var nb: int = 0
		for bb: Building in (main.get("village") as Village).buildings:
			if bb.id >= 6 and BuildingCatalog.site_of(bb.type_id) == "":
				vc += bb.xz
				nb += 1
		vc = vc / float(maxi(nb, 1))
		if OS.get_environment("INTEG_TYPE") != "":   # cadre un bâtiment précis (ex. luxury_hotel)
			for bb2: Building in (main.get("village") as Village).buildings:
				if bb2.type_id == OS.get_environment("INTEG_TYPE"):
					vc = bb2.xz
		rig.target = Vector3(vc.x, hf.height_at(vc.x, vc.y), vc.y)
		rig.distance = float(OS.get_environment("INTEG_DIST")) if OS.get_environment("INTEG_DIST") != "" else 300.0
		rig.yaw_deg = float(OS.get_environment("INTEG_YAW")) if OS.get_environment("INTEG_YAW") != "" else 10.0
		return
	if scenario == "sites":
		var cs: Vector2 = hf.fall_line(1000.0)
		rig.target = Vector3(cs.x, hf.height_at(cs.x, cs.y), cs.y)
		rig.distance = float(OS.get_environment("INTEG_DIST")) if OS.get_environment("INTEG_DIST") != "" else 2000.0
		rig.yaw_deg = float(OS.get_environment("INTEG_YAW")) if OS.get_environment("INTEG_YAW") != "" else 8.0
		return
	if scenario == "colors" or scenario == "far" or scenario == "many" or scenario == "focus":
		var c: Vector2 = hf.fall_line(780.0) + Vector2(150.0, 0.0)
		rig.target = Vector3(c.x, hf.height_at(c.x, c.y), c.y)
		rig.distance = rig.max_distance if scenario == "far" else 1500.0
		rig.yaw_deg = 0.0
		if scenario == "many" or scenario == "focus":
			rig.distance = 1250.0
			rig.yaw_deg = 12.0
		if OS.get_environment("INTEG_DIST") != "":   # ex. 800 : noms de pistes visibles (< 950 m)
			rig.distance = float(OS.get_environment("INTEG_DIST"))
		return
	if scenario == "zones":
		var zs: Array[Dictionary] = (main.get("ski_area") as SkiArea).special_zones()
		if not zs.is_empty():
			rig.target = zs[zs.size() - 1]["center"]
			rig.distance = 330.0
			rig.yaw_deg = 20.0
			return
	var p: Vector2 = hf.fall_line(330.0)
	rig.target = Vector3(p.x, hf.height_at(p.x, p.y), p.y)
	rig.distance = 520.0
