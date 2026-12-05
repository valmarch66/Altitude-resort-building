extends SceneTree
## Capture d'un écran d'interface isolé, en portrait iPhone (390 x 844 pt, ×2).
## Usage : xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture_ui.gd -- out.png loading

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://ui.png"
	var what: String = args[1] if args.size() > 1 else "loading"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "2")
	DisplayServer.window_set_position(Vector2i.ZERO)
	DisplayServer.window_set_size(Vector2i(780, 1688))
	root.size = Vector2i(780, 1688)
	for i: int in 3:
		await process_frame
	match what:
		"title":
			var t: TitleScreen = TitleScreen.new()
			t.set_career(true, "Saison 1 · 14 janvier · 3 étoiles")
			root.add_child(t)
		"group":
			# Carte du massif (étape 10) : origine 4 étoiles, Village d'alpage ouvert, deux sites à ouvrir.
			var g: ResortGroup = ResortGroup.new()
			g.note_station(ResortGroup.ORIGIN, 4, 186400, 52)
			g.deposit(ResortGroup.ORIGIN, 160000, 200000)
			g.open_site("alpage")
			g.note_station("alpage", 1, 61200, 18)
			g.record_day(ResortGroup.ORIGIN, 412300)
			g.record_day("alpage", 38900)
			for pr: int in [17800, 19400, 21000]:
				g.record_profit(ResortGroup.ORIGIN, pr)
			for pr: int in [2100, 3600]:
				g.record_profit("alpage", pr)
			var m: GroupMap = GroupMap.new()
			m.group = g
			m.current_site = ResortGroup.ORIGIN
			m.station_money = 186400
			root.add_child(m)
			m.select(ResortGroup.ORIGIN)
		"report":
			# Bilan du soir (étape 11) : bloc Damage avec la qualité de neige et le choix des pistes.
			var t: Object = load("res://tests/test_grooming.gd").new()
			var gm: Dictionary = t.call("_game")
			var sim: ResortSim = gm["sim"]
			var area: SkiArea = gm["area"]
			var hf: Heightfield = area.heightfield
			for side: float in [-260.0, 40.0]:
				var pts: PackedVector2Array = PackedVector2Array()
				for d: float in [289.0, 200.0, 110.0, 25.0]:
					pts.append(hf.fall_line(d, Heightfield.Lane.CENTER) + Vector2(side, 0.0))
				var p: Piste = Piste.create(hf, pts)
				if p.is_valid():
					area.add_piste(p)
			var rep: Array = [{}]
			sim.day_ended.connect(func(r: Dictionary) -> void: rep[0] = r)
			for i: int in 12000:
				sim.step(0.1)
				if not (rep[0] as Dictionary).is_empty():
					break
			var dr: DayReport = DayReport.new()
			root.add_child(dr)
			dr.show_report(rep[0], {"suggested_price": sim.suggested_ticket_price(), "stars": 2})
			dr.staff_change_requested.connect(func(w: String, v: int) -> void:
				sim.set_staff(w, v)
				dr.set_staff_info(sim.staff_info()))
			for i: int in 5:
				await process_frame
			var sc: ScrollContainer = dr.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
			var card: Control = dr.find_child("StaffCard", true, false) as Control
			if sc != null and card != null:
				sc.ensure_control_visible(card)
				await process_frame
				sc.scroll_vertical = int(card.get_global_rect().position.y - sc.get_global_rect().position.y) + sc.scroll_vertical - 40
		_:
			var l: LoadingScreen = LoadingScreen.new()
			root.add_child(l)
			l.set_progress(0.6, "Plantation des forêts…")
	for i: int in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
