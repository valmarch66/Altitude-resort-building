class_name Resort
extends RefCounted
## Exploitation du domaine skiable, qui appartient au joueur : prix du forfait, fréquentation, recettes, charges et
## équipements (location, école, restaurant d'altitude, canons...). L'état vit dans SkiDomain ; tout est calcul pur.

const PRICE_MIN: int = 10
const PRICE_MAX: int = 70
const NET_PASS: float = 0.72       ## part du forfait qui reste après TVA, assurance et billetterie
## Fréquentation selon le mois (0 = janvier), sans puis avec canons à neige. Sans neige, tout s'arrête,
## sauf de juin à septembre avec la luge d'été.
const SEASON: Array[float] = [0.9, 1.25, 1.0, 0.40, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.35, 1.0]
const SEASON_SNOW: Array[float] = [1.0, 1.3, 1.1, 0.80, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.75, 1.1]
const SEASON_LUGE: Array[float] = [0.45, 0.60, 0.65, 0.45]   ## juin à septembre
## Personnel et énergie d'une remontée, par mois d'ouverture en hiver (30 % hors saison), en plus de l'entretien.
const STAFF: Dictionary = {"teleski": 7000, "tire": 4500, "telesiege": 15000, "tsd": 19000, "telecabine": 28000}
const LIFT_APPEAL: Dictionary = {"teleski": 0.05, "tire": 0.04, "telesiege": 0.10, "tsd": 0.14, "telecabine": 0.18}
const PLAN_APPEAL: float = 0.42    ## les tracés du plan de station comptent moins : c'est la clientèle à la journée qui grandit
## Skieurs venus de la vallée pour la journée, par niveau de station ; il leur faut des places de parking.
const DAY_TRIPS: Array[float] = [0.0, 34.0, 66.0, 104.0, 154.0, 194.0, 240.0, 285.0, 340.0, 405.0]
const CAR_FILL: float = 2.7        ## skieurs par place et par jour
const FREE_SPOTS: int = 25         ## places le long de la rue
const MAX_OFFERS: int = 3
const GROOM: int = 900             ## damage d'une piste, par mois d'hiver

## Équipements du domaine. spend : dépense nette par skieur (€) ; appeal : attrait ; upkeep : charges par mois.
const UPGRADES: Array[Dictionary] = [
	{"id": "rental", "name": "Location de skis", "cost": 90000, "days": 25, "spend": 4.0, "appeal": 0.04, "upkeep": 1400,
		"blurb": "Skis, casques et consignes au pied des pistes."},
	{"id": "school", "name": "École de ski", "cost": 70000, "days": 20, "spend": 2.5, "appeal": 0.10, "upkeep": 1200,
		"blurb": "Des cours pour les débutants, qui restent plus longtemps."},
	{"id": "night", "name": "Piste éclairée", "cost": 80000, "days": 20, "spend": 1.0, "appeal": 0.08, "upkeep": 900,
		"blurb": "Ski nocturne trois soirs par semaine."},
	{"id": "park", "name": "Snowpark", "cost": 110000, "days": 30, "spend": 0.5, "appeal": 0.14, "upkeep": 1500,
		"blurb": "Modules et tremplins : les jeunes de la vallée montent."},
	{"id": "snow", "name": "Canons à neige", "cost": 220000, "days": 40, "spend": 0.0, "appeal": 0.10, "upkeep": 2600,
		"blurb": "Novembre et avril deviennent de vrais mois de ski."},
	{"id": "resto", "name": "Restaurant d'altitude", "cost": 260000, "days": 45, "spend": 8.0, "appeal": 0.12, "upkeep": 4200,
		"blurb": "Terrasse plein sud à l'arrivée de la remontée."},
	{"id": "luge", "name": "Luge d'été et sentiers VTT", "cost": 160000, "days": 35, "spend": 1.0, "appeal": 0.05, "upkeep": 1100,
		"blurb": "La montagne travaille aussi de juin à septembre."},
	{"id": "tickets", "name": "Guichets et forfaits en ligne", "cost": 75000, "days": 20, "spend": 0.0, "appeal": 0.06, "upkeep": 1500, "front": true,
		"blurb": "Moins d'attente aux caisses et 6 % de recettes de forfaits en plus."},
	{"id": "parking1", "name": "Parking des pistes", "cost": 120000, "days": 25, "spend": 0.0, "appeal": 0.0, "upkeep": 700, "spots": 70, "front": true,
		"blurb": "70 places au pied du domaine pour les skieurs venus à la journée."},
	{"id": "parking2", "name": "Parking est", "cost": 240000, "days": 30, "spend": 0.0, "appeal": 0.0, "upkeep": 1400, "spots": 150, "need": "parking1", "front": true,
		"blurb": "150 places de plus et un arrêt de navette."},
	{"id": "parking3", "name": "Parking ouest", "cost": 480000, "days": 45, "spend": 0.5, "appeal": 0.04, "upkeep": 2600, "spots": 280, "need": "parking2", "front": true,
		"blurb": "280 places, bornes de recharge et accès direct aux remontées."},
	{"id": "shop", "name": "Magasin de sport", "cost": 150000, "days": 30, "spend": 3.0, "appeal": 0.03, "upkeep": 2800, "front": true,
		"blurb": "Gants, masques et farts : les oublis des vacanciers font vos ventes."},
	{"id": "bar", "name": "Bar du front de neige", "cost": 190000, "days": 35, "spend": 5.0, "appeal": 0.08, "upkeep": 3600, "front": true,
		"blurb": "Terrasse, braseros et musique à la fermeture des pistes."},
	{"id": "nursery", "name": "Garderie des neiges", "cost": 95000, "days": 25, "spend": 1.0, "appeal": 0.09, "upkeep": 2400, "front": true,
		"blurb": "Les parents skient, les petits aussi à leur manière."},
	{"id": "rescue", "name": "Poste de secours", "cost": 85000, "days": 20, "spend": 0.0, "appeal": 0.07, "upkeep": 2100, "front": true,
		"blurb": "Pisteurs et infirmerie : une station sérieuse se choisit les yeux fermés."},
]

## Offres pour les journées de ski, trois à la fois au plus. price : forfait moyen encaissé ; crowd : clientèle ;
## spend : dépenses par skieur ; cost : campagne par mois d'hiver ; need : équipement requis.
const OFFERS: Array[Dictionary] = [
	{"id": "famille", "name": "Forfait famille", "price": 0.86, "crowd": 1.20, "spend": 1.0, "cost": 600, "text": "Un enfant skie gratuitement pour deux adultes."},
	{"id": "matin", "name": "Demi-journée", "price": 0.93, "crowd": 1.09, "spend": 0.3, "cost": 300, "text": "Un forfait de quatre heures pour les skieurs pressés."},
	{"id": "scolaire", "name": "Mercredis des écoles", "price": 0.90, "crowd": 1.13, "spend": 0.4, "cost": 400, "need": "school", "text": "Les classes de la vallée remplissent les jours creux."},
	{"id": "nocturne", "name": "Soirées nocturnes", "price": 1.05, "crowd": 1.03, "spend": 0.8, "cost": 1400, "need": "night", "text": "Ski sous les projecteurs et fondue au retour."},
	{"id": "debutant", "name": "Première glisse", "price": 0.94, "crowd": 1.09, "spend": 0.9, "cost": 900, "need": "rental", "text": "Cours, matériel et forfait débutant en un seul prix."},
	{"id": "radio", "name": "Campagne régionale", "price": 1.0, "crowd": 1.12, "spend": 0.0, "cost": 5200, "text": "Affiches et radio dans les villes à deux heures de route."},
	{"id": "video", "name": "Film et réseaux", "price": 1.02, "crowd": 1.18, "spend": 0.2, "cost": 11000, "text": "Un film signé par des riders connus. Utile aux grands domaines."},
	{"id": "saison", "name": "Forfait saison en prévente", "price": 0.95, "crowd": 1.09, "spend": 0.4, "cost": 1200, "need": "tickets", "text": "Les habitués s'engagent dès l'automne."},
	{"id": "seminaire", "name": "Journées d'entreprise", "price": 1.03, "crowd": 1.02, "spend": 1.2, "cost": 2600, "need": "bar", "text": "Ski le matin, salle et cocktail l'après-midi."},
]


static func upgrade(id: String) -> Dictionary:
	for u: Dictionary in UPGRADES:
		if String(u["id"]) == id:
			return u
	return {}


static func offer(id: String) -> Dictionary:
	for o: Dictionary in OFFERS:
		if String(o["id"]) == id:
			return o
	return {}


## Effet cumulé des offres : {price, crowd, spend, cost}. La troisième offre touche surtout des clients déjà conquis.
static func offer_effect(d: SkiDomain) -> Dictionary:
	var e: Dictionary = {"price": 1.0, "crowd": 1.0, "spend": 0.0, "cost": 0}
	var gains: Array[float] = []
	for o: Dictionary in OFFERS:
		if d.offers.has(String(o["id"])):
			e["price"] = float(e["price"]) * float(o["price"])
			e["spend"] = float(e["spend"]) + float(o["spend"])
			e["cost"] = int(e["cost"]) + int(float(int(o["cost"])) * pow(float(maxi(d.level, 1)), 1.45))
			gains.append(float(o["crowd"]) - 1.0)
	gains.sort()
	gains.reverse()
	for i: int in gains.size():
		e["crowd"] = float(e["crowd"]) + gains[i] * [1.0, 0.65, 0.4][mini(i, 2)]
	return e


static func offer_error(d: SkiDomain, id: String) -> String:
	var o: Dictionary = offer(id)
	if o.is_empty():
		return "Offre inconnue."
	if d.offers.has(id):
		return ""
	if o.has("need") and not has(d, String(o["need"])):
		return "Demande : %s." % String(upgrade(String(o["need"]))["name"]).to_lower()
	if d.offers.size() >= MAX_OFFERS:
		return "Trois offres à la fois au plus."
	return ""


static func toggle_offer(g: Game, d: SkiDomain, id: String) -> String:
	var err: String = offer_error(d, id)
	if err != "":
		return err
	if d.offers.has(id):
		d.offers.erase(id)
	else:
		d.offers[id] = true
		g.flags["ski_offer"] = true
	g.changed.emit()
	return ""


## Résultat annuel en plus (ou en moins) si l'offre change d'état.
static func offer_gain(d: SkiDomain, city: City, id: String) -> int:
	var on: bool = d.offers.has(id)
	var before: int = year_net(d, city)
	if on:
		d.offers.erase(id)
	else:
		d.offers[id] = true
	var after: int = year_net(d, city)
	if on:
		d.offers[id] = true
		return before - after
	d.offers.erase(id)
	return after - before


static func spots(d: SkiDomain) -> int:
	var n: int = FREE_SPOTS
	for u: Dictionary in _open_upgrades(d):
		n += int(u.get("spots", 0))
	return n


## Skieurs à la journée : {want, room, come}. Au-delà des places de parking, ils font demi-tour.
static func day_trips(d: SkiDomain, month: int, price: int) -> Dictionary:
	var want: float = DAY_TRIPS[clampi(d.level, 1, 10) - 1] * float(offer_effect(d)["crowd"]) * d.reach * (0.6 + 0.8 * appeal(d)) \
		* price_effect(float(price), float(fair_price(d))) * season(d, month)
	var room: float = float(spots(d)) * CAR_FILL
	return {"want": int(want), "room": int(room), "come": minf(want, room)}


static func has(d: SkiDomain, id: String) -> bool:
	return d.works.has(id) and int(d.works[id]) <= 0


static func _open_upgrades(d: SkiDomain) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u: Dictionary in UPGRADES:
		if has(d, String(u["id"])):
			out.append(u)
	return out


## Attrait du domaine (0,3 à 2 environ) : remontées, pistes, variété des couleurs, équipements.
static func appeal(d: SkiDomain) -> float:
	var a: float = 0.30
	var colors: Dictionary = {}
	for i: int in d.pistes.size():
		if d.piste_open(i):
			a += 0.05 * (PLAN_APPEAL if d.pistes[i].has("lvl") else 1.0)
			colors[int(d.pistes[i]["color"])] = true
	a += 0.08 * float(colors.size())
	for j: int in d.lifts.size():
		if d.is_open(j):
			a += float(LIFT_APPEAL[String(d.lifts[j]["kind"])]) * (PLAN_APPEAL if d.lifts[j].has("lvl") else 1.0)
	for u: Dictionary in _open_upgrades(d):
		a += float(u["appeal"])
	return a if a < 1.2 else 1.2 + (a - 1.2) * 0.45      # une station immense ne séduit pas indéfiniment plus


## Prix que les skieurs trouvent juste pour ce domaine.
static func fair_price(d: SkiDomain) -> int:
	return int(round(12.0 + 22.0 * appeal(d)))


static func spend(d: SkiDomain) -> float:
	var s: float = 0.0
	for u: Dictionary in _open_upgrades(d):
		s += float(u["spend"])
	return s


static func season(d: SkiDomain, month: int) -> float:
	var s: float = (SEASON_SNOW if has(d, "snow") else SEASON)[month]
	if month >= 5 and month <= 8 and has(d, "luge"):
		s = SEASON_LUGE[month - 5]
	return s


## Un forfait trop cher vide les pistes, un forfait bradé les remplit sans rapporter plus.
static func price_effect(price: float, fair: float) -> float:
	return clampf(1.55 - 0.55 * pow(price / maxf(fair, 1.0), 1.6), 0.05, 1.45)


## Skieurs par jour attendus pour ce mois et ce prix (avant la limite de débit des remontées).
static func demand(d: SkiDomain, city: City, month: int, price: int) -> float:
	var clients: float = 40.0 + 0.06 * d.own_capacity() + 0.008 * (d.capacity() - d.own_capacity())
	if city != null:
		clients += float(city.tourists) * 0.75 + float(city.pop) * 0.20
	return clients * d.coach * d.reach * float(offer_effect(d)["crowd"]) * (0.6 + 0.8 * appeal(d)) * price_effect(float(price), float(fair_price(d))) * season(d, month) \
		+ float(day_trips(d, month, price)["come"])


## Compte d'exploitation d'un mois : {riders, demand, capacity, passes, extras, revenue, staff, groom, upkeep, costs, net}.
static func month_result(d: SkiDomain, city: City, month: int, price: int = -1) -> Dictionary:
	var pr: int = d.pass_price if price < 0 else price
	var want: float = demand(d, city, month, pr)
	var cap: float = d.capacity()
	var riders: float = minf(want, cap)
	var days: float = float(Catalog.DAYS_PER_MONTH)
	var winter: bool = month >= 10 or month <= 3
	var of: Dictionary = offer_effect(d)
	var passes: int = int(riders * days * float(pr) * NET_PASS * (1.0 if winter else 0.5) * float(of["price"]) * (1.06 if has(d, "tickets") else 1.0))
	var extras: int = int(riders * days * (spend(d) + float(of["spend"])))
	var staff: int = 0
	var up: int = 0
	for i: int in d.lifts.size():
		if d.is_open(i):
			staff += int(float(int(STAFF[String(d.lifts[i]["kind"])])) * (1.0 if winter else (0.3 if season(d, month) > 0.0 else 0.1)))
			up += int(SkiDomain.lift_def(String(d.lifts[i]["kind"]))["upkeep"])
	var groom: int = 0
	for j: int in d.pistes.size():
		if winter and d.piste_open(j):
			groom += GROOM
	for u: Dictionary in _open_upgrades(d):
		up += int(float(int(u["upkeep"])) * (1.0 if u.has("spots") else 1.0 + 0.45 * float(d.level - 1)))
	# Direction, pisteurs, assurance : la structure grandit avec la station.
	staff += int(3400.0 * pow(float(d.level - 1), 1.35) * (1.0 if winter else 0.35))
	up = int(float(up) * d.power)
	var saved: int = int(float(up) * d.saver)
	up -= saved
	var promo: int = int(of["cost"]) if winter else 0
	var costs: int = staff + groom + up + promo
	return {"riders": int(riders), "demand": int(want), "capacity": int(cap), "passes": passes, "extras": extras, "revenue": passes + extras,
		"staff": staff, "groom": groom, "upkeep": up, "promo": promo, "saved": saved, "day": int(day_trips(d, month, pr)["come"]), "costs": costs, "net": passes + extras - costs}


## Résultat d'une année entière au prix donné, à clientèle constante.
static func year_net(d: SkiDomain, city: City, price: int = -1) -> int:
	var t: int = 0
	for m: int in 12:
		t += int(month_result(d, city, m, price)["net"])
	return t


## Prix le plus rentable aujourd'hui (conseil du directeur des pistes).
static func best_price(d: SkiDomain, city: City) -> int:
	var best: int = d.pass_price
	var bn: int = -999999999
	for p: int in range(PRICE_MIN, PRICE_MAX + 1, 2):
		var n: int = year_net(d, city, p)
		if n > bn:
			bn = n
			best = p
	return best


## Gain annuel estimé d'un équipement (pour l'afficher avant l'achat).
static func upgrade_gain(d: SkiDomain, city: City, id: String) -> int:
	if d.works.has(id):
		return 0
	var before: int = year_net(d, city)
	var fair: int = fair_price(d)
	d.works[id] = 0
	var p2: int = clampi(d.pass_price + fair_price(d) - fair, PRICE_MIN, PRICE_MAX)
	var after: int = year_net(d, city, p2)
	d.works.erase(id)
	return after - before


## Une grande station veut de grands équipements : coût et charges suivent le niveau.
static func upgrade_cost(d: SkiDomain, id: String) -> int:
	var u: Dictionary = upgrade(id)
	if u.has("spots"):
		return int(u["cost"])
	return roundi(float(int(u["cost"])) * (1.0 + 0.75 * float(d.level - 1)) / 5000.0) * 5000


static func upgrade_error(g: Game, d: SkiDomain, id: String) -> String:
	var u: Dictionary = upgrade(id)
	if u.is_empty():
		return "Équipement inconnu."
	if d.works.has(id):
		return "Déjà ouvert." if has(d, id) else "Déjà en travaux."
	if u.has("need") and not has(d, String(u["need"])):
		return "D'abord : %s." % String(upgrade(String(u["need"]))["name"]).to_lower()
	if g.cash < upgrade_cost(d, id):
		return "Il vous manque %s." % Catalog.money(upgrade_cost(d, id) - g.cash)
	return ""


static func build_upgrade(g: Game, d: SkiDomain, id: String) -> String:
	var err: String = upgrade_error(g, d, id)
	if err != "":
		return err
	var u: Dictionary = upgrade(id)
	var cost: int = upgrade_cost(d, id)
	g.cash -= cost
	g.acc["build"] = int(g.acc["build"]) + cost
	d.works[id] = int(u["days"])
	d.version += 1
	g.flags["resort_works"] = true
	g.push_news("Travaux lancés sur votre domaine : %s, ouverture dans %s." % [String(u["name"]).to_lower(), Catalog.days(int(u["days"]))], "info")
	g.changed.emit()
	return ""


static func set_price(g: Game, d: SkiDomain, price: int) -> void:
	d.pass_price = clampi(price, PRICE_MIN, PRICE_MAX)
	g.changed.emit()


static func step_day(g: Game, d: SkiDomain) -> void:
	for id: Variant in d.works.keys():
		var left: int = int(d.works[id])
		if left <= 0:
			continue
		d.works[id] = left - 1
		if left == 1:
			d.version += 1
			var u: Dictionary = upgrade(String(id))
			g.push_news("Votre domaine s'équipe : %s ouvre. %s" % [String(u["name"]).to_lower(), String(u["blurb"])], "good")


## Fin de mois : la caisse du domaine rejoint votre trésorerie.
static func close_month(g: Game, city: City, d: SkiDomain) -> void:
	var m: int = (g.month_index() + 11) % 12 if g.day_of_month() == 1 and g.day > 0 else g.month_index()
	var r: Dictionary = month_result(d, city, m)
	r["month"] = m
	r["price"] = d.pass_price
	d.last = r
	var net: int = int(r["net"])
	d.history.append(net)
	if d.history.size() > 24:
		d.history.pop_front()
	g.team.book_lifts(g, int(r["saved"]))
	g.cash += net
	g.acc["resort"] = int(g.acc.get("resort", 0)) + net
	if net >= 50000:
		g.flags["resort_50k"] = true
	g.push_news("Votre domaine : %s en %s (%d skieurs par jour, recettes %s, charges %s)." % [("+" if net >= 0 else "") + Catalog.money(net),
		Catalog.MONTH_SHORT[m], int(r["riders"]), Catalog.money(int(r["revenue"])), Catalog.money(int(r["costs"]))], "good" if net >= 0 else "info")
