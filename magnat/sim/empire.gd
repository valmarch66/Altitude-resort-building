class_name Empire
extends RefCounted
## L'empire (étape 11) : alliances avec les concurrents, fusion amicale d'un groupe, réunion de vos entreprises, et ventes de
## terrains à la bougie par la commune. Clé de sauvegarde facultative « empire ».

# ---- Alliances
const PACT_DAYS: int = 360
const PACTS: Array[Dictionary] = [
	{"id": "paix", "name": "Pacte de non-agression", "mood": 50, "cost": 25000, "text": "Il n'enchérit plus contre vous et ne prend plus les terrains voisins des vôtres."},
	{"id": "achats", "name": "Achats groupés", "mood": 62, "cost": 60000, "text": "Vos chantiers coûtent 4 % de moins, les siens aussi."},
	{"id": "reseau", "name": "Clientèle partagée", "mood": 74, "cost": 90000, "text": "Vous vous envoyez vos clients : 5 % de touristes en plus."},
]
const REBATE: float = 0.04
const TOUR: float = 0.05
const MAX_REBATE: float = 0.08
const MAX_TOUR: float = 0.10

# ---- Fusion amicale : une part comptant, le reste en parts que l'ancien patron garde
const MERGE_MOOD: int = 70
const MERGE_PRICE: float = 1.12
const MERGE_CASH: float = 0.40
const MINOR_YIELD: float = 0.065       ## dividende annuel dû à l'associé, sur la valeur de ses parts

# ---- Réunion d'entreprises
const GROUPS: Array[Dictionary] = [
	{"id": "bois", "name": "Compagnie du Bois", "firms": ["scierie", "menuiserie"], "cost": 60000, "text": "Un seul bureau, un seul stock : frais fixes et salaires en baisse."},
	{"id": "terroir", "name": "Maison des Terroirs", "firms": ["fromagerie", "brasserie"], "cost": 60000, "text": "Même marque, mêmes tournées de livraison."},
	{"id": "accueil", "name": "Services des Cimes", "firms": ["cars", "blanchisserie"], "cost": 55000, "text": "Un seul standard pour les hôtels et les agences."},
	{"id": "distrib", "name": "Halles des Cimes", "firms": ["sherpa", "fromagerie"], "cost": 70000, "text": "Vos produits en rayon, sans intermédiaire."},
	{"id": "energie", "name": "Travaux et Énergie", "firms": ["btp", "hydro"], "cost": 80000, "text": "Les équipes passent d'un chantier à l'autre."},
]
const SAVE_FIXED: float = 0.28
const SAVE_WAGES: float = 0.08

# ---- Vente de terrains
const SALE_EVERY: int = 120
const SALE_OPEN: int = 30              ## jours entre l'affiche et la vente
const STEP: float = 0.04

var pacts: Array[Dictionary] = []      ## {who, kind, until}
var minors: Array[Dictionary] = []     ## associés après une fusion : {who, part (valeur), name}
var groups: Array[String] = []
var sale: Dictionary = {}              ## {ps, day, start, price, lead (-1 personne, 0 vous, i+1), caps, log, live}
var next_sale: int = 75
var history: Array[String] = []


# ---- Alliances ---------------------------------------------------------------------------------------------

static func pact_def(id: String) -> Dictionary:
	for p: Dictionary in PACTS:
		if String(p["id"]) == id:
			return p
	return PACTS[0]


func pact(i: int, kind: String) -> Dictionary:
	for p: Dictionary in pacts:
		if int(p["who"]) == i and String(p["kind"]) == kind:
			return p
	return {}


func at_peace(i: int) -> bool:
	return not pact(i, "paix").is_empty()


static func pact_cost(g: Game, kind: String) -> int:
	return int(float(int(pact_def(kind)["cost"])) * (1.0 + 0.35 * float(g.city.tier)) / 5000.0) * 5000


func pact_error(g: Game, i: int, kind: String) -> String:
	if not g.rivals.active(g, i):
		return "Ce groupe n'existe plus."
	if not pact(i, kind).is_empty():
		return "Déjà signé."
	var d: Dictionary = pact_def(kind)
	if g.rivals.mood[i] < int(d["mood"]):
		return "Relations à %d, il en faut %d. Signez une copromotion ou invitez-le." % [g.rivals.mood[i], int(d["mood"])]
	if kind != "paix" and not at_peace(i):
		return "D'abord le pacte de non-agression."
	var c: int = pact_cost(g, kind)
	return "" if g.cash >= c else "Il vous manque %s." % Catalog.money(c - g.cash)


func sign_pact(g: Game, i: int, kind: String) -> String:
	var err: String = pact_error(g, i, kind)
	if err != "":
		return err
	var c: int = pact_cost(g, kind)
	g.cash -= c
	g.acc["partners"] = int(g.acc.get("partners", 0)) - c
	pacts.append({"who": i, "kind": kind, "until": g.day + PACT_DAYS})
	g.rivals.shift(i, 5)
	g.flags["pact"] = true
	refresh(g)
	g.push_news("%s signe avec vous : %s, pour un an." % [String(Rivals.who(i)["name"]), String(pact_def(kind)["name"]).to_lower()], "good")
	g.changed.emit()
	return ""


## Rompre vexe le partenaire, et les autres s'en souviennent.
func break_pacts(g: Game, i: int) -> void:
	var had: bool = false
	for p: Dictionary in pacts.duplicate():
		if int(p["who"]) == i:
			pacts.erase(p)
			had = true
	if not had:
		return
	g.rivals.shift(i, -30)
	for k: int in Rivals.total(g):
		if k != i:
			g.rivals.shift(k, -4)
	refresh(g)
	g.push_news("Vous rompez avec %s. Le geste passe mal dans toute la vallée." % String(Rivals.who(i)["name"]), "bad")
	g.changed.emit()


const INVITE_COST: int = 12000
const INVITE_WAIT: int = 30
var invited: Dictionary = {}           ## concurrent (texte) -> jour de la dernière invitation


func invite_error(g: Game, i: int) -> String:
	var left: int = INVITE_WAIT - (g.day - int(invited.get(str(i), -999)))
	if left > 0:
		return "Prochaine invitation dans %s." % Catalog.days(left)
	return "" if g.cash >= INVITE_COST else "Il vous manque %s." % Catalog.money(INVITE_COST - g.cash)


## Une soirée au chalet : les relations se réchauffent.
func invite(g: Game, i: int) -> String:
	var err: String = invite_error(g, i)
	if err != "":
		return err
	g.cash -= INVITE_COST
	g.acc["partners"] = int(g.acc.get("partners", 0)) - INVITE_COST
	invited[str(i)] = g.day
	g.rivals.shift(i, 7)
	g.push_news("Dîner avec %s : les relations se réchauffent (%d)." % [String(Rivals.who(i)["lead"]), g.rivals.mood[i]], "good")
	g.changed.emit()
	return ""


func count(kind: String) -> int:
	var n: int = 0
	for p: Dictionary in pacts:
		if String(p["kind"]) == kind:
			n += 1
	return n


func rebate() -> float:
	return minf(MAX_REBATE, REBATE * float(count("achats")))


func tour() -> float:
	return minf(MAX_TOUR, TOUR * float(count("reseau")))


func refresh(g: Game) -> void:
	if g.city != null:
		g.city.pact_rebate = rebate()
		_reserve(g)


## La commune ne vend plus à l'amiable les parcelles mises aux enchères.
func _reserve(g: Game) -> void:
	g.city.reserved.clear()
	for p: Variant in (sale.get("ps", []) as Array):
		g.city.reserved.append(int(p))


# ---- Fusion amicale -------------------------------------------------------------------------------------------

## {value, price, cash, part, year} : ce que coûte la fusion, comptant et en parts.
func merge_terms(g: Game, i: int) -> Dictionary:
	var v: int = g.rivals.assets(g, i)
	var full: int = int(maxf(float(v) * 0.3, float(v) * MERGE_PRICE - float(g.markets.position_value(Markets.rival_id(i)))) / 1000.0) * 1000
	var c: int = int(float(full) * MERGE_CASH / 1000.0) * 1000
	return {"value": v, "price": full, "cash": c, "part": full - c, "year": int(float(full - c) * MINOR_YIELD)}


func merge_error(g: Game, i: int) -> String:
	if not g.rivals.active(g, i):
		return "Ce groupe est déjà à vous."
	if g.rivals.assets(g, i) < 50000:
		return "Ce groupe ne possède encore presque rien ici."
	if not at_peace(i):
		return "Il faut d'abord un pacte de non-agression."
	if g.rivals.mood[i] < MERGE_MOOD:
		return "Relations à %d, il en faut %d pour parler de fusion." % [g.rivals.mood[i], MERGE_MOOD]
	if g.net_worth() < int(float(g.rivals.assets(g, i)) * 1.2):
		return "Votre patrimoine doit dépasser le sien de 20 %."
	var t: Dictionary = merge_terms(g, i)
	return "" if g.cash >= int(t["cash"]) else "Il vous manque %s." % Catalog.money(int(t["cash"]) - g.cash)


func merge(g: Game, i: int) -> String:
	var err: String = merge_error(g, i)
	if err != "":
		return err
	var t: Dictionary = merge_terms(g, i)
	var who: Dictionary = Rivals.who(i)
	g.cash -= int(t["cash"])
	g.acc["purchases"] = int(g.acc["purchases"]) + int(t["cash"])
	g.rivals.absorb(g, i, int(t["price"]))
	minors.append({"who": i, "part": int(t["part"]), "name": String(who["lead"])})
	for p: Dictionary in pacts.duplicate():
		if int(p["who"]) == i:
			pacts.erase(p)
	refresh(g)
	g.flags["merger"] = true
	g.push_news("Fusion signée : %s rejoint votre groupe. %s reste associé et touchera %s par an." % [String(who["name"]), String(who["lead"]), Catalog.money(int(t["year"]))], "goal")
	g.changed.emit()
	return ""


## Racheter les parts d'un associé : plus de dividende à lui verser.
func buy_out(g: Game, k: int) -> String:
	if k < 0 or k >= minors.size():
		return "Cet associé est déjà parti."
	var v: int = int(minors[k]["part"])
	if g.cash < v:
		return "Il vous manque %s." % Catalog.money(v - g.cash)
	g.cash -= v
	g.acc["purchases"] = int(g.acc["purchases"]) + v
	var n: String = String(minors[k]["name"])
	minors.remove_at(k)
	g.push_news("%s vous cède ses dernières parts pour %s." % [n, Catalog.money(v)], "good")
	g.changed.emit()
	return ""


func minor_debt() -> int:
	var t: int = 0
	for m: Dictionary in minors:
		t += int(m["part"])
	return t


# ---- Réunir deux de vos entreprises ------------------------------------------------------------------------------

static func group(id: String) -> Dictionary:
	for d: Dictionary in GROUPS:
		if String(d["id"]) == id:
			return d
	return {}


func group_error(g: Game, id: String) -> String:
	if groups.has(id):
		return "Déjà réunies."
	var d: Dictionary = group(id)
	for f: Variant in (d["firms"] as Array):
		for o: String in groups:
			if (group(o)["firms"] as Array).has(f):
				return "%s fait déjà partie de %s." % [String(Firms.item(String(f))["name"]), String(group(o)["name"])]
		if not g.firms.runs(g, String(f)):
			return "Il vous faut contrôler : %s." % String(Firms.item(String(f))["name"]).to_lower()
	return "" if g.cash >= int(d["cost"]) else "Il vous manque %s." % Catalog.money(int(d["cost"]) - g.cash)


func unite(g: Game, id: String) -> String:
	var err: String = group_error(g, id)
	if err != "":
		return err
	var d: Dictionary = group(id)
	g.cash -= int(d["cost"])
	g.acc["build"] = int(g.acc["build"]) + int(d["cost"])
	groups.append(id)
	g.flags["united"] = true
	g.push_news("%s est née : vos deux entreprises travaillent ensemble." % String(d["name"]), "goal")
	g.changed.emit()
	return ""


## L'entreprise profite-t-elle d'une réunion ? (les deux doivent rester à vous et ouvertes)
func united(g: Game, firm: String) -> bool:
	for id: String in groups:
		var fs: Array = group(id)["firms"] as Array
		if fs.has(firm) and g.firms.runs(g, String(fs[0])) and g.firms.runs(g, String(fs[1])):
			return true
	return false


## Économie annuelle attendue d'une réunion.
func group_gain(g: Game, id: String) -> int:
	var t: float = 0.0
	for f: Variant in (group(id)["firms"] as Array):
		var e: Dictionary = g.firms.find(String(f))
		if e.is_empty():
			e = g.firms.sample(g, String(f))
		for m: int in 12:
			var r: Dictionary = g.firms.month(g, e, m)
			t += float(int(r["fixed"])) * SAVE_FIXED + float(int(r["wages"])) * SAVE_WAGES
	return int(t)


# ---- Vente de terrains par la commune --------------------------------------------------------------------------------

func on_sale(p: int) -> bool:
	return not sale.is_empty() and (sale["ps"] as Array).has(p)


static func lots_value(g: Game, ps: Array) -> int:
	var t: int = 0
	for p: Variant in ps:
		t += g.city.parcel_price(g, int(p))
	return t


## Choisit deux ou trois parcelles voisines, encore à la commune, les mieux placées.
static func pick(g: Game) -> Array[int]:
	var c: City = g.city
	var best: Array[int] = []
	var bv: float = 0.0
	for p: int in City.parcel_count():
		if not _free(c, p):
			continue
		var set_: Array[int] = [p]
		for q: int in c._neighbors(p):
			if _free(c, q) and set_.size() < 3:
				set_.append(q)
		if set_.size() < 2:
			continue
		var v: float = float(lots_value(g, set_)) / float(set_.size()) * g.rng.range_float(0.8, 1.15)
		if v > bv:
			bv = v
			best = set_
	return best


static func _free(c: City, p: int) -> bool:
	return c.owner[p] == City.COMMUNE and c.buildable[p] and c.is_empty(p) and c.road_access(p)


func announce(g: Game) -> bool:
	var ps: Array[int] = pick(g)
	if ps.is_empty():
		return false
	var v: int = lots_value(g, ps)
	var start: int = int(float(v) * 0.62 / 1000.0) * 1000
	var caps: Dictionary = {}
	var room: bool = g.rivals.lands.size() + ps.size() <= 2 + g.rivals.level * 2   # les concurrents laissent de la place
	for i: int in Rivals.total(g):
		if not room or not g.rivals.active(g, i) or g.rivals.trouble[i] > 0 or at_peace(i):
			continue
		var taste: String = String(Rivals.who(i)["taste"])
		var k: float = g.rng.range_float(0.66, 0.92) + (0.10 if taste == "land" else 0.0) + [-0.05, 0.0, 0.06][g.rivals.level] + (0.05 if g.rivals.mood[i] < 30 else 0.0)
		var cap: int = mini(int(float(v) * k), int(float(g.rival_cash[i]) * 0.6))
		if cap > start and caps.size() < 3:
			caps[str(i)] = cap
	sale = {"ps": ps, "day": g.day + SALE_OPEN, "start": start, "price": start, "lead": -1, "caps": caps, "log": [], "live": false}
	_reserve(g)
	g.push_news("La commune met en vente %d parcelles voisines (%s), dans %s." % [ps.size(), String(Quarters.NAMES[Quarters.at(ps[0])]), Catalog.days(SALE_OPEN)], "deal")
	return true


func sale_ready(g: Game) -> bool:
	return not sale.is_empty() and (bool(sale["live"]) or g.day >= int(sale["day"]) - SALE_OPEN)


func next_price() -> int:
	return int(sale["price"]) if int(sale["lead"]) < 0 else int(ceil(float(int(sale["price"])) * (1.0 + STEP) / 1000.0)) * 1000


func bid_error(g: Game) -> String:
	if sale.is_empty():
		return "Aucune vente en cours."
	if int(sale["lead"]) == 0:
		return "Vous menez déjà."
	return "" if g.cash >= next_price() else "Il vous manque %s." % Catalog.money(next_price() - g.cash)


## Votre enchère ; un concurrent répond s'il peut encore. Renvoie "" ou l'erreur.
func bid(g: Game) -> String:
	var err: String = bid_error(g)
	if err != "":
		return err
	sale["live"] = true
	sale["price"] = next_price()
	sale["lead"] = 0
	_log("Vous : %s" % Catalog.money(int(sale["price"])))
	_reply(g)
	g.changed.emit()
	return ""


func _reply(g: Game) -> void:
	var up: int = next_price()
	var best: int = -1
	var caps: Dictionary = sale["caps"]
	for k: Variant in caps:
		if int(caps[k]) >= up and g.rivals.active(g, int(String(k))) and (best < 0 or int(caps[k]) > int(caps[str(best)])):
			best = int(String(k))
	if best < 0:
		return
	sale["price"] = up
	sale["lead"] = best + 1
	_log("%s : %s" % [String(Rivals.who(best)["name"]), Catalog.money(up)])


func _log(t: String) -> void:
	(sale["log"] as Array).append(t)


func leader_name() -> String:
	var l: int = int(sale.get("lead", -1))
	return "personne" if l < 0 else ("vous" if l == 0 else String(Rivals.who(l - 1)["name"]))


## Fin de la vente : adjugé à qui mène. Appelé quand vous arrêtez, ou au jour dit sans vous.
func close_sale(g: Game) -> void:
	if sale.is_empty():
		return
	if int(sale["lead"]) < 0:
		_reply(g)
	var l: int = int(sale["lead"])
	var ps: Array = sale["ps"]
	var price: int = int(sale["price"])
	var where: String = String(Quarters.NAMES[Quarters.at(int(ps[0]))])
	if l == 0:
		var v: float = float(maxi(1, lots_value(g, ps)))
		g.cash -= price
		g.acc["purchases"] = int(g.acc["purchases"]) + price
		for p: Variant in ps:
			g.city.land_paid[str(int(p))] = int(float(price) * float(g.city.parcel_price(g, int(p))) / v)
			g.city.owner[int(p)] = City.PLAYER
		g.flags["land_sale"] = true
		g.flags["city_parcel"] = true
		g.push_news("Adjugé ! %d parcelles à vous (%s) pour %s." % [ps.size(), where, Catalog.money(price)], "goal")
	elif l > 0:
		g.rival_cash[l - 1] -= price
		for p2: Variant in ps:
			g.city.owner[int(p2)] = l
			g.rivals.lands.append({"p": int(p2), "who": l, "left": g.rng.range_int(3, 8)})
		g.push_news("%s emporte les terrains de la commune (%s) pour %s." % [String(Rivals.who(l - 1)["name"]), where, Catalog.money(price)], "rival")
	else:
		g.push_news("Vente de terrains : aucun acheteur, la commune les garde.", "info")
	history.append("%s · %s · %s" % [where, "vous" if l == 0 else ("sans acheteur" if l < 0 else String(Rivals.who(l - 1)["name"])), Catalog.money(price)])
	while history.size() > 6:
		history.remove_at(0)
	sale = {}
	_reserve(g)
	next_sale = g.day + SALE_EVERY
	g.city.version += 1
	g.changed.emit()


# ---- Le temps qui passe -------------------------------------------------------------------------------------------------

func step_day(g: Game) -> void:
	for p: Dictionary in pacts.duplicate():
		if g.day >= int(p["until"]) or not g.rivals.active(g, int(p["who"])):
			pacts.erase(p)
			refresh(g)
			if g.rivals.active(g, int(p["who"])):
				g.push_news("Le pacte avec %s arrive à son terme : %s." % [String(Rivals.who(int(p["who"]))["name"]), String(pact_def(String(p["kind"]))["name"]).to_lower()], "info")
	if sale.is_empty():
		if g.day >= next_sale and g.city.tier >= 1:
			if not announce(g):
				next_sale = g.day + 30
		return
	for q: Variant in (sale["ps"] as Array):
		if g.city.owner[int(q)] != City.COMMUNE or not g.city.is_empty(int(q)):
			sale = {}                      # une parcelle a été prise entre-temps
			next_sale = g.day + 30
			_reserve(g)
			return
	if g.day >= int(sale["day"]):
		close_sale(g)


func close_month(g: Game) -> void:
	var t: int = 0
	for m: Dictionary in minors:
		t += int(float(int(m["part"])) * MINOR_YIELD / 12.0)
	if t > 0:
		g.cash -= t
		g.acc["partners"] = int(g.acc.get("partners", 0)) - t


func to_dict() -> Dictionary:
	return {"pacts": pacts.duplicate(true), "minors": minors.duplicate(true), "groups": groups.duplicate(), "sale": sale.duplicate(true),
		"next_sale": next_sale, "history": history.duplicate(), "invited": invited.duplicate()}


static func from_dict(d: Dictionary, day: int) -> Empire:
	var o: Empire = Empire.new()
	for p: Variant in (d.get("pacts", []) as Array):
		var e: Dictionary = p
		o.pacts.append({"who": int(e["who"]), "kind": String(e["kind"]), "until": int(e["until"])})
	for m: Variant in (d.get("minors", []) as Array):
		var e2: Dictionary = m
		o.minors.append({"who": int(e2["who"]), "part": int(e2["part"]), "name": String(e2["name"])})
	for s: Variant in (d.get("groups", []) as Array):
		if not group(String(s)).is_empty():
			o.groups.append(String(s))
	var sl: Dictionary = d.get("sale", {}) as Dictionary
	if not sl.is_empty():
		var ps: Array[int] = []
		for q: Variant in (sl["ps"] as Array):
			ps.append(int(q))
		var caps: Dictionary = {}
		for k: Variant in (sl["caps"] as Dictionary):
			caps[String(k)] = int((sl["caps"] as Dictionary)[k])
		o.sale = {"ps": ps, "day": int(sl["day"]), "start": int(sl["start"]), "price": int(sl["price"]), "lead": int(sl["lead"]), "caps": caps, "log": (sl["log"] as Array).duplicate(), "live": bool(sl["live"])}
	o.next_sale = int(d.get("next_sale", day + 45))
	for h: Variant in (d.get("history", []) as Array):
		o.history.append(String(h))
	var inv: Dictionary = d.get("invited", {}) as Dictionary
	for k2: Variant in inv:
		o.invited[String(k2)] = int(inv[k2])
	return o
