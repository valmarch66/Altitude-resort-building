class_name Ventures
extends RefCounted
## Activités commerciales (boulangerie, bar après-ski, location de skis, restaurant d'altitude, spa, patinoire).
## L'état vit sur le lot (venture, v_gamme, v_staff, v_level, rating) ; ce fichier calcule le chiffre d'affaires,
## les charges, la note des clients, la valeur du fonds et l'effet sur l'attractivité de la station.

const GAMME_REV: Array[float] = [0.0, 0.8, 1.0, 1.3]
const GAMME_COGS: Array[float] = [0.0, 0.9, 1.0, 1.15]
const STAFF_MULT: Array[float] = [0.0, 0.75, 1.0, 1.3]
const STAFF_CAP: Array[float] = [0.0, 0.86, 1.0, 1.05]
## Activités possibles dans un local commercial du village (les autres demandent un bâtiment dédié).
const IN_SHOP: Array[String] = ["boulangerie", "bar", "skishop", "resto"]

const REVIEWS_GOOD: Array[String] = ["Accueil adorable, on revient chaque hiver.", "Le meilleur de la station, tout simplement.",
	"Service rapide et souriant malgré le monde.", "Une adresse qu'on recommande les yeux fermés."]
const REVIEWS_MID: Array[String] = ["Bien, mais beaucoup d'attente le samedi.", "Correct, sans plus pour le prix.",
	"Sympathique, la déco mériterait un coup de frais.", "Bon produit, personnel un peu débordé."]
const REVIEWS_BAD: Array[String] = ["Trop d'attente, personnel débordé.", "Cher et décevant.",
	"Locaux fatigués, ambiance triste.", "On ne nous y reprendra pas."]


static func data(l: Lot) -> Dictionary:
	return Catalog.venture(l.venture)


## Gamme qui plaît le plus à la clientèle du quartier.
static func ideal_gamme(district: String) -> int:
	match district:
		"front", "adret":
			return 3
		"centre":
			return 2
	return 1


static func _loc_factor(g: Game, l: Lot) -> float:
	var d: Dictionary = Catalog.district(g.building_of(l).district)
	match String(data(l)["loc"]):
		"ski":
			return 0.6 + 0.4 * float(d["ski"])
		"view":
			return 0.75 + 0.25 * maxf(float(d["view"]), float(d["ski"]))
	return 1.0 if String(d["id"]) == "centre" else (0.95 if String(d["id"]) == "front" else 0.82)


static func _size_factor(l: Lot) -> float:
	var v: Dictionary = data(l)
	var mid: float = (float(v["s_min"]) + float(v["s_max"])) * 0.5
	return clampf(float(l.surface) / mid, 0.6, 1.4)


## Chiffre d'affaires d'un mois (mi = mois, boost = demande du moment).
static func month_revenue(g: Game, l: Lot, mi: int, boost: float) -> float:
	var v: Dictionary = data(l)
	var season: float = float((v["season"] as Array)[mi])
	var demand: float = (0.7 + g.station_attract() / 200.0) * boost
	var k: float = GAMME_REV[clampi(l.v_gamme, 1, 3)] * (0.55 + 0.12 * l.rating) * (1.0 + 0.08 * float(l.v_level)) * STAFF_CAP[clampi(l.v_staff, 1, 3)]
	return float(v["peak"]) * season * demand * _loc_factor(g, l) * _size_factor(l) * k


## Charges d'un mois : achats, personnel (saisonniers en plus l'hiver), charges fixes.
static func month_costs(l: Lot, revenue: float, mi: int, supply: float = 1.0) -> Dictionary:
	var v: Dictionary = data(l)
	var season: float = float((v["season"] as Array)[mi])
	var cogs: float = revenue * float(v["cogs"]) * GAMME_COGS[clampi(l.v_gamme, 1, 3)] * supply
	var heads: float = float(v["staff"]) * STAFF_MULT[clampi(l.v_staff, 1, 3)] * _size_factor(l)
	var staff: float = heads * (0.35 + 0.65 * season) * float(Catalog.VENTURE_WAGE) * (1.1 if l.v_gamme >= 3 else 1.0)
	var fixed: float = float(v["fixed"]) * (1.0 + 0.1 * float(l.v_level))
	return {"cogs": cogs, "staff": staff, "fixed": fixed, "total": cogs + staff + fixed}


## Résultat mensuel moyen sur une année (avant impôt), avec la note et les réglages actuels.
static func est_month_profit(g: Game, l: Lot) -> int:
	var s: float = 0.0
	for mi: int in 12:
		var rev: float = month_revenue(g, l, mi, 1.0)
		s += rev - float(month_costs(l, rev, mi, g.firms.shop_factor(g))["total"])
	return int(s / 12.0)


## Chiffre d'affaires annuel estimé.
static func est_year_revenue(g: Game, l: Lot) -> int:
	var s: float = 0.0
	for mi: int in 12:
		s += month_revenue(g, l, mi, 1.0)
	return int(s)


## Valeur du fonds de commerce : environ deux ans et demi de résultat, jamais moins d'un quart du coût de création.
static func goodwill(g: Game, l: Lot) -> int:
	var v: Dictionary = data(l)
	var floor_v: float = float(v["open"]) * _size_factor(l) * 0.25
	return int(maxf(floor_v, float(est_month_profit(g, l)) * 12.0 * 2.5))


static func open_cost(l: Lot, vid: String) -> int:
	var v: Dictionary = Catalog.venture(vid)
	var mid: float = (float(v["s_min"]) + float(v["s_max"])) * 0.5
	return int(round(float(v["open"]) * clampf(float(l.surface) / mid, 0.6, 1.4) / 1000.0)) * 1000


static func upgrade_cost(l: Lot) -> int:
	return int(round(float(open_cost(l, l.venture)) * (0.35 + 0.15 * float(l.v_level)) / 1000.0)) * 1000


## Note visée par les clients : effectif, améliorations, état des locaux, gamme adaptée au quartier.
static func target_rating(g: Game, l: Lot) -> float:
	var ideal: int = ideal_gamme(g.building_of(l).district)
	var t: float = 3.6 + 0.45 * float(l.v_staff - 2) + 0.25 * float(l.v_level) + (l.condition - 70.0) / 60.0
	t -= 0.45 * float(absi(l.v_gamme - ideal))
	if l.v_gamme >= 3 and l.v_staff <= 1:
		t -= 0.4  # haut de gamme sans personnel : les clients ne pardonnent pas
	return clampf(t, 1.0, 5.0)


# =============================================================================================
# Actions du joueur
# =============================================================================================

## Ouvre une activité dans un local commercial (ou relance l'exploitation d'un établissement).
static func open_in(g: Game, l: Lot, vid: String) -> String:
	if l.owner != 0:
		return "Ce local n'est pas à vous."
	if l.in_works():
		return "Attendez la fin du chantier."
	if l.selling:
		return "Le local est en vente."
	if l.venture != "":
		if l.is_open():
			return "L'établissement est déjà ouvert."
		l.rent_mode = "exploit"
		l.tenant = false
		refresh_effects(g)
		g.changed.emit()
		return ""
	if l.kind != "commerce":
		return "Il faut un local commercial."
	if not IN_SHOP.has(vid):
		return "Cette activité demande un bâtiment dédié."
	var cost: int = open_cost(l, vid)
	if g.cash - cost < Catalog.OVERDRAFT_LIMIT:
		return "Il faut %s pour aménager et équiper le local." % Catalog.money(cost)
	g.cash -= cost
	g.acc["works"] = int(g.acc["works"]) + cost
	l.invested += cost
	l.venture = vid
	l.v_gamme = ideal_gamme(g.building_of(l).district) if vid != "boulangerie" else 2
	l.v_staff = 2
	l.v_level = 0
	l.v_profit = 0
	l.v_revenue = 0
	l.rating = 3.6
	l.rent_mode = "exploit"
	l.tenant = false
	l.agency = false
	g.flags["venture"] = true
	g.push_news("Ouverture : %s au %s. Aménagement %s." % [String(Catalog.venture(vid)["name"]).to_lower(), g.building_of(l).name,
		Catalog.money(cost)], "good")
	refresh_effects(g)
	g._check_objectives()
	g.changed.emit()
	return ""


## Ferme l'exploitation en direct (le fonds reste à vous ; vous pouvez le mettre en gérance).
static func close(g: Game, l: Lot) -> void:
	if l.is_open():
		l.rent_mode = ""
		refresh_effects(g)
		g.changed.emit()


static func set_gamme(g: Game, l: Lot, gamme: int) -> void:
	l.v_gamme = clampi(gamme, 1, 3)
	g.changed.emit()


static func set_staff(g: Game, l: Lot, staff: int) -> void:
	l.v_staff = clampi(staff, 1, 3)
	g.changed.emit()


static func upgrade(g: Game, l: Lot) -> String:
	if l.owner != 0 or l.venture == "":
		return "Pas d'établissement à améliorer."
	if l.v_level >= 3:
		return "L'établissement est déjà au sommet."
	var cost: int = upgrade_cost(l)
	if g.cash - cost < Catalog.OVERDRAFT_LIMIT:
		return "Il faut %s pour ces travaux." % Catalog.money(cost)
	g.cash -= cost
	g.acc["works"] = int(g.acc["works"]) + cost
	l.invested += cost
	l.v_level += 1
	l.rating = minf(5.0, l.rating + 0.2)
	l.condition = minf(100.0, l.condition + 15.0)
	g.push_news("%s, %s : nouvelle amélioration (niveau %d)." % [l.kind_name(), g.building_of(l).name, l.v_level], "good")
	g.changed.emit()
	return ""


## Revend le fonds de commerce d'un local : le local redevient libre, les murs restent à vous.
static func sell_goodwill(g: Game, l: Lot) -> String:
	if l.owner != 0 or l.venture == "":
		return "Pas de fonds à revendre."
	if l.kind != "commerce":
		return "Cet établissement se vend avec ses murs : passez par « Vendre ce bien »."
	var price: int = goodwill_sale_net(g, l)
	g.cash += price
	g.acc["sales"] = int(g.acc["sales"]) + price
	g.push_news("Fonds de commerce cédé : %s, %s, pour %s net." % [l.kind_name(), g.building_of(l).name, Catalog.money(price)], "good")
	l.venture = ""
	l.rent_mode = ""
	l.v_level = 0
	l.v_profit = 0
	l.v_revenue = 0
	l.rating = 4.0
	refresh_effects(g)
	g.changed.emit()
	return ""


## Net encaissé en revendant le fonds : prix moins 10 % de frais et 30 % d'impôt sur la plus-value.
static func goodwill_sale_net(g: Game, l: Lot) -> int:
	var gw: int = goodwill(g, l)
	var fees: int = int(float(gw) * 0.1)
	var gain: int = maxi(0, gw - fees - open_cost(l, l.venture))
	return gw - fees - int(float(gain) * Catalog.FLAT_TAX)


# =============================================================================================
# Pas de temps
# =============================================================================================

static func step_day(g: Game) -> void:
	var mi: int = g.month_index()
	for l: Lot in g.lots:
		if l.owner != 0 or not l.is_open() or l.in_works():
			continue
		var rev: float = month_revenue(g, l, mi, g.demand_boost) / 30.0
		var cost: float = float(month_costs(l, rev * 30.0, mi, g.firms.shop_factor(g))["total"]) / 30.0
		var net: int = int(rev - cost)
		g.cash += net
		l.month_income += net
		l.v_revenue += int(rev)
		g.acc["ventures"] = int(g.acc.get("ventures", 0)) + net
		l.condition = maxf(0.0, l.condition - 0.03)


## Fin de mois : la note des clients évolue, un avis est laissé, le résultat est mémorisé.
static func close_month(g: Game) -> void:
	for l: Lot in g.lots:
		if l.owner != 0 or not l.is_open():
			continue
		var t: float = target_rating(g, l)
		l.rating = clampf(l.rating + (t - l.rating) * 0.4 + g.rng.range_float(-0.12, 0.12), 1.0, 5.0)
		l.v_profit = l.month_income
		var pool: Array[String] = REVIEWS_GOOD if l.rating >= 4.0 else (REVIEWS_MID if l.rating >= 2.8 else REVIEWS_BAD)
		l.review = pool[g.rng.range_int(0, pool.size() - 1)]
		l.review_by = "Clients"
		l.v_revenue = 0
		if l.rating >= 4.5:
			g.flags["venture_star"] = true
	refresh_effects(g)


## Apport des établissements du joueur à l'attractivité de la station et aux prix du quartier.
static func refresh_effects(g: Game) -> void:
	var bonus: float = 0.0
	var local: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	for l: Lot in g.lots:
		if l.owner != 0 or l.venture == "":
			continue
		var w: float = float(data(l)["attract"])
		var k: float = 0.0
		if l.is_open():
			k = (l.rating - 2.5) / 2.0
		elif l.rent_mode == "annee" and l.tenant:
			k = 0.4
		bonus += w * k
		var di: int = Catalog.district_index(g.building_of(l).district)
		local[di] += 0.006 * w * maxf(0.0, k)
	g.attract_bonus = clampf(bonus, -4.0, 12.0)
	for i: int in local.size():
		g.venue_boost[i] = minf(local[i], 0.05)
