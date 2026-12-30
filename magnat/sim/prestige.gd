class_name Prestige
extends RefCounted
## Projets de prestige : trois monuments qu'on ne bâtit qu'une fois par village. Ils se paient en trois tranches ; si l'argent manque
## à l'échéance, le chantier s'arrête et attend. Le bâtiment est un équipement de la carte (City.civic). Clé facultative « prestige ».

const ITEMS: Array[Dictionary] = [
	{"id": "belvedere", "name": "Tour panoramique", "short": "Tour", "kind": "civic", "prestige": true, "cat": "loisirs", "cost": 5400000, "days": 150, "unique": true, "upkeep": 0,
		"radius": 150.0, "value": 0.08, "res": 0.0, "com": 0.05, "tour": 0.16, "attract": 5.0, "w": 20.0, "d": 20.0, "tiers": 1, "station": 4, "stars": 0.0, "year": 520000, "season": "an",
		"blurb": "Un salon tout en verre au-dessus des sapins.", "effect": "On vient de loin pour la vue : visiteurs en plus, +8 % de valeur autour."},
	{"id": "palais", "name": "Palais des festivals", "short": "Palais", "kind": "civic", "prestige": true, "cat": "loisirs", "cost": 8600000, "days": 200, "unique": true, "upkeep": 0,
		"radius": 170.0, "value": 0.10, "res": 0.0, "com": 0.12, "tour": 0.18, "attract": 6.0, "w": 22.0, "d": 20.0, "tiers": 2, "station": 5, "stars": 1.5, "year": 760000, "season": "ete",
		"blurb": "Une nef de verre, une scène et un tapis rouge.", "effect": "Vos fêtes attirent 25 % de monde en plus, et l'été se remplit."},
	{"id": "palace", "name": "Grand palace", "short": "Palace", "kind": "civic", "prestige": true, "cat": "loisirs", "cost": 15500000, "days": 260, "unique": true, "upkeep": 0,
		"radius": 190.0, "value": 0.13, "res": 0.0, "com": 0.10, "tour": 0.14, "attract": 7.0, "w": 22.0, "d": 20.0, "tiers": 3, "station": 6, "stars": 2.5, "year": 1650000, "season": "hiver",
		"blurb": "Six étages, deux tours et une marquise.", "effect": "La clientèle la plus aisée des Alpes : +13 % de valeur autour."},
]
const PHASES: Array[String] = ["Fondations", "Gros œuvre", "Finitions"]
const JOBS: Dictionary = {"belvedere": 14.0, "palais": 22.0, "palace": 60.0}
const PARTY_CROWD: float = 1.25

var built: Dictionary = {}           ## projet -> {p, cost, paid (tranches payées), wait (chantier arrêté), got, last}


static func is_one(id: String) -> bool:
	return not item(id).is_empty()


static func item(id: String) -> Dictionary:
	for it: Dictionary in ITEMS:
		if String(it["id"]) == id:
			return it
	return {}


func exists(id: String) -> bool:
	return built.has(id)


func is_open(g: Game, id: String) -> bool:
	return built.has(id) and g.city != null and int(g.city.civic_at(int((built[id] as Dictionary)["p"])).get("left", 1)) <= 0


static func cost(_g: Game, id: String) -> int:
	return int(item(id)["cost"])


static func slice(total: int, k: int) -> int:
	var one: int = int(float(total) / 3.0 / 10000.0) * 10000
	return one if k < 2 else total - 2 * one


## Conditions : [[texte, remplie]].
func conditions(g: Game, id: String) -> Array[Array]:
	var it: Dictionary = item(id)
	var out: Array[Array] = [["Village au rang %s" % String(City.TIERS[int(it["tiers"])]["name"]), g.city.tier >= int(it["tiers"])],
		["Station de ski au niveau %d (vous : %d)" % [int(it["station"]), g.city.domain.level], g.city.domain.level >= int(it["station"])]]
	if float(it["stars"]) > 0.0:
		var best: float = 0.0
		for q: String in Quarters.IDS:
			best = maxf(best, g.quarters.stars(q))
		out.append(["Un quartier coté %s étoiles (vous : %s)" % [_n(float(it["stars"])), _n(best)], best >= float(it["stars"])])
	return out


static func _n(v: float) -> String:
	return ("%.1f" % v).replace(".", ",").replace(",0", "")


## Appelé par City.can_build.
func build_error(g: Game, id: String) -> String:
	if exists(id):
		return "Un seul par village."
	for c: Array in conditions(g, id):
		if not bool(c[1]):
			return "Il manque : %s." % (String(c[0]).left(1).to_lower() + String(c[0]).substr(1))
	return ""


func funding(g: Game, id: String) -> Dictionary:
	var c: int = cost(g, id)
	return {"cost": c, "commune": 0, "region": 0, "you": c, "down": slice(c, 0), "loan": 0, "monthly": 0}


## Appelé par City.start_build une fois la parcelle réservée : première tranche.
func create(g: Game, id: String, p: int) -> void:
	var c: int = cost(g, id)
	built[id] = {"p": p, "cost": c, "paid": 0, "wait": false, "got": 0, "last": 0}
	_pay(g, id)
	g.flags["prestige"] = true


func _pay(g: Game, id: String) -> void:
	var e: Dictionary = built[id]
	var v: int = slice(int(e["cost"]), int(e["paid"]))
	g.cash -= v
	g.acc["build"] = int(g.acc["build"]) + v
	e["paid"] = int(e["paid"]) + 1
	e["wait"] = false


func phase(g: Game, id: String) -> int:
	var e: Dictionary = g.city.civic_at(int((built[id] as Dictionary)["p"]))
	return clampi(int(3.0 * (1.0 - float(e["left"]) / float(maxi(1, int(e["days"]))))), 0, 2)


func removed(g: Game, p: int) -> void:
	for id: Variant in built.keys():
		if int((built[id] as Dictionary)["p"]) == p:
			built.erase(id)
			g.firms.refresh(g)


## Avant City.step_day : règle la tranche suivante, ou arrête le chantier.
func step_day(g: Game) -> void:
	for k: Variant in built:
		var id: String = String(k)
		var e: Dictionary = built[id]
		var c: Dictionary = g.city.civic_at(int(e["p"]))
		if c.is_empty() or int(c["left"]) <= 0 or int(e["paid"]) >= 3:
			continue
		if int(c["days"]) - int(c["left"]) < int(c["days"]) * int(e["paid"]) / 3:
			continue
		var v: int = slice(int(e["cost"]), int(e["paid"]))
		if g.cash >= v:
			_pay(g, id)
			g.push_news("%s : %s payé, %s." % [String(item(id)["name"]), PHASES[int(e["paid"]) - 1].to_lower(), Catalog.money(v)], "info")
		else:
			c["left"] = int(c["left"]) + 1       # le chantier n'avance plus
			if not bool(e["wait"]):
				e["wait"] = true
				g.push_news("%s : chantier arrêté, il manque %s pour la tranche suivante." % [String(item(id)["name"]), Catalog.money(v - g.cash)], "bad")


## Résultat d'un mois (0 = janvier), personnel et entretien payés.
static func month(g: Game, id: String, mi: int) -> int:
	var it: Dictionary = item(id)
	var k: float = 0.55 + g.station_attract() / 160.0
	var tour: float = (0.5 + 0.5 * float(Region.place(g.place)["tour"])) * (1.0 + g.group_tour * 0.5)
	return int(float(int(it["year"])) / 12.0 * float((Sectors.MONTHS[String(it["season"])] as Array)[mi]) * 0.86 * k * tour)


static func year(g: Game, id: String) -> int:
	var t: int = 0
	for m: int in 12:
		t += month(g, id, m)
	return t


func close_month(g: Game) -> void:
	var t: int = 0
	var mi: int = (g.month_index() + 11) % 12
	for k: Variant in built:
		if is_open(g, String(k)):
			var v: int = month(g, String(k), mi)
			v -= int(float(maxi(0, v)) * Firms.FIRM_TAX)
			(built[k] as Dictionary)["last"] = v
			(built[k] as Dictionary)["got"] = int((built[k] as Dictionary)["got"]) + v
			t += v
	g.cash += t
	g.acc["prestige"] = int(g.acc.get("prestige", 0)) + t


func jobs(g: Game) -> float:
	var t: float = 0.0
	for k: Variant in built:
		if is_open(g, String(k)):
			t += float(JOBS[String(k)])
	return t


## Au bilan : ce qui a été payé, puis la valeur du monument une fois ouvert.
func worth(g: Game) -> int:
	var t: int = 0
	for k: Variant in built:
		var e: Dictionary = built[k]
		var put: int = 0
		for n: int in int(e["paid"]):
			put += slice(int(e["cost"]), n)
		t += int(float(put) * (1.15 if is_open(g, String(k)) else 1.0))
	return t


## Meilleur emplacement libre : terrain à vous ou à la commune, au bord d'une rue, près du centre et bien entouré.
static func spot(g: Game) -> int:
	return g.casino.spot(g)


func to_dict() -> Dictionary:
	return {"built": built.duplicate(true)}


static func from_dict(d: Dictionary, city: City) -> Prestige:
	var o: Prestige = Prestige.new()
	var src: Dictionary = d.get("built", {}) as Dictionary
	for k: Variant in src:
		var e: Dictionary = src[k]
		if is_one(String(k)) and String(city.civic_at(int(e["p"])).get("id", "")) == String(k):
			o.built[String(k)] = {"p": int(e["p"]), "cost": int(e["cost"]), "paid": int(e["paid"]), "wait": bool(e.get("wait", false)), "got": int(e.get("got", 0)), "last": int(e.get("last", 0))}
	return o
