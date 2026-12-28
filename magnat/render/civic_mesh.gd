class_name CivicMesh
extends RefCounted
## Équipements publics du « Hameau » : mairie, école, poste, centre médical, caserne, déchetterie, gare routière,
## office de tourisme, parc, salle des fêtes ; chantier public ; abri de navette ; bus. Formes douces : murs aux
## angles arrondis (normales lissées), toits enneigés de Chalet.snow_roof, cylindres et dômes lisses.
## Tout s'écrit dans le MeshKit fusionné du décor de la ville (un seul appel de dessin pour tous les équipements).
## Repère local : façade principale vers +Z (côté rue), sol à y = 0.

const STONE: Color = Color(0.60, 0.57, 0.53)
const STONE_DARK: Color = Color(0.45, 0.43, 0.41)
const RENDER: Color = Color(0.94, 0.90, 0.82)
const OCHRE: Color = Color(0.90, 0.76, 0.52)
const WOOD: Color = Color(0.58, 0.39, 0.24)
const WOOD_DARK: Color = Color(0.32, 0.21, 0.13)
const ROOF: Color = Color(0.36, 0.23, 0.15)
const SNOW: Color = Color(0.97, 0.965, 0.955)
const GLASS: Color = Color(1.0, 0.76, 0.45)
const GLASS_COOL: Color = Color(0.55, 0.68, 0.78)
const IRON: Color = Color(0.17, 0.18, 0.20)
const BRASS: Color = Color(0.80, 0.64, 0.34)
const SHUTTER_GREEN: Color = Color(0.24, 0.38, 0.30)
const SHUTTER_BLUE: Color = Color(0.25, 0.38, 0.55)
const RED: Color = Color(0.70, 0.13, 0.13)
const FR_BLUE: Color = Color(0.10, 0.22, 0.55)
const GRAVEL: Color = Color(0.80, 0.76, 0.69)
const LAWN_SNOW: Color = Color(0.93, 0.94, 0.95)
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
			_stri(k, p[0], p[1], tip, q[0], q[1], (q[0] + q[1]).normalized(), FIR, MeshKit.KIND_PLAIN)


## Murs, pignons et toit enneigé d'un corps de bâtiment rectangulaire (faîtage selon X si ridge_x).
static func house(k: MeshKit, base: Transform3D, hx: float, hz: float, wall_h: float, pitch_deg: float, over: float, wall: Color, key: int, ridge_x: bool = true, garland: bool = false, plinth: float = 0.9, gable: Color = Color(0, 0, 0, 0)) -> void:
	k.xform = base
	rbox(k, Vector3(0.0, plinth * 0.5 - 0.8, 0.0), Vector3(hx + 0.18, plinth * 0.5 + 0.8, hz + 0.18), 0.45, STONE)
	rbox(k, Vector3(0.0, (plinth + wall_h) * 0.5, 0.0), Vector3(hx, (wall_h - plinth) * 0.5, hz), 0.35, wall)
	var tp: float = tan(deg_to_rad(pitch_deg))
	var span: float = hz if ridge_x else hx
	var length: float = hx if ridge_x else hz
	var gc: Color = wall if gable.a == 0.0 else gable
	k.xform = base * Transform3D(Basis(Vector3.UP, PI * 0.5) if ridge_x else Basis(), Vector3.ZERO)
	for zs: float in [-1.0, 1.0]:
		k.tri(Vector3(-span, wall_h, zs * length), Vector3(span, wall_h, zs * length), Vector3(0.0, wall_h + span * tp, zs * length), gc, MeshKit.KIND_PLAIN, Vector3(0, 0, zs))
	var rive: Color = WOOD * 0.8
	rive.a = 1.0
	Chalet.snow_roof(k, span + over, length + over * 0.8, wall_h + span * tp + 0.12, tp, 0.32, 0.7 + span * 0.05, ROOF, key, rive, garland)
	k.xform = base


## Fenêtre à encadrement de pierre et volets sur un mur (o : point du mur, r : axe horizontal, n : normale).
static func window(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, uc: float, v0: float, w: float, h: float, frame: Color, shutter: Color = Color(0, 0, 0, 0), glass: Color = GLASS) -> void:
	k.wall_rect(o, r, n, uc - w * 0.5 - 0.14, v0 - 0.14, uc + w * 0.5 + 0.14, v0 + h + 0.14, 0.03, frame)
	k.wall_rect(o, r, n, uc - w * 0.5, v0, uc + w * 0.5, v0 + h, 0.06, glass, MeshKit.KIND_GLOW)
	k.wall_rect(o, r, n, uc - 0.04, v0, uc + 0.04, v0 + h, 0.08, frame * 0.9)
	k.wall_rect(o, r, n, uc - w * 0.5, v0 + h * 0.62, uc + w * 0.5, v0 + h * 0.62 + 0.07, 0.08, frame * 0.9)
	if shutter.a > 0.0:
		for sd: float in [-1.0, 1.0]:
			var u0: float = uc + sd * (w * 0.5 + 0.2)
			k.wall_rect(o, r, n, minf(u0, u0 + sd * w * 0.5), v0 - 0.05, maxf(u0, u0 + sd * w * 0.5), v0 + h + 0.05, 0.07, shutter)


## Rangée de fenêtres sur la face avant (+Z) ou arrière d'un corps centré.
static func window_row(k: MeshKit, hx: float, z: float, y: float, count: int, w: float, h: float, frame: Color, shutter: Color, skip_mid: bool = false) -> void:
	var n: Vector3 = Vector3(0, 0, signf(z))
	var r: Vector3 = Vector3(1, 0, 0) if z > 0.0 else Vector3(-1, 0, 0)
	var o: Vector3 = Vector3(-hx * signf(z), 0.0, z)
	for i: int in count:
		if skip_mid and count % 2 == 1 and i == count / 2:
			continue
		var uc: float = 2.0 * hx * (float(i) + 0.5) / float(count)
		window(k, o, r, n, uc, y, w, h, frame, shutter)


static func side_windows(k: MeshKit, hx: float, hz: float, y: float, count: int, w: float, h: float, frame: Color, shutter: Color) -> void:
	for sx: float in [-1.0, 1.0]:
		var n: Vector3 = Vector3(sx, 0, 0)
		var r: Vector3 = Vector3(0, 0, -sx)
		var o: Vector3 = Vector3(sx * hx, 0.0, hz * sx)
		for i: int in count:
			window(k, o, r, n, 2.0 * hz * (float(i) + 0.5) / float(count), y, w, h, frame, shutter)


static func bench(k: MeshKit, at: Vector3, rot: float) -> void:
	var save: Transform3D = k.xform
	k.xform = save * Transform3D(Basis(Vector3.UP, rot), at)
	rbox(k, Vector3(0.0, 0.5, 0.0), Vector3(0.9, 0.06, 0.25), 0.08, WOOD)
	rbox(k, Vector3(0.0, 0.85, -0.22), Vector3(0.9, 0.18, 0.04), 0.03, WOOD)
	for sx: float in [-0.75, 0.75]:
		k.box(Vector3(sx, 0.25, 0.0), Vector3(0.05, 0.25, 0.2), IRON)
	k.xform = save


static func lamp(k: MeshKit, at: Vector3) -> void:
	cyl(k, at, Vector3.UP, 0.08, 3.6, 6, IRON, MeshKit.KIND_PLAIN, false)
	dome(k, at + Vector3(0, 3.55, 0), 0.26, 0.34, 6, 2, GLASS, MeshKit.KIND_GLOW)
	dome(k, at + Vector3(0, 3.85, 0), 0.3, 0.16, 6, 2, IRON)


## Drapeau ondulant sur un mât (couleurs en bandes verticales).
static func flag(k: MeshKit, at: Vector3, h: float, cols: Array[Color], rot: float) -> void:
	cyl(k, at, Vector3.UP, 0.07, h, 6, Color(0.88, 0.88, 0.86), MeshKit.KIND_PLAIN, true)
	dome(k, at + Vector3(0, h, 0), 0.13, 0.13, 6, 2, BRASS)
	var dir: Vector3 = Vector3(cos(rot), 0.0, sin(rot))
	var w: float = 2.1
	var fh: float = 1.35
	var n: int = cols.size()
	for i: int in n:
		var u0: float = w * float(i) / float(n)
		var u1: float = w * float(i + 1) / float(n)
		var o0: Vector3 = at + dir * u0 + Vector3(0, h - 0.15 - fh, 0) + Vector3(-dir.z, 0, dir.x) * sin(u0 * 2.2) * 0.18
		var o1: Vector3 = at + dir * u1 + Vector3(0, h - 0.15 - fh, 0) + Vector3(-dir.z, 0, dir.x) * sin(u1 * 2.2) * 0.18
		var side: Vector3 = Vector3(-dir.z, 0, dir.x)
		k.quad(o0, o1, o1 + Vector3(0, fh, 0), o0 + Vector3(0, fh, 0), cols[i], MeshKit.KIND_PLAIN, side)
		k.quad(o0, o0 + Vector3(0, fh, 0), o1 + Vector3(0, fh, 0), o1, cols[i] * 0.9, MeshKit.KIND_PLAIN, -side)


## Barrière de bois basse le long d'un rectangle (portail laissé ouvert au milieu de la face avant).
static func fence(k: MeshKit, hx: float, z0: float, z1: float, col: Color, gate: float = 2.4) -> void:
	var pts: Array[Vector2] = [Vector2(-hx, z1), Vector2(-hx, z0), Vector2(hx, z0), Vector2(hx, z1)]
	for i: int in 3:
		_fence_run(k, pts[i], pts[i + 1], col)
	_fence_run(k, Vector2(hx, z1), Vector2(gate * 0.5, z1), col)
	_fence_run(k, Vector2(-gate * 0.5, z1), Vector2(-hx, z1), col)


static func _fence_run(k: MeshKit, a: Vector2, b: Vector2, col: Color) -> void:
	var len: float = a.distance_to(b)
	var d: Vector2 = (b - a) / maxf(len, 0.001)
	var n: int = maxi(1, int(len / 1.6))
	for i: int in n + 1:
		var p: Vector2 = a + d * len * float(i) / float(n)
		rbox(k, Vector3(p.x, 0.5, p.y), Vector3(0.07, 0.5, 0.07), 0.03, col, MeshKit.KIND_PLAIN, SNOW, 1)
	var mid: Vector2 = (a + b) * 0.5
	var hx: float = absf(b.x - a.x) * 0.5 + 0.04
	var hz: float = absf(b.y - a.y) * 0.5 + 0.04
	for y: float in [0.35, 0.75]:
		k.box(Vector3(mid.x, y, mid.y), Vector3(hx, 0.05, hz), col)


# =============================================================================================
# Entrée : un équipement à sa place (progress < 1 : chantier)
# =============================================================================================

static func emit(k: MeshKit, id: String, at: Vector3, rot_deg: float, progress: float, key: int) -> void:
	var base: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(rot_deg)), at)
	k.xform = base
	if progress < 1.0:
		_site(k, base, City.item(id), progress, key)
	else:
		match id:
			"mairie":
				_mairie(k, base, key)
			"ecole":
				_ecole(k, base, key)
			"poste":
				_poste(k, base, key)
			"medical":
				_medical(k, base, key)
			"pompiers":
				_pompiers(k, base, key)
			"dechets":
				_dechets(k, base, key)
			"gare":
				_gare(k, base, key)
			"tourisme":
				_tourisme(k, base, key)
			"parc":
				_parc(k, base, key)
			"fetes":
				_fetes(k, base, key)
	k.xform = Transform3D()


## Socle pavé (parvis) qui rattrape la pente sous l'équipement.
static func _pad(k: MeshKit, hx: float, hz: float, col: Color) -> void:
	rbox(k, Vector3(0.0, -0.7, 0.0), Vector3(hx, 0.85, hz), 1.2, col, MeshKit.KIND_PLAIN, col.lightened(0.05))


# ---- Mairie : façade ocre à chaînes d'angle, avant-corps à fronton et horloge, clocheton, drapeau ----------

static func _mairie(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 10.0, 7.4, GRAVEL)
	var hx: float = 8.4
	var hz: float = 5.0
	var wh: float = 7.4
	house(k, base, hx, hz, wh, 32.0, 0.9, OCHRE, key, true, false, 1.0)
	# Chaînes d'angle et corniche en pierre.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for i: int in 6:
				var y: float = 1.3 + float(i) * 1.0
				var long: bool = i % 2 == 0
				k.box(Vector3(sx * (hx - (0.35 if long else 0.25)), y, sz * (hz + 0.02)), Vector3(0.45 if long else 0.3, 0.38, 0.05), STONE)
	k.box(Vector3(0.0, 4.0, 0.0), Vector3(hx + 0.06, 0.12, hz + 0.06), STONE)
	window_row(k, hx, hz, 1.6, 4, 1.15, 1.85, RENDER, SHUTTER_GREEN, false)
	window_row(k, hx, hz, 4.8, 4, 1.15, 1.75, RENDER, SHUTTER_GREEN, false)
	window_row(k, hx, -hz, 1.6, 4, 1.15, 1.85, RENDER, SHUTTER_GREEN)
	window_row(k, hx, -hz, 4.8, 4, 1.15, 1.75, RENDER, SHUTTER_GREEN)
	side_windows(k, hx, hz, 4.8, 2, 1.0, 1.6, RENDER, SHUTTER_GREEN)
	# Avant-corps central : pierre claire, porte, balcon, fronton, horloge.
	var fz: float = hz + 1.06
	rbox(k, Vector3(0.0, 4.6, hz + 0.35), Vector3(2.6, 4.6, 0.7), 0.25, RENDER)
	k.tri(Vector3(-2.9, 9.2, fz + 0.02), Vector3(2.9, 9.2, fz + 0.02), Vector3(0.0, 11.0, fz + 0.02), RENDER, MeshKit.KIND_PLAIN, Vector3(0, 0, 1))
	for sd: float in [-1.0, 1.0]:
		var a: Vector3 = Vector3(sd * 3.1, 9.05, fz + 0.25)
		var b: Vector3 = Vector3(0.0, 11.25, fz + 0.25)
		k.quad(a, b, b + Vector3(0, 0.3, -1.3), a + Vector3(0, 0.3, -1.3), ROOF, MeshKit.KIND_PLAIN, Vector3(sd, 1, 0))
		k.quad(a + Vector3(0, 0.3, 0), b + Vector3(0, 0.3, 0), b + Vector3(0, 0.62, -1.2), a + Vector3(0, 0.62, -1.2), SNOW, MeshKit.KIND_SNOW, Vector3(sd * 0.6, 1, 0.3))
	k.box(Vector3(0.0, 9.15, fz), Vector3(2.9, 0.12, 0.12), STONE)
	# Horloge : cadran blanc cerclé de laiton, aiguilles.
	cyl(k, Vector3(0.0, 7.6, fz - 0.05), Vector3(0, 0, 1), 1.05, 0.18, 20, BRASS, MeshKit.KIND_PLAIN, true, BRASS)
	cyl(k, Vector3(0.0, 7.6, fz + 0.1), Vector3(0, 0, 1), 0.88, 0.06, 20, Color(0.98, 0.96, 0.9), MeshKit.KIND_GLOW, true)
	k.box(Vector3(0.0, 7.85, fz + 0.2), Vector3(0.05, 0.3, 0.02), IRON)
	k.box(Vector3(0.22, 7.6, fz + 0.21), Vector3(0.24, 0.045, 0.02), IRON)
	# Porte à deux battants et imposte lumineuse, marches.
	k.wall_rect(Vector3(-2.6, 0, fz), Vector3(1, 0, 0), Vector3(0, 0, 1), 1.75, 1.0, 3.45, 3.6, 0.02, STONE)
	k.wall_rect(Vector3(-2.6, 0, fz), Vector3(1, 0, 0), Vector3(0, 0, 1), 1.95, 1.0, 3.25, 3.0, 0.05, WOOD_DARK)
	k.wall_rect(Vector3(-2.6, 0, fz), Vector3(1, 0, 0), Vector3(0, 0, 1), 1.95, 3.05, 3.25, 3.45, 0.05, GLASS, MeshKit.KIND_GLOW)
	for i2: int in 3:
		rbox(k, Vector3(0.0, 0.2 + 0.25 * float(i2), fz + 1.5 - 0.4 * float(i2)), Vector3(2.4 - 0.25 * float(i2), 0.13, 0.4), 0.15, STONE)
	window(k, Vector3(-2.6, 0, fz), Vector3(1, 0, 0), Vector3(0, 0, 1), 2.6, 4.8, 1.3, 1.9, STONE)
	# Balcon en fer forgé.
	rbox(k, Vector3(0.0, 4.55, fz + 0.45), Vector3(1.5, 0.08, 0.45), 0.15, STONE)
	for i3: int in 9:
		k.box(Vector3(-1.4 + 0.35 * float(i3), 5.0, fz + 0.85), Vector3(0.025, 0.38, 0.025), IRON)
	k.box(Vector3(0.0, 5.4, fz + 0.85), Vector3(1.45, 0.04, 0.04), IRON)
	# Clocheton sur le faîtage : tour, abat-sons, bulbe, girouette.
	var ridge: float = wh + hz * tan(deg_to_rad(32.0))
	rbox(k, Vector3(0.0, ridge + 0.9, -0.4), Vector3(1.0, 1.4, 1.0), 0.2, RENDER)
	for sd2: float in [-1.0, 1.0]:
		k.box(Vector3(0.0, ridge + 1.4, -0.4 + sd2 * 1.02), Vector3(0.4, 0.5, 0.02), WOOD_DARK)
	dome(k, Vector3(0.0, ridge + 2.3, -0.4), 1.25, 0.5, 12, 2, SNOW, MeshKit.KIND_SNOW)
	dome(k, Vector3(0.0, ridge + 2.55, -0.4), 0.85, 1.4, 12, 4, Color(0.30, 0.34, 0.38))
	cyl(k, Vector3(0.0, ridge + 3.9, -0.4), Vector3.UP, 0.05, 1.1, 5, BRASS)
	dome(k, Vector3(0.0, ridge + 4.1, -0.4), 0.14, 0.14, 6, 2, BRASS)
	# Drapeau tricolore, sapins en bacs, réverbères, bancs.
	flag(k, Vector3(-6.2, 0.1, hz + 2.2), 8.5, [FR_BLUE, Color(0.97, 0.97, 0.96), RED] as Array[Color], 0.0)
	for sx2: float in [-1.0, 1.0]:
		rbox(k, Vector3(sx2 * 3.6, 0.4, fz + 1.4), Vector3(0.5, 0.35, 0.5), 0.15, STONE_DARK)
		fir(k, Vector3(sx2 * 3.6, 0.7, fz + 1.4), 2.4)
		lamp(k, Vector3(sx2 * 8.6, 0.1, hz + 1.8))
	bench(k, Vector3(5.6, 0.1, hz + 2.0), 0.0)


# ---- École : bâtiment en L bois et crépi, préau, cour avec marelle et toboggan, clochette -----------------

static func _ecole(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 10.6, 8.6, GRAVEL)
	k.xform = base * Transform3D(Basis(), Vector3(0, 0, -4.0))
	var b2: Transform3D = k.xform
	house(k, b2, 9.0, 3.6, 4.4, 38.0, 0.9, RENDER, key, true, false, 0.9)
	# Bardage bois sous les combles et grandes fenêtres de classe.
	k.box(Vector3(0.0, 4.1, 3.62), Vector3(9.0, 0.3, 0.03), WOOD)
	window_row(k, 9.0, 3.6, 1.5, 5, 1.9, 2.0, WOOD, SHUTTER_BLUE)
	window_row(k, 9.0, -3.6, 1.5, 5, 1.9, 2.0, WOOD, SHUTTER_BLUE)
	side_windows(k, 9.0, 3.6, 1.6, 1, 1.4, 1.7, WOOD, SHUTTER_BLUE)
	# Clochette sur le faîtage.
	var ridge: float = 4.4 + 3.6 * tan(deg_to_rad(38.0))
	for sx: float in [-0.5, 0.5]:
		k.box(Vector3(sx, ridge + 0.9, 0.0), Vector3(0.08, 0.9, 0.08), WOOD_DARK)
	dome(k, Vector3(0.0, ridge + 0.75, 0.0), 0.32, 0.45, 8, 3, BRASS)
	k.quad(Vector3(-0.8, ridge + 1.8, -0.6), Vector3(0.8, ridge + 1.8, -0.6), Vector3(0.0, ridge + 2.4, -0.6), Vector3(0.0, ridge + 2.4, -0.6), WOOD_DARK)
	dome(k, Vector3(0.0, ridge + 1.85, 0.0), 0.9, 0.55, 8, 2, SNOW, MeshKit.KIND_SNOW, 0.7)
	# Porte et auvent.
	k.wall_rect(Vector3(-9.0, 0, 3.6), Vector3(1, 0, 0), Vector3(0, 0, 1), 8.3, 0.9, 9.7, 3.2, 0.05, WOOD_DARK)
	k.xform = base
	# Aile du préau (abri ouvert sur poteaux) côté droit.
	for px: float in [5.0, 9.4]:
		for pz: float in [0.0, 3.4]:
			cyl(k, Vector3(px, 0.0, pz), Vector3.UP, 0.14, 2.9, 6, WOOD, MeshKit.KIND_PLAIN, false)
	k.xform = base * Transform3D(Basis(), Vector3(7.2, 0, 1.7))
	var roofb: Transform3D = k.xform
	k.xform = roofb * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	Chalet.snow_roof(k, 2.6, 2.8, 2.9 + 2.6 * 0.5, 0.5, 0.25, 0.6, ROOF, key + 3, WOOD * 0.8)
	k.xform = base
	# Cour : sol clair, marelle colorée, toboggan, sapin, barrière.
	rbox(k, Vector3(-2.0, 0.17, 4.4), Vector3(6.6, 0.03, 3.3), 0.8, Color(0.86, 0.84, 0.80))
	var hop: Array[Color] = [Color(0.85, 0.30, 0.25), Color(0.95, 0.75, 0.25), Color(0.30, 0.55, 0.80), Color(0.35, 0.65, 0.40)]
	for i: int in 6:
		var z: float = 6.6 - float(i) * 0.75
		if i == 2 or i == 4:
			for sx2: float in [-0.38, 0.38]:
				k.box(Vector3(-4.8 + sx2, 0.22, z), Vector3(0.33, 0.02, 0.33), hop[(i + int(sx2 > 0.0)) % 4])
		else:
			k.box(Vector3(-4.8, 0.22, z), Vector3(0.33, 0.02, 0.33), hop[i % 4])
	# Toboggan : échelle, plateforme, glissière courbe.
	var tb: Vector3 = Vector3(1.2, 0.2, 4.4)
	for sx3: float in [-0.45, 0.45]:
		k.box(tb + Vector3(sx3, 0.9, -1.0), Vector3(0.05, 0.9, 0.05), Color(0.85, 0.30, 0.25))
	rbox(k, tb + Vector3(0.0, 1.8, -1.0), Vector3(0.55, 0.06, 0.45), 0.12, Color(0.95, 0.75, 0.25))
	for i2: int in 6:
		var t0: float = float(i2) / 6.0
		var t1: float = float(i2 + 1) / 6.0
		var p0: Vector3 = tb + Vector3(0.0, 1.8 * (1.0 - t0 * t0 * (3.0 - 2.0 * t0)), -0.55 + t0 * 2.6)
		var p1: Vector3 = tb + Vector3(0.0, 1.8 * (1.0 - t1 * t1 * (3.0 - 2.0 * t1)), -0.55 + t1 * 2.6)
		k.quad(p0 + Vector3(-0.38, 0.05, 0), p1 + Vector3(-0.38, 0.05, 0), p1 + Vector3(0.38, 0.05, 0), p0 + Vector3(0.38, 0.05, 0), Color(0.30, 0.55, 0.80), MeshKit.KIND_PLAIN, Vector3.UP)
	fir(k, Vector3(-8.4, 0.15, 6.4), 4.2)
	fir(k, Vector3(8.6, 0.15, 6.8), 3.2)
	k.xform = base * Transform3D(Basis(), Vector3(0, 0.15, 0))
	fence(k, 10.0, -0.4, 7.9, WOOD, 2.6)
	k.xform = base
	bench(k, Vector3(-1.5, 0.15, 1.2), 0.0)


# ---- Poste : maison de pierre et crépi, bandeau jaune, boîte aux lettres ----------------------------------

static func _poste(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 7.6, 6.2, GRAVEL)
	var hx: float = 5.6
	var hz: float = 4.2
	house(k, base, hx, hz, 5.6, 40.0, 0.8, RENDER, key, true, false, 2.6)
	var yellow: Color = Color(0.95, 0.76, 0.18)
	k.box(Vector3(0.0, 2.95, hz + 0.08), Vector3(3.2, 0.32, 0.06), yellow)
	k.box(Vector3(0.0, 2.95, hz + 0.15), Vector3(2.6, 0.08, 0.02), FR_BLUE)
	window_row(k, hx, hz, 0.9, 3, 1.4, 1.7, STONE, Color(0, 0, 0, 0), true)
	window_row(k, hx, hz, 3.7, 3, 1.0, 1.3, STONE, SHUTTER_BLUE)
	window_row(k, hx, -hz, 3.7, 3, 1.0, 1.3, STONE, SHUTTER_BLUE)
	side_windows(k, hx, hz, 3.7, 2, 0.9, 1.2, STONE, SHUTTER_BLUE)
	k.wall_rect(Vector3(-hx, 0, hz), Vector3(1, 0, 0), Vector3(0, 0, 1), hx - 0.7, 0.9, hx + 0.7, 2.6, 0.05, WOOD_DARK)
	k.wall_rect(Vector3(-hx, 0, hz), Vector3(1, 0, 0), Vector3(0, 0, 1), hx - 0.55, 1.7, hx + 0.55, 2.4, 0.07, GLASS, MeshKit.KIND_GLOW)
	# Auvent arrondi au-dessus de la porte.
	dome(k, Vector3(0.0, 2.6, hz + 0.05), 1.0, 0.45, 10, 2, WOOD_DARK, MeshKit.KIND_PLAIN, 0.7)
	dome(k, Vector3(0.0, 2.75, hz + 0.05), 0.95, 0.38, 10, 2, SNOW, MeshKit.KIND_SNOW, 0.65)
	# Boîte aux lettres jaune sur pied, banc, lampadaire.
	var bx: Vector3 = Vector3(3.0, 0.1, hz + 1.6)
	cyl(k, bx, Vector3.UP, 0.08, 0.8, 6, IRON, MeshKit.KIND_PLAIN, false)
	rbox(k, bx + Vector3(0, 1.15, 0), Vector3(0.38, 0.35, 0.26), 0.12, yellow)
	dome(k, bx + Vector3(0, 1.5, 0), 0.38, 0.2, 10, 2, yellow, MeshKit.KIND_PLAIN, 0.26)
	k.box(bx + Vector3(0, 1.3, 0.27), Vector3(0.2, 0.03, 0.01), IRON)
	bench(k, Vector3(-3.2, 0.1, hz + 1.5), 0.0)
	lamp(k, Vector3(-5.8, 0.1, hz + 1.7))
	fir(k, Vector3(6.6, 0.1, -3.0), 3.0)


# ---- Centre médical : volume blanc aux angles arrondis, bandeau de mélèze, croix verte, ambulance ------------

static func _medical(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 9.4, 7.0, Color(0.74, 0.73, 0.71))
	var hx: float = 7.6
	var hz: float = 4.6
	rbox(k, Vector3(0.0, 0.0, 0.0), Vector3(hx + 0.2, 0.8, hz + 0.2), 1.4, STONE)
	rbox(k, Vector3(0.0, 3.8, 0.0), Vector3(hx, 3.0, hz), 1.4, Color(0.96, 0.95, 0.93))
	# Bandeau de bois à l'étage, grandes baies, toit plat enneigé aux bords arrondis.
	rbox(k, Vector3(0.0, 5.0, 0.0), Vector3(hx + 0.05, 1.0, hz + 0.05), 1.42, WOOD)
	for z: float in [hz + 0.08, -hz - 0.08]:
		var n: Vector3 = Vector3(0, 0, signf(z))
		var r: Vector3 = Vector3(signf(z), 0, 0)
		var o: Vector3 = Vector3(-hx * signf(z), 0, z)
		for i: int in 5:
			var uc: float = 2.0 * hx * (float(i) + 0.5) / 5.0
			k.wall_rect(o, r, n, uc - 0.95, 1.2, uc + 0.95, 2.9, 0.02, GLASS_COOL * 1.15, MeshKit.KIND_GLOW)
			k.wall_rect(o, r, n, uc - 0.7, 4.4, uc + 0.7, 5.6, 0.04, GLASS, MeshKit.KIND_GLOW)
	rbox(k, Vector3(0.0, 6.95, 0.0), Vector3(hx + 0.35, 0.18, hz + 0.35), 1.6, Color(0.82, 0.82, 0.80))
	rbox(k, Vector3(0.0, 7.3, 0.0), Vector3(hx + 0.2, 0.22, hz + 0.2), 1.5, SNOW, MeshKit.KIND_SNOW)
	rbox(k, Vector3(0.0, 7.55, 0.0), Vector3(hx - 0.3, 0.12, hz - 0.3), 1.2, SNOW, MeshKit.KIND_SNOW)
	# Marquise d'entrée arrondie.
	rbox(k, Vector3(2.5, 3.0, hz + 1.5), Vector3(2.2, 0.12, 1.5), 0.7, Color(0.82, 0.82, 0.80))
	rbox(k, Vector3(2.5, 3.2, hz + 1.5), Vector3(2.1, 0.1, 1.4), 0.65, SNOW, MeshKit.KIND_SNOW)
	for sx: float in [0.6, 4.4]:
		cyl(k, Vector3(sx, 0.8, hz + 2.7), Vector3.UP, 0.09, 2.2, 6, IRON, MeshKit.KIND_PLAIN, false)
	# Croix verte lumineuse sur l'angle.
	var cg: Color = Color(0.20, 0.78, 0.42)
	var cp: Vector3 = Vector3(-hx + 1.2, 5.0, hz + 0.5)
	rbox(k, cp, Vector3(0.75, 0.25, 0.08), 0.06, cg, MeshKit.KIND_GLOW)
	rbox(k, cp, Vector3(0.25, 0.75, 0.08), 0.06, cg, MeshKit.KIND_GLOW)
	# Place d'ambulance et ambulance.
	for i2: int in 2:
		k.box(Vector3(-5.4 + float(i2) * 3.2, 0.17, hz + 3.0), Vector3(0.06, 0.02, 1.5), Color(0.95, 0.95, 0.95))
	_van(k, Vector3(-3.8, 0.15, hz + 3.0), PI * 0.5, Color(0.97, 0.97, 0.95), Color(0.85, 0.2, 0.18), true)
	fir(k, Vector3(8.2, 0.1, 4.8), 3.0)
	fir(k, Vector3(-8.4, 0.1, -4.4), 3.6)


## Fourgon doux (ambulance) : caisse arrondie, bande, gyrophare.
static func _van(k: MeshKit, at: Vector3, rot: float, body: Color, stripe: Color, siren: bool) -> void:
	var save: Transform3D = k.xform
	k.xform = save * Transform3D(Basis(Vector3.UP, rot), at)
	rbox(k, Vector3(0.0, 1.35, 0.3), Vector3(1.0, 0.95, 1.9), 0.4, body)
	rbox(k, Vector3(0.0, 0.95, -1.9), Vector3(0.98, 0.55, 0.6), 0.4, body)
	k.box(Vector3(0.0, 1.55, -1.62), Vector3(0.85, 0.32, 0.36), GLASS_COOL)
	rbox(k, Vector3(0.0, 1.1, 0.3), Vector3(1.02, 0.14, 1.92), 0.4, stripe)
	if siren:
		rbox(k, Vector3(0.0, 2.38, -1.0), Vector3(0.45, 0.09, 0.14), 0.08, Color(0.3, 0.5, 1.0), MeshKit.KIND_GLOW)
	for sx: float in [-0.92, 0.92]:
		for sz: float in [-1.6, 1.4]:
			cyl(k, Vector3(sx - signf(sx) * 0.1, 0.42, sz), Vector3(signf(sx), 0, 0), 0.4, 0.22, 10, IRON, MeshKit.KIND_PLAIN, true, Color(0.4, 0.4, 0.42))
	rbox(k, Vector3(0.0, 2.33, 0.4), Vector3(0.85, 0.06, 1.6), 0.35, SNOW, MeshKit.KIND_SNOW)
	k.xform = save


# ---- Caserne : trois remises aux portes rouges, tour de séchage, camion -----------------------------------

static func _pompiers(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 10.4, 7.4, Color(0.72, 0.71, 0.69))
	var hx: float = 7.0
	var hz: float = 4.8
	k.xform = base * Transform3D(Basis(), Vector3(-1.6, 0, -0.6))
	var b2: Transform3D = k.xform
	house(k, b2, hx, hz, 6.4, 30.0, 0.9, RENDER, key, true, false, 3.4, WOOD)
	k.xform = b2
	rbox(k, Vector3(0.0, 1.8, 0.0), Vector3(hx + 0.06, 1.6, hz + 0.06), 0.4, STONE)
	for i: int in 3:
		var x: float = -hx + 2.0 * hx * (float(i) + 0.5) / 3.0
		k.box(Vector3(x, 1.75, hz + 0.1), Vector3(1.55, 1.6, 0.06), STONE_DARK)
		k.box(Vector3(x, 1.65, hz + 0.16), Vector3(1.4, 1.5, 0.04), RED)
		for j: int in 4:
			k.box(Vector3(x, 0.6 + float(j) * 0.75, hz + 0.21), Vector3(1.38, 0.03, 0.01), RED * 0.8)
		k.box(Vector3(x, 2.65, hz + 0.21), Vector3(1.1, 0.22, 0.01), GLASS, MeshKit.KIND_GLOW)
	window_row(k, hx, hz, 4.2, 4, 1.0, 1.3, WOOD_DARK, RED)
	window_row(k, hx, -hz, 4.2, 4, 1.0, 1.3, WOOD_DARK, RED)
	k.xform = base
	# Tour de séchage des tuyaux, toit pyramidal enneigé.
	var tx: Vector3 = Vector3(7.4, 0.0, -2.2)
	rbox(k, tx + Vector3(0, 6.5, 0), Vector3(1.5, 6.5, 1.5), 0.35, RENDER)
	rbox(k, tx + Vector3(0, 0.6, 0), Vector3(1.6, 0.8, 1.6), 0.4, STONE)
	for y: float in [4.0, 8.0, 11.0]:
		k.box(tx + Vector3(0, y, 1.52), Vector3(0.4, 0.6, 0.02), GLASS, MeshKit.KIND_GLOW)
	k.box(tx + Vector3(0, 12.6, 1.53), Vector3(0.7, 0.28, 0.02), RED)
	for i2: int in 4:
		var a: float = TAU * (float(i2) + 0.5) / 4.0
		var c0: Vector3 = tx + Vector3(cos(a) * 2.4, 13.0, sin(a) * 2.4)
		var c1: Vector3 = tx + Vector3(cos(a + PI * 0.5) * 2.4, 13.0, sin(a + PI * 0.5) * 2.4)
		var top: Vector3 = tx + Vector3(0, 15.6, 0)
		k.tri(c0, c1, top, ROOF, MeshKit.KIND_PLAIN, Vector3(cos(a + PI * 0.25), 0.6, sin(a + PI * 0.25)))
		k.tri(c0 + Vector3(0, 0.25, 0), c1 + Vector3(0, 0.25, 0), top + Vector3(0, 0.2, 0), SNOW, MeshKit.KIND_SNOW, Vector3(cos(a + PI * 0.25), 0.6, sin(a + PI * 0.25)))
	# Camion rouge devant la remise, échelle argentée.
	var save: Transform3D = k.xform
	k.xform = base * Transform3D(Basis(Vector3.UP, PI * 0.06), Vector3(-1.6 - 4.6, 0.15, hz + 3.0))
	rbox(k, Vector3(0.0, 1.5, 0.6), Vector3(1.15, 1.05, 2.8), 0.4, RED)
	rbox(k, Vector3(0.0, 1.25, -2.9), Vector3(1.1, 0.85, 0.9), 0.45, RED)
	k.box(Vector3(0.0, 1.7, -3.6), Vector3(0.95, 0.4, 0.22), GLASS_COOL)
	rbox(k, Vector3(0.0, 1.05, 0.6), Vector3(1.17, 0.08, 2.82), 0.4, Color(0.95, 0.95, 0.92))
	for sx: float in [-0.5, 0.5]:
		k.box(Vector3(sx, 2.75, 0.4), Vector3(0.05, 0.05, 2.6), Color(0.82, 0.83, 0.85))
	for i3: int in 9:
		k.box(Vector3(0.0, 2.75, -2.0 + float(i3) * 0.55), Vector3(0.5, 0.03, 0.03), Color(0.82, 0.83, 0.85))
	rbox(k, Vector3(0.0, 2.25, -2.9), Vector3(0.5, 0.08, 0.15), 0.07, Color(0.3, 0.5, 1.0), MeshKit.KIND_GLOW)
	for sx2: float in [-1.05, 1.05]:
		for sz: float in [-2.7, 0.0, 2.2]:
			cyl(k, Vector3(sx2 - signf(sx2) * 0.12, 0.48, sz), Vector3(signf(sx2), 0, 0), 0.46, 0.26, 10, IRON, MeshKit.KIND_PLAIN, true, Color(0.4, 0.4, 0.42))
	k.xform = save
	lamp(k, Vector3(4.6, 0.1, 5.8))


# ---- Déchetterie : quai, bennes de couleur, grillage, loge du gardien -------------------------------------

static func _dechets(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 10.0, 8.6, Color(0.55, 0.55, 0.56))
	# Quai surélevé et garde-corps.
	rbox(k, Vector3(0.0, 0.9, -4.0), Vector3(8.6, 0.75, 2.6), 0.5, Color(0.70, 0.69, 0.66))
	for i: int in 12:
		k.box(Vector3(-8.2 + float(i) * 1.5, 2.2, -1.5), Vector3(0.04, 0.5, 0.04), Color(0.95, 0.75, 0.2))
	k.box(Vector3(0.0, 2.7, -1.5), Vector3(8.4, 0.04, 0.04), Color(0.95, 0.75, 0.2))
	# Bennes en contrebas (trapèzes aux bords adoucis).
	var cols: Array[Color] = [Color(0.25, 0.52, 0.30), Color(0.22, 0.40, 0.66), Color(0.90, 0.72, 0.20), Color(0.45, 0.45, 0.47)]
	for i2: int in 4:
		var x: float = -6.3 + float(i2) * 4.2
		var c: Color = cols[i2]
		var b0: Array[Vector3] = [Vector3(x - 1.5, 0.2, 0.0), Vector3(x + 1.5, 0.2, 0.0), Vector3(x + 1.5, 0.2, 2.6), Vector3(x - 1.5, 0.2, 2.6)]
		var b1: Array[Vector3] = [Vector3(x - 1.75, 1.9, -0.5), Vector3(x + 1.75, 1.9, -0.5), Vector3(x + 1.75, 1.9, 3.0), Vector3(x - 1.75, 1.9, 3.0)]
		for s: int in 4:
			var mid: Vector3 = (b0[s] + b0[(s + 1) % 4]) * 0.5
			k.quad(b0[s], b0[(s + 1) % 4], b1[(s + 1) % 4], b1[s], c, MeshKit.KIND_PLAIN, mid - Vector3(x, 0.2, 1.3))
		k.quad(b1[0] + Vector3(0.15, -0.3, 0.15), b1[1] + Vector3(-0.15, -0.3, 0.15), b1[2] + Vector3(-0.15, -0.3, -0.15), b1[3] + Vector3(0.15, -0.3, -0.15), c * 0.55, MeshKit.KIND_PLAIN, Vector3.UP)
		k.box(Vector3(x, 1.92, 1.25), Vector3(1.75, 0.06, 1.75), c * 1.1)
		rbox(k, Vector3(x, 1.75, 1.25), Vector3(1.4, 0.12, 1.4), 0.5, SNOW, MeshKit.KIND_SNOW)
	# Loge du gardien en bois.
	k.xform = base * Transform3D(Basis(), Vector3(7.4, 0.0, 5.4))
	house(k, k.xform, 1.9, 1.5, 2.6, 30.0, 0.5, WOOD, key, true, false, 0.4)
	window(k, Vector3(-1.9, 0, 1.5), Vector3(1, 0, 0), Vector3(0, 0, 1), 1.9, 1.0, 1.0, 1.0, WOOD_DARK)
	k.xform = base
	# Grillage vert sur poteaux, haie de sapins (écran visuel).
	for side: Array in [[Vector2(-9.6, -7.8), Vector2(9.6, -7.8)], [Vector2(-9.6, -7.8), Vector2(-9.6, 7.6)], [Vector2(9.6, -7.8), Vector2(9.6, 3.0)]]:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var n: int = int(a.distance_to(b) / 2.4)
		for i3: int in n + 1:
			var p: Vector2 = a.lerp(b, float(i3) / float(n))
			k.box(Vector3(p.x, 1.0, p.y), Vector3(0.05, 1.0, 0.05), Color(0.20, 0.35, 0.26))
		var m: Vector2 = (a + b) * 0.5
		k.box(Vector3(m.x, 1.0, m.y), Vector3(absf(b.x - a.x) * 0.5 + 0.02, 0.9, absf(b.y - a.y) * 0.5 + 0.02), Color(0.26, 0.42, 0.32, 1.0))
	for i4: int in 4:
		fir(k, Vector3(-9.8 + float(i4) * 0.4, 0.1, -5.0 + float(i4) * 3.8), 3.4 + float(i4 % 2) * 0.8)


# ---- Gare routière : marquise courbe sur poteaux, quais, salle d'attente vitrée, car ----------------------

static func _gare(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 11.0, 8.0, Color(0.62, 0.62, 0.63))
	# Quais (bordures claires) et marquage.
	for z: float in [-1.0, 3.8]:
		rbox(k, Vector3(-1.0, 0.3, z), Vector3(8.0, 0.15, 0.9), 0.5, Color(0.86, 0.84, 0.80))
	for i: int in 3:
		k.box(Vector3(-6.0 + float(i) * 5.0, 0.17, 1.4), Vector3(0.08, 0.02, 1.4), Color(0.95, 0.95, 0.95))
	# Marquise en arc : nervures de bois et couverture enneigée.
	var ribs: int = 7
	var length: float = 16.0
	for i2: int in ribs:
		var x: float = -9.0 + length * float(i2) / float(ribs - 1)
		cyl(k, Vector3(x, 0.4, -1.0), Vector3.UP, 0.13, 3.6, 6, WOOD_DARK, MeshKit.KIND_PLAIN, false)
		cyl(k, Vector3(x, 0.4, 3.8), Vector3.UP, 0.13, 3.6, 6, WOOD_DARK, MeshKit.KIND_PLAIN, false)
	var seg: int = 8
	for s: int in seg:
		var a0: float = PI * float(s) / float(seg)
		var a1: float = PI * float(s + 1) / float(seg)
		var z0: float = 1.4 - cos(a0) * 3.6
		var z1: float = 1.4 - cos(a1) * 3.6
		var y0: float = 4.0 + sin(a0) * 1.3
		var y1: float = 4.0 + sin(a1) * 1.3
		var n0: Vector3 = Vector3(0, sin(a0), -cos(a0))
		var n1: Vector3 = Vector3(0, sin(a1), -cos(a1))
		var xa: float = -9.6
		var xb: float = 7.6
		_stri(k, Vector3(xa, y0, z0), Vector3(xb, y0, z0), Vector3(xb, y1, z1), n0, n0, n1, Color(0.42, 0.30, 0.20), MeshKit.KIND_PLAIN)
		_stri(k, Vector3(xa, y0, z0), Vector3(xb, y1, z1), Vector3(xa, y1, z1), n0, n1, n1, Color(0.42, 0.30, 0.20), MeshKit.KIND_PLAIN)
		_stri(k, Vector3(xa, y0 + 0.25, z0), Vector3(xb, y0 + 0.25, z0), Vector3(xb, y1 + 0.25, z1), n0, n0, n1, SNOW, MeshKit.KIND_SNOW)
		_stri(k, Vector3(xa, y0 + 0.25, z0), Vector3(xb, y1 + 0.25, z1), Vector3(xa, y1 + 0.25, z1), n0, n1, n1, SNOW, MeshKit.KIND_SNOW)
		for xe: float in [xa, xb]:
			var sd: float = signf(xe)
			k.quad(Vector3(xe, y0, z0), Vector3(xe, y1, z1), Vector3(xe, y1 + 0.25, z1), Vector3(xe, y0 + 0.25, z0), Color(0.36, 0.25, 0.16), MeshKit.KIND_PLAIN, Vector3(sd, 0, 0))
	# Salle d'attente vitrée au fond, toit enneigé, tableau des départs.
	rbox(k, Vector3(-2.0, 1.8, -5.4), Vector3(5.5, 1.6, 1.8), 0.7, WOOD)
	k.box(Vector3(-2.0, 1.9, -3.58), Vector3(4.6, 1.1, 0.03), GLASS, MeshKit.KIND_GLOW)
	for i3: int in 6:
		k.box(Vector3(-6.0 + float(i3) * 1.6, 1.9, -3.54), Vector3(0.06, 1.15, 0.03), WOOD_DARK)
	rbox(k, Vector3(-2.0, 3.55, -5.4), Vector3(5.9, 0.15, 2.2), 0.9, ROOF)
	rbox(k, Vector3(-2.0, 3.8, -5.4), Vector3(5.8, 0.15, 2.1), 0.9, SNOW, MeshKit.KIND_SNOW)
	cyl(k, Vector3(5.6, 0.3, 5.6), Vector3.UP, 0.08, 2.2, 6, IRON, MeshKit.KIND_PLAIN, false)
	rbox(k, Vector3(5.6, 2.8, 5.6), Vector3(0.9, 0.5, 0.08), 0.12, IRON)
	k.box(Vector3(5.6, 2.8, 5.69), Vector3(0.75, 0.36, 0.01), Color(1.0, 0.62, 0.22), MeshKit.KIND_GLOW)
	# Car à quai.
	var save: Transform3D = k.xform
	k.xform = base * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-1.0, 0.2, 1.4))
	bus_into(k, NAVETTE)
	k.xform = save
	fir(k, Vector3(9.6, 0.2, -6.0), 3.8)


# ---- Office de tourisme : chalet à verrière en pignon, panneau « i », oriflammes, râtelier à skis ------------

static func _tourisme(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 7.6, 6.6, GRAVEL)
	var hx: float = 5.4
	var hz: float = 4.6
	house(k, base, hx, hz, 3.6, 50.0, 0.9, WOOD, key, false, true, 0.9)
	# Pignon avant entièrement vitré (verrière triangulaire en lattes).
	var tp: float = tan(deg_to_rad(50.0))
	var z: float = hz + 0.06
	k.tri(Vector3(-hx + 0.5, 0.9, z), Vector3(hx - 0.5, 0.9, z), Vector3(0.0, 3.6 + hx * tp - 0.7, z), GLASS, MeshKit.KIND_GLOW, Vector3(0, 0, 1))
	k.quad(Vector3(-hx + 0.5, 0.9, z), Vector3(hx - 0.5, 0.9, z), Vector3(hx - 0.5, 3.6, z), Vector3(-hx + 0.5, 3.6, z), GLASS, MeshKit.KIND_GLOW, Vector3(0, 0, 1))
	for i: int in 7:
		var x: float = -hx + 0.5 + (2.0 * hx - 1.0) * float(i) / 6.0
		var top: float = 3.6 + (hx - absf(x)) * tp - 0.7
		k.box(Vector3(x, (0.9 + top) * 0.5, z + 0.04), Vector3(0.07, (top - 0.9) * 0.5, 0.04), WOOD_DARK)
	for y: float in [2.3, 3.6, 5.2]:
		var half: float = minf(hx - 0.5, (3.6 + hx * tp - 0.7 - y) / tp)
		if half > 0.2:
			k.box(Vector3(0.0, y, z + 0.04), Vector3(half, 0.06, 0.04), WOOD_DARK)
	side_windows(k, hx, hz, 1.4, 2, 1.1, 1.3, WOOD_DARK, SHUTTER_GREEN)
	# Panneau « i » bleu sur poteau.
	var sp: Vector3 = Vector3(4.6, 0.1, hz + 2.0)
	cyl(k, sp, Vector3.UP, 0.08, 2.6, 6, IRON, MeshKit.KIND_PLAIN, false)
	cyl(k, sp + Vector3(0, 3.1, -0.06), Vector3(0, 0, 1), 0.62, 0.12, 18, Color(0.16, 0.36, 0.70), MeshKit.KIND_PLAIN, true)
	k.box(sp + Vector3(0, 2.95, 0.08), Vector3(0.08, 0.27, 0.02), Color(0.98, 0.98, 0.98), MeshKit.KIND_GLOW)
	k.box(sp + Vector3(0, 3.38, 0.08), Vector3(0.09, 0.09, 0.02), Color(0.98, 0.98, 0.98), MeshKit.KIND_GLOW)
	# Oriflammes colorées et râtelier à skis.
	var fl: Array[Color] = [Color(0.85, 0.30, 0.25), Color(0.95, 0.75, 0.25), Color(0.25, 0.55, 0.80)]
	for i2: int in 3:
		var p: Vector3 = Vector3(-6.6 + float(i2) * 1.3, 0.1, hz + 1.8)
		cyl(k, p, Vector3.UP, 0.05, 5.0, 5, Color(0.88, 0.88, 0.86), MeshKit.KIND_PLAIN, false)
		k.quad(p + Vector3(0.05, 3.0, 0), p + Vector3(0.75, 3.2, 0), p + Vector3(0.75, 4.9, 0), p + Vector3(0.05, 4.9, 0), fl[i2], MeshKit.KIND_PLAIN, Vector3(0, 0, 1))
		k.quad(p + Vector3(0.05, 3.0, 0), p + Vector3(0.05, 4.9, 0), p + Vector3(0.75, 4.9, 0), p + Vector3(0.75, 3.2, 0), fl[i2] * 0.85, MeshKit.KIND_PLAIN, Vector3(0, 0, -1))
	k.box(Vector3(-2.2, 0.75, hz + 1.2), Vector3(1.6, 0.05, 0.1), WOOD_DARK)
	for i3: int in 7:
		var c: Color = fl[i3 % 3]
		k.box(Vector3(-3.5 + float(i3) * 0.42, 0.95, hz + 1.25), Vector3(0.05, 0.85, 0.02), c)
	fir(k, Vector3(6.8, 0.1, -3.8), 3.4)


# ---- Parc : allées en croix, kiosque à musique au dôme enneigé, étang gelé, bancs, sapins --------------------

static func _parc(k: MeshKit, base: Transform3D, key: int) -> void:
	rbox(k, Vector3(0.0, -0.6, 0.0), Vector3(10.0, 0.78, 10.0), 2.2, LAWN_SNOW, MeshKit.KIND_SNOW)
	# Allées et rond central.
	rbox(k, Vector3(0.0, 0.2, 0.0), Vector3(1.2, 0.03, 9.6), 1.1, GRAVEL)
	rbox(k, Vector3(0.0, 0.2, 0.0), Vector3(9.6, 0.03, 1.2), 1.1, GRAVEL)
	cyl(k, Vector3(0.0, 0.18, 0.0), Vector3.UP, 4.0, 0.06, 24, GRAVEL, MeshKit.KIND_PLAIN, true)
	# Kiosque : socle octogonal, colonnettes, dôme enneigé, épi.
	cyl(k, Vector3(0.0, 0.2, 0.0), Vector3.UP, 2.9, 0.6, 8, STONE, MeshKit.KIND_PLAIN, true, Color(0.78, 0.72, 0.62))
	for i: int in 8:
		var a: float = TAU * float(i) / 8.0
		cyl(k, Vector3(cos(a) * 2.5, 0.8, sin(a) * 2.5), Vector3.UP, 0.1, 2.6, 6, Color(0.92, 0.90, 0.86), MeshKit.KIND_PLAIN, false)
		k.box(Vector3(cos(a + PI / 8.0) * 2.42, 1.3, sin(a + PI / 8.0) * 2.42), Vector3(0.9, 0.04, 0.04).rotated(Vector3.UP, 0.0), IRON)
	cyl(k, Vector3(0.0, 3.4, 0.0), Vector3.UP, 3.2, 0.25, 16, Color(0.30, 0.42, 0.36), MeshKit.KIND_PLAIN, false)
	dome(k, Vector3(0.0, 3.6, 0.0), 3.15, 1.6, 16, 4, Color(0.30, 0.42, 0.36))
	dome(k, Vector3(0.0, 3.75, 0.0), 2.75, 1.55, 16, 3, SNOW, MeshKit.KIND_SNOW)
	cyl(k, Vector3(0.0, 5.2, 0.0), Vector3.UP, 0.06, 0.9, 5, BRASS)
	dome(k, Vector3(0.0, 6.05, 0.0), 0.16, 0.2, 6, 2, BRASS)
	# Étang gelé dans un angle, bordure de pierre.
	var pc: Vector3 = Vector3(5.6, 0.18, -5.6)
	cyl(k, pc, Vector3.UP, 3.0, 0.1, 20, STONE_DARK, MeshKit.KIND_PLAIN, true)
	cyl(k, pc + Vector3(0, 0.06, 0), Vector3.UP, 2.6, 0.08, 20, Color(0.66, 0.80, 0.90), MeshKit.KIND_PLAIN, true)
	# Bancs, lampadaires, sapins et massifs.
	for q: Vector2 in [Vector2(-5.4, 2.2), Vector2(5.4, 2.2), Vector2(-2.2, -5.4), Vector2(2.2, 5.4)]:
		bench(k, Vector3(q.x, 0.15, q.y), 0.0 if absf(q.x) > absf(q.y) else PI * 0.5)
	for q2: Vector2 in [Vector2(-1.9, 6.5), Vector2(1.9, -6.5), Vector2(6.5, 1.9), Vector2(-6.5, -1.9)]:
		lamp(k, Vector3(q2.x, 0.15, q2.y))
	var seeds: Array[Vector3] = [Vector3(-6.8, 0.15, -6.6), Vector3(-4.4, 0.15, -7.6), Vector3(-7.4, 0.15, 5.8), Vector3(6.8, 0.15, 6.4), Vector3(4.2, 0.15, 7.6)]
	for i2: int in seeds.size():
		fir(k, seeds[i2], 3.6 + float((key + i2) % 3) * 0.8)
	for q3: Vector2 in [Vector2(-4.0, 4.0), Vector2(4.0, -2.6)]:
		dome(k, Vector3(q3.x, 0.15, q3.y), 1.0, 0.7, 10, 3, Color(0.20, 0.36, 0.26))
		dome(k, Vector3(q3.x, 0.4, q3.y), 0.8, 0.55, 10, 2, SNOW, MeshKit.KIND_SNOW)


# ---- Salle des fêtes : grande halle bois et pierre, baies cintrées lumineuses, guirlandes -------------------

static func _fetes(k: MeshKit, base: Transform3D, key: int) -> void:
	_pad(k, 10.0, 7.4, GRAVEL)
	var hx: float = 8.4
	var hz: float = 5.2
	house(k, base, hx, hz, 4.6, 34.0, 1.1, WOOD, key, true, true, 1.0)
	# Baies cintrées (rectangle + demi-disque lumineux) encadrées de bois sombre.
	for z: float in [hz + 0.05, -hz - 0.05]:
		for i: int in 4:
			var x: float = -hx + 2.0 * hx * (float(i) + 0.5) / 4.0
			if z > 0.0 and i == 1:
				continue
			k.box(Vector3(x, 2.2, z), Vector3(0.95, 1.2, 0.04), WOOD_DARK)
			k.box(Vector3(x, 2.2, z + signf(z) * 0.03), Vector3(0.8, 1.1, 0.03), GLASS, MeshKit.KIND_GLOW)
			cyl(k, Vector3(x, 3.3, z - signf(z) * 0.02), Vector3(0, 0, signf(z)), 0.95, 0.06, 12, WOOD_DARK, MeshKit.KIND_PLAIN, true)
			cyl(k, Vector3(x, 3.3, z + signf(z) * 0.03), Vector3(0, 0, signf(z)), 0.8, 0.05, 12, GLASS, MeshKit.KIND_GLOW, true)
	# Porche d'entrée à deux pans, portes.
	var ex: float = -hx + 2.0 * hx * 1.5 / 4.0
	k.box(Vector3(ex, 1.6, hz + 0.08), Vector3(1.3, 1.4, 0.05), WOOD_DARK)
	k.box(Vector3(ex, 2.75, hz + 0.12), Vector3(1.1, 0.2, 0.03), GLASS, MeshKit.KIND_GLOW)
	for px: float in [ex - 1.6, ex + 1.6]:
		cyl(k, Vector3(px, 0.6, hz + 2.2), Vector3.UP, 0.13, 2.8, 6, WOOD, MeshKit.KIND_PLAIN, false)
	var save: Transform3D = k.xform
	k.xform = base * Transform3D(Basis(), Vector3(ex, 0, hz + 1.2))
	Chalet.snow_roof(k, 2.2, 1.3, 3.4 + 2.2 * 0.6, 0.6, 0.25, 0.5, ROOF, key + 9, WOOD * 0.8, true)
	k.xform = save
	# Guirlande en festons vers un mât, lampadaires.
	var pole: Vector3 = Vector3(hx + 1.4, 0.1, hz + 3.0)
	cyl(k, pole, Vector3.UP, 0.08, 5.2, 6, WOOD_DARK, MeshKit.KIND_PLAIN, false)
	var a: Vector3 = Vector3(hx * 0.2, 4.6, hz + 0.3)
	var b: Vector3 = pole + Vector3(0, 5.0, 0)
	for i2: int in 14:
		var t: float = float(i2) / 13.0
		var p: Vector3 = a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.9, 0)
		k.box(p, Vector3(0.09, 0.09, 0.09), [GLASS, Color(1.0, 0.45, 0.35), Color(0.55, 0.85, 1.0)][i2 % 3] as Color, MeshKit.KIND_GLOW)
	lamp(k, Vector3(-hx - 1.0, 0.1, hz + 2.0))
	fir(k, Vector3(-hx - 1.4, 0.1, -3.0), 3.8)


# =============================================================================================
# Chantier public : palissade, dalle, murs qui montent, échafaudage, grue
# =============================================================================================

static func _site(k: MeshKit, base: Transform3D, it: Dictionary, progress: float, key: int) -> void:
	var hx: float = float(it["w"]) * 0.42
	var hz: float = float(it["d"]) * 0.42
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


# =============================================================================================
# Navettes : abri d'arrêt, bus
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


## Bus de navette (≈ 10 m, avant vers -Z) écrit dans un MeshKit : caisse aux arêtes arrondies, bandeau vitré
## lumineux, toit enneigé, roues.
static func bus_into(k: MeshKit, body: Color) -> void:
	rbox(k, Vector3(0.0, 1.75, 0.0), Vector3(1.25, 1.2, 4.9), 0.55, body)
	rbox(k, Vector3(0.0, 2.15, 0.0), Vector3(1.27, 0.48, 4.6), 0.55, Color(0.30, 0.36, 0.40))
	for i: int in 6:
		k.box(Vector3(1.29, 2.15, -3.6 + float(i) * 1.45), Vector3(0.01, 0.38, 0.6), GLASS, MeshKit.KIND_GLOW)
		k.box(Vector3(-1.29, 2.15, -3.6 + float(i) * 1.45), Vector3(0.01, 0.38, 0.6), GLASS, MeshKit.KIND_GLOW)
	k.box(Vector3(0.0, 2.2, -4.92), Vector3(1.05, 0.55, 0.02), GLASS_COOL * 1.1)
	k.box(Vector3(0.0, 2.9, -4.92), Vector3(0.8, 0.14, 0.02), Color(1.0, 0.62, 0.22), MeshKit.KIND_GLOW)
	for sx: float in [-0.85, 0.85]:
		k.box(Vector3(sx, 0.95, -4.92), Vector3(0.18, 0.1, 0.02), Color(1.0, 0.95, 0.8), MeshKit.KIND_GLOW)
	rbox(k, Vector3(0.0, 1.0, 0.0), Vector3(1.27, 0.12, 4.92), 0.55, Color(0.95, 0.93, 0.88))
	rbox(k, Vector3(0.0, 3.0, 0.0), Vector3(1.05, 0.08, 4.5), 0.5, SNOW, MeshKit.KIND_SNOW)
	for sx2: float in [-1.12, 1.12]:
		for sz: float in [-3.1, 3.0]:
			cyl(k, Vector3(sx2 - signf(sx2) * 0.12, 0.5, sz), Vector3(signf(sx2), 0, 0), 0.5, 0.26, 12, IRON, MeshKit.KIND_PLAIN, true, Color(0.45, 0.45, 0.47))


static func bus() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	bus_into(k, NAVETTE)
	return k.commit()


# ---- Église du village (Hameau) : nef crépie à chaînes d'angle, clocher-porche à bulbe savoyard, abside -------
static func church(k: MeshKit, base: Transform3D, key: int) -> void:
	k.xform = base
	_pad(k, 8.5, 11.5, GRAVEL)
	var hx: float = 4.6
	var hz: float = 6.5
	var wh: float = 7.0
	var nave: Transform3D = base * Transform3D(Basis(), Vector3(0.0, 0.0, -1.0))
	house(k, nave, hx, hz, wh, 38.0, 0.7, RENDER, key, false, false, 1.1)
	k.xform = nave
	# Chaînes d'angle en pierre et corniche.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for i: int in 6:
				var long: bool = i % 2 == 0
				k.box(Vector3(sx * (hx + 0.02), 1.5 + float(i) * 0.95, sz * (hz - (0.4 if long else 0.28))), Vector3(0.05, 0.36, 0.5 if long else 0.32), STONE)
	# Hautes baies cintrées éclairées, trois par côté.
	for sx2: float in [-1.0, 1.0]:
		var n: Vector3 = Vector3(sx2, 0.0, 0.0)
		var o: Vector3 = Vector3(sx2 * hx, 0.0, -hz)
		var r: Vector3 = Vector3(0.0, 0.0, 1.0)
		for j: int in 3:
			var uc: float = 2.6 + float(j) * 4.0
			window(k, o, r, n, uc, 2.3, 1.05, 2.5, STONE)
			cyl(k, Vector3(sx2 * (hx + 0.02), 4.8, -hz + uc), n, 0.66, 0.05, 12, STONE, MeshKit.KIND_PLAIN, true)
			cyl(k, Vector3(sx2 * (hx + 0.05), 4.8, -hz + uc), n, 0.52, 0.06, 12, GLASS, MeshKit.KIND_GLOW, true)
	# Abside en demi-rond au chevet, toit conique enneigé.
	cyl(k, Vector3(0.0, -0.6, -hz), Vector3.UP, 3.75, 1.7, 16, STONE, MeshKit.KIND_PLAIN, false)
	cyl(k, Vector3(0.0, 1.1, -hz), Vector3.UP, 3.6, 4.9, 16, RENDER, MeshKit.KIND_PLAIN, false)
	cyl(k, Vector3(0.0, 6.0, -hz), Vector3.UP, 4.1, 0.35, 16, ROOF, MeshKit.KIND_PLAIN, false)
	cyl(k, Vector3(0.0, 6.35, -hz), Vector3.UP, 4.0, 2.4, 16, SNOW, MeshKit.KIND_SNOW, true, SNOW, 0.35)
	for a: float in [-0.9, 0.0, 0.9]:
		var d: Vector3 = Vector3(sin(a), 0.0, -cos(a))
		var p: Vector3 = Vector3(0.0, 0.0, -hz) + d * 3.62
		k.wall_rect(p - Vector3(-d.z, 0.0, d.x) * 0.4, Vector3(-d.z, 0.0, d.x), d, 0.0, 2.6, 0.8, 4.4, 0.02, GLASS, MeshKit.KIND_GLOW)
	k.xform = base
	# Clocher-porche : tour crépie à chaînes d'angle, horloges, abat-sons, bulbe à lanternon.
	var tz: float = hz - 1.0 + 1.6
	var th: float = 17.0
	rbox(k, Vector3(0.0, 0.2, tz), Vector3(2.15, 1.0, 2.15), 0.2, STONE)
	rbox(k, Vector3(0.0, th * 0.5, tz), Vector3(1.95, th * 0.5, 1.95), 0.18, RENDER)
	for sx3: float in [-1.0, 1.0]:
		for sz3: float in [-1.0, 1.0]:
			for i2: int in 15:
				var lg: bool = i2 % 2 == 0
				var y2: float = 1.6 + float(i2) * 1.0
				k.box(Vector3(sx3 * (1.96 - (0.3 if lg else 0.22)), y2, sz3 * 1.97 + tz), Vector3(0.36 if lg else 0.24, 0.4, 0.04), STONE)
	k.box(Vector3(0.0, 9.0, tz), Vector3(2.05, 0.14, 2.05), STONE)
	k.box(Vector3(0.0, th, tz), Vector3(2.2, 0.22, 2.2), STONE)
	k.box(Vector3(0.0, th + 0.3, tz), Vector3(2.25, 0.1, 2.25), SNOW, MeshKit.KIND_SNOW)
	for f: int in 4:
		var ang: float = PI * 0.5 * float(f)
		var nf: Vector3 = Vector3(sin(ang), 0.0, cos(ang))
		var rf: Vector3 = Vector3(cos(ang), 0.0, -sin(ang))
		var face: Vector3 = Vector3(0.0, 0.0, tz) + nf * 1.96
		# Baies du beffroi (abat-sons en bois) et arc.
		k.wall_rect(face - rf * 0.6, rf, nf, 0.0, 13.0, 1.2, 15.2, 0.02, WOOD_DARK)
		cyl(k, face + Vector3(0.0, 15.2, 0.0), nf, 0.6, 0.03, 10, WOOD_DARK, MeshKit.KIND_PLAIN, true)
		for sl: int in 4:
			k.wall_rect(face - rf * 0.55, rf, nf, 0.0, 13.2 + 0.5 * float(sl), 1.1, 13.35 + 0.5 * float(sl), 0.05, WOOD)
		# Horloge cerclée de laiton.
		cyl(k, face + Vector3(0.0, 11.4, 0.0), nf, 0.85, 0.1, 20, BRASS, MeshKit.KIND_PLAIN, true, BRASS)
		cyl(k, face + nf * 0.08 + Vector3(0.0, 11.4, 0.0), nf, 0.7, 0.05, 20, Color(0.98, 0.96, 0.9), MeshKit.KIND_GLOW, true)
		k.wall_rect(face - rf * 0.03, rf, nf, 0.0, 11.4, 0.06, 11.95, 0.16, IRON)
		k.wall_rect(face, rf, nf, 0.0, 11.36, 0.4, 11.43, 0.16, IRON)
	# Bulbe savoyard : collerette, bulbe, col, lanternon éclairé, petit bulbe, flèche et croix.
	var bt: Vector3 = Vector3(0.0, th + 0.4, tz)
	var tin: Color = Color(0.38, 0.43, 0.46)
	cyl(k, bt, Vector3.UP, 2.0, 0.9, 16, tin, MeshKit.KIND_PLAIN, false, Color(0, 0, 0, 0), 1.45)
	dome(k, bt + Vector3(0.0, 0.9, 0.0), 1.7, 1.6, 16, 4, tin, MeshKit.KIND_PLAIN)
	cyl(k, bt + Vector3(0.0, 0.85, 0.0), Vector3.UP, 1.7, 0.06, 16, tin)
	dome(k, bt + Vector3(0.0, 1.75, 0.0), 1.05, 0.8, 14, 2, SNOW, MeshKit.KIND_SNOW)
	cyl(k, bt + Vector3(0.0, 2.35, 0.0), Vector3.UP, 0.62, 0.5, 12, tin, MeshKit.KIND_PLAIN, false, Color(0, 0, 0, 0), 0.45)
	rbox(k, bt + Vector3(0.0, 3.35, 0.0), Vector3(0.5, 0.55, 0.5), 0.1, RENDER)
	for f2: int in 4:
		var a2: float = PI * 0.5 * float(f2)
		var n2: Vector3 = Vector3(sin(a2), 0.0, cos(a2))
		var r2: Vector3 = Vector3(cos(a2), 0.0, -sin(a2))
		k.wall_rect(bt + n2 * 0.5 - r2 * 0.2, r2, n2, 0.0, 3.05, 0.4, 3.65, 0.02, GLASS, MeshKit.KIND_GLOW)
	cyl(k, bt + Vector3(0.0, 3.9, 0.0), Vector3.UP, 0.7, 0.12, 12, tin)
	dome(k, bt + Vector3(0.0, 4.0, 0.0), 0.62, 0.95, 12, 3, tin)
	dome(k, bt + Vector3(0.0, 4.4, 0.0), 0.42, 0.58, 10, 2, SNOW, MeshKit.KIND_SNOW)
	cyl(k, bt + Vector3(0.0, 4.9, 0.0), Vector3.UP, 0.09, 1.3, 6, BRASS, MeshKit.KIND_PLAIN, true, BRASS, 0.04)
	dome(k, bt + Vector3(0.0, 5.45, 0.0), 0.16, 0.16, 8, 2, BRASS)
	k.box(bt + Vector3(0.0, 6.6, 0.0), Vector3(0.05, 0.42, 0.05), BRASS)
	k.box(bt + Vector3(0.0, 6.77, 0.0), Vector3(0.26, 0.05, 0.05), BRASS)
	# Portail cintré, imposte éclairée, marches, auvent enneigé.
	var fz: float = tz + 1.97
	k.wall_rect(Vector3(-1.0, 0.0, fz), Vector3(1, 0, 0), Vector3(0, 0, 1), 0.0, 0.4, 2.0, 3.3, 0.02, STONE)
	k.wall_rect(Vector3(-0.8, 0.0, fz), Vector3(1, 0, 0), Vector3(0, 0, 1), 0.0, 0.4, 1.6, 2.8, 0.05, WOOD_DARK)
	cyl(k, Vector3(0.0, 3.3, fz + 0.02), Vector3(0, 0, 1), 1.0, 0.03, 14, STONE, MeshKit.KIND_PLAIN, true)
	cyl(k, Vector3(0.0, 3.0, fz + 0.06), Vector3(0, 0, 1), 0.7, 0.03, 14, GLASS, MeshKit.KIND_GLOW, true)
	k.wall_rect(Vector3(-0.8, 0.0, fz), Vector3(1, 0, 0), Vector3(0, 0, 1), 0.78, 0.4, 0.82, 2.8, 0.07, IRON)
	for i3: int in 3:
		rbox(k, Vector3(0.0, 0.15 + 0.2 * float(i3), fz + 1.3 - 0.35 * float(i3)), Vector3(1.8 - 0.2 * float(i3), 0.11, 0.35), 0.12, STONE)
	k.box(Vector3(0.0, 4.6, fz + 0.5), Vector3(1.5, 0.1, 0.55), ROOF)
	k.box(Vector3(0.0, 4.78, fz + 0.5), Vector3(1.55, 0.1, 0.6), SNOW, MeshKit.KIND_SNOW)
	# Parvis : murets de pierre coiffés de neige, réverbères, sapins décorés, banc.
	for sx4: float in [-1.0, 1.0]:
		k.box(Vector3(sx4 * 7.2, 0.45, 1.0), Vector3(0.3, 0.55, 8.5), STONE_DARK)
		k.box(Vector3(sx4 * 7.2, 1.05, 1.0), Vector3(0.36, 0.1, 8.6), SNOW, MeshKit.KIND_SNOW)
		lamp(k, Vector3(sx4 * 3.2, 0.1, fz + 2.6))
		fir(k, Vector3(sx4 * 5.6, 0.1, fz + 1.2), 3.2)
	bench(k, Vector3(-4.6, 0.1, -4.0), PI * 0.5)
	bench(k, Vector3(4.6, 0.1, -4.0), -PI * 0.5)
	k.xform = Transform3D()
