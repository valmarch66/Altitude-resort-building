class_name PisteRouter
extends RefCounted
## Anti-tresse : analyse d'un tracé de piste face aux pistes déjà construites. Simulation pure.
## - Une piste nouvelle ne longe jamais une piste existante (surfaces damées superposées) ;
## - elle peut en croiser une seule, et seulement à angle franc (≥ CROSS_MIN_DEG, passage court) ;
## - elle peut rejoindre une piste existante et finir avec elle (jonction : queue commune jusqu'à
##   l'arrivée de la piste rejointe) ;
## - les abords du départ (éventail de la gare amont) et de l'arrivée commune au pied d'une remontée
##   (convergence) ne comptent pas.
## Les échantillons des pistes existantes sont rangés dans une grille (cases de CELL m) : une analyse
## coûte quelques milliers d'opérations, même avec 30 pistes.

const CELL: float = 30.0
const OVERLAP_D: float = Piste.WIDTH * 0.85      ## axes plus proches : les damés se superposent
const NEAR_D: float = Piste.WIDTH * 2.0          ## axes plus proches : la piste « double » sa voisine
const CROSS_MIN_DEG: float = 50.0                ## angle minimal d'un croisement accepté
const CROSS_MAX_SAMPLES: int = 9                 ## passage commun maximal d'un croisement (× 10 m)
const START_ZONE: float = 45.0                   ## abords du départ ignorés (m)
const FINISH_ZONE: float = 80.0                  ## convergence vers une arrivée commune ignorée (m)
const SHARED_D: float = 6.0                      ## queue commune : axes à moins de 6 m
const MAX_CROSSINGS: int = 1

var _paths: Array[PackedVector2Array] = []       ## axes xz des pistes existantes
var _ids: PackedInt32Array = PackedInt32Array()
var _names: PackedStringArray = PackedStringArray()
## Embranchement : id de la piste dont part le tracé analysé (0 = aucune). Ses abords au départ ne
## comptent pas (la nouvelle piste s'en détache).
var branch_parent: int = 0
var _grid: Dictionary = {}                       ## Vector2i → PackedInt32Array (piste << 16 | échantillon)
var _near_cache: Dictionary = {}                 ## cellule (int) → [points, codes] voisins (_near_entries)


## exclude_id : piste ignorée (celle qu'on modifie).
func _init(area: SkiArea, exclude_id: int = 0) -> void:
	for p: Piste in area.pistes:
		if p.id == exclude_id or p.path.size() < 2:
			continue
		var pts: PackedVector2Array = PackedVector2Array()
		for q: Vector3 in p.path:
			pts.append(Vector2(q.x, q.z))
		var pi: int = _paths.size()
		_paths.append(pts)
		_ids.append(p.id)
		_names.append(p.name)
		for k: int in pts.size():
			var c: Vector2i = _cell(pts[k])
			var arr: PackedInt32Array = _grid.get(c, PackedInt32Array())
			arr.append((pi << 16) | k)
			_grid[c] = arr


func piste_count() -> int:
	return _paths.size()


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


static func _dir(pts: PackedVector2Array, k: int) -> Vector2:
	var n: int = pts.size()
	var d: Vector2 = pts[mini(k + 1, n - 1)] - pts[maxi(k - 1, 0)]
	return d.normalized() if d.length_squared() > 1e-6 else Vector2.UP


## Angle (°, 0..90) entre deux directions, sans tenir compte du sens.
static func _cross_angle(a: Vector2, b: Vector2) -> float:
	return rad_to_deg(acos(clampf(absf(a.dot(b)), 0.0, 1.0)))


## Pour chaque échantillon de `pts` : {indice de piste: [distance, échantillon]} des pistes à moins de NEAR_D.
## Les échantillons des cellules voisines d'une cellule sont regroupés une fois pour toutes (_near_cache) :
## la recherche d'un tracé analyse des dizaines de candidats qui traversent les mêmes cellules.
func _neighbors(pts: PackedVector2Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nd2: float = NEAR_D * NEAR_D
	var last_key: int = -1
	var cp: PackedVector2Array = PackedVector2Array()
	var cc: PackedInt32Array = PackedInt32Array()
	for i: int in pts.size():
		var p: Vector2 = pts[i]
		var c: Vector2i = _cell(p)
		var key: int = ((c.x + 8192) << 16) | (c.y + 8192)
		if key != last_key:
			last_key = key
			var e: Array = _near_cache.get(key, []) as Array
			if e.is_empty():
				e = _near_entries(c)
				_near_cache[key] = e
			cp = e[0]
			cc = e[1]
		var near: Dictionary = {}
		for j: int in cp.size():
			var d2: float = p.distance_squared_to(cp[j])
			if d2 >= nd2:
				continue
			var code: int = cc[j]
			var pi: int = code >> 16
			var d: float = sqrt(d2)
			if not near.has(pi) or d < float((near[pi] as Array)[0]):
				near[pi] = [d, code & 0xFFFF]
		out.append(near)
	return out


## Échantillons (points, codes piste << 16 | échantillon) des cellules à moins de NEAR_D de la cellule `c`,
## dans l'ordre de parcours des cellules (même départage des égalités que le parcours cellule par cellule).
func _near_entries(c: Vector2i) -> Array:
	var r: int = int(ceil(NEAR_D / CELL))
	var cp: PackedVector2Array = PackedVector2Array()
	var cc: PackedInt32Array = PackedInt32Array()
	for dz: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var arr: Variant = _grid.get(Vector2i(c.x + dx, c.y + dz))
			if arr == null:
				continue
			for code: int in (arr as PackedInt32Array):
				cp.append(_paths[code >> 16][code & 0xFFFF])
				cc.append(code)
	return [cp, cc]


## Analyse d'un tracé (axe rééchantillonné de la piste). Renvoie :
## {"error": String ("" = accepté), "crossings": int, "overlap": int (échantillons sur une autre piste),
##  "near": int (échantillons qui doublent une piste parallèle), "join_id": int, "shared_from": int}.
func analyze(path: PackedVector3Array) -> Dictionary:
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector3 in path:
		pts.append(Vector2(q.x, q.z))
	## bad : échantillons fautifs [de, à] (couleur de faisabilité de l'éditeur).
	var res: Dictionary = {"error": "", "crossings": 0, "overlap": 0, "near": 0, "join_id": 0, "shared_from": -1, "bad": []}
	var n: int = pts.size()
	if n < 2 or _paths.is_empty():
		return res
	var start: Vector2 = pts[0]
	var finish: Vector2 = pts[n - 1]
	var nb: Array[Dictionary] = _neighbors(pts)
	var seen: Dictionary = {}   # pistes présentes au voisinage d'au moins un échantillon
	for near: Dictionary in nb:
		for pi: int in near:
			seen[pi] = true
	# Jonction : queue commune avec une piste qui finit au même endroit.
	var shared_from: int = n
	var join_pi: int = -1
	for pi: int in _paths.size():
		var q: PackedVector2Array = _paths[pi]
		if not seen.has(pi) or q[q.size() - 1].distance_to(finish) > 3.0:
			continue
		var i0: int = n
		while i0 > 0 and nb[i0 - 1].has(pi) and float((nb[i0 - 1][pi] as Array)[0]) < SHARED_D:
			i0 -= 1
		if n - i0 >= 4 and i0 < shared_from and i0 > 0:
			shared_from = i0
			join_pi = pi
			res["join_id"] = _ids[pi]
	if int(res["join_id"]) != 0:
		res["shared_from"] = shared_from
	var merge_from: int = maxi(0, shared_from - 6)   # approche de la jonction : on se rapproche en biais
	var crossings: Array[String] = []
	var cross_runs: Array = []
	for pi: int in _paths.size():
		if not seen.has(pi):
			continue   # jamais à moins de NEAR_D : ni chevauchement ni voisinage possible
		var q: PackedVector2Array = _paths[pi]
		var same_finish: bool = q[q.size() - 1].distance_to(finish) < 8.0
		var is_parent: bool = branch_parent != 0 and _ids[pi] == branch_parent
		var last: int = merge_from if pi == join_pi else (n if join_pi < 0 else shared_from)
		var run: int = 0
		var run_angle: float = 0.0
		for i: int in n + 1:
			var ov: bool = false
			if i < n and i < last and nb[i].has(pi) and not (same_finish and pts[i].distance_to(finish) < FINISH_ZONE) \
					and not (pts[i].distance_to(start) < START_ZONE and q[int((nb[i][pi] as Array)[1])].distance_to(q[0]) < START_ZONE + 25.0) \
					and not (is_parent and pts[i].distance_to(start) < START_ZONE + 15.0):
				var e: Array = nb[i][pi]
				var ang: float = _cross_angle(_dir(pts, i), _dir(q, int(e[1])))
				if float(e[0]) < OVERLAP_D:
					ov = true
					run_angle = maxf(run_angle, ang) if run > 0 else ang
				elif ang < 30.0:
					res["near"] = int(res["near"]) + 1
			if ov:
				run += 1
				continue
			if run > 0:
				res["overlap"] = int(res["overlap"]) + run
				if run_angle < CROSS_MIN_DEG or run > CROSS_MAX_SAMPLES:
					(res["bad"] as Array).append([i - run, i - 1])
					if res["error"] == "":
						res["error"] = "La piste longe la piste %s : écarte-la, ou rejoins-la franchement pour finir avec elle." % _names[pi]
				else:
					crossings.append(_names[pi])
					cross_runs.append([i - run, i - 1])
			run = 0
			run_angle = 0.0
	res["crossings"] = crossings.size()
	if res["error"] == "" and crossings.size() > MAX_CROSSINGS:
		res["error"] = "La piste croise %d pistes (%s) : une seule traversée, bien de face, est permise." % [
			crossings.size(), ", ".join(crossings)]
		(res["bad"] as Array).append_array(cross_runs.slice(MAX_CROSSINGS))
	return res


## Points de jonction possibles depuis `from` vers une arrivée `to` : échantillons des pistes existantes
## plus bas que le départ, ni trop près ni trop loin, dont la piste descend dans la même direction.
## Renvoie [{"xz": Vector2, "tail": PackedVector2Array (suite de la piste rejointe), "id": int}], les plus
## proches d'abord (au plus `limit`).
func join_candidates(hf: Heightfield, from: Vector2, to: Vector2, limit: int = 6) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var h0: float = hf.height_at(from.x, from.y)
	var want: Vector2 = (to - from).normalized()
	for pi: int in _paths.size():
		var q: PackedVector2Array = _paths[pi]
		var best_k: int = -1
		var best_d: float = INF
		for k: int in range(3, q.size() - 8):
			var d: float = from.distance_to(q[k])
			if d < 110.0 or d > 650.0 or d >= best_d:
				continue
			if hf.height_at(q[k].x, q[k].y) > h0 - Piste.MIN_DROP:
				continue
			var qd: Vector2 = _dir(q, k)
			if qd.dot(want) < 0.45 or qd.dot((q[k] - from).normalized()) < 0.2:
				continue
			best_d = d
			best_k = k
		if best_k < 0:
			continue
		var tail: PackedVector2Array = PackedVector2Array()
		for k: int in range(best_k + 3, q.size() - 1, 3):
			tail.append(q[k])
		tail.append(q[q.size() - 1])
		out.append({"xz": q[best_k], "tail": tail, "id": _ids[pi], "d": best_d})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
	if out.size() > limit:
		out.resize(limit)
	return out
