class_name ChainNetwork
extends RefCounted
## Chaînes d'après-ski (étape 14, lot W) : enseignes du joueur et leurs établissements dans les stations du
## groupe. Simulation pure (aucun Node, aucune horloge réelle, aléatoire via SimRng).
##
## Recette d'un établissement, par demi-heure de 8 h à 22 h (SLOTS) :
##   clients = min(capacité, population × courbe horaire × k × standing × réputation × météo × notoriété locale × carte)
## - population : visiteurs à la journée jusqu'à 18 h 30, puis clients hébergés (dîner) ;
## - courbe : pic 15 h 30-18 h pour le thé, 12 h et 19 h 30 pour le restaurant ;
## - météo : la neige et le mauvais temps poussent au chaud, le soleil remplit la terrasse (si achetée) ;
## - notoriété locale : une enseigne connue démarre plus haut dans une nouvelle station, puis monte chaque jour.
## Chaque jour : recette − (personnel + loyer). Le loyer suit le prestige de la station.
## Persistance : to_dict()/from_dict() sous la clé facultative « chains » de user://group.json.

const MAX_BRANDS: int = 3
const BRAND_COST: int = 2500
const SLOT_FROM: float = 8.0
const SLOTS: int = 28                    ## demi-heures de 8 h à 22 h
const EVENING_FROM: float = 18.5         ## au-delà : clientèle hébergée (dîner)
const DEFAULT_VISITORS: int = 180        ## station jamais jouée : fréquentation supposée

const STANDINGS: Array[String] = ["Bistrot", "Brasserie", "Gastronomique"]
## Couleurs d'enseigne (aplats carte postale) : [nom, couleur].
const COLORS: Array[Array] = [
	["Rouge alpin", Color(0.72, 0.16, 0.17)], ["Vert sapin", Color(0.16, 0.42, 0.28)],
	["Bleu glacier", Color(0.20, 0.42, 0.62)], ["Prune", Color(0.46, 0.24, 0.44)],
	["Ocre", Color(0.80, 0.58, 0.18)], ["Chocolat", Color(0.42, 0.26, 0.16)],
	["Turquoise", Color(0.12, 0.56, 0.56)], ["Ardoise", Color(0.30, 0.34, 0.40)],
]
## Noms proposés (inventés, aucune marque réelle).
const NAMES: Dictionary = {
	"tea": ["Le Flocon d'Or", "La Théière des Cimes", "L'Edelweiss Gourmand", "Le Chalet Sucré", "La Tasse du Berger",
		"Le Comptoir des Neiges", "Les Délices du Col", "La Bouilloire Rouge", "Le Chocolat du Refuge", "La Marmotte Gourmande",
		"Le Salon des Glaciers", "Myrtille et Cannelle", "Le Petit Chamois", "La Crème des Cimes", "Le Sucre d'Orge", "L'Heure Bleue"],
	"resto": ["La Table du Sommet", "Le Grenier à Fondue", "L'Auberge du Lac Gelé", "Le Chaudron des Alpes", "La Ferme d'Altitude",
		"Le Bouquetin Gourmand", "La Braise et la Neige", "Le Relais des Crêtes", "La Grange du Col", "Le Fourneau d'Argent",
		"L'Assiette du Montagnard", "La Cloche d'Alpage", "Le Vieux Mélèze", "La Bergerie Étoilée", "Le Coin du Feu", "La Pierre Chaude"],
}
## Par famille et standing : prix du panier (€), fréquentation relative, capacité par demi-heure, personnel (€/jour),
## loyer de base (€/jour), ouverture (€).
const ECON: Dictionary = {
	"tea": {"ticket": [10, 16, 26], "capture": [1.0, 0.75, 0.5], "capacity": [40, 34, 24], "staff": [160, 280, 480],
		"rent": 90, "open": [8000, 14000, 26000], "k": 0.04},
	"resto": {"ticket": [22, 36, 72], "capture": [1.0, 0.7, 0.4], "capacity": [45, 38, 24], "staff": [300, 560, 1100],
		"rent": 140, "open": [14000, 26000, 52000], "k": 0.045},
}
## Courbes horaires (heure, poids), interpolées.
const CURVES: Dictionary = {
	"tea": [Vector2(8.0, 0.0), Vector2(9.0, 0.05), Vector2(11.0, 0.2), Vector2(12.5, 0.25), Vector2(14.0, 0.35),
		Vector2(15.5, 1.0), Vector2(18.0, 1.0), Vector2(19.0, 0.3), Vector2(20.0, 0.05), Vector2(22.0, 0.0)],
	"resto": [Vector2(10.5, 0.0), Vector2(11.5, 0.3), Vector2(12.0, 1.0), Vector2(13.5, 0.8), Vector2(14.5, 0.15),
		Vector2(16.0, 0.05), Vector2(18.5, 0.2), Vector2(19.5, 1.0), Vector2(21.0, 0.7), Vector2(22.0, 0.1)],
}
## Améliorations d'enseigne (achat unique, toutes les boutiques) : prix, effets.
## customers : fréquentation ; price : panier ; capacity ; sunny : bonus de soleil ; rep : qualité visée.
const UPGRADES: Dictionary = {
	"menu": {"name": "Carte de saison", "text": "Produits du terroir renouvelés : +10 % de clients.", "cost": 6000,
		"customers": 0.10, "rep": 4.0},
	"decor": {"name": "Décor de chalet", "text": "Bois blond, peaux et lanternes : +5 % de clients, belle réputation.",
		"cost": 9000, "customers": 0.05, "rep": 6.0},
	"terrace": {"name": "Terrasse chauffée", "text": "Plus de places, et le soleil remplit la terrasse.", "cost": 12000,
		"capacity": 0.20, "sunny": 0.25, "rep": 2.0},
	"pastry": {"name": "Pâtisserie maison", "text": "Tartes aux myrtilles et viennoiseries : panier plus élevé.",
		"cost": 10000, "price": 0.15, "rep": 4.0},
	"chef": {"name": "Chef étoilé", "text": "Une grande table : panier +30 %, réputation au sommet.", "cost": 45000,
		"price": 0.30, "rep": 12.0},
}
const UPGRADE_ORDER: Array[String] = ["menu", "decor", "terrace", "pastry", "chef"]
## Météo (ResortEvents.Weather : SUNNY, FRESH_SNOW, BAD) : effet sur la fréquentation.
const WEATHER_MULT: Dictionary = {"tea": [0.9, 1.15, 1.3], "resto": [1.0, 1.05, 1.1]}

var brands: Array[ChainBrand] = []
## Établissements : {id, brand, site, opened_day, days, aware (0..1), last: {customers, revenue, costs, net, turned, slots}}.
var outlets: Array[Dictionary] = []
var next_id: int = 1
## Dernier bilan (simulate_day) : {day, revenue, costs, net, customers, by_site: {site: net}}.
var last_day: Dictionary = {}
var total_net: int = 0
var last_error: String = ""


# --- Enseignes ------------------------------------------------------------------------------------------

## Quatre noms libres proposés pour une famille ; `roll` change la proposition.
func name_choices(family: String, roll: int, count: int = 4) -> Array[String]:
	var pool: Array[String] = []
	for n: Variant in (NAMES.get(family, []) as Array):
		if brand_named(String(n)) == null:
			pool.append(String(n))
	var out: Array[String] = []
	var r: SimRng = SimRng.new(SimRng.hash2(roll, family.hash() & 0xFFFF, 1414))
	while out.size() < count and not pool.is_empty():
		out.append(pool.pop_at(r.range_int(0, pool.size() - 1)))
	return out


func brand_named(n: String) -> ChainBrand:
	for b: ChainBrand in brands:
		if b.name == n:
			return b
	return null


func get_brand(id: int) -> ChainBrand:
	for b: ChainBrand in brands:
		if b.id == id:
			return b
	return null


func create_block_reason(family: String, brand_name: String, money: int) -> String:
	if brands.size() >= MAX_BRANDS:
		return "Trois enseignes au plus."
	if not ChainBrand.FAMILIES.has(family):
		return "Famille inconnue."
	if brand_name.strip_edges() == "" or brand_named(brand_name) != null:
		return "Choisis un nom libre."
	if money < BRAND_COST:
		return "Il faut %s € pour déposer l'enseigne." % _thousands(BRAND_COST)
	return ""


## Crée une enseigne (dépôt payé sur `economy`). null si refusé (last_error).
func create_brand(family: String, brand_name: String, color: int, standing: int, economy: Economy, day: int) -> ChainBrand:
	last_error = create_block_reason(family, brand_name, economy.money)
	if last_error != "" or not economy.spend(BRAND_COST):
		return null
	var b: ChainBrand = ChainBrand.new()
	b.id = next_id
	next_id += 1
	b.family = family
	b.name = brand_name.strip_edges()
	b.color = posmod(color, COLORS.size())
	b.standing = clampi(standing, 0, 2)
	b.founded_day = day
	brands.append(b)
	return b


static func color_of(b: ChainBrand) -> Color:
	return COLORS[posmod(b.color, COLORS.size())][1]


# --- Coûts ----------------------------------------------------------------------------------------------

## Prestige d'une station (loyer et ouverture) : 1 à l'origine, plus cher dans les grandes stations.
static func site_factor(site: String) -> float:
	return 1.0 + float((ResortGroup.SITES.get(site, {}) as Dictionary).get("price", 0)) / 500000.0


static func opening_cost(b: ChainBrand, site: String) -> int:
	var e: Dictionary = ECON[b.family]
	return int(snappedf(float((e["open"] as Array)[b.standing]) * site_factor(site), 100.0))


static func daily_costs(b: ChainBrand, site: String) -> int:
	var e: Dictionary = ECON[b.family]
	return int((e["staff"] as Array)[b.standing]) + int(round(float(e["rent"]) * site_factor(site) * (1.0 + 0.4 * b.standing)))


func upgrade_cost(b: ChainBrand, up: String) -> int:
	return int((UPGRADES.get(up, {}) as Dictionary).get("cost", 0)) * (2 + b.standing) / 2


func buy_upgrade(brand_id: int, up: String, economy: Economy) -> bool:
	var b: ChainBrand = get_brand(brand_id)
	last_error = ""
	if b == null or not UPGRADES.has(up) or b.has_upgrade(up):
		last_error = "Déjà acheté."
		return false
	if not economy.spend(upgrade_cost(b, up)):
		last_error = "Il faut %s €." % _thousands(upgrade_cost(b, up))
		return false
	b.upgrades.append(up)
	return true


# --- Établissements -------------------------------------------------------------------------------------

func outlets_of(brand_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Dictionary in outlets:
		if int(o["brand"]) == brand_id:
			out.append(o)
	return out


func outlets_at(site: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Dictionary in outlets:
		if String(o["site"]) == site:
			out.append(o)
	return out


func get_outlet(id: int) -> Dictionary:
	for o: Dictionary in outlets:
		if int(o["id"]) == id:
			return o
	return {}


func open_block_reason(brand_id: int, site: String, money: int) -> String:
	var b: ChainBrand = get_brand(brand_id)
	if b == null:
		return "Enseigne inconnue."
	for o: Dictionary in outlets_of(brand_id):
		if String(o["site"]) == site:
			return "Déjà ouvert dans cette station."
	if money < opening_cost(b, site):
		return "Il faut %s € pour ouvrir ici." % _thousands(opening_cost(b, site))
	return ""


## Notoriété de l'enseigne (0..1) : réputation et nombre d'établissements.
func notoriety(b: ChainBrand) -> float:
	return clampf(b.reputation / 100.0 * 0.7 + 0.05 * float(mini(outlets_of(b.id).size(), 6)), 0.0, 1.0)


## Ouvre un établissement (ouverture payée sur `economy`). Renvoie son id (0 si refusé, last_error).
func open_outlet(brand_id: int, site: String, economy: Economy, day: int) -> int:
	last_error = open_block_reason(brand_id, site, economy.money)
	var b: ChainBrand = get_brand(brand_id)
	if last_error != "" or not economy.spend(opening_cost(b, site)):
		return 0
	var o: Dictionary = {"id": next_id, "brand": brand_id, "site": site, "opened_day": day, "days": 0,
		"aware": snappedf(0.35 + 0.55 * notoriety(b), 0.01), "last": {}}
	next_id += 1
	outlets.append(o)
	return int(o["id"])


func close_outlet(id: int) -> bool:
	for i: int in outlets.size():
		if int(outlets[i]["id"]) == id:
			outlets.remove_at(i)
			return true
	return false


# --- Journée --------------------------------------------------------------------------------------------

static func slot_hour(i: int) -> float:
	return SLOT_FROM + 0.5 * float(i) + 0.25


static func curve_at(family: String, h: float) -> float:
	var pts: Array = CURVES[family]
	if h <= (pts[0] as Vector2).x or h >= (pts[-1] as Vector2).x:
		return 0.0
	for i: int in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var c: Vector2 = pts[i]
		if h <= c.x:
			return lerpf(a.y, c.y, (h - a.x) / maxf(0.001, c.x - a.x))
	return 0.0


## Météo d'une station non jouée : tirage déterministe (60 % soleil, 25 % neige fraîche, 15 % mauvais temps).
static func pseudo_weather(site: String, day: int) -> int:
	var r: SimRng = SimRng.new(SimRng.hash2(day, site.hash() & 0xFFFFF, 1717))
	var x: float = r.next_float()
	return 0 if x < 0.6 else (1 if x < 0.85 else 2)


func _mult(b: ChainBrand, key: String) -> float:
	var t: float = 0.0
	for up: String in b.upgrades:
		t += float((UPGRADES.get(up, {}) as Dictionary).get(key, 0.0))
	return t


## Clients d'un établissement par demi-heure. inputs : {visitors, guests, weather}. Renvoie
## {slots: Array[float], customers, turned (clients refusés faute de place), revenue}.
func serve(b: ChainBrand, outlet: Dictionary, inputs: Dictionary) -> Dictionary:
	var e: Dictionary = ECON[b.family]
	var visitors: float = float(inputs.get("visitors", 0))
	var guests: float = float(inputs.get("guests", int(visitors * 0.45)))
	var w: int = clampi(int(inputs.get("weather", 0)), 0, 2)
	var weather: float = float((WEATHER_MULT[b.family] as Array)[w])
	if w == 0:
		weather += _mult(b, "sunny")
	var mult: float = float(e["k"]) * float((e["capture"] as Array)[b.standing]) * (0.7 + 0.6 * b.reputation / 100.0) \
			* weather * float(outlet.get("aware", 1.0)) * (1.0 + _mult(b, "customers"))
	var cap: float = float((e["capacity"] as Array)[b.standing]) * (1.0 + _mult(b, "capacity"))
	var slots: Array[float] = []
	var served: float = 0.0
	var turned: float = 0.0
	for i: int in SLOTS:
		var h: float = slot_hour(i)
		var pop: float = visitors if h < EVENING_FROM else guests + visitors * 0.15
		var want: float = pop * curve_at(b.family, h) * mult
		var got: float = minf(want, cap)
		slots.append(snappedf(got, 0.1))
		served += got
		turned += want - got
	var customers: int = int(round(served))
	var ticket: float = float((e["ticket"] as Array)[b.standing]) * (1.0 + _mult(b, "price"))
	return {"slots": slots, "customers": customers, "turned": int(round(turned)), "revenue": int(round(served * ticket))}


## Fin de journée : chaque établissement sert ses clients et paie ses coûts ; réputations et notoriétés
## locales évoluent. site_inputs : {site: {visitors, guests, weather}} (une station absente : fréquentation
## supposée, météo tirée). Renvoie le bilan (voir last_day).
func simulate_day(site_inputs: Dictionary, day: int) -> Dictionary:
	var sum: Dictionary = {"day": day, "revenue": 0, "costs": 0, "net": 0, "customers": 0, "by_site": {}, "outlets": outlets.size()}
	var turned_by_brand: Dictionary = {}
	var served_by_brand: Dictionary = {}
	for o: Dictionary in outlets:
		var b: ChainBrand = get_brand(int(o["brand"]))
		if b == null:
			continue
		var site: String = String(o["site"])
		var inp: Dictionary = site_inputs.get(site, {}) as Dictionary
		if inp.is_empty():
			inp = {"visitors": DEFAULT_VISITORS, "weather": pseudo_weather(site, day)}
		var r: Dictionary = serve(b, o, inp)
		var costs: int = daily_costs(b, site)
		var net: int = int(r["revenue"]) - costs
		o["last"] = {"customers": r["customers"], "revenue": r["revenue"], "costs": costs, "net": net,
			"turned": r["turned"], "slots": r["slots"], "weather": int(inp.get("weather", 0))}
		o["days"] = int(o.get("days", 0)) + 1
		o["aware"] = snappedf(minf(1.0, float(o.get("aware", 1.0)) + 0.07), 0.01)
		sum["revenue"] = int(sum["revenue"]) + int(r["revenue"])
		sum["costs"] = int(sum["costs"]) + costs
		sum["customers"] = int(sum["customers"]) + int(r["customers"])
		(sum["by_site"] as Dictionary)[site] = int((sum["by_site"] as Dictionary).get(site, 0)) + net
		turned_by_brand[b.id] = int(turned_by_brand.get(b.id, 0)) + int(r["turned"])
		served_by_brand[b.id] = int(served_by_brand.get(b.id, 0)) + int(r["customers"])
	for b: ChainBrand in brands:
		var n: int = outlets_of(b.id).size()
		if n == 0:
			continue
		var t: float = float(turned_by_brand.get(b.id, 0))
		var crowd: float = t / maxf(1.0, t + float(served_by_brand.get(b.id, 0)))
		var target: float = 35.0 + 14.0 * b.standing + _mult(b, "rep") + 1.5 * float(mini(n, 10)) - 25.0 * crowd
		b.reputation = clampf(b.reputation + (clampf(target, 0.0, 100.0) - b.reputation) * 0.12, 0.0, 100.0)
	sum["net"] = int(sum["revenue"]) - int(sum["costs"])
	total_net += int(sum["net"])
	last_day = sum
	return sum


## Bénéfice estimé d'une enseigne dans une station (€/jour, d'après les conditions données).
func estimate(b: ChainBrand, site: String, inputs: Dictionary) -> int:
	var probe: Dictionary = {"aware": 0.35 + 0.55 * notoriety(b)}
	for o: Dictionary in outlets_of(b.id):
		if String(o["site"]) == site:
			probe = o
	return int(serve(b, probe, inputs)["revenue"]) - daily_costs(b, site)


# --- Bâtiments dans la station jouée -----------------------------------------------------------------------

static func building_type(b: ChainBrand) -> String:
	return BuildingCatalog.CHAIN_TEAROOM if b.family == ChainBrand.TEA else BuildingCatalog.CHAIN_RESTAURANT


## Accorde le village de la station `site` avec les établissements : pose (gratuitement, place libre la plus
## proche de `target`) ceux qui n'ont pas de bâtiment, retire les bâtiments d'établissements fermés ailleurs,
## repeint ceux dont l'enseigne a changé. Renvoie {added: Array[int], removed: Array[int]} (ids de bâtiments).
func sync_village(village: Village, site: String, target: Vector2) -> Dictionary:
	var added: Array[int] = []
	var removed: Array[int] = []
	var seen: Dictionary = {}
	for bd: Building in village.buildings.duplicate():
		if not BuildingCatalog.is_chain(bd.type_id):
			continue
		var o: Dictionary = get_outlet(int(bd.custom.get("chain_outlet", 0)))
		if o.is_empty() or String(o["site"]) != site or seen.has(int(o["id"])):
			if village.remove(bd.id):
				removed.append(bd.id)
			continue
		seen[int(o["id"])] = bd.id
		_paint(bd, get_brand(int(o["brand"])), int(o["id"]))
	for o: Dictionary in outlets_at(site):
		if seen.has(int(o["id"])):
			continue
		var b: ChainBrand = get_brand(int(o["brand"]))
		var spot: Building = village.find_spot(building_type(b), target, 0)
		if spot == null:
			continue   # aucune place : l'établissement tourne quand même, sans bâtiment visible
		_paint(spot, b, int(o["id"]))
		var id: int = village.add_building(spot)
		if id > 0:
			added.append(id)
	return {"added": added, "removed": removed}


static func _paint(bd: Building, b: ChainBrand, outlet_id: int) -> void:
	bd.custom["chain_outlet"] = outlet_id
	bd.custom["chain_color"] = color_of(b).to_html(false)
	bd.custom["chain_standing"] = b.standing


## Établissement d'un bâtiment (vide si ce n'en est pas un).
func outlet_of_building(bd: Building) -> Dictionary:
	if bd == null or not BuildingCatalog.is_chain(bd.type_id):
		return {}
	return get_outlet(int(bd.custom.get("chain_outlet", 0)))


# --- Sauvegarde -----------------------------------------------------------------------------------------

func is_empty() -> bool:
	return brands.is_empty() and outlets.is_empty()


func to_dict() -> Dictionary:
	var bl: Array = []
	for b: ChainBrand in brands:
		bl.append(b.to_dict())
	var ol: Array = []
	for o: Dictionary in outlets:
		var c: Dictionary = o.duplicate(true)
		(c["last"] as Dictionary).erase("slots")   # courbe du jour : recalculée, pas sauvegardée
		ol.append(c)
	return {"brands": bl, "outlets": ol, "next_id": next_id, "total_net": total_net,
		"last_day": {"day": int(last_day.get("day", 0)), "net": int(last_day.get("net", 0)), "site": String(last_day.get("site", ""))}}


## Lecture tolérante : tout champ absent ou invalide reprend sa valeur par défaut.
static func from_dict(d: Dictionary) -> ChainNetwork:
	var n: ChainNetwork = ChainNetwork.new()
	var bl: Variant = d.get("brands", [])
	if bl is Array:
		for bd: Variant in (bl as Array):
			if bd is Dictionary and n.brands.size() < MAX_BRANDS:
				var b: ChainBrand = ChainBrand.from_dict(bd as Dictionary)
				if b != null and n.get_brand(b.id) == null:
					n.brands.append(b)
					n.next_id = maxi(n.next_id, b.id + 1)
	var ol: Variant = d.get("outlets", [])
	if ol is Array:
		for od: Variant in (ol as Array):
			if not od is Dictionary:
				continue
			var o: Dictionary = od
			var id: int = int(o.get("id", 0))
			if id <= 0 or n.get_brand(int(o.get("brand", 0))) == null or not ResortGroup.is_site(String(o.get("site", ""))):
				continue
			var last: Variant = o.get("last", {})
			n.outlets.append({"id": id, "brand": int(o["brand"]), "site": String(o["site"]),
				"opened_day": int(o.get("opened_day", 0)), "days": int(o.get("days", 0)),
				"aware": clampf(float(o.get("aware", 1.0)), 0.0, 1.0), "last": (last as Dictionary).duplicate() if last is Dictionary else {}})
			n.next_id = maxi(n.next_id, id + 1)
	n.next_id = maxi(n.next_id, int(d.get("next_id", 1)))
	n.total_net = int(d.get("total_net", 0))
	var ld: Variant = d.get("last_day", {})
	if ld is Dictionary:
		n.last_day = (ld as Dictionary).duplicate()
	return n


static func _thousands(v: int) -> String:
	return ResortGroup._thousands(v)
