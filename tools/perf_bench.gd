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
	OS.set_environment("ALTITUDE_SCREEN_SCALE", "3")
	OS.set_environment("ALTITUDE_SAVE", "off")
	var px: Vector2i = Vector2i(390, 844) * 3 / 2   # 585x1266 : moitié d'un iPhone ×3 (llvmpipe)
	DisplayServer.window_set_size(px)
	root.size = px
	for i: int in 3:
		await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	await _frames(5)
	var tut: Tutorial = main.get("tutorial")
	if tut != null:
		tut.skip()
	var q: Object = main.get("quality")
	if q != null:
		(q as QualitySettings).mobile_override = 1
		(q as QualitySettings).density_override = 3.0
		(q as QualitySettings).base_level = 1
		match want:
			"high":
				(q as QualitySettings).set_mode(QualitySettings.Mode.HIGH, false)
			"economy":
				(q as QualitySettings).set_mode(QualitySettings.Mode.ECONOMY, false)
			_:
				(q as QualitySettings).set_mode(QualitySettings.Mode.AUTO, false)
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
	print("BENCH mode=%s skieurs=%d cpu_scripts=%.2f ms/image (max %.2f) image=%.1f ms draw_calls=%d primitives=%d echelle3d=%.2f msaa=%d %s" % [
		want, (sim.get("skiers") as Array).size(), proc_sum / n, proc_max, frame_ms, dc_sum / n, prim_sum / n,
		vp.scaling_3d_scale, vp.msaa_3d, (q as QualitySettings).summary() if q != null else "(sans réglage)"])
	quit()


func _frames(k: int) -> void:
	for i: int in k:
		await process_frame
