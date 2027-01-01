extends SceneTree
## Vignettes des biens et des équipements : les vrais modèles du jeu, posés dans la neige, lumière de fin d'après-midi.
## xvfb-run -a -s "-screen 0 1200x900x24" godot --path . --script res://tools/thumbs.gd -- dossier [id ...]
## Chaque image est ensuite convertie en assets/biens/<id>.webp par tools/make_thumbs.py.

const W: int = 960
const H: int = 720
const HOUR: float = 16.9
## id -> [modèle, ligne de teinte, distance, hauteur visée, angle]
const KIND: Dictionary = {
	"chalet": ["chalet", 1, 30.0, 4.4, 32.0], "chalet_luxe": ["chalet_luxe", 9, 36.0, 5.0, 32.0], "ferme": ["ferme", 2, 36.0, 4.6, -34.0], "hotel": ["hotel", 8, 54.0, 7.6, 30.0],
	"residence": ["residence", 5, 52.0, 7.4, -30.0], "immeuble": ["immeuble", 4, 46.0, 7.6, 33.0], "immeuble3": ["immeuble3", 6, 44.0, 6.2, -33.0], "commerce": ["boutique", 0, 34.0, 3.8, 28.0], "terrain": ["traineau", 2, 12.0, 1.4, 28.0],
}
## Silhouettes hautes : on recule et on vise plus haut.
const TALL: Dictionary = {"belvedere": [78.0, 11.0], "palace": [56.0, 6.6], "casino": [54.0, 6.0], "eglise": [56.0, 7.4], "pompiers": [43.0, 4.4], "palais": [46.0, 5.0], "mairie": [43.0, 4.4], "gare": [42.0, 4.0]}
const VILLAGE: Array[String] = ["chalet", "boutique", "immeuble3", "immeuble", "hotel"]


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("MAGNAT_SAVE", "off")
	DisplayServer.window_set_size(Vector2i(W, H))
	root.size = Vector2i(W, H)
	root.msaa_3d = Viewport.MSAA_8X
	var jobs: Dictionary = {}
	for k: String in KIND:
		jobs[k] = KIND[k]
	for id: String in CivicLook.IDS:
		jobs[id] = ["pub_" + id, CivicLook.row(id), 33.0 if id in City.SPACES else 38.0, 2.4, 26.0]
	for t: String in TALL:
		(jobs[t] as Array)[2] = TALL[t][0]
		(jobs[t] as Array)[3] = TALL[t][1]
	for f: int in range(1, VillageLook.FAMILY.size()):
		for v: String in VILLAGE:
			var m: String = VillageLook.FAMILY[f] + "_" + v
			var dims: Array = VillageLook.MODELS[m]
			var big: float = float(dims[2])
			jobs[m] = [m, VillageLook.FIRST_ROW + (f - 1) * VillageLook.FACES + 1, 24.0 + 5.0 * big + (8.0 if v == "hotel" else 0.0), 2.4 + 1.3 * big, 32.0 if f % 2 == 0 else -32.0]
	for id2: String in jobs:
		if a.size() > 1 and not a.slice(1).has(id2):
			continue
		await _shot(out + "/" + id2 + ".png", id2, jobs[id2] as Array)
	quit()


func _shot(path: String, id: String, j: Array) -> void:
	var w: Node3D = Node3D.new()
	root.add_child(w)
	var cyc: DayCycle = DayCycle.new()
	cyc.hour = HOUR
	cyc.cover = 0.75
	w.add_child(cyc)
	cyc.sun.directional_shadow_max_distance = 110.0
	var mat: ShaderMaterial = KitLook.instanced_material()
	mat.set_shader_parameter("cover", 0.34 if id in ["marche", "lavoir", "auguste", "salon"] else 0.75)
	# Fenêtres et lampes allumées : la chaleur des vraies fins de journée en montagne.
	mat.set_shader_parameter("lit", 0.82)
	mat.set_shader_parameter("night", 0.95)
	_put(w, String(j[0]), mat, Transform3D.IDENTITY, float(j[1]))
	for c: Array in (CivicLook.CARS.get(id, []) as Array):
		var line: int = int(c[4]) if int(c[4]) >= 0 else int(j[1])
		_put(w, String(c[0]), mat, Transform3D(Basis(Vector3.UP, deg_to_rad(float(c[3]))), Vector3(float(c[1]), 0.06, float(c[2]))), float(line))
	# Neige ondulée, avec la matière du jeu.
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 70
	var span: float = 150.0
	var pt: Callable = func(i: int, k: int) -> Vector3:
		var x: float = (float(i) / float(n) - 0.5) * span
		var z: float = (float(k) / float(n) - 0.5) * span
		var far: float = smoothstep(13.0, 40.0, Vector2(x, z).length())
		return Vector3(x, -0.02 + far * (0.7 * sin(x * 0.11 + 1.0) * cos(z * 0.09) + 0.3 * sin(x * 0.31) * sin(z * 0.27)) + 0.05 * sin(x * 0.9) * sin(z * 0.8) - 0.05, z)
	st.set_smooth_group(0)
	for i: int in n:
		for k: int in n:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.add_vertex(pt.call(i + q.x, k + q.y) as Vector3)
	st.index()
	st.generate_normals()
	var g: MeshInstance3D = MeshInstance3D.new()
	g.mesh = st.commit()
	var gm: StandardMaterial3D = StandardMaterial3D.new()
	gm.albedo_color = Color(0.80, 0.82, 0.86)
	gm.roughness = 0.85
	gm.normal_enabled = true
	var nt: NoiseTexture2D = NoiseTexture2D.new()
	var fn: FastNoiseLite = FastNoiseLite.new()
	fn.frequency = 0.02
	nt.noise = fn
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 3.0
	gm.normal_texture = nt
	gm.normal_scale = 0.5
	gm.uv1_triplanar = true
	gm.uv1_scale = Vector3.ONE * 0.10
	g.material_override = gm
	w.add_child(g)
	# Sapins du parvis, puis une lisière au fond.
	var tree: ShaderMaterial = KitLook.tree_material()
	tree.set_shader_parameter("cover", 0.8)
	for f: Vector3 in (CivicLook.FIRS.get(id, []) as Array):
		_put(w, "epicea_a", tree, Transform3D(Basis(Vector3.UP, f.x + f.y).scaled(Vector3.ONE * f.z), Vector3(f.x, 0.0, f.y)), 0.0, true)
	var yaw: float = deg_to_rad(float(j[4]))
	var back: Vector3 = -Vector3(sin(yaw), 0.0, cos(yaw))
	var side: Vector3 = Vector3(back.z, 0.0, -back.x)
	for t: int in 26:
		var u: float = (float(t) / 25.0 - 0.5) * 2.0
		var r1: float = fposmod(sin(float(t) * 12.9) * 43758.5, 1.0)
		var p: Vector3 = back * (24.0 + 16.0 * r1 + 4.0 * absf(u)) + side * (u * 44.0)
		_put(w, ["epicea_a", "epicea_b", "epicea_c"][t % 3], tree, Transform3D(Basis(Vector3.UP, r1 * 6.0).scaled(Vector3.ONE * (0.85 + 0.6 * r1)), p), 0.0, true)
	_peaks(w, back, side)
	var cam: Camera3D = Camera3D.new()
	cam.fov = 30.0
	w.add_child(cam)
	var pit: float = deg_to_rad(19.0 if id in CivicLook.IDS else 13.0)
	var aim: Vector3 = Vector3(0.0, float(j[3]), 0.0)
	cam.look_at_from_position(aim + Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit)) * float(j[2]), aim)
	cam.make_current()
	for z: int in 6:
		await process_frame
		cyc.apply()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print(id)
	w.queue_free()
	await process_frame


## Sommets au fond : deux crêtes découpées, la première déjà dans l'ombre bleue, la seconde encore rose.
func _peaks(w: Node3D, back: Vector3, side: Vector3) -> void:
	for c: int in 2:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var far: float = [190.0, 330.0][c] as float
		var prev: Vector3 = Vector3.ZERO
		for i: int in 241:
			var u: float = (float(i) / 240.0 - 0.5) * 2.0
			var x: float = u * far * 0.9
			var h: float = 0.0
			var a: float = 1.0
			for o: int in 5:
				h += a * absf(sin(x * 0.021 * pow(2.1, float(o)) + 1.7 * float(o + c * 3) + 0.6))
				a *= 0.47
			h = (1.9 - h) * ([15.0, 48.0][c] as float) + ([6.0, 14.0][c] as float)
			var p: Vector3 = back * far + side * x + Vector3.UP * h
			if i > 0:
				for v: Vector3 in [prev, p, Vector3(p.x, -12.0, p.z), prev, Vector3(p.x, -12.0, p.z), Vector3(prev.x, -12.0, prev.z)]:
					st.set_color(([Color(0.56, 0.62, 0.78), Color(0.97, 0.80, 0.72)][c] as Color).lerp([Color(0.80, 0.78, 0.84), Color(0.82, 0.76, 0.84)][c] as Color, 1.0 if v.y < 0.0 else 0.0))
					st.add_vertex(v)
			prev = p
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = st.commit()
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_fog = true
		mi.material_override = m
		w.add_child(mi)


func _put(w: Node3D, model: String, mat: Material, xf: Transform3D, row: float, tree: bool = false) -> void:
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = KitMesh.build(model) if tree else KitMesh.build_slots(model)
	mm.instance_count = 1
	mm.set_instance_transform(0, xf)
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(row, 0.05, 0.4, 0.0))
	mi.multimesh = mm
	mi.material_override = mat
	w.add_child(mi)
