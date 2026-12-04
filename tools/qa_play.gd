extends SceneTree
## Contrôle qualité : joue la scène principale par de vraies entrées tactiles (InputEventScreenTouch /
## ScreenDrag poussées dans la fenêtre), comme un joueur sur téléphone portrait (390×844 pt, ×2).
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/qa_play.gd -- SCENARIO OUT_DIR
## SCENARIO : drag (tracé de piste au doigt : la caméra bouge-t-elle ?), tutobubble (toucher sous la bulle, « Passer »),
##   loop (deux journées en suivant les objectifs), ui (captures des panneaux ; QA_SIZE=375x667 pour un petit écran),
##   perf (draw calls par couche d'interface), perfski (draw calls et temps d'image en vue station, skieurs
##   en piste à ×3), leak (cycles construire / démolir), perfstart (primitives et draw calls en vue de
##   départ, sans interface, puis en vue lointaine ; triangles du relief et du décor).
## Appui et relâché d'un tap sont envoyés dans la même image (sous llvmpipe une image dure ~0,5 s).

var main: Node
var out_dir: String = "res://out"
var sc: float = 2.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var scenario: String = args[0] if args.size() > 0 else "drag"
	out_dir = args[1] if args.size() > 1 else out_dir
	OS.set_environment("ALTITUDE_SCREEN_SCALE", str(sc))
	OS.set_environment("ALTITUDE_TUTORIAL", "force")
	OS.set_environment("ALTITUDE_SAVE", "off")
	var px: Vector2i = Vector2i(780, 1688)
	if OS.get_environment("QA_SIZE") != "":
		var wh: PackedStringArray = OS.get_environment("QA_SIZE").split("x")
		px = Vector2i(roundi(float(wh[0]) * sc), roundi(float(wh[1]) * sc))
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
	match scenario:
		"drag":
			await scen_drag()
		"tutobubble":
			await scen_tutobubble()
		"loop":
			await scen_loop()
		"ui":
			await scen_ui()
		"perf":
			await scen_perf()
		"perfski":
			await scen_perfski()
		"leak":
			await scen_leak()
		"perfstart":
			await scen_perfstart()
	quit()


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


## Point du viewport (px du viewport 3D) → coordonnées de la fenêtre (ce que reçoit le moteur).
func vp_to_win(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func touch(p_vp: Vector2, pressed: bool) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = 0
	e.pressed = pressed
	e.position = vp_to_win(p_vp)
	Input.parse_input_event(e)


func drag_to(p_vp: Vector2, rel: Vector2) -> void:
	var e: InputEventScreenDrag = InputEventScreenDrag.new()
	e.index = 0
	e.position = vp_to_win(p_vp)
	e.relative = rel
	e.screen_relative = rel
	Input.parse_input_event(e)


func tap(p_vp: Vector2) -> void:
	# Appui et relâché dans la même image : sous llvmpipe une image dure ~0,5 s (> TAP_MAX_MS).
	touch(p_vp, true)
	touch(p_vp, false)
	await frames(3)


func swipe(a: Vector2, b: Vector2, steps: int = 20) -> void:
	touch(a, true)
	await frames(1)
	var prev: Vector2 = a
	for i: int in range(1, steps + 1):
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		drag_to(p, vp_to_win(p) - vp_to_win(prev))
		prev = p
		await frames(1)
	touch(b, false)
	await frames(20)


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir + "/" + name)
	print("capture ", name)


func world_to_vp(xz: Vector2) -> Vector2:
	var hf: Heightfield = main.get("heightfield")
	var rig: CameraRig = main.get("rig")
	return rig.camera.unproject_position(Vector3(xz.x, hf.height_at(xz.x, xz.y), xz.y))


func build_tuto_lift() -> Lift:
	var b: BuildController = main.get("build")
	var village: Village = main.get("village")
	var z: Rect2 = village.buildable_rect()
	var bottom: Vector2 = Vector2(z.get_center().x, z.position.y - 25.0)
	b.select_tool("lifts")
	b.tap_ground(bottom)
	b.tap_ground(bottom + Vector2(0.0, -300.0))
	var id: int = b.confirm()
	print("téléski id=%d err=%s" % [id, b.last_error])
	return (main.get("ski_area") as SkiArea).get_lift(id)


## Tracé de piste au doigt depuis le sommet du téléski : la caméra ne doit pas bouger.
func scen_drag() -> void:
	var tut: Tutorial = main.get("tutorial")
	if OS.get_environment("QA_KEEP_TUTO") == "":
		tut.skip()
	else:
		tut.notify("next")
		tut.notify("tool_selected:lifts")
	var lift: Lift = build_tuto_lift()
	if tut.is_running():
		tut.notify("built:lift")
	var b: BuildController = main.get("build")
	var rig: CameraRig = main.get("rig")
	var hud: Hud = main.get("hud")
	hud._tool_buttons[0].button_pressed = true   # Pistes (bouton du HUD)
	await frames(60)
	var top: Vector2 = Vector2(lift.top.x, lift.top.z)
	var p0: Vector2 = world_to_vp(top)
	print("sommet à l'écran ", p0, " tool=", b.tool)
	rig.tapped.connect(func(sp: Vector2) -> void: print("  tapped ", sp, " ms=", Time.get_ticks_msec()))
	print("final_transform ", root.get_final_transform(), " ms=", Time.get_ticks_msec())
	await tap(p0)
	await frames(30)
	print("après tap : points=%d" % b.waypoints.size())
	var t0: Vector3 = rig.target
	print("tuto étape=", tut.current_id(), " bulle=", tut._bubble.get_global_rect() if tut.is_running() else Rect2())
	var p1: Vector2 = p0 + Vector2(60.0, 600.0)
	await swipe(p0, p1, 25)
	await frames(30)
	print("après glisser : points=%d dragging=%s  déplacement caméra=%.1f m  err=%s" % [
		b.waypoints.size(), str(b.dragging), rig.target.distance_to(t0), b.last_error])
	await shot("qa_drag.png")


## Tutoriel étape 3 : un toucher juste au-dessus de la cible tombe-t-il sous la bulle ?
func scen_tutobubble() -> void:
	var tut: Tutorial = main.get("tutorial")
	var hud: Hud = main.get("hud")
	var b: BuildController = main.get("build")
	tut.notify("next")
	hud._tool_buttons[1].button_pressed = true
	await frames(90)
	print("étape ", tut.current_id())
	var tgt: Variant = main.call("tutorial_target", "world:lift_spot")
	print("cible ", tgt)
	await tap(tgt as Vector2)
	print("départ posé=", b.lift_bottom != null)
	var above: Vector2 = (tgt as Vector2) + Vector2(0.0, -200.0)
	await tap(above)
	print("toucher 200 px au-dessus : arrivée posée=", b.lift_top != null, " bulle=", tut._bubble.get_global_rect())
	await shot("qa_tutobubble.png")
	await tap(tut._skip.get_global_rect().get_center())
	await frames(10)
	print("après « Passer » : en cours=", tut.is_running(), " fini=", tut.is_done(), " bulle visible=", tut._bubble.visible, " sauvegardé=", Tutorial.was_completed(tut.save_path))


func state_line(tag: String) -> void:
	var sim: ResortSim = main.get("sim")
	var prog: Progression = main.get("progression")
	var b: BuildController = main.get("build")
	print("[%s] jour=%d %s argent=%d présents=%d visiteurs_jour=%d satisf=%d étoiles=%d objectifs=%d/%d actif=%s indice=« %s » tuto=%s" % [
		tag, sim.clock.day, sim.clock.label(), sim.economy.money, sim.present(), sim.visitors_today(),
		sim.satisfaction(), prog.tier(), prog.done_count(), prog.total_count(), prog.current().get("id", "-"),
		prog.hint_text(), (main.get("tutorial") as Tutorial).current_id()])


func run_until(hour: float) -> void:
	var sim: ResortSim = main.get("sim")
	var guard: int = 0
	while sim.clock.hour() < hour and not sim.clock.is_night() and guard < 40000:
		sim.step(0.5)
		guard += 1
		if guard % 20 == 0:
			main.call("evaluate_progression")
	main.call("evaluate_progression")


## Boucle des premières journées en suivant les objectifs, avec l'argent de départ.
func scen_loop() -> void:
	var tut: Tutorial = main.get("tutorial")
	var hud: Hud = main.get("hud")
	var b: BuildController = main.get("build")
	var sim: ResortSim = main.get("sim")
	var prog: Progression = main.get("progression")
	var area: SkiArea = main.get("ski_area")
	var village: Village = main.get("village")
	var rewards: Array[String] = []
	prog.objective_completed.connect(func(o: Dictionary, r: int) -> void: rewards.append("%s+%d" % [o["id"], r]))
	state_line("début")
	await tap(tut._next.get_global_rect().get_center())
	await tap(hud.tool_button_rect("lifts").get_center())
	await frames(4)
	print("tuto après Remontées : ", tut.current_id(), " outil=", b.tool)
	var lift: Lift = build_tuto_lift()
	tut.notify("built:lift")
	state_line("téléski")
	# Piste verte : sommet du téléski → un détour sur le côté → près du départ.
	b.select_tool("pistes")
	tut.notify("tool_selected:pistes")
	var top: Vector2 = Vector2(lift.top.x, lift.top.z)
	var bot: Vector2 = Vector2(lift.bottom.x, lift.bottom.z)
	var tries: Array = [[top, top.lerp(bot, 0.5) + Vector2(90, 0), bot + Vector2(20, -10)],
		[top, top.lerp(bot, 0.33) + Vector2(140, 0), top.lerp(bot, 0.66) + Vector2(140, 0), bot + Vector2(25, -15)],
		[top, top.lerp(bot, 0.25) + Vector2(-160, 0), top.lerp(bot, 0.5) + Vector2(160, 0), top.lerp(bot, 0.75) + Vector2(-160, 0), bot + Vector2(-25, -15)]]
	var pid: int = -1
	for pts: Array in tries:
		b.cancel()
		for p: Vector2 in pts:
			b.tap_ground(p)
		var st: Dictionary = b.status()
		print("essai piste : ", st.get("difficulty", "?"), " err=", b.last_error, " coût=", b.current_cost())
		var d: Piste = area.get_piste(-1)
		pid = b.confirm()
		if pid > 0:
			var pp: Piste = area.get_piste(pid)
			print("piste %d couleur=%d (0=verte)" % [pid, pp.difficulty])
			if pp.difficulty == 0:
				break
	tut.notify("built:piste")
	state_line("piste")
	await tap(hud.speed_rect().position + Vector2(hud.speed_rect().size.x * 7.0 / 8.0, hud.speed_rect().size.y * 0.5))
	print("vitesse après toucher ×3 : ", main.get("speed"), " tuto=", tut.current_id())
	await shot("loop_1_tuto_objectifs.png")
	run_until(9.5)
	state_line("9h30")
	await frames(6)
	await shot("loop_2_matin.png")
	run_until(13.0)
	state_line("13h")
	run_until(17.6)
	await frames(6)
	state_line("soir")
	var dr: DayReport = main.get("day_report")
	print("bilan ouvert=", dr.is_open(), " rapport=", main.get("_last_report"))
	await shot("loop_3_bilan.png")
	print("récompenses : ", rewards)
	# Journée suivante via le bouton du bilan.
	dr.next_day_pressed.emit()
	for i: int in 60:
		sim.step(0.5)
	await frames(6)
	state_line("jour2")
	# Suivre les objectifs : restaurant.
	b.select_tool("village")
	b.select_building_type(BuildingCatalog.RESTAURANT)
	var spot: Building = village.find_spot(BuildingCatalog.RESTAURANT, village.buildings[0].xz + Vector2(0, 30), 0)
	if spot != null:
		b.tap_ground(spot.xz)
	print("restaurant id=", b.confirm(), " err=", b.last_error)
	b.select_tool("")
	main.call("evaluate_progression")
	state_line("restaurant")
	run_until(17.6)
	state_line("soir2")
	print("rapport2=", main.get("_last_report"))
	print("récompenses : ", rewards)
	# Payer deux fois ? Rejouer l'évaluation ne doit rien reverser.
	var m0: int = sim.economy.money
	for i: int in 5:
		main.call("evaluate_progression")
	print("argent stable après 5 évaluations : ", m0 == sim.economy.money)


## Interface : bulles du tutoriel, outil Village (cartes), fiche, Démolir, objectifs, bilan — à la taille QA_SIZE.
func scen_ui() -> void:
	var tut: Tutorial = main.get("tutorial")
	var hud: Hud = main.get("hud")
	var b: BuildController = main.get("build")
	var village: Village = main.get("village")
	var sim: ResortSim = main.get("sim")
	var pre: String = "ui_" + OS.get_environment("QA_SIZE") + "_"
	await frames(4)
	await shot(pre + "1_bienvenue.png")
	print("HUD ", hud.panel_rects())
	await tap(tut._next.get_global_rect().get_center())
	await tap(hud.tool_button_rect("lifts").get_center())
	await frames(30)
	await shot(pre + "2_place_lift.png")
	tut.skip()
	var lift: Lift = build_tuto_lift()
	b.select_tool("pistes")
	var top: Vector2 = Vector2(lift.top.x, lift.top.z)
	var bot: Vector2 = Vector2(lift.bottom.x, lift.bottom.z)
	for p: Vector2 in [top, top.lerp(bot, 0.5) + Vector2(90, 0), bot + Vector2(20, -10)]:
		b.tap_ground(p)
	b.confirm()
	b.select_tool("")
	hud.clear_tool()
	await tap(hud.tool_button_rect("village").get_center())
	await frames(40)
	await shot(pre + "3_village_cartes.png")
	print("PERF village cartes draw_calls=%d primitives=%d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	b.select_building_type(BuildingCatalog.RESTAURANT)
	var spot: Building = village.find_spot(BuildingCatalog.RESTAURANT, village.buildings[0].xz + Vector2(0, 30), 0)
	b.tap_ground(spot.xz)
	await frames(10)
	await shot(pre + "4_fantome.png")
	b.confirm()
	b.select_tool("")
	hud.clear_tool()
	b.tap_ground(village.buildings[0].xz)
	await frames(30)
	await shot(pre + "5_fiche.png")
	b.close_sheet()
	await tap(hud.tool_button_rect("demolish").get_center())
	b.tap_ground(village.buildings[0].xz)
	await frames(10)
	await shot(pre + "6_demolir_billetterie.png")
	print("démolir billetterie : err=", b.last_error, " cible=", b.demolish_target)
	b.select_tool("")
	hud.clear_tool()
	(main.get("objectives") as ObjectivesPanel).toggle()
	await frames(30)
	await shot(pre + "7_objectifs.png")
	(main.get("objectives") as ObjectivesPanel).close()
	run_until(17.6)
	await frames(20)
	await shot(pre + "8_bilan.png")


func dc() -> String:
	await frames(3)
	await RenderingServer.frame_post_draw
	return "draw_calls=%d primitives=%d objets=%d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)]


func count_canvas(n: Node) -> int:
	var c: int = 1 if (n is CanvasItem and (n as CanvasItem).is_visible_in_tree()) else 0
	for ch: Node in n.get_children():
		c += count_canvas(ch)
	return c


## Draw calls : vue station, outil Village (cartes), puis cartes masquées, puis toute l'interface masquée.
func scen_perf() -> void:
	(main.get("tutorial") as Tutorial).skip()
	var hud: Hud = main.get("hud")
	var b: BuildController = main.get("build")
	var bar: BuildBar = main.get("build_bar")
	build_tuto_lift()
	b.select_tool("")
	await frames(60)
	var rig: CameraRig = main.get("rig")
	var village: Village = main.get("village")
	var c: Vector2 = village.buildable_rect().get_center() + Vector2(0, 45)
	var hf: Heightfield = main.get("heightfield")
	rig.focus_on(Vector3(c.x, hf.height_at(c.x, c.y), c.y), 260.0, 0.0)
	await frames(20)
	print("A sans outil          ", await dc(), " canvas=", count_canvas(root))
	await tap(hud.tool_button_rect("village").get_center())
	await frames(40)
	print("B outil Village       ", await dc(), " canvas=", count_canvas(root), " cartes=", count_canvas(bar.picker))
	bar.picker.visible = false
	print("C cartes masquées     ", await dc())
	bar.picker.visible = true
	var layers: Array[CanvasLayer] = []
	for n: Node in root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			layers.append(n as CanvasLayer)
			(n as CanvasLayer).visible = false
	print("D toute l'UI masquée  ", await dc())
	for l: CanvasLayer in layers:
		l.visible = true
		print("   + couche ", l.name, " (", l.get_class(), " ", l.get_script().get_global_name() if l.get_script() != null else "", ") ", await dc())
	var base: String = await dc()
	print("HUD détail, base ", base)
	for ch: Node in hud.root.get_children():
		if ch is CanvasItem and (ch as CanvasItem).visible:
			(ch as CanvasItem).visible = false
			print("   - ", ch.name, " ", ch.get_class(), " ", await dc())
			(ch as CanvasItem).visible = true
	b.markers.visible = false
	print("E sans repères 3D     ", await dc())
	b.markers.visible = true
	var labels: int = 0
	for n: Node in bar.picker.find_children("*", "Label", true, false):
		labels += 1
	for n: Node in bar.picker.find_children("*", "Label", true, false):
		(n as Label).visible = false
	print("F cartes sans textes  ", await dc())
	for n: Node in bar.picker.find_children("*", "Label", true, false):
		(n as Label).visible = true
	for n: Node in bar.picker.find_children("*", "Label", true, false):
		(n as Label).add_theme_constant_override("outline_size", 0)
	print("G textes sans contour ", await dc())
	for n: Node in bar.picker.find_children("*", "Badge", true, false):
		(n as Control).visible = false
	var badges: int = 0
	for n: Node in bar.picker.find_children("*", "", true, false):
		if n.get_script() != null and (n as Object).get_script().get_global_name() == "":
			badges += 1
	print("cartes : labels=", labels, " enfants=", bar.picker.find_children("*", "", true, false).size())


func nodes() -> String:
	return "noeuds=%d orphelins=%d objets=%d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)]


## Cycles construire / démolir (bâtiment, remontée, piste) : nombre de nœuds et argent.
func scen_leak() -> void:
	(main.get("tutorial") as Tutorial).skip()
	var b: BuildController = main.get("build")
	var village: Village = main.get("village")
	var sim: ResortSim = main.get("sim")
	var lift: Lift = build_tuto_lift()
	b.select_tool("")
	await frames(10)
	print("avant  ", nodes(), " argent=", sim.economy.money)
	var top: Vector2 = Vector2(lift.top.x, lift.top.z)
	var bot: Vector2 = Vector2(lift.bottom.x, lift.bottom.z)
	for i: int in 15:
		b.select_tool("village")
		b.select_building_type(BuildingCatalog.RESTAURANT)
		var spot: Building = village.find_spot(BuildingCatalog.RESTAURANT, village.buildings[0].xz + Vector2(0, 30), 0)
		b.tap_ground(spot.xz)
		var m0: int = sim.economy.money
		var id: int = b.confirm()
		var cost: int = m0 - sim.economy.money
		if id <= 0:
			print("cycle %d : construction refusée : %s (spot=%s)" % [i, b.last_error, spot])
			break
		b.select_tool("demolish")
		b.tap_ground(village.get_building(id).xz)
		var refund: int = b.confirm_demolish()
		b.select_tool("pistes")
		for p: Vector2 in [top, top.lerp(bot, 0.5) + Vector2(90, 0), bot + Vector2(20, -10)]:
			b.tap_ground(p)
		var m1: int = sim.economy.money
		var pid: int = b.confirm()
		var pcost: int = m1 - sim.economy.money
		await frames(2)
		b.select_tool("demolish")
		var pp: Piste = (main.get("ski_area") as SkiArea).get_piste(pid)
		b.tap_ground(Vector2(pp.path[pp.path.size() / 2].x, pp.path[pp.path.size() / 2].z))
		var prefund: int = b.confirm_demolish()
		b.select_tool("")
		await frames(2)
		if i == 0 or i == 14:
			print("cycle %d : restaurant coût=%d remb=%d ; piste coût=%d remb=%d" % [i, cost, refund, pcost, prefund])
	await frames(10)
	print("après  ", nodes(), " argent=", sim.economy.money)


## Draw calls et temps d'image en vue station, avec skieurs en piste à ×3 (téléski + verte, journée avancée).
func scen_perfski() -> void:
	(main.get("tutorial") as Tutorial).skip()
	var b: BuildController = main.get("build")
	var lift: Lift = build_tuto_lift()
	b.select_tool("pistes")
	var top: Vector2 = Vector2(lift.top.x, lift.top.z)
	var bot: Vector2 = Vector2(lift.bottom.x, lift.bottom.z)
	for i: int in range(0, 7):
		var f: float = float(i) / 6.0
		b.tap_ground(top.lerp(bot, f) + Vector2(sin(f * PI) * 70.0, 0.0))
	print("piste id=%d err=%s" % [b.confirm(), b.last_error])
	b.select_tool("")
	main.call("set_speed", 3)
	var sim: Object = main.get("sim")
	var clock: GameClock = sim.get("clock")
	while clock.minute_of_day() < 11 * 60:
		sim.call("step", 1.0)
	await frames(30)
	var rig: CameraRig = main.get("rig")
	var hf: Heightfield = main.get("heightfield")
	var c: Vector2 = top.lerp(bot, 0.6)
	rig.focus_on(Vector3(c.x, hf.height_at(c.x, c.y), c.y), 450.0, 0.0)
	await frames(30)
	print("PERFSKI %02d:%02d skieurs=%d visiteurs=%d " % [clock.minute_of_day() / 60, clock.minute_of_day() % 60,
		(sim.get("skiers") as Array).size(), int(sim.call("visitors_today"))], await dc())
	var t0: int = Time.get_ticks_usec()
	await frames(60)
	print("PERFSKI temps moyen d'image (llvmpipe) = %.1f ms" % (float(Time.get_ticks_usec() - t0) / 60000.0))
	print("PERFSKI process=%.2f ms" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0))
	var ts: int = Time.get_ticks_usec()
	sim.call("step", 1.0)
	print("PERFSKI coût CPU de la simulation : %.1f ms par seconde de simulation (%d skieurs)" % [
		float(Time.get_ticks_usec() - ts) / 1000.0, (sim.get("skiers") as Array).size()])
	await shot("perfski.png")


## Primitives en vue de départ (interface masquée : seul le monde compte), puis en vue lointaine.
func scen_perfstart() -> void:
	(main.get("tutorial") as Tutorial).skip()
	await frames(30)
	var terrain_tris: int = 0
	var backdrop_tris: int = 0
	for n: Node in main.get_children():
		if n is TerrainView:
			terrain_tris = ((n as MeshInstance3D).mesh as ArrayMesh).surface_get_array_len(0) / 3
		elif n is BackdropView:
			backdrop_tris = (n as BackdropView).triangle_count()
	print("PERFSTART relief=%d triangles, décor lointain=%d triangles, total=%d ; arbres=%d" % [terrain_tris, backdrop_tris,
		terrain_tris + backdrop_tris, (main.get("forest") as ForestView).tree_count])
	await shot("perfstart_ui.png")
	var layers: Array[CanvasLayer] = []
	for n: Node in root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			layers.append(n as CanvasLayer)
			(n as CanvasLayer).visible = false
	print("PERFSTART vue de départ (sans UI) ", await dc())
	var rig: CameraRig = main.get("rig")
	var hf: Heightfield = main.get("heightfield")
	var s: float = hf.world_size()
	rig.focus_on(Vector3(s * 0.5, 0.0, s * 0.6), rig.max_distance, 0.0)
	await frames(90)
	print("PERFSTART vue lointaine (sans UI) ", await dc())
	await shot("perfstart_loin.png")
	for l: CanvasLayer in layers:
		l.visible = true
