extends SceneTree
## Capture d'écran déterministe de la scène principale.
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture.gd -- out.png [frames] [scène] [options]
## Options (après les arguments positionnels, dans n'importe quel ordre) :
##   --portrait          raccourci pour --size=390x844 --scale=2 (iPhone 13/14, fenêtre 780x1688)
##   --size=LxH          taille de l'écran simulé, en points
##   --scale=N           pixels par point (émule un écran Retina ; défaut 1)
##   --tool=pistes       ouvre l'outil Pistes et trace un début de piste (bandeau de construction visible)
##   --tool=pistes-error idem, avec un point qui remonte (message d'erreur)
##   --hint=texte        affiche une pastille d'objectif
##   --layout-check=LxH  sans capture : pose le HUD et la barre de construction (cas chargé) dans un écran de
##                       L×H pt avec zones sûres d'iPhone, et imprime leurs rectangles (« LAYOUT_JSON {…} »).
##                       Utilisé par tests/test_camera.gd (le lanceur de tests ne peut pas faire tourner l'arbre).
## ALTITUDE_VIEW / ALTITUDE_HOUR comme pour la scène principale.

func _initialize() -> void:
	if OS.get_environment("ALTITUDE_SAVE") == "":
		OS.set_environment("ALTITUDE_SAVE", "off")   # captures reproductibles : jamais la partie sauvegardée
	var pos: Array[String] = []
	var opts: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
		else:
			pos.append(a)
	if opts.has("layout-check"):
		await _layout_check(String(opts["layout-check"]))
		return
	var out: String = pos[0] if pos.size() > 0 else "user://capture.png"
	var frames: int = int(pos[1]) if pos.size() > 1 else 12
	var scene_path: String = pos[2] if pos.size() > 2 else "res://scenes/main.tscn"
	if opts.has("portrait"):
		opts["size"] = opts.get("size", "390x844")
		opts["scale"] = opts.get("scale", "2")
	if opts.has("size"):
		var wh: PackedStringArray = String(opts["size"]).split("x")
		var sc: float = float(opts.get("scale", "1"))
		OS.set_environment("ALTITUDE_SCREEN_SCALE", str(sc))
		var px: Vector2i = Vector2i(roundi(float(wh[0]) * sc), roundi(float(wh[1]) * sc))
		DisplayServer.window_set_position(Vector2i.ZERO)  # sinon la fenêtre déborde de l'écran (fausse zone sûre)
		DisplayServer.window_set_size(px)
		root.size = px
		for i: int in 3:
			await process_frame
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	root.add_child(scene)
	var tool: String = String(opts.get("tool", ""))
	if tool != "" or opts.has("hint"):
		while scene.get("build") == null:
			await process_frame
		var hud: Hud = scene.get("hud")
		if opts.has("hint"):
			hud.set_objective_hint(String(opts["hint"]))
		if tool.begins_with("pistes"):
			_draft_piste(scene, hud, tool == "pistes-error")
	for i: int in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(out)
	print("capture ", out, " -> ", error_string(err), " ", img.get_size())
	quit(0 if err == OK else 1)


## Ouvre l'outil Pistes par le HUD (comme un tap) et pose quelques points dans la combe.
func _draft_piste(scene: Node, hud: Hud, with_error: bool) -> void:
	var hf: Heightfield = scene.get("heightfield")
	var b: BuildController = scene.get("build")
	(hud._tool_buttons[0] as HudButton).button_pressed = true
	var band: Vector2 = Heightfield.difficulty_band(Piste.Difficulty.BLUE, Heightfield.Lane.CENTER)
	for t: float in [1.0, 0.6, 0.2]:
		b.tap_ground(hf.fall_line(lerpf(band.x, band.y, t)) + Vector2(-60.0, 0.0))
	if with_error:
		b.tap_ground(hf.fall_line(lerpf(band.x, band.y, 0.8)))   # remonte : erreur affichée


## Mesure de la mise en page de l'interface (voir --layout-check).
func _layout_check(size_txt: String) -> void:
	var wh: PackedStringArray = size_txt.split("x")
	var sz: Vector2 = Vector2(float(wh[0]), float(wh[1]))
	var insets: Vector4 = Vector4(0.0, 47.0, 0.0, 34.0)  # île dynamique + barre d'accueil
	var holder: Node = Node.new()
	root.add_child(holder)
	var hud: Hud = Hud.new()
	hud.simulated_safe_insets = insets
	hud.layout_size_override = sz
	holder.add_child(hud)
	var bar: BuildBar = BuildBar.new()
	bar.simulated_safe_insets = insets
	bar.layout_size_override = sz
	holder.add_child(bar)
	hud.set_money(1234567)
	hud.set_visitors(12345)
	hud.set_stars(3)
	hud.set_clock(12, 23 * 60 + 59)
	hud.set_objective_hint("Prochain objectif : construis une piste verte qui part du village et attire 50 visiteurs")
	bar.open("lifts")
	bar.show_state({
		"title": "Touche le bas de la remontée, près du village ou d'une autre gare",
		"difficulty": 3, "length": 1091.0, "height": 448.0, "cost": 1234567, "kind": 1,
		"error": "La piste remonte : les skieurs devraient pousser sur les bâtons pendant trop longtemps.",
		"can_build": false, "can_undo": true,
	})
	for i: int in 30:
		await process_frame
	hud._place()
	bar._place()
	await process_frame
	var out: Dictionary = {"insets": [insets.x, insets.y, insets.z, insets.w]}
	var rects: Dictionary = {}
	var hr: Dictionary = hud.panel_rects()
	for k: String in hr:
		rects[k] = _r(hr[k])
	var br: Dictionary = bar.panel_rects()
	for k2: String in br:
		rects["build_" + k2] = _r(br[k2])
	out["rects"] = rects
	var tools: Array = []
	for m: Vector3 in hud.tool_button_metrics():
		tools.append([m.x, m.y, m.z])
	out["tools"] = tools
	var speeds: Array = []
	for b: HudButton in hud._speed_buttons:
		speeds.append([b.size.x, b.size.y])
	out["speeds"] = speeds
	out["top_reserved"] = hud.top_reserved_px()
	out["bottom_reserved"] = hud.bottom_reserved_px()
	out["texts_fit"] = bar.texts_fit()
	print("LAYOUT_JSON ", JSON.stringify(out))
	quit(0)


func _r(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.size.x, r.size.y]
