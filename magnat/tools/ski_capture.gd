extends SceneTree
## Captures du domaine skiable du Hameau (phase 9), échelle 2, sans sauvegarde.
## xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/ski_capture.gd -- out.png --step=built [--days=720]
##   --step=preview : outil Domaine ouvert, aperçu d'un télésiège (gare aval puis gare amont touchées)
##   --step=piste   : télésiège ouvert, aperçu d'une piste rouge tracée automatiquement
##   --step=built   : télésiège et deux pistes ouverts, quartier de front de neige zoné ; vue d'ensemble
##   --step=close   : même partie, gros plan de la gare aval du télésiège
## Options : --x --z --dist (caméra), --nohud.

func _initialize() -> void:
	var pos: Array[String] = []
	var opts: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
		else:
			pos.append(a)
	var out: String = pos[0] if pos.size() > 0 else "user://ski.png"
	OS.set_environment("MAGNAT_SAVE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i: int in 4:
		await process_frame
	main.call("_capture_hameau", int(opts.get("days", "720")))
	var game: Game = main.get("game")
	var bm: BuildMode = main.get("build_mode")
	var rig: CameraRig = main.get("rig")
	var hud: Hud = main.get("hud")
	game.cash += 3000000
	var step: String = String(opts.get("step", "built"))
	var dom: SkiDomain = game.city.domain
	# Télésiège à l'ouest du téléski : premier tracé libre parmi quelques candidats.
	var a: Vector2 = Vector2.ZERO
	var b: Vector2 = Vector2.ZERO
	for cand: Array in [[Vector2(-110, -208), Vector2(-150, -640)], [Vector2(-160, -208), Vector2(-200, -640)], [Vector2(150, -215), Vector2(190, -640)],
			[Vector2(-60, -230), Vector2(-90, -640)]]:
		if dom.lift_error(game, game.city, "telesiege", cand[0] as Vector2, cand[1] as Vector2) == "":
			a = cand[0]
			b = cand[1]
			break
	print("télésiège : ", a, " -> ", b, " ", dom.lift_error(game, game.city, "telesiege", a, b))
	bm.set_active(true)
	bm.set_tool("ski")
	bm.ski_mode.mode = "telesiege"
	bm.on_map_tap(Vector2(10, 10), Vector3(a.x, 0.0, a.y))
	bm.on_map_tap(Vector2(10, 10), Vector3(b.x, 0.0, b.y))
	var cx: float = (a.x + b.x) * 0.5
	var cz: float = (a.y + b.y) * 0.5 + 80.0
	if step != "preview":
		bm.ski_mode._validate()
		for d: int in 50:
			game.step_day()
		hud.close_modal()
		hud.clear_toasts()
		if step == "piste":
			bm.set_tool("ski")
			bm.ski_mode.mode = "piste"
			bm.ski_mode.color = 2
			bm.on_map_tap(Vector2(10, 10), Vector3(b.x, 0.0, b.y))
		else:
			print("pistes : ", dom.build_piste(game, game.city, dom.lifts.size() - 1, 2), " / ", dom.build_piste(game, game.city, dom.lifts.size() - 1, 1))
			for d2: int in 40:
				if d2 % 10 == 0:
					AutoPlayer.play(game)
				game.step_day()
			bm.set_active(false)
			hud.close_modal()
			hud.clear_toasts()
	(main.get("view") as StationView).refresh()
	var pv: MeshInstance3D = (main.get("view") as StationView).ski.get("_preview_mi")
	print("aperçu : ", pv.visible, " ", pv.mesh.get_surface_count() if pv.mesh != null else -1, " ", pv.mesh.get_aabb() if pv.mesh != null else AABB())
	var dist: float = 520.0
	if step == "close":
		cx = a.x
		cz = a.y + 30.0
		dist = 95.0
	rig.focus_on(Vector3(float(opts.get("x", str(cx))), 0.0, float(opts.get("z", str(cz)))), float(opts.get("dist", str(dist))), 0.0)
	if opts.has("nohud"):
		(main.get("layer") as CanvasLayer).visible = false
	if opts.has("film"):
		# --film=0..4 --t=secondes : un plan du film (ui/ski_film.gd), avancé sans dessiner.
		main.call("_play_film")
		var film: SkiFilm = main.get("film")
		film.pick(int(opts["film"]))
		var ski: SkiView = (main.get("view") as StationView).ski
		for q: int in int(float(opts.get("t", "5")) * 30.0):
			ski._fill_carriers(1.0 / 30.0)
			ski.skiers.step(1.0 / 30.0)
			film.step(1.0 / 30.0)
	for i: int in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	print("domaine : %d remontées, %d pistes, %s ; %s" % [dom.lifts.size(), dom.pistes.size(), Catalog.money(game.cash), bm.message])
	print("draw calls %d  primitives %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("capture ", out, " -> ", error_string(img.save_png(out)))
	quit()
