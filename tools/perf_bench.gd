extends SceneTree
## Banc de mesure de fluidité : station de jeu courante (téléski + piste, skieurs en piste à ×3, vue
## station), puis 180 images mesurées : temps CPU des scripts par image (Performance.TIME_PROCESS),
## temps d'image total, appels de dessin, primitives, échelle 3D.
## Usage :
##   CPU seul : godot --headless --path . --script res://tools/perf_bench.gd -- [auto|high|economy]
##   Rendu    : xvfb-run -a -s "-screen 0 1200x1800x24" godot --path . --script res://tools/perf_bench.gd -- economy
## Le rendu du conteneur est logiciel (llvmpipe) : le temps d'image n'y vaut que pour comparer.

var main: Node


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var want: String = args[0] if args.size() > 0 else "auto"
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "1.5" if OS.get_environment("BENCH_SAVE") != "" else "3")
	OS.set_environment("ALTITUDE_SAVE", "off")
	var px: Vector2i = Vector2i(390, 844) * 3 / 2   # 585x1266 : moitié d'un iPhone ×3 (llvmpipe)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	# BENCH_SAVE=res://… : station chargée depuis une sauvegarde (copiée dans user://bench.json).
	var save_src: String = OS.get_environment("BENCH_SAVE")
	if save_src != "":
		OS.set_environment("ALTITUDE_SAVE", "")
		DirAccess.copy_absolute(ProjectSettings.globalize_path(save_src), ProjectSettings.globalize_path("user://bench.json"))
		main.set("save_path", "user://bench.json")
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	await _frames(5)
	var tut: Tutorial = main.get("tutorial")
	if tut != null:
		tut.skip()
	var q: Object = main.get("quality")
	if q != null:
		# Accès dynamique : le banc tourne aussi sur une version sans réglage de qualité (mesure « avant »).
		q.set("mobile_override", 1)
		q.set("density_override", 3.0)
		q.set("base_level", 1)
		q.call("set_mode", {"high": 1, "economy": 2}.get(want, 0), false)
	# BENCH_WEATHER=0|1|2 (grand beau, neige fraîche, mauvais temps) : météo imposée, chute de neige comprise.
	if OS.get_environment("BENCH_WEATHER") != "":
		var w: int = int(OS.get_environment("BENCH_WEATHER"))
		(main.get("sim") as ResortSim).events.weather_today = w
		var look: Vector2 = EventView.weather_look(w)
		var atmo: Atmosphere = main.get("atmosphere")
		atmo.set_weather(look.x, look.y)
		atmo.settle_weather()
	if save_src != "":
		await _bench_loaded(want, q)
		return
	var b: BuildController = main.get("build")
	var village: Village = main.get("village")
	var z: Rect2 = village.buildable_rect()
	var bottom: Vector2 = Vector2(z.get_center().x, z.position.y - 25.0)
	b.select_tool("lifts")
	b.tap_ground(bottom)
	b.tap_ground(bottom + Vector2(0.0, -300.0))
	var lift: Lift = (main.get("ski_area") as SkiArea).get_lift(b.confirm())
	b.select_tool("pistes")
	var top: Vector2 = Vector2(lift.top.x, lift.top.z)
	var bot: Vector2 = Vector2(lift.bottom.x, lift.bottom.z)
	for i: int in range(0, 7):
		var f: float = float(i) / 6.0
		b.tap_ground(top.lerp(bot, f) + Vector2(sin(f * PI) * 70.0, 0.0))
	b.confirm()
	b.select_tool("")
	main.call("set_speed", 3)
	var sim: Object = main.get("sim")
	var clock: GameClock = sim.get("clock")
	while clock.minute_of_day() < 11 * 60:
		sim.call("step", 1.0)
	var rig: CameraRig = main.get("rig")
	var hf: Heightfield = main.get("heightfield")
	var c: Vector2 = top.lerp(bot, 0.6)
	rig.focus_on(Vector3(c.x, hf.height_at(c.x, c.y), c.y), 450.0, 0.0)
	await _frames(40)
	await _measure(want, q, sim)
	quit()


## Vue station d'une partie chargée : cadrage sur le milieu des remontées, à 11 h, skieurs en piste.
func _bench_loaded(want: String, q: Object) -> void:
	main.set("save_path", "")
	var area: SkiArea = main.get("ski_area")
	var sim: Object = main.get("sim")
	var clock: GameClock = sim.get("clock")
	main.call("set_speed", 3)
	var guard: int = 0
	while clock.minute_of_day() < 11 * 60 and guard < 20000:
		sim.call("step", 1.0)
		guard += 1
	var c: Vector3 = Vector3.ZERO
	for l: Lift in area.lifts:
		c += (l.top + l.bottom) * 0.5
	c /= maxf(1.0, float(area.lifts.size()))
	var rig: CameraRig = main.get("rig")
	rig.focus_on(c, float(OS.get_environment("BENCH_DIST")) if OS.get_environment("BENCH_DIST") != "" else 900.0, 0.0)
	await _frames(40)
	if OS.get_environment("BENCH_SHOT") != "":
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(OS.get_environment("BENCH_SHOT"))
	await _measure(want, q, sim)
	if OS.get_environment("BENCH_SPLIT") != "":
		await _split()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://bench.json"))
	quit()


## Part de chaque enfant direct de Main : primitives et appels de dessin retirés quand on le masque.
func _split() -> void:
	await _frames(3)
	var base_p: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var base_d: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("SPLIT base primitives=%d draw_calls=%d" % [base_p, base_d])
	for n: Node in main.get_children():
		if not (n is Node3D or n is CanvasLayer) or not n.get("visible"):
			continue
		n.set("visible", false)
		await _frames(3)
		var p: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var d: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		n.set("visible", true)
		if base_p - p > 2000 or base_d - d > 2:
			print("SPLIT %s (%s) primitives=%d draw_calls=%d" % [n.name, n.get_class() if n.get_script() == null else (n.get_script() as Script).get_global_name(), base_p - p, base_d - d])
	var atm: Atmosphere = main.get("atmosphere")
	if atm != null and atm.sun != null:
		atm.sun.shadow_enabled = false
		await _frames(3)
		print("SPLIT ombres primitives=%d draw_calls=%d" % [
			base_p - RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			base_d - RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		atm.sun.shadow_enabled = true


func _measure(want: String, q: Object, sim: Object) -> void:
	Engine.max_fps = 0   # mesure : sans plafond, le temps d'image = coût réel (CPU seul en --headless)
	var n: int = 180
	var proc_sum: float = 0.0
	var proc_max: float = 0.0
	var dc_sum: int = 0
	var prim_sum: int = 0
	var t0: int = Time.get_ticks_usec()
	for i: int in n:
		await process_frame
		var p: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		proc_sum += p
		proc_max = maxf(proc_max, p)
		dc_sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prim_sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var frame_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
	var vp: Viewport = root
	print("BENCH mode=%s skieurs=%d moniteur_process=%.2f ms (max %.2f) image=%.2f ms draw_calls=%d primitives=%d echelle3d=%.2f msaa=%d %s" % [
		want, (sim.get("skiers") as Array).size(), proc_sum / n, proc_max, frame_ms, dc_sum / n, prim_sum / n,
		vp.scaling_3d_scale, vp.msaa_3d, String(q.call("summary")) if q != null else "(sans réglage)"])


func _frames(k: int) -> void:
	for i: int in k:
		await process_frame
