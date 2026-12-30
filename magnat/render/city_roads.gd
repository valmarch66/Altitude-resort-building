class_name CityRoads
extends RefCounted
## Routes du « Hameau » : rues et avenues tronçon par tronçon, trottoirs en pierre claire, bordures, carrefours
## arrondis (disque au nœud, congés dans les angles rentrants, bordure qui suit l'arrondi) et
## lampadaires des deux côtés sur les avenues. Un seul maillage pour tout le réseau.

const STREET_PAVED: float = 3.4
const STREET_SIDE: float = 5.2
const AVENUE_PAVED: float = 5.0
const AVENUE_SIDE: float = 7.0
const FILLET: float = 2.6
## Rond-point : rayon suivi par les véhicules, chaussée, trottoir, îlot.
const RING: float = 5.5
const RING_PAVED: float = 7.7
const RING_SIDE: float = 9.2
const RING_ISLE: float = 3.0
const ASPHALT: Color = Color(0.47, 0.47, 0.49)
const ASPHALT_AV: Color = Color(0.42, 0.42, 0.45)
const SIDEWALK: Color = Color(0.80, 0.77, 0.72)
const CURB: Color = Color(0.92, 0.91, 0.89)
const BERM: Color = Color(0.95, 0.955, 0.965)
const L_SIDE: float = 0.40
const L_PAVED: float = 0.48
const L_CURB: float = 0.53
## Genres lus par street.gdshader : tronçon selon x ou z, carrefour (chaussée, trottoir).
const RUN_X: float = 4.0
const RUN_Z: float = 4.5
const CROSS: float = 4.25
const CROSS_SIDE: float = 4.75
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]


## Tronçon qui part du nœud n dans la direction d (ou -1).
static func edge_dir(c: City, n: Vector2i, d: Vector2i) -> int:
	var k: int = -1
	if d.x == 1:
		k = City.edge_key(n.x, n.y, 0)
	elif d.x == -1:
		k = City.edge_key(n.x - 1, n.y, 0)
	elif d.y == 1:
		k = City.edge_key(n.x, n.y, 1)
	else:
		k = City.edge_key(n.x, n.y - 1, 1)
	return k if k >= 0 and c.roads.has(k) else -1


static func _hw(c: City, k: int) -> Vector2:
	return Vector2(AVENUE_PAVED, AVENUE_SIDE) if c.is_avenue(k) else Vector2(STREET_PAVED, STREET_SIDE)


## Demi-largeurs maximales au nœud (chaussée, trottoir).
static func node_hw(c: City, n: Vector2i) -> Vector2:
	var w: Vector2 = Vector2.ZERO
	for d: Vector2i in DIRS:
		var k: int = edge_dir(c, n, d)
		if k >= 0:
			w = w.max(_hw(c, k))
	return w


## Vrai si le nœud n'est qu'un point de passage d'une rue droite de largeur constante.
static func _straight(c: City, n: Vector2i) -> bool:
	var ks: Array[int] = []
	for d: Vector2i in DIRS:
		ks.append(edge_dir(c, n, d))
	for i: int in 2:
		if ks[i] >= 0 and ks[i + 2] >= 0 and ks[(i + 1) % 4] < 0 and ks[(i + 3) % 4] < 0:
			return c.is_avenue(ks[i]) == c.is_avenue(ks[i + 2])
	return false


## Vrai carrefour (trois branches au moins, sans rond-point) : passages piétons devant chaque branche.
static func crossing(c: City, n: Vector2i) -> bool:
	if c.is_round(n):
		return false
	var m: int = 0
	for d: Vector2i in DIRS:
		m += 1 if edge_dir(c, n, d) >= 0 else 0
	return m >= 3


static func _p(q: Vector2, lift: float) -> Vector3:
	return Vector3(q.x, Terrain.height(q.x, q.y) + lift, q.y)


static func _quad(k: MeshKit, v: Array[Vector3], u: Array[float], kind: float, up: Vector3 = Vector3.UP, col: Color = Color.WHITE) -> void:
	k.tri(v[0], v[1], v[2], col, kind, up, u[0], u[1], u[2])
	k.tri(v[0], v[2], v[3], col, kind, up, u[0], u[2], u[3])


## `zebra` : 1 = passage piéton au bout a, 2 = au bout b (lu dans le rouge du sommet).
## Bande qui suit le relief entre a et b, de o0 à o1 sur la normale ; u0 et u1 : distances à l'axe lues par la matière.
static func _strip(k: MeshKit, a: Vector2, b: Vector2, o0: float, o1: float, lift: float, u0: float, u1: float, zebra: int = 0) -> void:
	var d: Vector2 = (b - a).normalized()
	var nrm: Vector2 = Vector2(-d.y, d.x)
	var kind: float = RUN_X if absf(d.x) > 0.5 else RUN_Z
	var n: int = maxi(1, int(a.distance_to(b) / 6.0))
	for i: int in n:
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		_quad(k, [_p(p0 + nrm * o0, lift), _p(p1 + nrm * o0, lift), _p(p1 + nrm * o1, lift), _p(p0 + nrm * o1, lift)], [u0, u0, u1, u1], kind, Vector3.UP,
			Color(0.0, 1.0, 1.0) if (zebra & 1 and i < 2) or (zebra & 2 and i >= n - 2) else Color.WHITE)


## Bourrelet de neige déblayée le long du trottoir (côté side), de s0 à s1 sur le tronçon a → b.
static func _berm(k: MeshKit, a: Vector2, b: Vector2, s0: float, s1: float, off: float, side: float) -> void:
	var d: Vector2 = (b - a).normalized()
	var nrm: Vector2 = Vector2(-d.y, d.x) * side
	var kind: float = RUN_X if absf(d.x) > 0.5 else RUN_Z
	# Profil : (décalage depuis le bord du trottoir, hauteur au-dessus du relief).
	var prof: Array[Vector2] = [Vector2(-0.2, L_SIDE + 0.01), Vector2(0.12, 0.62), Vector2(0.45, 0.84), Vector2(0.85, 0.86), Vector2(1.35, 0.56), Vector2(2.1, -0.08)]
	var n: int = maxi(1, int((s1 - s0) / 1.6))
	var crest: Callable = func(t: float) -> float:
		return 0.72 + 0.16 * sin(t * 0.9 + a.x * 0.13) + 0.14 * sin(t * 2.3 + a.y * 0.31) + 0.08 * sin(t * 4.1)
	for i: int in n:
		var t0: float = lerpf(s0, s1, float(i) / float(n))
		var t1: float = lerpf(s0, s1, float(i + 1) / float(n))
		var w0: float = float(crest.call(t0)) * smoothstep(0.0, 1.6, t0 - s0)
		var w1: float = float(crest.call(t1)) * smoothstep(0.0, 1.6, s1 - t1)
		for j: int in prof.size() - 1:
			var pa: Vector2 = prof[j]
			var pb: Vector2 = prof[j + 1]
			var ua: float = side * (5.85 + pa.x)
			var ub: float = side * (5.85 + pb.x)
			_quad(k, [_p(a + d * t0 + nrm * (off + pa.x), pa.y * (w0 if j > 0 else 1.0)), _p(a + d * t1 + nrm * (off + pa.x), pa.y * (w1 if j > 0 else 1.0)),
				_p(a + d * t1 + nrm * (off + pb.x), pb.y * w1), _p(a + d * t0 + nrm * (off + pb.x), pb.y * w0)], [ua, ua, ub, ub], kind,
				Vector3(nrm.x * (float(j) - 1.5) * 0.4, 1.0, nrm.y * (float(j) - 1.5) * 0.4))


static func _disc(k: MeshKit, c: Vector2, r: float, lift: float, col: Color) -> void:
	var seg: int = 16
	var mid: Vector3 = _p(c, lift)
	for i: int in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		k.tri(mid, _p(c + Vector2(cos(a0), sin(a0)) * r, lift), _p(c + Vector2(cos(a1), sin(a1)) * r, lift), col, CROSS if col == ASPHALT else CROSS_SIDE, Vector3.UP)


## Arc de bordure (bande entre rayon r0 et r1) autour de ctr, de l'angle a0 à a1.
static func _arc_band(k: MeshKit, ctr: Vector2, r0: float, r1: float, a0: float, a1: float, lift: float, col: Color) -> void:
	var seg: int = 6
	for i: int in seg:
		var t0: float = lerpf(a0, a1, float(i) / float(seg))
		var t1: float = lerpf(a0, a1, float(i + 1) / float(seg))
		var u0: Vector2 = Vector2(cos(t0), sin(t0))
		var u1: Vector2 = Vector2(cos(t1), sin(t1))
		k.quad(_p(ctr + u0 * r0, lift), _p(ctr + u1 * r0, lift), _p(ctr + u1 * r1, lift), _p(ctr + u0 * r1, lift), col, CROSS_SIDE, Vector3.UP)


## Congé d'un angle rentrant : remplit l'angle entre deux voies perpendiculaires (d1, d2) par un quart de cercle concave.
static func _fillet(k: MeshKit, corner: Vector2, d1: Vector2, d2: Vector2, r: float, lift: float, col: Color, curb: bool) -> void:
	var ctr: Vector2 = corner + (d1 + d2) * r
	var seg: int = 6
	var apex: Vector3 = _p(corner, lift)
	for i: int in seg:
		var t0: float = PI * 0.5 * float(i) / float(seg)
		var t1: float = PI * 0.5 * float(i + 1) / float(seg)
		var q0: Vector2 = ctr + (-d2 * cos(t0) - d1 * sin(t0)) * r
		var q1: Vector2 = ctr + (-d2 * cos(t1) - d1 * sin(t1)) * r
		k.tri(apex, _p(q0, lift), _p(q1, lift), col, CROSS if col == ASPHALT else CROSS_SIDE, Vector3.UP)
		if curb:
			var i0: Vector2 = q0 + (ctr - q0).normalized() * 0.32
			var i1: Vector2 = q1 + (ctr - q1).normalized() * 0.32
			k.quad(_p(q0, L_CURB), _p(q1, L_CURB), _p(i1, L_CURB), _p(i0, L_CURB), CURB, CROSS_SIDE, Vector3.UP)


## Anneau plat entre deux rayons ; `kind` : genre lu par la matière de rue, `u` : distance à l'axe (0 : lue au sol).
static func _annulus(k: MeshKit, c: Vector2, r0: float, r1: float, l0: float, l1: float, kind: float, u: float = 0.0) -> void:
	var seg: int = 40
	for i: int in seg:
		var a0: Vector2 = Vector2.from_angle(TAU * float(i) / float(seg))
		var a1: Vector2 = Vector2.from_angle(TAU * float(i + 1) / float(seg))
		_quad(k, [_p(c + a0 * r0, l0), _p(c + a1 * r0, l0), _p(c + a1 * r1, l1), _p(c + a0 * r1, l1)], [u, u, u, u], kind, Vector3((a0 + a1).x * (l0 - l1), r1 - r0, (a0 + a1).y * (l0 - l1)))


## Rond-point : trottoir, chaussée, bordures coupées devant chaque branche, îlot bombé enneigé.
static func _ring(k: MeshKit, c: City, n: Vector2i) -> void:
	var np: Vector2 = City.node_pos(n.x, n.y)
	_annulus(k, np, RING_PAVED - 0.1, RING_SIDE, L_SIDE, L_SIDE, CROSS_SIDE)
	_annulus(k, np, 0.0, RING_PAVED, L_PAVED + 0.02, L_PAVED + 0.02, CROSS)
	_annulus(k, np, RING_ISLE, RING_ISLE + 0.35, 0.68, 0.68, CROSS_SIDE)
	_annulus(k, np, RING_ISLE + 0.35, RING_ISLE + 0.42, 0.68, 0.46, CROSS_SIDE)
	for q: Array in [[RING_ISLE, 0.66, 2.1, 1.02], [2.1, 1.02, 1.1, 1.24], [1.1, 1.24, 0.0, 1.30]]:
		_annulus(k, np, float(q[2]), float(q[0]), float(q[3]), float(q[1]), RUN_X, 8.4)
	for qi: int in 4:
		var hole0: float = 0.0
		var hole1: float = 0.0
		var k0: int = edge_dir(c, n, DIRS[qi])
		var k1: int = edge_dir(c, n, DIRS[(qi + 1) % 4])
		if k0 >= 0:
			hole0 = asin(_hw(c, k0).x / RING_PAVED)
		if k1 >= 0:
			hole1 = asin(_hw(c, k1).x / RING_PAVED)
		var a: float = PI * 0.5 * float(qi)
		_arc_band(k, np, RING_PAVED - 0.16, RING_PAVED + 0.16, a + hole0, a + PI * 0.5 - hole1, L_CURB, CURB)


## Vrai si la parcelle de ce côté du tronçon est bâtie : son muret remplace le bourrelet de neige.
static func _built(c: City, e: int, side: float) -> bool:
	var n: Vector2i = City.edge_ends(e)[0]
	# Normale (-d.y, d.x) : vers +z pour un tronçon en x, vers -x pour un tronçon en z.
	var q: Vector2i = Vector2i(n.x, n.y if side > 0.0 else n.y - 1) if e % 2 == 0 else Vector2i(n.x - 1 if side > 0.0 else n.x, n.y)
	return q.x >= 0 and q.y >= 0 and q.x < City.NX and q.y < City.NZ and not c.is_empty(City.pidx(q.x, q.y))


static func built_key(c: City) -> int:
	var h: int = 17
	for p: int in City.parcel_count():
		if not c.is_empty(p):
			h = (h * 31 + p) & 0x7FFFFFFFFFFF
	return h


## `lamps` reçoit la position des lampadaires (dessinés à part, avec le modèle du kit).
static func build(k: MeshKit, c: City, lamps: Array[Transform3D] = []) -> void:
	build_runs(k, c, c.roads.keys(), lamps)
	build_nodes(k, c)


## 1. Tronçons : trottoir, chaussée, bordures (raccourcies là où un congé arrondit l'angle), axe des avenues.
static func build_runs(k: MeshKit, c: City, keys: Array, lamps: Array[Transform3D]) -> void:
	for key: Variant in keys:
		var e: int = int(key)
		var ends: Array[Vector2i] = City.edge_ends(e)
		var na: Vector2i = ends[0]
		var nb: Vector2i = ends[1]
		var a: Vector2 = City.node_pos(na.x, na.y)
		var b: Vector2 = City.node_pos(nb.x, nb.y)
		var w: Vector2 = _hw(c, e)
		var zb: int = (1 if crossing(c, na) else 0) | (2 if crossing(c, nb) else 0)
		_strip(k, a, b, -w.x, 0.0, L_PAVED, -3.21, 0.0, zb)
		_strip(k, a, b, 0.0, w.x, L_PAVED, 0.0, 3.21, zb)
		for sw: float in [-1.0, 1.0]:
			_strip(k, a, b, sw * (w.x - 0.1), sw * w.y, L_SIDE, sw * 3.52, sw * 5.77)
		var ra: bool = c.is_round(na)
		var rb: bool = c.is_round(nb)
		var d: Vector2 = (b - a).normalized()
		var nrm: Vector2 = Vector2(-d.y, d.x)
		var len: float = a.distance_to(b)
		for side: float in [-1.0, 1.0]:
			var sd: Vector2i = Vector2i(roundi(nrm.x * side), roundi(nrm.y * side))
			var s0: float = 0.0
			var s1: float = len
			var ka: int = edge_dir(c, na, sd)
			if ka >= 0:
				s0 = _hw(c, ka).x + FILLET
			var kb: int = edge_dir(c, nb, sd)
			if kb >= 0:
				s1 = len - _hw(c, kb).x - FILLET
			if ra:
				s0 = sqrt(RING_PAVED * RING_PAVED - w.x * w.x)
			if rb:
				s1 = len - sqrt(RING_PAVED * RING_PAVED - w.x * w.x)
			if s1 > s0:
				var o: float = side * w.x
				_strip(k, a + d * s0, a + d * s1, o - 0.16, o + 0.16, L_CURB, side * 3.24, side * 3.49)
			# Neige déblayée en bourrelet au bord du trottoir (coupée aux carrefours).
			var b0: float = (_hw(c, ka).y + 1.6) if ka >= 0 else 0.0
			var b1: float = (len - _hw(c, kb).y - 1.6) if kb >= 0 else len
			if ra:
				b0 = RING_SIDE + 0.5
			if rb:
				b1 = len - RING_SIDE - 0.5
			if b1 - b0 > 2.0 and not _built(c, e, side):
				_berm(k, a, b, b0, b1, w.y, side)
		# Lampadaires : un par tronçon (côté alterné), des deux côtés sur les avenues.
		var sides: Array[float] = [1.0 if (na.x + na.y) % 2 == 0 else -1.0]
		if c.is_avenue(e):
			sides = [-1.0, 1.0]
		for sl: float in sides:
			var lp: Vector2 = a.lerp(b, 0.5) + nrm * sl * (w.y - 0.6)
			lamps.append(Transform3D(Basis(Vector3.UP, 0.0).scaled(Vector3.ONE * 1.15), Vector3(lp.x, Terrain.height(lp.x, lp.y) + L_SIDE, lp.y)))


## 2. Nœuds : disques (angles saillants arrondis), congés des angles rentrants, bordures en arc.
static func build_nodes(k: MeshKit, c: City) -> void:
	var seen: Dictionary = {}
	for key2: Variant in c.roads:
		for n: Vector2i in City.edge_ends(int(key2)):
			if seen.has(n):
				continue
			seen[n] = true
			var np: Vector2 = City.node_pos(n.x, n.y)
			if c.is_round(n):
				_ring(k, c, n)
				continue
			if _straight(c, n):
				continue   # la rue continue tout droit : aucun raccord à dessiner au milieu de la chaussée
			var w2: Vector2 = node_hw(c, n)
			_disc(k, np, w2.y, L_SIDE, SIDEWALK)
			_disc(k, np, w2.x, L_PAVED, ASPHALT)
			for qi: int in 4:
				var d1: Vector2i = DIRS[qi]
				var d2: Vector2i = DIRS[(qi + 1) % 4]
				var k1: int = edge_dir(c, n, d1)
				var k2: int = edge_dir(c, n, d2)
				var v1: Vector2 = Vector2(d1)
				var v2: Vector2 = Vector2(d2)
				if k1 >= 0 and k2 >= 0:
					var h1: Vector2 = _hw(c, k1)
					var h2: Vector2 = _hw(c, k2)
					_fillet(k, np + v1 * h2.y + v2 * h1.y, v1, v2, FILLET, L_SIDE, SIDEWALK, false)
					_fillet(k, np + v1 * h2.x + v2 * h1.x, v1, v2, FILLET, L_PAVED, ASPHALT, true)
				elif k1 < 0 and k2 < 0:
					# Angle saillant : la bordure suit le disque de la chaussée.
					var a0: float = atan2(v1.y, v1.x)
					var a1: float = atan2(v2.y, v2.x)
					if a1 < a0:
						a1 += TAU
					_arc_band(k, np, w2.x - 0.16, w2.x + 0.16, a0, a1, L_CURB, CURB)


## Position et orientation de l'abri d'un arrêt : x, z dans un angle libre du carrefour, y = rotation.
static func stop_spot(c: City, n: Vector2i) -> Vector3:
	var np: Vector2 = City.node_pos(n.x, n.y)
	var w: Vector2 = node_hw(c, n)
	for qi: int in 4:
		var d1: Vector2i = DIRS[qi]
		var d2: Vector2i = DIRS[(qi + 1) % 4]
		if edge_dir(c, n, d1) >= 0 and edge_dir(c, n, d2) < 0:
			# Le long de la voie d1, côté d2, dos au trottoir.
			var p: Vector2 = np + Vector2(d1) * 7.5 + Vector2(d2) * (w.y + 0.9)
			return Vector3(p.x, atan2(float(d2.x), float(d2.y)) + PI, p.y)
	for qi2: int in 4:
		var d3: Vector2i = DIRS[qi2]
		if edge_dir(c, n, d3) >= 0:
			var d4: Vector2i = DIRS[(qi2 + 1) % 4]
			var p2: Vector2 = np + Vector2(d3) * 7.5 + Vector2(d4) * (_hw(c, edge_dir(c, n, d3)).y + 0.9)
			return Vector3(p2.x, atan2(float(d4.x), float(d4.y)) + PI, p2.y)
	return Vector3(np.x + 6.0, 0.0, np.y + 6.0)


## Cercle de rayon d'effet (fantôme d'un équipement), en pointillés.
static func radius_ring(k: MeshKit, r: float) -> void:
	if r <= 0.0:
		return
	var seg: int = 64
	for i: int in seg:
		if i % 2 == 1:
			continue
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var u0: Vector3 = Vector3(cos(a0), 0, sin(a0))
		var u1: Vector3 = Vector3(cos(a1), 0, sin(a1))
		k.quad(u0 * (r - 0.6) + Vector3.UP * 1.2, u1 * (r - 0.6) + Vector3.UP * 1.2, u1 * (r + 0.6) + Vector3.UP * 1.2, u0 * (r + 0.6) + Vector3.UP * 1.2, Color(1, 1, 1), MeshKit.KIND_PLAIN, Vector3.UP)
