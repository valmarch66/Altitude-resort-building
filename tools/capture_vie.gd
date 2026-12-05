extends SceneTree
## Captures du lot « vie » (étape 9) sur téléphone simulé portrait (390×844 pt, ×2), partie avancée chargée
## (tests/fixtures/save_v1_advanced.json).
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_vie.gd -- out.png SCENARIO
## SCENARIO : snow (neige fraîche, 11 h) · groom (dameuses, ~18 h 30, damage complet) · sled (base motoneige,
## 15 h 30) · sled_night (convoi aux phares, 17 h 45) · sunny (grand beau, 11 h).
## VIE_DIST : distance de caméra.

var main: Node


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/vie.png"
	var scenario: String = args[1] if args.size() > 1 else "snow"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2")
	OS.set_environment("ALTITUDE_TITLE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_size(px)
	root.size = px
	await _frames(3)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	# Emplacement de sauvegarde à part (jamais la vraie partie de user://) : la carrière y lit la fixture.
	GameSession.base_dir = "user://vie_capture/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GameSession.base_dir))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/save_v1_advanced.json"),
			ProjectSettings.globalize_path(GameSession.current_save_path()))
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	await _frames(5)
	main.set("save_path", "")
	var tut: Tutorial = main.get("tutorial")
	if tut != null:
		tut.skip()
	var sim: ResortSim = main.get("sim")
	var area: SkiArea = main.get("ski_area")
	var rig: CameraRig = main.get("rig")
	var atmo: Atmosphere = main.get("atmosphere")
	var hf: Heightfield = main.get("heightfield")
	var c: Vector3 = Vector3.ZERO
	for l: Lift in area.lifts:
		c += (l.top + l.bottom) * 0.5
	c /= maxf(1.0, float(area.lifts.size()))
	var dist: float = float(OS.get_environment("VIE_DIST")) if OS.get_environment("VIE_DIST") != "" else 520.0
	var hour: float = 11.0
	var night_p: float = -1.0
	sim.events.weather_today = ResortEvents.Weather.SUNNY
	match scenario:
		"snow":
			sim.events.weather_today = ResortEvents.Weather.FRESH_SNOW
			dist = float(OS.get_environment("VIE_DIST")) if OS.get_environment("VIE_DIST") != "" else 380.0
		"groom":
			sim.staff.set_grooming(ResortStaff.Grooming.FULL)
			night_p = float(OS.get_environment("VIE_NIGHT")) if OS.get_environment("VIE_NIGHT") != "" else 0.0   # 0 : horloge à 18 h 30
		"sled", "sled_night":
			hour = 15.5 if scenario == "sled" else 17.6
			var v: Village = main.get("village")
			var br: Rect2 = v.buildable_rect()
			var b: Building = v.find_spot(BuildingCatalog.SNOWMOBILE, Vector2(br.position.x + br.size.x * 0.25, br.position.y - 70.0), 0)
			if b == null:
				b = v.find_spot(BuildingCatalog.SNOWMOBILE, Vector2(br.end.x + 70.0, br.get_center().y), 0)
			if b != null:
				b.level = 3
				v.add_building(b)
				c = Vector3(b.xz.x, hf.height_at(b.xz.x, b.xz.y), b.xz.y) + Vector3(0, 0, 25.0)
				dist = float(OS.get_environment("VIE_DIST")) if OS.get_environment("VIE_DIST") != "" else 230.0
			print("BASE ", b.xz if b != null else "aucune place")
	var guard: int = 0
	var weather: int = sim.events.weather_today
	# Partie chargée en fin de journée : on passe au matin suivant (la météo du jour est réimposée ensuite).
	while (sim.clock.is_night() or sim.clock.minute_of_day() > int(hour * 60.0)) and guard < 80000:
		sim.step(1.0)
		guard += 1
	sim.events.weather_today = weather
	while sim.clock.minute_of_day() < int(hour * 60.0) and guard < 40000:
		sim.step(1.0)
		guard += 1
	if night_p >= 0.0:
		while not sim.clock.is_night() and guard < 80000:
			sim.step(1.0)
			guard += 1
		var span: float = 1440.0 + GameClock.DAY_START - GameClock.DAY_END
		sim.clock.minutes = GameClock.DAY_END + span * night_p if night_p > 0.0 else 18.5 * 60.0
	main.call("set_speed", 0)
	var dr: Node = main.get("day_report")
	if dr != null and dr.has_method("hide_report"):
		dr.call("hide_report")
	rig.focus_on(c, dist, 0.0)
	rig.yaw_deg = float(OS.get_environment("VIE_YAW")) if OS.get_environment("VIE_YAW") != "" else 10.0
	await _frames(10)
	atmo.settle_weather()
	if scenario == "groom":
		await _frames(5)
		var gp: Vector3 = (main.get("groomer_view") as GroomerView).first_position()
		if gp.is_finite():
			rig.focus_on(gp, float(OS.get_environment("VIE_DIST")) if OS.get_environment("VIE_DIST") != "" else 140.0, 0.0)
	await _frames(60)
	var gv: GroomerView = main.get("groomer_view")
	var sv: SnowmobileView = main.get("snowmobile_view")
	print("VIE heure=%.2f meteo=%d dameuses=%d motoneiges=%d" % [atmo.hour, sim.events.weather_today,
			gv.active_count(), sv.moving_count()])
	var toast: Object = main.get("toast")
	if toast != null:
		toast.set("visible", false)   # bandeau « mise à jour » de la fixture v1 : hors sujet ici
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.current_save_path()))
	quit()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
