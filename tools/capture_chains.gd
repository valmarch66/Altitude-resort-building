extends SceneTree
## Captures du lot W (étape 14, enseignes) : partie avancée chargée (tests/fixtures/save_v1_advanced.json),
## téléphone portrait 390×844 pt ×2, deux enseignes ouvertes à Val d'Altitude et au Village d'alpage.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_chains.gd -- out.png SCENARIO
## SCENARIO : panel (panneau Enseignes) · create (création d'une enseigne) · cafe (salon de thé dans la station) ·
## report (bilan du soir, ligne « Enseignes »).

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
	GameSession.base_dir = "user://chains_capture/"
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
	var evening: bool = false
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
	var group: ResortGroup = main.get("group")
	if not group.open.has("alpage"):
		group.open.append("alpage")
	var net: ChainNetwork = group.chains
	var tea: ChainBrand = net.create_brand(ChainBrand.TEA, "Le Flocon d'Or", 0, 1, sim.economy, sim.clock.day)
	var resto: ChainBrand = net.create_brand(ChainBrand.RESTO, "La Table du Sommet", 1, 2, sim.economy, sim.clock.day)
	net.buy_upgrade(tea.id, "pastry", sim.economy)
	net.buy_upgrade(tea.id, "terrace", sim.economy)
	net.buy_upgrade(resto.id, "chef", sim.economy)
	var cafe_id: int = net.open_outlet(tea.id, ResortGroup.ORIGIN, sim.economy, sim.clock.day)
	net.open_outlet(tea.id, "alpage", sim.economy, sim.clock.day)
	net.open_outlet(resto.id, ResortGroup.ORIGIN, sim.economy, sim.clock.day)
	main.call("_sync_chain_buildings")
	if scenario != "report":
		for d: int in 6:
			net.simulate_day({ResortGroup.ORIGIN: {"visitors": 520, "guests": 260, "weather": d % 3}}, sim.clock.day - 6 + d)
	var panel: ChainsPanel = main.get("chains_panel")
	match scenario:
		"panel", "create":
			main.call("open_chains")
			if scenario == "create":
				panel.set("_creating", true)
				panel.refresh()
			await _frames(30)
		"cafe":
			var bd: Building = null
			for b: Building in (main.get("village") as Village).buildings:
				if b.type_id == BuildingCatalog.CHAIN_TEAROOM and int(b.custom.get("chain_outlet", 0)) == cafe_id:
					bd = b
			var hf: Heightfield = main.get("heightfield")
			rig.focus_on(Vector3(bd.xz.x, hf.height_at(bd.xz.x, bd.xz.y), bd.xz.y), 120.0, 0.01)
			await _frames(40)
		"report":
			var g2: int = 0
			while not sim.clock.is_night() and g2 < 200000:
				sim.step(1.0)
				g2 += 1
			await _frames(10)
			var sc: ScrollContainer = dr.get("_scroll")
			var blk: Control = dr.find_child("ChainsBlock", true, false) as Control
			if sc != null and blk != null:
				sc.scroll_vertical = int(blk.position.y + (blk.get_parent() as Control).position.y) - 300
			await _frames(30)
	if toast != null:
		toast.visible = false
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.current_save_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSession.base_dir + "group.json"))
	quit()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
