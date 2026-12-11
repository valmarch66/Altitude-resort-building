extends SceneTree
## Captures du lot R (étape 11, immersion) : partie avancée chargée (tests/fixtures/save_v1_advanced.json),
## téléphone portrait 390×844 pt ×2.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_immersion.gd -- out.png SCENARIO
## SCENARIO : ride (montée en télésiège, 11 h) · ride_gondola (télécabine) · walkers (piétons, 16 h 30) ·
## night (lumières du soir, nuit tombée) · fireworks (feu d'artifice d'un soir d'événement).
## IMM_T : secondes de montée avant la capture (ride).
## Étape 14 (lot X, réalisme) : village_day (village, 11 h) · village_evening (village, soir tombant) ·
## wide (vue large de la montagne, 10 h). IMM_HOUR / IMM_DIST remplacent l'heure et la distance.

var main: Node


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/imm.png"
	var scenario: String = args[1] if args.size() > 1 else "ride"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2")
	OS.set_environment("ALTITUDE_TITLE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_size(px)
	root.size = px
	await _frames(3)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	GameSession.base_dir = "user://imm_capture/"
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
	sim.events.weather_today = ResortEvents.Weather.SUNNY
	var hour: float = 11.0
	var night: bool = false
	match scenario:
		"walkers":
			hour = 16.6
		"night", "fireworks":
			night = true
		"village_evening":
			hour = 17.4
		"wide":
			hour = 10.0
	if OS.get_environment("IMM_HOUR") != "":
		hour = float(OS.get_environment("IMM_HOUR"))
	var guard: int = 0
	while (sim.clock.is_night() or sim.clock.minute_of_day() > int(hour * 60.0)) and guard < 80000:
		sim.step(1.0)
		guard += 1
	sim.events.weather_today = ResortEvents.Weather.SUNNY
	while sim.clock.minute_of_day() < int(hour * 60.0) and guard < 40000:
		sim.step(1.0)
		guard += 1
	if night:
		while not sim.clock.is_night() and guard < 80000:
			sim.step(1.0)
			guard += 1
		sim.clock.minutes = GameClock.DAY_END + 90.0
	main.call("set_speed", 0)
	var dr: Node = main.get("day_report")
	if dr != null and dr.has_method("hide_report"):
		dr.call("hide_report")
	var toast: Object = main.get("toast")
	if toast != null:
		toast.set("visible", false)
	var vp: Vector3 = sim.village_point()
	var vr: Rect2 = hf.village_rect()
	var vc: Vector3 = Vector3(vr.get_center().x, 0.0, vr.get_center().y)
	vc.y = hf.height_at(vc.x, vc.z)
	rig.yaw_deg = 10.0
	if scenario == "fireworks":
		(main.find_child("Fireworks", true, false) as FireworksView).force = true
		rig.focus_on(vc + Vector3(0, 150, -40), 330.0, 0.0)
	elif scenario == "walkers":
		rig.focus_on(vc, 170.0, 0.0)
	elif scenario == "night":
		rig.focus_on(vc, 260.0, 0.0)
	elif scenario.begins_with("village"):
		var vd: float = float(OS.get_environment("IMM_DIST")) if OS.get_environment("IMM_DIST") != "" else 240.0
		rig.focus_on(vc, vd, 0.0)
	elif scenario == "wide":
		var wd: float = float(OS.get_environment("IMM_DIST")) if OS.get_environment("IMM_DIST") != "" else 1500.0
		rig.focus_on(vc + Vector3(0, 250, -500), wd, 0.0)
	await _frames(10)
	atmo.settle_weather()
	if scenario.begins_with("ride"):
		var want: int = Lift.Kind.GONDOLA if scenario == "ride_gondola" else Lift.Kind.CHAIR
		var pick: Lift = null
		for l: Lift in area.lifts:
			if l.kind == want and (pick == null or l.seats() * 1000.0 + l.rise > pick.seats() * 1000.0 + pick.rise):
				pick = l
		if pick == null:
			for l2: Lift in area.lifts:
				if RideView.can_ride(l2.kind):
					pick = l2
		var rv: RideView = main.get("ride_view")
		print("RIDE lift=%s ok=%s" % [pick.name if pick != null else "-", rv.start(pick.id) if pick != null else false])
		var secs: float = float(OS.get_environment("IMM_T")) if OS.get_environment("IMM_T") != "" else 14.0
		var t0: int = Time.get_ticks_msec()
		while float(Time.get_ticks_msec() - t0) / 1000.0 < secs:
			await process_frame
	else:
		await _frames(90)
	var pv: PedestrianView = main.find_child("Pedestrians", true, false) as PedestrianView
	var nl: NightLights = main.find_child("NightLights", true, false) as NightLights
	print("IMM heure=%.2f pietons=%d halos=%d" % [atmo.hour, pv.visible_walkers, nl.halo_count])
	var smoke: ChimneySmoke = main.find_child("ChimneySmoke", true, false) as ChimneySmoke
	var tot: int = 0
	var nv: int = 0
	for bv: Node in main.find_children("*", "BuildingView", true, false):
		tot += (bv as BuildingView).smoke_points.size()
		nv += 1
	print("IMM cheminees=%d (vues %d, points %d)" % [smoke.chimney_count if smoke != null else -1, nv, tot])
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.current_save_path()))
	quit()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
