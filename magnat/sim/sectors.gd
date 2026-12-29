class_name Sectors
extends RefCounted
## Les secteurs autour de chaque village : forêt, versant ensoleillé, lac, alpage. Hors de la grille, chacun s'achète d'un bloc
## et reçoit un seul aménagement, au choix. État : City.sectors (clé de sauvegarde facultative), id -> {opt, left, days, paid}.

## Aménagement : year = résultat annuel, season = quand il rapporte (an, hiver, ete), charm = attractivité, build = remise chantiers.
const LIST: Array[Dictionary] = [
	{"id": "foret", "name": "Forêt communale", "tier": 0, "cost": 120000, "text": "Des épicéas à perte de vue, à l'ouest du village.", "options": [
		{"id": "bois", "name": "Exploitation forestière", "cost": 180000, "days": 40, "year": 52000, "season": "an", "charm": -1.5, "build": 0.03, "text": "Coupes raisonnées et scierie de plein air. Vos chantiers coûtent 3 % de moins."},
		{"id": "sentiers", "name": "Parc de sentiers", "cost": 140000, "days": 35, "year": 9000, "season": "ete", "charm": 4.0, "build": 0.0, "text": "Belvédères et parcours en forêt. Peu de recettes, un village plus désirable."}]},
	{"id": "soleil", "name": "Versant ensoleillé", "tier": 1, "cost": 320000, "text": "Le coteau qui garde le soleil jusqu'au soir.", "options": [
		{"id": "chalets", "name": "Domaine de chalets", "cost": 1100000, "days": 120, "year": 168000, "season": "hiver", "charm": 1.0, "build": 0.0, "text": "Cinq chalets loués à la semaine avec service."},
		{"id": "verger", "name": "Ferme et vergers", "cost": 260000, "days": 60, "year": 26000, "season": "ete", "charm": 3.0, "build": 0.0, "text": "Produits du pays, animaux et table d'hôtes."}]},
	{"id": "lac", "name": "Lac", "tier": 1, "cost": 260000, "text": "Un lac de montagne au sud du village.", "options": [
		{"id": "loisirs", "name": "Base de loisirs", "cost": 420000, "days": 70, "year": 84000, "season": "ete", "charm": 2.0, "build": 0.0, "text": "Baignade, barques et guinguette. Tout se joue l'été."},
		{"id": "thermes", "name": "Thermes du lac", "cost": 980000, "days": 130, "year": 138000, "season": "an", "charm": 3.5, "build": 0.0, "text": "Bassins fumants face à l'eau, ouverts toute l'année."}]},
	{"id": "alpage", "name": "Alpage d'altitude", "tier": 2, "cost": 240000, "text": "Un replat au-dessus des derniers sapins.", "options": [
		{"id": "refuge", "name": "Refuge et restaurant", "cost": 520000, "days": 90, "year": 98000, "season": "hiver", "charm": 1.5, "build": 0.0, "text": "La terrasse où tous les skieurs s'arrêtent."},
		{"id": "ciel", "name": "Observatoire", "cost": 460000, "days": 90, "year": 21000, "season": "an", "charm": 5.0, "build": 0.0, "text": "Un ciel d'une pureté rare, et une réputation qui dépasse la vallée."}]},
]

const MONTHS: Dictionary = {
	"an": [1.1, 1.2, 1.1, 0.9, 0.8, 1.0, 1.2, 1.2, 0.9, 0.8, 0.7, 1.1],
	"hiver": [2.4, 3.0, 2.3, 0.9, 0.0, 0.1, 0.4, 0.4, 0.0, 0.0, 0.2, 2.3],
	"ete": [0.1, 0.1, 0.1, 0.4, 1.3, 2.3, 3.2, 3.2, 1.0, 0.3, 0.0, 0.0],
}


static func def(id: String) -> Dictionary:
	for s: Dictionary in LIST:
		if String(s["id"]) == id:
			return s
	return {}


static func option(id: String, opt: String) -> Dictionary:
	for o: Dictionary in ((def(id).get("options", []) as Array)):
		if String(o["id"]) == opt:
			return o
	return {}


## Où il se trouve sur la carte, selon le territoire.
static func at(place: int, id: String) -> Vector2:
	match id:
		"foret":
			return Vector2(-360.0, -20.0) if place != 3 else Vector2(-360.0, 60.0)
		"soleil":
			return Vector2(360.0, 20.0)
		"lac":
			var l: Vector4 = City.LAKES[place]
			return Vector2(l.x + l.z * 0.2, l.y - l.w * 1.32) if place != 2 else Vector2(196.0, 262.0)
	return Vector2(-236.0, -372.0)


## Secteur touché sur la carte, -1 sinon.
static func near(place: int, p: Vector2) -> int:
	for i: int in LIST.size():
		if at(place, String(LIST[i]["id"])).distance_to(p) < 44.0:
			return i
	return -1


static func land_cost(g: Game, id: String) -> int:
	return int(round(float(int(def(id)["cost"])) * float(Region.place(g.place)["land"]) / 5000.0)) * 5000


static func work_cost(g: Game, o: Dictionary) -> int:
	return int(round(float(int(o["cost"])) * float(Region.place(g.place)["build"]) * (1.0 - g.city.group_rebate) / 5000.0)) * 5000


## Résultat d'un mois donné (0 = janvier), selon le territoire et la taille du village.
static func month(g: Game, o: Dictionary, mi: int) -> int:
	var k: float = 0.75 + 0.15 * float(g.city.tier)
	var tour: float = 0.5 + 0.5 * float(Region.place(g.place)["tour"])
	var s: String = String(o["season"])
	if s == "ete":
		tour *= 1.0 + 0.5 * float(Region.place(g.place)["summer"])
	elif s == "hiver":
		tour *= 0.6 + 0.4 * float(Region.place(g.place)["snow"])
	return int(float(int(o["year"])) / 12.0 * float((MONTHS[s] as Array)[mi]) * k * tour * (1.0 + g.group_tour * 0.5))


static func year(g: Game, o: Dictionary) -> int:
	var t: int = 0
	for m: int in 12:
		t += month(g, o, m)
	return t


static func buy_error(g: Game, id: String) -> String:
	var s: Dictionary = def(id)
	if g.city.sectors.has(id):
		return "Ce secteur est déjà à vous."
	if g.city.tier < int(s["tier"]):
		return "S'ouvre au rang %s." % String(City.TIERS[int(s["tier"])]["name"])
	var c: int = land_cost(g, id)
	return "Il vous manque %s." % Catalog.money(c - g.cash) if g.cash < c else ""


static func buy(g: Game, id: String) -> String:
	var err: String = buy_error(g, id)
	if err != "":
		return err
	var c: int = land_cost(g, id)
	g.cash -= c
	g.acc["purchases"] = int(g.acc["purchases"]) + c
	g.city.sectors[id] = {"opt": "", "left": 0, "days": 1, "paid": c}
	g.city.version += 1
	g.push_news("%s : le secteur est à vous. Reste à choisir ce que vous en faites." % String(def(id)["name"]), "good")
	g.changed.emit()
	return ""


static func build(g: Game, id: String, opt: String) -> String:
	var e: Dictionary = g.city.sectors.get(id, {}) as Dictionary
	var o: Dictionary = option(id, opt)
	if e.is_empty() or o.is_empty():
		return "Achetez d'abord le secteur."
	if String(e["opt"]) != "":
		return "Ce secteur est déjà aménagé."
	var c: int = work_cost(g, o)
	if g.cash < c:
		return "Il vous manque %s." % Catalog.money(c - g.cash)
	g.cash -= c
	g.acc["build"] = int(g.acc["build"]) + c
	e["opt"] = opt
	e["left"] = int(o["days"])
	e["days"] = int(o["days"])
	e["paid"] = int(e["paid"]) + c
	g.city.version += 1
	g.push_news("Chantier lancé : %s, livré dans %s." % [String(o["name"]), Catalog.days(int(o["days"]))], "good")
	g.changed.emit()
	return ""


static func active(c: City) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: Variant in c.sectors:
		var e: Dictionary = c.sectors[id]
		if String(e["opt"]) != "" and int(e["left"]) <= 0:
			var o: Dictionary = option(String(id), String(e["opt"]))
			if not o.is_empty():
				out.append(o)
	return out


static func charm(c: City) -> float:
	var t: float = 0.0
	for o: Dictionary in active(c):
		t += float(o["charm"])
	return t


static func rebate(c: City) -> float:
	var t: float = 0.0
	for o: Dictionary in active(c):
		t += float(o["build"])
	return t


static func worth(c: City) -> int:
	var t: int = 0
	for id: Variant in c.sectors:
		t += int((c.sectors[id] as Dictionary)["paid"])
	return t


static func step_day(g: Game) -> void:
	for id: Variant in g.city.sectors:
		var e: Dictionary = g.city.sectors[id]
		if int(e["left"]) > 0:
			e["left"] = int(e["left"]) - 1
			if int(e["left"]) == 0:
				g.city.version += 1
				g.push_news("%s ouvre ses portes." % String(option(String(id), String(e["opt"]))["name"]), "goal")


static func close_month(g: Game) -> void:
	var t: int = 0
	var mi: int = (g.month_index() + 11) % 12
	for o: Dictionary in active(g.city):
		t += month(g, o, mi)
	g.cash += t
	g.acc["sectors"] = int(g.acc.get("sectors", 0)) + t


static func from_dict(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: Variant in d:
		var e: Dictionary = d[id] as Dictionary
		if not def(String(id)).is_empty():
			out[String(id)] = {"opt": String(e.get("opt", "")), "left": int(e.get("left", 0)), "days": maxi(1, int(e.get("days", 1))), "paid": int(e.get("paid", 0))}
	return out
