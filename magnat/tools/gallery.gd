extends SceneTree
## Planche de contrôle des modèles d'un territoire, posés côte à côte dans la lumière du jeu.
## xvfb-run … godot --path . --script res://tools/gallery.gd -- out.png <territoire 1 à 5> [summer] [yaw]

func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	OS.set_environment("MAGNAT_SAVE", "off")
	DisplayServer.window_set_size(Vector2i(1500, 620))
	root.size = Vector2i(1500, 620)
	City.place = int(a[1])
	var summer: bool = a.size() > 2 and a[2] == "1"
	var w: Node3D = Node3D.new()
	root.add_child(w)
	var cyc: DayCycle = DayCycle.new()
	cyc.hour = 10.0
	cyc.cover = 0.0 if summer else 0.75
	w.add_child(cyc)
	cyc.sun.directional_shadow_max_distance = 160.0
	var f: KitField = KitField.new()
	f.mat = KitLook.instanced_material()
	(f.mat as ShaderMaterial).set_shader_parameter("cover", cyc.cover)
	w.add_child(f)
	var g: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(400, 400)
	g.mesh = pm
	var gm: StandardMaterial3D = StandardMaterial3D.new()
	gm.albedo_color = Color("5c7a3a") if summer else Color("e4e8ee")
	g.material_override = gm
	w.add_child(g)
	var x: float = -44.0
	var i: int = 0
	for k: String in ["chalet", "boutique", "immeuble3", "immeuble", "hotel"]:
		var m: String = VillageLook.local(k)
		var wd: float = float(VillageLook.dims(m)[0])
		x += wd * 0.5
		f.put(i, m, Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)), Color(float(VillageLook.row(i)), 0.0, 0.37 * i, 0.0), 15.0)
		x += wd * 0.5 + 4.5
		i += 1
	var cam: Camera3D = Camera3D.new()
	cam.fov = 30.0
	w.add_child(cam)
	var yaw: float = deg_to_rad(float(a[3]) if a.size() > 3 else -14.0)
	cam.look_at_from_position(Vector3(sin(yaw) * 84.0, 30.0, cos(yaw) * 84.0), Vector3(0, 6, 0))
	cam.make_current()
	for t: int in 12:
		await process_frame
		cyc.apply()
		f.update(cam, 0.1, true)
	root.get_texture().get_image().save_png(a[0])
	quit()
