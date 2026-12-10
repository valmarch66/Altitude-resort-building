extends SceneTree
## Captures du lot U (étape 13, gameplay) : partie avancée chargée (tests/fixtures/save_v1_advanced.json),
## téléphone portrait 390×844 pt ×2.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_gameplay.gd -- out.png SCENARIO
## SCENARIO : drive (dameuse pilotée, pilote automatique) · drive_result · heli (secours en vol) · sos (blessé
## signalé) · race (course au stade) · ranking (classement) · activities (feuille Activités) · world (carte du monde).

var main: Node


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/gp.png"
	var scenario: String = args[1] if args.size() > 1 else "drive"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2")
	OS.set_environment("ALTITUDE_TITLE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_size(px)
	root.size = px
	await _frames(3)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	GameSession.base_dir = "user://gp_capture/"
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
	var hub: GameplayHub = main.get("gameplay")
	sim.economy.set_money(400000)
	var evening: bool = scenario.begins_with("drive")
	var hour: float = 12.0
	var guard: int = 0
	while (sim.clock.is_night() or sim.clock.minute_of_day() > int(hour * 60.0)) and guard < 80000:
		sim.step(1.0)
		guard += 1
	while sim.clock.minute_of_day() < int(hour * 60.0) and guard < 40000:
		sim.step(1.0)
		guard += 1
	if evening:
		while not sim.clock.is_night() and guard < 80000:
			sim.step(1.0)
			guard += 1
	main.call("set_speed", 0 if evening else 1)
	var dr: DayReport = main.get("day_report")
	if dr != null and not evening:
		dr.hide_report()
	var toast: RewardToast = main.get("toast")
	await _frames(10)
	match scenario:
		"drive", "drive_result":
			var worst: Piste = null
			for p: Piste in sim.linked_pistes():
				if worst == null or p.path.size() > worst.path.size():
					worst = p
			dr.hide_report()
			hub.start_drive(worst.id)
			var t0: int = Time.get_ticks_msec()
			var secs: float = 9.0 if scenario == "drive" else 4.0
			while float(Time.get_ticks_msec() - t0) / 1000.0 < secs:
				var d: GroomerDrive = hub.get("_drive")
				var i: int = mini(d.nearest_index() + 3, d.path.size() - 1)
				var to: Vector2 = Vector2(d.path[i].x, d.path[i].z) - d.pos
				var diff: float = wrapf(atan2(to.x, to.y) - d.heading, -PI, PI)
				d.step(1.0 / 60.0, Vector2(clampf(-diff * 2.0, -1.0, 1.0), 1.0))
				await process_frame
			if scenario == "drive_result":
				hub.call("_finish_drive")
				await _frames(20)
		"heli", "sos":
			var ps: Array[Piste] = sim.linked_pistes()
			var p2: Piste = ps[ps.size() - 1]
			var at: Vector3 = p2.path[p2.path.size() / 2]
			hub.state.heli.add_incident(at, p2.name, sim.clock.minutes)
			rig.focus_on(at, 520.0, 0.0)
			await _frames(30)
			if scenario == "heli":
				hub.state.heli.build_pad(sim.village_point() + Vector3(60, 0, -40), sim.economy)
				hub.dispatch_rescue()
				for k: int in 400:
					hub.state.heli.advance(0.05, sim.clock.minutes, sim.economy)
					if hub.state.heli.flight == HelicopterOps.Flight.OUTBOUND and hub.state.heli.cruise_lift() > 0.85:
						break
				rig.focus_on(hub.state.heli.heli_pos, 260.0, 0.0)
				main.call("set_speed", 0)
				await _frames(30)
		"race", "ranking":
			if area.zones.is_empty() or area.zones.filter(func(z: SpecialZone) -> bool: return z.kind == SpecialZone.Kind.GS_STADIUM).is_empty():
				for p3: Piste in area.pistes:
					var z: SpecialZone = SpecialZone.create(SpecialZone.Kind.GS_STADIUM, p3, Vector2(p3.path[p3.path.size() / 2].x, p3.path[p3.path.size() / 2].z))
					if z.is_valid():
						area.add_zone(z)
						break
			await _frames(5)
			hub.start_race(false)
			var t1: int = Time.get_ticks_msec()
			while float(Time.get_ticks_msec() - t1) / 1000.0 < 4.0 and hub.race_view.running:
				await process_frame
			if scenario == "ranking":
				hub.race_view.stop()
				hub.call("_on_race_finished")
			await _frames(20)
		"activities":
			hub.state.missions.today[0]["done"] = true
			hub.activities.open_panel()
			await _frames(30)
		"world":
			main.call("open_group_map")
			await _frames(5)
			var gm: GroupMap = main.get("group_map")
			gm.set_view("world")
			await _frames(30)
	if toast != null and scenario != "sos":
		toast.visible = false
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.current_save_path()))
	quit()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
