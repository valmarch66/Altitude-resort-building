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


# ---------------------------------------------------------------------------------------------
# Établissements
# ---------------------------------------------------------------------------------------------

static func is_lodging(b: Building) -> bool:
	return int(b.effects().get("beds", 0)) > 0


## Étoiles d'un hébergement : hôtel = niveau (1 à 5), hôtel de luxe = niveau + 2 (4 à 5) ; 0 sinon.
static func stars_of(type_id: String, level: int) -> int:
	if type_id == BuildingCatalog.HOTEL:
		return clampi(level, 1, 5)
	if type_id == BuildingCatalog.LUXURY_HOTEL:
		return clampi(level + 2, 1, 5)
	return 0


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
	return s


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
	for b: Building in lodgings:
		var bd: float = float(b.effects().get("beds", 0))
		var ratio: float = float(charged_price(b)) / maxf(1.0, fair_price(b, day))
		var appeal: float = price_appeal(ratio)
		var bonus: float = 1.0 + STAR_APPEAL * float(stars_of(b.type_id, b.level))
		for sv: String in SERVICE_ORDER:
			if has_service(b.id, sv):
				bonus += float(SERVICES[sv]["appeal"])
		var stay: float = minf(float(staying.get(_key(b), 0.0)), bd)
		beds.append(bd)
		occ.append(stay)
		cap.append(maxf(0.0, bd * minf(1.0, appeal * MAX_FILL) - stay))
		weight.append(bd * appeal * bonus)
	# Nouvelles arrivées : réparties selon l'attrait, le trop-plein va aux autres (3 passes).
	var left: float = arrivals
	for _pass: int in 3:
		var wsum: float = 0.0
		for i: int in n:
			if cap[i] > 0.01:
				wsum += weight[i]
		if wsum <= 0.0 or left <= 0.01:
			break
		var given: float = 0.0
		for i: int in n:
			if cap[i] <= 0.01:
				continue
			var g: float = minf(cap[i], left * weight[i] / wsum)
			cap[i] -= g
			occ[i] += g
			given += g
		left -= given
	var avg_stay: float = average_stay(day)
	var cont: float = 1.0 - 1.0 / avg_stay
	var rows: Array[Dictionary] = []
	var tot_beds: int = 0
	var tot_occ: int = 0
	var tot_rev: int = 0
	var tot_cost: int = 0
	var counters: Dictionary = {}
	var next_staying: Dictionary = {}
	for i: int in n:
		var b: Building = lodgings[i]
		var occupied: int = mini(int(beds[i]), int(round(occ[i])))
		var price: int = charged_price(b)
		var revenue: int = occupied * price
		var cost: int = 0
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
			"revenue": revenue, "cost": cost, "stars": stars_of(b.type_id, b.level), "services": services,
		})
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
	if commit:
		staying = next_staying
		last = {}
		for r: Dictionary in rows:
			last[str(int(r["id"]))] = r
	return result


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
		"campaigns": campaigns.duplicate(), "offers": offers.duplicate()}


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
