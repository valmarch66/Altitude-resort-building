class_name ForestView
extends Node3D
## Forêt de sapins enneigés en MultiMesh (un appel de dessin par couche, quel que soit le nombre d'arbres).

const FOLIAGE: Color = Color(0.16, 0.33, 0.27)
const FOLIAGE_DARK: Color = Color(0.10, 0.24, 0.21)
const SNOW_CAP: Color = Color(0.95, 0.95, 0.96)
const TRUNK: Color = Color(0.32, 0.22, 0.16)


func build(hf: Heightfield, seed_value: int, max_trees: int = 3500) -> int:
	var rng: SimRng = SimRng.new(seed_value)
	var transforms: Array[Transform3D] = []
	var tints: Array[float] = []
	var s: float = hf.world_size()
	var attempts: int = max_trees * 6
	for i: int in attempts:
		if transforms.size() >= max_trees:
			break
		var x: float = rng.range_float(4.0, s - 4.0)
		var z: float = rng.range_float(4.0, s - 4.0)
		var y: float = hf.height_at(x, z)
		var slope: float = hf.slope_deg(x, z)
		if slope > 33.0 or y > 470.0:
			continue
		# Densité par bosquets : bruit basse fréquence + lisière douce vers la limite des arbres.
		var cluster: float = SimRng.hash2(int(x / 70.0), int(z / 70.0), seed_value) / 4294967295.0
		var line_fade: float = clampf((470.0 - y) / 120.0, 0.0, 1.0)
		# Garder la combe centrale et le fond de vallée dégagés (pistes, village).
		var u: float = x / s
		var v: float = z / s
		var corridor: bool = absf(u - 0.52) < 0.10 and v < 0.85
		if corridor or v > 0.9:
			continue
		if rng.next_float() > cluster * line_fade * 1.25:
			continue
		var scale: float = rng.range_float(1.3, 2.3) * (1.0 - (1.0 - line_fade) * 0.4)
		var basis: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(scale, scale * rng.range_float(0.9, 1.15), scale))
		transforms.append(Transform3D(basis, Vector3(x, y - 0.3, z)))
		tints.append(rng.next_float())
	_layer(_cone(0.25, 0.35, 1.6), TRUNK, transforms, tints, 0.0, false)
	_layer(_cone(2.6, 0.0, 4.2), FOLIAGE, transforms, tints, 1.2, true)
	_layer(_cone(2.0, 0.0, 3.4), FOLIAGE, transforms, tints, 3.6, true)
	_layer(_cone(1.35, 0.0, 2.6), SNOW_CAP, transforms, tints, 5.8, false)
	return transforms.size()


func _cone(bottom: float, top: float, height: float) -> CylinderMesh:
	var m: CylinderMesh = CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = 7
	m.rings = 1
	return m


func _layer(mesh: CylinderMesh, base: Color, transforms: Array[Transform3D], tints: Array[float], lift: float, tinted: bool) -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mesh.material = mat
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		var t: Transform3D = transforms[i]
		t.origin += t.basis.y * (lift + mesh.height * 0.5)
		mm.set_instance_transform(i, t)
		var c: Color = base
		if tinted:
			c = FOLIAGE.lerp(FOLIAGE_DARK, tints[i])
		mm.set_instance_color(i, c)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
