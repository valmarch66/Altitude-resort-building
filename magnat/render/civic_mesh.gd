class_name CivicMesh
extends RefCounted
## Chantier des équipements publics, abri de navette et primitives douces (murs arrondis, cylindres, dômes) utilisées
## par le décor de la ville. Les équipements achevés sont des modèles du kit : render/civic_look.gd.
## Repère local : façade principale vers +Z (côté rue), sol à y = 0.

const WOOD: Color = Color(0.58, 0.39, 0.24)
const WOOD_DARK: Color = Color(0.32, 0.21, 0.13)
const SNOW: Color = Color(0.97, 0.965, 0.955)
const GLASS_COOL: Color = Color(0.55, 0.68, 0.78)
const IRON: Color = Color(0.17, 0.18, 0.20)
const FIR: Color = Color(0.12, 0.27, 0.20)
const NAVETTE: Color = Color(0.13, 0.36, 0.40)


# =============================================================================================
# Primitives douces (normales explicites, écrites directement dans le SurfaceTool du MeshKit)
# =============================================================================================
static func _v(k: MeshKit, p: Vector3, n: Vector3, col: Color, kind: float) -> void:
	k.st.set_color(col)
	k.st.set_normal((k.xform.basis * n).normalized())
	k.st.set_uv(Vector2(0.0, kind))
	k.st.add_vertex(k.xform * p)


## Triangle aux normales par sommet ; l'ordre est corrigé pour que la face regarde du côté des normales.
static func _stri(k: MeshKit, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color, kind: float) -> void:
	var f: Vector3 = (c - a).cross(b - a)
	if f.length_squared() < 1e-12:
		return
	if f.dot(na + nb + nc) < 0.0:
		_v(k, a, na, col, kind)
		_v(k, c, nc, col, kind)
		_v(k, b, nb, col, kind)
	else:
		_v(k, a, na, col, kind)
		_v(k, b, nb, col, kind)
		_v(k, c, nc, col, kind)
	k.tri_count += 1


## Profil d'un rectangle aux coins arrondis (points et normales dans le plan XZ), dans le sens trigonométrique.
static func _rrect(hx: float, hz: float, r: float, seg: int) -> Array[PackedVector2Array]:
	var pts: PackedVector2Array = PackedVector2Array()
	var nrm: PackedVector2Array = PackedVector2Array()
	var rr: float = minf(r, minf(hx, hz) - 0.01)
	var corners: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for ci: int in 4:
		var s: Vector2 = corners[ci]
		var cc: Vector2 = Vector2(s.x * (hx - rr), s.y * (hz - rr))
		var a0: float = float(ci) * PI * 0.5
		for i: int in seg + 1:
			var a: float = a0 + PI * 0.5 * float(i) / float(seg)
			var d: Vector2 = Vector2(cos(a), sin(a))
			pts.append(cc + d * rr)
			nrm.append(d)
	return [pts, nrm]


## Pavé aux arêtes verticales arrondies (mur doux), dessus plat.
static func rbox(k: MeshKit, c: Vector3, h: Vector3, r: float, col: Color, kind: float = MeshKit.KIND_PLAIN, top: Color = Color(0, 0, 0, 0), seg: int = 3) -> void:
	var prof: Array[PackedVector2Array] = _rrect(h.x, h.z, r, seg)
	var pts: PackedVector2Array = prof[0]
	var nrm: PackedVector2Array = prof[1]
	var y0: float = c.y - h.y
	var y1: float = c.y + h.y
	var n: int = pts.size()
	for i: int in n:
		var j: int = (i + 1) % n
		var a0: Vector3 = Vector3(c.x + pts[i].x, y0, c.z + pts[i].y)
		var b0: Vector3 = Vector3(c.x + pts[j].x, y0, c.z + pts[j].y)
		var na: Vector3 = Vector3(nrm[i].x, 0.0, nrm[i].y)
		var nb: Vector3 = Vector3(nrm[j].x, 0.0, nrm[j].y)
		var a1: Vector3 = a0 + Vector3.UP * (y1 - y0)
		var b1: Vector3 = b0 + Vector3.UP * (y1 - y0)
		_stri(k, a0, b0, b1, na, nb, nb, col, kind)
		_stri(k, a0, b1, a1, na, nb, na, col, kind)
	var tc: Color = col if top.a == 0.0 else top
	var ctr: Vector3 = Vector3(c.x, y1, c.z)
	for i2: int in n:
		var j2: int = (i2 + 1) % n
		_stri(k, ctr, Vector3(c.x + pts[i2].x, y1, c.z + pts[i2].y), Vector3(c.x + pts[j2].x, y1, c.z + pts[j2].y), Vector3.UP, Vector3.UP, Vector3.UP, tc, kind)


## Cylindre lisse d'axe quelconque (base au centre `base`), capuchon facultatif à l'extrémité.
static func cyl(k: MeshKit, base: Vector3, axis: Vector3, r: float, length: float, n: int, col: Color, kind: float = MeshKit.KIND_PLAIN, cap: bool = true, cap_col: Color = Color(0, 0, 0, 0), r_top: float = -1.0) -> void:
	var ax: Vector3 = axis.normalized()
	var u: Vector3 = ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var w: Vector3 = ax.cross(u).normalized()
	var rt: float = r if r_top < 0.0 else r_top
	var tip: Vector3 = base + ax * length
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var d0: Vector3 = u * cos(a0) + w * sin(a0)
		var d1: Vector3 = u * cos(a1) + w * sin(a1)
		var slope: Vector3 = ax * ((r - rt) / maxf(length, 0.001))
		var n0: Vector3 = (d0 + slope).normalized()
		var n1: Vector3 = (d1 + slope).normalized()
		_stri(k, base + d0 * r, base + d1 * r, tip + d1 * rt, n0, n1, n1, col, kind)
		_stri(k, base + d0 * r, tip + d1 * rt, tip + d0 * rt, n0, n1, n0, col, kind)
		if cap and rt > 0.0:
			var cc: Color = col if cap_col.a == 0.0 else cap_col
			_stri(k, tip, tip + d0 * rt, tip + d1 * rt, ax, ax, ax, cc, kind)


## Demi-ellipsoïde lisse (dôme) posé en c.
static func dome(k: MeshKit, c: Vector3, rx: float, ry: float, n: int, rings: int, col: Color, kind: float = MeshKit.KIND_PLAIN, rz: float = -1.0) -> void:
	var zr: float = rx if rz < 0.0 else rz
	for ri: int in rings:
		var t0: float = PI * 0.5 * float(ri) / float(rings)
		var t1: float = PI * 0.5 * float(ri + 1) / float(rings)
		for i: int in n:
			var a0: float = TAU * float(i) / float(n)
			var a1: float = TAU * float(i + 1) / float(n)
			var p: Array[Vector3] = []
			var q: Array[Vector3] = []
			for e: Array in [[t0, a0], [t0, a1], [t1, a1], [t1, a0]]:
				var th: float = float(e[0])
				var ph: float = float(e[1])
				var unit: Vector3 = Vector3(cos(th) * cos(ph), sin(th), cos(th) * sin(ph))
				p.append(c + Vector3(unit.x * rx, unit.y * ry, unit.z * zr))
				q.append(Vector3(unit.x / rx, unit.y / ry, unit.z / zr).normalized())
			_stri(k, p[0], p[1], p[2], q[0], q[1], q[2], col, kind)
			if ri < rings - 1:
				_stri(k, p[0], p[2], p[3], q[0], q[2], q[3], col, kind)


## Sapin d'ornement : jupes de rameaux dentelées ; la neige des pointes vient de la matière (render/building.gdshader).
static func fir(k: MeshKit, at: Vector3, h: float) -> void:
	cyl(k, at, Vector3.UP, 0.12 * h / 4.0, h * 0.2, 5, WOOD_DARK, MeshKit.KIND_PLAIN, false)
	var n: int = 14
	for t: int in 5:
		var f: float = float(t) / 5.0
		var y: float = at.y + h * (0.12 + 0.78 * f * (1.12 - 0.12 * f))
		var r: float = h * 0.32 * (1.0 - f * 0.84)
		var tip: Vector3 = Vector3(at.x, minf(y + h * (0.36 - 0.10 * f), at.y + h), at.z)
		for i: int in n:
			var p: Array[Vector3] = []
			var q: Array[Vector3] = []
			for e: int in [i, i + 1]:
				var a: float = TAU * (float(e % n) + float(t) * 0.5) / float(n)
				var out: bool = e % 2 == 0
				var rr: float = r * (1.0 if out else 0.70)
				p.append(Vector3(at.x + cos(a) * rr, y - (0.10 * r if out else -0.12 * r), at.z + sin(a) * rr))
				q.append(Vector3(cos(a), 0.85 if out else 0.30, sin(a)).normalized())
			_stri(k, p[0], p[1], tip, q[0], q[1], (q[0] + q[1]).normalized(), FIR.lerp(Color(0.86, 0.90, 0.95), 0.62 if (i + t * 3) % 5 < 2 else 0.06), MeshKit.KIND_PLAIN)


## Socle pavé (parvis) qui rattrape la pente sous l'équipement.
static func _pad(k: MeshKit, hx: float, hz: float, col: Color) -> void:
	rbox(k, Vector3(0.0, -0.7, 0.0), Vector3(hx, 0.85, hz), 1.2, col, MeshKit.KIND_PLAIN, col.lightened(0.05))


# =============================================================================================
# Chantier public : palissade, dalle, murs qui montent, échafaudage, grue
# =============================================================================================
static func site(k: MeshKit, it: Dictionary, base: Transform3D, progress: float, key: int) -> void:
	k.xform = base
	var hx: float = float(it.get("w", 20.0)) * 0.42
	var hz: float = float(it.get("d", 17.0)) * 0.42
	_pad(k, hx + 1.6, hz + 1.6, Color(0.62, 0.55, 0.46))
	# Palissade de chantier en panneaux de bois clair.
	for side: Array in [[Vector2(-hx - 1.2, -hz - 1.2), Vector2(hx + 1.2, -hz - 1.2)], [Vector2(-hx - 1.2, hz + 1.2), Vector2(hx + 1.2, hz + 1.2)],
			[Vector2(-hx - 1.2, -hz - 1.2), Vector2(-hx - 1.2, hz + 1.2)], [Vector2(hx + 1.2, -hz - 1.2), Vector2(hx + 1.2, hz + 1.2)]]:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var m: Vector2 = (a + b) * 0.5
		k.box(Vector3(m.x, 1.0, m.y), Vector3(absf(b.x - a.x) * 0.5 + 0.05, 1.0, absf(b.y - a.y) * 0.5 + 0.05), Color(0.80, 0.66, 0.44))
		k.box(Vector3(m.x, 2.02, m.y), Vector3(absf(b.x - a.x) * 0.5 + 0.06, 0.03, absf(b.y - a.y) * 0.5 + 0.06), SNOW, MeshKit.KIND_SNOW)
	rbox(k, Vector3(0.0, 0.3, 0.0), Vector3(hx, 0.3, hz), 0.5, Color(0.72, 0.71, 0.68))
	var wall_h: float = 0.4 + 5.6 * clampf(progress, 0.0, 1.0)
	if progress > 0.15:
		for s: Array in [[0.0, hz, hx, 0.18], [0.0, -hz, hx, 0.18], [hx, 0.0, 0.18, hz], [-hx, 0.0, 0.18, hz]]:
			k.box(Vector3(float(s[0]), 0.6 + wall_h * 0.5, float(s[1])), Vector3(float(s[2]), wall_h * 0.5, float(s[3])), Color(0.78, 0.77, 0.74))
		# Échafaudage en façade.
		for i: int in int(hx / 1.5) + 1:
			k.box(Vector3(-hx + float(i) * 3.0, 0.6 + wall_h * 0.5 + 0.4, hz + 0.9), Vector3(0.05, wall_h * 0.5 + 0.4, 0.05), Color(0.62, 0.64, 0.66))
		for y: float in range(2, int(wall_h) + 2, 2):
			k.box(Vector3(0.0, 0.6 + float(y), hz + 0.9), Vector3(hx, 0.05, 0.35), Color(0.75, 0.55, 0.3))
	if progress < 0.85:
		var gx: Vector3 = Vector3(-hx * 0.6, 0.0, -hz * 0.4)
		var crane: Color = Color(0.92, 0.66, 0.16)
		k.box(gx + Vector3(0, 7.5, 0), Vector3(0.35, 7.5, 0.35), crane)
		var rot: float = float(key % 7) * 0.6
		var dir: Vector3 = Vector3(cos(rot), 0, sin(rot))
		var tip: Vector3 = gx + Vector3(0, 15.0, 0) + dir * 11.0
		var tail: Vector3 = gx + Vector3(0, 15.0, 0) - dir * 4.0
		k.box((tip + tail) * 0.5, Vector3(absf(tip.x - tail.x) * 0.5 + 0.25, 0.25, absf(tip.z - tail.z) * 0.5 + 0.25), crane)
		k.box(tail + Vector3(0, -0.6, 0), Vector3(0.7, 0.6, 0.7), Color(0.5, 0.5, 0.52))
		k.box(tip + Vector3(0, -3.0, 0), Vector3(0.03, 2.8, 0.03), IRON)
	k.xform = Transform3D()


# =============================================================================================
# Navettes : abri d'arrêt
# =============================================================================================

## Abri de navette : dalle, deux poteaux, dos vitré, toit arrondi enneigé, totem au disque vert.
static func shelter(k: MeshKit, at: Vector3, rot: float) -> void:
	var save: Transform3D = k.xform
	k.xform = Transform3D(Basis(Vector3.UP, rot), at)
	rbox(k, Vector3(0.0, 0.1, 0.0), Vector3(1.9, 0.12, 1.0), 0.4, Color(0.82, 0.80, 0.76))
	for sx: float in [-1.5, 1.5]:
		cyl(k, Vector3(sx, 0.2, -0.6), Vector3.UP, 0.07, 2.4, 6, IRON, MeshKit.KIND_PLAIN, false)
	k.box(Vector3(0.0, 1.35, -0.62), Vector3(1.5, 0.95, 0.03), GLASS_COOL)
	k.box(Vector3(0.0, 0.75, -0.4), Vector3(1.2, 0.05, 0.18), WOOD)
	dome(k, Vector3(0.0, 2.55, -0.2), 1.85, 0.35, 10, 2, NAVETTE, MeshKit.KIND_PLAIN, 0.9)
	dome(k, Vector3(0.0, 2.68, -0.2), 1.7, 0.3, 10, 2, SNOW, MeshKit.KIND_SNOW, 0.8)
	var tp: Vector3 = Vector3(2.3, 0.2, 0.3)
	cyl(k, tp, Vector3.UP, 0.06, 2.6, 6, IRON, MeshKit.KIND_PLAIN, false)
	cyl(k, tp + Vector3(0, 2.9, -0.05), Vector3(0, 0, 1), 0.38, 0.1, 14, NAVETTE, MeshKit.KIND_PLAIN, true, Color(0.98, 0.96, 0.9))
	k.xform = save
