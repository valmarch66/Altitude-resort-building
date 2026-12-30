class_name Firms
extends RefCounted
## Entreprises du groupe (phase 4) : filière bois, construction, énergie, terroir, transport, services.
## Chaque entreprise a son bâtiment (équipement de City), sa caisse, son prêt et son capital, que l'on ouvre ou rachète.
## Elles se servent entre elles (voir `refresh`) et portent aussi la structure fiscale et la trésorerie du groupe.

## peak : ventes mensuelles à pleine capacité (niveau 1) ; mat, energy : part des ventes ; heads : emplois ; season : activité
## par mois ; nuis : [rayon, baisse de valeur autour] ; drive : base, habitants / 300, touristes / 300, chantiers.
const ITEMS: Array[Dictionary] = [
	{"id": "scierie", "name": "Scierie", "short": "Scierie", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 420000, "days": 55, "tier": 0,
		"peak": 46500, "mat": 0.20, "energy": 0.09, "heads": 6, "fixed": 3200, "drive": [0.50, 0.22, 0.02, 0.05], "nuis": [60.0, 0.05],
		"season": [0.75, 0.75, 0.9, 1.05, 1.2, 1.2, 1.15, 1.1, 1.15, 1.1, 0.9, 0.75], "founder": "Perrin",
		"blurb": "Grumes, scie à ruban et bois qui sèche.", "effect": "Vos chantiers coûtent 5 % de moins, vos ateliers paient leur bois 15 % moins cher.",
		"client": "Les charpentiers de la vallée et les chantiers du village"},
	{"id": "menuiserie", "name": "Menuiserie", "short": "Menuiserie", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 280000, "days": 40, "tier": 0,
		"peak": 35000, "mat": 0.30, "energy": 0.05, "heads": 4, "fixed": 2200, "drive": [0.42, 0.45, 0.10, 0.05], "nuis": [36.0, 0.02],
		"season": [0.85, 0.9, 1.0, 1.05, 1.1, 1.1, 1.05, 0.9, 1.1, 1.1, 1.0, 0.85], "founder": "Blanchet",
		"blurb": "Fenêtres, escaliers et meubles d'alpage.", "effect": "Vos rénovations coûtent 12 % de moins.",
		"client": "Les propriétaires qui rénovent"},
	{"id": "btp", "name": "Bâtiment et travaux", "short": "Bâtiment", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 480000, "days": 45, "tier": 0,
		"peak": 82000, "mat": 0.40, "energy": 0.03, "heads": 8, "fixed": 5000, "drive": [0.35, 0.25, 0.05, 0.11], "nuis": [50.0, 0.04],
		"season": [0.6, 0.65, 0.85, 1.05, 1.25, 1.25, 1.2, 1.1, 1.2, 1.15, 0.95, 0.75], "founder": "Duvernay",
		"blurb": "Grues, engins et compagnons maçons.", "effect": "Vos chantiers coûtent 7 % de moins et avancent 15 % plus vite.",
		"client": "Les promoteurs et la commune"},
	{"id": "hydro", "name": "Centrale hydroélectrique", "short": "Hydro", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 760000, "days": 75, "tier": 1,
		"peak": 17500, "mat": 0.0, "energy": 0.0, "heads": 1, "fixed": 1900, "drive": [1.0, 0.0, 0.0, 0.0], "nuis": [0.0, 0.0],
		"season": [0.55, 0.5, 0.65, 1.0, 1.55, 1.7, 1.45, 1.15, 0.95, 0.95, 0.85, 0.7], "founder": "Rochat",
		"blurb": "La fonte des neiges fait tourner la turbine.", "effect": "Vos entreprises paient 60 % d'énergie en moins, vos remontées 15 % d'entretien en moins.",
		"client": "Le réseau électrique, qui achète tout"},
	{"id": "fromagerie", "name": "Fromagerie", "short": "Fromagerie", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 295000, "days": 45, "tier": 0,
		"peak": 41000, "mat": 0.34, "energy": 0.05, "heads": 4, "fixed": 2400, "drive": [0.45, 0.30, 0.45, 0.0], "nuis": [0.0, 0.0],
		"season": [1.15, 1.25, 1.1, 0.8, 0.7, 0.9, 1.1, 1.2, 0.85, 0.75, 0.85, 1.35], "founder": "Mugnier",
		"blurb": "Cuves de cuivre et meules en cave.", "effect": "Attire les visiteurs. Vos commerces achètent 6 % moins cher.",
		"client": "Les habitants, les vacanciers et les restaurants"},
	{"id": "brasserie", "name": "Brasserie de montagne", "short": "Brasserie", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 390000, "days": 45, "tier": 1,
		"peak": 46500, "mat": 0.30, "energy": 0.07, "heads": 5, "fixed": 3000, "drive": [0.36, 0.28, 0.50, 0.0], "nuis": [36.0, 0.02],
		"season": [1.1, 1.2, 1.05, 0.75, 0.75, 1.05, 1.3, 1.3, 0.85, 0.7, 0.75, 1.2], "founder": "Falcoz",
		"blurb": "Eau de source, houblon et terrasse.", "effect": "Attire les visiteurs. Vos commerces achètent 6 % moins cher.",
		"client": "Les bars, les hôtels et les vacanciers"},
	{"id": "cars", "name": "Autocars des cimes", "short": "Autocars", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 360000, "days": 35, "tier": 1,
		"peak": 42000, "mat": 0.12, "energy": 0.16, "heads": 6, "fixed": 3400, "drive": [0.35, 0.18, 0.55, 0.0], "nuis": [40.0, 0.02],
		"season": [1.35, 1.45, 1.2, 0.85, 0.6, 0.75, 1.05, 1.1, 0.7, 0.6, 0.8, 1.45], "founder": "Tissot",
		"blurb": "Garage, station de lavage et flotte de cars.", "effect": "Amène 10 % de skieurs en plus sur votre domaine.",
		"client": "Les vacanciers qui montent de la vallée"},
	{"id": "blanchisserie", "name": "Blanchisserie", "short": "Linge", "kind": "civic", "firm": true, "cat": "entreprise", "cost": 270000, "days": 30, "tier": 0,
		"peak": 34000, "mat": 0.12, "energy": 0.12, "heads": 4, "fixed": 1900, "drive": [0.36, 0.05, 0.62, 0.0], "nuis": [0.0, 0.0],
		"season": [1.3, 1.4, 1.25, 0.8, 0.55, 0.75, 1.1, 1.15, 0.7, 0.55, 0.75, 1.4], "founder": "Vittoz",
		"blurb": "Draps, serviettes et tournées du matin.", "effect": "Les frais de vos locations à la semaine baissent de 3 points.",
		"client": "Les hôtels et les meublés de tourisme"},
	{"id": "sherpa", "name": MARKET, "short": MARKET, "kind": "civic", "firm": true, "cat": "commerce", "cost": 540000, "days": 50, "tier": 0,
		"peak": 128000, "mat": 0.66, "energy": 0.035, "heads": 7, "fixed": 4200, "drive": [0.22, 0.42, 0.42, 0.0], "nuis": [0.0, 0.0], "family": false,
		"radius": 120.0, "value": 0.05, "res": 0.10, "com": 0.03, "tour": 0.03, "sizes": ["Supérette", "Supermarché", "Grand marché"],
		"season": [1.2, 1.3, 1.15, 0.9, 0.75, 0.8, 1.05, 1.1, 0.8, 0.75, 0.85, 1.3], "founder": "Bonnevie",
		"blurb": "Le supermarché du village : produits frais, pain chaud et raclette.", "effect": "Tout le quartier fait ses courses à pied : +5 % de valeur autour, des familles en plus.",
		"client": "Les habitants toute l'année, les vacanciers du samedi"},
]
## Nom de l'enseigne du supermarché, à un seul endroit. À la demande de Valentin ; marque existante : accord ou autre nom avant toute sortie.
const MARKET: String = "Sherpa"
const LEVEL_CAP: Array[float] = [0.0, 1.0, 1.9, 3.0]        ## capacité par taille
const LEVEL_COST: Array[float] = [0.0, 1.0, 1.65, 2.35]     ## personnel et frais fixes par taille
const LEVEL_NAME: Array[String] = ["", "Atelier", "Entreprise", "Manufacture"]
const GROW_COST: Array[float] = [0.0, 0.60, 0.75]           ## agrandissement, en part du coût d'origine
const GROW_DAYS: int = 45
const WAGE: int = 2750
const PRICES: Array[Array] = [["Prix doux", 0.90], ["Prix du marché", 1.0], ["Haut de gamme", 1.14]]
const FIRM_TAX: float = 0.25
const LOAN_YEARS: int = 10
const DOWN: float = 0.30
const PER: float = 5.0               ## une entreprise vaut environ cinq ans de bénéfice
const NPC_MAX: int = 3               ## entreprises familiales présentes dans le village, au plus
const PARTNER: float = 0.3           ## part cédée ou rachetée en une fois
## Conjoncture : nom, activité, durée en mois, pente mensuelle des taux.
const CYCLE: Array[Array] = [["Croissance", 1.0, 11, 0.005], ["Plein régime", 1.12, 8, 0.05], ["Ralentissement", 0.86, 7, -0.05], ["Reprise", 0.95, 6, -0.015]]
## Structures du groupe : nom, création, comptable par mois.
const STRUCTURES: Array[Array] = [["Nom propre", 0, 0], ["Société immobilière", 9000, 350], ["Holding", 28000, 1200]]
const AMORT: float = 0.025           ## part du prix d'un bien déduite chaque année dans une société
const REFI_LTV: float = 0.55         ## crédit de trésorerie : part du patrimoine immobilier, dettes comprises
const REFI_YEARS: int = 12

var list: Array[Dictionary] = []
var phase: int = 0
var phase_left: int = 11
var structure: int = 0
var deficit: int = 0                 ## déficit fiscal reportable de la société immobilière
var amort: Dictionary = {}           ## lot (texte) -> amortissements déjà déduits
var loans: Array[Dictionary] = []    ## crédits de trésorerie : {name, left, rate, monthly}
var reserve: int = 0                 ## réserve de sécurité voulue
var sweep: bool = false              ## l'excédent part au compte à terme, la réserve se reconstitue toute seule
var deposit: int = 0                 ## compte à terme du groupe
var deposit_got: int = 0             ## intérêts nets reçus (cumul)
var npc_wait: int = 7                ## mois avant la prochaine entreprise familiale


static func is_firm(id: String) -> bool:
	for it: Dictionary in ITEMS:
		if String(it["id"]) == id:
			return true
	return false


static func item(id: String) -> Dictionary:
	for it: Dictionary in ITEMS:
		if String(it["id"]) == id:
			return it
	return ITEMS[0]


func find(id: String) -> Dictionary:
	for f: Dictionary in list:
		if String(f["id"]) == id:
			return f
	return {}


func at(p: int) -> Dictionary:
	for f: Dictionary in list:
		if int(f["p"]) == p:
			return f
	return {}


static func is_open(g: Game, f: Dictionary) -> bool:
	return not f.is_empty() and int(g.city.civic_at(int(f["p"])).get("left", 0)) <= 0


## Entreprise ouverte et contrôlée par le joueur (au moins la moitié du capital).
func runs(g: Game, id: String) -> bool:
	var f: Dictionary = find(id)
	return not f.is_empty() and float(f["share"]) >= 0.5 and is_open(g, f)


func mine() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in list:
		if float(f["share"]) > 0.0:
			out.append(f)
	return out


static func label(f: Dictionary) -> String:
	return String(item(String(f["id"]))["name"])


## Taille en clair : « Atelier », « Entreprise »..., ou les mots du métier.
static func size_name(f: Dictionary) -> String:
	return size_of(String(f["id"]), int(f["level"]))


static func size_of(id: String, lv: int) -> String:
	var own: Array = item(id).get("sizes", []) as Array
	return LEVEL_NAME[lv] if own.is_empty() or lv < 1 else String(own[lv - 1])


# ---- Marché et compte d'exploitation ------------------------------------------------------------

func conj() -> float:
	return float(CYCLE[phase][1])


## Clientèle disponible, en part de la capacité d'un atelier (1 = un atelier plein).
func demand(g: Game, id: String) -> float:
	var c: City = g.city
	var k: Array = item(id)["drive"] as Array
	var d: float = float(k[0]) + float(k[1]) * float(c.pop) / 300.0 + float(k[2]) * float(c.tourists) / 300.0 + float(k[3]) * float(mini(c.sites.size(), 10))
	match id:
		"scierie":
			d += (0.14 if runs(g, "btp") else 0.0) + (0.12 if runs(g, "menuiserie") else 0.0)
		"cars":
			d += 0.15 if c.has_civic("gare") else 0.0
		"fromagerie", "brasserie":
			d += 0.02 * float(mini(c.shops, 10))
	if id == "hydro":
		return d
	if d > 1.0:
		d = 1.0 + (d - 1.0) * 0.62      # au-delà du village, il faut aller chercher ses clients plus loin
	return d * conj() * float(Region.PLACES[g.place]["firm"])


## Compte d'un mois : {demand, cap, volume, sales, mat, energy, wages, fixed, costs, ebitda}.
func month(g: Game, f: Dictionary, mi: int) -> Dictionary:
	var it: Dictionary = item(String(f["id"]))
	var id: String = String(it["id"])
	var lv: int = int(f["level"])
	var pr: int = int(f["price"])
	var want: float = demand(g, id)
	if id == "hydro":
		pr = 1
		want = LEVEL_CAP[lv]                       # le réseau achète toute la production
	elif pr == 0:
		want *= 1.28
	elif pr == 2:
		want *= clampf(0.50 + g.attract / 200.0, 0.50, 1.0)   # la clientèle haut de gamme suit le renom de la station
	var s: float = float((it["season"] as Array)[mi])
	var vol: float = minf(want * s, LEVEL_CAP[lv] * 1.12)
	if id == "hydro":
		vol = LEVEL_CAP[lv] * s
	var full: float = float(it["peak"]) * vol
	var sales: float = full * float(PRICES[pr][1])
	var mat: float = full * float(it["mat"]) * (1.06 if pr == 2 else 1.0)
	if id == "sherpa" and runs(g, "fromagerie"):
		mat *= 0.97
	if id in ["menuiserie", "btp"] and runs(g, "scierie"):
		mat *= 0.85
	var energy: float = full * float(it["energy"]) * (0.4 if runs(g, "hydro") else 1.0)
	var saved: float = energy * g.team.energy_cut(g)
	energy -= saved
	var wages: float = float(it["heads"]) * LEVEL_COST[lv] * float(WAGE) * (0.55 + 0.45 * minf(1.0, vol / LEVEL_CAP[lv]))
	var fixed: float = float(it["fixed"]) * LEVEL_COST[lv] * (0.85 if g.city.zone[int(f["p"])] == City.Z_ART else 1.0) + float(f.get("lease", 0))
	if g.empire.united(g, id):
		fixed *= 1.0 - Empire.SAVE_FIXED
		wages *= 1.0 - Empire.SAVE_WAGES
	var costs: float = mat + energy + wages + fixed
	return {"demand": want, "cap": LEVEL_CAP[lv], "volume": vol, "sales": int(sales), "mat": int(mat), "energy": int(energy), "wages": int(wages),
		"fixed": int(fixed), "costs": int(costs), "e_saved": int(saved), "ebitda": int(sales) - int(costs)}


func year_ebitda(g: Game, f: Dictionary) -> int:
	var t: int = 0
	for m: int in 12:
		t += int(month(g, f, m)["ebitda"])
	return t


## Bénéfice annuel après intérêts et impôt, aux réglages actuels.
func year_net(g: Game, f: Dictionary) -> int:
	var b: int = year_ebitda(g, f) - int(float(int(f["loan"])) * float(f["rate"]) / 100.0)
	return b - int(float(maxi(0, b - int(float(int(f["paid"])) / 15.0))) * FIRM_TAX)


static func jobs_of(f: Dictionary) -> int:
	return int(round(float(item(String(f["id"]))["heads"]) * LEVEL_COST[int(f["level"])]))


## Valeur de l'entreprise entière : bénéfices attendus et bâtiments, plus la caisse, moins la dette.
func worth(g: Game, f: Dictionary) -> int:
	var brut: float = float(int(f["paid"])) * 0.6      # murs, machines, fonds : le prix de casse
	if not is_open(g, f):
		brut = float(int(f["paid"]))
	else:
		var e: float = float(year_ebitda(g, f)) * (1.0 - FIRM_TAX)
		brut = clampf(0.35 * float(int(f["paid"])) + 0.65 * e * PER, brut, 1.7 * float(int(f["paid"])))
	return int(brut / 1000.0) * 1000 + int(f["cash"]) - int(f["loan"])


## Ce que vos parts valent dans votre patrimoine.
func value(g: Game) -> int:
	var t: int = 0
	for f: Dictionary in list:
		if float(f["share"]) > 0.0:
			t += int(float(worth(g, f)) * float(f["share"]))
	return t


## Une entreprise type, pour annoncer sa rentabilité avant de la créer.
func sample(g: Game, id: String, p: int = -1) -> Dictionary:
	var f: Dictionary = _fresh(id, maxi(p, 0), 1.0)
	f["paid"] = int(item(id)["cost"])
	return f


# ---- Création, agrandissement --------------------------------------------------------------------

static func _fresh(id: String, p: int, share: float) -> Dictionary:
	return {"id": id, "p": p, "share": share, "level": 1, "price": 1, "cash": 0, "loan": 0, "rate": 0.0, "monthly": 0, "paid": 0, "put": 0,
		"grow": 0, "lease": 0, "carry": 0, "hist": [], "last": {}, "got": 0}


## Note de la banque sur le groupe : 0 (A) à 3 (D), selon la dette et les revenus.
func grade(g: Game) -> int:
	var debt: int = g.total_debt()
	if debt <= 0:
		return 0
	var gross: float = float(maxi(1, g.net_worth() + debt))
	var ltv: float = float(debt) / gross
	var load_: float = float(g.monthly_debt()) / float(maxi(1, g.monthly_income()))
	var pts: int = (0 if ltv < 0.35 else (1 if ltv < 0.55 else (2 if ltv < 0.72 else 3))) + (0 if load_ < 0.2 else (1 if load_ < 0.32 else 2))
	return clampi(pts - (1 if g.cash > g.monthly_debt() * 6 else 0), 0, 3)


static func grade_name(n: int) -> String:
	return ["A", "B", "C", "D"][n]


func firm_rate(g: Game) -> float:
	return g.rate + 0.6 + [-0.2, 0.1, 0.6, 1.3][grade(g)]


## Financement d'une création ou d'un agrandissement. La banque regarde ce que l'entreprise gagnera, pas votre salaire.
func funding(g: Game, id: String, cost: int, credit: bool, f: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"cost": cost, "commune": 0, "region": 0, "you": cost, "down": cost, "loan": 0, "monthly": 0}
	if not credit:
		return out
	var want: int = int(float(cost) * (1.0 - DOWN) / 1000.0) * 1000
	var r: float = firm_rate(g)
	var ebitda: int = year_ebitda(g, f if not f.is_empty() else sample(g, id))
	var room: int = maxi(0, int(float(ebitda) / 12.0 / 1.15) - int(f.get("monthly", 0)))
	var monthly: int = Catalog.monthly_payment(want, r, LOAN_YEARS)
	if monthly > room:
		want = int(float(want) * float(room) / float(maxi(1, monthly)) / 1000.0) * 1000
		monthly = Catalog.monthly_payment(want, r, LOAN_YEARS) if want > 0 else 0
	out["loan"] = want
	out["monthly"] = monthly
	out["down"] = cost - want
	return out


## Appelé par City.start_build une fois le chantier posé.
func create(g: Game, id: String, p: int, plan: Dictionary) -> void:
	var f: Dictionary = _fresh(id, p, 1.0)
	f["paid"] = int(plan["cost"])
	f["put"] = int(plan["down"])
	f["loan"] = int(plan["loan"])
	f["rate"] = firm_rate(g)
	f["monthly"] = int(plan["monthly"])
	f["lease"] = int(float(g.city.parcel_price(g, p)) * 0.004) if g.city.owner[p] != City.PLAYER else 0
	list.append(f)
	g.flags["firm"] = true
	refresh(g)


func create_error(g: Game, id: String) -> String:
	var f: Dictionary = find(id)
	if not f.is_empty():
		return "Vous l'avez déjà." if float(f["share"]) > 0.0 else "%s tient déjà ce métier : rachetez son entreprise." % holder(f)
	if g.city.tier < int(item(id)["tier"]):
		return "Il faut d'abord atteindre le rang %s." % String(City.TIERS[int(item(id)["tier"])]["name"])
	return ""


static func grow_cost(f: Dictionary) -> int:
	var lv: int = int(f["level"])
	return int(float(item(String(f["id"]))["cost"]) * GROW_COST[lv] / 5000.0) * 5000 if lv < 3 else 0


func grow_error(g: Game, f: Dictionary, credit: bool) -> String:
	if float(f["share"]) < 0.5:
		return "Il faut contrôler l'entreprise."
	if not is_open(g, f):
		return "Attendez l'ouverture."
	if int(f["level"]) >= 3:
		return "Taille maximale."
	if int(f["grow"]) > 0:
		return "Travaux en cours."
	var plan: Dictionary = funding(g, String(f["id"]), grow_cost(f), credit, bigger(f))
	return "" if g.cash >= int(plan["down"]) else "Il vous manque %s." % Catalog.money(int(plan["down"]) - g.cash)


## La même entreprise, une taille au-dessus (pour estimer).
static func bigger(f: Dictionary) -> Dictionary:
	var b: Dictionary = f.duplicate(true)
	b["level"] = mini(3, int(f["level"]) + 1)
	return b


func grow(g: Game, f: Dictionary, credit: bool) -> String:
	var err: String = grow_error(g, f, credit)
	if err != "":
		return err
	var cost: int = grow_cost(f)
	var plan: Dictionary = funding(g, String(f["id"]), cost, credit, bigger(f))
	_pay(g, int(plan["down"]))
	_borrow(g, f, int(plan["loan"]))
	f["paid"] = int(f["paid"]) + cost
	f["put"] = int(f["put"]) + int(plan["down"])
	f["grow"] = GROW_DAYS
	g.push_news("%s s'agrandit : nouveaux ateliers dans %s." % [label(f), Catalog.days(GROW_DAYS)], "info")
	g.changed.emit()
	return ""


func _borrow(g: Game, f: Dictionary, loan: int) -> void:
	if loan <= 0:
		return
	var total: int = int(f["loan"]) + loan
	f["rate"] = (float(f["rate"]) * float(int(f["loan"])) + firm_rate(g) * float(loan)) / float(total)
	f["loan"] = total
	f["monthly"] = int(f["monthly"]) + Catalog.monthly_payment(loan, firm_rate(g), LOAN_YEARS)


static func _pay(g: Game, amount: int) -> void:
	g.cash -= amount
	g.acc["firms_in"] = int(g.acc.get("firms_in", 0)) + amount


func set_price(g: Game, f: Dictionary, pr: int) -> void:
	f["price"] = clampi(pr, 0, 2)
	g.changed.emit()


# ---- Capital : racheter, ouvrir, vendre -----------------------------------------------------------

## Prix d'achat de `part` du capital ; prendre le contrôle se paie 15 % plus cher.
## Qui tient le reste du capital : la famille fondatrice ou un concurrent.
static func holder(f: Dictionary) -> String:
	if int(f.get("rival", 0)) > 0:
		return String(Catalog.RIVALS[int(f["rival"]) - 1]["name"])
	return "Famille " + String(item(String(f["id"]))["founder"])


func buy_price(g: Game, f: Dictionary, part: float) -> int:
	var k: float = 1.05
	if float(f["share"]) < 0.5 and float(f["share"]) + part >= 0.5:
		k = 1.15
	if int(f.get("rival", 0)) > 0 and float(f["share"]) < 0.5:
		k += 0.20                                     # un concurrent se fait prier
	return maxi(5000, int(float(worth(g, f)) * part * k / 1000.0) * 1000)


func buy_share(g: Game, f: Dictionary, part: float) -> String:
	var had: float = float(f["share"])
	part = minf(part, 1.0 - had)
	if part <= 0.001:
		return "Tout le capital est à vous."
	var price: int = buy_price(g, f, part)
	if g.cash < price:
		return "Il vous manque %s." % Catalog.money(price - g.cash)
	_pay(g, price)
	if int(f.get("rival", 0)) > 0 and had < 0.5:
		g.rival_cash[int(f["rival"]) - 1] += price
	f["put"] = int(f["put"]) + price
	f["share"] = snappedf(had + part, 0.01)
	g.flags["firm"] = true
	g.push_news("%s : vous détenez %s du capital." % [label(f), Catalog.pct(float(f["share"]))], "good")
	refresh(g)
	g.changed.emit()
	return ""


## Net d'une cession : {price, gain, tax, net}. La holding ne paie presque pas d'impôt sur ses cessions de titres.
func sale(g: Game, f: Dictionary, part: float) -> Dictionary:
	var price: int = maxi(0, int(float(worth(g, f)) * part * 0.95 / 1000.0) * 1000)
	var basis: int = int(float(int(f["put"])) * part / maxf(0.01, float(f["share"])))
	var gain: int = price - basis
	var tax: int = int(float(maxi(0, gain)) * (0.03 if structure >= 2 else Catalog.FLAT_TAX))
	return {"price": price, "gain": gain, "tax": tax, "net": price - tax}


func sell_share(g: Game, f: Dictionary, part: float) -> String:
	var had: float = float(f["share"])
	part = minf(part, had)
	if part <= 0.0:
		return "Vous n'avez pas de parts."
	if not is_open(g, f) or int(f["grow"]) > 0:
		return "Attendez la fin des travaux."
	var s: Dictionary = sale(g, f, part)
	g.cash += int(s["net"])
	g.acc["firms_in"] = int(g.acc.get("firms_in", 0)) - int(s["net"])
	f["put"] = int(float(int(f["put"])) * (1.0 - part / had))
	f["share"] = snappedf(had - part, 0.01)
	var all: bool = float(f["share"]) <= 0.001
	if all:
		f["share"] = 0.0
		f["rival"] = 0
		f["price"] = 1
		var p: int = int(f["p"])
		if g.city.owner[p] == City.PLAYER:
			g.cash += g.city.parcel_price(g, p)       # le terrain part avec les murs
			g.city.owner[p] = City.PRIVATE
			g.city.land_paid.erase(str(p))
	g.push_news("%s : %s du capital vendu %s, net %s." % [label(f), Catalog.pct(part), Catalog.money(int(s["price"])), Catalog.money(int(s["net"]))], "good" if int(s["gain"]) >= 0 else "info")
	refresh(g)
	g.changed.emit()
	return ""


func repay(g: Game, f: Dictionary) -> String:
	var due: int = int(f["loan"])
	if due <= 0 or float(f["share"]) < 0.5:
		return "Rien à rembourser."
	if g.cash < due:
		return "Il vous manque %s." % Catalog.money(due - g.cash)
	_pay(g, due)
	f["put"] = int(f["put"]) + due
	f["loan"] = 0
	f["monthly"] = 0
	g.push_news("%s n'a plus de dette." % label(f), "good")
	g.changed.emit()
	return ""


## Le bâtiment est rasé : l'entreprise ferme (ses dettes vous reviennent, sa caisse aussi).
func removed(g: Game, p: int) -> void:
	var f: Dictionary = at(p)
	if f.is_empty():
		return
	g.cash += int(f["cash"]) - int(f["loan"])
	list.erase(f)
	refresh(g)


# ---- Synergies ------------------------------------------------------------------------------------

## Répercute les entreprises contrôlées sur la ville, le domaine et les biens (rien de tout cela n'est sauvegardé).
func refresh(g: Game) -> void:
	if g.city == null:
		return
	var c: City = g.city
	c.build_rebate = (0.05 if runs(g, "scierie") else 0.0) + (0.07 if runs(g, "btp") else 0.0)
	c.build_speed = 0.85 if runs(g, "btp") else 1.0
	c.domain.power = 0.85 if runs(g, "hydro") else 1.0
	c.domain.coach = 1.10 if runs(g, "cars") else 1.0
	var j: float = 0.0
	for f: Dictionary in list:
		if is_open(g, f):
			j += float(jobs_of(f))
	c.firm_jobs = j + float(g.casino.jobs(g)) + g.prestige.jobs(g)
	c.night_noise = g.casino.noise(g)


func works_factor(g: Game) -> float:
	return 0.88 if g.city != null and runs(g, "menuiserie") else 1.0


func linen_cut(g: Game) -> float:
	return 0.03 if g.city != null and runs(g, "blanchisserie") else 0.0


func shop_factor(g: Game) -> float:
	if g.city == null:
		return 1.0
	return 1.0 - (0.06 if runs(g, "fromagerie") else 0.0) - (0.06 if runs(g, "brasserie") else 0.0)


## Renom apporté par les métiers de bouche, quel que soit leur propriétaire.
func attract(g: Game) -> float:
	var a: float = 0.0
	for id: String in ["fromagerie", "brasserie"]:
		if is_open(g, find(id)):
			a += 1.5
	return a


# ---- Structure et impôt ---------------------------------------------------------------------------

func controlled(g: Game) -> int:
	var n: int = 0
	for f: Dictionary in list:
		if float(f["share"]) >= 0.5 and is_open(g, f):
			n += 1
	return n


func structure_error(g: Game, n: int) -> String:
	if n <= structure:
		return "C'est déjà fait."
	if n == 1 and g.my_lots().size() < 3:
		return "Utile à partir de 3 biens."
	if n == 2 and structure < 1:
		return "Créez d'abord la société immobilière."
	if n == 2 and controlled(g) < 2:
		return "Il faut contrôler au moins 2 entreprises."
	if g.cash < int(STRUCTURES[n][1]):
		return "Il vous manque %s." % Catalog.money(int(STRUCTURES[n][1]) - g.cash)
	return ""


func set_structure(g: Game, n: int) -> String:
	var err: String = structure_error(g, n)
	if err != "":
		return err
	g.cash -= int(STRUCTURES[n][1])
	structure = n
	g.flags["structure_%d" % n] = true
	g.push_news("%s créée : votre groupe change de dimension." % String(STRUCTURES[n][0]), "good")
	g.changed.emit()
	return ""


## Amortissement mensuel des biens détenus par la société (le terrain, 20 % du prix, ne s'amortit pas).
func month_amort(g: Game, book: bool) -> int:
	var t: int = 0
	for l: Lot in g.lots:
		if l.owner != 0:
			continue
		var a: int = int(float(l.buy_price + l.invested) * 0.8 * AMORT / 12.0)
		t += a
		if book:
			amort[str(l.id)] = int(amort.get(str(l.id), 0)) + a
	return t


## Impôt du mois sur les loyers et commerces. En société : taux réduit, amortissements, travaux et déficits déduits.
func property_tax(g: Game, taxable: int, works: int, book: bool = true) -> int:
	if structure < 1:
		return g.team.after_tax(g, maxi(0, int(float(taxable) * Catalog.RENT_TAX)), book)
	var base: int = taxable - month_amort(g, book) - works - deficit
	if book:
		deficit = maxi(0, -base)
	return g.team.after_tax(g, maxi(0, int(float(base) * FIRM_TAX)), book)


func dividend_tax() -> float:
	return 0.0125 if structure >= 2 else Catalog.FLAT_TAX


# ---- Crédit de trésorerie --------------------------------------------------------------------------

func loan_debt() -> int:
	var t: int = 0
	for c: Dictionary in loans:
		t += int(c["left"])
	return t


func loan_monthly() -> int:
	var t: int = 0
	for c: Dictionary in loans:
		t += int(c["monthly"])
	return t


## Montant que la banque avancerait contre le patrimoine immobilier.
func refi_room(g: Game) -> int:
	var v: int = 0
	var owed: int = loan_debt()
	for l: Lot in g.my_lots():
		v += g.value_of(l)
		owed += l.loan_left
	var by_value: int = int(float(v) * REFI_LTV) - owed
	var r: float = firm_rate(g)
	var unit: int = Catalog.monthly_payment(100000, r, REFI_YEARS)
	var by_income: int = int(float(maxi(0, g.borrow_room())) / float(maxi(1, unit)) * 100000.0)
	return maxi(0, int(float(mini(by_value, by_income)) / 10000.0) * 10000)


func refinance(g: Game, amount: int) -> String:
	if amount <= 0 or amount > refi_room(g):
		return "La banque ne va pas jusque-là."
	var r: float = firm_rate(g)
	loans.append({"name": "Crédit de trésorerie", "left": amount, "rate": r, "monthly": Catalog.monthly_payment(amount, r, REFI_YEARS)})
	g.cash += amount
	g.push_news("La Banque des Cimes vous avance %s contre vos biens, à %s." % [Catalog.money(amount), Catalog.pct(r / 100.0, 2)], "info")
	g.changed.emit()
	return ""


func repay_loan(g: Game, i: int) -> String:
	if i < 0 or i >= loans.size():
		return "Crédit inconnu."
	var due: int = int(loans[i]["left"])
	if g.cash < due:
		return "Il vous manque %s." % Catalog.money(due - g.cash)
	g.cash -= due
	loans.remove_at(i)
	g.push_news("Crédit de trésorerie soldé.", "good")
	g.changed.emit()
	return ""


## Intérêts et capital d'une ligne de prêt {left, monthly, rate} ce mois-ci.
static func _step_loan(c: Dictionary, key: String) -> Array[int]:
	var it: int = int(float(int(c[key])) * float(c["rate"]) / 1200.0)
	var due: int = mini(int(c["monthly"]), int(c[key]) + it)
	c[key] = int(c[key]) - (due - it)
	if int(c[key]) <= 0:
		c[key] = 0
		c["monthly"] = 0
	return [it, due]


# ---- Temps -----------------------------------------------------------------------------------------

func step_day(g: Game) -> void:
	for f: Dictionary in list:
		if int(f["grow"]) > 0:
			f["grow"] = int(f["grow"]) - 1
			if int(f["grow"]) == 0:
				f["level"] = mini(3, int(f["level"]) + 1)
				g.push_news("%s passe au rang de %s : capacité de production relevée." % [label(f), size_name(f).to_lower()], "good")
				refresh(g)


## Fin de mois : comptes, impôt, remboursement, dividendes ; puis réserve de trésorerie, conjoncture, familles qui s'installent.
func close_month(g: Game) -> void:
	if g.city == null:
		return
	refresh(g)
	var mi: int = (g.month_index() + 11) % 12
	var total: int = 0
	for f: Dictionary in list:
		if is_open(g, f):
			total += _close_firm(g, f, mi)
	if total != 0:
		g.acc["firms"] = int(g.acc.get("firms", 0)) + total
	var paid: int = 0
	for i: int in range(loans.size() - 1, -1, -1):
		paid += _step_loan(loans[i], "left")[1]
		if int(loans[i]["left"]) <= 0:
			loans.remove_at(i)
			g.push_news("Crédit de trésorerie entièrement remboursé.", "good")
	var fee: int = 0 if g.branch else int(STRUCTURES[structure][2])
	g.cash -= paid + fee
	g.acc["group_costs"] = int(g.acc.get("group_costs", 0)) + paid + fee
	_step_cycle(g)
	_step_npc(g)


func _close_firm(g: Game, f: Dictionary, mi: int) -> int:
	var r: Dictionary = month(g, f, mi)
	var ln: Array[int] = _step_loan(f, "loan")
	var base: int = int(r["ebitda"]) - ln[0] - int(float(int(f["paid"])) / 180.0) - int(f["carry"])
	f["carry"] = maxi(0, -base)
	var tax: int = g.team.after_tax(g, maxi(0, int(float(base) * FIRM_TAX)), true, float(f["share"]))
	g.team.book("energie", int(float(int(r["e_saved"])) * float(f["share"])))
	var net: int = int(r["ebitda"]) - ln[0] - tax
	f["cash"] = int(f["cash"]) + int(r["ebitda"]) - ln[1] - tax
	var share: float = float(f["share"])
	var got: int = 0
	var keep: int = int(float(int(r["costs"])) * 1.5)
	if int(f["cash"]) > keep:
		var div: int = int(f["cash"]) - keep
		f["cash"] = keep
		got = int(float(div) * share * (1.0 - dividend_tax()))
	elif int(f["cash"]) < 0:
		var call_: int = -int(f["cash"])
		f["cash"] = 0
		got = -int(float(call_) * share)
		if got < 0:
			f["put"] = int(f["put"]) - got
			g.push_news("%s manque de trésorerie : vous remettez %s au pot." % [label(f), Catalog.money(-got)], "bad")
	g.cash += got
	f["got"] = int(f["got"]) + got
	r["interest"] = ln[0]
	r["loan"] = ln[1]
	r["tax"] = tax
	r["net"] = net
	r["got"] = got
	f["last"] = r
	(f["hist"] as Array).append(net)
	if (f["hist"] as Array).size() > 36:
		(f["hist"] as Array).pop_front()
	return got


## Taux brut du compte à terme du groupe.
static func deposit_rate(g: Game) -> float:
	return maxf(0.4, g.rate - 1.7)


## Réserve de sécurité : au-dessus, l'excédent part au compte à terme ; en dessous, le compte la reconstitue.
## Appelé une fois tous les paiements du mois passés.
func balance_cash(g: Game) -> void:
	if deposit > 0:
		var it: int = int(float(deposit) * deposit_rate(g) / 1200.0 * (1.0 - Catalog.FLAT_TAX))
		deposit += it
		deposit_got += it
	if not sweep:
		return
	if g.cash < reserve:
		var back: int = mini(deposit, reserve - g.cash)
		deposit -= back
		g.cash += back
	elif g.cash > reserve + 5000:
		deposit += g.cash - reserve
		g.cash = reserve


## Règle la réserve et le placement automatique ; tout arrêter rend l'argent aussitôt.
func set_sweep(g: Game, on: bool, keep: int) -> void:
	sweep = on
	reserve = maxi(0, keep)
	if on:
		if g.cash > reserve + 5000:
			deposit += g.cash - reserve
			g.cash = reserve
		elif g.cash < reserve:
			var back: int = mini(deposit, reserve - g.cash)
			deposit -= back
			g.cash += back
	else:
		withdraw(g, deposit)
	g.changed.emit()


func withdraw(g: Game, amount: int) -> void:
	var a: int = clampi(amount, 0, deposit)
	deposit -= a
	g.cash += a
	g.changed.emit()


func _step_cycle(g: Game) -> void:
	g.rate = clampf(g.rate + float(CYCLE[phase][3]), 1.2, 7.5)
	phase_left -= 1
	if phase_left > 0:
		return
	phase = (phase + 1) % CYCLE.size()
	phase_left = int(CYCLE[phase][2]) + int(SimRng.hash2(g.day, phase, 977) % 5) - 2
	var tell: Array[String] = ["L'économie de la vallée repart d'un bon pas.", "L'économie tourne à plein régime : carnets pleins, crédit plus cher.",
		"Ralentissement dans la vallée : les entreprises vendent moins, les taux vont baisser.", "La reprise s'annonce, les commandes reviennent."]
	g.push_news(tell[phase], "bad" if phase == 2 else "info")


## De temps en temps, une famille ouvre un métier que personne ne tient : à vous d'entrer au capital.
func _step_npc(g: Game) -> void:
	npc_wait -= 1
	if npc_wait > 0 or g.city.tier < 1:
		return
	npc_wait = 9
	var n: int = 0
	for f: Dictionary in list:
		if float(f["share"]) <= 0.0:
			n += 1
	if n >= NPC_MAX:
		return
	var pick: Array[String] = []
	for it: Dictionary in ITEMS:
		if find(String(it["id"])).is_empty() and g.city.tier >= int(it["tier"]) and bool(it.get("family", true)):
			pick.append(String(it["id"]))
	if pick.size() <= 2:
		return      # il reste toujours des métiers libres pour le joueur
	var id: String = pick[int(SimRng.hash2(g.day, 31, 407) % pick.size())]
	var p: int = spot(g, id)
	if p < 0:
		return
	settle(g, id, p)


func settle(g: Game, id: String, p: int) -> void:
	g.city.feature[p] = City.F_CIVIC
	g.city.civic[str(p)] = {"id": id, "left": 0, "days": 1, "rot": g.city.facing(p)}
	g.city.version += 1
	var f: Dictionary = _fresh(id, p, 0.0)
	f["paid"] = int(float(int(item(id)["cost"])) * 0.8)
	f["cash"] = 15000
	f["lease"] = int(float(g.city.parcel_price(g, p)) * 0.004)
	list.append(f)
	refresh(g)
	g.push_news("La famille %s ouvre : %s. Son capital est à vendre." % [String(item(id)["founder"]), label(f).to_lower()], "info")


## Parcelle conseillée : zone d'artisanat d'abord, sinon à l'écart du centre et loin de vos biens.
func spot(g: Game, id: String) -> int:
	var c: City = g.city
	var best: int = -1
	var bs: float = -INF
	for p: int in City.parcel_count():
		if (c.owner[p] != City.COMMUNE and c.owner[p] != City.PLAYER) or not c.buildable[p] or not c.is_empty(p) or not c.road_access(p):
			continue
		var s: float = (400.0 if c.zone[p] == City.Z_ART else (0.0 if c.zone[p] == City.Z_NONE else -150.0)) + minf(170.0, City.center(p).distance_to(City.CENTER))
		if c.owner[p] == City.PLAYER:
			s -= 60.0
		if float((item(id)["nuis"] as Array)[1]) <= 0.0:
			s -= City.center(p).distance_to(City.CENTER) * 0.9     # sans nuisance : plus près des clients
		if s > bs:
			bs = s
			best = p
	return best


# ---- Sauvegarde (clé optionnelle « firms ») --------------------------------------------------------

func to_dict() -> Dictionary:
	return {"list": list.duplicate(true), "phase": phase, "phase_left": phase_left, "structure": structure, "deficit": deficit, "amort": amort.duplicate(),
		"loans": loans.duplicate(true), "reserve": reserve, "sweep": sweep, "deposit": deposit, "deposit_got": deposit_got, "npc_wait": npc_wait}


static func from_dict(d: Dictionary, city: City) -> Firms:
	var o: Firms = Firms.new()
	if city == null:
		return o
	o.phase = posmod(int(d.get("phase", 0)), CYCLE.size())
	o.phase_left = int(d.get("phase_left", 11))
	o.structure = clampi(int(d.get("structure", 0)), 0, 2)
	o.deficit = int(d.get("deficit", 0))
	for k: Variant in (d.get("amort", {}) as Dictionary):
		o.amort[String(k)] = int((d["amort"] as Dictionary)[k])
	for v: Variant in (d.get("loans", []) as Array):
		var c: Dictionary = v as Dictionary
		o.loans.append({"name": String(c.get("name", "Crédit")), "left": int(c.get("left", 0)), "rate": float(c.get("rate", 4.0)), "monthly": int(c.get("monthly", 0))})
	o.reserve = int(d.get("reserve", 0))
	o.sweep = bool(d.get("sweep", false))
	o.deposit = int(d.get("deposit", 0))
	o.deposit_got = int(d.get("deposit_got", 0))
	o.npc_wait = int(d.get("npc_wait", 7))
	for v2: Variant in (d.get("list", []) as Array):
		var s: Dictionary = v2 as Dictionary
		var p: int = int(s.get("p", -1))
		if not is_firm(String(s.get("id", ""))) or not city.civic.has(str(p)):
			continue
		var f: Dictionary = _fresh(String(s["id"]), p, clampf(float(s.get("share", 0.0)), 0.0, 1.0))
		for k2: String in ["level", "price", "cash", "loan", "monthly", "paid", "put", "grow", "lease", "carry", "got", "rival"]:
			f[k2] = int(s.get(k2, f.get(k2, 0)))
		f["level"] = clampi(int(f["level"]), 1, 3)
		f["price"] = clampi(int(f["price"]), 0, 2)
		f["rate"] = float(s.get("rate", 0.0))
		var h: Array = []
		for x: Variant in (s.get("hist", []) as Array):
			h.append(int(x))
		f["hist"] = h
		f["last"] = (s.get("last", {}) as Dictionary).duplicate()
		o.list.append(f)
	return o
