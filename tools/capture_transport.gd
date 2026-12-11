extends SceneTree
## Captures de l'étape 15 (accès et transports) : partie avancée chargée (tests/fixtures/save_v1_advanced.json),
## téléphone portrait 390×844 pt ×2, gare Grande Ligne, navettes, ligne vers le Village d'alpage.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_transport.gd -- out.png SCENARIO
## SCENARIO : station (gare et train à quai) · panel (panneau Accès et transports) · map (carte du massif, lignes) ·
## sky (aéroport : avion dans le ciel) · airport (panneau, carte aéroport) · report (bilan du soir, ligne « Accès »).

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
	GameSession.base_dir = "user://transport_capture/"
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
	sim.economy.set_money(1200000)
	var evening: bool = false
	var hour: float = 9.0 if scenario.begins_with("station") or scenario == "wide" else 12.0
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
	var group: ResortGroup = main.get("group")
	if not group.open.has("alpage"):
		group.open.append("alpage")
	var level: int = 3 if scenario != "station2" else 2
	for i: int in level:
		sim.transport_action("build")
	sim.economy.set_money(250000)
	sim.transport_action("shuttle:2")
	group.transport.add_link(group, ResortGroup.ORIGIN, "alpage", true, sim.economy)
	main.call("_sync_transport")
	_extra_setup(main, group, sim)
	var tv: TransportView = main.get("transport_view")
	match scenario:
		"station", "station2", "wide":
			# Heure d'un train à quai, voyageurs qui descendent.
			var sch: Array[Dictionary] = sim.transport.schedule(sim.clock.day)
			var target: float = 0.0
			for t: Dictionary in sch:
				if float(t["minute"]) > sim.clock.minutes + 1.0 and target == 0.0:
					target = float(t["minute"]) + 2.5
			while sim.clock.minutes < target and guard < 200000:
				sim.step(1.0)
				guard += 1
			main.call("set_speed", 0)
			var p: Vector3 = tv.station_point
			rig.focus_on(p + Vector3(10.0, 0.0, 0.0), 480.0 if scenario == "wide" else 95.0, 0.01)
			await _frames(40)
		"panel":
			main.call("open_transport")
			await _frames(30)
		"access", "lifts":
			# Remontée la plus éloignée du front de neige : route + parking, skibus.
			var far: Lift = null
			var fd: float = 0.0
			for l: Lift in area.lifts:
				var dd: float = float(sim.lift_access_info(l.id).get("dist", 0.0))
				if dd > fd:
					fd = dd
					far = l
			sim.economy.set_money(400000)
			sim.transport_action("road:%d" % far.id)
			sim.transport_action("skibus:2")
			var g3: int = 0
			while sim.clock.minutes < 690.0 and g3 < 100000:
				sim.step(1.0)
				g3 += 1
			main.call("set_speed", 0)
			if scenario == "lifts":
				main.call("open_transport")
				await _frames(20)
				var tp: TransportPanel = main.get("transport_panel")
				var sc2: ScrollContainer = tp.get("_scroll")
				var blk2: Control = tp.find_child("Skibus0", true, false) as Control
				if sc2 != null and blk2 != null:
					sc2.scroll_vertical = int(blk2.get_global_rect().position.y - sc2.get_global_rect().position.y) - 200
				await _frames(20)
			else:
				var pk: Vector3 = sim.parking_point(far)
				rig.focus_on(pk, 170.0, 0.01)
				await _frames(40)
		"map", "airport_map", "sky_map":
			main.call("open_group_map")
			await _frames(40)
		"report":
			var g2: int = 0
			while not sim.clock.is_night() and g2 < 200000:
				sim.step(1.0)
				g2 += 1
			await _frames(10)
			var sc: ScrollContainer = dr.get("_scroll")
			var blk: Control = dr.find_child("AccessBlock", true, false) as Control
			if sc != null and blk != null:
				sc.scroll_vertical = int(blk.position.y + (blk.get_parent() as Control).position.y) - 300
			await _frames(30)
		_:
			await _scenario_extra(scenario, main, sim, rig)
	if toast != null:
		toast.visible = false
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.current_save_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.base_dir + "group.json"))
	quit()


## Réglages du lot Z (aéroport) : rien en phase 1.
func _extra_setup(main2: Node, group: ResortGroup, sim: ResortSim) -> void:
	var sc: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else ""
	if not (sc.begins_with("sky") or sc.begins_with("airport") or sc == "report"):
		return
	sim.economy.set_money(2000000)
	for i: int in 3:
		group.transport.upgrade_airport(sim.economy)
	group.transport.set_air_link(ResortGroup.ORIGIN, "train", true, sim.economy)
	group.transport.set_air_link("alpage", "heli", false, sim.economy)
	sim.economy.set_money(250000)
	main2.call("_sync_transport")


func _scenario_extra(scenario: String, main2: Node, sim: ResortSim, rig: CameraRig) -> void:
	match scenario:
		"sky":
			var n: int = int(sim.transport.air.get("flights", 0))
			var guard: int = 0
			while TransportView.plane_pass(n, sim.clock.minutes).is_empty() or float(TransportView.plane_pass(n, sim.clock.minutes)["t"]) < 0.47:
				sim.step(0.5)
				guard += 1
				if guard > 200000:
					break
			main2.call("set_speed", 0)
			await _frames(5)
			var tv2: TransportView = main2.get("transport_view")
			var pl: Node3D = tv2.get_node("Plane") as Node3D
			rig.focus_on(Vector3(pl.global_position.x, sim.village_point().y + 60.0, pl.global_position.z + 60.0), 650.0, 0.01)
			await _frames(40)
		"airport":
			main2.call("open_transport")
			await _frames(20)
			var tp: TransportPanel = main2.get("transport_panel")
			var sc2: ScrollContainer = tp.get("_scroll")
			var blk: Control = tp.find_child("BuildAirport", true, false) as Control
			if blk == null:
				blk = tp.find_child("AirLink_shuttle", true, false) as Control
			if sc2 != null and blk != null:
				sc2.scroll_vertical = int(blk.get_global_rect().position.y - sc2.get_global_rect().position.y) - 420
			await _frames(20)
		_:
			await _frames(10)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
