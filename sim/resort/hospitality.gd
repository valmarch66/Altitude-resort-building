class_name Hospitality
extends RefCounted
## Hôtellerie et marketing (simulation pure, étape 8, lot G).
##
## Chaque hébergement du village (tout bâtiment à lits : hôtel, chalet, résidence, hôtel de luxe…) a :
## - un prix de la nuit réglable (en % du prix conseillé du catalogue, par pas de 10 %) ;
## - des services en option (petit-déjeuner, navette) qui augmentent le prix acceptable et la satisfaction ;
## - des étoiles liées au niveau (hôtels) ;
## - un taux d'occupation calculé chaque soir : lits occupés / lits.
##
## Nuit (simulate) : les clients déjà installés restent (séjours de 2 à 6 nuits), puis les nouvelles
## arrivées (une part des visiteurs du jour, augmentée par la haute saison, la publicité et les offres) se
## répartissent entre établissements selon leur attrait (prix par rapport au prix acceptable, étoiles,
## services). Un établissement trop cher ne se remplit pas : remplissage maximal = attrait × 95 %.
##
## Marketing : campagnes de publicité (région, national, international : coût, durée en jours, effet sur la
## demande et la clientèle) et offres permanentes (forfait + hébergement, famille, semaine).
##
## Étape 12 (hôtellerie) : les hôtels (BuildingCatalog.HOTEL_TYPES) ont aussi
## - un standing de 1 à 5 étoiles puis palace (6), choisi par le joueur (Building.custom["stars"], défaut :
##   étoiles du niveau) ; une étoile de plus coûte une rénovation et exige des équipements (REQUIRED) ;
## - des équipements construits une fois (restaurant, spa, piscine, ski aux pieds, voiturier) ;
## - des agrandissements (BuildingStyle.FLOORS : un étage de chambres en plus) ;
## - du personnel (selon lits, étoiles et équipements) et des coûts d'exploitation par jour ;
## - une réputation (0 à 100) qui suit chaque soir le rapport qualité-prix et les équipements attendus.
## Le standing fixe la clientèle : un 5 étoiles ou un palace fait venir une clientèle aisée en plus
## (PREMIUM_DRAW, réservée aux 4 étoiles et plus), augmente l'attrait de la station et la dépense des
## visiteurs (prestige) ; les familles, elles, boudent les palaces.
##
## Sauvegarde : to_dict / load_dict, toutes les clés facultatives (ADR-005) ; une ancienne partie démarre
## avec des prix conseillés, sans service ni campagne.

const PRICE_MIN_PCT: int = 50
const PRICE_MAX_PCT: int = 200
const PRICE_STEP_PCT: int = 10
const NEW_SHARE: float = 0.25          ## part des visiteurs du jour qui réservent une nuit
const MAX_FILL: float = 0.95           ## remplissage maximal au prix conseillé
const BASE_STAY: float = 2.0           ## durée moyenne d'un séjour (nuits)
const HIGH_SEASON_STAY: float = 0.8    ## nuits de plus pendant les vacances scolaires
const HIGH_SEASON_LODGING: float = 1.25
const HIGH_SEASON_PRICE: float = 1.15  ## prix acceptable plus haut en haute saison
const STAR_APPEAL: float = 0.04        ## attrait par étoile

const SERVICES: Dictionary = {
	"breakfast": {"name": "Petit-déjeuner", "short": "P.-déj.", "price": 0.12, "appeal": 0.06,
		"cost_night": 5, "cost_day": 0, "sat": 4,
		"explain": "+12 % de prix acceptable · coûte 5 par nuit occupée"},
	"shuttle": {"name": "Navette", "short": "Navette", "price": 0.06, "appeal": 0.12,
		"cost_night": 0, "cost_day": 60, "sat": 3,
		"explain": "Attire plus de clients, +6 % de prix · coûte 60 par jour"},
}
const SERVICE_ORDER: Array[String] = ["breakfast", "shuttle"]

const CAMPAIGNS: Dictionary = {
	"region": {"name": "Région", "cost": 1500, "days": 5, "demand": 1.10, "lodging": 1.05, "price": 1.0,
		"who": "Skieurs de la région, surtout à la journée"},
	"national": {"name": "National", "cost": 6000, "days": 7, "demand": 1.20, "lodging": 1.20, "price": 1.05,
		"who": "Familles en séjour d'une semaine"},
	"international": {"name": "International", "cost": 15000, "days": 10, "demand": 1.30, "lodging": 1.40, "price": 1.15,
		"stay": 1.0, "who": "Clientèle aisée : longs séjours, accepte des prix plus hauts"},
}
const CAMPAIGN_ORDER: Array[String] = ["region", "national", "international"]

const OFFERS: Dictionary = {
	"ski_stay": {"name": "Forfait + hébergement", "discount": 0.10, "lodging": 1.30, "demand": 1.04, "stay": 0.0, "spend": 0.0,
		"explain": "Plus de réservations, nuit 10 % moins chère"},
	"family": {"name": "Famille", "discount": 0.05, "lodging": 1.08, "demand": 1.08, "stay": 0.5, "spend": 0.10,
		"explain": "Plus de visiteurs, +10 % aux restaurants et loisirs, nuit 5 % moins chère"},
	"week": {"name": "Semaine", "discount": 0.15, "lodging": 1.05, "demand": 1.0, "stay": 2.0, "spend": 0.0,
		"explain": "Séjours plus longs (+2 nuits), nuit 15 % moins chère"},
}
const OFFER_ORDER: Array[String] = ["ski_stay", "family", "week"]

var settings: Dictionary = {}    ## str(id) -> {"pct": int, "services": Array}
var staying: Dictionary = {}     ## str(id) -> float : clients déjà installés qui restent cette nuit
var last: Dictionary = {}        ## str(id) -> ligne du dernier soir (voir _row)
var campaigns: Dictionary = {}   ## clé de CAMPAIGNS -> jours restants
var offers: Dictionary = {}      ## clé de OFFERS -> true
var reputation: Dictionary = {}  ## str(id) -> float 0..100 (étape 12 ; absent = REP_DEFAULT)
var prestige: float = 0.0        ## bonus de dépense dû à la clientèle des 5 étoiles et palaces (étape 12)

const PALACE: int = 6
const STAR_NAMES: Array[String] = ["", "1 étoile", "2 étoiles", "3 étoiles", "4 étoiles", "5 étoiles", "Palace"]
const STAR_PRICE: Array[float] = [1.0, 0.70, 0.85, 1.0, 1.30, 1.75, 2.60]
const STAR_ATTRACT: Array[int] = [0, 0, 1, 3, 6, 12, 24]
const STAR_SAT: Array[int] = [0, 0, 0, 1, 2, 3, 5]
const STAR_STAFF_BEDS: Array[int] = [20, 20, 15, 10, 7, 5, 3]   ## lits par employé
const STAR_COST: Array[int] = [0, 0, 3000, 8000, 18000, 40000, 90000]   ## rénovation pour atteindre ce standing
const STAR_MIN_LEVEL: Array[int] = [1, 1, 1, 1, 2, 3, 3]
const PALACE_MIN_REP: float = 70.0
const STAFF_WAGE: int = 90
const REP_DEFAULT: float = 60.0
const PREMIUM_DRAW: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.12, 0.22]
const CLIENTELE: Array[String] = ["", "Petits budgets", "Familles", "Familles et couples", "Couples et clientèle aisée",
	"Clientèle aisée internationale", "Grandes fortunes du monde entier"]

## Équipements d'hôtel (construits une fois, coût × taille de l'hôtel) : effets sur le prix acceptable,
## l'attrait, la satisfaction ; personnel et frais par jour.
const AMENITIES: Dictionary = {
	"restaurant": {"name": "Restaurant", "cost": 6000, "price": 0.08, "attract": 1, "sat": 2, "staff": 4, "cost_day": 120,
		"explain": "Table de l'hôtel : exigée dès 3 étoiles"},
	"spa": {"name": "Spa", "cost": 14000, "price": 0.10, "attract": 2, "sat": 2, "staff": 3, "cost_day": 160,
		"explain": "Soins et sauna : exigé dès 4 étoiles"},
	"pool": {"name": "Piscine", "cost": 18000, "price": 0.08, "attract": 3, "sat": 2, "staff": 2, "cost_day": 180,
		"explain": "Bassin chauffé : exigé dès 5 étoiles"},
	"valet": {"name": "Voiturier", "cost": 4000, "price": 0.05, "attract": 1, "sat": 1, "staff": 2, "cost_day": 0,
		"explain": "Accueil en voiture : exigé dès 5 étoiles"},
	"ski_in": {"name": "Ski aux pieds", "cost": 9000, "price": 0.12, "attract": 2, "sat": 3, "staff": 1, "cost_day": 60,
		"explain": "Skis aux pieds depuis la porte : exigé pour un palace"},
}
const AMENITY_ORDER: Array[String] = ["restaurant", "spa", "pool", "valet", "ski_in"]
## Équipements exigés par standing (une absence fait baisser la réputation).
const REQUIRED: Array = [[], [], [], ["restaurant"], ["restaurant", "spa"], ["restaurant", "spa", "pool", "valet"],
	["restaurant", "spa", "pool", "valet", "ski_in"]]


# ---------------------------------------------------------------------------------------------
# Établissements
# ---------------------------------------------------------------------------------------------

static func is_lodging(b: Building) -> bool:
	return int(b.effects().get("beds", 0)) > 0


## Étoiles par défaut : hôtel = niveau (1 à 5), hôtel de luxe = niveau + 2 (4 à 5), autres hôtels :
## catalogue ; 0 hors hôtels.
static func stars_of(type_id: String, level: int) -> int:
	return BuildingCatalog.default_stars(type_id, level)


## Étoiles d'un bâtiment (choix du joueur, sinon défaut du niveau) ; 6 = palace.
static func star_of(b: Building) -> int:
	if not BuildingCatalog.is_hotel(b.type_id):
		return 0
	return clampi(int(b.custom.get(BuildingStyle.STARS, stars_of(b.type_id, b.level))), 1, PALACE)


static func amenities_of(b: Building) -> Array:
	return b.custom.get(BuildingStyle.AMENITIES, []) as Array


static func has_amenity(b: Building, key: String) -> bool:
	return amenities_of(b).has(key)


## Effets du standing d'un hôtel sur son type et niveau (BuildingStyle.apply) : {price (facteur), attract, sat}.
static func standing_modifiers(type_id: String, level: int, custom: Dictionary) -> Dictionary:
	var d: int = clampi(stars_of(type_id, level), 1, PALACE)
	var s: int = clampi(int(custom.get(BuildingStyle.STARS, d)), 1, PALACE)
	var price: float = STAR_PRICE[s] / STAR_PRICE[d]
	var attract: int = STAR_ATTRACT[s] - STAR_ATTRACT[d]
	var sat: int = STAR_SAT[s] - STAR_SAT[d]
	var add: float = 0.0
	for a: Variant in custom.get(BuildingStyle.AMENITIES, []):
		var am: Dictionary = AMENITIES.get(str(a), {})
		add += float(am.get("price", 0.0))
		attract += int(am.get("attract", 0))
		sat += int(am.get("sat", 0))
	return {"price": price * (1.0 + add), "attract": attract, "sat": sat}


## Facteur de taille d'un hôtel (coûts des équipements et rénovations) : 0,5 à 2,5 selon ses lits.
static func size_factor(b: Building) -> float:
	return clampf(float(BuildingCatalog.effects(b.type_id, b.level)["beds"]) / 100.0, 0.5, 2.5)


static func staff_of(b: Building) -> int:
	var s: int = star_of(b)
	var n: int = int(ceil(float(b.effects()["beds"]) / float(STAR_STAFF_BEDS[s])))
	for a: Variant in amenities_of(b):
		n += int((AMENITIES.get(str(a), {}) as Dictionary).get("staff", 0))
	return n


## Personnel déjà compris dans l'entretien du catalogue (standing par défaut, sans équipement).
static func base_staff(b: Building) -> int:
	var d: int = clampi(stars_of(b.type_id, b.level), 1, PALACE)
	return int(ceil(float(BuildingCatalog.effects(b.type_id, b.level)["beds"]) / float(STAR_STAFF_BEDS[d])))


## Frais d'exploitation par jour en plus de l'entretien : personnel supplémentaire et équipements.
static func extra_operating(b: Building) -> int:
	if not BuildingCatalog.is_hotel(b.type_id):
		return 0
	var c: int = maxi(0, staff_of(b) - base_staff(b)) * STAFF_WAGE
	for a: Variant in amenities_of(b):
		c += int((AMENITIES.get(str(a), {}) as Dictionary).get("cost_day", 0))
	return c


## Équipements exigés par le standing et absents.
static func missing_for(b: Building, stars: int) -> Array[String]:
	var out: Array[String] = []
	for a: Variant in REQUIRED[clampi(stars, 0, PALACE)]:
		if not has_amenity(b, str(a)):
			out.append(str(a))
	return out


func rep_of(id: int) -> float:
	return float(reputation.get(str(id), REP_DEFAULT))


## Raison pour laquelle le standing `stars` est refusé ("" = possible).
func stars_block(b: Building, stars: int) -> String:
	if not BuildingCatalog.is_hotel(b.type_id) or stars < 1 or stars > PALACE:
		return "Standing impossible."
	if stars <= star_of(b):
		return ""
	if b.level < STAR_MIN_LEVEL[stars]:
		return "Niveau %d du bâtiment requis." % STAR_MIN_LEVEL[stars]
	var miss: Array[String] = missing_for(b, stars)
	if not miss.is_empty():
		var names: PackedStringArray = PackedStringArray()
		for a: String in miss:
			names.append(str(AMENITIES[a]["name"]).to_lower())
		return "Il faut : %s." % ", ".join(names)
	if stars == PALACE and (BuildingStyle.floors(b.custom) < 1 or rep_of(b.id) < PALACE_MIN_REP):
		return "Palace : un agrandissement et une réputation de %d." % int(PALACE_MIN_REP)
	return ""


## Coût pour passer au standing `stars` (somme des rénovations des étoiles gagnées ; baisser est gratuit).
static func stars_cost(b: Building, stars: int) -> int:
	var cur: int = star_of(b)
	var c: float = 0.0
	for s: int in range(cur + 1, clampi(stars, 0, PALACE) + 1):
		c += float(STAR_COST[s])
	return int(round(c * size_factor(b)))


static func amenity_cost(b: Building, key: String) -> int:
	return int(round(float((AMENITIES.get(key, {}) as Dictionary).get("cost", 0)) * size_factor(b)))


## Change le standing : vérifie, débite `economy` et enregistre. Renvoie "" ou la raison du refus.
func set_stars(b: Building, stars: int, economy: Economy) -> String:
	var why: String = stars_block(b, stars)
	if why != "":
		return why
	var cost: int = stars_cost(b, stars)
	if cost > 0 and (economy == null or not economy.spend(cost)):
		return "Pas assez d'argent."
	if stars == stars_of(b.type_id, b.level):
		b.custom.erase(BuildingStyle.STARS)
	else:
		b.custom[BuildingStyle.STARS] = stars
	BuildingStyle.add_paid(b, cost)
	return ""


## Construit (on = vrai) ou ferme un équipement. Construire est payant, fermer est gratuit.
func set_amenity(b: Building, key: String, on: bool, economy: Economy) -> String:
	if not AMENITIES.has(key) or not BuildingCatalog.is_hotel(b.type_id):
		return "Équipement impossible."
	var list: Array = amenities_of(b).duplicate()
	if on == list.has(key):
		return ""
	if on:
		var cost: int = amenity_cost(b, key)
		if economy == null or not economy.spend(cost):
			return "Pas assez d'argent."
		list.append(key)
		BuildingStyle.add_paid(b, cost)
	else:
		list.erase(key)
	if list.is_empty():
		b.custom.erase(BuildingStyle.AMENITIES)
	else:
		b.custom[BuildingStyle.AMENITIES] = list
	return ""


## Agrandissement (un étage de chambres de plus). Renvoie "" ou la raison du refus.
func extend(b: Building, economy: Economy) -> String:
	var f: int = BuildingStyle.floors(b.custom) + 1
	var cost: int = BuildingStyle.change_cost(b.type_id, b.custom, BuildingStyle.FLOORS, f)
	if cost < 0:
		return "Agrandissement maximum atteint."
	if economy == null or not economy.spend(cost):
		return "Pas assez d'argent."
	BuildingStyle.set_option(b, BuildingStyle.FLOORS, f)
	return ""


## Objectif de réputation d'un hôtel ce soir (0..100).
func rep_target(b: Building, ratio: float) -> float:
	var t: float = REP_DEFAULT + clampf((1.0 - ratio) * 40.0, -25.0, 12.0)
	var s: int = star_of(b)
	t -= 12.0 * float(missing_for(b, s).size())
	var extra: int = maxi(0, amenities_of(b).size() - (REQUIRED[s] as Array).size())
	t += 3.0 * float(mini(extra, 3))
	for sv: String in SERVICE_ORDER:
		if has_service(b.id, sv):
			t += 3.0
	return clampf(t, 0.0, 100.0)


func _key(b: Building) -> String:
	return str(b.id)


func price_pct(id: int) -> int:
	return int((settings.get(str(id), {}) as Dictionary).get("pct", 100))


func has_service(id: int, service: String) -> bool:
	return ((settings.get(str(id), {}) as Dictionary).get("services", []) as Array).has(service)


func _setting(id: int) -> Dictionary:
	var k: String = str(id)
	if not settings.has(k):
		settings[k] = {"pct": 100, "services": []}
	return settings[k]


## Règle le prix de la nuit (en % du prix conseillé). Renvoie le pourcentage retenu.
func set_price_pct(id: int, pct: int) -> int:
	var s: Dictionary = _setting(id)
	s["pct"] = clampi(int(round(float(pct) / PRICE_STEP_PCT)) * PRICE_STEP_PCT, PRICE_MIN_PCT, PRICE_MAX_PCT)
	return int(s["pct"])


func set_service(id: int, service: String, on: bool) -> void:
	if not SERVICES.has(service):
		return
	var s: Dictionary = _setting(id)
	var list: Array = s["services"]
	if on and not list.has(service):
		list.append(service)
	elif not on:
		list.erase(service)


## Prix conseillé de la nuit (catalogue, services compris), sans la haute saison.
func base_price(b: Building) -> int:
	var p: float = float(b.effects().get("night_price", Economy.NIGHT_PRICE))
	for sv: String in SERVICE_ORDER:
		if has_service(b.id, sv):
			p *= 1.0 + float(SERVICES[sv]["price"])
	return int(round(p))


## Prix affiché de la nuit (réglage du joueur, avant les remises des offres).
func price_of(b: Building) -> int:
	return maxi(1, int(round(float(base_price(b)) * float(price_pct(b.id)) / 100.0)))


## Prix payé par le client : prix affiché moins les remises des offres.
func charged_price(b: Building) -> int:
	return maxi(1, int(round(float(price_of(b)) * (1.0 - offer_discount()))))


## Prix que les clients trouvent juste ce jour-là (haute saison et clientèle des campagnes comprises).
func fair_price(b: Building, day: int) -> float:
	var f: float = float(base_price(b))
	if SeasonCalendar.holiday_of(day) >= 0:
		f *= HIGH_SEASON_PRICE
	return f * campaign_price_factor()


## Attrait 0,25..1,6 selon le rapport prix payé / prix juste (1 au prix juste).
static func price_appeal(ratio: float) -> float:
	return clampf(pow(1.0 / maxf(ratio, 0.05), 1.6), 0.25, 1.6)


# ---------------------------------------------------------------------------------------------
# Campagnes et offres
# ---------------------------------------------------------------------------------------------

func campaign_active(key: String) -> bool:
	return int(campaigns.get(key, 0)) > 0


## Lance une campagne (le coût est payé par l'appelant). Refusée si déjà en cours.
func start_campaign(key: String) -> bool:
	if not CAMPAIGNS.has(key) or campaign_active(key):
		return false
	campaigns[key] = int(CAMPAIGNS[key]["days"])
	return true


func set_offer(key: String, on: bool) -> void:
	if not OFFERS.has(key):
		return
	if on:
		offers[key] = true
	else:
		offers.erase(key)


func offer_active(key: String) -> bool:
	return bool(offers.get(key, false))


func _product(table: Dictionary, active: Callable, field: String) -> float:
	var f: float = 1.0
	for k: String in table:
		if active.call(k):
			f *= float((table[k] as Dictionary).get(field, 1.0))
	return f


## Multiplicateur des visiteurs du jour (campagnes et offres).
func demand_factor() -> float:
	return _product(CAMPAIGNS, campaign_active, "demand") * _product(OFFERS, offer_active, "demand")


func lodging_factor() -> float:
	return _product(CAMPAIGNS, campaign_active, "lodging") * _product(OFFERS, offer_active, "lodging")


func campaign_price_factor() -> float:
	return _product(CAMPAIGNS, campaign_active, "price")


func offer_discount() -> float:
	var d: float = 0.0
	for k: String in offers:
		if offer_active(k):
			d += float(OFFERS[k]["discount"])
	return minf(d, 0.3)


## Bonus de dépense des visiteurs aux restaurants et loisirs (offre Famille).
func spend_bonus() -> float:
	var s: float = 0.0
	for k: String in offers:
		if offer_active(k):
			s += float(OFFERS[k]["spend"])
	return s + prestige


## Durée moyenne d'un séjour (nuits) ce jour-là.
func average_stay(day: int) -> float:
	var n: float = BASE_STAY
	if SeasonCalendar.holiday_of(day) >= 0:
		n += HIGH_SEASON_STAY
	for k: String in offers:
		if offer_active(k):
			n += float(OFFERS[k]["stay"])
	for k: String in campaigns:
		if campaign_active(k):
			n += float((CAMPAIGNS[k] as Dictionary).get("stay", 0.0))
	return clampf(n, 1.0, 6.0)


## Fin de journée : les campagnes perdent un jour.
func end_day() -> void:
	for k: String in campaigns.keys():
		campaigns[k] = int(campaigns[k]) - 1
		if int(campaigns[k]) <= 0:
			campaigns.erase(k)


# ---------------------------------------------------------------------------------------------
# Nuit
# ---------------------------------------------------------------------------------------------

## Calcule la nuit pour `lodgings` (bâtiments à lits) après une journée de `visitors` visiteurs.
## commit = true : mémorise les séjours en cours et le résultat (soir) ; false : simple prévision.
## Renvoie {rows: Array[Dictionary], beds, occupied, rate, revenue, costs, arrivals, stay}.
func simulate(lodgings: Array[Building], visitors: int, day: int, commit: bool) -> Dictionary:
	var high: bool = SeasonCalendar.holiday_of(day) >= 0
	var arrivals: float = float(visitors) * NEW_SHARE * lodging_factor() * (HIGH_SEASON_LODGING if high else 1.0)
	var n: int = lodgings.size()
	var beds: Array[float] = []
	var cap: Array[float] = []
	var weight: Array[float] = []
	var occ: Array[float] = []
	var ratios: Array[float] = []
	var premium: float = 0.0
	for b: Building in lodgings:
		var bd: float = float(b.effects().get("beds", 0))
		var ratio: float = float(charged_price(b)) / maxf(1.0, fair_price(b, day))
		var appeal: float = price_appeal(ratio)
		var stars: int = star_of(b)
		var bonus: float = 1.0 + STAR_APPEAL * float(mini(stars, 5))
		for sv: String in SERVICE_ORDER:
			if has_service(b.id, sv):
				bonus += float(SERVICES[sv]["appeal"])
		bonus *= 0.7 + 0.5 * rep_of(b.id) / 100.0
		if stars >= 5:
			bonus *= 0.4   # les familles boudent les palaces : ils vivent de la clientèle aisée
			premium += bd * PREMIUM_DRAW[stars] * rep_of(b.id) / 100.0
		ratios.append(ratio)
		var stay: float = minf(float(staying.get(_key(b), 0.0)), bd)
		beds.append(bd)
		occ.append(stay)
		cap.append(maxf(0.0, bd * minf(1.0, appeal * MAX_FILL) - stay))
		weight.append(bd * appeal * bonus)
	# Clientèle aisée attirée par les 5 étoiles et palaces : d'abord dans les 4 étoiles et plus.
	premium *= lodging_factor() * (HIGH_SEASON_LODGING if high else 1.0) * (1.5 if campaign_active("international") else 1.0)
	var top: Array[bool] = []
	var all_on: Array[bool] = []
	for b: Building in lodgings:
		top.append(star_of(b) >= 4)
		all_on.append(true)
	_distribute(premium, cap, occ, weight, top)
	# Nouvelles arrivées : réparties selon l'attrait, le trop-plein va aux autres (3 passes).
	_distribute(arrivals, cap, occ, weight, all_on)
	var avg_stay: float = average_stay(day)
	var cont: float = 1.0 - 1.0 / avg_stay
	var rows: Array[Dictionary] = []
	var tot_beds: int = 0
	var tot_occ: int = 0
	var tot_rev: int = 0
	var tot_cost: int = 0
	var counters: Dictionary = {}
	var next_staying: Dictionary = {}
	var lux_guests: int = 0
	for i: int in n:
		var b: Building = lodgings[i]
		var occupied: int = mini(int(beds[i]), int(round(occ[i])))
		var price: int = charged_price(b)
		var revenue: int = occupied * price
		var cost: int = extra_operating(b)
		for sv: String in SERVICE_ORDER:
			if has_service(b.id, sv):
				cost += int(SERVICES[sv]["cost_night"]) * occupied + int(SERVICES[sv]["cost_day"])
		counters[b.type_id] = int(counters.get(b.type_id, 0)) + 1
		var services: Array[String] = []
		for sv: String in SERVICE_ORDER:
			if has_service(b.id, sv):
				services.append(sv)
		rows.append({
			"id": b.id, "type": b.type_id, "level": b.level,
			"name": "%s %d" % [String(b.spec().get("short", b.display_name())), int(counters[b.type_id])],
			"beds": int(beds[i]), "occupied": occupied,
			"rate": int(round(100.0 * float(occupied) / maxf(1.0, beds[i]))),
			"price": price, "base_price": base_price(b), "pct": price_pct(b.id),
			"revenue": revenue, "cost": cost, "stars": star_of(b), "services": services,
			"hotel": BuildingCatalog.is_hotel(b.type_id), "rep": int(round(rep_of(b.id))),
			"staff": staff_of(b) if BuildingCatalog.is_hotel(b.type_id) else 0,
			"clientele": CLIENTELE[star_of(b)], "amenities": amenities_of(b).duplicate(),
			"operating": b.upkeep() + extra_operating(b),
		})
		if commit and BuildingCatalog.is_hotel(b.type_id):
			var r0: float = rep_of(b.id)
			reputation[_key(b)] = r0 + (rep_target(b, ratios[i]) - r0) * 0.15
			if star_of(b) >= 5:
				lux_guests += occupied
		tot_beds += int(beds[i])
		tot_occ += occupied
		tot_rev += revenue
		tot_cost += cost
		next_staying[_key(b)] = float(occupied) * cont
	var result: Dictionary = {
		"rows": rows, "beds": tot_beds, "occupied": tot_occ,
		"rate": int(round(100.0 * float(tot_occ) / float(tot_beds))) if tot_beds > 0 else 0,
		"revenue": tot_rev, "costs": tot_cost, "arrivals": int(round(arrivals)), "stay": avg_stay,
		"high_season": high,
	}
	result["premium"] = int(round(premium))
	if commit:
		prestige = minf(0.15, float(lux_guests) * 0.0005)
		staying = next_staying
		last = {}
		for r: Dictionary in rows:
			last[str(int(r["id"]))] = r
	return result


## Répartit `pool` arrivées entre les établissements permis (mask), selon leur poids, dans la limite de
## leurs places ; le trop-plein passe aux autres (3 passes).
static func _distribute(pool: float, cap: Array[float], occ: Array[float], weight: Array[float], mask: Array[bool]) -> void:
	var left: float = pool
	for _pass: int in 3:
		var wsum: float = 0.0
		for i: int in cap.size():
			if mask[i] and cap[i] > 0.01:
				wsum += weight[i]
		if wsum <= 0.0 or left <= 0.01:
			break
		var given: float = 0.0
		for i: int in cap.size():
			if not mask[i] or cap[i] <= 0.01:
				continue
			var g: float = minf(cap[i], left * weight[i] / wsum)
			cap[i] -= g
			occ[i] += g
			given += g
		left -= given


## Fin de saison : les clients repartent.
func reset_stays() -> void:
	staying = {}


## Bonus de satisfaction des services, selon la part des lits qui en profitent (0 à 7 points).
func service_satisfaction(lodgings: Array[Building]) -> int:
	var tot: float = 0.0
	var pts: float = 0.0
	for b: Building in lodgings:
		var bd: float = float(b.effects().get("beds", 0))
		tot += bd
		for sv: String in SERVICE_ORDER:
			if has_service(b.id, sv):
				pts += bd * float(SERVICES[sv]["sat"])
	return int(round(pts / tot)) if tot > 0.0 else 0


## Rapport moyen prix payé / prix juste, pondéré par les lits (1 = au prix conseillé).
func price_ratio(lodgings: Array[Building], day: int) -> float:
	var tot: float = 0.0
	var acc: float = 0.0
	for b: Building in lodgings:
		var bd: float = float(b.effects().get("beds", 0))
		tot += bd
		acc += bd * float(charged_price(b)) / maxf(1.0, fair_price(b, day))
	return acc / tot if tot > 0.0 else 1.0


## Informations pour le panneau Marketing.
func marketing_info() -> Dictionary:
	var cs: Array[Dictionary] = []
	for k: String in CAMPAIGN_ORDER:
		var c: Dictionary = CAMPAIGNS[k]
		cs.append({"key": k, "name": c["name"], "cost": c["cost"], "days": c["days"], "who": c["who"],
			"demand_pct": int(round((float(c["demand"]) - 1.0) * 100.0)),
			"lodging_pct": int(round((float(c["lodging"]) - 1.0) * 100.0)),
			"days_left": int(campaigns.get(k, 0))})
	var os: Array[Dictionary] = []
	for k: String in OFFER_ORDER:
		os.append({"key": k, "name": OFFERS[k]["name"], "explain": OFFERS[k]["explain"], "on": offer_active(k)})
	return {"campaigns": cs, "offers": os, "demand_pct": int(round((demand_factor() - 1.0) * 100.0)),
		"lodging_pct": int(round((lodging_factor() - 1.0) * 100.0))}


func to_dict() -> Dictionary:
	return {"settings": settings.duplicate(true), "staying": staying.duplicate(), "last": last.duplicate(true),
		"campaigns": campaigns.duplicate(), "offers": offers.duplicate(), "reputation": reputation.duplicate(),
		"prestige": prestige}


func load_dict(d: Dictionary) -> void:
	settings = {}
	var sd: Variant = d.get("settings", {})
	if sd is Dictionary:
		for k: Variant in sd:
			var s: Variant = (sd as Dictionary)[k]
			if s is Dictionary:
				var list: Array = []
				for sv: Variant in (s as Dictionary).get("services", []):
					if SERVICES.has(String(sv)):
						list.append(String(sv))
				settings[str(k)] = {"pct": clampi(int((s as Dictionary).get("pct", 100)), PRICE_MIN_PCT, PRICE_MAX_PCT), "services": list}
	staying = {}
	var st: Variant = d.get("staying", {})
	if st is Dictionary:
		for k: Variant in st:
			staying[str(k)] = float((st as Dictionary)[k])
	last = (d.get("last", {}) as Dictionary).duplicate(true) if d.get("last", {}) is Dictionary else {}
	campaigns = {}
	var cd: Variant = d.get("campaigns", {})
	if cd is Dictionary:
		for k: Variant in cd:
			if CAMPAIGNS.has(String(k)) and int((cd as Dictionary)[k]) > 0:
				campaigns[String(k)] = int((cd as Dictionary)[k])
	offers = {}
	var od: Variant = d.get("offers", {})
	if od is Dictionary:
		for k: Variant in od:
			if OFFERS.has(String(k)) and bool((od as Dictionary)[k]):
				offers[String(k)] = true
	reputation = {}
	var rd: Variant = d.get("reputation", {})   # facultatif (étape 12)
	if rd is Dictionary:
		for k: Variant in rd:
			reputation[str(k)] = clampf(float((rd as Dictionary)[k]), 0.0, 100.0)
	prestige = clampf(float(d.get("prestige", 0.0)), 0.0, 0.15)
