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
			var m: GroupMap = GroupMap.new()
			m.group = g
			m.current_site = ResortGroup.ORIGIN
			m.station_money = 186400
			root.add_child(m)
			m.select(ResortGroup.ORIGIN)
		_:
			var l: LoadingScreen = LoadingScreen.new()
			root.add_child(l)
			l.set_progress(0.6, "Plantation des forêts…")
	for i: int in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
