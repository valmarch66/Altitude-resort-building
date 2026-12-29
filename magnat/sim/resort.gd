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
const STAFF: Dictionary = {"teleski": 7000, "telesiege": 15000, "telecabine": 28000}
const LIFT_APPEAL: Dictionary = {"teleski": 0.05, "telesiege": 0.10, "telecabine": 0.18}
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
]


static func upgrade(id: String) -> Dictionary:
	for u: Dictionary in UPGRADES:
		if String(u["id"]) == id:
			return u
	return {}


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
			a += 0.05
			colors[int(d.pistes[i]["color"])] = true
	a += 0.08 * float(colors.size())
	for j: int in d.lifts.size():
		if d.is_open(j):
			a += float(LIFT_APPEAL[String(d.lifts[j]["kind"])])
	for u: Dictionary in _open_upgrades(d):
		a += float(u["appeal"])
	return a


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
	var clients: float = 40.0 + 0.06 * d.capacity()
	if city != null:
		clients += float(city.tourists) * 0.75 + float(city.pop) * 0.20
	return clients * d.coach * d.reach * (0.6 + 0.8 * appeal(d)) * price_effect(float(price), float(fair_price(d))) * season(d, month)


## Compte d'exploitation d'un mois : {riders, demand, capacity, passes, extras, revenue, staff, groom, upkeep, costs, net}.
static func month_result(d: SkiDomain, city: City, month: int, price: int = -1) -> Dictionary:
	var pr: int = d.pass_price if price < 0 else price
	var want: float = demand(d, city, month, pr)
	var cap: float = d.capacity()
	var riders: float = minf(want, cap)
	var days: float = float(Catalog.DAYS_PER_MONTH)
	var winter: bool = month >= 10 or month <= 3
	var passes: int = int(riders * days * float(pr) * NET_PASS * (1.0 if winter else 0.5))
	var extras: int = int(riders * days * spend(d))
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
		up += int(u["upkeep"])
	up = int(float(up) * d.power)
	var costs: int = staff + groom + up
	return {"riders": int(riders), "demand": int(want), "capacity": int(cap), "passes": passes, "extras": extras, "revenue": passes + extras,
		"staff": staff, "groom": groom, "upkeep": up, "costs": costs, "net": passes + extras - costs}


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


static func upgrade_error(g: Game, d: SkiDomain, id: String) -> String:
	var u: Dictionary = upgrade(id)
	if u.is_empty():
		return "Équipement inconnu."
	if d.works.has(id):
		return "Déjà ouvert." if has(d, id) else "Déjà en travaux."
	if g.cash < int(u["cost"]):
		return "Il vous manque %s." % Catalog.money(int(u["cost"]) - g.cash)
	return ""


static func build_upgrade(g: Game, d: SkiDomain, id: String) -> String:
	var err: String = upgrade_error(g, d, id)
	if err != "":
		return err
	var u: Dictionary = upgrade(id)
	g.cash -= int(u["cost"])
	g.acc["build"] = int(g.acc["build"]) + int(u["cost"])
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
	g.cash += net
	g.acc["resort"] = int(g.acc.get("resort", 0)) + net
	if net >= 50000:
		g.flags["resort_50k"] = true
	g.push_news("Votre domaine : %s en %s (%d skieurs par jour, recettes %s, charges %s)." % [("+" if net >= 0 else "") + Catalog.money(net),
		Catalog.MONTH_SHORT[m], int(r["riders"]), Catalog.money(int(r["revenue"])), Catalog.money(int(r["costs"]))], "good" if net >= 0 else "info")
