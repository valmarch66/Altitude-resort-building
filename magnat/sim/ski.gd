class_name SkiDomain
extends RefCounted
## Domaine skiable (phase 9) : remontées mécaniques et pistes, dans le Hameau (construites par le joueur) et à
## Val Sorbier (domaine fixe, décrit par le rendu). Simulation pure : aucun nœud ; le relief est lu par
## City.height (fonction fournie par l'assemblage). Sauvegardé dans la ville sous la clé optionnelle `ski`.
## Effets : forfaits (recette mensuelle), attractivité, demande touristique et valeur des parcelles proches des
## gares aval ; à l'ouverture d'une remontée, la commune dessert la gare aval et zone un petit quartier Tourisme.

## Types de remontées. cap : skieurs par jour ; spacing / tower : écart et hauteur des pylônes (rendu) ;
## value : poids de l'effet sur la valeur des parcelles autour de la gare aval.
const LIFTS: Array[Dictionary] = [
	{"id": "teleski", "name": "Télésiège 2 places", "cost": 90000, "days": 30, "upkeep": 900, "cap": 320, "min_len": 120.0, "max_len": 520.0,
		"attract": 2.0, "value": 0.6, "spacing": 44.0, "tower": 7.0,
		"blurb": "Petits sièges à deux pour débutants, pas cher et vite monté."},
	{"id": "tire", "name": "Téléski", "cost": 60000, "days": 25, "upkeep": 600, "cap": 260, "min_len": 100.0, "max_len": 420.0,
		"attract": 1.2, "value": 0.4, "spacing": 40.0, "tower": 6.4,
		"blurb": "Des perches qui tirent les skieurs, skis sur la neige."},
	{"id": "tsd", "name": "Télésiège débrayable", "cost": 720000, "days": 55, "upkeep": 4300, "cap": 1300, "min_len": 200.0, "max_len": 1200.0,
		"attract": 5.5, "value": 1.2, "spacing": 72.0, "tower": 11.0,
		"blurb": "Les sièges ralentissent en gare et filent sur la ligne."},
	{"id": "telesiege", "name": "Télésiège 4 places", "cost": 320000, "days": 45, "upkeep": 2600, "cap": 900, "min_len": 200.0, "max_len": 950.0,
		"attract": 4.0, "value": 1.0, "spacing": 64.0, "tower": 10.0,
		"blurb": "Sièges quatre places : le cœur d'un vrai domaine."},
	{"id": "telecabine", "name": "Télécabine", "cost": 900000, "days": 60, "upkeep": 6500, "cap": 1500, "min_len": 300.0, "max_len": 1600.0,
		"attract": 7.0, "value": 1.4, "spacing": 105.0, "tower": 15.0,
		"blurb": "Cabines chauffées depuis le village : la station change de dimension."},
]
const COLOR_NAMES: Array[String] = ["Verte", "Bleue", "Rouge", "Noire"]
## Pente visée par le tracé automatique (dénivelé / distance), et largeur damée (m).
const COLOR_SLOPE: Array[float] = [0.18, 0.30, 0.44, 0.60]
const COLOR_WIDTH: Array[float] = [34.0, 32.0, 28.0, 24.0]
const PISTE_BASE: int = 10000
const PISTE_PER_M: Array[int] = [18, 20, 24, 28]
const PISTE_DAYS: int = 20
const MAX_PISTES: int = 4
const STEP: float = 12.0            ## pas du tracé automatique (m)
const LIFT_NAMES: Array[String] = ["de la Combe", "du Lac Blanc", "des Crêtes", "du Plan", "de l'Aiguille", "du Col",
	"des Marmottes", "de la Pointe", "du Grand Pré", "des Lanches"]
const PISTE_NAMES: Array[String] = ["Gentiane", "Myrtille", "Lièvre blanc", "Chamois", "Edelweiss", "Bouquetin", "Lagopède",
	"Arolle", "Mélèze", "Tétras", "Renard", "Aigle", "Cristal", "Sorbier"]

## Remontées : {kind, a: Vector2 (gare aval), b: Vector2 (gare amont), left, days, name, orig}
var lifts: Array[Dictionary] = []
## Pistes : {lift, color, pts: PackedVector2Array, w, left, days, name, orig}
var pistes: Array[Dictionary] = []
var last: Dictionary = {}      ## dernier bilan mensuel des forfaits
var version: int = 0           ## change à chaque modification visible
var pass_price: int = 24       ## forfait journée (€), fixé par le joueur (voir Resort)
var power: float = 1.0         ## entretien, baissé par votre centrale (Firms.refresh, non sauvegardé)
var reach: float = 1.0         ## neige du territoire et forfait commun du groupe (Region.refresh, non sauvegardé)
var saver: float = 0.0         ## part d'entretien économisée par votre équipe (Team.refresh, non sauvegardé)
var coach: float = 1.0         ## skieurs amenés par vos autocars
var works: Dictionary = {}     ## équipements du domaine : identifiant -> jours de travaux restants (0 : ouvert)
var level: int = 1             ## niveau de la station, de 1 à 10 (SkiPlan)
var level_left: int = 0        ## jours de travaux restants pour le niveau suivant
var offers: Dictionary = {}    ## offres en cours (Resort.OFFERS) : identifiant -> vrai
var history: Array[int] = []   ## résultat net des 24 derniers mois


static func lift_def(kind: String) -> Dictionary:
	for d: Dictionary in LIFTS:
		if String(d["id"]) == kind:
			return d
	return LIFTS[0]


## Domaine de départ du Hameau : le petit télésiège de la commune et sa piste verte.
static func hameau_start() -> SkiDomain:
	var s: SkiDomain = SkiDomain.new()
	s.lifts.append({"kind": "teleski", "a": City.lift_a(), "b": City.lift_b(), "left": 0, "days": 1,
		"name": "Télésiège des Arcelles" if City.place == 0 else "Télésiège %s" % Region.of_name(City.place), "orig": true})
	s.pistes.append({"lift": 0, "color": 0, "pts": trace(City.lift_b(), City.lift_a(), 0, 1.0, [[City.lift_a(), City.lift_b()]]), "w": COLOR_WIDTH[0],
		"left": 0, "days": 1, "name": "Les Arcelles" if City.place == 0 else "La Première", "orig": true})
	return s


# =============================================================================================
# Lecture
# =============================================================================================

func is_open(i: int) -> bool:
	return i >= 0 and i < lifts.size() and int(lifts[i]["left"]) <= 0


func piste_open(i: int) -> bool:
	return int(pistes[i]["left"]) <= 0 and is_open(int(pistes[i]["lift"]))


func pistes_of(lift: int) -> int:
	var n: int = 0
	for p: Dictionary in pistes:
		if int(p["lift"]) == lift:
			n += 1
	return n


func open_pistes_of(lift: int) -> int:
	var n: int = 0
	for i: int in pistes.size():
		if int(pistes[i]["lift"]) == lift and piste_open(i):
			n += 1
	return n


## Débit utile d'une remontée (skieurs par jour) : une remontée sans piste ouverte sert peu.
func lift_capacity(i: int) -> float:
	if not is_open(i):
		return 0.0
	var n: int = open_pistes_of(i)
	return float(lift_def(String(lifts[i]["kind"]))["cap"]) * minf(1.0, 0.35 + 0.3 * float(n))


func capacity(player_only: bool = false) -> float:
	var t: float = 0.0
	for i: int in lifts.size():
		if player_only and bool(lifts[i].get("orig", false)):
			continue
		t += lift_capacity(i)
	return t


## Débit des remontées hors plan de station (celle d'origine et celles tracées par le joueur).
func own_capacity() -> float:
	var t: float = 0.0
	for i: int in lifts.size():
		if not lifts[i].has("lvl"):
			t += lift_capacity(i)
	return t


func upkeep() -> int:
	var t: int = 0
	for i: int in lifts.size():
		if not bool(lifts[i].get("orig", false)) and is_open(i):
			t += int(lift_def(String(lifts[i]["kind"]))["upkeep"])
	return t


## Attractivité apportée par le domaine du joueur (le petit télésiège compte déjà dans le hameau).
func attract_bonus() -> float:
	var a: float = 0.0
	for i: int in lifts.size():
		if is_open(i) and not bool(lifts[i].get("orig", false)):
			a += float(lift_def(String(lifts[i]["kind"]))["attract"])
	for j: int in pistes.size():
		if piste_open(j) and not bool(pistes[j].get("orig", false)):
			a += 0.8
	return a


## Clientèle de ski en plus (demande d'hébergements touristiques).
func ski_demand() -> float:
	return capacity(true) * 0.28


## Bonus de valeur (fraction) d'une parcelle selon sa distance aux gares aval des remontées ouvertes :
## jusqu'à +35 % au pied d'une télécabine, rien au-delà de 240 m. La vieille remontée du hameau est déjà dans les prix.
func value_bonus(c: Vector2) -> float:
	var v: float = 0.0
	for i: int in lifts.size():
		var l: Dictionary = lifts[i]
		if bool(l.get("orig", false)) or not is_open(i):
			continue
		var w: float = float(lift_def(String(l["kind"]))["value"])
		v += 0.25 * w * clampf(1.0 - c.distance_to(l["a"] as Vector2) / 240.0, 0.0, 1.0)
	return minf(v, 0.5)


# =============================================================================================
# Construction
# =============================================================================================

func lift_error(g: Game, city: City, kind: String, a: Vector2, b: Vector2) -> String:
	var d: Dictionary = lift_def(kind)
	var length: float = a.distance_to(b)
	if a.x < -690.0 or a.x > 690.0 or a.y < -900.0 or a.y > 380.0 or b.x < -690.0 or b.x > 690.0 or b.y < -1060.0:
		return "Hors du domaine skiable."
	if length < float(d["min_len"]):
		return "Trop court : au moins %d m pour un %s." % [int(d["min_len"]), String(d["name"]).to_lower()]
	if length > float(d["max_len"]):
		return "Trop long : %d m au plus pour un %s." % [int(d["max_len"]), String(d["name"]).to_lower()]
	if City.relief.is_valid():
		var rise: float = City.height(b.x, b.y) - City.height(a.x, a.y)
		if rise < length * 0.1:
			return "La gare amont doit être plus haut dans la pente (dénivelé %d m)." % int(rise)
	for l: Dictionary in lifts:
		var la: Vector2 = l["a"]
		var lb: Vector2 = l["b"]
		if Geometry2D.segment_intersects_segment(a, b, la, lb) != null:
			return "Le tracé croise une autre remontée."
		for q: Vector2 in [a, b]:
			if Geometry2D.get_closest_point_to_segment(q, la, lb).distance_to(q) < 14.0:
				return "Trop près d'une autre remontée."
	if city != null:
		for p: int in City.parcel_count():
			var c: Vector2 = City.center(p)
			if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < 16.0 and not city.is_empty(p):
				return "Des bâtiments gênent le tracé de la remontée."
	if g != null and g.cash < int(d["cost"]):
		return "Il vous manque %s." % Catalog.money(int(d["cost"]) - g.cash)
	return ""


func build_lift(g: Game, city: City, kind: String, a: Vector2, b: Vector2) -> String:
	var err: String = lift_error(g, city, kind, a, b)
	if err != "":
		return err
	var d: Dictionary = lift_def(kind)
	g.cash -= int(d["cost"])
	var n: int = lifts.size()
	var nm: String = "%s %s" % [String(d["name"]).get_slice(" ", 0), LIFT_NAMES[n % LIFT_NAMES.size()]]
	lifts.append({"kind": kind, "a": a, "b": b, "left": int(d["days"]), "days": int(d["days"]), "name": nm, "orig": false})
	apply(city)
	version += 1
	g.flags["ski_lift"] = true
	g.push_news("Chantier du %s lancé : ouverture dans %s." % [nm, Catalog.days(int(d["days"]))], "good")
	g.changed.emit()
	return ""


## Remontée dont la gare amont est la plus proche de `p` (à moins de `radius` m), ou -1.
func lift_top_near(p: Vector2, radius: float = 45.0) -> int:
	var best: int = -1
	var bd: float = radius
	for i: int in lifts.size():
		var dd: float = (lifts[i]["b"] as Vector2).distance_to(p)
		if dd < bd:
			bd = dd
			best = i
	return best


## Côté du tracé d'une nouvelle piste (alterne à gauche et à droite de la remontée, de plus en plus loin).
func piste_side(lift: int) -> float:
	var n: int = pistes_of(lift)
	var s: float = 1.0 if n % 2 == 0 else -1.0
	return s * (1.0 + 0.9 * floorf(float(n) / 2.0))


## Tracé automatique de la piste d'une remontée, selon la couleur.
func piste_path(lift: int, color: int) -> PackedVector2Array:
	var l: Dictionary = lifts[lift]
	var avoid: Array[Array] = []
	for o: Dictionary in lifts:
		avoid.append([o["a"], o["b"]])
	var pad: Vector2 = Sectors.at(City.place, "alpage")
	avoid.append([pad - Vector2(34.0, 34.0), pad + Vector2(34.0, 34.0)])
	avoid.append([pad - Vector2(34.0, -34.0), pad + Vector2(34.0, -34.0)])
	return trace(l["b"] as Vector2, l["a"] as Vector2, color, piste_side(lift), avoid)


static func path_length(pts: PackedVector2Array) -> float:
	var t: float = 0.0
	for i: int in pts.size() - 1:
		t += pts[i].distance_to(pts[i + 1])
	return t


static func piste_cost(pts: PackedVector2Array, color: int) -> int:
	return PISTE_BASE + int(path_length(pts) * float(PISTE_PER_M[clampi(color, 0, 3)]) / 100.0) * 100


## Pente moyenne et maximale (sur 36 m) d'un tracé, en fraction.
static func slopes(pts: PackedVector2Array) -> Vector2:
	if pts.size() < 2 or not City.relief.is_valid():
		return Vector2.ZERO
	var length: float = path_length(pts)
	var drop: float = City.height(pts[0].x, pts[0].y) - City.height(pts[pts.size() - 1].x, pts[pts.size() - 1].y)
	var mx: float = 0.0
	var span: int = 3
	for i: int in range(0, pts.size() - span):
		var dd: float = 0.0
		for k: int in span:
			dd += pts[i + k].distance_to(pts[i + k + 1])
		var dh: float = City.height(pts[i].x, pts[i].y) - City.height(pts[i + span].x, pts[i + span].y)
		mx = maxf(mx, dh / maxf(dd, 1.0))
	return Vector2(drop / maxf(length, 1.0), mx)


func piste_error(g: Game, city: City, lift: int, color: int, pts: PackedVector2Array) -> String:
	if lift < 0 or lift >= lifts.size():
		return "Touchez la gare amont d'une remontée."
	if pistes_of(lift) >= MAX_PISTES:
		return "Cette remontée dessert déjà %d pistes." % MAX_PISTES
	if pts.size() < 3:
		return "Tracé impossible."
	if city != null:
		var hw: float = COLOR_WIDTH[clampi(color, 0, 3)] * 0.5
		for p: int in City.parcel_count():
			if city.bld[p] < 0 and city.feature[p] != City.F_CIVIC:
				continue
			var c: Vector2 = City.center(p)
			for i: int in pts.size() - 1:
				if Geometry2D.get_closest_point_to_segment(c, pts[i], pts[i + 1]).distance_to(c) < hw + 6.0:
					return "Le tracé traverse des bâtiments : choisissez une autre couleur ou une autre remontée."
	if g != null and g.cash < piste_cost(pts, color):
		return "Il vous manque %s." % Catalog.money(piste_cost(pts, color) - g.cash)
	return ""


func build_piste(g: Game, city: City, lift: int, color: int) -> String:
	var pts: PackedVector2Array = piste_path(lift, color) if lift >= 0 and lift < lifts.size() else PackedVector2Array()
	var err: String = piste_error(g, city, lift, color, pts)
	if err != "":
		return err
	var cost: int = piste_cost(pts, color)
	g.cash -= cost
	var nm: String = PISTE_NAMES[pistes.size() % PISTE_NAMES.size()]
	pistes.append({"lift": lift, "color": color, "pts": pts, "w": COLOR_WIDTH[color], "left": PISTE_DAYS, "days": PISTE_DAYS,
		"name": nm, "orig": false})
	version += 1
	g.flags["ski_piste"] = true
	g.push_news("Piste %s « %s » en travaux (%s) : damée et balisée dans %s." % [COLOR_NAMES[color].to_lower(), nm,
		Catalog.money(cost), Catalog.days(PISTE_DAYS)], "good")
	g.changed.emit()
	return ""


## Tracé automatique d'une piste de `top` vers `bottom` : à chaque pas, la direction qui suit au mieux la pente
## visée par la couleur (une verte traverse en lacets doux, une noire plonge dans la ligne de pente), sans
## s'éloigner du but ni frôler une remontée. Sans relief, ligne directe.
static func trace(top: Vector2, bottom: Vector2, color: int, side: float, avoid: Array) -> PackedVector2Array:
	var down: Vector2 = (bottom - top).normalized()
	var perp: Vector2 = Vector2(-down.y, down.x)
	var start: Vector2 = top + perp * 20.0 * side + down * 12.0
	var goal: Vector2 = bottom + perp * 24.0 * side - down * 10.0
	var target: float = COLOR_SLOPE[clampi(color, 0, 3)]
	var pts: PackedVector2Array = PackedVector2Array([top + down * 6.0, start])
	var p: Vector2 = start
	var heading: Vector2 = (goal - start).normalized()
	var relief: bool = City.relief.is_valid()
	for i: int in 260:
		var to_goal: Vector2 = goal - p
		var dist: float = to_goal.length()
		if dist < STEP * 1.5:
			break
		var gdir: Vector2 = to_goal / dist
		var best: Vector2 = gdir
		var best_s: float = INF
		for k: int in range(-6, 7):
			var d: Vector2 = gdir.rotated(deg_to_rad(float(k) * 11.0))
			if d.dot(heading) < 0.6:
				continue
			var q: Vector2 = p + d * STEP
			# Une piste ne passe jamais sous une remontée.
			var crosses: bool = false
			for seg0: Variant in avoid:
				var sa0: Array = seg0 as Array
				if Geometry2D.segment_intersects_segment(p, q, sa0[0] as Vector2, sa0[1] as Vector2) != null:
					crosses = true
			if crosses:
				continue
			var score: float = (1.0 - d.dot(gdir)) * 1.4
			if relief:
				var sl: float = (City.height(p.x, p.y) - City.height(q.x, q.y)) / STEP
				score += absf(sl - target) * 7.0
				if sl < 0.0:
					score += 4.0
			# Garder un cap vers le but : plus on approche, plus il compte.
			score += maxf(0.0, (goal - q).length() - (dist - STEP * 0.35)) * 0.35
			score += (1.0 - smoothstep(0.0, 400.0, dist)) * (1.0 - d.dot(gdir)) * 2.5
			for seg: Variant in avoid:
				var sa: Array = seg as Array
				var dl: float = Geometry2D.get_closest_point_to_segment(q, sa[0] as Vector2, sa[1] as Vector2).distance_to(q)
				if dl < 16.0:
					score += (16.0 - dl) * 0.6
			if score < best_s:
				best_s = score
				best = d
		heading = heading.lerp(best, 0.7).normalized()
		p += heading * STEP
		pts.append(p)
	pts.append(goal)
	return smooth(pts)


## Lissage (moyenne pondérée, extrémités conservées), puis arrondi au décimètre (sauvegarde stable).
static func smooth(pts: PackedVector2Array) -> PackedVector2Array:
	var cur: PackedVector2Array = pts
	for it: int in 2:
		var out: PackedVector2Array = PackedVector2Array([cur[0]])
		for i: int in range(1, cur.size() - 1):
			out.append(cur[i - 1] * 0.25 + cur[i] * 0.5 + cur[i + 1] * 0.25)
		out.append(cur[cur.size() - 1])
		cur = out
	var r: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in cur:
		r.append(Vector2(snappedf(q.x, 0.1), snappedf(q.y, 0.1)))
	return r


# =============================================================================================
# Temps
# =============================================================================================

func step_day(g: Game, city: City) -> void:
	for i: int in lifts.size():
		var l: Dictionary = lifts[i]
		var left: int = int(l["left"])
		if left <= 0:
			continue
		left -= 1
		l["left"] = left
		if left % 5 == 0:
			version += 1   # pylônes et câble montent à l'écran
		if left <= 0 and l.has("lvl"):
			version += 1
		elif left <= 0:
			_open_lift(g, city, i)
	for j: int in pistes.size():
		var p: Dictionary = pistes[j]
		var lf: int = int(p["left"])
		if lf <= 0:
			continue
		lf -= 1
		p["left"] = lf
		if lf <= 0 and p.has("lvl"):
			version += 1
		elif lf <= 0:
			version += 1
			g.push_news("Piste %s « %s » ouverte : damée, balisée, les premiers skieurs descendent." % [
				COLOR_NAMES[int(p["color"])].to_lower(), String(p["name"])], "good")
	SkiPlan.step_day(g, city, self)
	Resort.step_day(g, self)
	if g.day % Catalog.DAYS_PER_MONTH == 0:
		Resort.close_month(g, city, self)


func _open_lift(g: Game, city: City, i: int) -> void:
	var l: Dictionary = lifts[i]
	version += 1
	var before: int = city.holdings_without_lift(g, i) if city != null else 0
	var extra: String = ""
	if city != null:
		var z: int = _emerge_quarter(city, l["a"] as Vector2)
		if z > 0:
			extra = " La commune dessert la gare et zone %d parcelles Tourisme autour : un quartier de front de neige va naître." % z
	if city != null:
		var up: int = city.holdings(g) - before
		if up > 0:
			extra += " Vos terrains et vos biens autour prennent %s." % Catalog.money(up)
	g.push_news("Le %s ouvre !%s" % [String(l["name"]), extra], "good")
	g.flags["ski_lift_open"] = true


## À l'ouverture : route de desserte jusqu'à la gare aval et parcelles libres voisines zonées Tourisme.
func _emerge_quarter(city: City, a: Vector2) -> int:
	var station: Vector2i = City.node_at(a.x, a.y)
	if station.x < 0:
		return 0
	var best: Vector2i = Vector2i(-1, -1)
	var bd: float = INF
	for i: int in City.NX + 1:
		for j: int in City.NZ + 1:
			var n: Vector2i = Vector2i(i, j)
			if not city.node_on_road(n):
				continue
			var dd: float = City.node_pos(i, j).distance_to(a)
			if dd < bd:
				bd = dd
				best = n
	if best.x >= 0 and best != station and bd < 260.0:
		var added: bool = false
		for k: int in City.road_path(best, station):
			if not city.roads.has(k):
				city.roads[k] = City.ROAD_STREET
				added = true
		if added:
			city.road_version += 1
	var zoned: int = 0
	var cands: Array[int] = []
	for p: int in City.parcel_count():
		var c: Vector2 = City.center(p)
		if c.distance_to(a) < 90.0 and city.zone[p] == City.Z_NONE and city.owner[p] == City.COMMUNE and city.is_empty(p) \
				and city.buildable[p] and city.feature[p] == City.F_NONE:
			cands.append(p)
	cands.sort_custom(func(x: int, y: int) -> bool: return City.center(x).distance_to(a) < City.center(y).distance_to(a))
	for p2: int in cands:
		if zoned >= 6:
			break
		city.zone[p2] = City.Z_TOUR
		zoned += 1
	city.version += 1
	return zoned


## Parcelles sous les câbles : plus constructibles (à rappeler après chargement).
func apply(city: City) -> void:
	if city == null or city.buildable.size() != City.parcel_count():
		return
	for l: Dictionary in lifts:
		if bool(l.get("orig", false)):
			continue
		for p: int in City.parcel_count():
			var c: Vector2 = City.center(p)
			if Geometry2D.get_closest_point_to_segment(c, l["a"] as Vector2, l["b"] as Vector2).distance_to(c) < 16.0:
				city.buildable[p] = false


## Avancement du chantier d'une remontée (0..1).
func lift_progress(i: int) -> float:
	var l: Dictionary = lifts[i]
	return clampf(1.0 - float(l["left"]) / float(maxi(1, int(l["days"]))), 0.0, 1.0)


# =============================================================================================
# Sauvegarde
# =============================================================================================

func to_dict() -> Dictionary:
	var ls: Array = []
	for l: Dictionary in lifts:
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		ls.append({"kind": l["kind"], "a": [a.x, a.y], "b": [b.x, b.y], "left": l["left"], "days": l["days"], "name": l["name"],
			"orig": l.get("orig", false)})
		if l.has("lvl"):
			(ls[ls.size() - 1] as Dictionary)["lvl"] = l["lvl"]
	var ps: Array = []
	for p: Dictionary in pistes:
		var pts: Array = []
		for q: Vector2 in (p["pts"] as PackedVector2Array):
			pts.append([q.x, q.y])
		ps.append({"lift": p["lift"], "color": p["color"], "pts": pts, "w": p["w"], "left": p["left"], "days": p["days"],
			"name": p["name"], "orig": p.get("orig", false)})
		if p.has("lvl"):
			(ps[ps.size() - 1] as Dictionary)["lvl"] = p["lvl"]
	return {"level": level, "level_left": level_left, "offers": offers.keys(), "lifts": ls, "pistes": ps, "last": last.duplicate(), "pass_price": pass_price, "works": works.duplicate(), "history": history.duplicate()}


static func _v2(v: Variant, dflt: Vector2) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float((v as Array)[0]), float((v as Array)[1]))
	return dflt


## Partie sans clé `ski` (ancienne sauvegarde) : domaine de départ.
static func from_dict(d: Dictionary) -> SkiDomain:
	if not d.has("lifts"):
		return hameau_start()
	var s: SkiDomain = SkiDomain.new()
	for v: Variant in (d.get("lifts", []) as Array):
		if not v is Dictionary:
			continue
		var e: Dictionary = v
		s.lifts.append({"kind": String(lift_def(String(e.get("kind", "teleski")))["id"]), "a": _v2(e.get("a"), City.lift_a()),
			"b": _v2(e.get("b"), City.lift_b()), "left": int(e.get("left", 0)), "days": maxi(1, int(e.get("days", 1))),
			"name": String(e.get("name", "Télésiège")).replace("Téléski", "Télésiège"), "orig": bool(e.get("orig", false))})
		if e.has("lvl"):
			s.lifts[s.lifts.size() - 1]["lvl"] = int(e["lvl"])
	for v2: Variant in (d.get("pistes", []) as Array):
		if not v2 is Dictionary:
			continue
		var e2: Dictionary = v2
		var pts: PackedVector2Array = PackedVector2Array()
		for q: Variant in (e2.get("pts", []) as Array):
			pts.append(_v2(q, Vector2.ZERO))
		var lift: int = int(e2.get("lift", 0))
		if pts.size() < 2 or lift < 0 or lift >= s.lifts.size():
			continue
		var col: int = clampi(int(e2.get("color", 0)), 0, 3)
		s.pistes.append({"lift": lift, "color": col, "pts": pts, "w": float(e2.get("w", COLOR_WIDTH[col])),
			"left": int(e2.get("left", 0)), "days": maxi(1, int(e2.get("days", 1))), "name": String(e2.get("name", "Piste")),
			"orig": bool(e2.get("orig", false))})
		if e2.has("lvl"):
			s.pistes[s.pistes.size() - 1]["lvl"] = int(e2["lvl"])
	s.level = clampi(int(d.get("level", 1)), 1, SkiPlan.MAX_LEVEL)
	s.level_left = maxi(0, int(d.get("level_left", 0)))
	for of: Variant in (d.get("offers", []) as Array):
		if not Resort.offer(String(of)).is_empty():
			s.offers[String(of)] = true
	s.last = (d.get("last", {}) as Dictionary).duplicate()
	s.pass_price = clampi(int(d.get("pass_price", Resort.fair_price(s))), Resort.PRICE_MIN, Resort.PRICE_MAX)
	for w: Variant in (d.get("works", {}) as Dictionary):
		if not Resort.upgrade(String(w)).is_empty():
			s.works[String(w)] = int((d["works"] as Dictionary)[w])
	for h: Variant in (d.get("history", []) as Array):
		s.history.append(int(h))
	return s
