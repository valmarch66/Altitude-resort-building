class_name SnowFront
extends RefCounted
## Front de neige : guichets, magasins, bar, garderie, secours et parkings ouverts par le joueur au pied des pistes
## (Resort.UPGRADES). Bâtiments du kit posés entre les gares ; parkings avec leurs voitures et leur voie d'accès.

## Équipement -> [modèle, x par rapport à la remontée d'origine, z, échelle].
const SHOPS: Dictionary = {
	"tickets": ["pub_tourisme", -58.0, -227.0, 0.95], "rental": ["boutique", -80.0, -227.0, 1.0], "bar": ["pub_brasserie", -104.0, -228.0, 0.92],
	"shop": ["commerce", -127.0, -227.0, 0.95], "school": ["chalet", -72.0, -250.0, 0.95], "nursery": ["chalet_luxe", -98.0, -250.0, 0.85],
	"rescue": ["pub_medical", -122.0, -250.0, 0.72],
}
const PARKS: Dictionary = {"parking1": [-272.0, 64.0], "parking2": [130.0, 66.0], "parking3": [-446.0, 74.0]}
const PARK_Z: float = -229.0
const PARK_D: float = 21.0
const CARS: Array[String] = ["citadine", "suv", "break", "fourgon", "suv", "citadine"]


static func _x0() -> float:
	return City.lift_a().x


static func build(ski: SkiView) -> void:
	var view: StationView = ski.view
	if view.game == null or view.game.city == null:
		return
	for old: Variant in ski.front_keys:
		view.houses.remove(old)
	ski.front_keys.clear()
	if ski.front_mi != null:
		ski.front_mi.queue_free()
		ski.front_mi = null
	var k: MeshKit = MeshKit.new()
	var d: SkiDomain = ski.domain
	for id: String in SHOPS:
		if not d.works.has(id):
			continue
		var s: Array = SHOPS[id]
		var at: Vector2 = Vector2(_x0() + float(s[1]), float(s[2]))
		for t: float in [0.0, 14.0, -14.0, 28.0]:
			if not ski.near_corridor(at + Vector2(t, 0.0), 8.0):
				at.x += t
				break
		ski.front_spots[id] = at
		var o: Vector3 = Vector3(at.x, ski._gy(at.x, at.y) + 0.05, at.y)
		if int(d.works[id]) > 0:
			CivicMesh.site(k, City.item("mairie"), Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.8), o), 1.0 - float(int(d.works[id])) / float(int(Resort.upgrade(id)["days"])), id.hash() % 900)
			continue
		var model: String = String(s[0])
		var data: Color = CivicLook.data(model.substr(4), 60) if model.begins_with("pub_") else Color(float(4 + id.length() % 7), 0.95, 0.35, 0.0)
		if VillageLook.local(model) != model:
			model = VillageLook.local(model)
			data.r = float(VillageLook.row(id.length()))
		view.houses.put("sf_" + id, model, Transform3D(Basis.from_scale(Vector3.ONE * float(s[3])), o), data, 14.0)
		ski.front_keys.append("sf_" + id)
		_racks(k, ski, at + Vector2(0.0, 9.5))
	for pid: String in PARKS:
		if d.works.has(pid):
			_park(k, ski, pid, int(d.works[pid]) <= 0)
	if k.tri_count > 0:
		ski.front_mi = MeshInstance3D.new()
		ski.front_mi.mesh = k.commit()
		ski.front_mi.mesh.surface_set_material(0, ski.building_mat)
		ski.add_child(ski.front_mi)


## Râtelier à skis devant chaque commerce.
static func _racks(k: MeshKit, ski: SkiView, at: Vector2) -> void:
	for sd: float in [-1.0, 1.0]:
		var o: Vector3 = Vector3(at.x + sd * 4.4, ski._gy(at.x + sd * 4.4, at.y), at.y)
		k.box(o + Vector3(0, 0.95, 0), Vector3(1.5, 0.05, 0.05), Color("6b4a33"))
		for e: float in [-1.45, 1.45]:
			k.box(o + Vector3(e, 0.48, 0), Vector3(0.05, 0.5, 0.05), Color("6b4a33"))
		for i: int in 8:
			k.box(o + Vector3(-1.2 + 0.34 * float(i), 0.86, 0.10), Vector3(0.045, 0.86, 0.02), Color(String(KitLook.OUTFITS[(i * 3 + int(sd) + 1) % KitLook.OUTFITS.size()][0])))


## Aire goudronnée au bord enneigé, marquage, voitures garées et voie d'accès jusqu'à la rue la plus proche.
static func _park(k: MeshKit, ski: SkiView, pid: String, open: bool) -> void:
	var view: StationView = ski.view
	var e: Array = PARKS[pid]
	var x: float = _x0() + float(e[0])
	if view.game.place == 3 and pid == "parking2":
		x += 90.0
	var w: float = float(e[1])
	_drape(k, ski, Rect2(x - w * 0.5 - 1.2, PARK_Z - PARK_D * 0.5 - 1.2, w + 2.4, PARK_D + 2.4), Color("dfe4ec"), 0.10, -1)
	_drape(k, ski, Rect2(x - w * 0.5, PARK_Z - PARK_D * 0.5, w, PARK_D), Color("4c5058") if open else Color("8a7a68"), 0.17, 0 if open else -1)
	if not open:
		return
	var n: int = int(w / 2.9)
	for row: int in 2:
		var z: float = PARK_Z + (-1.0 if row == 0 else 1.0) * (PARK_D * 0.5 - 2.8)
		for i: int in n + 1:
			var lx: float = x - w * 0.5 + 1.4 + float(i) * 2.9
			if lx > x + w * 0.5 - 0.5:
				break
			k.box(Vector3(lx, ski._gy(lx, z) + 0.20, z), Vector3(0.06, 0.02, 2.4), Color("e8e6df"))
			var h: int = SimRng.hash2(i, row, pid.hash())
			if i < n - 1 and h % 10 < 7:
				var cx: float = lx + 1.45
				var key: String = "sf_%s_%d_%d" % [pid, row, i]
				view.houses.put(key, CARS[h % CARS.size()], Transform3D(Basis(Vector3.UP, 0.0 if (h / 16) % 3 != 0 else PI), Vector3(cx, ski._gy(cx, z) + 0.18, z)),
					Color(float(KitLook.PAINT_ROW + (h / 64) % KitLook.PAINTS.size()), 0.0, 0.0, 0.0), 4.0)
				ski.front_keys.append(key)
	# Panneau P bleu à l'entrée.
	var p: Vector3 = Vector3(x + w * 0.5 + 1.8, 0.0, PARK_Z + PARK_D * 0.5)
	p.y = ski._gy(p.x, p.z)
	k.box(p + Vector3(0, 1.3, 0), Vector3(0.05, 1.3, 0.05), Color("9aa0a8"))
	k.box(p + Vector3(0, 2.7, 0), Vector3(0.42, 0.42, 0.04), Color("1f5fae"))
	k.box(p + Vector3(-0.10, 2.7, 0.05), Vector3(0.05, 0.28, 0.01), Color("ffffff"))
	k.box(p + Vector3(0.04, 2.86, 0.05), Vector3(0.13, 0.04, 0.01), Color("ffffff"))
	k.box(p + Vector3(0.04, 2.68, 0.05), Vector3(0.13, 0.04, 0.01), Color("ffffff"))
	k.box(p + Vector3(0.15, 2.77, 0.05), Vector3(0.04, 0.12, 0.01), Color("ffffff"))
	# Voie d'accès : le long du front de neige, puis entre deux parcelles jusqu'à la première rue.
	var c: City = view.game.city
	var best: Vector2i = Vector2i(-1, -1)
	var bd: float = INF
	for i2: int in City.NX + 1:
		for j: int in City.NZ + 1:
			if c.node_on_road(Vector2i(i2, j)):
				var np: Vector2 = City.node_pos(i2, j)
				var dd: float = absf(np.x - x) + (np.y - PARK_Z) * 1.4
				if dd < bd:
					bd = dd
					best = Vector2i(i2, j)
				break
	if best.x >= 0:
		var q: Vector2 = City.node_pos(best.x, best.y)
		var z0: float = PARK_Z + PARK_D * 0.5 - 2.4
		_drape(k, ski, Rect2(minf(x, q.x) - 2.4, z0, absf(q.x - x) + 4.8, 4.8), Color("565a62"), 0.14, 2)
		_drape(k, ski, Rect2(q.x - 2.4, z0, 4.8, q.y - z0), Color("565a62"), 0.15, 1)


## Rectangle posé sur le relief, découpé pour en épouser les facettes. `road` : -1 matière unie, 0 aire de stationnement
## (neige tassée sur l'enrobé), 1 voie selon z, 2 voie selon x (ornières et bords enneigés de la chaussée).
static func _drape(k: MeshKit, ski: SkiView, r: Rect2, col: Color, lift: float, road: int) -> void:
	var nx: int = maxi(1, int(ceilf(r.size.x / 5.0)))
	var nz: int = maxi(1, int(ceilf(r.size.y / 5.0)))
	if road == 1:
		nx = 2
	elif road == 2:
		nz = 2
	var kind: float = MeshKit.KIND_PLAIN if road < 0 else MeshKit.KIND_ROAD
	var pts: Array[Vector3] = []
	var u: PackedFloat32Array = PackedFloat32Array()
	for j: int in nz + 1:
		for i: int in nx + 1:
			var x: float = r.position.x + r.size.x * float(i) / float(nx)
			var z: float = r.position.y + r.size.y * float(j) / float(nz)
			pts.append(Vector3(x, ski._gy(x, z) + lift, z))
			u.append(absf(float(i) - 1.0) if road == 1 else (absf(float(j) - 1.0) if road == 2 else 0.0))
	for j2: int in nz:
		for i2: int in nx:
			var a: int = j2 * (nx + 1) + i2
			var b: int = a + nx + 1
			k.tri(pts[a], pts[b], pts[b + 1], col, kind, Vector3.UP, u[a], u[b], u[b + 1])
			k.tri(pts[a], pts[b + 1], pts[a + 1], col, kind, Vector3.UP, u[a], u[b + 1], u[a + 1])
