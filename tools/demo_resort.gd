extends SceneTree
## Construit une petite station via le BuildController de la scène principale, puis capture.
## Usage : xvfb-run … godot --script res://tools/demo_resort.gd -- out.png [far|near|village|lift]
## (ALTITUDE_HOUR fixe l'heure). Sert de vérification d'intégration de bout en bout.

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "res://out/demo.png"
	var view: String = args[1] if args.size() > 1 else "far"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.get("build") == null:
		await process_frame
	var hf: Heightfield = main.get("heightfield")
	var b: BuildController = main.get("build")
	var s: float = hf.world_size()
	var ax: Callable = func(v: float, du: float = 0.0) -> Vector2:
		return hf.from_v1_uv(0.5 + du, v)   # repère de la carte v1, transposé
	var built: Array[String] = []
	# Télésiège central, téléski débutant à gauche.
	b.select_tool("lifts")
	b.set_lift_kind(Lift.Kind.CHAIR)
	b.tap_ground(ax.call(0.80, 0.02))
	b.tap_ground(ax.call(0.36, 0.02))
	built.append("chair=%d" % b.confirm())
	b.select_tool("lifts")
	b.set_lift_kind(Lift.Kind.TBAR)
	b.tap_ground(ax.call(0.80, -0.07))
	b.tap_ground(ax.call(0.66, -0.07))
	built.append("tbar=%d" % b.confirm())
	# Pistes : verte (téléski), bleue en diagonale, rouge, noire depuis le télésiège.
	var pistes: Array = [
		[ax.call(0.66, -0.075), ax.call(0.72, -0.10), ax.call(0.80, -0.075)],
		[ax.call(0.36, 0.0), ax.call(0.45, -0.09), ax.call(0.58, -0.02), ax.call(0.70, -0.06), ax.call(0.80, -0.02)],
		[ax.call(0.36, 0.04), ax.call(0.50, 0.07), ax.call(0.66, 0.06), ax.call(0.80, 0.03)],
	]
	for pts: Array in pistes:
		b.select_tool("pistes")
		for p: Vector2 in pts:
			b.tap_ground(p)
		var st: Dictionary = b.status()
		built.append("piste=%d %s" % [b.confirm(), str(st.get("error", ""))])
	b.select_tool("")
	print("construit : ", built, " argent restant ", b.money)
	var rig: CameraRig = main.get("rig")
	match view:
		"lift":
			var l: Lift = (main.get("ski_area") as SkiArea).lifts[0]
			rig.target = l.bottom
			rig.distance = 150.0
			rig.yaw_deg = 30.0
		"near":
			var c: Vector2 = hf.from_v1_uv(0.5, 0.66)
			rig.target = Vector3(c.x, hf.height_at(c.x, c.y), c.y)
			rig.distance = 520.0
			rig.yaw_deg = 14.0
	for i: int in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var rs: String = "draw_calls=%d primitives=%d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	print("perf ", view, " ", rs)
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
