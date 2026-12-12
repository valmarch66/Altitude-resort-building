extends SceneTree
## Captures du cycle C, agent « habitants » (format iPhone, sans sauvegarde).
## xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/people_capture.gd -- out.png --shot=people
##   [--days=1080] [--seed=11] [--scroll=0] [--month=1] [--scale=2]
## shot : people (fiche Habitants), sat (calque Satisfaction), demand (calque Demande), build (bandeau du mode
## Construire), commune (fiche Commune), bar (barre du haut seule, carte).

func _initialize() -> void:
	var pos: Array[String] = []
	var opts: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
		else:
			pos.append(a)
	var out: String = pos[0] if pos.size() > 0 else "user://cap.png"
	var sc: float = float(opts.get("scale", "2"))
	OS.set_environment("MAGNAT_SAVE", "off")
	var px: Vector2i = Vector2i(roundi(390.0 * sc), roundi(844.0 * sc))
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set_meta("capture_opts", {"page": "hameau"})
	root.add_child(main)
	for i: int in 4:
		await process_frame
	main.call("capture_setup", {"page": "hameau"})
	var game: Game = main.get("game")
	var view: StationView = main.get("view")
	var hud: Hud = main.get("hud")
	var bm: BuildMode = main.get("build_mode")
	var rig: CameraRig = main.get("rig")
	var shot: String = String(opts.get("shot", "people"))
	# Partie jouée par le joueur automatique du Hameau, arrêtée au mois voulu (1 = février : pleine saison).
	var days: int = int(opts.get("days", "1080"))
	var month: int = int(opts.get("month", "1"))
	var d: int = 0
	while d < days or game.month_index() != month:
		if d % 30 == 0:
			AutoPlayer.play_hameau(game)
		game.step_day()
		d += 1
	view.refresh()
	hud.close_modal()
	hud.clear_toasts()
	hud.refresh_bar()
	print("habitants : %s, %d habitants, %d bâtiments, humeur %d %%" % [game.city.tier_name(), game.city.pop, game.buildings.size(),
		int(game.city.people.resident_sat() * 100.0)])
	rig.focus_on(Vector3(float(opts.get("x", "10")), 0.0, float(opts.get("z", "-20"))), float(opts.get("dist", "520")), 0.0)
	match shot:
		"people":
			PagesCity.show_people(hud, game)
		"commune":
			PagesCity.show_city(hud, game)
		"sat", "demand":
			var bt: Button = hud.get("_layer_btn")
			for i: int in (2 if shot == "sat" else 3):
				bt.button_pressed = not bt.button_pressed
		"build":
			bm.set_active(true)
			bm.set_tool("zone")
	for i: int in int(opts.get("frames", "30")):
		await process_frame
		if opts.has("scroll") and i == 8:
			var sc2: ScrollContainer = _find_scroll(root)
			if sc2 != null:
				sc2.scroll_vertical = int(opts["scroll"])
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	print("draw calls %d  primitives %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("capture ", out, " -> ", error_string(img.save_png(out)), " ", img.get_size())
	quit()


## Défilement de la fenêtre ouverte (le dernier ScrollContainer visible).
func _find_scroll(n: Node) -> ScrollContainer:
	var found: ScrollContainer = null
	for ch: Node in n.get_children():
		var f: ScrollContainer = _find_scroll(ch)
		if f != null:
			found = f
	if found == null and n is ScrollContainer and (n as ScrollContainer).is_visible_in_tree():
		found = n as ScrollContainer
	return found
