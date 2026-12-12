class_name Props
extends RefCounted
## Accessoires du décor aux formes douces : sapins aux étages arrondis, voitures aux lignes courbes,
## lampadaires. Normales lissées (pas de facettes), mêmes conventions de sommets que MeshKit
## (couleur de sommet, UV.y = genre : 0 neutre, 1 teinté, 2 neige, 3 lumière).

## Maillage en cours : triangles + couleurs + genres, normales lissées au moment du commit.
class Soft:
	var pos: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var kinds: PackedFloat32Array = PackedFloat32Array()
	var smooth: Array[bool] = []

	## Triangle orienté vers `outward` (même convention que MeshKit.tri).
	func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, kind: float, outward: Vector3, soft: bool = true) -> void:
		var n: Vector3 = (c - a).cross(b - a)
		if n.length_squared() < 1e-12:
			return
		if outward != Vector3.ZERO and n.dot(outward) < 0.0:
			var t: Vector3 = b
			b = c
			c = t
		pos.append_array(PackedVector3Array([a, b, c]))
		cols.append_array(PackedColorArray([col, col, col]))
		kinds.append_array(PackedFloat32Array([kind, kind, kind]))
		smooth.append(soft)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, kind: float, outward: Vector3, soft: bool = true) -> void:
		tri(a, b, c, col, kind, outward, soft)
		tri(a, c, d, col, kind, outward, soft)

	## Bande entre deux anneaux de même nombre de points (fermée), orientée vers l'extérieur de l'axe.
	func band(r0: PackedVector3Array, r1: PackedVector3Array, centre: Vector3, col: Color, kind: float = 0.0, out_y: float = 0.0) -> void:
		var n: int = r0.size()
		for i: int in n:
			var j: int = (i + 1) % n
			var mid: Vector3 = (r0[i] + r0[j] + r1[i] + r1[j]) * 0.25
			var o: Vector3 = mid - centre
			o.y = out_y
			quad(r0[i], r0[j], r1[j], r1[i], col, kind, o)

	## Bande entre deux sections le long de l'axe Z (caisse de voiture) : normale radiale autour de (0, cy, z).
	func loft(r0: PackedVector3Array, r1: PackedVector3Array, cy: float, col: Color, kind: float = 0.0, closed: bool = true) -> void:
		var n: int = r0.size()
		for i: int in (n if closed else n - 1):
			var j: int = (i + 1) % n
			var mid: Vector3 = (r0[i] + r0[j] + r1[i] + r1[j]) * 0.25
			quad(r0[i], r0[j], r1[j], r1[i], col, kind, mid - Vector3(0.0, cy, mid.z))

	## Éventail plat orienté selon `dir`.
	func fan_dir(ring_pts: PackedVector3Array, apex: Vector3, col: Color, kind: float, dir: Vector3) -> void:
		var n: int = ring_pts.size()
		for i: int in n:
			tri(ring_pts[i], ring_pts[(i + 1) % n], apex, col, kind, dir, false)

	## Éventail fermant un anneau vers un sommet.
	func fan(ring: PackedVector3Array, apex: Vector3, col: Color, kind: float, outward_y: float) -> void:
		var n: int = ring.size()
		var c: Vector3 = Vector3.ZERO
		for p: Vector3 in ring:
			c += p
		c /= float(n)
		for i: int in n:
			var j: int = (i + 1) % n
			var o: Vector3 = (ring[i] + ring[j]) * 0.5 - c
			o.y = outward_y
			tri(ring[i], ring[j], apex, col, kind, o)

	func commit() -> ArrayMesh:
		# Normales lissées : moyenne des faces qui partagent position et couleur.
		var faces: int = pos.size() / 3
		var acc: Dictionary = {}
		var fn: PackedVector3Array = PackedVector3Array()
		fn.resize(faces)
		for f: int in faces:
			var a: Vector3 = pos[f * 3]
			var n: Vector3 = (pos[f * 3 + 2] - a).cross(pos[f * 3 + 1] - a)
			fn[f] = n.normalized()
			if not smooth[f]:
				continue
			for k: int in 3:
				var key: String = _key(pos[f * 3 + k], cols[f * 3 + k])
				acc[key] = (acc.get(key, Vector3.ZERO) as Vector3) + n
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f: int in faces:
			for k: int in 3:
				var i: int = f * 3 + k
				var nn: Vector3 = fn[f]
				if smooth[f]:
					nn = (acc[_key(pos[i], cols[i])] as Vector3).normalized()
				st.set_color(cols[i])
				st.set_normal(nn)
				st.set_uv(Vector2(0.0, kinds[i]))
				st.add_vertex(pos[i])
		return st.commit()

	static func _key(p: Vector3, c: Color) -> String:
		return "%d,%d,%d,%s" % [roundi(p.x * 200.0), roundi(p.y * 200.0), roundi(p.z * 200.0), c.to_html()]


static func ring(c: Vector3, r: float, n: int, phase: float = 0.0, rz: float = -1.0) -> PackedVector3Array:
	var pts: PackedVector3Array = PackedVector3Array()
	for i: int in n:
		var a: float = TAU * (float(i) + phase) / float(n)
		pts.append(c + Vector3(cos(a) * r, 0.0, sin(a) * (r if rz < 0.0 else rz)))
	return pts


# =============================================================================================
# Sapin : étages galbés au bord arrondi (lèvre repliée vers le tronc), calotte de neige douce.
# Mêmes proportions que l'ancien épicéa (≈ 9,5 m avant mise à l'échelle par instance).
# =============================================================================================

static func fir(near: bool) -> ArrayMesh:
	var s: Soft = Soft.new()
	var trunk: Color = Color(0.32, 0.22, 0.15)
	var sides: int = 10 if near else 6
	if near:
		var t0: PackedVector3Array = ring(Vector3(0, 0.0, 0), 0.28, 5)
		var t1: PackedVector3Array = ring(Vector3(0, 1.7, 0), 0.22, 5)
		s.band(t0, t1, Vector3(0, 0.8, 0), trunk)
	var tiers: int = 3 if near else 2
	for t: int in tiers:
		var y0: float = (1.0 + float(t) * 2.55) if near else (1.2 + float(t) * 3.4)
		var r: float = (2.85 - float(t) * 0.78) if near else (2.95 - float(t) * 0.95)
		var hgt: float = (3.7 - float(t) * 0.35) if near else (4.5 - float(t) * 0.6)
		var green: Color = Color(0.10, 0.25, 0.19) * (0.92 + 0.07 * float(t))
		green.a = 1.0
		var snow: Color = Color(0.95, 0.95, 0.94)
		var ax: Vector3 = Vector3(0, y0, 0)
		var ph: float = 0.5 * float(t % 2)
		# Bord festonné (rayon alterné) : silhouette organique plutôt qu'un cône net.
		var rim: PackedVector3Array = ring(Vector3(0, y0 + 0.1, 0), r, sides, ph)
		for i: int in (sides if near else 0):
			rim[i] = Vector3(rim[i].x * (1.06 if i % 2 == 0 else 0.95), rim[i].y - (0.12 if i % 2 == 0 else 0.0), rim[i].z * (1.06 if i % 2 == 0 else 0.95))
		# Profil bombé : l'étage s'arrondit en dôme au lieu de filer en pointe.
		var mid: PackedVector3Array = ring(Vector3(0, y0 + hgt * 0.3, 0), r * 0.74, sides, ph)
		for i: int in (sides if near else 0):
			# Lisière de neige ondulée.
			mid[i].y -= 0.22 if i % 2 == 0 else 0.0
		var top: Vector3 = Vector3(0, y0 + hgt, 0)
		if near:
			# Lèvre : le bord de l'étage se replie vers le tronc, d'où l'arrondi vu de profil.
			if t < tiers - 1:
				var lip: PackedVector3Array = ring(Vector3(0, y0 - 0.32, 0), r * 0.8, sides, ph)
				s.band(lip, rim, ax, green.darkened(0.15), 0.0, -0.6)
			# Neige posée sur le dessus de l'étage (anneau bombé), pointe enneigée au sommet seulement.
			var crown: PackedVector3Array = ring(Vector3(0, y0 + hgt * 0.5, 0), r * 0.5, sides, ph)
			s.band(rim, mid, ax, green, 0.0, 0.5)
			s.band(mid, crown, ax, snow, MeshKit.KIND_SNOW, 0.9)
			s.fan(crown, top, snow if t == tiers - 1 else green, MeshKit.KIND_SNOW if t == tiers - 1 else 0.0, 1.2)
		else:
			s.band(rim, mid, ax, green, 0.0, 0.5)
			s.fan(mid, top, snow, MeshKit.KIND_SNOW, 0.7)
	return s.commit()


# =============================================================================================
# Voiture : caisse galbée (sections arrondies), habitacle vitré bombé, neige sur le toit, roues.
# Longueur ≈ 4,2 m, largeur ≈ 1,8 m, orientée selon -Z (avant) comme l'ancienne boîte.
# =============================================================================================

static func car() -> ArrayMesh:
	var s: Soft = Soft.new()
	var body: Color = Color.WHITE
	var glass: Color = Color(0.20, 0.25, 0.30)
	# Caisse : sections octogonales aux coins adoucis, plus petites aux extrémités.
	var stations: Array = [[-2.1, 0.72, 0.62], [-1.95, 0.88, 0.9], [-1.4, 0.92, 1.0], [1.3, 0.92, 1.0], [1.9, 0.88, 0.95], [2.1, 0.74, 0.7]]
	var sections: Array[PackedVector3Array] = []
	for st: Variant in stations:
		var a: Array = st as Array
		sections.append(_car_section(float(a[0]), float(a[1]), float(a[2]), 0.32, 0.92))
	for i: int in sections.size() - 1:
		s.loft(sections[i], sections[i + 1], 0.62, body, MeshKit.KIND_TINT)
	s.fan_dir(sections[0], Vector3(0, 0.6, -2.16), body, MeshKit.KIND_TINT, Vector3.FORWARD)
	s.fan_dir(sections[sections.size() - 1], Vector3(0, 0.6, 2.16), body, MeshKit.KIND_TINT, Vector3.BACK)
	# Habitacle bombé : pare-brise incliné, toit arrondi, lunette arrière.
	var cab: Array = [[-0.95, 0.0, 0.82], [-0.45, 0.42, 0.74], [0.75, 0.42, 0.74], [1.15, 0.0, 0.82]]
	var rings: Array[PackedVector3Array] = []
	for cs: Variant in cab:
		var a2: Array = cs as Array
		rings.append(_cabin_section(float(a2[0]), 0.9 + float(a2[1]), float(a2[2])))
	for i: int in rings.size() - 1:
		s.loft(rings[i], rings[i + 1], 0.9, glass, MeshKit.KIND_PLAIN, false)
	# Toit : calotte de neige bombée.
	var roof: PackedVector3Array = ring(Vector3(0.0, 1.335, 0.15), 0.6, 12, 0.0, 0.74)
	var roof_top: PackedVector3Array = ring(Vector3(0.0, 1.39, 0.15), 0.4, 12, 0.0, 0.5)
	s.band(roof, roof_top, Vector3(0, 1.0, 0.15), BuildingMesh.SNOW, MeshKit.KIND_SNOW, 0.8)
	s.fan(roof_top, Vector3(0.0, 1.42, 0.15), BuildingMesh.SNOW, MeshKit.KIND_SNOW, 1.0)
	# Roues : cylindres courts, flancs lissés.
	var tyre: Color = Color(0.09, 0.09, 0.1)
	for w: Vector2 in [Vector2(-0.86, -1.3), Vector2(0.86, -1.3), Vector2(-0.86, 1.3), Vector2(0.86, 1.3)]:
		var sg: float = signf(w.x)
		var inner: PackedVector3Array = PackedVector3Array()
		var outer: PackedVector3Array = PackedVector3Array()
		for i: int in 10:
			var a3: float = TAU * float(i) / 10.0
			var p: Vector3 = Vector3(0.0, 0.36 + sin(a3) * 0.36, w.y + cos(a3) * 0.36)
			inner.append(p + Vector3(w.x - sg * 0.14, 0, 0))
			outer.append(p + Vector3(w.x + sg * 0.1, 0, 0))
		for i: int in 10:
			var j: int = (i + 1) % 10
			var o: Vector3 = (outer[i] + outer[j]) * 0.5 - Vector3(outer[i].x, 0.36, w.y)
			s.quad(inner[i], inner[j], outer[j], outer[i], tyre, MeshKit.KIND_PLAIN, o)
		s.fan_dir(outer, Vector3(w.x + sg * 0.12, 0.36, w.y), Color(0.55, 0.56, 0.58), MeshKit.KIND_PLAIN, Vector3(sg, 0, 0))
	return s.commit()


## Section de caisse à z : octogone aux coins coupés (bas y0, haut y1), demi-largeur hw * k.
static func _car_section(z: float, kw: float, kh: float, y0: float, y1: float) -> PackedVector3Array:
	var hw: float = 0.9 * kw
	var top: float = y0 + (y1 - y0) * kh
	var c: float = 0.18 * kh
	return PackedVector3Array([Vector3(-hw + c, y0, z), Vector3(hw - c, y0, z), Vector3(hw, y0 + c, z), Vector3(hw, top - c, z),
		Vector3(hw - c * 1.4, top, z), Vector3(-hw + c * 1.4, top, z), Vector3(-hw, top - c, z), Vector3(-hw, y0 + c, z)])


## Section d'habitacle : base posée sur la caisse, haut arrondi (5 points sur l'arc).
static func _cabin_section(z: float, top: float, hw: float) -> PackedVector3Array:
	var pts: PackedVector3Array = PackedVector3Array([Vector3(hw, 0.9, z)])
	var h: float = maxf(top - 0.9, 0.02)
	for i: int in 5:
		var a: float = PI * float(i) / 4.0
		pts.append(Vector3(cos(a) * hw * 0.92, 0.9 + h * 0.55 + sin(a) * h * 0.45, z))
	pts.append(Vector3(-hw, 0.9, z))
	return pts


# =============================================================================================
# Lampadaire : fût fin, crosse courbe, lanterne arrondie allumée (lueur KIND_GLOW).
# =============================================================================================

static func lamp() -> ArrayMesh:
	var s: Soft = Soft.new()
	var iron: Color = Color(0.13, 0.14, 0.16)
	var r0: PackedVector3Array = ring(Vector3(0, 0, 0), 0.16, 6)
	var r1: PackedVector3Array = ring(Vector3(0, 0.45, 0), 0.1, 6)
	var r2: PackedVector3Array = ring(Vector3(0, 4.2, 0), 0.07, 6)
	s.band(r0, r1, Vector3(0, 0.2, 0), iron)
	s.band(r1, r2, Vector3(0, 2.0, 0), iron)
	# Crosse : quart de cercle vers +X.
	var arm: PackedVector3Array = PackedVector3Array()
	for i: int in 5:
		var a: float = PI * 0.5 * float(i) / 4.0
		arm.append(Vector3(0.6 - cos(a) * 0.6, 4.2 + sin(a) * 0.45, 0.0))
	for i: int in 4:
		var a0: Vector3 = arm[i]
		var a1: Vector3 = arm[i + 1]
		s.quad(a0 + Vector3(0, 0, -0.05), a1 + Vector3(0, 0, -0.05), a1 + Vector3(0, 0, 0.05), a0 + Vector3(0, 0, 0.05), iron, 0.0, Vector3(0, 1, 0))
		s.quad(a0 + Vector3(0, 0, -0.05), a1 + Vector3(0, 0, -0.05), a1 + Vector3(0, 0, 0.05), a0 + Vector3(0, 0, 0.05), iron, 0.0, Vector3(0, -1, 0))
	# Lanterne : globe lumineux et chapeau bombé.
	var lx: Vector3 = Vector3(0.62, 4.32, 0.0)
	var g0: PackedVector3Array = ring(lx + Vector3(0, -0.42, 0), 0.12, 8)
	var g1: PackedVector3Array = ring(lx + Vector3(0, -0.2, 0), 0.22, 8)
	var g2: PackedVector3Array = ring(lx + Vector3(0, 0.02, 0), 0.18, 8)
	s.fan(g0, lx + Vector3(0, -0.48, 0), Color(1.0, 0.8, 0.5), MeshKit.KIND_GLOW, -1.0)
	s.band(g0, g1, lx + Vector3(0, -0.3, 0), Color(1.0, 0.8, 0.5), MeshKit.KIND_GLOW, -0.3)
	s.band(g1, g2, lx + Vector3(0, -0.1, 0), Color(1.0, 0.8, 0.5), MeshKit.KIND_GLOW, 0.3)
	var cap: PackedVector3Array = ring(lx + Vector3(0, 0.02, 0), 0.26, 8)
	s.fan(cap, lx + Vector3(0, 0.18, 0), iron, 0.0, 0.6)
	s.fan(ring(lx + Vector3(0, 0.12, 0), 0.16, 8), lx + Vector3(0, 0.22, 0), Color(0.95, 0.95, 0.94), MeshKit.KIND_SNOW, 0.8)
	return s.commit()


## Lampadaires le long des routes du village (un MultiMesh, un seul appel de dessin).
static func add_lamps(parent: Node3D, paths: Array[PackedVector3Array], mat: Material, area: Rect2, spacing: float = 46.0) -> void:
	var xf: Array[Transform3D] = []
	for path: PackedVector3Array in paths:
		var acc: float = spacing * 0.5
		var side: float = 1.0
		for i: int in range(1, path.size()):
			var a: Vector3 = path[i - 1]
			var b: Vector3 = path[i]
			var seg: float = Vector2(b.x - a.x, b.z - a.z).length()
			acc += seg
			if acc < spacing or seg < 0.01:
				continue
			acc = 0.0
			if not area.has_point(Vector2(b.x, b.z)):
				continue
			var dir: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
			var nrm: Vector3 = Vector3(-dir.z, 0.0, dir.x) * side
			var p: Vector3 = b + nrm * 6.2
			p.y = Terrain.height(p.x, p.z) - 0.05
			# La crosse (+X local) penche vers la route.
			var basis: Basis = Basis(Vector3.UP, atan2(nrm.z, -nrm.x)).scaled(Vector3(1.25, 1.25, 1.25))
			xf.append(Transform3D(basis, p))
			side = -side
	if xf.is_empty():
		return
	var mesh: ArrayMesh = lamp()
	mesh.surface_set_material(0, mat)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i: int in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 900.0
	parent.add_child(mmi)
