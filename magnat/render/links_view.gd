class_name LinksView
extends Node3D
## Liaisons du groupe vues depuis le village affiché : viaduc de pierre et train régional, téléphérique au-dessus du versant
## ouest, arrêt d'autocar au bout de la grand-rue. Lecture seule de la région ; un chantier se voit avancer.

const ARCH: float = 12.0            ## travée du viaduc : une rue ou la voie locale passe toujours sous une arche
const PIER: float = 1.25
const DECK: float = 15.0            ## hauteur au-dessus du fond de vallée
const HALF: float = 3.1
const X_END: float = 460.0
const STONE: Color = Color(0.50, 0.465, 0.415)
const STEEL: Color = Color(0.25, 0.27, 0.30)
const SNOW: Color = Color(0.955, 0.95, 0.94)
const CARS: int = 5
const CAR_LEN: float = 14.3
const SPEED: float = 19.0
const CABLE_SPEED: float = 9.0

var trains: int = 0
var lines: Array[Dictionary] = []   ## téléphériques ouverts : points du câble, cabines
var bus_stop: Vector2i = Vector2i(-1, -1)
var coaches: int = 0
var _corr: Array[Array] = []        ## couloirs sans arbres : a, b, demi-largeur
var _stone: MeshInstance3D
var _heads: MultiMeshInstance3D
var _wagons: MultiMeshInstance3D
var _cabins: Array[MeshInstance3D] = []
var _mat: Material
var _deck: float = 0.0
var _t: float = 25.0
var _z: float = 545.0


func setup(kit: Material, plain: Material) -> void:
	_mat = plain
	_stone = MeshInstance3D.new()
	_stone.material_override = plain
	add_child(_stone)
	_heads = SkiView.kit_mm("train_tete", kit, 2)
	_wagons = SkiView.kit_mm("train_voiture", kit, CARS - 2)
	for mi: MultiMeshInstance3D in [_heads, _wagons]:
		for i: int in mi.multimesh.instance_count:
			mi.multimesh.set_instance_custom_data(i, Color(float(KitLook.PAINT_ROW), 0.0, 0.37 * float(i), 0.0))
		add_child(mi)


## Empreinte de ce qui se dessine : on ne reconstruit que si une liaison change ou si un chantier a bien avancé.
static func state_key(g: Game) -> String:
	var s: String = "%d|" % g.place
	if g.region == null or g.city == null:
		return s
	for l: Dictionary in g.region.links:
		if int(l["a"]) == g.place or int(l["b"]) == g.place:
			s += "%s%d%d:%d|" % [l["kind"], int(l["a"]), int(l["b"]), ceili(float(l["left"]) / 15.0)]
	return s


## Profondeur du viaduc : au-delà du lac, ou devant le village quand le lac est au milieu.
static func viaduct_z(place: int) -> float:
	return 430.0 if place == 2 else 545.0


## Où regarder pour voir une liaison : point visé, recul, angle.
static func view_of(place: int, kind: String) -> Array:
	match kind:
		"train":
			return [Vector3(0.0, 0.0, viaduct_z(place) - (34.0 if place != 2 else 14.0)), 120.0 if place != 2 else 84.0, 155.0]
		"cable":
			return [Vector3(-345.0, 0.0, 205.0), 150.0, 62.0]
	return [Vector3(0.0, 0.0, 330.0), 150.0, -28.0]


func rebuild(g: Game) -> void:
	_corr.clear()
	lines.clear()
	trains = 0
	coaches = 0
	bus_stop = Vector2i(-1, -1)
	for c: MeshInstance3D in _cabins:
		c.queue_free()
	_cabins.clear()
	_z = viaduct_z(g.place)
	var k: MeshKit = MeshKit.new()
	var rail_built: float = -1.0
	var nth: int = 0
	if g.region != null and g.city != null:
		for l: Dictionary in g.region.links:
			if int(l["a"]) != g.place and int(l["b"]) != g.place:
				continue
			var done: float = 1.0 - float(l["left"]) / maxf(1.0, float(l["days"]))
			match String(l["kind"]):
				"train":
					rail_built = maxf(rail_built, done)
					trains += 1 if int(l["left"]) <= 0 else 0
				"cable":
					_cable(k, 200.0 + 78.0 * float(nth), done)
					nth += 1
				"bus":
					if bus_stop.x < 0:
						bus_stop = _road_end(g.city)
						if bus_stop.x >= 0:
							_bus_shelter(k, g.city, bus_stop)
					coaches += 1 if int(l["left"]) <= 0 else 0
	if rail_built >= 0.0:
		_viaduct(k, rail_built)
	_stone.mesh = k.commit() if rail_built >= 0.0 or nth > 0 or bus_stop.x >= 0 else null
	visible = _stone.mesh != null
	_heads.visible = false
	_wagons.visible = false


func blocks_tree(p: Vector2) -> bool:
	for c: Array in _corr:
		if Geometry2D.get_closest_point_to_segment(p, c[0] as Vector2, c[1] as Vector2).distance_to(p) < float(c[2]):
			return true
	return false


# --- Viaduc -------------------------------------------------------------------------------------------------------------

func _viaduct(k: MeshKit, done: float) -> void:
	_corr.append([Vector2(-X_END, _z), Vector2(X_END, _z), 10.0])
	_corr.append([Vector2(-60.0, _z - 38.0), Vector2(60.0, _z - 38.0), 32.0])   # vue dégagée depuis le village
	var low: float = -INF
	for i: int in range(-20, 13):
		low = maxf(low, Terrain.height(float(i) * 12.0, _z))
	_deck = low + DECK
	# Longueur utile : de l'entrée d'un tunnel à l'autre.
	var x0: float = -X_END
	var x1: float = X_END
	for i: int in range(0, int(X_END / 2.0)):
		var a: float = float(i) * 2.0
		if x1 == X_END and Terrain.height(a, _z) > _deck + 5.0:
			x1 = a
		if x0 == -X_END and Terrain.height(-a, _z) > _deck + 5.0:
			x0 = -a
	var n0: int = floori(x0 / ARCH)
	var n1: int = ceili(x1 / ARCH)
	var upto: int = n1 if done >= 1.0 else n0 + int(float(n1 - n0) * clampf(done * 1.1, 0.06, 1.0))
	var r: float = ARCH * 0.5 - PIER
	var spring: float = _deck - 1.7 - r
	for n: int in range(n0, n1 + 1):
		var cx: float = float(n) * ARCH
		var px: float = cx + ARCH * 0.5
		# Pile : assises de pierre légèrement évasées vers le pied.
		var g0: float = minf(Terrain.height(px, _z - HALF), Terrain.height(px, _z + HALF)) - 1.0
		var top: float = spring if n <= upto else g0 + 1.0 + (spring - g0) * clampf(1.0 - float(n - upto) * 0.22, 0.0, 1.0)
		var y: float = g0
		var c: int = 0
		while y < top - 0.05 and top > g0 + 1.2:
			var y1: float = minf(y + 1.7, top)
			var flare: float = (spring - y) * 0.028
			k.box(Vector3(px, (y + y1) * 0.5, _z), Vector3(PIER + flare, (y1 - y) * 0.5, HALF + flare), MeshKit.jitter(STONE, n * 31 + c, 0.13))
			y = y1
			c += 1
		if n > upto:
			continue
		if top > g0 + 1.2:
			k.box(Vector3(px, spring + 0.05, _z), Vector3(PIER + 0.22, 0.20, HALF + 0.22), STONE * 1.12)
		# Arche : intrados et tympans.
		var seg: int = 8
		for q: int in seg:
			var a0: float = PI * float(q) / float(seg)
			var a1: float = PI * float(q + 1) / float(seg)
			var u0: Vector2 = Vector2(cx - cos(a0) * r, spring + sin(a0) * r)
			var u1: Vector2 = Vector2(cx - cos(a1) * r, spring + sin(a1) * r)
			k.quad(Vector3(u0.x, u0.y, _z - HALF), Vector3(u1.x, u1.y, _z - HALF), Vector3(u1.x, u1.y, _z + HALF), Vector3(u0.x, u0.y, _z + HALF), STONE * 0.62, MeshKit.KIND_PLAIN, Vector3(cx - (u0.x + u1.x) * 0.5, -1.0, 0.0))
			for s: float in [-1.0, 1.0]:
				var zz: float = _z + HALF * s
				var ring: float = 0.75
				var v0: Vector2 = u0 + Vector2(-cos(a0), sin(a0)) * ring
				var v1: Vector2 = u1 + Vector2(-cos(a1), sin(a1)) * ring
				# Claveaux clairs autour de l'arche, puis le remplissage jusqu'au tablier.
				k.quad(Vector3(u0.x, u0.y, zz + s * 0.06), Vector3(u1.x, u1.y, zz + s * 0.06), Vector3(v1.x, v1.y, zz + s * 0.06), Vector3(v0.x, v0.y, zz + s * 0.06), MeshKit.jitter(STONE * 1.22, q + n * 9, 0.16), MeshKit.KIND_PLAIN, Vector3(0, 0, s))
				k.quad(Vector3(u0.x, u0.y, zz), Vector3(u1.x, u1.y, zz), Vector3(u1.x, _deck - 0.5, zz), Vector3(u0.x, _deck - 0.5, zz), MeshKit.jitter(STONE, q + n * 13, 0.09), MeshKit.KIND_PLAIN, Vector3(0, 0, s))
		for s: float in [-1.0, 1.0]:
			k.quad(Vector3(px - PIER, spring, _z + HALF * s), Vector3(px + PIER, spring, _z + HALF * s), Vector3(px + PIER, _deck - 0.5, _z + HALF * s), Vector3(px - PIER, _deck - 0.5, _z + HALF * s), MeshKit.jitter(STONE, n * 17, 0.09), MeshKit.KIND_PLAIN, Vector3(0, 0, s))
			# Corniche, parapet et son bourrelet de neige.
			k.box(Vector3(cx + ARCH * 0.5, _deck - 0.30, _z + s * (HALF + 0.12)), Vector3(ARCH * 0.5, 0.20, 0.36), STONE * 1.25)
			k.box(Vector3(cx + ARCH * 0.5, _deck + 0.35, _z + s * (HALF + 0.05)), Vector3(ARCH * 0.5, 0.45, 0.18), STONE * 1.08)
			k.box(Vector3(cx + ARCH * 0.5, _deck + 0.85, _z + s * (HALF + 0.05)), Vector3(ARCH * 0.5, 0.06, 0.20), SNOW, MeshKit.KIND_SNOW)
			k.box(Vector3(cx + ARCH * 0.5, _deck + 0.34, _z + s * 0.72), Vector3(ARCH * 0.5, 0.07, 0.05), Color(0.55, 0.54, 0.53))
		k.box(Vector3(cx + ARCH * 0.5, _deck + 0.02, _z), Vector3(ARCH * 0.5, 0.12, HALF - 0.1), Color(0.40, 0.38, 0.36))
		for t: int in 8:
			k.box(Vector3(cx + 0.75 + float(t) * 1.5, _deck + 0.17, _z), Vector3(0.14, 0.06, 1.25), Color(0.27, 0.21, 0.17))
		# Caténaire, une travée sur trois.
		if posmod(n, 3) == 0:
			k.box(Vector3(px, _deck + 3.4, _z - HALF + 0.2), Vector3(0.11, 3.4, 0.11), STEEL)
			k.box(Vector3(px, _deck + 6.4, _z - HALF * 0.5), Vector3(0.05, 0.05, HALF * 0.55), STEEL)
			if n + 3 <= upto:
				VillageLife._beam(k, Vector3(px, _deck + 5.6, _z), Vector3(px + ARCH * 3.0, _deck + 5.6, _z), 0.03, STEEL * 0.6)
				VillageLife._beam(k, Vector3(px, _deck + 6.4, _z), Vector3(px + ARCH * 1.5, _deck + 5.85, _z), 0.03, STEEL * 0.6)
				VillageLife._beam(k, Vector3(px + ARCH * 1.5, _deck + 5.85, _z), Vector3(px + ARCH * 3.0, _deck + 6.4, _z), 0.03, STEEL * 0.6)
	if done >= 1.0:
		_portal(k, x0, 1.0)
		_portal(k, x1, -1.0)
		_halt(k)


## Tête de tunnel : mur de pierre percé d'une voûte sombre, tournée vers la vallée (`s` = sens de la sortie).
func _portal(k: MeshKit, at: float, s: float) -> void:
	# Reculée jusqu'au point où le versant atteint le tablier.
	var x: float = at
	for q: int in 40:
		if Terrain.height(x, _z) < _deck + 1.5:
			break
		x += s
	var o: Vector3 = Vector3(x, _deck, _z)
	for side: float in [-1.0, 1.0]:
		k.box(o + Vector3(-s * 1.5, 2.2, side * 4.6), Vector3(2.0, 6.4, 1.7), STONE * 0.96)
	k.box(o + Vector3(-s * 1.5, 8.0, 0.0), Vector3(2.0, 1.3, 6.3), STONE)
	k.box(o + Vector3(-s * 1.5, 9.5, 0.0), Vector3(2.3, 0.25, 6.7), STONE * 1.2)
	k.box(o + Vector3(-s * 1.5, 9.85, 0.0), Vector3(2.3, 0.14, 6.7), SNOW, MeshKit.KIND_SNOW)
	k.box(o + Vector3(-s * 2.4, 3.4, 0.0), Vector3(0.1, 3.4, 3.0), Color(0.03, 0.03, 0.035))
	for side: float in [-1.0, 1.0]:
		k.quad(o + Vector3(s * 0.52, 5.0, side * 2.95), o + Vector3(s * 0.52, 6.8, side * 2.95), o + Vector3(s * 0.52, 6.8, side * 1.2), o + Vector3(s * 0.52, 6.6, side * 1.2), STONE, MeshKit.KIND_PLAIN, Vector3(s, 0, 0))


## Halte en encorbellement au-dessus de la vallée : quai, abri de bois, tour d'escalier.
func _halt(k: MeshKit) -> void:
	var x: float = 108.0
	var z: float = _z - HALF - 1.6
	k.box(Vector3(x, _deck + 0.35, z), Vector3(24.0, 0.45, 1.5), Color(0.62, 0.59, 0.55))
	k.box(Vector3(x, _deck + 0.83, z + 1.3), Vector3(24.0, 0.03, 0.10), Color(0.93, 0.78, 0.22))
	for i: int in 7:
		var px: float = x - 24.0 + 8.0 * float(i)
		var g: float = Terrain.height(px, z) - 0.5
		k.box(Vector3(px, (g + _deck) * 0.5, z - 0.6), Vector3(0.35, (_deck - g) * 0.5, 0.35), STONE * 0.9)
		k.box(Vector3(px, _deck + 1.45, z - 1.45), Vector3(0.05, 0.6, 0.05), STEEL)
	k.box(Vector3(x, _deck + 2.0, z - 1.45), Vector3(24.0, 0.05, 0.05), STEEL)
	for i: int in 4:
		k.box(Vector3(x - 7.5 + 5.0 * float(i), _deck + 2.2, z - 1.0), Vector3(0.12, 1.4, 0.12), Color(0.45, 0.29, 0.18))
	k.box(Vector3(x, _deck + 3.7, z), Vector3(9.0, 0.10, 1.6), Color(0.42, 0.27, 0.17))
	k.box(Vector3(x, _deck + 3.92, z), Vector3(9.1, 0.14, 1.65), SNOW, MeshKit.KIND_SNOW)
	var t: Vector3 = Vector3(x + 21.0, 0.0, z - 4.0)
	var gt: float = Terrain.height(t.x, t.z) - 0.5
	k.box(Vector3(t.x, (gt + _deck + 3.8) * 0.5, t.z), Vector3(2.4, (_deck + 3.8 - gt) * 0.5, 2.4), STONE * 1.05)
	for f: int in 4:
		k.box(Vector3(t.x, lerpf(gt, _deck, 0.2 + 0.24 * float(f)) + 1.0, t.z - 2.41), Vector3(0.6, 0.9, 0.03), Color(1.0, 0.80, 0.50), MeshKit.KIND_GLOW)
	k.box(Vector3(t.x, _deck + 4.0, t.z), Vector3(2.8, 0.16, 2.8), Color(0.42, 0.27, 0.17))
	k.box(Vector3(t.x, _deck + 4.3, t.z), Vector3(2.85, 0.16, 2.85), SNOW, MeshKit.KIND_SNOW)


# --- Téléphérique -------------------------------------------------------------------------------------------------------

func _cable(k: MeshKit, z: float, done: float) -> void:
	var a: Vector2 = Vector2(-332.0, z)
	var b: Vector2 = Vector2(-860.0, z)
	# La gare haute se pose sur le point le plus élevé du versant proche.
	for q: int in 8:
		var x: float = -760.0 - 20.0 * float(q)
		if Terrain.height(x, z) > Terrain.height(b.x, z):
			b.x = x
	_corr.append([a, b, 11.0])
	_corr.append([a, a + Vector2(18.0, 0.0), 20.0])
	var pa: Vector3 = Vector3(a.x - 9.0, Terrain.height(a.x, z) + 9.0, z)
	var pb: Vector3 = Vector3(b.x + 9.0, Terrain.height(b.x, z) + 9.0, z)
	var sup: PackedVector3Array = PackedVector3Array([pa])
	for f: float in [0.27, 0.62]:
		var x: float = lerpf(pa.x, pb.x, f)
		var line: float = lerpf(pa.y, pb.y, f)
		sup.append(Vector3(x, maxf(Terrain.height(x, z) + 30.0, line + 6.0), z))
	sup.append(pb)
	# Le câble passe partout à 14 m du sol au moins.
	for _it: int in 4:
		for s: int in sup.size() - 1:
			var need: float = 0.0
			for t8: int in range(1, 12):
				var t: float = float(t8) / 12.0
				var p: Vector3 = sup[s].lerp(sup[s + 1], t)
				need = maxf(need, Terrain.height(p.x, z) + (14.0 if t8 > 1 and t8 < 11 else 8.0) - p.y + 24.0 * t * (1.0 - t))
			if need > 0.0:
				if s > 0:
					sup[s] += Vector3.UP * need * 0.6
				if s + 1 < sup.size() - 1:
					sup[s + 1] += Vector3.UP * need * 0.6
	_station(k, Vector3(a.x, Terrain.height(a.x, z), z), -1.0, done)
	_station(k, Vector3(b.x, Terrain.height(b.x, z), z), 1.0, done)
	for i: int in range(1, sup.size() - 1):
		_pylon(k, sup[i], clampf(done * 1.6 - 0.3 * float(i), 0.0, 1.0))
	if done < 1.0:
		return
	var pts: PackedVector3Array = PackedVector3Array()
	for s: int in sup.size() - 1:
		for q: int in 12:
			var t: float = float(q) / 12.0
			pts.append(sup[s].lerp(sup[s + 1], t) - Vector3.UP * 24.0 * t * (1.0 - t))
	pts.append(pb)
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	for i: int in range(1, pts.size()):
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	for g: float in [-4.4, 4.4]:
		for i: int in pts.size() - 1:
			for w: float in [-0.35, 0.35]:
				VillageLife._beam(k, pts[i] + Vector3(0, 0, g + w), pts[i + 1] + Vector3(0, 0, g + w), 0.07, STEEL * 0.5)
	var hues: Array[Color] = [Color(0.72, 0.10, 0.10), Color(0.10, 0.26, 0.42)]
	var hue: Color = hues[lines.size() % 2]
	for g: float in [-4.4, 4.4]:
		var m: MeshInstance3D = MeshInstance3D.new()
		m.mesh = _cabin(hue)
		m.material_override = _mat
		add_child(m)
		_cabins.append(m)
	lines.append({"pts": pts, "cum": cum, "phase": 17.0 * float(lines.size())})


## Gare : socle de pierre, halle de bois ouverte vers le câble, toit débordant enneigé. `s` = sens du départ du câble.
func _station(k: MeshKit, o: Vector3, s: float, done: float) -> void:
	var low: float = INF
	for dx: float in [-11.0, 11.0]:
		for dz: float in [-9.0, 9.0]:
			low = minf(low, Terrain.height(o.x + dx, o.z + dz))
	var floor_y: float = o.y + 3.4
	k.box(Vector3(o.x, (low - 1.0 + floor_y) * 0.5, o.z), Vector3(11.0, (floor_y - low + 1.0) * 0.5, 9.0), STONE)
	if done < 0.35:
		for dx: float in [-10.0, 0.0, 10.0]:
			for dz: float in [-8.0, 8.0]:
				k.box(Vector3(o.x + dx, floor_y + 3.0, o.z + dz), Vector3(0.15, 3.0, 0.15), Color(0.85, 0.62, 0.18))
		return
	var wood: Color = Color(0.40, 0.25, 0.15)
	k.box(Vector3(o.x - s * 1.5, floor_y + 4.2, o.z - 8.6), Vector3(9.4, 4.2, 0.25), wood)
	k.box(Vector3(o.x - s * 1.5, floor_y + 4.2, o.z + 8.6), Vector3(9.4, 4.2, 0.25), wood)
	k.box(Vector3(o.x - s * 10.7, floor_y + 4.2, o.z), Vector3(0.25, 4.2, 8.8), wood * 0.9)
	for i: int in 5:
		for side: float in [-1.0, 1.0]:
			k.box(Vector3(o.x - 7.0 - s * 1.5 + 3.5 * float(i), floor_y + 4.4, o.z + side * 8.87), Vector3(1.3, 2.3, 0.04), Color(0.95, 0.78, 0.52), MeshKit.KIND_GLOW)
			k.box(Vector3(o.x - 8.75 - s * 1.5 + 3.5 * float(i), floor_y + 4.2, o.z + side * 8.95), Vector3(0.16, 4.2, 0.16), wood * 1.35)
	for i: int in 3:
		k.box(Vector3(o.x - s * 10.97, floor_y + 4.4, o.z - 5.4 + 5.4 * float(i)), Vector3(0.04, 2.3, 1.9), Color(0.95, 0.78, 0.52), MeshKit.KIND_GLOW)
	for side: float in [-1.0, 1.0]:
		k.box(Vector3(o.x + s * 10.2, floor_y + 4.2, o.z + side * 8.4), Vector3(0.45, 4.2, 0.45), STONE * 1.1)
		k.box(Vector3(o.x + s * 5.0, floor_y + 7.6, o.z + side * 4.4), Vector3(5.5, 0.35, 0.7), STEEL)
	k.box(Vector3(o.x, floor_y + 0.05, o.z), Vector3(10.8, 0.08, 8.8), Color(0.55, 0.52, 0.48))
	# Toit en une pente, relevé vers le câble.
	var y0: float = floor_y + 8.3
	for q: Array in [[0.0, wood * 0.8, MeshKit.KIND_PLAIN], [0.42, SNOW, MeshKit.KIND_SNOW]]:
		var dy: float = float(q[0])
		var c: Array[Vector3] = []
		for e: Vector2 in [Vector2(-13.0, -10.6), Vector2(13.0, -10.6), Vector2(13.0, 10.6), Vector2(-13.0, 10.6)]:
			c.append(Vector3(o.x + e.x * s, y0 + dy + (e.x + 13.0) * 0.10, o.z + e.y))
		k.quad(c[0], c[1], c[2], c[3], q[1] as Color, float(q[2]), Vector3.UP)
		if dy == 0.0:
			k.quad(c[0], c[1], c[2], c[3], wood * 0.6, MeshKit.KIND_PLAIN, Vector3.DOWN)
		for e2: int in 4:
			var p: Vector3 = c[e2]
			var r: Vector3 = c[(e2 + 1) % 4]
			k.quad(p, r, r + Vector3.UP * 0.42, p + Vector3.UP * 0.42, q[1] as Color, float(q[2]), (p + r) * 0.5 - Vector3(o.x, p.y, o.z))


## Pylône en treillis : quatre jambes qui se resserrent, croisillons, tête en T.
func _pylon(k: MeshKit, top: Vector3, up: float) -> void:
	var g: float = Terrain.height(top.x, top.z)
	var h: float = top.y - g
	if up <= 0.05:
		return
	var n: int = maxi(4, int(h / 5.0))
	var built: int = ceili(float(n) * up)
	for i: int in built:
		var w0: float = lerpf(3.6, 1.1, float(i) / float(n))
		var w1: float = lerpf(3.6, 1.1, float(i + 1) / float(n))
		var y0: float = g + h * float(i) / float(n)
		var y1: float = g + h * float(i + 1) / float(n)
		for q: int in 4:
			var d0: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][q]
			var d1: Vector2 = [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)][q]
			var a: Vector3 = Vector3(top.x + d0.x * w0, y0 - (6.0 if i == 0 else 0.0), top.z + d0.y * w0)
			var b: Vector3 = Vector3(top.x + d0.x * w1, y1, top.z + d0.y * w1)
			var c: Vector3 = Vector3(top.x + d1.x * w1, y1, top.z + d1.y * w1)
			k.box((a + b) * 0.5, Vector3(0.20 + absf(a.x - b.x) * 0.5, (b.y - a.y) * 0.5, 0.20 + absf(a.z - b.z) * 0.5), Color(0.52, 0.54, 0.56))
			VillageLife._beam(k, b, c, 0.09, Color(0.46, 0.48, 0.50))
			VillageLife._beam(k, Vector3(a.x, y0, a.z), c, 0.09, Color(0.46, 0.48, 0.50))
	if up >= 1.0:
		k.box(top + Vector3(0, 0.1, 0), Vector3(0.9, 0.45, 5.6), Color(0.52, 0.54, 0.56))
		k.box(top + Vector3(0, 0.65, 0), Vector3(0.95, 0.10, 5.7), SNOW, MeshKit.KIND_SNOW)
		for s: float in [-4.4, 4.4]:
			k.box(top + Vector3(0, -0.1, s), Vector3(2.6, 0.22, 0.55), STEEL)


func _cabin(hue: Color) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, -0.2, 0), Vector3(1.1, 0.25, 0.45), STEEL)
	k.box(Vector3(0, -2.2, 0), Vector3(0.14, 1.9, 0.14), STEEL)
	k.box(Vector3(0, -4.2, 0), Vector3(2.0, 0.12, 0.9), STEEL)
	k.box(Vector3(0, -4.55, 0), Vector3(2.9, 0.22, 1.75), hue)
	k.box(Vector3(0, -4.28, 0), Vector3(2.8, 0.06, 1.65), SNOW, MeshKit.KIND_SNOW)
	k.box(Vector3(0, -5.45, 0), Vector3(2.85, 0.75, 1.70), Color(0.16, 0.22, 0.28), MeshKit.KIND_PLAIN)
	k.box(Vector3(0, -6.75, 0), Vector3(2.95, 0.62, 1.78), hue, MeshKit.KIND_PLAIN, false)
	k.box(Vector3(0, -6.25, 0), Vector3(2.97, 0.07, 1.80), Color(0.93, 0.92, 0.89))
	for x: float in [-2.88, -1.0, 1.0, 2.88]:
		k.box(Vector3(x, -5.45, 0), Vector3(0.09, 0.78, 1.78), hue)
	return k.commit()


# --- Autocar ------------------------------------------------------------------------------------------------------------

## Bout de rue relié au centre et le plus proche de la vallée.
static func _road_end(c: City) -> Vector2i:
	var from: Vector2i = City.node_at(City.CENTER.x, City.CENTER.y)
	var best: Vector2i = Vector2i(-1, -1)
	for k0: int in c.roads:
		for n: Vector2i in City.edge_ends(k0):
			if best.x < 0 or n.distance_squared_to(from) < best.distance_squared_to(from):
				best = n
	if best.x < 0:
		return best
	var seen: Dictionary = {best: true}
	var queue: Array[Vector2i] = [best]
	while not queue.is_empty():
		var n: Vector2i = queue.pop_back()
		if n.y > best.y or (n.y == best.y and absi(n.x - from.x) < absi(best.x - from.x)):
			best = n
		for e: int in c.node_edges(n):
			for m: Vector2i in City.edge_ends(e):
				if not seen.has(m):
					seen[m] = true
					queue.append(m)
	return best


## Abri de bois et de verre, poteau d'arrêt, au bord du dernier tronçon.
func _bus_shelter(k: MeshKit, c: City, n: Vector2i) -> void:
	var at: Vector2 = City.node_pos(n.x, n.y)
	var into: Vector2 = Vector2(0.0, -1.0)
	for e: int in c.node_edges(n):
		for m: Vector2i in City.edge_ends(e):
			if m != n:
				into = Vector2(m - n).normalized()
	var side: Vector2 = Vector2(-into.y, into.x)
	var q: Vector2 = at + into * 6.0 + side * 8.2
	var o: Vector3 = Vector3(q.x, Terrain.height(q.x, q.y) + 0.25, q.y)
	var keep: Transform3D = k.xform
	k.xform = Transform3D(Basis(Vector3(into.x, 0, into.y), Vector3.UP, Vector3(-side.x, 0, -side.y)), o)
	if k.xform.basis.determinant() < 0.0:
		k.xform.basis.x = -k.xform.basis.x
	var wood: Color = Color(0.44, 0.28, 0.17)
	k.box(Vector3(0, 0.0, 0.4), Vector3(4.6, 0.16, 2.0), Color(0.60, 0.57, 0.53))
	for x: float in [-3.6, 0.0, 3.6]:
		k.box(Vector3(x, 1.4, -1.1), Vector3(0.10, 1.35, 0.10), wood)
		k.box(Vector3(x, 1.5, 1.0), Vector3(0.09, 1.45, 0.09), wood)
	k.box(Vector3(0, 0.7, -1.15), Vector3(3.7, 0.55, 0.06), wood * 1.15)
	k.box(Vector3(0, 1.95, -1.15), Vector3(3.6, 0.62, 0.02), Color(0.55, 0.68, 0.74))
	k.box(Vector3(0, 0.62, -0.75), Vector3(3.0, 0.05, 0.28), wood * 1.3)
	k.box(Vector3(0, 2.95, 0.0), Vector3(4.3, 0.09, 1.7), wood * 0.8)
	k.box(Vector3(0, 3.15, 0.0), Vector3(4.35, 0.13, 1.75), SNOW, MeshKit.KIND_SNOW)
	k.box(Vector3(5.2, 1.5, 1.2), Vector3(0.05, 1.5, 0.05), STEEL)
	k.box(Vector3(5.2, 2.75, 1.2), Vector3(0.45, 0.45, 0.05), Color(0.10, 0.30, 0.55))
	k.box(Vector3(5.2, 2.80, 1.2), Vector3(0.26, 0.16, 0.07), Color(0.95, 0.95, 0.93))
	k.xform = keep


# --- Mouvement ----------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if visible:
		step(delta)


func step(delta: float) -> void:
	_t += delta
	_step_train()
	for i: int in lines.size():
		var l: Dictionary = lines[i]
		var cum: PackedFloat32Array = l["cum"]
		var total: float = cum[cum.size() - 1]
		var run: float = total / CABLE_SPEED + 6.0
		var t: float = fposmod(_t + float(l["phase"]), 2.0 * (run + 14.0))
		var back: bool = t > run + 14.0
		var u: float = smoothstep(0.0, 1.0, clampf(fmod(t, run + 14.0) / run, 0.0, 1.0))
		u = 1.0 - u if back else u
		for c: int in 2:
			_cabins[i * 2 + c].position = _at(l, (u if c == 0 else 1.0 - u) * total) + Vector3(0, 0, -4.4 if c == 0 else 4.4)


func _at(l: Dictionary, d: float) -> Vector3:
	var cum: PackedFloat32Array = l["cum"]
	var pts: PackedVector3Array = l["pts"]
	var i: int = clampi(cum.bsearch(d) - 1, 0, pts.size() - 2)
	return pts[i].lerp(pts[i + 1], clampf((d - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0.0, 1.0))


## Le train sort d'un tunnel, marque la halte et repart dans l'autre ; plus il y a de lignes, plus il en passe.
func _step_train() -> void:
	var span: float = X_END * 2.0 + 160.0
	var stop: float = X_END + 80.0 + 108.0 + CAR_LEN * float(CARS) * 0.5
	var wait: float = 9.0
	var cycle: float = span / SPEED + wait + (38.0 if trains < 2 else 12.0)
	var t: float = fposmod(_t, cycle * 2.0)
	var east: bool = t < cycle
	t = fmod(t, cycle)
	if not east:
		stop = span - (X_END + 80.0 + 108.0) + CAR_LEN * float(CARS) * 0.5
	# Freinage et départ progressifs autour de l'arrêt.
	var ease_t: float = 7.0
	var reach: float = stop / SPEED + ease_t * 0.5
	var d: float = 0.0
	if t < reach - ease_t:
		d = t * SPEED
	elif t < reach:
		var r: float = (reach - t) / ease_t
		d = stop - 0.5 * SPEED * ease_t * r * r
	elif t < reach + wait:
		d = stop
	else:
		var s: float = t - reach - wait
		d = stop + (0.5 * SPEED / ease_t * s * s if s < ease_t else 0.5 * SPEED * ease_t + SPEED * (s - ease_t))
	var on: bool = trains > 0 and d < span + CAR_LEN * float(CARS)
	_heads.visible = on
	_wagons.visible = on
	if not on:
		return
	var way: float = 1.0 if east else -1.0
	for i: int in CARS:
		var x: float = (d - X_END - 80.0 - (float(i) + 0.5) * CAR_LEN) * way
		var f: float = way if i < CARS - 1 else -way
		var xf: Transform3D = Transform3D(Basis(Vector3(0, 0, -f), Vector3.UP, Vector3(f, 0, 0)), Vector3(x, _deck + 0.10, _z))
		if absf(x) > X_END:
			xf = xf.scaled_local(Vector3.ONE * 0.001)
		if i == 0 or i == CARS - 1:
			_heads.multimesh.set_instance_transform(0 if i == 0 else 1, xf)
		else:
			_wagons.multimesh.set_instance_transform(i - 1, xf)
