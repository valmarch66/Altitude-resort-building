class_name RailView
extends Node3D
## Chemin de fer du Hameau : voie (ballast, traverses, rails, caténaire), gare terminus, quais, passages à niveau et
## automotrice de trois caisses qui va et vient. Lit City.rail, n'écrit jamais dans la partie.

const CAR_LEN: float = 14.3
const TOP_SPEED: float = 17.0
const ACCEL: float = 1.1
const DWELL: float = 16.0
const AWAY: float = 26.0
const Z_END: float = 660.0
const BALLAST: Color = Color(0.40, 0.38, 0.36)
const SLEEPER: Color = Color(0.34, 0.25, 0.18)
const RAIL: Color = Color(0.62, 0.60, 0.58)
const STEEL: Color = Color(0.32, 0.35, 0.38)
const EDGE: Color = Color(0.93, 0.80, 0.30)
const PLANK: Color = Color(0.36, 0.31, 0.28)

var city: City
var line_x: float = 0.0
var z_stop: float = 0.0            ## heurtoir : la tête du train s'arrête 3 m avant
var crossings: Array[float] = []
var closed: Dictionary = {}        ## z du passage -> fermé
var _t: float = 0.0
var _static: MeshInstance3D
var _house: KitField
var _cars: Array[MultiMeshInstance3D] = []
var _booms: MultiMeshInstance3D
var _boom_at: Array[Transform3D] = []
var _boom_k: Array[float] = []
var _boom_open: Dictionary = {}    ## barrière -> ouverture (0 baissée, 1 levée)


func setup(kit: Material, plain: Material, field: KitField) -> void:
	_house = field
	_static = MeshInstance3D.new()
	_static.material_override = plain
	add_child(_static)
	for model: String in ["train_tete", "train_voiture"]:
		var mi: MultiMeshInstance3D = SkiView.kit_mm(model, kit, 2 if model == "train_tete" else 1)
		for i: int in mi.multimesh.instance_count:
			mi.multimesh.set_instance_custom_data(i, Color(float(KitLook.PAINT_ROW), 0.0, 0.37 * float(i), 0.0))
		add_child(mi)
		_cars.append(mi)
	_booms = MultiMeshInstance3D.new()
	var k: MeshKit = MeshKit.new()
	for q: int in 6:
		k.box(Vector3(0.55 + float(q) * 0.72, 0.0, 0.0), Vector3(0.36, 0.06, 0.05), Color(0.78, 0.12, 0.12) if q % 2 == 0 else Color(0.95, 0.95, 0.94))
	k.box(Vector3(-0.35, 0.0, 0.0), Vector3(0.30, 0.16, 0.12), STEEL)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = k.commit()
	_booms.multimesh = mm
	_booms.material_override = plain
	add_child(_booms)


## Trace dans le relief : la voie lisse les bosses sur 24 m.
static func grade(x: float, z: float) -> float:
	var s: float = 0.0
	for q: int in range(-3, 4):
		s += Terrain.height(x, z + float(q) * 8.0)
	return s / 7.0 + 0.35


func rebuild(c: City) -> void:
	city = c
	_house.remove("gare")
	crossings.clear()
	closed.clear()
	_boom_at.clear()
	_boom_k.clear()
	visible = not c.rail.is_empty()
	if not visible:
		_static.mesh = null
		return
	var ctr: Vector2 = City.center(c.station_parcel())
	line_x = ctr.x
	z_stop = ctr.y + 1.5
	var open: bool = c.rail_open()
	var done: float = 1.0 - float(c.rail["left"]) / maxf(1.0, float(c.rail["days"]))
	var z_built: float = Z_END if open else lerpf(Z_END, z_stop, clampf(done * 1.15, 0.0, 1.0))
	var z0: float = z_stop if open else z_built
	for j: int in range(int(c.rail["j"]) + 1, City.NZ + 1):
		if c.has_road(City.edge_key(int(c.rail["i"]), j, 0)):
			crossings.append(City.Z0 + float(j) * City.CELL)
	var k: MeshKit = MeshKit.new()
	_track(k, z0)
	for z: float in crossings:
		if z > z0:
			_crossing(k, z)
	if done > 0.4:
		_station(k, ctr)
		var y: float = Terrain.height(ctr.x, ctr.y - 6.0)
		_house.put("gare", VillageLook.local("boutique"), Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(1.12, 1.05, 0.86)), Vector3(ctr.x, y + 0.2, ctr.y - 6.4)), Color(6.0 if VillageLook.family() == "" else float(VillageLook.row(0)), 0.05, 0.31, 0.0), 12.0)
	_static.mesh = k.commit()
	_booms.multimesh.instance_count = _boom_at.size()
	_step_booms(10.0)
	step(0.0)


func _track(k: MeshKit, z0: float) -> void:
	var z: float = z0 - 1.0
	while z < Z_END:
		var z1: float = z + 6.0
		var y0: float = grade(line_x, z)
		var y1: float = grade(line_x, z1)
		var a: Callable = func(dx: float, zz: float, dy: float) -> Vector3: return Vector3(line_x + dx, (y0 if zz == z else y1) + dy, zz)
		# Lit de ballast, talus enneigés jusqu'au sol.
		k.quad(a.call(-1.75, z, 0.0) as Vector3, a.call(1.75, z, 0.0) as Vector3, a.call(1.75, z1, 0.0) as Vector3, a.call(-1.75, z1, 0.0) as Vector3, BALLAST, MeshKit.KIND_PLAIN, Vector3.UP)
		for s: float in [-1.0, 1.0]:
			var g0: float = minf(0.0, Terrain.height(line_x + s * 3.8, z) - y0) - 0.15
			var g1: float = minf(0.0, Terrain.height(line_x + s * 3.8, z1) - y1) - 0.15
			k.quad(a.call(s * 1.75, z, 0.0) as Vector3, a.call(s * 1.75, z1, 0.0) as Vector3, a.call(s * 2.1, z1, 0.02) as Vector3, a.call(s * 2.1, z, 0.02) as Vector3, BALLAST * 0.9, MeshKit.KIND_PLAIN, Vector3.UP)
			k.quad(a.call(s * 2.1, z, 0.02) as Vector3, a.call(s * 2.1, z1, 0.02) as Vector3, a.call(s * 3.8, z1, g1) as Vector3, a.call(s * 3.8, z, g0) as Vector3, Color(0.955, 0.95, 0.94), MeshKit.KIND_SNOW, Vector3(s, 1.4, 0))
			# Rail : dessus poli et flancs.
			var x0: float = s * 0.72
			for f: Array in [[-0.05, 0.05, 0.27, 0.27, Vector3.UP], [-0.05, -0.05, 0.10, 0.27, Vector3.LEFT], [0.05, 0.05, 0.10, 0.27, Vector3.RIGHT]]:
				k.quad(a.call(x0 + float(f[0]), z, float(f[2])) as Vector3, a.call(x0 + float(f[0]), z1, float(f[2])) as Vector3,
					a.call(x0 + float(f[1]), z1, float(f[3])) as Vector3, a.call(x0 + float(f[1]), z, float(f[3])) as Vector3, RAIL if f[4] == Vector3.UP else RAIL * 0.5, MeshKit.KIND_PLAIN, f[4] as Vector3)
		for q: int in 6:
			var zs: float = z + 0.5 + float(q)
			k.box(Vector3(line_x, lerpf(y0, y1, (zs - z) / 6.0) + 0.05, zs), Vector3(1.25, 0.07, 0.13), SLEEPER * (0.85 + 0.3 * float((q * 7 + int(z)) % 5) / 5.0))
		z = z1
	# Caténaire : poteaux à console tous les 36 m, fil porteur et fil de contact.
	var prev: Vector3 = Vector3.INF
	z = z0 + 8.0
	while z < Z_END:
		var y: float = grade(line_x, z)
		k.box(Vector3(line_x - 2.9, y + 3.2, z), Vector3(0.12, 3.6, 0.12), STEEL)
		k.box(Vector3(line_x - 1.5, y + 6.3, z), Vector3(1.5, 0.05, 0.05), STEEL)
		VillageLife._beam(k, Vector3(line_x - 2.8, y + 5.5, z), Vector3(line_x - 0.9, y + 6.3, z), 0.04, STEEL)
		var w: Vector3 = Vector3(line_x, y + 5.45, z)
		if prev.x != INF:
			var mid: Vector3 = (prev + w) * 0.5
			VillageLife._beam(k, prev, w, 0.025, STEEL * 0.6)
			VillageLife._beam(k, prev + Vector3.UP * 0.8, mid + Vector3.UP * 0.25, 0.025, STEEL * 0.6)
			VillageLife._beam(k, mid + Vector3.UP * 0.25, w + Vector3.UP * 0.8, 0.025, STEEL * 0.6)
		prev = w
		z += 36.0


## Deux quais de 44 m, abris, bancs, bordure jaune, heurtoir et horloge.
func _station(k: MeshKit, ctr: Vector2) -> void:
	var n: int = 11
	for s: float in [-1.0, 1.0]:
		for i: int in n:
			var z: float = z_stop - 1.0 + (float(i) + 0.5) * 4.0
			var y: float = grade(line_x, z)
			k.box(Vector3(line_x + s * 3.55, y + 0.30, z), Vector3(1.75, 0.55, 2.02), Color(0.66, 0.63, 0.59), MeshKit.KIND_PLAIN)
			k.box(Vector3(line_x + s * 4.0, y + 0.87, z), Vector3(1.25, 0.05, 2.02), Color(0.955, 0.95, 0.94), MeshKit.KIND_SNOW)
			k.box(Vector3(line_x + s * 2.25, y + 0.865, z), Vector3(0.10, 0.02, 2.02), EDGE)
			if i % 3 == 1:
				k.box(Vector3(line_x + s * 4.7, y + 2.1, z), Vector3(0.07, 1.25, 0.07), STEEL)
				k.box(Vector3(line_x + s * 4.35, y + 3.35, z), Vector3(0.35, 0.05, 0.05), STEEL)
				k.box(Vector3(line_x + s * 4.05, y + 3.22, z), Vector3(0.14, 0.12, 0.14), Color(1.0, 0.82, 0.52), MeshKit.KIND_GLOW)
		# Marquise de bois sur le quai, toit enneigé.
		var zc: float = z_stop + 13.0
		var yc: float = grade(line_x, zc) + 0.85
		for p: int in 4:
			k.box(Vector3(line_x + s * 4.6, yc + 1.4, zc - 6.0 + float(p) * 4.0), Vector3(0.11, 1.4, 0.11), Color(0.45, 0.29, 0.18))
			VillageLife._beam(k, Vector3(line_x + s * 4.6, yc + 1.9, zc - 6.0 + float(p) * 4.0), Vector3(line_x + s * 3.2, yc + 2.75, zc - 6.0 + float(p) * 4.0), 0.06, Color(0.45, 0.29, 0.18))
		k.box(Vector3(line_x + s * 3.9, yc + 2.88, zc), Vector3(1.5, 0.09, 7.2), Color(0.42, 0.27, 0.17))
		k.box(Vector3(line_x + s * 3.9, yc + 3.08, zc), Vector3(1.55, 0.15, 7.25), Color(0.955, 0.95, 0.94), MeshKit.KIND_SNOW)
		for b: float in [-3.0, 3.0]:
			k.box(Vector3(line_x + s * 4.5, yc + 0.45, zc + b), Vector3(0.22, 0.05, 0.9), Color(0.52, 0.34, 0.21))
			k.box(Vector3(line_x + s * 4.72, yc + 0.75, zc + b), Vector3(0.04, 0.22, 0.9), Color(0.52, 0.34, 0.21))
	var yb: float = grade(line_x, z_stop)
	k.box(Vector3(line_x, yb + 0.7, z_stop - 1.2), Vector3(1.2, 0.35, 0.25), Color(0.78, 0.12, 0.12))
	k.box(Vector3(line_x, yb + 0.7, z_stop - 1.8), Vector3(0.9, 0.7, 0.35), Color(0.55, 0.54, 0.52))
	# Horloge sur mât.
	var hc: Vector3 = Vector3(line_x + 5.4, yb + 3.6, z_stop + 1.0)
	k.box(hc - Vector3(0, 1.7, 0), Vector3(0.07, 1.9, 0.07), STEEL)
	CivicMesh.cyl(k, hc + Vector3(0, 0.45, -0.12), Vector3(0, 0, 1), 0.48, 0.24, 18, STEEL, MeshKit.KIND_PLAIN, true, Color(0.97, 0.96, 0.92))
	k.box(hc + Vector3(0, 0.60, 0.14), Vector3(0.025, 0.16, 0.01), Color(0.1, 0.1, 0.1))
	k.box(hc + Vector3(0.10, 0.45, 0.14), Vector3(0.12, 0.025, 0.01), Color(0.1, 0.1, 0.1))


## Platelage de la rue entre les rails, feux et demi-barrières.
func _crossing(k: MeshKit, z: float) -> void:
	var y: float = grade(line_x, z)
	var hw: float = 3.5
	for q: int in 7:
		k.box(Vector3(line_x, y + 0.16, z - hw + 0.5 + float(q)), Vector3(1.9, 0.10, 0.46), PLANK * (0.9 + 0.04 * float(q % 3)))
	for s: float in [-1.0, 1.0]:
		# On roule à droite : la barrière tient la moitié de chaussée qui arrive sur la voie.
		var at: Vector3 = Vector3(line_x + s * 4.0, 0.0, z - s * 4.6)
		at.y = Terrain.height(at.x, at.z) + 0.4
		k.box(at + Vector3(0, 0.55, 0), Vector3(0.20, 0.55, 0.20), STEEL)
		k.box(at + Vector3(0, 1.9, 0), Vector3(0.06, 1.0, 0.06), STEEL)
		k.box(at + Vector3(s * 0.05, 2.55, 0), Vector3(0.08, 0.32, 0.26), Color(0.10, 0.10, 0.11))
		k.box(at + Vector3(s * 0.15, 2.68, 0), Vector3(0.03, 0.10, 0.10), Color(0.95, 0.16, 0.10), MeshKit.KIND_GLOW)
		for t: float in [-0.7, 0.7]:
			var kx: Transform3D = k.xform
			k.xform = Transform3D(Basis(Vector3.RIGHT, t), at + Vector3(s * 0.06, 3.15, 0))
			k.box(Vector3.ZERO, Vector3(0.02, 0.07, 0.55), Color(0.95, 0.95, 0.94))
			k.xform = kx
		_boom_at.append(Transform3D(Basis(Vector3.UP, -PI * 0.5 * s), at + Vector3(0, 0.95, 0)))
		_boom_k.append(z)


func _process(delta: float) -> void:
	if visible and city != null and city.rail_open():
		step(delta)


## Durée d'un trajet : accélération, palier, freinage.
func _travel() -> float:
	var dist: float = Z_END + 60.0 - z_stop
	return dist / TOP_SPEED + TOP_SPEED / ACCEL


## Distance parcourue depuis l'arrêt au bout de t secondes.
func _dist(t: float) -> float:
	var ta: float = TOP_SPEED / ACCEL
	return 0.5 * ACCEL * t * t if t < ta else 0.5 * ACCEL * ta * ta + TOP_SPEED * (t - ta)


## Tête nord du train (z) à l'instant courant du cycle : arrivée, quai, départ, absence.
func head_z() -> float:
	var tr: float = _travel()
	var t: float = fposmod(_t, 2.0 * tr + DWELL + AWAY)
	if t < DWELL:
		return z_stop + 3.0
	if t < DWELL + tr:
		return z_stop + 3.0 + _dist(t - DWELL)
	if t < DWELL + tr + AWAY:
		return Z_END + 400.0
	return z_stop + 3.0 + _dist(2.0 * tr + DWELL + AWAY - t)


func step(delta: float) -> void:
	_t += delta
	var open: bool = city != null and city.rail_open()
	var h: float = head_z()
	var gone: bool = not open or h > Z_END + 40.0
	for mi: MultiMeshInstance3D in _cars:
		mi.visible = not gone
	if not gone:
		for i: int in 3:
			var z: float = h + (float(i) + 0.5) * CAR_LEN
			var y0: float = grade(line_x, z - 4.6)
			var y1: float = grade(line_x, z + 4.6)
			var fwd: Vector3 = Vector3(0.0, y0 - y1, -9.2).normalized() * (1.0 if i < 2 else -1.0)
			var side: Vector3 = Vector3.UP.cross(fwd).normalized()
			var xf: Transform3D = Transform3D(Basis(side, fwd.cross(side), fwd), Vector3(line_x, (y0 + y1) * 0.5 + 0.25, z))
			if i == 1:
				_cars[1].multimesh.set_instance_transform(0, xf)
			else:
				_cars[0].multimesh.set_instance_transform(i >> 1, xf)
	# Un passage se ferme assez tôt pour que la rue soit dégagée, et rouvre derrière la dernière voiture.
	var leaving: bool = fposmod(_t, 2.0 * _travel() + DWELL + AWAY) < DWELL + _travel()
	for zc: float in crossings:
		var north: float = h - (4.0 if leaving else 95.0)
		var south: float = h + 3.0 * CAR_LEN + (95.0 if leaving else 4.0)
		var parked: bool = leaving and fposmod(_t, 2.0 * _travel() + DWELL + AWAY) < DWELL - 5.0
		var over: bool = zc > h - 4.0 and zc < h + 3.0 * CAR_LEN + 4.0
		closed[zc] = open and not gone and (over or (zc > north and zc < south and not parked))
	_step_booms(delta)


func _step_booms(delta: float) -> void:
	for i: int in _boom_at.size():
		var goal: float = 0.0 if bool(closed.get(_boom_k[i], false)) else 1.0
		var b: Transform3D = _boom_at[i]
		var a: float = move_toward(float(_boom_open.get(i, 1.0)), goal, delta * 0.7)
		_boom_open[i] = a
		_booms.multimesh.set_instance_transform(i, Transform3D(b.basis * Basis(Vector3.BACK, a * 1.45), b.origin))

