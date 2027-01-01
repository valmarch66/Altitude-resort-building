class_name StreetProps
extends Node3D
## Vie des rues du Hameau : bancs, corbeilles, bacs de conifères, panneaux, guirlandes d'avenue, chiens et badauds arrêtés.
## Tout est tiré de la position du tronçon : le décor ne change pas d'une partie à l'autre et n'est jamais sauvegardé.

const FULL: Array[String] = ["banc", "poubelle", "bac", "panneau", "passage", "guirlande", "chien"]
## Décor de charme (tools/blender/charme.py), dans les jardins, devant les commerces et sur les terrains encore libres.
const CHARM: Array[String] = ["traineau", "brasero", "tonneaux", "fontaine", "bucher", "boules"]
const WINTER: Array[String] = ["guirlande", "traineau", "boules", "brasero"]

var idle: Array[Array] = []     ## badauds : [position, direction regardée, modèle, tenue]
var _mm: Dictionary = {}


static func _h(e: int, k: int) -> float:
	return float(SimRng.hash2(e, k, 4343) % 1000) / 1000.0


static func _yaw(f: Vector2) -> Basis:
	return Basis(Vector3.UP, atan2(f.x, f.y))


static func _at(p: Vector2, lift: float = CityRoads.L_SIDE) -> Vector3:
	return Vector3(p.x, Terrain.height(p.x, p.y) + lift, p.y)


func rebuild(c: City, kit: Material, tree: Material, houses: Array[Building] = [] as Array[Building]) -> void:
	idle.clear()
	var xf: Dictionary = {}
	for m: String in FULL + CHARM:
		xf[m] = [] as Array[Transform3D]
	var bush: Array[Transform3D] = []
	for key: Variant in c.roads:
		var e: int = int(key)
		var ends: Array[Vector2i] = City.edge_ends(e)
		var a: Vector2 = City.node_pos(ends[0].x, ends[0].y)
		var b: Vector2 = City.node_pos(ends[1].x, ends[1].y)
		var d: Vector2 = (b - a).normalized()
		var n: Vector2 = Vector2(-d.y, d.x)
		var w: Vector2 = CityRoads._hw(c, e)
		var avenue: bool = c.is_avenue(e)
		var town: int = 0
		for side: float in [-1.0, 1.0]:
			if not CityRoads._built(c, e, side):
				continue
			town += 1
			var o: Vector2 = n * side
			var sd: int = 0 if side < 0.0 else 50
			var h: float = _h(e, sd)
			var p: Vector2 = a.lerp(b, 0.36) + o * (w.y - 0.42)
			var face: Basis = _yaw(-o)
			if h < 0.42:
				(xf["banc"] as Array[Transform3D]).append(Transform3D(face.scaled(Vector3.ONE * 1.12), _at(p)))
				(xf["poubelle"] as Array[Transform3D]).append(Transform3D(face, _at(p + d * 1.55)))
				if h < 0.16:
					# Une promenade qui s'arrête : quelqu'un debout, son chien assis devant le banc.
					idle.append([_at(p - d * 1.7 - o * 0.25), d, 4 if h < 0.08 else 0, int(h * 900.0)])
					(xf["chien"] as Array[Transform3D]).append(Transform3D(_yaw((-o + d).normalized()).scaled(Vector3.ONE * 1.1), _at(p - d * 0.95 - o * 0.55)))
			elif h < 0.72 or avenue:
				for t: float in ([-1.2, 1.2] as Array[float] if avenue else [0.0] as Array[float]):
					var q: Vector2 = p + d * t
					(xf["bac"] as Array[Transform3D]).append(Transform3D(face, _at(q)))
					bush.append(Transform3D(Basis(Vector3.UP, h * 9.0 + t).scaled(Vector3(0.62, 1.15, 0.62)), _at(q, CityRoads.L_SIDE + 0.55)))
			var h2: float = _h(e, sd + 7)
			if h2 < 0.30:
				# Deux voisins en conversation, parfois trois.
				var m0: Vector2 = a.lerp(b, 0.62) + o * (w.y - 0.95)
				idle.append([_at(m0 - d * 0.52), (d + o * 0.2).normalized(), 1, int(h2 * 3000.0)])
				idle.append([_at(m0 + d * 0.52), (-d + o * 0.1).normalized(), 4, int(h2 * 3000.0) + 5])
				if h2 < 0.12:
					idle.append([_at(m0 + o * 0.62), -o, 3, int(h2 * 3000.0) + 8])
		for z: int in 2:
			# Panneau à droite du conducteur qui arrive au passage piéton.
			if CityRoads.crossing(c, ends[z]):
				var go: Vector2 = -d if z == 0 else d
				var at: Vector2 = (a if z == 0 else b) - go * 11.2 + Vector2(-go.y, go.x) * (w.x + 0.45)
				(xf["passage"] as Array[Transform3D]).append(Transform3D(_yaw(-go), _at(at)))
		if town == 2 and avenue:
			(xf["guirlande"] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, atan2(-n.y, n.x)) * Basis.from_scale(Vector3((w.y - 0.6) * 2.0 / 15.0, 0.62, 1.0)), _at(a.lerp(b, 0.5), CityRoads.L_SIDE + 4.95)))
	var seen: Dictionary = {}
	for key2: Variant in c.roads:
		for nd: Vector2i in City.edge_ends(int(key2)):
			if seen.has(nd) or not CityRoads.crossing(c, nd):
				continue
			seen[nd] = true
			if _h(nd.x * 100 + nd.y, 90) < 0.5:
				var hw: Vector2 = CityRoads.node_hw(c, nd)
				var cp: Vector2 = City.node_pos(nd.x, nd.y) + Vector2(1.0, 1.0) * (hw.y + 0.5)
				(xf["panneau"] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, float(nd.x)), _at(cp, 0.2)))
	for hb: Building in houses:
		_garden(c, hb, xf)
	for p2: int in City.NX * City.NZ:
		_clearing(c, p2, xf)
	var hue: float = float(CivicLook.row("marche"))
	for m3: String in CHARM:
		_fill(m3, m3, xf[m3] as Array[Transform3D], kit, hue)
	for m2: String in FULL:
		_fill(m2, m2, xf[m2] as Array[Transform3D], kit, 29.0 if m2 == "passage" else (24.0 if m2 == "chien" else 0.0))
	_fill("bush", "buisson", bush, tree, 0.0)


## Devant la maison, sous l'avant-toit : bûches, traîneau, fontaine ou sapin décoré ; tonneaux et brasero chez les hôteliers.
func _garden(c: City, b: Building, xf: Dictionary) -> void:
	if not VillageLife.has_yard(b) or Promo.is_wide(b):
		return
	var f: PlotFit.Fit = PlotFit.of(c, b)
	var depth: float = f.plot.end.y - f.foot.end.y
	var h: float = VillageLife.coin(b, 71)
	var half: float = minf(f.foot.size.x * 0.5 - 1.6, 6.0)
	if depth < 1.3 or half < 2.4:
		return
	var side: float = -1.0 if h < 0.5 else 1.0
	if f.lane != 0.0:
		side = -f.lane
	var mid: float = f.foot.get_center().x
	var pick: String = ""
	var z: float = f.foot.end.y + 0.15
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		pick = "bucher" if h < 0.40 or depth < 2.6 else ("traineau" if h < 0.62 else ("fontaine" if h < 0.78 else ("boules" if h < 0.94 else "")))
	else:
		pick = "tonneaux" if h < 0.55 or depth < 3.2 else ("brasero" if h < 0.80 else "boules")
	if pick == "":
		return
	if pick != "bucher":
		z = f.foot.end.y + depth * 0.5
	var turn: float = {"traineau": 1.15 * side, "bucher": 0.0}.get(pick, 0.0) as float
	_put(xf, pick, f, Vector2(mid + side * half, z), turn)


func _put(xf: Dictionary, m: String, f: PlotFit.Fit, l: Vector2, turn: float) -> void:
	var w: Vector2 = f.at + PlotFit._to_world(l, f.rot)
	(xf[m] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, deg_to_rad(f.rot) + turn), _at(w, 0.02)))


## Terrain encore libre au bord d'une rue habitée : une petite halte au lieu d'un vide. Elle disparaît dès qu'on y bâtit.
func _clearing(c: City, p: int, xf: Dictionary) -> void:
	if not c.is_empty(p) or not c.civic_at(p).is_empty():
		return
	var h: float = _h(p, 400)
	if h > 0.62:
		return
	var e: Array[int] = City.parcel_edges(p)
	var m: Array[float] = PlotFit.margins(c, p)
	var half: float = City.CELL * 0.5
	for s: int in 4:
		if not c.roads.has(e[s]) or not CityRoads._built(c, e[s], 1.0 if s % 2 == 0 else -1.0) and not CityRoads._built(c, e[s], -1.0 if s % 2 == 0 else 1.0):
			continue
		var out: Vector2 = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)][s] as Vector2
		var along: Vector2 = Vector2(-out.y, out.x)
		var at: Vector2 = City.center(p) + out * (half - m[s] - 2.2)
		var what: String = ["fontaine", "traineau", "boules", "brasero"][int(h * 100.0) % 4]
		(xf[what] as Array[Transform3D]).append(Transform3D(_yaw(out) if what != "traineau" else _yaw(along), _at(at, 0.02)))
		for k: float in [-3.1, 3.1]:
			(xf["banc"] as Array[Transform3D]).append(Transform3D(_yaw((out - along * signf(k) * 0.45).normalized()).scaled(Vector3.ONE * 1.12), _at(at + along * k, 0.02)))
		return


func _fill(key: String, model: String, list: Array[Transform3D], mat: Material, row: float) -> void:
	var mi: MultiMeshInstance3D = _mm.get(key, null) as MultiMeshInstance3D
	if mi == null:
		if list.is_empty():
			return
		mi = MultiMeshInstance3D.new()
		var fresh: MultiMesh = MultiMesh.new()
		fresh.transform_format = MultiMesh.TRANSFORM_3D
		fresh.use_colors = true
		fresh.use_custom_data = true
		fresh.mesh = KitMesh.build(model) if key == "bush" else KitField.mesh_of(model)
		mi.multimesh = fresh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if key in ["guirlande", "passage"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.visibility_range_end = 420.0
		add_child(mi)
		_mm[key] = mi
	var mm: MultiMesh = mi.multimesh
	mm.instance_count = list.size()
	for i: int in list.size():
		mm.set_instance_transform(i, list[i])
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(row, 0.0, 0.0, 0.0))


## Décor d'hiver : seulement quand la neige est là.
func season(summer: float) -> void:
	for k: String in WINTER:
		if _mm.has(k):
			(_mm[k] as MultiMeshInstance3D).visible = summer < 0.5
