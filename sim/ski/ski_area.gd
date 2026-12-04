class_name SkiArea
extends RefCounted
## Domaine skiable : ensemble des pistes et remontées construites. Simulation pure.
## Le rendu écoute les signaux pour créer ou retirer les vues correspondantes.

signal piste_added(p: Piste)
signal piste_removed(id: int)
signal lift_added(l: Lift)
signal lift_removed(id: int)

const LINK_RADIUS: float = 45.0   ## distance max (m) pour relier une piste à une gare
const ACCESS_OFFSET: float = 24.0  ## point d'accès d'une piste : à 24 m de la gare, sur le côté de la ligne
const STATION_CLEAR: float = 9.0   ## aucune piste à moins de 9 m du centre d'une gare
const LIFT_SPACING: float = 18.0   ## écart minimal entre deux lignes de remontée

var heightfield: Heightfield
var pistes: Array[Piste] = []
var lifts: Array[Lift] = []
var _next_id: int = 1
## Obstacles extérieurs au domaine (bâtiments du village…), fournis par la scène sans que sim/ski
## dépende de sim/village. Callable sans argument qui renvoie un Array de Dictionary :
## {"rect": Rect2 (emprise xz), "label": String (« la Billetterie »)}. Invalide = aucun obstacle.
var obstacle_provider: Callable = Callable()

const BUILDING_CLEAR: float = 3.0  ## marge (m) entre le bord damé d'une piste et un bâtiment


func _init(hf: Heightfield) -> void:
	heightfield = hf


## Ajoute une piste valide ; renvoie son id (0 si refusée).
func add_piste(p: Piste) -> int:
	check_piste(p)
	if not p.is_valid():
		return 0
	p.id = _next_id
	_next_id += 1
	if p.name == "":
		p.name = "%s %d" % [Piste.difficulty_name(p.difficulty), _count_difficulty(p.difficulty) + 1]
	pistes.append(p)
	piste_added.emit(p)
	return p.id


func add_lift(l: Lift) -> int:
	check_lift(l)
	if not l.is_valid():
		return 0
	l.id = _next_id
	_next_id += 1
	if l.name == "":
		l.name = "%s %d" % [l.spec()["name"], _count_kind(l.kind) + 1]
	lifts.append(l)
	lift_added.emit(l)
	return l.id


func remove(id: int) -> bool:
	for i: int in pistes.size():
		if pistes[i].id == id:
			pistes.remove_at(i)
			piste_removed.emit(id)
			return true
	for i: int in lifts.size():
		if lifts[i].id == id:
			lifts.remove_at(i)
			lift_removed.emit(id)
			return true
	return false


func get_piste(id: int) -> Piste:
	for p: Piste in pistes:
		if p.id == id:
			return p
	return null


func get_lift(id: int) -> Lift:
	for l: Lift in lifts:
		if l.id == id:
			return l
	return null


## Remontées dont la gare amont dessert le départ de la piste (le skieur peut y accéder).
func lifts_serving(p: Piste) -> Array[Lift]:
	var out: Array[Lift] = []
	for l: Lift in lifts:
		if Vector2(l.top.x, l.top.z).distance_to(Vector2(p.start().x, p.start().z)) <= LINK_RADIUS:
			out.append(l)
	return out


## Pistes qui ramènent à la gare aval de la remontée.
func pistes_returning_to(l: Lift) -> Array[Piste]:
	var out: Array[Piste] = []
	for p: Piste in pistes:
		if Vector2(p.finish().x, p.finish().z).distance_to(Vector2(l.bottom.x, l.bottom.z)) <= LINK_RADIUS:
			out.append(p)
	return out


## Points de départ définis à la gare amont, en éventail autour d'elle : 3 pour un téléski (gauche,
## face, droite), 4 pour un télésiège. Angles (°) mesurés depuis l'axe montant de la ligne.
const START_FAN: Dictionary = {Lift.Kind.TBAR: [-100.0, 0.0, 100.0], Lift.Kind.CHAIR: [-115.0, -45.0, 45.0, 115.0]}
const START_RADIUS: float = 34.0   ## distance (m) des points de départ au centre de la gare amont
const FINISH_SNAP: float = 40.0    ## rayon (m) d'aimantation d'une arrivée sur le pied d'une remontée


## Points de départ d'une remontée (xz), dans l'ordre de l'éventail (numéros 1, 2, 3…).
func start_points(l: Lift) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var b: Vector2 = Vector2(l.bottom.x, l.bottom.z)
	var t: Vector2 = Vector2(l.top.x, l.top.z)
	var dir: Vector2 = (t - b).normalized() if t.distance_to(b) > 0.5 else Vector2.UP
	for a: Variant in START_FAN.get(l.kind, START_FAN[Lift.Kind.TBAR]):
		out.append(t + dir.rotated(deg_to_rad(float(a))) * START_RADIUS)
	return out


## Arrivées au pied d'une remontée : de chaque côté de la gare aval (la piste longe la gare).
func finish_points(l: Lift) -> PackedVector2Array:
	var b: Vector2 = Vector2(l.bottom.x, l.bottom.z)
	var t: Vector2 = Vector2(l.top.x, l.top.z)
	var dir: Vector2 = (t - b).normalized() if t.distance_to(b) > 0.5 else Vector2.UP
	var side: Vector2 = Vector2(-dir.y, dir.x) * ACCESS_OFFSET
	return PackedVector2Array([b + side, b - side])


## Vrai si une piste construite part déjà de ce point de départ.
func start_used(xz: Vector2) -> bool:
	for p: Piste in pistes:
		if Vector2(p.start().x, p.start().z).distance_to(xz) < 2.0:
			return true
	return false


## Points d'accès des gares : départs numérotés à la gare amont (kind "start", n = 1..), arrivées au
## pied (kind "finish"). Ce sont les seuls points aimantés de l'outil de tracé.
func access_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Lift in lifts:
		var sp: PackedVector2Array = start_points(l)
		for i: int in sp.size():
			out.append({"xz": sp[i], "label": "le point de départ %d du %s" % [i + 1, l.name], "lift": l.id,
				"kind": "start", "n": i + 1, "used": start_used(sp[i])})
		for f: Vector2 in finish_points(l):
			out.append({"xz": f, "label": "la gare de départ du %s" % l.name, "lift": l.id, "kind": "finish"})
	return out


## Point d'accès le plus proche à moins de LINK_RADIUS (départ) ou FINISH_SNAP (arrivée), sinon null.
## kind : "" tous, "start" départs seulement (un départ libre passe avant un départ occupé), "finish".
func snap_point(xz: Vector2, kind: String = "") -> Variant:
	var best: Variant = null
	var best_d: float = INF
	for ap: Dictionary in access_points():
		var k: String = String(ap["kind"])
		if kind != "" and k != kind:
			continue
		var d: float = (ap["xz"] as Vector2).distance_to(xz)
		if d > (LINK_RADIUS if k == "start" else FINISH_SNAP):
			continue
		if bool(ap.get("used", false)):
			d += 25.0   # occupé : choisi seulement s'il est nettement plus proche
		if d < best_d:
			best_d = d
			best = ap["xz"]
	return best


## Nom du point d'accès en `xz` (« le point de départ 2 du Télésiège 1 »), ou "".
func access_label(xz: Vector2) -> String:
	for ap: Dictionary in access_points():
		if (ap["xz"] as Vector2).distance_to(xz) < 0.5:
			return ap["label"]
	return ""


## Remontée dont `xz` est un point de départ, ou null.
func lift_of_start(xz: Vector2) -> Lift:
	for l: Lift in lifts:
		for q: Vector2 in start_points(l):
			if q.distance_to(xz) < 0.5:
				return l
	return null


# --- Tracé automatique ------------------------------------------------------------------------------

const ROUTE_LEGS: Array[int] = [1, 2, 3, 4, 5, 6, 8, 10]
const ROUTE_SWING: Array[float] = [0.0, 30.0, 50.0, 75.0, 100.0, 130.0, 170.0, 220.0, 270.0]


## Tracé automatique d'une piste de la couleur voulue, de `from` à `to` (xz) : ligne directe, ou lacets
## (n branches d'amplitude latérale croissante, virages adoucis) jusqu'à trouver un tracé valide de cette
## couleur ; le plus court gagne. Une noire cherche la ligne directe (ou un léger détour par plus raide).
## Renvoie {"points": PackedVector2Array} ou {"error": String} (où aller pour y arriver).
func route_piste(from: Vector2, to: Vector2, difficulty: int) -> Dictionary:
	var d: int = clampi(difficulty, 0, 3)
	var lo: int = 99
	var hi: int = -1
	var span: Vector2 = to - from
	if span.length() < Piste.MIN_LENGTH * 0.5:
		return {"error": "Arrivée trop proche du départ : finis la piste plus bas."}
	var perp: Vector2 = Vector2(-span.y, span.x).normalized()
	var shapes: Array[Vector2] = [Vector2(1, 0)]   # (branches, écart) : ligne directe d'abord
	for legs: int in ROUTE_LEGS:
		for swing: float in ROUTE_SWING:
			if swing > 0.0:
				shapes.append(Vector2(legs, swing))
	for sh: Vector2 in shapes:
		for side: float in ([1.0] if sh.y == 0.0 else [1.0, -1.0]):
			var pts: PackedVector2Array = _zigzag(from, to, perp * side, int(sh.x), sh.y)
			var p: Piste = Piste.create(heightfield, pts)
			check_piste(p)
			if not p.is_valid():
				continue
			lo = mini(lo, p.difficulty)
			hi = maxi(hi, p.difficulty)
			if p.difficulty == d:
				return {"points": pts}
	var name: String = Piste.difficulty_name(d).to_lower()
	if hi < 0:
		return {"error": "Aucun tracé possible d'ici : choisis un autre départ ou finis plus bas."}
	if lo > d:
		return {"error": "Trop raide ici pour une %s, même en lacets : pars d'une remontée plus basse, où la pente est douce." % name}
	return {"error": "Pente trop douce ici pour une %s (il faut plus de %d %%) : pose une remontée plus haut, dans la partie raide." % [name, int(Piste.LIMITS_PCT[d - 1])]}


## Points d'un tracé en lacets : `legs` branches qui alternent de part et d'autre de la ligne directe
## (écart jusqu'à `swing` m), chaque virage remplacé par deux points (virage adouci, jamais en épingle).
## L'écart de chaque sommet est réduit tant qu'il ferait remonter la piste (versants d'une combe) : chaque
## sommet reste au moins `min_drop` m sous le précédent et au-dessus de l'arrivée.
func _zigzag(from: Vector2, to: Vector2, perp: Vector2, legs: int, swing: float, round_k: float = 0.15) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([from])
	if legs <= 1 and swing <= 0.0:
		var n: int = maxi(1, int(from.distance_to(to) / 60.0))
		for i: int in range(1, n):
			pts.append(from.lerp(to, float(i) / float(n)))
		pts.append(to)
		return pts
	var hf: Heightfield = heightfield
	var h_end: float = hf.height_at(to.x, to.y)
	var nv: int = legs - 1 if legs > 1 else 1
	var min_drop: float = (hf.height_at(from.x, from.y) - h_end) / float(nv + 1) * 0.4
	var verts: Array[Vector2] = [from]
	var h_prev: float = hf.height_at(from.x, from.y)
	for k: int in range(1, nv + 1):
		var f: float = float(k) / float(legs) if legs > 1 else 0.5
		var sgn: float = 1.0 if k % 2 == 1 else -1.0
		var base: Vector2 = from.lerp(to, f)
		var off: float = swing
		var v: Vector2 = base + perp * off * sgn
		while off > 0.0:
			v = base + perp * off * sgn
			var hv: float = hf.height_at(v.x, v.y)
			if hv <= h_prev - min_drop and hv >= h_end:
				break
			off -= 10.0
		if off <= 0.0:
			v = base
		verts.append(v)
		h_prev = hf.height_at(v.x, v.y)
	verts.append(to)
	for i: int in range(1, verts.size() - 1):
		var a: Vector2 = verts[i - 1]
		var vv: Vector2 = verts[i]
		var c: Vector2 = verts[i + 1]
		pts.append(vv.lerp(a, round_k))
		pts.append(vv.lerp(c, round_k))
	pts.append(to)
	return pts


## Règles d'emprise propres au domaine (village, gares, autres remontées). Ajoute les messages
## d'erreur à l'objet ; à appeler après Piste.create / Lift.create (add_* le fait aussi).
func check_piste(p: Piste) -> void:
	var village: Rect2 = heightfield.village_rect()
	for q: Vector3 in p.path:
		if village.has_point(Vector2(q.x, q.z)):
			p.errors.append("La piste traverse le village.")
			break
	for l: Lift in lifts:
		for st: Vector3 in [l.bottom, l.top]:
			var sxz: Vector2 = Vector2(st.x, st.z)
			for q: Vector3 in p.path:
				if Vector2(q.x, q.z).distance_to(sxz) < STATION_CLEAR:
					p.errors.append("La piste passe sur une gare du %s : raccorde-la à côté." % l.name)
					break
			if not p.errors.is_empty() and p.errors[p.errors.size() - 1].begins_with("La piste passe sur"):
				break
	for ob: Dictionary in _obstacles():
		var r: Rect2 = (ob["rect"] as Rect2).grow(Piste.WIDTH * 0.5 + BUILDING_CLEAR)
		for q: Vector3 in p.path:
			if r.has_point(Vector2(q.x, q.z)):
				p.errors.append("La piste passe sur %s : contourne le bâtiment." % str(ob.get("label", "un bâtiment")))
				break
		if not p.errors.is_empty() and p.errors[p.errors.size() - 1].contains("contourne le bâtiment"):
			break


func check_lift(l: Lift) -> void:
	var village: Rect2 = heightfield.village_rect().grow(-5.0)
	if village.has_point(Vector2(l.bottom.x, l.bottom.z)) or village.has_point(Vector2(l.top.x, l.top.z)):
		l.errors.append("Les gares ne peuvent pas être construites dans le village.")
	var a0: Vector2 = Vector2(l.bottom.x, l.bottom.z)
	var a1: Vector2 = Vector2(l.top.x, l.top.z)
	for ob: Dictionary in _obstacles():
		var r: Rect2 = (ob["rect"] as Rect2).grow(STATION_CLEAR)
		if r.has_point(a0) or r.has_point(a1):
			l.errors.append("Une gare touche %s : déplace-la un peu." % str(ob.get("label", "un bâtiment")))
			break
	for o: Lift in lifts:
		if o == l:
			continue
		var d: float = segment_distance(a0, a1, Vector2(o.bottom.x, o.bottom.z), Vector2(o.top.x, o.top.z))
		if d < LIFT_SPACING:
			l.errors.append("Trop près du %s (%d m) : écarte la ligne d'au moins %d m." % [o.name, int(d), int(LIFT_SPACING)])
			break


## Obstacles extérieurs (voir obstacle_provider), entrées invalides ignorées.
func _obstacles() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not obstacle_provider.is_valid():
		return out
	var list: Variant = obstacle_provider.call()
	if not (list is Array):
		return out
	for item: Variant in list:
		if item is Dictionary and (item as Dictionary).get("rect") is Rect2:
			out.append(item)
	return out


## Emprises interdites aux bâtiments, au format de Village.set_blockers : pistes (largeur damée),
## gares (ponctuelles) et lignes de remontée.
func blockers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Piste in pistes:
		var pts: PackedVector2Array = PackedVector2Array()
		for q: Vector3 in p.path:
			pts.append(Vector2(q.x, q.z))
		out.append({"points": pts, "width": Piste.WIDTH, "label": "la piste %s" % p.name})
	for l: Lift in lifts:
		var b: Vector2 = Vector2(l.bottom.x, l.bottom.z)
		var t: Vector2 = Vector2(l.top.x, l.top.z)
		out.append({"points": PackedVector2Array([b]), "width": STATION_CLEAR * 2.0 + 6.0, "label": "la gare de départ du %s" % l.name})
		out.append({"points": PackedVector2Array([t]), "width": STATION_CLEAR * 2.0 + 6.0, "label": "la gare d'arrivée du %s" % l.name})
		out.append({"points": PackedVector2Array([b, t]), "width": 10.0, "label": "la ligne du %s" % l.name})
	return out


## Remontée touchée au point xz : gare à moins de `station_r` m ou ligne à moins de `line_r` m.
## Renvoie la plus proche, ou null.
func lift_at(xz: Vector2, station_r: float = 16.0, line_r: float = 9.0) -> Lift:
	var best: Lift = null
	var best_d: float = INF
	for l: Lift in lifts:
		var b: Vector2 = Vector2(l.bottom.x, l.bottom.z)
		var t: Vector2 = Vector2(l.top.x, l.top.z)
		var d: float = minf(xz.distance_to(b), xz.distance_to(t))
		if d > station_r:
			d = _pt_seg(xz, b, t)
			if d > line_r:
				continue
		if d < best_d:
			best_d = d
			best = l
	return best


## Piste touchée au point xz (à moins de la demi-largeur damée + `margin`), la plus proche, ou null.
func piste_at(xz: Vector2, margin: float = 2.0) -> Piste:
	var best: Piste = null
	var best_d: float = Piste.WIDTH * 0.5 + margin
	for p: Piste in pistes:
		for i: int in range(1, p.path.size()):
			var d: float = _pt_seg(xz, Vector2(p.path[i - 1].x, p.path[i - 1].z), Vector2(p.path[i].x, p.path[i].z))
			if d < best_d:
				best_d = d
				best = p
	return best


## Distance minimale entre deux segments du plan (0 s'ils se croisent).
static func segment_distance(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a0, a1, b0, b1) != null:
		return 0.0
	return minf(minf(_pt_seg(a0, b0, b1), _pt_seg(a1, b0, b1)), minf(_pt_seg(b0, a0, a1), _pt_seg(b1, a0, a1)))


static func _pt_seg(p: Vector2, s0: Vector2, s1: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, s0, s1))


func to_dict() -> Dictionary:
	var ps: Array[Dictionary] = []
	for p: Piste in pistes:
		ps.append(p.to_dict())
	var ls: Array[Dictionary] = []
	for l: Lift in lifts:
		ls.append(l.to_dict())
	return {"next_id": _next_id, "pistes": ps, "lifts": ls}


func load_dict(d: Dictionary) -> void:
	for p: Piste in pistes.duplicate():
		remove(p.id)
	for l: Lift in lifts.duplicate():
		remove(l.id)
	for pd: Dictionary in d.get("pistes", []):
		var p: Piste = Piste.from_dict(heightfield, pd)
		pistes.append(p)
		piste_added.emit(p)
	for ld: Dictionary in d.get("lifts", []):
		var l: Lift = Lift.from_dict(heightfield, ld)
		lifts.append(l)
		lift_added.emit(l)
	# L'id suivant ne doit jamais réutiliser un id chargé (sauvegarde modifiée ou incohérente).
	var max_id: int = 0
	for p: Piste in pistes:
		max_id = maxi(max_id, p.id)
	for l: Lift in lifts:
		max_id = maxi(max_id, l.id)
	_next_id = maxi(int(d.get("next_id", 1)), max_id + 1)


func _count_difficulty(d: int) -> int:
	var n: int = 0
	for p: Piste in pistes:
		if p.difficulty == d:
			n += 1
	return n


func _count_kind(k: int) -> int:
	var n: int = 0
	for l: Lift in lifts:
		if l.kind == k:
			n += 1
	return n
