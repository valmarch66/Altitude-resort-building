class_name RoadNetwork
extends RefCounted
## Réseau routier fixe du village (simulation pure, déterministe, dérivé du relief : rien à sauvegarder).
##
## Plan (mètres de conception, décalages depuis Heightfield.VILLAGE_CENTER, ×scale()) :
## - route d'accès : arrive du bord avant de la carte (la vallée, en bas à droite de l'écran) et rejoint
##   le rond-point par une longue courbe ; panneau d'entrée « Altitude 1 450 m » au bord ;
## - rond-point au sud du village (centre ROUNDABOUT, rayon RING_RADIUS) ;
## - Grande Rue : du rond-point au front de neige (nord), place du front de neige au bout ;
## - deux rues transversales (Avenue des Chalets, Rue du Front) qui découpent les îlots ;
## - Allée des Parkings : le long du bord sud, de part et d'autre du rond-point.
## Les axes sont aimantés à la grille des bâtiments (6 m) : les façades s'alignent sur les rues.
##
## Usages : obstacles des bâtiments (blockers), dégagement de la forêt (clear_rects), routage des
## voitures (route_from_entry / route_to_exit : plus court chemin, rond-point à sens unique).

const SIGN_TEXT: String = "ALTITUDE\n1 450 m"
const KIND_ACCESS: String = "access"
const KIND_MAIN: String = "main"
const KIND_STREET: String = "street"
const KIND_RING: String = "ring"
const KIND_SQUARE: String = "square"

const ACCESS_W: float = 7.5
const MAIN_W: float = 7.5
const STREET_W: float = 6.5
const RING_W: float = 7.0
const SQUARE_W: float = 14.0
const RING_RADIUS: float = 11.0
const SHOULDER: float = 1.0          ## marge libre de chaque côté (trottoir, talus de neige)
const LANE_OFFSET: float = 1.8       ## voitures : décalage à droite de l'axe (circulation à droite)

const ROUNDABOUT: Vector2 = Vector2(0.0, 144.0)
const MAIN_TOP: float = -96.0
const AVENUE_Z: float = 42.0
const FRONT_Z: float = -66.0
const SQUARE_Z: float = -104.0

## Routes : Array de {"points": PackedVector2Array, "width": float, "kind": String, "name": String}.
var roads: Array[Dictionary] = []
var ring_center: Vector2 = Vector2.ZERO
var ring_radius: float = RING_RADIUS
## Point d'apparition des voitures (bord de carte) et sens d'arrivée (unitaire).
var entry_point: Vector2 = Vector2.ZERO
var sign_pos: Vector2 = Vector2.ZERO
var sign_facing: Vector2 = Vector2.ZERO
## Lampadaires (xz) le long de la route d'accès et de la Grande Rue.
var lamps: PackedVector2Array = PackedVector2Array()

var _k: float = 1.0
var _origin: Vector2 = Vector2.ZERO
# Graphe : nœuds (xz) et arcs orientés (from -> Array de [to, longueur]).
var _nodes: PackedVector2Array = PackedVector2Array()
var _adj: Array[Array] = []
var _entry_node: int = -1
## Arcs « garables » (hors rond-point) : paires de nœuds, pour rattacher un parking à la route.
var _edges: Array[Vector2i] = []
var _blocker_cache: Array = []


func _init(hf: Heightfield) -> void:
	_k = hf.scale()
	_origin = Heightfield.VILLAGE_CENTER * _k
	var s: float = hf.world_size()
	ring_center = _p(ROUNDABOUT.x, ROUNDABOUT.y)
	ring_radius = RING_RADIUS * _k
	# Route d'accès : depuis le bord avant (z = taille de la carte), en courbe vers le rond-point.
	var access_d: Array[Vector2] = [Vector2(150.0, 262.0), Vector2(108.0, 236.0), Vector2(68.0, 213.0),
			Vector2(36.0, 192.0), Vector2(14.0, 168.0)]
	var access: PackedVector2Array = PackedVector2Array()
	for d: Vector2 in access_d:
		var p: Vector2 = _origin + d * _k
		p.y = minf(p.y, s - 1.0)
		access.append(p)
	var a_last: Vector2 = access[access.size() - 1]
	var a_dir: Vector2 = (a_last - ring_center).normalized()
	access.append(ring_center + a_dir * ring_radius)
	entry_point = access[0]
	# Rond-point : angles réguliers + points de raccordement exacts.
	var attach: Array[float] = [atan2(a_dir.y, a_dir.x), -PI * 0.5, PI, 0.0]
	var ring: PackedVector2Array = _ring_points(attach)
	var top: Vector2 = ring_center + Vector2(0.0, -ring_radius)
	var avenue_z: float = _p(0.0, AVENUE_Z).y
	var front_z: float = _p(0.0, FRONT_Z).y
	var main_top: Vector2 = _p(0.0, MAIN_TOP)
	var mx: float = ring_center.x
	roads.append({"points": access, "width": ACCESS_W * _k, "kind": KIND_ACCESS, "name": "Route de la vallée"})
	roads.append({"points": ring, "width": RING_W * _k, "kind": KIND_RING, "name": "Rond-point"})
	roads.append({"points": PackedVector2Array([top, Vector2(mx, avenue_z), Vector2(mx, front_z), main_top]),
			"width": MAIN_W * _k, "kind": KIND_MAIN, "name": "Grande Rue"})
	roads.append({"points": PackedVector2Array([_p(-234.0, AVENUE_Z), Vector2(mx, avenue_z), _p(234.0, AVENUE_Z)]),
			"width": STREET_W * _k, "kind": KIND_STREET, "name": "Avenue des Chalets"})
	roads.append({"points": PackedVector2Array([_p(-180.0, FRONT_Z), Vector2(mx, front_z), _p(180.0, FRONT_Z)]),
			"width": STREET_W * _k, "kind": KIND_STREET, "name": "Rue du Front"})
	roads.append({"points": PackedVector2Array([_p(-222.0, ROUNDABOUT.y), ring_center + Vector2(-ring_radius, 0.0)]),
			"width": STREET_W * _k, "kind": KIND_STREET, "name": "Allée des Parkings"})
	roads.append({"points": PackedVector2Array([ring_center + Vector2(ring_radius, 0.0), _p(150.0, ROUNDABOUT.y)]),
			"width": STREET_W * _k, "kind": KIND_STREET, "name": "Allée des Parkings"})
	roads.append({"points": PackedVector2Array([_p(-36.0, SQUARE_Z), _p(36.0, SQUARE_Z)]),
			"width": SQUARE_W * _k, "kind": KIND_SQUARE, "name": "Place du Front de neige"})
	# Panneau d'entrée : à droite de la route, une trentaine de mètres après le bord de la carte.
	var d0: Vector2 = (access[1] - access[0]).normalized()
	var at: Vector2 = access[0] + d0 * 34.0 * _k
	sign_pos = at + right_of(d0) * (ACCESS_W * 0.5 + 3.5) * _k
	sign_facing = -d0
	_place_lamps()
	_build_graph()


## Point de conception (décalage depuis le centre du village) → monde, aimanté à la grille de 6 m.
func _p(dx: float, dz: float) -> Vector2:
	var w: Vector2 = _origin + Vector2(dx, dz) * _k
	var g: float = BuildingCatalog.GRID
	return Vector2(round(w.x / g) * g, round(w.y / g) * g)


## Normale « à droite » d'une direction xz (circulation à droite ; z vers le bas de l'écran).
static func right_of(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


func _ring_points(attach: Array[float]) -> PackedVector2Array:
	var angles: Array[float] = []
	for i: int in 16:
		angles.append(-PI + TAU * float(i) / 16.0)
	for a: float in attach:
		var aa: float = wrapf(a, -PI, PI)
		var dup: bool = false
		for j: int in angles.size():
			if absf(angle_difference(angles[j], aa)) < 0.12:
				angles[j] = aa
				dup = true
				break
		if not dup:
			angles.append(aa)
	angles.sort()
	var out: PackedVector2Array = PackedVector2Array()
	for a: float in angles:
		out.append(ring_center + Vector2(cos(a), sin(a)) * ring_radius)
	out.append(out[0])  # boucle fermée
	return out


func _place_lamps() -> void:
	lamps.clear()
	for r: Dictionary in roads:
		var kind: String = str(r["kind"])
		if kind != KIND_ACCESS and kind != KIND_MAIN:
			continue
		var pts: PackedVector2Array = r["points"]
		var off: float = float(r["width"]) * 0.5 + 1.3 * _k
		var step: float = 30.0 * _k
		var acc: float = step * 0.5
		var side: float = 1.0
		for i: int in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg: float = a.distance_to(b)
			var d: Vector2 = (b - a) / maxf(seg, 0.001)
			while acc < seg:
				var p: Vector2 = a + d * acc + right_of(d) * off * side
				if p.distance_to(ring_center) > ring_radius + 8.0 * _k:
					lamps.append(p)
				side = -side
				acc += step
			acc -= seg


## Axe de la route d'accès (du bord de la carte jusqu'à l'anneau du rond-point).
func access_points() -> PackedVector2Array:
	return roads[0]["points"]


# --- Obstacles, zones dégagées ------------------------------------------------------------------

## Obstacles pour Village.check_building (même format que set_blockers).
func blockers() -> Array:
	if not _blocker_cache.is_empty():
		return _blocker_cache
	var out: Array = []
	for r: Dictionary in roads:
		out.append({"points": r["points"], "width": float(r["width"]) + 2.0 * SHOULDER * _k,
				"label": "la route (%s)" % str(r["name"]) if str(r["kind"]) != KIND_SQUARE else "la place du Front de neige"})
	_blocker_cache = out
	return out


## Vrai si l'emprise touche une route (bas-côtés compris).
func rect_hits_road(r: Rect2) -> bool:
	for bl: Variant in blockers():
		var d: Dictionary = bl
		if Village.rect_hits_polyline(r, d["points"], float(d["width"]) * 0.5):
			return true
	return false


## Rectangles à garder sans arbres ni rochers (le long de toutes les routes).
func clear_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Dictionary in roads:
		var pts: PackedVector2Array = r["points"]
		var m: float = float(r["width"]) * 0.5 + 6.0 * _k
		for i: int in pts.size() - 1:
			out.append(Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1]).grow(m))
	out.append(Rect2(sign_pos, Vector2.ZERO).grow(8.0 * _k))
	return out


## Distance (xz) du point à l'axe de route le plus proche.
func distance_to_road(p: Vector2) -> float:
	var best: float = INF
	for r: Dictionary in roads:
		var pts: PackedVector2Array = r["points"]
		for i: int in pts.size() - 1:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best


## Vrai si un côté de l'emprise longe une route (façade sur rue, à moins de `gap` m du bas-côté).
func fronts_street(r: Rect2, gap: float = 3.0) -> bool:
	for bl: Variant in blockers():
		var d: Dictionary = bl
		if Village.rect_hits_polyline(r, d["points"], float(d["width"]) * 0.5 + gap * _k):
			return true
	return false


# --- Graphe et itinéraires --------------------------------------------------------------------

func _node(p: Vector2) -> int:
	for i: int in _nodes.size():
		if _nodes[i].distance_to(p) < 0.6:
			return i
	_nodes.append(p)
	_adj.append([])
	return _nodes.size() - 1


func _link(a: int, b: int, both: bool) -> void:
	var l: float = _nodes[a].distance_to(_nodes[b])
	_adj[a].append([b, l])
	if both:
		_adj[b].append([a, l])


func _build_graph() -> void:
	for r: Dictionary in roads:
		var kind: String = str(r["kind"])
		if kind == KIND_SQUARE:
			continue
		var pts: PackedVector2Array = r["points"]
		var prev: int = _node(pts[0])
		for i: int in range(1, pts.size()):
			var cur: int = _node(pts[i])
			if cur == prev:
				continue
			if kind == KIND_RING:
				# Sens giratoire (circulation à droite) : angle décroissant dans le plan xz.
				_link(cur, prev, false)
			else:
				_link(prev, cur, true)
				_edges.append(Vector2i(prev, cur))
			prev = cur
	_entry_node = _node(entry_point)


## Plus court chemin (liste de nœuds) de `src` vers `dst` ; vide si impossible.
func _dijkstra(src: int, dst: int) -> PackedInt32Array:
	var n: int = _nodes.size()
	var dist: PackedFloat32Array = PackedFloat32Array()
	dist.resize(n)
	dist.fill(INF)
	var prev: PackedInt32Array = PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	var done: PackedByteArray = PackedByteArray()
	done.resize(n)
	dist[src] = 0.0
	for _it: int in n:
		var u: int = -1
		var best: float = INF
		for i: int in n:
			if done[i] == 0 and dist[i] < best:
				best = dist[i]
				u = i
		if u < 0 or u == dst:
			break
		done[u] = 1
		for e: Variant in _adj[u]:
			var arc: Array = e
			var v: int = int(arc[0])
			var nd: float = dist[u] + float(arc[1])
			if nd < dist[v]:
				dist[v] = nd
				prev[v] = u
	var out: PackedInt32Array = PackedInt32Array()
	if dist[dst] == INF:
		return out
	var c: int = dst
	while c >= 0:
		out.insert(0, c)
		c = prev[c]
	return out


## Point de la route (hors rond-point) le plus proche de `p` : [point, nœud a, nœud b].
func nearest_on_road(p: Vector2) -> Array:
	var best: float = INF
	var res: Array = [p, -1, -1]
	for e: Vector2i in _edges:
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, _nodes[e.x], _nodes[e.y])
		var d: float = q.distance_to(p)
		if d < best:
			best = d
			res = [q, e.x, e.y]
	return res


func _path_len(nodes: PackedInt32Array) -> float:
	var l: float = 0.0
	for i: int in nodes.size() - 1:
		l += _nodes[nodes[i]].distance_to(_nodes[nodes[i + 1]])
	return l


## Itinéraire piéton (axe des rues) entre les points de route les plus proches de `a` et de `b` (étape 11,
## piétons du village). Les sens uniques sont ignorés (on essaie les deux sens). Vide si aucun chemin.
func route_between(a: Vector2, b: Vector2) -> PackedVector2Array:
	var na: Array = nearest_on_road(a)
	var nb: Array = nearest_on_road(b)
	var best: PackedInt32Array = PackedInt32Array()
	var best_l: float = INF
	for i: int in [1, 2]:
		for j: int in [1, 2]:
			var u: int = int(na[i])
			var v: int = int(nb[j])
			if u < 0 or v < 0:
				continue
			var path: PackedInt32Array = _dijkstra(u, v)
			if path.is_empty():
				path = _dijkstra(v, u)
				path.reverse()
			if path.is_empty():
				continue
			var l: float = _path_len(path) + _nodes[u].distance_to(na[0]) + _nodes[v].distance_to(nb[0])
			if l < best_l:
				best_l = l
				best = path
	var out: PackedVector2Array = PackedVector2Array()
	if best.is_empty():
		return out
	out.append(na[0])
	for k: int in best.size():
		var q: Vector2 = _nodes[best[k]]
		# Évite les allers-retours au départ et à l'arrivée (point de route entre deux nœuds du chemin).
		if k == 0 and best.size() > 1 and _on_segment(na[0], q, _nodes[best[1]]):
			continue
		if k == best.size() - 1 and out.size() >= 1 and _on_segment(nb[0], out[out.size() - 1], q):
			continue
		out.append(q)
	out.append(nb[0])
	return out


## Itinéraire (axe de la route) de l'entrée de la carte jusqu'au point de route le plus proche de `to`.
func route_from_entry(to: Vector2) -> PackedVector2Array:
	var near: Array = nearest_on_road(to)
	var q: Vector2 = near[0]
	var best: PackedInt32Array = PackedInt32Array()
	var best_l: float = INF
	for k: int in [1, 2]:
		var nd: int = int(near[k])
		if nd < 0:
			continue
		var path: PackedInt32Array = _dijkstra(_entry_node, nd)
		if path.is_empty():
			continue
		var l: float = _path_len(path) + _nodes[nd].distance_to(q)
		if l < best_l:
			best_l = l
			best = path
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in best:
		out.append(_nodes[i])
	if out.is_empty():
		out.append(entry_point)
	# Évite un aller-retour sur le dernier arc : q est entre les deux derniers nœuds.
	if out.size() >= 2 and _on_segment(q, out[out.size() - 2], out[out.size() - 1]):
		out.remove_at(out.size() - 1)
	out.append(q)
	return out


## Itinéraire du point de route le plus proche de `from` jusqu'à la sortie (bord de la carte).
func route_to_exit(from: Vector2) -> PackedVector2Array:
	var near: Array = nearest_on_road(from)
	var q: Vector2 = near[0]
	var best: PackedInt32Array = PackedInt32Array()
	var best_l: float = INF
	for k: int in [1, 2]:
		var nd: int = int(near[k])
		if nd < 0:
			continue
		var path: PackedInt32Array = _dijkstra(nd, _entry_node)
		if path.is_empty():
			continue
		var l: float = _path_len(path) + _nodes[nd].distance_to(q)
		if l < best_l:
			best_l = l
			best = path
	var out: PackedVector2Array = PackedVector2Array([q])
	var start: int = 0
	if best.size() >= 2 and _on_segment(q, _nodes[best[0]], _nodes[best[1]]):
		start = 1
	for i: int in range(start, best.size()):
		out.append(_nodes[best[i]])
	if out.size() == 1:
		out.append(entry_point)
	return out


static func _on_segment(q: Vector2, a: Vector2, b: Vector2) -> bool:
	return Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) < 0.05 and q.distance_to(a) > 0.05 and q.distance_to(b) > 0.05


## Polyligne décalée de `d` m à droite du sens de parcours (voie de droite).
static func offset_right(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var n: int = pts.size()
	if n < 2:
		return pts.duplicate()
	for i: int in n:
		var dir: Vector2
		if i == 0:
			dir = (pts[1] - pts[0]).normalized()
		elif i == n - 1:
			dir = (pts[n - 1] - pts[n - 2]).normalized()
		else:
			var d0: Vector2 = (pts[i] - pts[i - 1]).normalized()
			var d1: Vector2 = (pts[i + 1] - pts[i]).normalized()
			dir = (d0 + d1).normalized() if (d0 + d1).length_squared() > 0.01 else d1
		out.append(pts[i] + right_of(dir) * d)
	return out
