extends SceneTree
## Contrôle qualité : parcours complet du tutoriel au toucher (InputEventScreenTouch / ScreenDrag), depuis
## un démarrage neuf (ALTITUDE_TUTORIAL=force), avec une capture par étape et des mesures (bulle, cible,
## chevauchements, caméra pendant le tracé).
## Usage : QA_SIZE=375x667 xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/qa_tuto.gd -- OUT_DIR

var main: Node
var out_dir: String = "res://out"
var sc: float = 2.0
var pre: String = ""
var issues: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	OS.set_environment("ALTITUDE_SCREEN_SCALE", str(sc))
	OS.set_environment("ALTITUDE_TUTORIAL", "force")
	OS.set_environment("ALTITUDE_SAVE", "off")   # partie neuve, aucune sauvegarde lue ni écrite
	var size_s: String = OS.get_environment("QA_SIZE") if OS.get_environment("QA_SIZE") != "" else "390x844"
	pre = "tuto_" + size_s + "_"
	var wh: PackedStringArray = size_s.split("x")
	var px: Vector2i = Vector2i(roundi(float(wh[0]) * sc), roundi(float(wh[1]) * sc))
	DisplayServer.window_set_position(Vector2i.ZERO)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	await frames(10)
	await run()
	print("QA_TUTO problèmes=%d" % issues)
	quit()


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


func vp_to_win(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func touch(p_vp: Vector2, pressed: bool) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = 0
	e.pressed = pressed
	e.position = vp_to_win(p_vp)
	Input.parse_input_event(e)


func tap(p_vp: Vector2) -> void:
	touch(p_vp, true)
	touch(p_vp, false)
	await frames(3)


func swipe(a: Vector2, b: Vector2, steps: int = 20) -> void:
	touch(a, true)
	await frames(1)
	var prev: Vector2 = a
	for i: int in range(1, steps + 1):
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		var e: InputEventScreenDrag = InputEventScreenDrag.new()
		e.index = 0
		e.position = vp_to_win(p)
		e.relative = vp_to_win(p) - vp_to_win(prev)
		e.screen_relative = e.relative
		Input.parse_input_event(e)
		prev = p
		await frames(1)
	touch(b, false)
	await frames(20)


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir + "/" + pre + name)
	print("capture ", pre + name)


func world_to_vp(xz: Vector2) -> Vector2:
	var hf: Heightfield = main.get("heightfield")
	var rig: CameraRig = main.get("rig")
	return rig.camera.unproject_position(Vector3(xz.x, hf.height_at(xz.x, xz.y), xz.y))


func check(ok: bool, what: String) -> void:
	print(("  OK   " if ok else "  PROB ") + what)
	if not ok:
		issues += 1


func ctl_rect(c: Control) -> Rect2:
	return c.get_global_rect()


## Bulle : ne recouvre ni le bandeau, ni la pastille, ni la barre / ses messages ; état de l'étape.
func check_bubble(tag: String) -> void:
	var tut: Tutorial = main.get("tutorial")
	if not tut.is_running():
		return
	var br: Rect2 = tut.bubble_rect_px()
	var toast: RewardToast = main.get("toast")
	var bar: BuildBar = main.get("build_bar")
	var hud: Hud = main.get("hud")
	var tr: Rect2 = toast.panel_rect_px()
	check(tr.size.y == 0.0 or not br.intersects(tr), "%s : bulle hors du bandeau (%s / %s)" % [tag, br, tr])
	check(not hud._hint_panel.visible, "%s : pastille d'objectif masquée pendant le tutoriel" % tag)
	for k: String in bar.panel_rects():
		var r: Rect2 = bar.panel_rects()[k]
		check(not br.intersects(r), "%s : bulle hors de « %s » de la barre" % [tag, k])
	check(br.position.y >= hud.top_reserved_px() - 1.0, "%s : bulle sous le HUD du haut" % tag)
	print("  %s : étape=%s texte=« %s » bulle=%s" % [tag, tut.current_id(), tut.bubble_text(), br])


func run() -> void:
	var tut: Tutorial = main.get("tutorial")
	var hud: Hud = main.get("hud")
	var b: BuildController = main.get("build")
	var bar: BuildBar = main.get("build_bar")
	var rig: CameraRig = main.get("rig")
	var area: SkiArea = main.get("ski_area")
	await frames(30)
	await shot("1_bienvenue.png")
	check(tut.current_id() == "welcome", "étape 1 : bienvenue")
	await tap(tut._next.get_global_rect().get_center())
	await frames(10)
	await shot("2_remontees.png")
	check(tut.current_id() == "open_lifts", "étape 2 : remontées")
	# Écart : le joueur touche « Pistes » d'abord : pas de saut, bulle reformulée.
	await tap(hud.tool_button_rect("pistes").get_center())
	await frames(10)
	check(tut.current_id() == "open_lifts" and tut.is_off_track(), "mauvais outil : on reste, reformulé « %s »" % tut.bubble_text())
	await shot("2b_mauvais_outil.png")
	await tap(hud.tool_button_rect("lifts").get_center())
	await frames(60)   # cadrage de la caméra
	check(tut.current_id() == "place_lift", "étape 3 : poser le téléski")
	await shot("3_place_lift.png")
	check_bubble("étape 3")
	var spot: Variant = main.call("tutorial_target", "world:lift_spot")
	check(spot is Vector2, "étape 3 : pied de pente visible à l'écran")
	if not (spot is Vector2):
		return
	var sp: Vector2 = spot
	var br: Rect2 = tut.bubble_rect_px()
	check(not br.grow(20.0).has_point(sp), "étape 3 : la bulle ne couvre pas le point à toucher")
	var village: Village = main.get("village")
	var z: Rect2 = village.buildable_rect()
	var bottom_xz: Vector2 = Vector2(z.get_center().x, z.position.y - 25.0)
	var top_vp: Vector2 = world_to_vp(bottom_xz + Vector2(0.0, -300.0))
	print("  pied=%s haut(300 m)=%s bulle=%s" % [sp, top_vp, br])
	await tap(sp)
	await frames(25)
	check(b.lift_bottom != null, "étape 3 : départ posé au toucher")
	# Toucher plus haut, éventuellement SOUS la bulle (les touchers la traversent).
	await tap(top_vp)
	await frames(25)
	check(b.lift_top != null, "étape 3 : arrivée posée au toucher (%s, sous la bulle=%s)" % [top_vp, br.has_point(top_vp)])
	await shot("3b_lift_trace.png")
	check_bubble("étape 3 tracé")
	await tap(ctl_rect(bar._build_button).get_center())
	await frames(30)
	check(not area.lifts.is_empty(), "étape 3 : téléski construit au toucher")
	await shot("4_pistes.png")
	check(tut.current_id() == "open_pistes", "étape 4 : pistes (%s)" % tut.current_id())
	check_bubble("étape 4")
	await tap(hud.tool_button_rect("pistes").get_center())
	await frames(60)
	check(tut.current_id() == "draw_piste", "étape 5 : tracer la piste")
	await shot("5_draw_piste.png")
	check_bubble("étape 5")
	var lift: Lift = area.lifts[0]
	var p0: Vector2 = world_to_vp(Vector2(lift.top.x, lift.top.z))
	var p1: Vector2 = world_to_vp(Vector2(lift.bottom.x + 40.0, lift.bottom.z - 10.0))
	# QA_GLISSE_SEUL=1 : pas de premier toucher, le glissé part directement du sommet du téléski.
	if OS.get_environment("QA_GLISSE_SEUL") == "":
		await tap(p0)
	await frames(25)
	var t0: Vector3 = rig.target
	var mid: Vector2 = p0.lerp(p1, 0.5) + Vector2(70.0, 0.0)
	touch(p0, true)
	await frames(1)
	var prev: Vector2 = p0
	for i: int in range(1, 31):
		var q: Vector2 = (p0.lerp(mid, float(i) / 15.0)) if i <= 15 else mid.lerp(p1, float(i - 15) / 15.0)
		var e: InputEventScreenDrag = InputEventScreenDrag.new()
		e.index = 0
		e.position = vp_to_win(q)
		e.relative = vp_to_win(q) - vp_to_win(prev)
		Input.parse_input_event(e)
		prev = q
		await frames(1)
	touch(p1, false)
	await frames(20)
	check(rig.target.distance_to(t0) < 1.0, "étape 5 : la caméra ne bouge pas pendant le tracé (%.2f m)" % rig.target.distance_to(t0))
	check(b.waypoints.size() >= 4, "étape 5 : points posés le long du doigt (%d)" % b.waypoints.size())
	await shot("5b_piste_tracee.png")
	check_bubble("étape 5 tracé")
	await tap(ctl_rect(bar._build_button).get_center())
	await frames(30)
	check(not area.pistes.is_empty(), "étape 5 : piste construite (%s)" % b.last_error)
	check(tut.current_id() == "speed", "étape 6 : vitesse (%s)" % tut.current_id())
	await shot("6_vitesse.png")
	check_bubble("étape 6")
	await tap(hud._speed_buttons[2].get_global_rect().get_center())
	await frames(20)
	check(tut.current_id() == "objectives", "étape 7 : objectifs")
	await shot("7_objectifs.png")
	check_bubble("étape 7")
	await frames(60)
	await shot("7b_objectifs_bandeau.png")
	check_bubble("étape 7 (+1 s)")
	await tap(tut._next.get_global_rect().get_center())
	await frames(30)
	check(tut.is_done(), "tutoriel fini")
	check((hud._hint_panel as Control).visible, "pastille d'objectif revenue après le tutoriel")
	await shot("8_fin.png")
	# Panneau Objectifs et pastille : même compteur.
	main.call("set_speed", 3)
	var obj: ObjectivesPanel = main.get("objectives")
	obj.open()
	await frames(2)
	var prog: Progression = main.get("progression")
	# Pastille et panneau : même compteur, image par image, pendant que le temps file.
	var mismatch: int = 0
	var samples: int = 0
	for i: int in 80:
		await frames(1)
		var m: RegExMatch = RegEx.create_from_string("\\((\\d+)/(\\d+)\\)").search(hud._hint)
		if m == null:
			continue
		var want: String = "%s / %s" % [m.get_string(1), m.get_string(2)]
		samples += 1
		if _find_text(obj.root, want) == null:
			mismatch += 1
	check(mismatch == 0, "pastille et panneau Objectifs : même compteur (%d écarts / %d images)" % [mismatch, samples])
	print("  pastille=« %s »" % prog.hint_text())
	await shot("10_objectifs_panneau.png")
	obj.close()
	await frames(20)
	# Village : indice de défilement des cartes.
	await tap(hud.tool_button_rect("village").get_center())
	await frames(40)
	var picker: BuildingPicker = bar.picker
	check(picker.has_more_right(), "cartes Village : indice « encore des cartes » à droite")
	await shot("9_village_cartes.png")


func _find_text(n: Node, t: String) -> Label:
	if n is Label and (n as Label).text == t and (n as Label).is_visible_in_tree():
		return n as Label
	for c: Node in n.get_children():
		var r: Label = _find_text(c, t)
		if r != null:
			return r
	return null
