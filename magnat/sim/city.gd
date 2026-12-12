class_name City
extends RefCounted
## Ville du mode « Hameau » : grille de parcelles de 24 m sur le fond de vallée, routes tracées par le joueur
## (segments entre les coins des parcelles), zonage, propriétaires, chantiers, demande et croissance.
## Simulation pure : aucun nœud, aléatoire via le SimRng de la partie. Tout est sérialisé (to_dict / from_dict).
## Un bâtiment terminé est un Building + des Lot du système existant (location, revente, travaux).

const CELL: float = 24.0
const X0: float = -312.0
const Z0: float = -216.0
const NX: int = 26   ## parcelles en x
const NZ: int = 25   ## parcelles en z
const ROAD_COST: int = 6000          ## par tronçon de 24 m
const DOWN_PCT: float = 0.15         ## apport exigé sur un chantier, le reste financé par la banque à la livraison
const GROWTH_EVERY: int = 6          ## jours entre deux décisions des promoteurs

# Zones
const Z_NONE: int = 0
const Z_RES: int = 1
const Z_COM: int = 2
const Z_TOUR: int = 3
const Z_ART: int = 4
const Z_NATURE: int = 5
const ZONE_NAMES: Array[String] = ["Sans zone", "Résidentiel", "Commerce", "Tourisme", "Artisanat", "Nature"]
const ZONE_PRICE: Array[float] = [1.0, 1.1, 1.25, 1.3, 0.9, 0.75]

# Propriétaires de parcelles (mêmes codes que Lot.owner, plus la commune).
const COMMUNE: int = -2
const PRIVATE: int = -1
const PLAYER: int = 0

# Éléments posés sur une parcelle sans bâtiment
const F_NONE: int = 0
const F_PLACE: int = 1
const F_CHAPEL: int = 2
const F_LIFT: int = 3

## Téléski du hameau (gare aval, gare amont).
const LIFT_BOTTOM: Vector2 = Vector2(48.0, -200.0)
const LIFT_TOP: Vector2 = Vector2(22.0, -440.0)
## Centre du hameau (la chapelle).
const CENTER: Vector2 = Vector2(12.0, -12.0)

const TIERS: Array[Dictionary] = [
	{"name": "Hameau", "pop": 0},
	{"name": "Village", "pop": 80},
	{"name": "Commune", "pop": 220},
]

## Catalogue de construction. cost : coût du chantier (€) ; days : durée ; prog : gabarit du chantier au rendu.
const ITEMS: Array[Dictionary] = [
	{"id": "chalet", "name": "Chalet", "short": "Chalet", "kind": "chalet", "floors": 2, "w": 12.0, "d": 12.0, "cost": 260000, "days": 60,
		"prog": "chalet", "zone": Z_RES, "blurb": "Chalet familial bois et pierre, se loue à la semaine l'hiver."},
	{"id": "immeuble", "name": "Petit immeuble", "short": "Immeuble", "kind": "immeuble", "floors": 3, "w": 18.0, "d": 12.0, "cost": 720000, "days": 110,
		"prog": "saisonniers", "zone": Z_RES, "blurb": "Un local au rez-de-chaussée et quatre appartements."},
	{"id": "residence", "name": "Résidence", "short": "Résidence", "kind": "residence", "floors": 4, "w": 21.0, "d": 14.0, "cost": 1450000, "days": 150,
		"prog": "collectif", "zone": Z_TOUR, "blurb": "Grands appartements et penthouse, clientèle touristique."},
	{"id": "hotel", "name": "Hôtel", "short": "Hôtel", "kind": "hotel", "floors": 4, "w": 21.0, "d": 15.0, "cost": 2600000, "days": 180,
		"prog": "collectif", "zone": Z_TOUR, "blurb": "Quarante chambres : beaucoup de touristes et d'emplois."},
	{"id": "commerce", "name": "Commerce", "short": "Commerce", "kind": "immeuble", "floors": 1, "w": 15.0, "d": 11.0, "cost": 210000, "days": 45,
		"prog": "chalet", "zone": Z_COM, "blurb": "Un local de plain-pied : boulangerie, bar, boutique..."},
	{"id": "garage", "name": "Garages", "short": "Garages", "kind": "garages", "floors": 1, "w": 20.0, "d": 7.0, "cost": 85000, "days": 30,
		"prog": "chalet", "zone": Z_ART, "blurb": "Cinq boxes fermés, petits loyers réguliers."},
	{"id": "parking", "name": "Parking", "short": "Parking", "kind": "parking", "floors": 1, "w": 20.0, "d": 16.0, "cost": 150000, "days": 40,
		"prog": "chalet", "zone": Z_ART, "blurb": "Dix places couvertes louées à l'année."},
	{"id": "place", "name": "Place publique", "short": "Place", "kind": "place", "floors": 0, "w": 22.0, "d": 22.0, "cost": 45000, "days": 0,
		"prog": "", "zone": Z_NONE, "blurb": "Fontaine, bancs et sapin décoré : le quartier gagne en attrait."},
]

const NAMES: Array[String] = ["les Gentianes", "les Mélèzes", "l'Arolle", "les Clarines", "la Joubarbe", "les Airelles",
	"le Chardon Bleu", "la Gélinotte", "le Lagopède", "les Myosotis", "la Soldanelle", "le Bouquetin", "le Chamois",
	"l'Épilobe", "les Rhododendrons", "la Fontaine", "le Pré Fleuri", "l'Edelweiss", "la Marmotte", "le Vieux Four",
	"les Sorbiers", "le Lys Martagon", "la Grange Haute", "le Torrent", "les Campanules", "le Grand Pré"]
## Personnes par lot habité (capacité d'accueil) et emplois par lot.
const PEOPLE: Dictionary = {"studio": 1.6, "t2": 2.4, "t3": 3.4, "duplex": 4.0, "penthouse": 4.0, "chalet": 4.5,
	"chalet_luxe": 5.0, "ferme": 5.0}
const JOBS: Dictionary = {"commerce": 4.0, "venue": 8.0, "hotel": 22.0, "ferme": 1.5, "garage": 0.3, "parking": 0.2}

## Relief du terrain (fonction hauteur(x, z)), fourni par l'assemblage : la simulation ne dépend pas du rendu.
## Sans relief, la vallée est plate et tout est constructible.
static var relief: Callable = Callable()

var zone: Array[int] = []
var owner: Array[int] = []
var bld: Array[int] = []        ## bâtiment posé sur la parcelle, ou -1
var feature: Array[int] = []    ## place publique, chapelle, téléski
var roads: Dictionary = {}      ## clé de tronçon -> true
var sites: Dictionary = {}      ## id de bâtiment (texte) -> chantier {item, owner, parcel, cost, down}
var buildable: Array[bool] = [] ## recalculé depuis le relief (non sauvegardé)
var pop: int = 0
var tourists: int = 0
var jobs: int = 0
var beds: int = 0
var shops: int = 0
var demand_res: float = 0.0
var demand_com: float = 0.0
var demand_tour: float = 0.0
var tier: int = 0
var growth_cd: int = GROWTH_EVERY
var built_npc: int = 0
var version: int = 0            ## change à chaque modification visible (le rendu se met à jour)
var road_version: int = 0


# =============================================================================================
# Grille
# =============================================================================================

static func parcel_count() -> int:
	return NX * NZ


static func pidx(i: int, j: int) -> int:
	return j * NX + i


static func p_i(p: int) -> int:
	return p % NX


static func p_j(p: int) -> int:
	return p / NX


static func center(p: int) -> Vector2:
	return Vector2(X0 + (float(p_i(p)) + 0.5) * CELL, Z0 + (float(p_j(p)) + 0.5) * CELL)


static func node_pos(i: int, j: int) -> Vector2:
	return Vector2(X0 + float(i) * CELL, Z0 + float(j) * CELL)


## Parcelle sous un point du sol, ou -1.
static func parcel_at(x: float, z: float) -> int:
	var i: int = floori((x - X0) / CELL)
	var j: int = floori((z - Z0) / CELL)
	if i < 0 or j < 0 or i >= NX or j >= NZ:
		return -1
	return pidx(i, j)


## Coin de parcelle (nœud de route) le plus proche d'un point, ou (-1, -1) hors de la grille.
static func node_at(x: float, z: float) -> Vector2i:
	var i: int = roundi((x - X0) / CELL)
	var j: int = roundi((z - Z0) / CELL)
	if i < 0 or j < 0 or i > NX or j > NZ:
		return Vector2i(-1, -1)
	return Vector2i(i, j)


## Clé d'un tronçon : depuis le nœud (i, j), vers +x (dir 0) ou vers +z (dir 1).
static func edge_key(i: int, j: int, dir: int) -> int:
	return (j * (NX + 1) + i) * 2 + dir


static func edge_ends(key: int) -> Array[Vector2i]:
	var n: int = key / 2
	var i: int = n % (NX + 1)
	var j: int = n / (NX + 1)
	var a: Vector2i = Vector2i(i, j)
	return [a, a + (Vector2i(1, 0) if key % 2 == 0 else Vector2i(0, 1))]


## Les quatre tronçons qui bordent une parcelle : nord, sud, ouest, est.
static func parcel_edges(p: int) -> Array[int]:
	var i: int = p_i(p)
	var j: int = p_j(p)
	return [edge_key(i, j, 0), edge_key(i, j + 1, 0), edge_key(i, j, 1), edge_key(i + 1, j, 1)]


## Tracé en L d'un nœud à l'autre (d'abord en x, puis en z) : liste des clés de tronçons.
static func road_path(a: Vector2i, b: Vector2i) -> Array[int]:
	var out: Array[int] = []
	var i: int = a.x
	var j: int = a.y
	while i != b.x:
		var s: int = 1 if b.x > i else -1
		out.append(edge_key(mini(i, i + s), j, 0))
		i += s
	while j != b.y:
		var s2: int = 1 if b.y > j else -1
		out.append(edge_key(i, mini(j, j + s2), 1))
		j += s2
	return out


func _init() -> void:
	var n: int = parcel_count()
	zone.resize(n)
	owner.resize(n)
	bld.resize(n)
	feature.resize(n)
	for p: int in n:
		zone[p] = Z_NONE
		owner[p] = COMMUNE
		bld[p] = -1
		feature[p] = F_NONE
	_compute_buildable()


func _compute_buildable() -> void:
	buildable.resize(parcel_count())
	for p: int in parcel_count():
		var c: Vector2 = center(p)
		var ok: bool = true
		var lo: float = INF
		var hi: float = -INF
		for o: Vector2 in [Vector2(-10, -10), Vector2(10, -10), Vector2(-10, 10), Vector2(10, 10)]:
			var h: float = height(c.x + o.x, c.y + o.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		if hi - lo > 6.0:
			ok = false
		if Geometry2D.get_closest_point_to_segment(c, LIFT_BOTTOM, LIFT_TOP).distance_to(c) < 16.0:
			ok = false
		buildable[p] = ok


static func height(x: float, z: float) -> float:
	return float(relief.call(x, z)) if relief.is_valid() else 0.0


func has_road(key: int) -> bool:
	return roads.has(key)


func road_access(p: int) -> bool:
	for k: int in parcel_edges(p):
		if roads.has(k):
			return true
	return false


## Côté de la parcelle tourné vers la route (rotation en degrés pour un bâtiment qui regarde la rue).
func facing(p: int) -> float:
	var e: Array[int] = parcel_edges(p)
	if roads.has(e[1]):
		return 0.0
	if roads.has(e[3]):
		return 90.0
	if roads.has(e[2]):
		return -90.0
	if roads.has(e[0]):
		return 180.0
	return 0.0


func is_empty(p: int) -> bool:
	return bld[p] < 0 and feature[p] == F_NONE


static func item(id: String) -> Dictionary:
	for it: Dictionary in ITEMS:
		if String(it["id"]) == id:
			return it
	return ITEMS[0]


func tier_name() -> String:
	return String(TIERS[tier]["name"])


func next_tier_pop() -> int:
	return int(TIERS[tier + 1]["pop"]) if tier + 1 < TIERS.size() else 0


static func district_at(c: Vector2) -> String:
	if c.y < -120.0:
		return "front"
	if c.x > 140.0:
		return "adret"
	if c.x < -150.0:
		return "granges"
	if c.y > 150.0:
		return "bois"
	return "centre"


# =============================================================================================
# Foncier
# =============================================================================================

## Prix d'une parcelle (frais compris) : centre, route, remontée, vue, zone, et taille de la ville.
func parcel_price(g: Game, p: int) -> int:
	var c: Vector2 = center(p)
	var d: Dictionary = Catalog.district(district_at(c))
	var v: float = CELL * CELL * 18.0 * float(d["price"]) / 11200.0
	v *= 1.0 + 0.4 * clampf(1.0 - c.distance_to(CENTER) / 380.0, 0.0, 1.0)
	v *= 1.35 if road_access(p) else 0.8
	v *= 1.0 + 0.3 * clampf(1.0 - c.distance_to(LIFT_BOTTOM) / 260.0, 0.0, 1.0)
	v *= 1.0 + clampf(height(c.x, c.y) - height(CENTER.x, CENTER.y), 0.0, 40.0) / 100.0
	v *= ZONE_PRICE[zone[p]]
	# Les places publiques voisines valorisent.
	for q: int in _neighbors(p):
		if feature[q] == F_PLACE:
			v *= 1.08
	v *= g.price_factor / 0.45
	return int(round(v / 500.0)) * 500


func _neighbors(p: int) -> Array[int]:
	var out: Array[int] = []
	var i: int = p_i(p)
	var j: int = p_j(p)
	for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var a: int = i + o.x
		var b: int = j + o.y
		if a >= 0 and b >= 0 and a < NX and b < NZ:
			out.append(pidx(a, b))
	return out


func can_buy(p: int) -> String:
	if p < 0:
		return "Touchez une parcelle."
	if owner[p] == PLAYER:
		return "Cette parcelle est déjà à vous."
	if owner[p] != COMMUNE or not is_empty(p):
		return "Cette parcelle n'est pas à vendre."
	if not buildable[p]:
		return "Terrain trop pentu : la commune ne le vend pas."
	return ""


func buy_parcel(g: Game, p: int) -> String:
	var err: String = can_buy(p)
	if err != "":
		return err
	var price: int = parcel_price(g, p)
	if g.cash < price:
		return "Il vous manque %s." % Catalog.money(price - g.cash)
	g.cash -= price
	g.acc["purchases"] = int(g.acc["purchases"]) + price
	owner[p] = PLAYER
	g.flags["city_parcel"] = true
	version += 1
	g.push_news("Parcelle achetée à la commune pour %s." % Catalog.money(price), "good")
	g.changed.emit()
	return ""


# =============================================================================================
# Routes et zonage
# =============================================================================================

func road_cost(path: Array[int]) -> int:
	var n: int = 0
	for k: int in path:
		if not roads.has(k):
			n += 1
	return n * ROAD_COST


func build_road(g: Game, a: Vector2i, b: Vector2i) -> String:
	if a.x < 0 or b.x < 0:
		return "Touchez deux points dans la vallée."
	if a == b:
		return "Touchez un second point."
	var path: Array[int] = road_path(a, b)
	var cost: int = road_cost(path)
	if cost == 0:
		return "Cette route existe déjà."
	if g.cash < cost:
		return "Il vous manque %s." % Catalog.money(cost - g.cash)
	g.cash -= cost
	g.acc["build"] = int(g.acc["build"]) + cost
	for k: int in path:
		roads[k] = true
	road_version += 1
	version += 1
	g.flags["city_road"] = true
	g.changed.emit()
	return ""


func set_zone(g: Game, p: int, z: int) -> String:
	if p < 0:
		return "Touchez une parcelle."
	if not buildable[p]:
		return "Terrain trop pentu."
	if owner[p] != COMMUNE and owner[p] != PLAYER:
		return "Parcelle privée : zonage impossible."
	if bld[p] >= 0:
		return "Déjà construite."
	if zone[p] == z:
		return ""
	zone[p] = z
	version += 1
	g.flags["city_zone"] = true
	g.changed.emit()
	return ""


## Démolition : route, place publique, ou zonage d'une parcelle vide.
func demolish(g: Game, p: int, edge: int) -> String:
	if edge >= 0 and roads.has(edge):
		roads.erase(edge)
		road_version += 1
		version += 1
		g.changed.emit()
		return ""
	if p < 0:
		return "Rien à démolir ici."
	if feature[p] == F_PLACE:
		feature[p] = F_NONE
		version += 1
		g.changed.emit()
		return ""
	if bld[p] >= 0:
		return "Les bâtiments ne se démolissent pas : revendez-les."
	if zone[p] != Z_NONE and (owner[p] == COMMUNE or owner[p] == PLAYER):
		zone[p] = Z_NONE
		version += 1
		g.changed.emit()
		return ""
	return "Rien à démolir ici."


# =============================================================================================
# Construction
# =============================================================================================

func down_payment(it: Dictionary) -> int:
	if String(it["kind"]) == "place":
		return int(it["cost"])
	return int(ceil(float(it["cost"]) * DOWN_PCT / 1000.0)) * 1000


func can_build(g: Game, id: String, p: int) -> String:
	if p < 0:
		return "Touchez une de vos parcelles."
	var it: Dictionary = item(id)
	if not buildable[p]:
		return "Terrain trop pentu."
	if not is_empty(p):
		return "La parcelle est occupée."
	if String(it["kind"]) == "place":
		if owner[p] != PLAYER and owner[p] != COMMUNE:
			return "Parcelle privée."
	elif owner[p] != PLAYER:
		return "Achetez d'abord cette parcelle."
	if not road_access(p):
		return "Il faut une route le long de la parcelle."
	if g.cash < down_payment(it):
		return "Apport nécessaire : %s." % Catalog.money(down_payment(it))
	return ""


## Lance un chantier du joueur (apport payé tout de suite, le reste financé par un prêt à la livraison).
func start_build(g: Game, id: String, p: int, rot: float) -> String:
	var err: String = can_build(g, id, p)
	if err != "":
		return err
	var it: Dictionary = item(id)
	var down: int = down_payment(it)
	g.cash -= down
	g.acc["build"] = int(g.acc["build"]) + down
	g.flags["city_build"] = true
	if String(it["kind"]) == "place":
		feature[p] = F_PLACE
		version += 1
		g.push_news("Place publique inaugurée : fontaine, bancs et sapin décoré. Le quartier prend de la valeur.", "good")
		_update_demand(g)
		g.changed.emit()
		return ""
	var b: Building = _new_site(g, it, p, rot, PLAYER)
	sites[str(b.id)]["down"] = down
	g.push_news("Chantier lancé : %s, livraison dans %s." % [String(it["name"]).to_lower(), Catalog.days(int(it["days"]))], "info")
	g.changed.emit()
	return ""


func _new_site(g: Game, it: Dictionary, p: int, rot: float, who: int) -> Building:
	var c: Vector2 = center(p)
	var b: Building = Building.new()
	b.id = g.buildings.size()
	b.name = "Chantier"
	b.district = district_at(c)
	b.kind = "site"
	b.program = String(it["prog"])
	b.phase = "build"
	b.x = c.x
	b.z = c.y
	b.rot = rot
	b.w = float(it["w"])
	b.d = float(it["d"])
	b.floors = int(it["floors"])
	b.days_total = int(it["days"])
	b.days_left = b.days_total
	b.cost_total = int(it["cost"])
	b.plot_owner = -1   # hors du système de programmes de Game (il ne voit que ses terrains à lui)
	b.style_seed = int(g.rng.next_u32() & 0xFFFF)
	b.facade = g.rng.range_int(0, 3)
	g.buildings.append(b)
	bld[p] = b.id
	if owner[p] == COMMUNE:
		owner[p] = who if who != PLAYER else PLAYER
	sites[str(b.id)] = {"item": String(it["id"]), "owner": who, "parcel": p, "cost": int(it["cost"]), "down": 0}
	version += 1
	return b


func site_of(bid: int) -> Dictionary:
	return sites.get(str(bid), {}) as Dictionary


func is_player_site(bid: int) -> bool:
	return int(site_of(bid).get("owner", -9)) == PLAYER


func _finish_site(g: Game, b: Building) -> void:
	var s: Dictionary = site_of(b.id)
	var it: Dictionary = item(String(s["item"]))
	var who: int = int(s["owner"])
	sites.erase(str(b.id))
	b.kind = String(it["kind"])
	b.floors = int(it["floors"])
	b.w = float(it["w"])
	b.d = float(it["d"])
	b.phase = ""
	b.program = ""
	b.days_left = 0
	b.name = _name_for(b, String(it["id"]))
	var rng: SimRng = g.rng
	match String(it["id"]):
		"chalet":
			WorldGen._add_lot(g, b, "chalet", "Chalet entier", rng, 3, 100.0, 100.0, 1, 1, 1.0)
		"garage":
			for i: int in 5:
				WorldGen._add_lot(g, b, "garage", "Box %d" % (i + 1), rng, 3, 100.0, 100.0, 2, 2, 1.0)
		"parking":
			for i2: int in 10:
				WorldGen._add_lot(g, b, "parking", "Place %d" % (i2 + 1), rng, 3, 100.0, 100.0, 2, 2, 1.0)
		_:
			WorldGen._make_lots(g, b, rng)
	var n: int = b.lots.size()
	var cost: int = int(s["cost"])
	var down: int = int(s.get("down", 0))
	var financed: int = maxi(0, cost - down)
	for id: int in b.lots:
		var l: Lot = g.lots[id]
		l.condition = 100.0
		l.dpe = 1
		l.is_new = true
		if who == PLAYER:
			l.owner = 0
			l.buy_price = int(float(cost) / float(n))
			l.buy_day = g.day
			l.loan_left = int(float(financed) / float(n))
			l.loan_rate = g.loan_rate(20)
			l.loan_monthly = Catalog.monthly_payment(l.loan_left, l.loan_rate, 20)
		else:
			l.owner = who if rng.next_float() < 0.5 else PRIVATE
	if who == PLAYER:
		g.stats["programs"] = int(g.stats["programs"]) + 1
		g.flags["delivered"] = true
		g.push_news("Livraison : %s est terminé, %d lot%s à vous (prêt de %s sur 20 ans)." % [b.name, n, "s" if n > 1 else "",
			Catalog.money(financed)], "good")
	else:
		built_npc += 1
		# Les promoteurs revendent une partie des lots neufs : de nouvelles annonces au marché.
		for id2: int in b.lots:
			var l2: Lot = g.lots[id2]
			if l2.owner == PRIVATE and rng.next_float() < 0.4:
				g.list_private(l2, "")
	Ventures.refresh_effects(g)
	version += 1


func _name_for(b: Building, id: String) -> String:
	var n: String = NAMES[(b.id * 7 + b.style_seed) % NAMES.size()]
	match id:
		"chalet":
			return "Chalet " + n
		"immeuble":
			return "Immeuble " + n
		"residence":
			return "Résidence " + n
		"hotel":
			return "Hôtel " + n
		"commerce":
			return "Boutiques " + n
		"garage":
			return "Garages " + n
		"parking":
			return "Parking " + n
	return n.capitalize()


# =============================================================================================
# Temps : chantiers, demande, promoteurs
# =============================================================================================

func step_day(g: Game) -> void:
	for key: Variant in sites.keys():
		var b: Building = g.building(int(String(key)))
		if b == null:
			sites.erase(key)
			continue
		b.days_left -= 1
		if b.days_left <= 0:
			_finish_site(g, b)
	growth_cd -= 1
	if growth_cd <= 0:
		growth_cd = GROWTH_EVERY
		_update_demand(g)
		_grow(g)


## Population, touristes, emplois, commerces, puis demande (-1 à 1) et rang de la ville.
func _update_demand(g: Game) -> void:
	compute(g)
	var t: int = 0
	for i: int in TIERS.size():
		if pop >= int(TIERS[i]["pop"]):
			t = i
	if t > tier:
		tier = t
		g.push_news("%s devient un %s ! Les prix du foncier et de l'immobilier montent." % [g.city_name(), tier_name().to_lower()], "good")
		g.flags["city_tier_%d" % tier] = true
	# Le foncier suit la taille de la ville ; l'attractivité suit les places et les commerces.
	g.price_factor = clampf(0.45 + float(pop) / 900.0, 0.45, 0.95)
	g.attract = clampf(lerpf(g.attract, 34.0 + float(_places()) * 3.0 + float(shops) * 1.5 + float(tier) * 6.0, 0.15), 0.0, 100.0)
	version += 1


func _places() -> int:
	var n: int = 0
	for f: int in feature:
		if f == F_PLACE:
			n += 1
	return n


## Chiffres de la ville recalculés depuis les bâtiments (sans rien changer à la partie).
func compute(g: Game) -> void:
	var cap: float = 0.0
	var bed: float = 0.0
	var job: float = 6.0  # téléski et services du hameau
	var shop: int = 0
	for b: Building in g.buildings:
		for id: int in b.lots:
			var l: Lot = g.lots[id]
			cap += float(PEOPLE.get(l.kind, 0.0))
			job += float(JOBS.get(l.kind, 0.0))
			if l.kind == "hotel":
				bed += 84.0
			if l.kind == "commerce" or l.kind == "venue":
				shop += 1
	var places: int = _places()
	pop = int(cap * 0.8)
	bed += cap * 0.6
	beds = int(bed)
	jobs = int(job)
	shops = shop
	var winter: float = 1.0 if g.is_winter() else 0.45
	tourists = int(bed * 0.7 * winter)
	var ski: float = 150.0 + 90.0 * float(tier) + 25.0 * float(places)
	demand_res = clampf((job * 1.6 + 24.0 + float(places) * 4.0 - float(pop)) / maxf(30.0, float(pop) * 0.6), -1.0, 1.0)
	demand_tour = clampf((ski - bed) / maxf(60.0, bed * 0.6), -1.0, 1.0)
	demand_com = clampf(((float(pop) + bed * 0.4) / 32.0 - float(shop)) / maxf(2.0, float(shop) + 1.0), -1.0, 1.0)


## Les promoteurs du coin construisent sur les parcelles zonées et desservies, selon la demande.
func _grow(g: Game) -> void:
	var open_sites: int = 0
	for key: Variant in sites:
		if int((sites[key] as Dictionary)["owner"]) != PLAYER:
			open_sites += 1
	if open_sites >= 2 + tier:
		return
	var wants: Array[Array] = [[Z_RES, demand_res], [Z_COM, demand_com], [Z_TOUR, demand_tour], [Z_ART, (demand_res + demand_com) * 0.3]]
	wants.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	for w: Array in wants:
		var dem: float = float(w[1])
		if dem < 0.12 or g.rng.next_float() > dem + 0.2:
			continue
		var z: int = int(w[0])
		var best: int = -1
		var best_v: float = -1.0
		for p: int in parcel_count():
			if zone[p] != z or owner[p] != COMMUNE or not is_empty(p) or not buildable[p] or not road_access(p):
				continue
			var v: float = float(parcel_price(g, p)) * g.rng.range_float(0.8, 1.2)
			if v > best_v:
				best_v = v
				best = p
		if best < 0:
			continue
		var id: String = _npc_item(g, z)
		var who: int = PRIVATE if g.rng.next_float() < 0.7 else g.rng.range_int(1, 3)
		_new_site(g, item(id), best, facing(best), who)
		owner[best] = who
		return


func _npc_item(g: Game, z: int) -> String:
	var r: float = g.rng.next_float()
	match z:
		Z_RES:
			if tier >= 2 and r < 0.35:
				return "residence"
			if tier >= 1 and r < 0.5:
				return "immeuble"
			return "chalet"
		Z_COM:
			return "immeuble" if tier >= 1 and r < 0.4 else "commerce"
		Z_TOUR:
			if tier >= 1 and r < 0.3:
				return "hotel"
			return "residence" if tier >= 1 and r < 0.7 else "chalet"
		Z_ART:
			return "parking" if r < 0.4 else "garage"
	return "chalet"


# =============================================================================================
# Sauvegarde
# =============================================================================================

func to_dict() -> Dictionary:
	var rk: Array = []
	for k: Variant in roads.keys():
		rk.append(int(k))
	rk.sort()
	return {"zone": zone.duplicate(), "owner": owner.duplicate(), "bld": bld.duplicate(), "feature": feature.duplicate(),
		"roads": rk, "sites": sites.duplicate(true), "tier": tier, "growth_cd": growth_cd, "built_npc": built_npc}


static func from_dict(d: Dictionary) -> City:
	var c: City = City.new()
	var n: int = parcel_count()
	for pair: Array in [[c.zone, "zone"], [c.owner, "owner"], [c.bld, "bld"], [c.feature, "feature"]]:
		var dst: Array[int] = pair[0]
		var src: Array = d.get(String(pair[1]), []) as Array
		for p: int in mini(n, src.size()):
			dst[p] = int(src[p])
	for k: Variant in (d.get("roads", []) as Array):
		c.roads[int(k)] = true
	var st: Dictionary = d.get("sites", {}) as Dictionary
	for key: Variant in st:
		var s: Dictionary = (st[key] as Dictionary).duplicate()
		for f: String in ["owner", "parcel", "cost", "down"]:
			s[f] = int(s.get(f, 0))
		c.sites[str(key)] = s
	c.tier = int(d.get("tier", 0))
	c.growth_cd = int(d.get("growth_cd", GROWTH_EVERY))
	c.built_npc = int(d.get("built_npc", 0))
	return c


# =============================================================================================
# Joueur automatique (équilibrage, captures) : routes, zonage, achats et chantiers
# =============================================================================================

func autoplay(g: Game) -> void:
	# Prolonge le réseau : une rue perpendiculaire depuis un nœud de route existant.
	if g.cash > 60000 and g.rng.next_float() < 0.6:
		var keys: Array = roads.keys()
		var k: int = int(keys[g.rng.range_int(0, keys.size() - 1)])
		var a: Vector2i = edge_ends(k)[0]
		var horizontal: bool = k % 2 == 1
		var len: int = g.rng.range_int(2, 4) * (1 if g.rng.next_float() < 0.5 else -1)
		var b: Vector2i = a + (Vector2i(len, 0) if horizontal else Vector2i(0, len))
		b.x = clampi(b.x, 2, NX - 2)
		b.y = clampi(b.y, 2, NZ - 1)
		build_road(g, a, b)
	# Zone les parcelles desservies selon la demande la plus forte.
	var zs: Array[int] = [Z_RES, Z_RES, Z_COM, Z_TOUR, Z_ART]
	var count: int = 0
	for p: int in parcel_count():
		if count >= 5:
			break
		if zone[p] == Z_NONE and owner[p] == COMMUNE and is_empty(p) and buildable[p] and road_access(p) and g.rng.next_float() < 0.5:
			var z: int = zs[g.rng.range_int(0, zs.size() - 1)]
			if demand_tour > demand_res and g.rng.next_float() < 0.5:
				z = Z_TOUR
			set_zone(g, p, z)
			count += 1
	# Achète une parcelle desservie et y construit.
	var mine: int = -1
	for p2: int in parcel_count():
		if owner[p2] == PLAYER and is_empty(p2) and road_access(p2):
			mine = p2
			break
	if mine < 0:
		for p3: int in parcel_count():
			if can_buy(p3) == "" and road_access(p3) and g.cash > parcel_price(g, p3) + 70000:
				buy_parcel(g, p3)
				mine = p3
				break
	if mine >= 0:
		var pick: String = "chalet"
		if g.cash > 400000:
			pick = "immeuble"
		elif g.cash < 70000:
			pick = "garage"
		if can_build(g, pick, mine) == "":
			start_build(g, pick, mine, facing(mine))
