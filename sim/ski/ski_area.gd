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


## Points d'accès des gares : de chaque côté de la gare, perpendiculairement à la ligne. Une piste
## qui part de la gare amont ou qui revient à la gare aval longe ainsi la gare sans passer dessus.
func access_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Lift in lifts:
		var b: Vector2 = Vector2(l.bottom.x, l.bottom.z)
		var t: Vector2 = Vector2(l.top.x, l.top.z)
		var dir: Vector2 = (t - b).normalized() if t.distance_to(b) > 0.5 else Vector2.UP
		var side: Vector2 = Vector2(-dir.y, dir.x) * ACCESS_OFFSET
		for sgn: float in [1.0, -1.0]:
			out.append({"xz": t + side * sgn, "label": "la gare d'arrivée du %s" % l.name, "lift": l.id})
			out.append({"xz": b + side * sgn, "label": "la gare de départ du %s" % l.name, "lift": l.id})
	return out


## Point d'accès le plus proche à moins de LINK_RADIUS, sinon null.
## Sert à l'outil de tracé pour aimanter un départ ou une arrivée sur une gare.
func snap_point(xz: Vector2) -> Variant:
	var best: Variant = null
	var best_d: float = LINK_RADIUS
	for ap: Dictionary in access_points():
		var d: float = (ap["xz"] as Vector2).distance_to(xz)
		if d < best_d:
			best_d = d
			best = ap["xz"]
	return best


## Nom de la gare dont `xz` est le point d'accès, ou "".
func access_label(xz: Vector2) -> String:
	for ap: Dictionary in access_points():
		if (ap["xz"] as Vector2).distance_to(xz) < 0.5:
			return ap["label"]
	return ""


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
