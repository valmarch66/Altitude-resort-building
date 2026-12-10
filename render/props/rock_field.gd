class_name RockField
extends Node3D
## Blocs rocheux facettés gris chaud, demi-enfouis, saupoudrés de neige sur le dessus.
## 3 formes (MultiMesh chacune : 3 appels de dessin), teinte par instance via INSTANCE_CUSTOM.

const ROCK: Color = Color(0.32, 0.31, 0.31)
const SNOW: Color = Color(0.94, 0.93, 0.91)
const VARIANTS: int = 3

const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;

void vertex() {
	if (UV.y > 0.5 && UV.y < 1.5) {
		COLOR.rgb *= INSTANCE_CUSTOM.rgb;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
"""

var rock_count: int = 0
var _instances: Array[Array] = []   ## par variante : paires [Transform3D, teinte] (pour clear_corridor)


## Place jusqu'à `max_rocks` rochers : pentes raides (30–46°), lisières (`edge_points`, ex.
## ForestView.edge_points) et quelques blocs erratiques en prairie. Renvoie le nombre placé.
func build(hf: Heightfield, seed_value: int, max_rocks: int = 260, keep_clear: Array[Rect2] = [], edge_points: PackedVector3Array = PackedVector3Array()) -> int:
	var rng: SimRng = SimRng.new(seed_value)
	var s: float = hf.world_size()
	var per_variant: Array[Array] = [[], [], []]
	var placed: int = 0
	# 1) Amas sur les pentes raides, en bordure des barres rocheuses.
	var steep_budget: int = int(max_rocks * 0.7)
	var attempts: int = max_rocks * 40
	while placed < steep_budget and attempts > 0:
		attempts -= 1
		var x: float = rng.range_float(10.0, s - 10.0)
		var z: float = rng.range_float(10.0, s - 10.0)
		var sl: float = hf.slope_deg(x, z)
		if sl < 30.0 or sl > 46.0 or _blocked(keep_clear, x, z):
			continue
		var n: int = rng.range_int(1, 4)
		for c: int in n:
			if placed >= steep_budget:
				break
			var px: float = x + rng.range_float(-9.0, 9.0)
			var pz: float = z + rng.range_float(-9.0, 9.0)
			if _blocked(keep_clear, px, pz):
				continue
			_add(hf, rng, per_variant, px, pz, rng.range_float(2.5, 6.0) * (1.4 if c == 0 else 1.0))
			placed += 1
	# 2) Lisières : blocs plus petits au pied des sapins.
	var edge_budget: int = int(max_rocks * 0.3)
	var e: int = 0
	if edge_points.size() > 0:
		var tries: int = edge_budget * 4
		while e < edge_budget and tries > 0:
			tries -= 1
			var p: Vector3 = edge_points[rng.range_int(0, edge_points.size() - 1)]
			var px: float = p.x + rng.range_float(-7.0, 7.0)
			var pz: float = p.z + rng.range_float(-7.0, 7.0)
			if _blocked(keep_clear, px, pz) or hf.slope_deg(px, pz) > 40.0:
				continue
			_add(hf, rng, per_variant, px, pz, rng.range_float(1.2, 3.0))
			e += 1
	placed += e
	# 3) Blocs erratiques isolés sur les replats.
	attempts = max_rocks * 10
	while placed < max_rocks and attempts > 0:
		attempts -= 1
		var x: float = rng.range_float(10.0, s - 10.0)
		var z: float = rng.range_float(10.0, s - 10.0)
		if hf.slope_deg(x, z) > 22.0 or _blocked(keep_clear, x, z):
			continue
		_add(hf, rng, per_variant, x, z, rng.range_float(1.5, 4.0))
		placed += 1
	for v: int in VARIANTS:
		if per_variant[v].is_empty():
			continue
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true  # requis : sans couleurs, COLOR arrive à zéro en Compatibility
		mm.mesh = rock_mesh(v)
		mm.instance_count = per_variant[v].size()
		for i: int in per_variant[v].size():
			var pair: Array = per_variant[v][i]
			mm.set_instance_transform(i, pair[0])
			mm.set_instance_custom_data(i, pair[1])
			mm.set_instance_color(i, Color.WHITE)
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.set_meta("variant", v)
		# Pas de passe d'ombre (budget iPhone : -14 k triangles en vue station, écart invisible).
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	_instances = per_variant
	rock_count = placed
	return placed


static var _shared_shader: Shader = null


## Shader commun à toutes les variantes (compilé une seule fois).
static func _shader() -> Shader:
	if _shared_shader == null:
		_shared_shader = Shader.new()
		_shared_shader.code = SHADER_CODE
	return _shared_shader


static func _blocked(rects: Array[Rect2], x: float, z: float) -> bool:
	for r: Rect2 in rects:
		if r.grow(4.0).has_point(Vector2(x, z)):
			return true
	return false


func _add(hf: Heightfield, rng: SimRng, out: Array[Array], x: float, z: float, size: float) -> void:
	var y: float = hf.height_at(x, z)
	# Inclinaison partielle selon la pente, rotation libre autour de la verticale.
	var e: float = 2.0
	var nrm: Vector3 = Vector3(hf.height_at(x - e, z) - hf.height_at(x + e, z), 2.0 * e, hf.height_at(x, z - e) - hf.height_at(x, z + e)).normalized()
	var up: Vector3 = Vector3.UP.lerp(nrm, 0.45).normalized()
	var b: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU))
	var axis: Vector3 = Vector3.UP.cross(up)
	if axis.length() > 0.001:
		b = Basis(axis.normalized(), Vector3.UP.angle_to(up)) * b
	var sq: float = rng.range_float(0.75, 1.25)
	b = b.scaled(Vector3(size * sq, size * rng.range_float(0.75, 1.05), size / sq))
	var t: Transform3D = Transform3D(b, Vector3(x, y - size * 0.22, z))
	var k: float = rng.range_float(0.85, 1.12)
	var warm: float = rng.range_float(-0.03, 0.04)
	var tint: Color = Color(k * (1.0 + warm), k, k * (1.0 - warm), 0.0)
	out[rng.range_int(0, VARIANTS - 1)].append([t, tint])


## Rocher de taille ~1 m (rayon), base aplatie, facettes irrégulières ; neige sur les faces hautes.
static func rock_mesh(variant: int) -> ArrayMesh:
	var verts: Array[Vector3] = []
	var faces: Array[Vector3i] = []
	_icosahedron(verts, faces)
	if variant != 2:
		_subdivide(verts, faces)
	for i: int in verts.size():
		var v: Vector3 = verts[i].normalized()
		var j: float = float(SimRng.hash2(i, variant, 4242)) / 4294967295.0
		var rr: float = 0.78 + j * 0.38
		if variant == 1:
			v.y *= 0.8
			v.x *= 1.25
		var p: Vector3 = v * rr
		p.y = maxf(p.y, -0.35)
		verts[i] = p
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _shader()
	var k: MeshKit = MeshKit.new()
	var fi: int = 0
	for f: Vector3i in faces:
		var a: Vector3 = verts[f.x]
		var b: Vector3 = verts[f.y]
		var c: Vector3 = verts[f.z]
		var ctr: Vector3 = (a + b + c) / 3.0
		var n: Vector3 = (c - a).cross(b - a).normalized()
		if n.dot(ctr) < 0.0:
			n = -n
		fi += 1
		if n.y > 0.72 and ctr.y > 0.1:
			k.tri(a, b, c, MeshKit.jitter(SNOW, fi, 0.03), MeshKit.KIND_SNOW, ctr)
		else:
			# Faces tournées vers le bas plus sombres : relief plus lisible.
			var col: Color = MeshKit.jitter(ROCK, fi + variant * 100, 0.12) * lerpf(0.78, 1.04, n.y * 0.5 + 0.5)
			k.tri(a, b, c, col, MeshKit.KIND_TINT, ctr)
	var m: ArrayMesh = k.commit()
	m.surface_set_material(0, mat)
	return m


static func _icosahedron(verts: Array[Vector3], faces: Array[Vector3i]) -> void:
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	for p: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append(p.normalized())
	for f: Vector3i in [Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
			Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
			Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
			Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1)]:
		faces.append(f)


static func _subdivide(verts: Array[Vector3], faces: Array[Vector3i]) -> void:
	var cache: Dictionary = {}
	var out: Array[Vector3i] = []
	for f: Vector3i in faces:
		var ab: int = _mid(verts, cache, f.x, f.y)
		var bc: int = _mid(verts, cache, f.y, f.z)
		var ca: int = _mid(verts, cache, f.z, f.x)
		out.append(Vector3i(f.x, ab, ca))
		out.append(Vector3i(f.y, bc, ab))
		out.append(Vector3i(f.z, ca, bc))
		out.append(Vector3i(ab, bc, ca))
	faces.clear()
	faces.append_array(out)


static func _mid(verts: Array[Vector3], cache: Dictionary, a: int, b: int) -> int:
	var key: int = mini(a, b) * 100000 + maxi(a, b)
	if cache.has(key):
		return cache[key]
	verts.append(((verts[a] + verts[b]) * 0.5).normalized())
	cache[key] = verts.size() - 1
	return verts.size() - 1


## Dégage un couloir (piste) : retire les rochers dont le pied est à moins de `half_width` mètres
## (plan xz, repère local) de la polyligne `path`. Fonctionne aussi en headless. Renvoie le nombre retiré.
func clear_corridor(path: PackedVector3Array, half_width: float) -> int:
	if path.is_empty() or _instances.is_empty():
		return 0
	var removed: int = 0
	for mmi: Node in get_children():
		if not (mmi is MultiMeshInstance3D) or not mmi.has_meta("variant"):
			continue
		var v: int = int(mmi.get_meta("variant"))
		var kept: Array = []
		for pair: Array in _instances[v]:
			var o: Vector3 = (pair[0] as Transform3D).origin
			if ForestView.corridor_distance(path, o.x, o.z, half_width) < half_width:
				removed += 1
			else:
				kept.append(pair)
		if kept.size() == _instances[v].size():
			continue
		_instances[v] = kept
		var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
		mm.instance_count = kept.size()
		for i: int in kept.size():
			mm.set_instance_transform(i, kept[i][0])
			mm.set_instance_custom_data(i, kept[i][1])
			mm.set_instance_color(i, Color.WHITE)
	rock_count -= removed
	return removed
