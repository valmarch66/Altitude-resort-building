class_name TownDecor
extends Node3D
## Décor urbain de la station (étape 9, ambiance « grande station alpine ») le long des rues et places
## fixes du village (RoadNetwork) : congères le long des trottoirs, bancs, râteliers à skis, traîneaux,
## sapins illuminés aux carrefours, guirlandes au-dessus de la Grande Rue, fontaine gelée et grand sapin
## sur la place du Front de neige, chapelle à clocher (décor, non constructible) à l'entrée du village.
## Lecture seule de la simulation. Tout est posé sur les bas-côtés (bande déjà interdite à la construction,
## RoadNetwork.blockers) ou hors de la zone constructible : rien ne gêne la construction.
## Rendu : un seul maillage fusionné (1 appel de dessin + 1 par passe d'ombre), matériau partagé des
## bâtiments (BuildingView.shared_material : bois/pierre procéduraux, ampoules qui s'allument le soir).

const BENCH_STEP: float = 30.0       ## pas du mobilier le long des rues principales (m de conception)
const GARLAND_STEP: float = 30.0     ## pas des guirlandes au-dessus de la Grande Rue
const BANK_STEP: float = 3.0         ## pas des congères

var triangle_count: int = 0
var chapel_xz: Vector2 = Vector2.INF   ## position de la chapelle (dégagement forêt/rochers par l'appelant)
var _hf: Heightfield
var _net: RoadNetwork
var _k: float = 1.0
var _mi: MeshInstance3D


func build(hf: Heightfield, net: RoadNetwork, buildable: Rect2) -> void:
	_hf = hf
	_net = net
	_k = hf.scale()
	var k: MeshKit = MeshKit.new()
	for r: Dictionary in net.roads:
		var kind: String = str(r["kind"])
		if kind != RoadNetwork.KIND_SQUARE and kind != RoadNetwork.KIND_RING:
			_banks(k, r)
		if kind == RoadNetwork.KIND_MAIN:
			_street_furniture(k, r, true)
			_garlands(k, r)
		elif kind == RoadNetwork.KIND_STREET:
			_street_furniture(k, r, false)
		elif kind == RoadNetwork.KIND_SQUARE:
			_square(k, r)
	_crossing_firs(k)
	_chapel_spot(buildable)
	if chapel_xz != Vector2.INF:
		_chapel(k, chapel_xz)
	triangle_count = k.tri_count
	_mi = MeshInstance3D.new()
	_mi.name = "TownDecorMesh"
	var mesh: ArrayMesh = k.commit()
	mesh.surface_set_material(0, BuildingView.shared_material())
	_mi.mesh = mesh
	add_child(_mi)


func _ground(p: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, _hf.height_at(p.x, p.y) + lift, p.y)


## Vrai si p est sur une autre route que `self_r` (chaussée + marge).
func _on_other_road(p: Vector2, self_r: Dictionary, margin: float) -> bool:
	for r: Dictionary in _net.roads:
		if r == self_r:
			continue
		var pts: PackedVector2Array = r["points"]
		var hw: float = float(r["width"]) * 0.5 + margin
		for i: int in pts.size() - 1:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])) < hw:
				return true
	return false


## Points régulièrement espacés le long d'une polyligne : [position, direction].
static func _samples(pts: PackedVector2Array, step: float, start: float) -> Array[Array]:
	var out: Array[Array] = []
	var acc: float = start
	for i: int in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		var d: Vector2 = (b - a) / maxf(seg, 0.001)
		while acc < seg:
			out.append([a + d * acc, d])
			acc += step
		acc -= seg
	return out


# --- Congères ------------------------------------------------------------------------------------

## Bourrelets de neige déblayée le long des deux bords de la chaussée, interrompus aux carrefours.
func _banks(k: MeshKit, r: Dictionary) -> void:
	var pts: PackedVector2Array = r["points"]
	var hw: float = float(r["width"]) * 0.5
	var step: float = BANK_STEP * _k
	var ss: Array[Array] = _samples(pts, step, 0.0)
	for side: float in [-1.0, 1.0]:
		var prev: Array = []
		for i: int in ss.size():
			var p: Vector2 = ss[i][0]
			var d: Vector2 = ss[i][1]
			var n: Vector2 = RoadNetwork.right_of(d) * side
			var ok: bool = not _on_other_road(p + n * (hw + 0.5), r, 1.5 * _k) and p.distance_to(_net.ring_center) > _net.ring_radius + 6.0 * _k
			var hgt: float = (0.42 + 0.3 * BuildingKit.h01(i, int(side * 7.0) + 11)) * _k
			var inner: Vector2 = p + n * (hw + 0.15 * _k)
			var crest: Vector2 = p + n * (hw + 0.55 * _k)
			var outer: Vector2 = p + n * (hw + 1.05 * _k)
			var cur: Array = [_ground(inner, 0.12), _ground(crest, hgt), _ground(outer, -0.05), ok]
			if not prev.is_empty() and bool(prev[3]) and ok:
				var sh: float = 0.97 + 0.03 * BuildingKit.h01(i, 5)
				var c_in: Color = BuildingKit.SNOW * Color(0.93, 0.95, 1.0) * sh
				k.quad(prev[0], cur[0], cur[1], prev[1], c_in, MeshKit.KIND_SNOW, Vector3(-n.x, 1.0, -n.y))
				k.quad(prev[1], cur[1], cur[2], prev[2], BuildingKit.SNOW * sh, MeshKit.KIND_SNOW, Vector3(n.x, 1.0, n.y))
			prev = cur


# --- Mobilier ------------------------------------------------------------------------------------

## Bancs, râteliers à skis et traîneaux sur les bas-côtés, en alternance, à l'écart des lampadaires.
func _street_furniture(k: MeshKit, r: Dictionary, main_street: bool) -> void:
	var pts: PackedVector2Array = r["points"]
	var hw: float = float(r["width"]) * 0.5
	var step: float = BENCH_STEP * _k * (1.0 if main_street else 1.6)
	var ss: Array[Array] = _samples(pts, step, step * 0.5 + 7.0 * _k)
	for i: int in ss.size():
		var p: Vector2 = ss[i][0]
		var d: Vector2 = ss[i][1]
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var n: Vector2 = RoadNetwork.right_of(d) * side
		var at2: Vector2 = p + n * (hw + 0.75 * _k)
		if _on_other_road(at2, r, 2.0 * _k) or at2.distance_to(_net.ring_center) < _net.ring_radius + 10.0 * _k or _near_lamp(at2, 3.0 * _k):
			continue
		var at: Vector3 = _ground(at2, 0.1)
		# Lacet : dossier vers l'extérieur, assise tournée vers la rue.
		var yaw: float = atan2(-n.x, -n.y)
		match (i + (0 if main_street else 1)) % 3:
			0:
				TourismModels.bench(k, at, yaw)
			1:
				BuildingKit.ski_rack(k, at, 2.2 * _k, i * 13 + 5, yaw + PI * 0.5)
			_:
				_sledge(k, at, yaw + PI * 0.5, i)


func _near_lamp(p: Vector2, r: float) -> bool:
	for q: Vector2 in _net.lamps:
		if q.distance_to(p) < r:
			return true
	return false


## Traîneau de bois à patins cintrés, couverture rouge (ou crème) pliée sur l'assise.
func _sledge(k: MeshKit, at: Vector3, yaw: float, seed_value: int) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	for sx: float in [-0.32, 0.32]:
		k.box(Vector3(sx, 0.05, 0.0), Vector3(0.03, 0.04, 0.75), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
		k.box(Vector3(sx, 0.18, 0.78), Vector3(0.03, 0.14, 0.03), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
		k.box(Vector3(sx, 0.22, -0.2), Vector3(0.04, 0.12, 0.04), BuildingKit.WOOD_DARK, BuildingKit.KIND_WOOD)
	k.box(Vector3(0.0, 0.36, -0.05), Vector3(0.38, 0.04, 0.62), BuildingKit.WOOD, BuildingKit.KIND_WOOD)
	k.box(Vector3(0.0, 0.62, -0.62), Vector3(0.38, 0.24, 0.04), BuildingKit.WOOD, BuildingKit.KIND_WOOD)
	var blanket: Color = BuildingKit.RED if seed_value % 2 == 0 else BuildingKit.CREAM
	k.box(Vector3(0.0, 0.43, 0.05), Vector3(0.34, 0.04, 0.4), blanket)
	k.xform = saved


## Guirlandes lumineuses tendues au-dessus de la Grande Rue entre deux mâts de fonte.
func _garlands(k: MeshKit, r: Dictionary) -> void:
	var pts: PackedVector2Array = r["points"]
	var hw: float = float(r["width"]) * 0.5 + 0.9 * _k
	var step: float = GARLAND_STEP * _k
	for s: Array in _samples(pts, step, 15.0 * _k):
		var p: Vector2 = s[0]
		var n: Vector2 = RoadNetwork.right_of(s[1])
		if p.distance_to(_net.ring_center) < _net.ring_radius + 12.0 * _k or _on_other_road(p, r, 3.0 * _k):
			continue
		var tops: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			var q: Vector2 = p + n * hw * side
			var base: Vector3 = _ground(q)
			var hgt: float = 6.2 * _k
			k.box(base + Vector3(0, 0.25, 0), Vector3(0.18, 0.25, 0.18), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
			k.box(base + Vector3(0, hgt * 0.5, 0), Vector3(0.07, hgt * 0.5, 0.07), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
			BuildingKit.bulb(k, base + Vector3(0, hgt + 0.12, 0), 0.14, Color(0.78, 0.62, 0.3), BuildingKit.KIND_METAL)
			tops.append(base + Vector3(0, hgt - 0.1, 0))
		var span: float = tops[0].distance_to(tops[1])
		BuildingKit.string_lights(k, tops[0], tops[1], 0.9 * _k, maxi(6, int(span / 0.9)))
		# Deuxième rang festonné, plus bas, en bulbes rouges et or.
		var lo0: Vector3 = tops[0] - Vector3(0, 0.6, 0)
		var lo1: Vector3 = tops[1] - Vector3(0, 0.6, 0)
		var cnt: int = maxi(5, int(span / 1.6))
		for i: int in cnt:
			var t: float = (i + 0.5) / cnt
			var q3: Vector3 = lo0.lerp(lo1, t) - Vector3.UP * 1.4 * _k * 4.0 * t * (1.0 - t)
			BuildingKit.bulb(k, q3, 0.16, BuildingKit.RED if i % 2 == 0 else Color(0.95, 0.76, 0.32), BuildingKit.KIND_BULB)


## Sapins illuminés aux angles des carrefours de la Grande Rue (hors chaussée et bas-côtés).
func _crossing_firs(k: MeshKit) -> void:
	var main: Dictionary = {}
	for r: Dictionary in _net.roads:
		if str(r["kind"]) == RoadNetwork.KIND_MAIN:
			main = r
	if main.is_empty():
		return
	var mx: float = (main["points"] as PackedVector2Array)[0].x
	var hw: float = float(main["width"]) * 0.5
	var i: int = 0
	for r: Dictionary in _net.roads:
		if str(r["kind"]) != RoadNetwork.KIND_STREET:
			continue
		var pts: PackedVector2Array = r["points"]
		if pts.size() < 3:
			continue
		var cz: float = pts[1].y
		var shw: float = float(r["width"]) * 0.5
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var p: Vector2 = Vector2(mx + sx * (hw + 1.6 * _k), cz + sz * (shw + 1.6 * _k))
				TourismModels.fir(k, _ground(p), 3.6 * _k + BuildingKit.h01(i, 3) * 0.8, 2, i * 7 + 3)
				i += 1


# --- Place du Front de neige ---------------------------------------------------------------------

func _square(k: MeshKit, r: Dictionary) -> void:
	var pts: PackedVector2Array = r["points"]
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[pts.size() - 1]
	var c: Vector2 = (a + b) * 0.5
	var along: Vector2 = (b - a).normalized()
	_fountain(k, _ground(c - along * a.distance_to(b) * 0.3))
	var tree_at: Vector3 = _ground(c + along * a.distance_to(b) * 0.3)
	TourismModels.fir(k, tree_at, 9.0 * _k, 3, 77)
	# Couronne de bancs autour du grand sapin.
	for j: int in 4:
		var ang: float = TAU * (j + 0.5) / 4.0
		var off: Vector3 = Vector3(cos(ang), 0.0, sin(ang)) * 4.6 * _k
		TourismModels.bench(k, _ground(Vector2(tree_at.x + off.x, tree_at.z + off.z), 0.05), atan2(off.x, off.z) + PI)


## Fontaine de pierre gelée : bassin octogonal, glace, colonne et vasque, chandelles de glace.
func _fountain(k: MeshKit, at: Vector3) -> void:
	var segs: int = 8
	var r0: float = 2.4 * _k
	var r1: float = 2.05 * _k
	var h: float = 0.65
	for i: int in segs:
		var a0: float = TAU * i / segs + PI / segs
		var a1: float = TAU * (i + 1) / segs + PI / segs
		var o0: Vector3 = at + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var o1: Vector3 = at + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
		var i0: Vector3 = at + Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
		var i1: Vector3 = at + Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
		var up: Vector3 = Vector3(0.0, h, 0.0)
		var out: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		var stone: Color = MeshKit.jitter(BuildingKit.STONE, i * 31, 0.06)
		k.quad(o0, o1, o1 + up, o0 + up, stone, BuildingKit.KIND_STONE, out)
		k.quad(i0 + up * 0.7, i1 + up * 0.7, i1 + up, i0 + up, stone * 0.9, BuildingKit.KIND_STONE, -out)
		k.quad(o0 + up, o1 + up, i1 + up, i0 + up, BuildingKit.SNOW, MeshKit.KIND_SNOW, Vector3.UP)
		k.tri(at + up * 0.7, i0 + up * 0.7, i1 + up * 0.7, BuildingKit.ICE, BuildingKit.KIND_METAL, Vector3.UP)
	# Colonne, vasque et pommeau.
	k.box(at + Vector3(0, 1.0, 0), Vector3(0.22, 0.7, 0.22), BuildingKit.STONE_DARK, BuildingKit.KIND_STONE)
	k.box(at + Vector3(0, 1.75, 0), Vector3(0.75, 0.12, 0.75), BuildingKit.STONE, BuildingKit.KIND_STONE)
	k.box(at + Vector3(0, 1.9, 0), Vector3(0.65, 0.05, 0.65), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	BuildingKit.bulb(k, at + Vector3(0, 2.25, 0), 0.22, BuildingKit.STONE_DARK, BuildingKit.KIND_STONE)
	# Chandelles de glace sous la vasque.
	for j: int in 8:
		var a: float = TAU * j / 8.0
		var p: Vector3 = at + Vector3(cos(a) * 0.7, 1.63, sin(a) * 0.7)
		var l: float = 0.35 + BuildingKit.h01(j, 41) * 0.5
		var t: Vector3 = Vector3(-sin(a), 0.0, cos(a)) * 0.07
		k.tri(p - t, p + t, p + Vector3(0, -l, 0), Color(0.86, 0.93, 0.98), MeshKit.KIND_SNOW, Vector3(cos(a), 0.0, sin(a)))


# --- Chapelle ------------------------------------------------------------------------------------

## Emplacement : hors de la zone constructible, près de la route d'accès (côté gauche en montant),
## au premier point assez plat et dégagé des routes.
func _chapel_spot(buildable: Rect2) -> void:
	var acc: PackedVector2Array = _net.access_points()
	if acc.size() < 2:
		return
	var zone: Rect2 = buildable.grow(10.0 * _k)
	for t: float in [0.45, 0.35, 0.55, 0.25, 0.65, 0.75]:
		var i: int = clampi(int(t * (acc.size() - 1)), 0, acc.size() - 2)
		var p: Vector2 = acc[i].lerp(acc[i + 1], fmod(t * (acc.size() - 1), 1.0))
		var d: Vector2 = (acc[i + 1] - acc[i]).normalized()
		for side: float in [-1.0, 1.0]:
			for dist: float in [20.0, 26.0]:
				var q: Vector2 = p + RoadNetwork.right_of(d) * side * dist * _k
				if zone.has_point(q) or _net.distance_to_road(q) < 15.0 * _k or _hf.slope_deg(q.x, q.y) > 12.0:
					continue
				if q.distance_to(_net.sign_pos) < 18.0 * _k:
					continue
				chapel_xz = q
				return


## Chapelle de montagne : nef en pierre crépie, toit pentu en lauzes enneigé, clocher carré à bulbe
## (cuivre patiné), porche en bois. Façade vers la route.
func _chapel(k: MeshKit, xz: Vector2) -> void:
	var y: float = _hf.height_at(xz.x, xz.y)
	var lo: float = y
	for o: Vector2 in [Vector2(-7, -9), Vector2(7, -9), Vector2(-7, 9), Vector2(7, 9)]:
		lo = minf(lo, _hf.height_at(xz.x + o.x * _k, xz.y + o.y * _k))
	var to_road: Vector2 = _net.nearest_on_road(xz)[0] - xz if _net.nearest_on_road(xz).size() > 0 else Vector2(0, 1)
	var yaw: float = atan2(to_road.x, to_road.y)
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * _k), Vector3(xz.x, y + 0.05, xz.y))
	var foundation: float = (y - lo) / _k + 0.4
	var w: float = 7.0
	var d: float = 11.0
	var eave: float = 5.2
	BuildingKit.pad(k, w + 3.0, d + 3.0, 0.0, foundation, BuildingKit.TRODDEN)
	BuildingKit.plinth(k, w, d, 0.8, foundation, 917)
	for wl: Array in BuildingKit.walls(w, d):
		k.wall_rect(wl[0], wl[1], wl[2], 0.0, 0.8, wl[3], eave, 0.0, Color(0.93, 0.90, 0.84), BuildingKit.KIND_STUCCO)
	# Pignon crépi et toit pentu.
	var rise: float = BuildingKit.rise_of(w) * 1.35
	var ws: Array[Array] = BuildingKit.walls(w, d)
	for wi: int in [0, 2]:
		var o: Vector3 = ws[wi][0]
		var r: Vector3 = ws[wi][1]
		var n: Vector3 = ws[wi][2]
		k.tri(o + Vector3.UP * eave, o + r * w + Vector3.UP * eave, o + r * (w * 0.5) + Vector3.UP * (eave + rise), Color(0.92, 0.89, 0.83), BuildingKit.KIND_STUCCO, n)
	var xe: float = w * 0.5 + 0.7
	var zg: float = d * 0.5 + 0.6
	var tp: float = rise / (w * 0.5)
	for s: float in [-1.0, 1.0]:
		var ye: float = eave + rise - xe * tp
		var a: Vector3 = Vector3(0.0, eave + rise + 0.1, -zg)
		var b: Vector3 = Vector3(s * xe, ye, -zg)
		var c: Vector3 = Vector3(s * xe, ye, zg)
		var e: Vector3 = Vector3(0.0, eave + rise + 0.1, zg)
		k.quad(a, b, c, e, BuildingKit.ROOF_WOOD * 0.75, BuildingKit.KIND_WOOD, Vector3(s * tp, -1.0, 0.0))
		var up: Vector3 = Vector3(0.0, 0.32, 0.0)
		k.quad(a + up, b + up, c + up, e + up, Color(0.40, 0.40, 0.43), BuildingKit.KIND_SLATE, Vector3(s * tp, 1.0, 0.0))
		k.quad(b, c, c + up, b + up, BuildingKit.TIMBER, BuildingKit.KIND_WOOD, Vector3(s, 0.0, 0.0))
		# Neige : couvre le haut du pan, la lauze reste visible en bas.
		var sn: Vector3 = Vector3(0.0, 0.62, 0.0)
		var bm: Vector3 = a.lerp(b, 0.72)
		var cm: Vector3 = e.lerp(c, 0.72)
		k.quad(a + sn, bm + sn, cm + sn, e + sn, BuildingKit.SNOW, MeshKit.KIND_SNOW, Vector3(s * tp, 1.0, 0.0))
		k.quad(bm + up, cm + up, cm + sn, bm + sn, BuildingKit.SNOW * 0.95, MeshKit.KIND_SNOW, Vector3(s, 0.4, 0.0))
	for zz: float in [-zg, zg]:
		var nz: Vector3 = Vector3(0.0, 0.0, signf(zz))
		for s2: float in [-1.0, 1.0]:
			k.quad(Vector3(0.0, eave + rise + 0.1, zz), Vector3(s2 * xe, eave + rise - xe * tp, zz),
					Vector3(s2 * xe, eave + rise - xe * tp + 0.62, zz), Vector3(0.0, eave + rise + 0.72, zz), BuildingKit.TIMBER, BuildingKit.KIND_WOOD, nz)
	# Fenêtres en plein cintre (simplifiées : hautes et étroites), porte de bois sous porche.
	for wi2: int in [1, 3]:
		for u: float in [2.5, 5.5, 8.5]:
			BuildingKit.window(k, ws[wi2][0], ws[wi2][1], ws[wi2][2], u, 2.0, 0.7, 2.0)
	var fw: Array = ws[0]
	BuildingKit.door(k, fw[0], fw[1], fw[2], w * 0.5, 0.8, false)
	BuildingKit.window(k, fw[0], fw[1], fw[2], w * 0.5, eave + 0.6, 0.9, 0.9)
	k.box(Vector3(0.0, 3.4, d * 0.5 + 1.0), Vector3(1.4, 0.08, 1.0), BuildingKit.WOOD_DARK, BuildingKit.KIND_WOOD)
	k.box(Vector3(0.0, 3.52, d * 0.5 + 1.0), Vector3(1.35, 0.06, 0.95), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	for sx: float in [-1.2, 1.2]:
		k.box(Vector3(sx, 1.7, d * 0.5 + 1.8), Vector3(0.1, 1.7, 0.1), BuildingKit.WOOD_DARK, BuildingKit.KIND_WOOD)
	# Clocher carré à l'arrière : fût de pierre, chambre des cloches, bulbe et flèche.
	var tz: float = -d * 0.5 + 0.2
	var tw: float = 1.7
	var t_top: float = eave + rise + 3.6
	k.xform = k.xform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, tz))
	BuildingKit.plinth(k, tw * 2.0, tw * 2.0, t_top - 2.4, foundation, 919)
	k.box(Vector3(0.0, t_top - 1.2, 0.0), Vector3(tw, 1.2, tw), Color(0.92, 0.89, 0.83), BuildingKit.KIND_STUCCO)
	for f: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		var c2: Vector3 = Vector3(0.0, t_top - 1.15, 0.0) + f * (tw + 0.02)
		var side2: Vector3 = Vector3(-f.z, 0.0, f.x) * 0.38
		k.quad(c2 - side2 - Vector3.UP * 0.7, c2 + side2 - Vector3.UP * 0.7, c2 + side2 + Vector3.UP * 0.7, c2 - side2 + Vector3.UP * 0.7, BuildingKit.METAL_DARK * 0.6, MeshKit.KIND_PLAIN, f)
	k.box(Vector3(0.0, t_top + 0.1, 0.0), Vector3(tw + 0.25, 0.12, tw + 0.25), BuildingKit.STONE_DARK, BuildingKit.KIND_STONE)
	# Bulbe : deux anneaux octogonaux (renflement puis étranglement) + flèche dorée.
	var copper: Color = Color(0.36, 0.52, 0.46)
	var rings: Array[Vector2] = [Vector2(tw + 0.15, t_top + 0.22), Vector2(tw * 1.25, t_top + 1.2), Vector2(tw * 0.55, t_top + 2.3),
			Vector2(0.28, t_top + 2.75), Vector2(0.45, t_top + 3.1), Vector2(0.06, t_top + 4.3)]
	for ri: int in rings.size() - 1:
		for j: int in 8:
			var a0: float = TAU * j / 8.0
			var a1: float = TAU * (j + 1) / 8.0
			var lo2: Vector2 = rings[ri]
			var hi2: Vector2 = rings[ri + 1]
			var p0: Vector3 = Vector3(cos(a0) * lo2.x, lo2.y, sin(a0) * lo2.x)
			var p1: Vector3 = Vector3(cos(a1) * lo2.x, lo2.y, sin(a1) * lo2.x)
			var q0: Vector3 = Vector3(cos(a0) * hi2.x, hi2.y, sin(a0) * hi2.x)
			var q1: Vector3 = Vector3(cos(a1) * hi2.x, hi2.y, sin(a1) * hi2.x)
			var out2: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0.3, sin((a0 + a1) * 0.5))
			var cc: Color = (Color(0.80, 0.64, 0.30) if ri >= 3 else copper) * (0.93 if j % 2 == 0 else 1.0)
			var kind: float = BuildingKit.KIND_METAL
			if ri == 1:
				# Calotte de neige sur le haut du renflement.
				cc = BuildingKit.SNOW
				kind = MeshKit.KIND_SNOW
			k.quad(p0, p1, q1, q0, cc, kind, out2)
	k.xform = saved
