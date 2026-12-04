class_name SkiArea
extends RefCounted
## Domaine skiable : ensemble des pistes et remontées construites. Simulation pure.
## Le rendu écoute les signaux pour créer ou retirer les vues correspondantes.

signal piste_added(p: Piste)
signal piste_removed(id: int)
signal lift_added(l: Lift)
signal lift_removed(id: int)
signal zone_added(z: SpecialZone)
signal zone_removed(id: int)
## Remontée améliorée (vitesse ou capacité) : le rendu la reconstruit.
signal lift_changed(l: Lift)

const LINK_RADIUS: float = 45.0   ## distance max (m) pour relier une piste à une gare
const ACCESS_OFFSET: float = 24.0  ## point d'accès d'une piste : à 24 m de la gare, sur le côté de la ligne
const STATION_CLEAR: float = 9.0   ## aucune piste à moins de 9 m du centre d'une gare
const LIFT_SPACING: float = 18.0   ## écart minimal entre deux lignes de remontée

var heightfield: Heightfield
var pistes: Array[Piste] = []
var lifts: Array[Lift] = []
## Zones spéciales (snowpark, stade) posées sur des pistes. Sauvegarde : clé facultative "zones".
var zones: Array[SpecialZone] = []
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
	annotate_join(p)
	pistes.append(p)
	piste_added.emit(p)
	return p.id


## Améliore une remontée (track "speed" ou "capacity") sans payer : l'appelant débite. Faux si impossible.
func upgrade_lift(id: int, track: String) -> bool:
	var l: Lift = get_lift(id)
	if l == null or not l.apply_upgrade(track):
		return false
	lift_changed.emit(l)
	return true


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
	for i: int in zones.size():
		if zones[i].id == id:
			zones.remove_at(i)
			zone_removed.emit(id)
			return true
	for i: int in pistes.size():
		if pistes[i].id == id:
			for z: SpecialZone in zones.duplicate():
				if z.piste_id == id:
					remove(z.id)   # la zone disparaît avec sa piste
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


func get_zone(id: int) -> SpecialZone:
	for z: SpecialZone in zones:
		if z.id == id:
			return z
	return null


## Règles d'une zone : piste existante, pas de chevauchement avec une autre zone de la même piste.
func check_zone(z: SpecialZone) -> void:
	var p: Piste = get_piste(z.piste_id)
	if p == null:
		if z.errors.is_empty():
			z.errors.append("Touche une piste pour y poser la zone.")
		return
	for o: SpecialZone in zones:
		if o != z and o.piste_id == z.piste_id and o.from_i <= z.to_i + 3 and z.from_i <= o.to_i + 3:
			z.errors.append("La piste %s a déjà un %s à cet endroit : choisis un autre tronçon." % [p.name, o.display_name()])
			return


## Ajoute une zone valide ; renvoie son id (0 si refusée).
func add_zone(z: SpecialZone) -> int:
	check_zone(z)
	if not z.is_valid():
		return 0
	z.id = _next_id
	_next_id += 1
	zones.append(z)
	zone_added.emit(z)
	return z.id


## Crochet lisible des zones spéciales (pour l'économie, la progression et le futur « Accueil de
## compétition ») : [{"id", "kind", "name", "piste_id", "piste_name", "difficulty", "center": Vector3,
## "length": float}].
func special_zones() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z: SpecialZone in zones:
		var p: Piste = get_piste(z.piste_id)
		if p == null or p.path.is_empty():
			continue
		var mid: int = clampi((z.from_i + z.to_i) / 2, 0, p.path.size() - 1)
		out.append({"id": z.id, "kind": z.kind, "name": z.display_name(), "piste_id": p.id, "piste_name": p.name,
			"difficulty": p.difficulty, "center": p.path[mid], "length": float(z.to_i - z.from_i) * Piste.SAMPLE_STEP})
	return out


## Visiteurs attirés par les zones spéciales (ajoutés à la demande de ResortSim).
func zone_demand() -> float:
	var d: float = 0.0
	for z: SpecialZone in zones:
		d += float(z.spec()["demand"])
	return d


## Entretien quotidien des zones (modules, portes, damage spécial).
func zone_upkeep() -> int:
	var c: int = 0
	for z: SpecialZone in zones:
		c += int(z.spec()["upkeep"])
	return c


func get_lift(id: int) -> Lift:
	for l: Lift in lifts:
		if l.id == id:
			return l
	return null


## Remontées qui desservent la piste : celles dont l'aire de départ contient son départ, ou, pour un
## embranchement, celles qui desservent la piste dont elle part (en remontant la chaîne).
func lifts_serving(p: Piste) -> Array[Lift]:
	var out: Array[Lift] = lifts_at_top(p)
	var cur: Piste = p
	var guard: int = 0
	while out.is_empty() and cur != null and cur.branch_of != 0 and guard < 16:
		cur = get_piste(cur.branch_of)
		guard += 1
		if cur != null:
			out = lifts_at_top(cur)
	return out


## Remontées dont l'aire de départ (gare amont) contient le départ de la piste (sans les embranchements).
func lifts_at_top(p: Piste) -> Array[Lift]:
	var out: Array[Lift] = []
	if p.path.is_empty():
		return out
	for l: Lift in lifts:
		if Vector2(l.top.x, l.top.z).distance_to(Vector2(p.start().x, p.start().z)) <= START_AREA + 2.0:
			out.append(l)
	return out


## Pistes qui partent de la piste `parent_id` (embranchements), triées par point de départ.
func branches_of(parent_id: int) -> Array[Piste]:
	var out: Array[Piste] = []
	for p: Piste in pistes:
		if p.branch_of == parent_id and p.branch_at >= 0:
			out.append(p)
	out.sort_custom(func(a: Piste, b: Piste) -> bool: return a.branch_at < b.branch_at)
	return out


# --- Aires de départ et embranchements (étape 8) -----------------------------------------------------

## Aire de départ autour de chaque gare amont : une piste part de n'importe quel point de ce disque
## (hors du bâtiment de la gare). Plus aucun plafond de départs : seul l'anti-tresse limite.
const START_AREA: float = 55.0
const START_MIN: float = 16.0      ## un départ reste à 16 m au moins du centre de la gare
const BRANCH_TAIL: int = 8         ## un embranchement part au moins 8 échantillons (80 m) avant l'arrivée
const AUTO_FROMS: int = 4          ## tracé automatique : point touché + 3 points voisins de l'aire
const AUTO_TRIES: int = 4          ## au plus 4 tracés complets essayés par toucher (fluidité sur téléphone)


## Remontée dont l'aire de départ contient `xz` (la gare amont la plus proche), ou null.
func start_area_lift(xz: Vector2) -> Lift:
	var best: Lift = null
	var best_d: float = START_AREA
	for l: Lift in lifts:
		var d: float = Vector2(l.top.x, l.top.z).distance_to(xz)
		if d <= best_d:
			best_d = d
			best = l
	return best


## Départ possible au point touché : {"xz": Vector2, "lift": Lift|null, "parent": Piste|null, "index": int}
## dans l'aire d'une gare amont (point repoussé hors du bâtiment), ou sur une piste existante (point ramené
## sur son axe : embranchement) ; {} sinon. `margin` : tolérance du toucher sur une piste (m).
func start_at(xz: Vector2, margin: float = 6.0) -> Dictionary:
	var l: Lift = start_area_lift(xz)
	if l != null:
		var t: Vector2 = Vector2(l.top.x, l.top.z)
		var v: Vector2 = xz - t
		if v.length() < START_MIN:
			var up: Vector2 = Vector2(l.top.x - l.bottom.x, l.top.z - l.bottom.z)
			v = (v if v.length() > 1.0 else up).normalized() * START_MIN
		return {"xz": t + v, "lift": l, "parent": null, "index": -1}
	var p: Piste = piste_at(xz, margin)
	if p == null:
		return {}
	var k: int = nearest_sample(p, xz)
	if k < 1 or k > p.path.size() - 1 - BRANCH_TAIL:
		return {}
	return {"xz": Vector2(p.path[k].x, p.path[k].z), "lift": null, "parent": p, "index": k}


## Échantillon du tracé de `p` le plus proche de `xz`.
static func nearest_sample(p: Piste, xz: Vector2) -> int:
	var best: int = 0
	var best_d: float = INF
	for i: int in p.path.size():
		var d: float = Vector2(p.path[i].x, p.path[i].z).distance_squared_to(xz)
		if d < best_d:
			best_d = d
			best = i
	return best


## Embranchement d'une piste (calculé, jamais sauvegardé) : piste dont elle part et échantillon de départ.
## Une piste qui part de l'aire d'une gare n'est pas un embranchement.
func annotate_branch(p: Piste) -> void:
	p.branch_of = 0
	p.branch_at = -1
	if p.path.size() < 2:
		return
	var s: Vector2 = Vector2(p.start().x, p.start().z)
	if start_area_lift(s) != null:
		return
	var best_d: float = 4.0
	for o: Piste in pistes:
		if o == p or o.id == p.id or o.path.size() < 2:
			continue
		var k: int = nearest_sample(o, s)
		var d: float = Vector2(o.path[k].x, o.path[k].z).distance_to(s)
		if d < best_d and k <= o.path.size() - 1 - BRANCH_TAIL / 2:
			best_d = d
			p.branch_of = o.id
			p.branch_at = k


## Arrivées possibles en aval de `from` (xz) : côtés des gares aval plus bas d'au moins MIN_DROP,
## les plus proches d'abord (au plus `limit`).
func finish_targets(from: Vector2, limit: int = 4) -> Array[Vector2]:
	var h0: float = heightfield.height_at(from.x, from.y)
	var cand: Array[Vector2] = []
	for l: Lift in lifts:
		for f: Vector2 in finish_points(l):
			if heightfield.height_at(f.x, f.y) < h0 - Piste.MIN_DROP and f.distance_to(from) >= Piste.MIN_LENGTH * 0.7:
				cand.append(f)
	cand.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	if cand.size() > limit:
		cand.resize(limit)
	return cand


## Tracé automatique depuis un départ (aire de gare ou piste) dans la couleur voulue : arrivée au pied de
## remontée le plus proche en aval, sinon jonction avec une piste existante. Si le départ touché ne donne
## rien, essaie d'autres points de la même aire (les plus proches d'abord).
## Renvoie {"points", "join_id", "from"} ou {"error": String, "suggest"?: int}.
func auto_piste(start: Dictionary, difficulty: int) -> Dictionary:
	var froms: Array[Vector2] = [start["xz"] as Vector2]
	var l: Lift = start.get("lift") as Lift
	if l != null:
		var t: Vector2 = Vector2(l.top.x, l.top.z)
		var alt: Array[Vector2] = []
		for r: float in [30.0, 46.0]:
			for k: int in 12:
				alt.append(t + Vector2.from_angle(TAU * float(k) / 12.0 + (0.0 if r < 40.0 else PI / 12.0)) * r)
		var s0: Vector2 = froms[0]
		alt.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(s0) < b.distance_squared_to(s0))
		# Points de l'aire qui descendent : les plus proches du toucher d'abord (au plus 8).
		for a: Vector2 in alt:
			if froms.size() >= AUTO_FROMS:
				break
			if heightfield.height_at(a.x, a.y) < l.top.y - 2.0:
				froms.append(a)
	var parent_id: int = (start.get("parent") as Piste).id if start.get("parent") is Piste else 0
	var first: Dictionary = {}
	var tries: int = 0
	for f: Vector2 in froms:
		if tries >= AUTO_TRIES:
			break
		var ends: Array[Vector2] = finish_targets(f, 2)
		var need_join: bool = ends.is_empty()
		if need_join:
			# Aucun pied de remontée en aval : seule une jonction avec une piste existante convient.
			ends.append(f + _downhill(f) * 400.0)
		for e: Vector2 in ends:
			tries += 1
			var r: Dictionary = route_piste(f, e, difficulty, parent_id)
			if r.has("points") and (not need_join or int(r.get("join_id", 0)) != 0):
				r["from"] = f
				return r
			if first.is_empty() and r.has("error") and not need_join:
				first = r
			if r.has("suggest"):
				return r   # la pente interdit cette couleur ici : inutile d'essayer les points voisins
		if parent_id != 0:
			break
	if first.is_empty():
		return {"error": "Aucun pied de remontée ni piste à rejoindre en aval d'ici : pose une remontée plus bas, ou pars d'une autre gare."}
	return first


## Direction de plus grande pente (xz) au point donné.
func _downhill(xz: Vector2) -> Vector2:
	var e: float = 12.0
	var g: Vector2 = Vector2(heightfield.height_at(xz.x + e, xz.y) - heightfield.height_at(xz.x - e, xz.y),
			heightfield.height_at(xz.x, xz.y + e) - heightfield.height_at(xz.x, xz.y - e))
	return (-g).normalized() if g.length() > 1e-4 else Vector2.DOWN


## Arrivée automatique d'un tracé à la main qui s'arrête en `end` : aimantée au pied d'une remontée
## proche, ou jetée dans la piste touchée (suite de cette piste jusqu'à son arrivée), ou prolongée
## jusqu'au pied de remontée le plus proche en aval. Renvoie les points à ajouter après `end`
## ({"points": PackedVector2Array, "how": String}) ou {"error": String}.
func auto_finish(end: Vector2, exclude_id: int = 0) -> Dictionary:
	var snapped: Variant = snap_point(end, "finish")
	if snapped != null:
		return {"points": PackedVector2Array([snapped as Vector2]), "how": "lift"}
	var p: Piste = piste_at(end, 4.0)
	if p != null and p.id != exclude_id:
		var k: int = nearest_sample(p, end)
		var tail: PackedVector2Array = PackedVector2Array()
		for i: int in range(k, p.path.size() - 1, 3):
			tail.append(Vector2(p.path[i].x, p.path[i].z))
		tail.append(Vector2(p.finish().x, p.finish().z))
		return {"points": tail, "how": "piste", "id": p.id}
	for f: Vector2 in finish_targets(end, 2):
		if f.distance_to(end) < 700.0:
			var pts: PackedVector2Array = PackedVector2Array()
			var n: int = maxi(1, int(f.distance_to(end) / 60.0))
			for i: int in range(1, n + 1):
				pts.append(end.lerp(f, float(i) / float(n)))
			return {"points": pts, "how": "lift"}
	return {"error": "Rien à rejoindre en aval : finis la piste au pied d'une remontée ou sur une autre piste."}


## Pistes qui ramènent à la gare aval de la remontée.
func pistes_returning_to(l: Lift) -> Array[Piste]:
	var out: Array[Piste] = []
	for p: Piste in pistes:
		if Vector2(p.finish().x, p.finish().z).distance_to(Vector2(l.bottom.x, l.bottom.z)) <= LINK_RADIUS:
			out.append(p)
	return out


## Points de départ définis à la gare amont, en éventail autour d'elle : 3 pour un téléski (gauche,
## face, droite), 4 pour un télésiège. Angles (°) mesurés depuis l'axe montant de la ligne.
const START_FAN: Dictionary = {Lift.Kind.TBAR: [-100.0, 0.0, 100.0], Lift.Kind.CHAIR: [-115.0, -45.0, 45.0, 115.0],
	Lift.Kind.CARPET: [0.0], Lift.Kind.GONDOLA: [-115.0, -45.0, 45.0, 115.0],
	Lift.Kind.CABLE_CAR: [-115.0, -45.0, 45.0, 115.0]}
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
## (n branches d'amplitude latérale croissante, virages adoucis). Anti-tresse (PisteRouter) : un tracé qui
## longe une piste existante ou en croise plus d'une est écarté ; les autres sont notés (longueur, écart
## latéral du couloir, croisement, voisinage parallèle) et le meilleur gagne. Si aucun tracé propre
## n'existe, ou si le meilleur double une piste voisine, la piste rejoint une piste existante de même
## direction (jonction) et finit avec elle.
## Renvoie {"points": PackedVector2Array, "join_id": int (0 = sans jonction)} ou {"error": String}.
func route_piste(from: Vector2, to: Vector2, difficulty: int, parent_id: int = 0) -> Dictionary:
	var d: int = clampi(difficulty, 0, 3)
	var lo: int = 99
	var hi: int = -1
	var span: Vector2 = to - from
	if span.length() < Piste.MIN_LENGTH * 0.5:
		return {"error": "Arrivée trop proche du départ : finis la piste plus bas."}
	var router: PisteRouter = PisteRouter.new(self)
	router.branch_parent = parent_id
	var perp: Vector2 = Vector2(-span.y, span.x).normalized()
	var best: Dictionary = {}
	var right_color: int = 0
	var blocked_by: String = ""
	for sh: Vector2 in _route_shapes(ROUTE_LEGS, ROUTE_SWING):
		for side: float in ([1.0] if sh.y == 0.0 else [1.0, -1.0]):
			var pts: PackedVector2Array = _zigzag(from, to, perp * side, int(sh.x), sh.y)
			var p: Piste = Piste.create(heightfield, pts)
			if not p.is_valid():
				continue
			lo = mini(lo, p.difficulty)
			hi = maxi(hi, p.difficulty)
			if p.difficulty != d:
				continue
			check_piste(p)   # emprise (gares, bâtiments) : seulement pour la bonne couleur
			if not p.is_valid():
				continue
			right_color += 1
			var a: Dictionary = router.analyze(p.path)
			if String(a["error"]) != "":
				if blocked_by == "":
					blocked_by = String(a["error"])
				continue
			var score: float = _route_score(p, a, sh.y)
			if best.is_empty() or score < float(best["score"]):
				best = {"points": pts, "join_id": int(a["join_id"]), "score": score, "near": int(a["near"])}
		# Le premier tracé propre sans voisinage parallèle suffit : les formes suivantes sont plus longues.
		if not best.is_empty() and int(best["near"]) == 0 and int(best["join_id"]) == 0 and sh.x >= 2.0:
			break
	# Jonction : aucun tracé propre, ou le meilleur double une piste sur plus de 80 m.
	if router.piste_count() > 0 and (best.is_empty() or int(best["near"]) >= 8):
		var j: Dictionary = _route_join(router, from, to, d)
		if not j.is_empty() and (best.is_empty() or float(j["score"]) < float(best["score"]) + 400.0):
			best = j
	if not best.is_empty():
		return {"points": best["points"], "join_id": int(best["join_id"])}
	var name: String = Piste.difficulty_name(d).to_lower()
	if right_color > 0:
		var why: String = blocked_by.substr(0, 1).to_lower() + blocked_by.substr(1)
		return {"error": "Pas de tracé %s d'ici sans gêner une autre piste (%s). Choisis un autre départ, une autre couleur, ou démolis la piste qui gêne." % [name, why.trim_suffix(".")]}
	if hi < 0:
		return {"error": "Aucun tracé possible d'ici : choisis un autre départ ou finis plus bas."}
	# Message au joueur : pourquoi (seuil de pente) et quelle couleur est possible d'ici (« suggest »).
	if lo > d:
		return {"suggest": lo, "error": "Pas de %s possible ici : la pente dépasse %d %%, même en lacets. Essaie une %s, ou pars d'une remontée plus basse." % [
				name, int(Piste.LIMITS_PCT[d]), Piste.difficulty_name(lo).to_lower()]}
	return {"suggest": hi, "error": "Pas de %s possible ici : la pente reste sous %d %%. Essaie une %s, ou pose une remontée plus haut, dans la partie raide." % [
			name, int(Piste.LIMITS_PCT[d - 1]), Piste.difficulty_name(hi).to_lower()]}


## Formes essayées (branches, écart latéral), ligne directe d'abord.
static func _route_shapes(legs_list: Array[int], swings: Array[float]) -> Array[Vector2]:
	var shapes: Array[Vector2] = [Vector2(1, 0)]
	for legs: int in legs_list:
		for swing: float in swings:
			if swing > 0.0:
				shapes.append(Vector2(legs, swing))
	return shapes


## Note d'un tracé (plus bas = meilleur) : longueur, couloir étroit (écart latéral pénalisé),
## croisement franc toléré mais coûteux, voisinage parallèle (piste qui en double une autre).
func _route_score(p: Piste, a: Dictionary, swing: float) -> float:
	return p.length + swing * 1.5 + float(a["overlap"]) * 60.0 + float(a["crossings"]) * 300.0 + float(a["near"]) * 25.0 \
			+ float(under_lift_samples(p)) * 30.0


## Échantillons d'une piste qui passent sous une ligne de remontée (damé sur l'axe : à moins de 28 m), hors abords
## des gares : une piste qui suit le câble masque la remontée, on préfère l'en écarter.
func under_lift_samples(p: Piste) -> int:
	var n: int = 0
	for l: Lift in lifts:
		var b: Vector2 = Vector2(l.bottom.x, l.bottom.z)
		var t: Vector2 = Vector2(l.top.x, l.top.z)
		for q: Vector3 in p.path:
			var xz: Vector2 = Vector2(q.x, q.z)
			if xz.distance_to(b) > 60.0 and xz.distance_to(t) > 60.0 and _pt_seg(xz, b, t) < 28.0:
				n += 1
	return n


## Meilleure jonction : la piste descend (ligne directe ou petits lacets) jusqu'à une piste existante de
## même direction, puis suit sa fin jusqu'à son arrivée. {} si aucune n'est valide.
func _route_join(router: PisteRouter, from: Vector2, to: Vector2, d: int) -> Dictionary:
	var best: Dictionary = {}
	var shapes: Array[Vector2] = _route_shapes([2, 3, 4], [30.0, 50.0, 75.0])
	for jc: Dictionary in router.join_candidates(heightfield, from, to):
		var jxz: Vector2 = jc["xz"]
		var span: Vector2 = jxz - from
		var perp: Vector2 = Vector2(-span.y, span.x).normalized()
		for sh: Vector2 in shapes:
			var found: bool = false
			for side: float in ([1.0] if sh.y == 0.0 else [1.0, -1.0]):
				var own: PackedVector2Array = _zigzag(from, jxz, perp * side, int(sh.x), sh.y)
				var pts: PackedVector2Array = own.duplicate()
				pts.append_array(jc["tail"] as PackedVector2Array)
				var p: Piste = Piste.create(heightfield, pts)
				if not p.is_valid() or p.difficulty != d:
					continue
				check_piste(p)
				if not p.is_valid():
					continue
				var a: Dictionary = router.analyze(p.path)
				if String(a["error"]) != "" or int(a["join_id"]) == 0:
					continue
				var shared: int = int(a["shared_from"])
				var score: float = float(shared) * Piste.SAMPLE_STEP + float(p.path.size() - shared) * 2.0 \
						+ sh.y * 1.5 + float(under_lift_samples(p)) * 30.0 + float(a["crossings"]) * 300.0 + float(a["near"]) * 25.0
				if best.is_empty() or score < float(best["score"]):
					best = {"points": pts, "join_id": int(a["join_id"]), "score": score, "near": 0}
				found = true
			if found:
				break   # forme la plus simple qui marche pour cette jonction
	return best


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


## Règles d'une piste NOUVELLE (outil de tracé) : emprise (check_piste) et anti-tresse (PisteRouter : pas de piste qui en longe une autre, une seule traversée à
## angle franc). Les pistes déjà construites ou chargées n'y sont pas soumises (aucune perte au chargement).
func check_new_piste(p: Piste) -> void:
	check_piste(p)
	if p.path.size() < 2:
		return
	var s: Vector2 = Vector2(p.start().x, p.start().z)
	annotate_branch(p)   # le départ (aire de gare ou piste) est imposé par l'outil (SkiArea.start_at)
	var router: PisteRouter = PisteRouter.new(self, p.id)
	router.branch_parent = p.branch_of
	var a: Dictionary = router.analyze(p.path)
	if String(a["error"]) != "":
		p.errors.append(String(a["error"]))
	if p.difficulty != Piste.Difficulty.GREEN:
		var src: Lift = start_area_lift(s)
		if src == null:
			var srv: Array[Lift] = lifts_serving(p)
			src = srv[0] if not srv.is_empty() else null
		if src != null and src.green_only():
			p.errors.append("Depuis le %s, seules les pistes vertes sont permises." % String(src.spec()["name"]).to_lower())
	p.join_id = int(a["join_id"])
	p.shared_from = int(a["shared_from"])


## Calcule la jonction éventuelle d'une piste (queue commune avec une piste existante) et son
## embranchement (piste dont elle part), sans la valider.
func annotate_join(p: Piste) -> void:
	annotate_branch(p)
	var router: PisteRouter = PisteRouter.new(self, p.id)
	router.branch_parent = p.branch_of
	var a: Dictionary = router.analyze(p.path)
	p.join_id = int(a["join_id"])
	p.shared_from = int(a["shared_from"])


## Remontée dont un point de départ est à moins de 3 m de `xz`, ou null.
func lift_at_start(xz: Vector2) -> Lift:
	for l: Lift in lifts:
		for q: Vector2 in start_points(l):
			if q.distance_to(xz) < 3.0:
				return l
	return null


## Piste construite qui part du point de départ `xz` (à 2 m près), ou null.
func piste_at_start(xz: Vector2) -> Piste:
	for p: Piste in pistes:
		if Vector2(p.start().x, p.start().z).distance_to(xz) < 2.0:
			return p
	return null


## Chaîne d'une remontée ou d'une piste, pour la mise en avant (toucher un élément) :
## remontée → ses pistes (qui partent de son sommet) → remontées où elles ramènent ;
## piste → remontées qui la desservent + remontées à son arrivée (et la piste rejointe).
## kind : "lift" ou "piste". Renvoie {"lifts": Array[int], "pistes": Array[int]}.
func chain_of(kind: String, id: int) -> Dictionary:
	var ls: Array[int] = []
	var ps: Array[int] = []
	if kind == "lift":
		var l: Lift = get_lift(id)
		if l != null:
			ls.append(l.id)
			for p: Piste in pistes:
				if lifts_serving(p).has(l):
					ps.append(p.id)
					_add_piste_ends(p, ls, ps)
			for p: Piste in pistes_returning_to(l):
				if not ps.has(p.id):
					ps.append(p.id)
	elif kind == "piste":
		var p: Piste = get_piste(id)
		if p != null:
			ps.append(p.id)
			for l: Lift in lifts_serving(p):
				if not ls.has(l.id):
					ls.append(l.id)
			if p.branch_of != 0 and not ps.has(p.branch_of):
				ps.append(p.branch_of)
			_add_piste_ends(p, ls, ps)
	return {"lifts": ls, "pistes": ps}


func _add_piste_ends(p: Piste, ls: Array[int], ps: Array[int]) -> void:
	if p.join_id != 0 and not ps.has(p.join_id):
		ps.append(p.join_id)
	var f: Vector2 = Vector2(p.finish().x, p.finish().z)
	for l: Lift in lifts:
		if f.distance_to(Vector2(l.bottom.x, l.bottom.z)) <= LINK_RADIUS and not ls.has(l.id):
			ls.append(l.id)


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
	var zs: Array[Dictionary] = []
	for z: SpecialZone in zones:
		zs.append(z.to_dict())
	return {"next_id": _next_id, "pistes": ps, "lifts": ls, "zones": zs}


func load_dict(d: Dictionary) -> void:
	for p: Piste in pistes.duplicate():
		remove(p.id)
	for l: Lift in lifts.duplicate():
		remove(l.id)
	for z: SpecialZone in zones.duplicate():
		remove(z.id)
	var loaded: Array[Piste] = []
	for pd: Dictionary in d.get("pistes", []):
		loaded.append(Piste.from_dict(heightfield, pd))
	for ld: Dictionary in d.get("lifts", []):
		var l: Lift = Lift.from_dict(heightfield, ld)
		lifts.append(l)
		lift_added.emit(l)
	# Pistes après les remontées : l'embranchement se déduit des aires de départ et des autres pistes.
	for p: Piste in loaded:
		pistes.append(p)
	for p: Piste in loaded:
		annotate_join(p)
	for p: Piste in loaded:
		piste_added.emit(p)
	# Zones (clé absente des anciennes sauvegardes) : ignorées si leur piste n'existe plus.
	var zraw: Variant = d.get("zones", [])
	for zd: Variant in (zraw as Array if zraw is Array else []):
		if not zd is Dictionary:
			continue
		var z: SpecialZone = SpecialZone.from_dict(zd)
		var zp: Piste = get_piste(z.piste_id)
		if zp == null or z.to_i >= zp.path.size() or z.from_i < 0 or z.from_i >= z.to_i:
			continue
		zones.append(z)
		zone_added.emit(z)
	# L'id suivant ne doit jamais réutiliser un id chargé (sauvegarde modifiée ou incohérente).
	var max_id: int = 0
	for p: Piste in pistes:
		max_id = maxi(max_id, p.id)
	for l: Lift in lifts:
		max_id = maxi(max_id, l.id)
	for z: SpecialZone in zones:
		max_id = maxi(max_id, z.id)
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
