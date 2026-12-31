extends SceneTree
## Studio : modèles du kit posés sur la neige, dans la lumière du jeu.
## xvfb-run … godot --path . --script res://tools/studio.gd -- out.png "modele:ligne:x:y:z[:lacet[:echelle]] …" dist hauteur_visee lacet site [heure] [LxH]

func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	OS.set_environment("MAGNAT_SAVE", "off")
	var size: Vector2i = Vector2i(1500, 900)
	if a.size() > 7:
		size = Vector2i(int(a[7].get_slice("x", 0)), int(a[7].get_slice("x", 1)))
	DisplayServer.window_set_size(size)
	root.size = size
	root.msaa_3d = Viewport.MSAA_4X
	var w: Node3D = Node3D.new()
	root.add_child(w)
	var cyc: DayCycle = DayCycle.new()
	cyc.hour = float(a[6]) if a.size() > 6 else 10.0
	cyc.cover = 0.75
	w.add_child(cyc)
	cyc.sun.directional_shadow_max_distance = 90.0
	var mat: ShaderMaterial = KitLook.instanced_material()
	mat.set_shader_parameter("cover", 0.75)
	var g: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(600, 600)
	g.mesh = pm
	var gm: StandardMaterial3D = StandardMaterial3D.new()
	gm.albedo_color = Color("8f9bab")
	g.material_override = gm
	w.add_child(g)
	for item: String in a[1].split(" ", false):
		var q: PackedStringArray = item.split(":")
		var mm: MultiMeshInstance3D = SkiView.kit_mm(q[0], mat, 1)
		mm.multimesh.set_instance_transform(0, Transform3D(Basis(Vector3.UP, deg_to_rad(float(q[5]) if q.size() > 5 else 0.0)).scaled(Vector3.ONE * (float(q[6]) if q.size() > 6 else 1.0)),
			Vector3(float(q[2]), float(q[3]), float(q[4]))))
		mm.multimesh.set_instance_custom_data(0, Color(float(q[1]), 0.0, 0.0, 0.0))
		w.add_child(mm)
	var cam: Camera3D = Camera3D.new()
	cam.fov = 32.0
	w.add_child(cam)
	var yaw: float = deg_to_rad(float(a[4]))
	var pit: float = deg_to_rad(float(a[5]))
	var aim: Vector3 = Vector3(0.0, float(a[3]), 0.0)
	cam.look_at_from_position(aim + Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit)) * float(a[2]), aim)
	cam.make_current()
	for i: int in 10:
		await process_frame
		cyc.apply()
	await RenderingServer.frame_post_draw
	print(error_string(root.get_viewport().get_texture().get_image().save_png(a[0])))
	quit()
