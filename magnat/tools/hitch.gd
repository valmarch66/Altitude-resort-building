## Relevé des à-coups : temps de calcul de chaque image pendant que le jeu tourne (images non dessinées).
## MAGNAT_SAVE=off xvfb-run -a godot --fixed-fps 60 --path . --script res://tools/hitch.gd -- --speed=2
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts: Dictionary = {"page": "hameau_2y", "days": "60", "level": "6", "nohud": "0"}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	OS.set_environment("MAGNAT_SAVE", "off")
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set_meta("capture_opts", opts)
	root.add_child(main)
	for i: int in 4:
		await process_frame
	main.call("capture_setup", opts)
	for i: int in 30:
		await process_frame
	var hud: Hud = main.get("hud") as Hud
	var game: Game = main.get("game") as Game
	hud.close_sheet()
	RenderingServer.render_loop_enabled = false   # demande --fixed-fps 60 ; à retirer si le jeu gagne des particules GPU
	hud.set_speed(int(opts.get("speed", "1")))
	(main.get("view") as StationView).trace = true
	var all: PackedFloat32Array = PackedFloat32Array()
	var last: int = Time.get_ticks_usec()
	var bad: Dictionary = {}
	for i: int in 1500:
		var day: int = game.day
		await process_frame
		var now: int = Time.get_ticks_usec()
		var ms: float = float(now - last) / 1000.0
		last = now
		all.append(ms)
		if ms > 12.0:
			var k: String = "jour" if game.day != day else "autre"
			if game.day != day and game.day % 30 == 0:
				k = "mois"
			(bad.get_or_add(k, []) as Array).append(snappedf(ms, 0.1))
	all.sort()
	print("jours joués jusqu'à ", game.day, " ; médiane %.1f ms, 95e %.1f, 99e %.1f, max %.1f" % [all[750], all[1425], all[1485], all[1499]])
	for k2: String in bad:
		var arr: Array = bad[k2]
		arr.sort()
		print(k2, " : ", arr.size(), " images de plus de 12 ms, dernières ", arr.slice(-6))
	var t: int = Time.get_ticks_usec()
	for q: int in 30:
		main.call("_process", 0.0001)
	print("main._process %.0f us" % (float(Time.get_ticks_usec() - t) / 30.0))
	t = Time.get_ticks_usec()
	(main.get("view") as StationView).refresh()
	print("vue.refresh %.1f ms" % (float(Time.get_ticks_usec() - t) / 1000.0))
	t = Time.get_ticks_usec()
	hud.refresh_bar()
	print("hud.refresh_bar %.1f ms" % (float(Time.get_ticks_usec() - t) / 1000.0))
	t = Time.get_ticks_usec()
	game.step_day()
	print("step_day %.1f ms" % (float(Time.get_ticks_usec() - t) / 1000.0))
	t = Time.get_ticks_usec()
	var txt: String = JSON.stringify(game.to_dict())
	print("sauvegarde %.1f ms, %d signes" % [float(Time.get_ticks_usec() - t) / 1000.0, txt.length()])
	quit()
