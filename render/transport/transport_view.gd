class_name TransportView
extends Node3D
## Gare de vallée et trains (étape 15, lot Y) : rendu seul, lit ResortSim.transport (jamais d'écriture).
## - décor fixe (un maillage) : voie ferrée qui sort d'un tunnel au fond de la vallée, quai, abri ou bâtiment
##   voyageurs selon le niveau (halte, gare, Grande Ligne), marquise, horloge, heurtoir ; pylônes et câble de la
##   télécabine si elle est achetée ;
## - véhicules (MultiMesh, couleur par instance) : rame rouge et crème (bleu nuit et crème en Grande Ligne),
##   navettes sur la route d'accès, voyageurs qui descendent à quai et marchent vers l'arrêt, cabines.
## Tout se déduit de l'horloge de la station (StationTransport.train_at) : aucun état propre.

const RED: Color = Color("C8323C")
const CREAM: Color = Color("F1E6CC")
const NIGHT_BLUE: Color = Color("27364F")
const STONE: Color = Color(0.62, 0.60, 0.56)
const ROOF: Color = Color(0.36, 0.24, 0.20)
const WOOD: Color = Color(0.55, 0.38, 0.24)
const RAIL: Color = Color(0.30, 0.30, 0.32)
const BALLAST: Color = Color(0.48, 0.45, 0.42)
const GLASS: Color = Color(0.95, 0.85, 0.55)
const JACKETS: Array[Color] = [Color("C8323C"), Color("2F5F9E"), Color("E0A430"), Color("2E7D5B"), Color("6A4C93"),
	Color("E07A28"), Color("1F2A36"), Color("D9D3C4")]
const COACH_LEN: float = 19.0
const COACHES: int = 4
const PEOPLE: int = 14

var sim: ResortSim
var _hf: Heightfield
var _village: Village
var _mat: ShaderMaterial
var _static: MeshInstance3D
var _trains: MultiMeshInstance3D
var _buses: MultiMeshInstance3D
var _people: MultiMeshInstance3D
var _cabins: MultiMeshInstance3D
var _built_key: String = ""
## Tracé (xz → 3D) : voie du heurtoir (abscisse 0) jusqu'au tunnel ; route des navettes ; câble.
var rail: PackedVector3Array = PackedVector3Array()
var _rail_cum: PackedFloat32Array = PackedFloat32Array()
var _bus_path: PackedVector3Array = PackedVector3Array()
var _bus_cum: PackedFloat32Array = PackedFloat32Array()
var _walk: PackedVector3Array = PackedVector3Array()
var _walk_cum: PackedFloat32Array = PackedFloat32Array()
var _cable: Array[Vector3] = []
var station_point: Vector3 = Vector3.ZERO   ## devant le bâtiment voyageurs (caméra, captures)
## Accès aux remontées : routes + parkings (un maillage), boucle du skibus.
var _roads: MeshInstance3D
var _plane: MeshInstance3D           ## lot Z : avion qui passe dans le ciel quand la station est reliée à l'aéroport
var _roads_key: String = ""
var _skibus_path: PackedVector3Array = PackedVector3Array()
var _skibus_cum: PackedFloat32Array = PackedFloat32Array()


func setup(hf: Heightfield, village: Village, resort: ResortSim) -> void:
	_hf = hf
	_village = village
	sim = resort
	_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = TrafficView.SHADER_CODE
	_mat.shader = sh
	_static = MeshInstance3D.new()
	_static.name = "RailStation"
	_static.material_override = _mat
	add_child(_static)
	_roads = MeshInstance3D.new()
	_roads.name = "AccessRoads"
	_roads.material_override = _mat
	add_child(_roads)
	_plane = MeshInstance3D.new()
	_plane.name = "Plane"
	_plane.mesh = plane_mesh()
	_plane.material_override = _mat
	_plane.visible = false
	add_child(_plane)
	_trains = _mm("Trains", coach_mesh(), COACHES * 2, true)
	_buses = _mm("Shuttles", bus_mesh(), 8, true)
	_people = _mm("Travellers", person_mesh(), PEOPLE, false)
	_cabins = _mm("Cabins", cabin_mesh(), 16, false)
	_layout()
	refresh()


func _mm(n: String, mesh: Mesh, count: int, shadow: bool) -> MultiMeshInstance3D:
	var mi: MultiMeshInstance3D = LifeKit.multimesh(mesh, _mat, count, true, shadow)
	mi.multimesh.instance_count = 0
	mi.multimesh.use_custom_data = true
	mi.multimesh.instance_count = count
	mi.name = n
	add_child(mi)
	return mi


func set_window_glow(t: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("glow", clampf(t, 0.0, 1.0))


func _process(_delta: float) -> void:
	refresh()


## Trains visibles en ce moment (tests, captures).
func train_visible() -> bool:
	return _trains != null and _trains.multimesh.visible_instance_count > 0


# --- Tracés -----------------------------------------------------------------------------------------------

func _ground(x: float, z: float) -> float:
	return LifeKit.ground(_hf, x, z)


## Voie parallèle au bord avant de la carte, à droite de l'arrivée de la route d'accès ; le quai est côté
## route, le tunnel à l'autre bout. Hauteur lissée (pente de voie ≤ 3 %).
func _layout() -> void:
	var k: float = _hf.scale()
	var acc: PackedVector2Array = _village.roads.access_points()
	var entry: Vector2 = acc[0]
	var z: float = entry.y - 46.0 * k
	var x0: float = entry.x + 34.0 * k
	var length: float = 520.0 * k
	var pts: Array[Vector2] = []
	var n: int = 40
	for i: int in n + 1:
		pts.append(Vector2(x0 + length * float(i) / float(n), z))
	var h: Array[float] = []
	for p: Vector2 in pts:
		h.append(_ground(p.x, p.y))
	# Quai plat sur les 110 premiers mètres, puis pente douce qui suit le terrain.
	var plat: float = 0.0
	for i2: int in pts.size():
		if pts[i2].x - x0 <= 110.0 * k:
			plat = maxf(plat, h[i2])
	var step: float = length / float(n)
	rail.clear()
	var y: float = plat
	for i3: int in pts.size():
		if pts[i3].x - x0 > 110.0 * k:
			y = clampf(h[i3], y - 0.03 * step, y + 0.03 * step)
		rail.append(Vector3(pts[i3].x, y + 0.35, pts[i3].y))
	_rail_cum = LifeKit.cumulative(rail)
	var plat_y: float = rail[0].y
	station_point = Vector3(x0 + 50.0 * k, plat_y, z - 14.0)
	# Arrêt des navettes devant la gare, puis la route d'accès jusqu'au rond-point.
	var stop: Vector3 = Vector3(x0 + 30.0 * k, _ground(x0 + 30.0 * k, z - 26.0) + 0.2, z - 26.0)
	_bus_path = PackedVector3Array([stop])
	for p2: Vector2 in acc:
		var side: Vector2 = Vector2(0.0, 0.0)
		_bus_path.append(Vector3(p2.x + side.x, VillageView.ground_height(_hf, p2.x, p2.y) + 0.16, p2.y))
	_bus_cum = LifeKit.cumulative(_bus_path)
	_walk = PackedVector3Array([Vector3(x0 + 70.0 * k, plat_y + 0.55, z - 6.0), Vector3(x0 + 50.0 * k, plat_y + 0.55, z - 10.0),
		Vector3(x0 + 36.0 * k, stop.y, z - 22.0), stop])
	_walk_cum = LifeKit.cumulative(_walk)
	# Télécabine : de la gare au rond-point, câble à 16 m du sol.
	var ring: Vector2 = acc[acc.size() - 1]
	var a: Vector3 = Vector3(x0 + 8.0 * k, plat_y, z - 30.0)
	_cable = []
	var segs: int = 6
	for j: int in segs + 1:
		var t: float = float(j) / float(segs)
		var px: float = lerpf(a.x, ring.x + 30.0, t)
		var pz: float = lerpf(a.z, ring.y + 20.0, t)
		_cable.append(Vector3(px, _ground(px, pz) + 16.0, pz))


# --- Mise à jour ------------------------------------------------------------------------------------------

func refresh() -> void:
	if sim == null:
		return
	var tr: StationTransport = sim.transport
	var key: String = "%d|%s" % [tr.level, tr.gondola]
	if key != _built_key:
		_built_key = key
		_static.mesh = static_mesh(tr.level, tr.gondola) if tr.level > 0 else null
	var rkey: String = "%s|%d|%d" % [tr.roads, tr.skibus, sim.ski_area.lifts.size() if sim.ski_area != null else 0]
	if rkey != _roads_key:
		_roads_key = rkey
		_build_access(tr)
	visible = tr.level > 0 or not tr.roads.is_empty() or tr.skibus > 0 or not tr.air.is_empty()
	_update_plane(tr, sim.clock.minutes)
	_static.visible = tr.level > 0
	var m: float = sim.clock.minutes
	if tr.level > 0:
		_update_train(tr, m)
		_update_buses(tr, m)
		_update_cabins(tr, m)
	else:
		_trains.multimesh.visible_instance_count = 0
		_people.multimesh.visible_instance_count = 0
		_buses.multimesh.visible_instance_count = 0
		_cabins.multimesh.visible_instance_count = 0
	_update_skibus(tr, m)


func _update_train(tr: StationTransport, m: float) -> void:
	var mm: MultiMesh = _trains.multimesh
	var pm: MultiMesh = _people.multimesh
	var end: float = _rail_cum[_rail_cum.size() - 1]
	var t: Dictionary = tr.train_at(sim.clock.day, m, end - 6.0)
	if t.is_empty():
		mm.visible_instance_count = 0
		pm.visible_instance_count = 0
		return
	var n: int = 0
	var paint: Color = NIGHT_BLUE if bool(t["grand"]) else RED
	var cars: int = COACHES + (1 if bool(t["grand"]) else 0)
	for i: int in cars:
		var s: float = 4.0 + float(t["offset"]) + COACH_LEN * (float(i) + 0.5)
		if s > end - 6.0:
			continue   # encore dans le tunnel
		var a: Array[Vector3] = LifeKit.sample(rail, _rail_cum, s)
		# La motrice (en tête, côté heurtoir) regarde le heurtoir ; les voitures suivent.
		var dv: Vector3 = a[1].normalized() if i == 0 else -a[1].normalized()
		var xf: Transform3D = Transform3D(Basis.looking_at(dv, Vector3.UP), a[0])
		mm.set_instance_transform(n, xf)
		mm.set_instance_custom_data(n, paint)
		mm.set_instance_color(n, Color.WHITE)
		n += 1
	mm.visible_instance_count = n
	var doors: float = float(t["doors"])
	var np: int = 0
	if doors > 0.0:
		var wl: float = _walk_cum[_walk_cum.size() - 1]
		for j: int in PEOPLE:
			var p: float = doors * 1.7 - float(j) * 0.05
			if p <= 0.0 or p >= 1.0:
				continue
			var a2: Array[Vector3] = LifeKit.sample(_walk, _walk_cum, p * wl)
			var off: Vector3 = Vector3(float((j * 7) % 5) - 2.0, 0.0, float((j * 3) % 4) - 1.5) * 0.7
			pm.set_instance_transform(np, Transform3D(Basis(Vector3.UP, atan2(a2[1].x, a2[1].z)), a2[0] + off))
			pm.set_instance_custom_data(np, JACKETS[j % JACKETS.size()])
			pm.set_instance_color(np, Color.WHITE)
			np += 1
	pm.visible_instance_count = np


## Navettes : aller-retour gare → rond-point de 7 h 30 à 19 h, réparties sur la période.
func _update_buses(tr: StationTransport, m: float) -> void:
	var mm: MultiMesh = _buses.multimesh
	if tr.shuttle <= 0 or m < 450.0 or m > 1140.0:
		mm.visible_instance_count = 0
		return
	var per: int = StationTransport.SHUTTLE_PER_HOUR[tr.shuttle]
	var period: float = 60.0 / float(per) * 2.0
	var count: int = mini(4, maxi(1, per / 2))
	var total: float = _bus_cum[_bus_cum.size() - 1]
	for i: int in count:
		var ph: float = fposmod(m / period + float(i) / float(count), 1.0)
		var back: bool = ph > 0.5
		var u: float = (ph * 2.0) if not back else (2.0 - ph * 2.0)
		var a: Array[Vector3] = LifeKit.sample(_bus_path, _bus_cum, u * total)
		var dir: Vector3 = a[1] if not back else -a[1]
		var side: Vector3 = Vector3(dir.z, 0.0, -dir.x).normalized() * 1.8
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), a[0] - side))
		mm.set_instance_custom_data(i, RED)
		mm.set_instance_color(i, Color.WHITE)
	mm.visible_instance_count = count


func _update_cabins(tr: StationTransport, m: float) -> void:
	var mm: MultiMesh = _cabins.multimesh
	if not tr.gondola:
		mm.visible_instance_count = 0
		return
	var path: PackedVector3Array = PackedVector3Array(_cable)
	var cum: PackedFloat32Array = LifeKit.cumulative(path)
	var total: float = cum[cum.size() - 1]
	var n: int = 16
	for i: int in n:
		var up: bool = i % 2 == 0
		var s: float = fposmod(m * 60.0 + float(i / 2) * total / 8.0, total)
		if not up:
			s = total - s
		var a: Array[Vector3] = LifeKit.sample(path, cum, s)
		var side: Vector3 = Vector3(a[1].z, 0.0, -a[1].x).normalized() * (2.2 if up else -2.2)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(a[1].x, a[1].z)), a[0] + side - Vector3(0, 2.6, 0)))
		mm.set_instance_custom_data(i, RED)
		mm.set_instance_color(i, Color.WHITE)
	mm.visible_instance_count = n


# --- Avions (lot Z) --------------------------------------------------------------------------------------

## Passage d'un avion à la minute `m` : {"t" (0..1 le long de la traversée), "i" (vol)} ou vide.
static func plane_pass(flights: int, m: float) -> Dictionary:
	if flights <= 0:
		return {}
	var step: float = 480.0 / float(flights)
	for i: int in flights:
		var t0: float = 520.0 + step * float(i)
		if m >= t0 and m <= t0 + 5.0:
			return {"t": (m - t0) / 5.0, "i": i}
	return {}


func plane_visible() -> bool:
	return _plane != null and _plane.visible


func _update_plane(tr: StationTransport, m: float) -> void:
	var p: Dictionary = plane_pass(int(tr.air.get("flights", 0)), m)
	_plane.visible = not p.is_empty()
	if p.is_empty():
		return
	var v: Vector3 = sim.village_point()
	var side: float = 1.0 if int(p["i"]) % 2 == 0 else -1.0
	var a: Vector3 = v + Vector3(-1400.0 * side, 220.0, 260.0)
	var b: Vector3 = v + Vector3(1400.0 * side, 260.0, -340.0)
	var pos: Vector3 = a.lerp(b, float(p["t"]))
	_plane.transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP).scaled(Vector3(3.4, 3.4, 3.4)), pos)


## Avion de ligne (~36 m, nez vers −z) : fuselage crème, bande rouge, ailes et dérive.
static func plane_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 0, 0), Vector3(1.9, 2.0, 17.0), CREAM)
	k.box(Vector3(0, -0.3, 0), Vector3(1.95, 0.35, 16.5), RED)
	k.box(Vector3(0, 0.6, -17.4), Vector3(1.2, 1.0, 0.6), CREAM)
	k.box(Vector3(0, 0.2, -1.0), Vector3(15.0, 0.3, 3.2), Color(0.85, 0.86, 0.88))
	k.box(Vector3(0, 0.5, 14.5), Vector3(5.5, 0.25, 1.8), Color(0.85, 0.86, 0.88))
	k.box(Vector3(0, 3.6, 14.8), Vector3(0.25, 3.2, 2.0), RED)
	for sx: float in [-6.0, 6.0]:
		k.box(Vector3(sx, -1.0, -2.0), Vector3(0.9, 0.9, 2.4), Color(0.6, 0.62, 0.66))
	return k.commit()


# --- Accès aux remontées -------------------------------------------------------------------------------

## Routes (du réseau du village au parking de chaque remontée reliée), parkings, boucle du skibus.
func _build_access(tr: StationTransport) -> void:
	var k: MeshKit = MeshKit.new()
	var n: int = 0
	for id: int in tr.roads:
		var l: Lift = sim.ski_area.get_lift(id)
		if l == null:
			continue
		var park: Vector3 = sim.parking_point(l)
		var from: Vector2 = _nearest_road_point(Vector2(park.x, park.z))
		_road_ribbon(k, from, Vector2(park.x, park.z))
		_parking(k, park, Vector2(l.bottom.x - park.x, l.bottom.z - park.z))
		n += 1
	_roads.mesh = k.commit() if n > 0 else null
	_skibus_path = PackedVector3Array()
	if tr.skibus > 0:
		var f: Vector3 = sim.village_point()
		var stops: Array[Vector3] = []
		for l2: Lift in sim.ski_area.lifts:
			if Vector2(l2.bottom.x - f.x, l2.bottom.z - f.z).length() >= StationTransport.SKIBUS_MIN_M:
				stops.append(sim.parking_point(l2))
		stops.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2(a.x - f.x, a.z - f.z) < atan2(b.x - f.x, b.z - f.z))
		if not stops.is_empty():
			var pts: Array[Vector3] = [f]
			pts.append_array(stops)
			pts.append(f)
			for i: int in pts.size() - 1:
				for j: int in 12:
					var p: Vector3 = pts[i].lerp(pts[i + 1], float(j) / 12.0)
					_skibus_path.append(Vector3(p.x, VillageView.ground_height(_hf, p.x, p.z) + 0.2, p.z))
			_skibus_path.append(Vector3(f.x, VillageView.ground_height(_hf, f.x, f.z) + 0.2, f.z))
	_skibus_cum = LifeKit.cumulative(_skibus_path) if _skibus_path.size() > 1 else PackedFloat32Array()


func _nearest_road_point(p: Vector2) -> Vector2:
	var best: Vector2 = Vector2(sim.village_point().x, sim.village_point().z)
	var bd: float = p.distance_to(best)
	for r: Dictionary in _village.roads.roads:
		var pts: PackedVector2Array = r["points"]
		for i: int in pts.size() - 1:
			var c: Vector2 = Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
			if p.distance_to(c) < bd:
				bd = p.distance_to(c)
				best = c
	return best


const ASPHALT: Color = Color(0.30, 0.31, 0.34)


func _road_ribbon(k: MeshKit, a: Vector2, b: Vector2) -> void:
	var d: Vector2 = b - a
	var dl: float = d.length()
	if dl < 2.0:
		return
	var side: Vector2 = Vector2(-d.y, d.x).normalized() * 3.2
	var n: int = maxi(2, int(dl / 8.0))
	for i: int in n:
		var p0: Vector2 = a + d * float(i) / float(n)
		var p1: Vector2 = a + d * float(i + 1) / float(n)
		var y0: float = VillageView.ground_height(_hf, p0.x, p0.y) + 0.12
		var y1: float = VillageView.ground_height(_hf, p1.x, p1.y) + 0.12
		k.quad(Vector3(p0.x - side.x, y0, p0.y - side.y), Vector3(p1.x - side.x, y1, p1.y - side.y),
			Vector3(p1.x + side.x, y1, p1.y + side.y), Vector3(p0.x + side.x, y0, p0.y + side.y), ASPHALT, MeshKit.KIND_PLAIN, Vector3.UP)
		if i % 2 == 0:   # ligne médiane en tirets
			var c0: Vector2 = p0.lerp(p1, 0.2)
			var c1: Vector2 = p0.lerp(p1, 0.7)
			var w: Vector2 = side.normalized() * 0.12
			k.quad(Vector3(c0.x - w.x, y0 + 0.03, c0.y - w.y), Vector3(c1.x - w.x, y1 + 0.03, c1.y - w.y),
				Vector3(c1.x + w.x, y1 + 0.03, c1.y + w.y), Vector3(c0.x + w.x, y0 + 0.03, c0.y + w.y), Color(0.93, 0.92, 0.86), MeshKit.KIND_PLAIN, Vector3.UP)


## Petit parking (24 × 16 m) : dalle, places peintes, panneau P bleu.
func _parking(k: MeshKit, at: Vector3, toward: Vector2) -> void:
	var ang: float = atan2(toward.x, toward.y)
	var keep: Transform3D = k.xform
	var top: float = at.y
	for sx: float in [-11.0, 11.0]:
		for sz: float in [-7.0, 7.0]:
			var w: Vector3 = Vector3(at.x, 0, at.z) + Basis(Vector3.UP, ang) * Vector3(sx, 0, sz)
			top = maxf(top, VillageView.ground_height(_hf, w.x, w.z))
	k.xform = Transform3D(Basis(Vector3.UP, ang), Vector3(at.x, top, at.z))
	k.box(Vector3(0, -0.2, 0), Vector3(12.0, 0.35, 8.0), ASPHALT, MeshKit.KIND_PLAIN, true, STONE)
	for i: int in 9:
		k.box(Vector3(-10.0 + 2.5 * float(i), 0.17, -4.0), Vector3(0.07, 0.02, 2.4), Color(0.93, 0.92, 0.86))
	k.box(Vector3(11.5, 1.4, 7.5), Vector3(0.08, 1.4, 0.08), Color(0.3, 0.3, 0.32))
	k.box(Vector3(11.5, 2.9, 7.5), Vector3(0.5, 0.5, 0.05), Color("2F5F9E"))
	k.box(Vector3(11.5, 2.9, 7.56), Vector3(0.22, 0.3, 0.02), Color(0.97, 0.97, 0.99))
	k.xform = keep


## Skibus : boucle front de neige → arrêts des remontées éloignées, de 8 h 15 à 17 h 15.
func _update_skibus(tr: StationTransport, m: float) -> void:
	var mm: MultiMesh = _buses.multimesh
	var base: int = mm.visible_instance_count if tr.level > 0 else 0
	if tr.skibus <= 0 or _skibus_cum.size() < 2 or m < 495.0 or m > 1035.0:
		mm.visible_instance_count = base
		return
	var count: int = tr.skibus
	var total: float = _skibus_cum[_skibus_cum.size() - 1]
	for i: int in count:
		var s: float = fposmod(m * 40.0 + total * float(i) / float(count), total)
		var a: Array[Vector3] = LifeKit.sample(_skibus_path, _skibus_cum, s)
		mm.set_instance_transform(base + i, Transform3D(Basis(Vector3.UP, atan2(a[1].x, a[1].z)), a[0]))
		mm.set_instance_custom_data(base + i, Color("2F5F9E"))
		mm.set_instance_color(base + i, Color.WHITE)
	mm.visible_instance_count = base + count


# --- Maillages --------------------------------------------------------------------------------------------

## Décor fixe : voie, quai, bâtiment selon le niveau, tunnel, télécabine.
func static_mesh(level: int, gondola: bool) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	# Voie : ballast, traverses (bandes), deux rails.
	for i: int in rail.size() - 1:
		var a: Vector3 = rail[i]
		var b: Vector3 = rail[i + 1]
		var w: Vector3 = Vector3(0, 0, 1)
		k.quad(a - w * 2.4 - Vector3(0, 0.3, 0), b - w * 2.4 - Vector3(0, 0.3, 0), b + w * 2.4 - Vector3(0, 0.3, 0), a + w * 2.4 - Vector3(0, 0.3, 0), BALLAST, MeshKit.KIND_PLAIN, Vector3.UP)
		k.quad(a - w * 2.9 - Vector3(0, 1.4, 0), b - w * 2.9 - Vector3(0, 1.4, 0), b - w * 2.4 - Vector3(0, 0.3, 0), a - w * 2.4 - Vector3(0, 0.3, 0), BALLAST.darkened(0.12), MeshKit.KIND_PLAIN, Vector3.FORWARD)
		k.quad(a + w * 2.4 - Vector3(0, 0.3, 0), b + w * 2.4 - Vector3(0, 0.3, 0), b + w * 2.9 - Vector3(0, 1.4, 0), a + w * 2.9 - Vector3(0, 1.4, 0), BALLAST.darkened(0.12), MeshKit.KIND_PLAIN, Vector3.BACK)
		var d: float = a.distance_to(b)
		var sl: int = int(d / 2.2)
		for s: int in sl:
			var p: Vector3 = a.lerp(b, (float(s) + 0.5) / float(sl))
			k.box(p + Vector3(0, -0.22, 0), Vector3(0.22, 0.07, 1.4), WOOD.darkened(0.3))
		for side: float in [-0.75, 0.75]:
			k.box((a + b) * 0.5 + Vector3(0, -0.08, side), Vector3(d * 0.5 + 0.05, 0.09, 0.07), RAIL)
	var p0: Vector3 = rail[0]
	var z: float = p0.z
	var ky: float = p0.y - 0.35
	var sc: float = _hf.scale()
	# Heurtoir.
	k.box(Vector3(p0.x - 1.0, ky + 0.7, z), Vector3(0.5, 0.7, 1.6), RED)
	# Quai côté route (−z) et, en Grande Ligne, second quai de l'autre côté.
	var qlen: float = minf(70.0 + 20.0 * float(level), 120.0)
	var qx: float = p0.x + 2.0 + qlen * 0.5
	k.box(Vector3(qx, ky + 0.1, z - 6.2), Vector3(qlen * 0.5, 1.0, 3.2), STONE.lightened(0.15), MeshKit.KIND_PLAIN, true, STONE)
	k.box(Vector3(qx, ky + 1.12, z - 3.15), Vector3(qlen * 0.5, 0.02, 0.15), Color(0.95, 0.85, 0.2))
	if level >= 3:
		k.box(Vector3(qx, ky + 0.1, z + 6.2), Vector3(qlen * 0.5, 1.0, 3.2), STONE.lightened(0.15), MeshKit.KIND_PLAIN, true, STONE)
	var fy: float = ky + 1.1
	# Bâtiment voyageurs.
	var bx: float = p0.x + 38.0 * sc
	match level:
		1:
			_shelter(k, Vector3(bx, fy, z - 7.0), 12.0)
		2:
			_house(k, Vector3(bx, fy, z - 15.5), Vector3(26.0, 7.0, 10.0))
			_canopy(k, Vector3(qx, fy, z - 6.0), qlen * 0.7)
		_:
			_house(k, Vector3(bx, fy, z - 17.0), Vector3(40.0, 10.0, 13.0))
			_canopy(k, Vector3(qx, fy, z - 6.0), qlen * 0.85)
	_clock(k, Vector3(bx + (8.0 if level == 1 else 0.0), fy, z - (7.0 if level == 1 else 9.5)), level)
	# Tunnel au bout de la voie.
	var e: Vector3 = rail[rail.size() - 1]
	k.box(Vector3(e.x, e.y + 4.0, z), Vector3(2.0, 6.0, 7.0), STONE)
	k.box(Vector3(e.x - 2.05, e.y + 3.0, z), Vector3(0.05, 3.2, 3.2), Color(0.06, 0.06, 0.08))
	k.box(Vector3(e.x + 8.0, e.y + 5.0, z), Vector3(6.0, 7.5, 9.0), Color(0.42, 0.46, 0.40))
	if gondola:
		for j: int in _cable.size():
			var c: Vector3 = _cable[j]
			var g: float = _ground(c.x, c.z)
			k.box(Vector3(c.x, (g + c.y) * 0.5, c.z), Vector3(0.45, (c.y - g) * 0.5 + 0.5, 0.45), Color(0.4, 0.42, 0.45))
			k.box(Vector3(c.x, c.y + 0.6, c.z), Vector3(0.4, 0.25, 2.8), Color(0.3, 0.3, 0.33))
			if j > 0:
				var q: Vector3 = _cable[j - 1]
				for sd: float in [-2.2, 2.2]:
					var dir: Vector3 = (c - q)
					var side: Vector3 = Vector3(dir.z, 0.0, -dir.x).normalized() * sd
					var m: Vector3 = (c + q) * 0.5 + side + Vector3(0, 0.7, 0)
					var xf: Transform3D = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), m)
					var keep: Transform3D = k.xform
					k.xform = xf
					k.box(Vector3.ZERO, Vector3(0.06, 0.06, dir.length() * 0.5), Color(0.15, 0.15, 0.17))
					k.xform = keep
	return k.commit()


## Abri de halte : poteaux, toit à deux pans enneigé, banc.
func _shelter(k: MeshKit, at: Vector3, w: float) -> void:
	for sx: float in [-w * 0.45, w * 0.45]:
		for sz: float in [-1.4, 1.4]:
			k.box(at + Vector3(sx, 1.4, sz), Vector3(0.15, 1.4, 0.15), WOOD)
	k.box(at + Vector3(0, 0.5, -1.2), Vector3(w * 0.35, 0.08, 0.35), WOOD)
	k.box(at + Vector3(0, 1.3, -1.55), Vector3(w * 0.45, 1.1, 0.06), Color(0.75, 0.82, 0.86), MeshKit.KIND_GLOW)
	_roof(k, at + Vector3(0, 2.8, 0), w * 0.55, 2.4, 1.3)


## Bâtiment voyageurs : murs crème, soubassement de pierre, fenêtres éclairées, toit 35° enneigé.
func _house(k: MeshKit, at: Vector3, size: Vector3) -> void:
	var hx: float = size.x * 0.5
	var hz: float = size.z * 0.5
	k.box(at + Vector3(0, 0.6, 0), Vector3(hx + 0.2, 0.6, hz + 0.2), STONE)
	k.box(at + Vector3(0, size.y * 0.5 + 0.6, 0), Vector3(hx, size.y * 0.5, hz), CREAM)
	var floors: int = int(size.y / 3.4)
	for f: int in floors:
		var y: float = 2.0 + 3.2 * float(f)
		var wn: int = int(size.x / 4.0)
		for i: int in wn:
			var x: float = -hx + 2.0 + float(i) * 4.0
			k.box(at + Vector3(x, y + 0.9, hz + 0.02), Vector3(0.7, 0.85, 0.05), GLASS, MeshKit.KIND_GLOW)
			k.box(at + Vector3(x, y + 0.9, -hz - 0.02), Vector3(0.7, 0.85, 0.05), GLASS, MeshKit.KIND_GLOW)
	# Bandeau rouge alpin (enseigne « GARE »).
	k.box(at + Vector3(0, size.y - 0.3, hz + 0.08), Vector3(minf(6.0, hx * 0.5), 0.45, 0.06), RED)
	var rise: float = hz * tan(deg_to_rad(35.0))
	_roof(k, at + Vector3(0, size.y + 1.2, 0), hx + hz * 0.25, hz + hz * 0.25, rise)


## Toit à deux pans le long de x, neige sur le dessus.
func _roof(k: MeshKit, base: Vector3, hx: float, hz: float, rise: float) -> void:
	var a: Vector3 = base + Vector3(-hx, 0, -hz)
	var b: Vector3 = base + Vector3(hx, 0, -hz)
	var c: Vector3 = base + Vector3(hx, 0, hz)
	var d: Vector3 = base + Vector3(-hx, 0, hz)
	var r0: Vector3 = base + Vector3(-hx, rise, 0)
	var r1: Vector3 = base + Vector3(hx, rise, 0)
	k.quad(a, b, r1, r0, Color(0.97, 0.97, 0.99), MeshKit.KIND_SNOW, Vector3(0, 1, -1))
	k.quad(d, c, r1, r0, Color(0.97, 0.97, 0.99), MeshKit.KIND_SNOW, Vector3(0, 1, 1))
	k.tri(a, d, r0, ROOF, MeshKit.KIND_PLAIN, Vector3.LEFT)
	k.tri(b, c, r1, ROOF, MeshKit.KIND_PLAIN, Vector3.RIGHT)
	k.quad(a, b, c, d, ROOF.darkened(0.2), MeshKit.KIND_PLAIN, Vector3.DOWN)


## Marquise du quai : poteaux rouges et toit plat enneigé.
func _canopy(k: MeshKit, at: Vector3, length: float) -> void:
	var n: int = maxi(2, int(length / 12.0))
	for i: int in n + 1:
		k.box(at + Vector3(-length * 0.5 + length * float(i) / float(n), 2.0, 0), Vector3(0.18, 2.0, 0.18), RED)
	k.box(at + Vector3(0, 4.15, 0), Vector3(length * 0.5 + 0.5, 0.15, 2.6), Color(0.30, 0.32, 0.36), MeshKit.KIND_PLAIN, false)
	k.box(at + Vector3(0, 4.35, 0), Vector3(length * 0.5 + 0.4, 0.08, 2.5), Color(0.97, 0.97, 0.99), MeshKit.KIND_SNOW)


## Horloge de quai sur son mât (cadran éclairé le soir).
func _clock(k: MeshKit, at: Vector3, level: int) -> void:
	var h: float = 3.6 + float(level)
	k.box(at + Vector3(0, h * 0.5, 0), Vector3(0.12, h * 0.5, 0.12), Color(0.2, 0.22, 0.25))
	k.box(at + Vector3(0, h + 0.5, 0), Vector3(0.6, 0.6, 0.18), Color(0.2, 0.22, 0.25))
	k.box(at + Vector3(0, h + 0.5, 0.19), Vector3(0.48, 0.48, 0.02), Color(1.0, 0.97, 0.88), MeshKit.KIND_GLOW)
	k.box(at + Vector3(0, h + 0.5, -0.19), Vector3(0.48, 0.48, 0.02), Color(1.0, 0.97, 0.88), MeshKit.KIND_GLOW)


## Voiture de train (19 × 3 m, nez vers +z) : caisse teintée en bas, crème en haut, vitres, toit gris enneigé.
static func coach_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 1.45, 0), Vector3(1.45, 0.9, 9.2), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0, 3.0, 0), Vector3(1.45, 0.65, 9.2), CREAM)
	for i: int in 7:
		for sx: float in [-1.47, 1.47]:
			k.box(Vector3(sx, 3.0, -7.2 + float(i) * 2.4), Vector3(0.03, 0.4, 0.8), GLASS, MeshKit.KIND_GLOW)
	k.box(Vector3(0, 3.78, 0), Vector3(1.35, 0.14, 9.1), Color(0.55, 0.57, 0.6))
	k.box(Vector3(0, 3.95, 0), Vector3(1.2, 0.06, 8.6), Color(0.97, 0.97, 0.99), MeshKit.KIND_SNOW)
	for sz: float in [-6.5, 6.5]:
		k.box(Vector3(0, 0.45, sz), Vector3(1.2, 0.4, 1.3), Color(0.12, 0.12, 0.13))
	k.box(Vector3(0, 2.9, 9.22), Vector3(1.0, 0.45, 0.03), Color(0.14, 0.18, 0.24))
	for sx2: float in [-0.9, 0.9]:
		k.box(Vector3(sx2, 1.4, 9.22), Vector3(0.2, 0.12, 0.03), Color(1.0, 0.93, 0.75), MeshKit.KIND_GLOW)
	return k.commit()


## Car de navette (12 × 2,5 m) : caisse crème, bande teintée, vitres, phares.
static func bus_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 1.75, 0), Vector3(1.25, 1.2, 5.8), CREAM)
	k.box(Vector3(0, 1.0, 0), Vector3(1.27, 0.3, 5.82), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0, 2.25, 0), Vector3(1.28, 0.45, 5.4), Color(0.14, 0.18, 0.24))
	k.box(Vector3(0, 3.0, 0), Vector3(1.1, 0.08, 5.4), Color(0.97, 0.97, 0.99), MeshKit.KIND_SNOW)
	for sz: float in [-3.8, 3.8]:
		for sx: float in [-1.2, 1.2]:
			k.box(Vector3(sx, 0.45, sz), Vector3(0.12, 0.45, 0.5), Color(0.08, 0.08, 0.09))
	for sx2: float in [-0.85, 0.85]:
		k.box(Vector3(sx2, 1.0, 5.83), Vector3(0.22, 0.12, 0.02), Color(1.0, 0.93, 0.75), MeshKit.KIND_GLOW)
	return k.commit()


## Voyageur (×1,4) : veste teintée, jambes sombres, tête, valise.
static func person_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 0.6, 0), Vector3(0.2, 0.6, 0.15), Color(0.16, 0.17, 0.2))
	k.box(Vector3(0, 1.55, 0), Vector3(0.3, 0.42, 0.2), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0, 2.2, 0), Vector3(0.17, 0.2, 0.17), Color(0.93, 0.78, 0.65))
	k.box(Vector3(0.45, 0.45, -0.3), Vector3(0.12, 0.35, 0.28), Color(0.3, 0.22, 0.16))
	return k.commit()


## Cabine de télécabine (teintée), avec sa suspente.
static func cabin_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 0, 0), Vector3(1.0, 1.0, 1.1), Color.WHITE, MeshKit.KIND_TINT)
	k.box(Vector3(0, 0.25, 0), Vector3(1.02, 0.4, 0.9), Color(0.14, 0.18, 0.24))
	k.box(Vector3(0, 1.9, 0), Vector3(0.05, 0.9, 0.05), Color(0.2, 0.2, 0.22))
	return k.commit()
