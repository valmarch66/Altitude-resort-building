class_name CityRoads
extends RefCounted
## Routes du « Hameau » : rues et avenues tronçon par tronçon, trottoirs en pierre claire, bordures, carrefours
## arrondis (disque au nœud, congés dans les angles rentrants, bordure qui suit l'arrondi), axe pointillé et
## lampadaires des deux côtés sur les avenues. Un seul maillage pour tout le réseau.

const STREET_PAVED: float = 3.4
const STREET_SIDE: float = 5.2
const AVENUE_PAVED: float = 5.0
const AVENUE_SIDE: float = 7.0
const FILLET: float = 2.6
const ASPHALT: Color = Color(0.47, 0.47, 0.49)
const ASPHALT_AV: Color = Color(0.42, 0.42, 0.45)
const SIDEWALK: Color = Color(0.80, 0.77, 0.72)
const CURB: Color = Color(0.92, 0.91, 0.89)
const BERM: Color = Color(0.95, 0.955, 0.965)
const L_SIDE: float = 0.40
const L_PAVED: float = 0.48
const L_CURB: float = 0.53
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


static func _p(q: Vector2, lift: float) -> Vector3:
	return Vector3(q.x, Terrain.height(q.x, q.y) + lift, q.y)


## Bande plate qui suit le relief entre a et b, décalée de o0..o1 sur la normale.
static func _strip(k: MeshKit, a: Vector2, b: Vector2, o0: float, o1: float, lift: float, col: Color, kind: float = MeshKit.KIND_PLAIN) -> void:
	var d: Vector2 = (b - a).normalized()
	var nrm: Vector2 = Vector2(-d.y, d.x)
	var n: int = maxi(1, int(a.distance_to(b) / 6.0))
	for i: int in n:
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		k.quad(_p(p0 + nrm * o0, lift), _p(p1 + nrm * o0, lift), _p(p1 + nrm * o1, lift), _p(p0 + nrm * o1, lift), col, kind, Vector3.UP)


## Chaussée d'un tronçon : comme _strip, avec la position en travers (-1..1) dans UV.x pour le shader
## (traces de pneus, neige tassée, neige de rive).
static func _road(k: MeshKit, a: Vector2, b: Vector2, hw: float, lift: float, col: Color) -> void:
	var d: Vector2 = (b - a).normalized()
	var nrm: Vector2 = Vector2(-d.y, d.x)
	var n: int = maxi(1, int(a.distance_to(b) / 6.0))
	for i: int in n:
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		var v0: Vector3 = _p(p0 - nrm * hw, lift)
		var v1: Vector3 = _p(p1 - nrm * hw, lift)
		var v2: Vector3 = _p(p1 + nrm * hw, lift)
		var v3: Vector3 = _p(p0 + nrm * hw, lift)
		k.tri(v0, v1, v2, col, MeshKit.KIND_ROAD, Vector3.UP, -1.0, -1.0, 1.0)
		k.tri(v0, v2, v3, col, MeshKit.KIND_ROAD, Vector3.UP, -1.0, 1.0, 1.0)


## Bourrelet de neige déblayée le long du trottoir (côté side), de s0 à s1 sur le tronçon a → b.
static func _berm(k: MeshKit, a: Vector2, b: Vector2, s0: float, s1: float, off: float, side: float) -> void:
	var d: Vector2 = (b - a).normalized()
	var nrm: Vector2 = Vector2(-d.y, d.x) * side
	# Profil : (décalage depuis le bord du trottoir, hauteur au-dessus du relief).
	var prof: Array[Vector2] = [Vector2(-0.15, L_SIDE + 0.02), Vector2(0.25, 0.62), Vector2(0.75, 0.78), Vector2(1.25, 0.55), Vector2(1.8, -0.05)]
	var n: int = maxi(1, int((s1 - s0) / 3.0))
	for i: int in n:
		var t0: float = lerpf(s0, s1, float(i) / float(n))
		var t1: float = lerpf(s0, s1, float(i + 1) / float(n))
		# Bosselage : la hauteur varie le long du bourrelet (tas laissés par la fraise).
		var w0: float = 0.75 + 0.35 * sin(t0 * 0.9 + a.x * 0.13)
		var w1: float = 0.75 + 0.35 * sin(t1 * 0.9 + a.x * 0.13)
		for j: int in prof.size() - 1:
			var pa: Vector2 = prof[j]
			var pb: Vector2 = prof[j + 1]
			var q0: Vector3 = _p(a + d * t0 + nrm * (off + pa.x), pa.y * (w0 if j > 0 else 1.0))
			var q1: Vector3 = _p(a + d * t1 + nrm * (off + pa.x), pa.y * (w1 if j > 0 else 1.0))
			var q2: Vector3 = _p(a + d * t1 + nrm * (off + pb.x), pb.y * w1)
			var q3: Vector3 = _p(a + d * t0 + nrm * (off + pb.x), pb.y * w0)
			var out: Vector3 = Vector3(nrm.x, 1.2 - float(j) * 0.4, nrm.y)
			k.quad(q0, q1, q2, q3, BERM, MeshKit.KIND_GROUND, out)


static func _disc(k: MeshKit, c: Vector2, r: float, lift: float, col: Color) -> void:
	var seg: int = 16
	var mid: Vector3 = _p(c, lift)
	for i: int in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		k.tri(mid, _p(c + Vector2(cos(a0), sin(a0)) * r, lift), _p(c + Vector2(cos(a1), sin(a1)) * r, lift), col, MeshKit.KIND_ROAD if col == ASPHALT else MeshKit.KIND_PLAIN, Vector3.UP)


## Arc de bordure (bande entre rayon r0 et r1) autour de ctr, de l'angle a0 à a1.
static func _arc_band(k: MeshKit, ctr: Vector2, r0: float, r1: float, a0: float, a1: float, lift: float, col: Color) -> void:
	var seg: int = 6
	for i: int in seg:
		var t0: float = lerpf(a0, a1, float(i) / float(seg))
		var t1: float = lerpf(a0, a1, float(i + 1) / float(seg))
		var u0: Vector2 = Vector2(cos(t0), sin(t0))
		var u1: Vector2 = Vector2(cos(t1), sin(t1))
		k.quad(_p(ctr + u0 * r0, lift), _p(ctr + u1 * r0, lift), _p(ctr + u1 * r1, lift), _p(ctr + u0 * r1, lift), col, MeshKit.KIND_PLAIN, Vector3.UP)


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
		k.tri(apex, _p(q0, lift), _p(q1, lift), col, MeshKit.KIND_ROAD if col == ASPHALT else MeshKit.KIND_PLAIN, Vector3.UP)
		if curb:
			var i0: Vector2 = q0 + (ctr - q0).normalized() * 0.32
			var i1: Vector2 = q1 + (ctr - q1).normalized() * 0.32
			k.quad(_p(q0, L_CURB), _p(q1, L_CURB), _p(i1, L_CURB), _p(i0, L_CURB), CURB, MeshKit.KIND_PLAIN, Vector3.UP)


static func build(k: MeshKit, c: City) -> void:
	# 1. Tronçons : trottoir, chaussée, bordures (raccourcies là où un congé arrondit l'angle), axe des avenues.
	for key: Variant in c.roads:
		var e: int = int(key)
		var ends: Array[Vector2i] = City.edge_ends(e)
		var na: Vector2i = ends[0]
		var nb: Vector2i = ends[1]
		var a: Vector2 = City.node_pos(na.x, na.y)
		var b: Vector2 = City.node_pos(nb.x, nb.y)
		var w: Vector2 = _hw(c, e)
		_strip(k, a, b, -w.y, w.y, L_SIDE, SIDEWALK)
		_road(k, a, b, w.x, L_PAVED, ASPHALT_AV if c.is_avenue(e) else ASPHALT)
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
			if s1 > s0:
				var o: float = side * w.x
				_strip(k, a + d * s0, a + d * s1, o - 0.16, o + 0.16, L_CURB, CURB)
			# Neige déblayée en bourrelet au bord du trottoir (coupée aux carrefours).
			var b0: float = (_hw(c, ka).y + 1.6) if ka >= 0 else 0.0
			var b1: float = (len - _hw(c, kb).y - 1.6) if kb >= 0 else len
			if b1 - b0 > 2.0:
				_berm(k, a, b, b0, b1, w.y, side)
		if c.is_avenue(e):
			var m0: float = node_hw(c, na).x + 1.5
			var m1: float = len - node_hw(c, nb).x - 1.5
			var t: float = m0
			while t + 2.2 < m1:
				_strip(k, a + d * t, a + d * (t + 2.2), -0.12, 0.12, L_CURB, Color(0.95, 0.94, 0.90))
				t += 4.0
		# Lampadaires : un par tronçon (côté alterné), des deux côtés sur les avenues.
		var sides: Array[float] = [1.0 if (na.x + na.y) % 2 == 0 else -1.0]
		if c.is_avenue(e):
			sides = [-1.0, 1.0]
		for sl: float in sides:
			var lp: Vector2 = a.lerp(b, 0.5) + nrm * sl * (w.y - 0.6)
			CivicMesh.lamp(k, Vector3(lp.x, Terrain.height(lp.x, lp.y) + L_SIDE, lp.y))
	# 2. Nœuds : disques (angles saillants arrondis), congés des angles rentrants, bordures en arc.
	var seen: Dictionary = {}
	for key2: Variant in c.roads:
		for n: Vector2i in City.edge_ends(int(key2)):
			if seen.has(n):
				continue
			seen[n] = true
			var np: Vector2 = City.node_pos(n.x, n.y)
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
