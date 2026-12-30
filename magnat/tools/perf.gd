## Mesure de charge : coût processeur de chaque nœud animé et poids de chaque famille d'objets affichés.
## godot --headless non : il faut un rendu (xvfb-run). Options identiques à capture.gd : --page=hameau_2y --days=60 --level=6
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _prims() -> Vector2i:
	RenderingServer.force_draw(false)
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _all(n: Node, out: Array[Node]) -> void:
	out.append(n)
	for c: Node in n.get_children():
		_all(c, out)


func _run() -> void:
	root.size = Vector2i(390, 844)
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var opts: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	OS.set_environment("MAGNAT_SAVE", "off")
	main.set_meta("capture_opts", opts)
	root.add_child(main)
	for i0: int in 4:
		await process_frame
	main.call("capture_setup", opts)
	for i: int in 20:
		await process_frame
	var rig: CameraRig = main.get("rig") as CameraRig
	var nodes: Array[Node] = []
	_all(root, nodes)
	print("nœuds ", nodes.size())
	var cost: Dictionary = {}
	for n: Node in nodes:
		if n.get_script() != null and n.has_method("_process") and n.is_processing() and n != main:
			var t: int = Time.get_ticks_usec()
			for k: int in 20:
				n.call("_process", 0.016)
			var key: String = (n.get_script() as Script).resource_path.get_file()
			cost[key] = float(cost.get(key, 0.0)) + float(Time.get_ticks_usec() - t) / 20.0
	var keys: Array = cost.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(cost[a]) > float(cost[b]))
	for k2: String in keys.slice(0, 14):
		print("CPU %6.0f us  %s" % [cost[k2], k2])
	(main.get("view") as StationView).set_process(false)
	root.scaling_3d_scale = 0.25
	root.msaa_3d = Viewport.MSAA_DISABLED
	for d: float in [float(opts.get("dist", "200"))]:
		rig.focus_on(Vector3(0.0, 0.0, 0.0), d, 0.0)
		for i2: int in 6:
			await process_frame
			(main.get("view") as StationView).houses.update(root.get_camera_3d(), 0.3)
		var full: Vector2i = _prims()
		print("--- distance %.0f : %d triangles, %d appels" % [d, full.x, full.y])
		var rows: Array[Array] = []
		var planes: Array[Plane] = root.get_camera_3d().get_frustum()
		var all: Array[Node] = []
		_all(main.get("view") as Node, all)
		for n3: Node in all:
			var v: GeometryInstance3D = n3 as GeometryInstance3D
			if v == null or not v.is_visible_in_tree():
				continue
			var tri: int = 0
			if v is MultiMeshInstance3D and (v as MultiMeshInstance3D).multimesh != null:
				var mm: MultiMesh = (v as MultiMeshInstance3D).multimesh
				tri = _tris(mm.mesh) * (mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count)
			elif v is MeshInstance3D:
				tri = _tris((v as MeshInstance3D).mesh)
			if tri < 1500:
				continue
			var box: AABB = v.global_transform * v.get_aabb()
			var seen: bool = true
			for pl: Plane in planes:
				if pl.is_point_over(box.get_support(-pl.normal)):
					seen = false
			rows.append([tri, 1, "%s%s %s/%s %s" % ["" if seen else "(hors champ) ", "ombre" if v.cast_shadow != 0 else "", v.get_parent().name, v.name, v.get_class()]])
		rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
		for r: Array in rows.slice(0, 45):
			print("%8d tri %4d appels  %s" % r)
	quit()


func _tris(m: Mesh) -> int:
	if m == null:
		return 0
	var n: int = 0
	for i: int in m.get_surface_count():
		var idx: int = (m as ArrayMesh).surface_get_array_index_len(i) if m is ArrayMesh else 0
		n += (idx if idx > 0 else (m as ArrayMesh).surface_get_array_len(i) if m is ArrayMesh else m.get_faces().size()) / 3
	return n
