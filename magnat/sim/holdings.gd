class_name Holdings
extends RefCounted
## Grands domaines : placer sa trésorerie dans de vrais lieux, hors du village. Immeubles, hôtels, resorts, terres et équipements,
## achetés en entier ou par parts, avec ou sans la banque. À partir de la moitié du capital, le joueur décide : rénover, encaisser
## ou réinvestir. Les domaines appartiennent au groupe et voyagent avec lui (Markets.holdings). Clé de sauvegarde facultative.

const FAMILIES: Array[String] = ["Immeubles", "Hôtels", "Resorts", "Terres", "Équipements"]
const NOTES: Dictionary = {
	"Immeubles": "Des loyers réguliers, loin des caprices de la neige.",
	"Hôtels": "Plus rentables, plus sensibles à la saison.",
	"Resorts": "Les plus beaux rendements, et les plus belles frayeurs.",
	"Terres": "Peu de revenus, mais une valeur qui grandit en silence.",
	"Équipements": "Thermes, port, énergie : des recettes toute l'année.",
}
## yield : revenu brut par an ; grow : hausse moyenne de la valeur par an ; sigma : ampleur des surprises.
const ITEMS: Array[Dictionary] = [
	{"id": "tilleuls", "fam": "Immeubles", "name": "12, allée des Tilleuls", "where": "Grande ville", "cost": 6800000, "yield": 0.046, "grow": 0.030, "sigma": 0.05, "blurb": "Pierre de taille, parquet et moulures. Toujours loué."},
	{"id": "quais", "fam": "Immeubles", "name": "Les Quais d'Annevaux", "where": "Bord de lac", "cost": 3200000, "yield": 0.058, "grow": 0.022, "sigma": 0.06, "blurb": "Douze appartements et deux vitrines face au lac."},
	{"id": "campus", "fam": "Immeubles", "name": "Résidence Bellegarde", "where": "Ville étudiante", "cost": 1400000, "yield": 0.067, "grow": 0.014, "sigma": 0.05, "blurb": "Soixante studios, pleins chaque rentrée."},
	{"id": "atelier", "fam": "Immeubles", "name": "L'Atelier Nord", "where": "Quartier d'affaires", "cost": 9500000, "yield": 0.072, "grow": 0.010, "sigma": 0.11, "blurb": "Des bureaux tout en bois. Un gros locataire, donc un gros risque."},
	{"id": "refuge", "fam": "Hôtels", "name": "Refuge des Aravelles", "where": "2 340 m", "cost": 950000, "yield": 0.082, "grow": 0.016, "sigma": 0.10, "blurb": "Dix-huit couchettes, une soupe célèbre, et la voie lactée."},
	{"id": "mistral", "fam": "Hôtels", "name": "Villa Mistral", "where": "Bord de mer", "cost": 8200000, "yield": 0.078, "grow": 0.021, "sigma": 0.10, "blurb": "Vingt-deux chambres au-dessus des criques. Il remplit vos étés."},
	{"id": "sources", "fam": "Hôtels", "name": "Grand Hôtel des Sources", "where": "Ville d'eaux", "cost": 12500000, "yield": 0.074, "grow": 0.018, "sigma": 0.09, "blurb": "Verrière 1900 et piscine chaude sous la neige."},
	{"id": "lac", "fam": "Hôtels", "name": "Palace du Lac", "where": "Rive sud", "cost": 34000000, "yield": 0.069, "grow": 0.027, "sigma": 0.10, "blurb": "Une adresse que l'on se transmet à voix basse."},
	{"id": "golf", "fam": "Resorts", "name": "Golf des Mélèzes", "where": "Haut plateau", "cost": 7400000, "yield": 0.071, "grow": 0.017, "sigma": 0.10, "blurb": "Dix-huit trous, un club-house en vieux bois."},
	{"id": "aurore", "fam": "Resorts", "name": "Aurora Lodge", "where": "Grand Nord", "cost": 18000000, "yield": 0.088, "grow": 0.020, "sigma": 0.14, "blurb": "Des cabanes de verre pour dormir sous les aurores."},
	{"id": "lagon", "fam": "Resorts", "name": "Lagon Blanc", "where": "Îles du Sud", "cost": 27000000, "yield": 0.096, "grow": 0.015, "sigma": 0.19, "blurb": "Quarante villas sur pilotis. Superbe, et exposé aux cyclones."},
	{"id": "rocnoir", "fam": "Resorts", "name": "Domaine de Roc-Noir", "where": "Station voisine", "cost": 46000000, "yield": 0.083, "grow": 0.023, "sigma": 0.13, "blurb": "Une station entière : pistes, hôtels et remontées."},
	{"id": "alpage", "fam": "Terres", "name": "Alpage du Soleil", "where": "1 900 m", "cost": 620000, "yield": 0.036, "grow": 0.034, "sigma": 0.04, "blurb": "Quatre-vingts hectares d'herbe, un chalet, des cloches."},
	{"id": "foret", "fam": "Terres", "name": "Forêt de Combe-Noire", "where": "Versant nord", "cost": 1800000, "yield": 0.034, "grow": 0.038, "sigma": 0.03, "blurb": "Des épicéas centenaires. Le placement le plus calme."},
	{"id": "clos", "fam": "Terres", "name": "Clos Sainte-Anne", "where": "Coteaux", "cost": 4600000, "yield": 0.041, "grow": 0.041, "sigma": 0.08, "blurb": "Onze hectares de vigne. Chaque millésime est un pari."},
	{"id": "turbines", "fam": "Équipements", "name": "Turbines du Verdan", "where": "Torrent", "cost": 5200000, "yield": 0.083, "grow": 0.006, "sigma": 0.05, "blurb": "La fonte des neiges, vendue au kilowatt."},
	{"id": "bains", "fam": "Équipements", "name": "Bains de Montclar", "where": "Vallée", "cost": 11000000, "yield": 0.079, "grow": 0.014, "sigma": 0.08, "blurb": "Bassins fumants, vapeur et pierre brute."},
	{"id": "port", "fam": "Équipements", "name": "Port-Argent", "where": "Bord de mer", "cost": 15500000, "yield": 0.071, "grow": 0.020, "sigma": 0.09, "blurb": "Trois cents anneaux, et une liste d'attente de dix ans."},
]
## Imprévus : [famille, texte ({n} : nom), revenu multiplié par, pendant (mois), valeur multipliée par].
const EVENTS: Array[Array] = [
	["Immeubles", "{n} : le quartier devient à la mode, les loyers suivent.", 1.15, 6, 1.05], ["Immeubles", "{n} : un locataire part, deux mois de travaux.", 0.55, 2, 1.0],
	["Hôtels", "{n} : un tournage réserve tout l'hôtel.", 1.6, 2, 1.03], ["Hôtels", "{n} : une critique sévère, les réservations ralentissent.", 0.7, 3, 0.98],
	["Resorts", "{n} : élu lieu de l'année par les voyageurs.", 1.35, 5, 1.07], ["Resorts", "{n} : une tempête ferme une partie du domaine.", 0.35, 3, 0.95],
	["Terres", "{n} : une récolte exceptionnelle.", 1.9, 2, 1.04], ["Terres", "{n} : une année de gel, la récolte est maigre.", 0.4, 3, 0.99],
	["Équipements", "{n} : une fréquentation record.", 1.3, 4, 1.03], ["Équipements", "{n} : une révision imprévue.", 0.5, 2, 1.0],
]
const FRACTIONS: Array[float] = [0.1, 0.25, 0.5, 1.0]
const FEE: float = 0.025             ## notaire et conseils, à l'achat comme à la vente
const LEVER: float = 0.5             ## part prêtée par la banque
const LEVER_FROM: float = 0.25       ## la banque ne suit qu'à partir d'un quart du capital
const MARGIN: float = 1.1            ## taux au-dessus du taux du marché, en points
const CONTROL: float = 0.499         ## au-delà, le joueur décide
const WORKS_COST: float = 0.12       ## d'une montée en gamme, en part de la valeur
const WORKS_MONTHS: int = 4
const GRADES: Array[String] = ["D'origine", "Rénové", "Grande adresse"]
const GRADE_YIELD: float = 0.16
const GRADE_VALUE: float = 0.15
const NETWORK: float = 0.02          ## revenu en plus par domaine contrôlé, tous ensemble
const NETWORK_MAX: float = 0.12

var level: Dictionary = {}           ## domaine -> indice de prix (1 au départ)
var mine: Dictionary = {}            ## domaine -> {share, basis, debt, grade, works, mode, mult, mult_left, got}
var deal: Dictionary = {}            ## affaire du mois : {id, off}
var offer: Dictionary = {}           ## offre d'achat reçue : {id, price}
var received: int = 0                ## revenus nets versés depuis le début
var realized: int = 0
var rng: SimRng = SimRng.new(1)


func reset(seed_value: int) -> void:
	rng = SimRng.new(seed_value * 31 + 977)
	level.clear()
	mine.clear()
	deal = {}
	offer = {}
	received = 0
	realized = 0


static func item(id: String) -> Dictionary:
	for it: Dictionary in ITEMS:
		if String(it["id"]) == id:
			return it
	return {}


func share(id: String) -> float:
	return float((mine[id] as Dictionary)["share"]) if mine.has(id) else 0.0


func controls(id: String) -> bool:
	return share(id) > CONTROL


func grade(id: String) -> int:
	return int((mine[id] as Dictionary)["grade"]) if mine.has(id) else 0


## Prix du domaine entier, aujourd'hui.
func price(id: String) -> int:
	return int(float(item(id)["cost"]) * float(level.get(id, 1.0)) * (1.0 + GRADE_VALUE * float(grade(id))))


## Prix demandé à l'achat : l'affaire du mois est remisée.
func asked(id: String) -> int:
	return int(float(price(id)) * (1.0 - (float(deal["off"]) if String(deal.get("id", "")) == id else 0.0)))


## Ce que vaut votre part, dette déduite.
func value_of(id: String) -> int:
	return int(float(price(id)) * share(id) * (1.0 - haircut(id))) - int((mine[id] as Dictionary)["debt"]) if mine.has(id) else 0


## Remise obtenue à l'achat, encore visible du marché : elle s'efface en un an environ. Sans elle, acheter l'affaire du mois
## et la revendre le jour même rapporterait à coup sûr.
func haircut(id: String) -> float:
	return float((mine[id] as Dictionary).get("disc", 0.0)) if mine.has(id) else 0.0


func value() -> int:
	var s: int = 0
	for id: String in mine:
		s += value_of(id)
	return s


func debt() -> int:
	var s: int = 0
	for id: String in mine:
		s += int((mine[id] as Dictionary)["debt"])
	return s


func network() -> float:
	var n: int = 0
	for id: String in mine:
		n += 1 if controls(id) else 0
	return minf(NETWORK_MAX, NETWORK * float(maxi(0, n - 1)))


## Revenu brut mensuel d'un domaine entier, avant crédit et impôt, sans les imprévus du moment.
func month_gross(id: String) -> float:
	return float(item(id)["cost"]) * float(level.get(id, 1.0)) * float(item(id)["yield"]) / 12.0 * (1.0 + GRADE_YIELD * float(grade(id))) * (1.0 + GRADE_VALUE * float(grade(id)))


static func rate(g: Game) -> float:
	return g.rate + MARGIN


## Ce qui arrive sur le compte chaque mois : loyers, moins intérêts, moins impôt.
func month_net(g: Game, id: String, now: bool = false) -> int:
	if not mine.has(id):
		return 0
	var m: Dictionary = mine[id]
	var inc: float = month_gross(id) * float(m["share"]) * (1.0 + network())
	if now:
		inc *= float(m["mult"]) if int(m["mult_left"]) > 0 else 1.0
		inc *= 0.45 if int(m["works"]) > 0 else 1.0
	inc -= float(m["debt"]) * rate(g) / 1200.0
	return int(inc - maxf(0.0, inc) * Catalog.FLAT_TAX)


func year_income(g: Game) -> int:
	var s: int = 0
	for id: String in mine:
		s += month_net(g, id) * 12
	return s


## Devis d'un achat : {total, fee, loan, down}.
func quote(id: String, frac: float, bank: bool) -> Dictionary:
	var f: float = minf(frac, 1.0 - share(id))
	var total: int = int(float(asked(id)) * f)
	var loan: int = int(float(total) * LEVER) if bank and share(id) + f >= LEVER_FROM - 0.001 else 0
	var fee: int = int(float(total) * FEE)
	return {"share": f, "total": total, "fee": fee, "loan": loan, "down": total + fee - loan}


func buy(g: Game, id: String, frac: float, bank: bool = false) -> String:
	if item(id).is_empty():
		return "Domaine inconnu."
	if share(id) >= 0.999:
		return "Ce domaine est déjà entièrement à vous."
	var q: Dictionary = quote(id, frac, bank)
	if int(q["down"]) > g.cash:
		return "Il vous manque %s." % Catalog.money(int(q["down"]) - g.cash)
	var m: Dictionary = mine.get(id, {"share": 0.0, "basis": 0, "debt": 0, "grade": 0, "works": 0, "mode": "cash", "mult": 1.0, "mult_left": 0, "got": 0}) as Dictionary
	var off: float = float(deal["off"]) if String(deal.get("id", "")) == id else 0.0
	var had: float = float(m["share"])
	m["disc"] = (float(m.get("disc", 0.0)) * had + off * float(q["share"])) / maxf(0.001, had + float(q["share"]))
	m["share"] = minf(1.0, had + float(q["share"]))
	m["basis"] = int(m["basis"]) + int(q["total"]) + int(q["fee"])
	m["debt"] = int(m["debt"]) + int(q["loan"])
	mine[id] = m
	g.cash -= int(q["down"])
	g.acc["invest"] = int(g.acc.get("invest", 0)) + int(q["down"])
	g.flags["invested"] = true
	if String(deal.get("id", "")) == id:
		deal = {}
	g.push_news("%s : vous détenez %s du domaine." % [String(item(id)["name"]), Catalog.pct(float(m["share"]))], "good")
	g._check_objectives()
	g.changed.emit()
	return ""


## Détail d'une vente de `frac` de votre part, au prix `full` du domaine entier (0 : prix du jour).
func sale_preview(id: String, frac: float, full: int = 0) -> Dictionary:
	var m: Dictionary = mine[id]
	var gross: int = int((float(full) if full > 0 else float(price(id)) * (1.0 - haircut(id))) * float(m["share"]) * frac)
	var fee: int = int(float(gross) * FEE)
	var back: int = int(float(int(m["debt"])) * frac)
	var gain: int = gross - fee - int(float(int(m["basis"])) * frac)
	var tax: int = int(float(maxi(0, gain)) * Catalog.FLAT_TAX)
	return {"gross": gross, "fee": fee, "debt": back, "gain": gain, "tax": tax, "net": gross - fee - back - tax}


func sell(g: Game, id: String, frac: float, full: int = 0) -> String:
	if not mine.has(id):
		return "Vous ne détenez pas ce domaine."
	var s: Dictionary = sale_preview(id, frac, full)
	var m: Dictionary = mine[id]
	if frac >= 0.999:
		mine.erase(id)
	else:
		m["share"] = float(m["share"]) * (1.0 - frac)
		m["basis"] = int(float(int(m["basis"])) * (1.0 - frac))
		m["debt"] = int(m["debt"]) - int(s["debt"])
	if String(offer.get("id", "")) == id:
		offer = {}
	realized += int(s["gain"])
	g.cash += int(s["net"])
	g.acc["invest"] = int(g.acc.get("invest", 0)) - int(s["net"])
	g.push_news("%s vendu : %s nets." % [String(item(id)["name"]), Catalog.money(int(s["net"]))], "good" if int(s["gain"]) >= 0 else "info")
	g.changed.emit()
	return ""


func accept(g: Game) -> String:
	return sell(g, String(offer["id"]), 1.0, int(offer["price"])) if not offer.is_empty() else "Cette offre n'est plus valable."


func works_cost(id: String) -> int:
	return int(float(price(id)) * share(id) * WORKS_COST)


func improve(g: Game, id: String) -> String:
	if not controls(id):
		return "Il faut au moins la moitié du capital pour décider."
	var m: Dictionary = mine[id]
	if int(m["works"]) > 0:
		return "Des travaux sont déjà en cours."
	if int(m["grade"]) >= GRADES.size() - 1:
		return "Le domaine est déjà au sommet."
	var cost: int = works_cost(id)
	if cost > g.cash:
		return "Il vous manque %s." % Catalog.money(cost - g.cash)
	g.cash -= cost
	g.acc["invest"] = int(g.acc.get("invest", 0)) + cost
	m["basis"] = int(m["basis"]) + cost
	m["works"] = WORKS_MONTHS
	g.changed.emit()
	return ""


## « cash » : verser sur le compte ; « grow » : racheter des parts avec les revenus.
func set_mode(id: String, mode: String) -> void:
	if mine.has(id):
		(mine[id] as Dictionary)["mode"] = mode


func repay(g: Game, id: String) -> String:
	var d: int = int((mine[id] as Dictionary)["debt"])
	if d > g.cash:
		return "Il vous manque %s." % Catalog.money(d - g.cash)
	g.cash -= d
	(mine[id] as Dictionary)["debt"] = 0
	g.changed.emit()
	return ""


func _gauss() -> float:
	return rng.next_float() + rng.next_float() + rng.next_float() + rng.next_float() - 2.0      # écart type 0,58


## Fin de mois : prix, revenus, travaux, imprévus, affaire et offre. Renvoie ce qui est arrivé sur le compte.
func close_month(g: Game) -> int:
	for it: Dictionary in ITEMS:
		var id: String = String(it["id"])
		var lv: float = float(level.get(id, 1.0))
		# Rappel doux vers la tendance : un domaine ne s'envole ni ne s'effondre sans raison.
		var drift: float = float(it["grow"]) / 12.0 + float(it["sigma"]) * 0.5 * _gauss()
		level[id] = clampf(lv * (1.0 + drift), 0.45, 6.0)
	var cash_in: int = 0
	for id2: String in mine.keys():
		var m: Dictionary = mine[id2]
		var net: int = month_net(g, id2, true)
		m["disc"] = maxf(0.0, float(m.get("disc", 0.0)) * 0.84 - 0.002)
		m["got"] = int(m["got"]) + net
		received += net
		if String(m["mode"]) == "grow" and net > 0 and float(m["share"]) < 0.999:
			m["share"] = minf(1.0, float(m["share"]) + float(net) / float(price(id2)))
			m["basis"] = int(m["basis"]) + net
		else:
			cash_in += net
		if int(m["mult_left"]) > 0:
			m["mult_left"] = int(m["mult_left"]) - 1
		if int(m["works"]) > 0:
			m["works"] = int(m["works"]) - 1
			if int(m["works"]) == 0:
				m["grade"] = int(m["grade"]) + 1
				g.push_news("%s rouvre : %s. Valeur et revenus en hausse." % [String(item(id2)["name"]), GRADES[int(m["grade"])].to_lower()], "good")
		elif int(m["mult_left"]) == 0 and rng.next_float() < 0.05:
			_surprise(g, id2, m)
	g.cash += cash_in
	g.acc["domaines"] = int(g.acc.get("domaines", 0)) + cash_in
	offer = {}
	if not mine.is_empty() and rng.next_float() < 0.10:
		var ids: Array = mine.keys()
		var who: String = String(ids[rng.range_int(0, ids.size() - 1)])
		if int((mine[who] as Dictionary)["works"]) == 0:
			offer = {"id": who, "price": int(float(price(who)) * rng.range_float(1.08, 1.24))}
			g.push_news("On vous propose %s pour %s. L'offre tient un mois." % [Catalog.money(int(sale_preview(who, 1.0, int(offer["price"]))["gross"])), String(item(who)["name"])], "good")
	deal = {}
	if rng.next_float() < 0.55:
		var pick: Dictionary = ITEMS[rng.range_int(0, ITEMS.size() - 1)]
		deal = {"id": String(pick["id"]), "off": 0.01 * float(rng.range_int(8, 16))}
	return cash_in


func _surprise(g: Game, id: String, m: Dictionary) -> void:
	var fam: String = String(item(id)["fam"])
	var pool: Array[Array] = EVENTS.filter(func(e: Array) -> bool: return String(e[0]) == fam)
	var ev: Array = pool[rng.range_int(0, pool.size() - 1)]
	m["mult"] = float(ev[2])
	m["mult_left"] = int(ev[3])
	level[id] = float(level.get(id, 1.0)) * float(ev[4])
	g.push_news(String(ev[1]).format({"n": String(item(id)["name"])}), "good" if float(ev[2]) > 1.0 else "bad")


func to_dict() -> Dictionary:
	return {"level": level.duplicate(), "mine": mine.duplicate(true), "deal": deal.duplicate(), "offer": offer.duplicate(), "received": received, "realized": realized, "rng": rng.state}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	rng = SimRng.new(int(d.get("rng", 1)))
	for k: String in (d.get("level", {}) as Dictionary):
		level[k] = float((d["level"] as Dictionary)[k])
	for k2: String in (d.get("mine", {}) as Dictionary):
		if item(k2).is_empty():
			continue
		var s: Dictionary = (d["mine"] as Dictionary)[k2]
		mine[k2] = {"share": clampf(float(s.get("share", 0.0)), 0.0, 1.0), "basis": int(s.get("basis", 0)), "debt": int(s.get("debt", 0)), "grade": clampi(int(s.get("grade", 0)), 0, GRADES.size() - 1),
			"works": int(s.get("works", 0)), "mode": String(s.get("mode", "cash")), "disc": clampf(float(s.get("disc", 0.0)), 0.0, 0.5), "mult": float(s.get("mult", 1.0)), "mult_left": int(s.get("mult_left", 0)), "got": int(s.get("got", 0))}
	var dl: Dictionary = d.get("deal", {}) as Dictionary
	if not item(String(dl.get("id", ""))).is_empty():
		deal = {"id": String(dl["id"]), "off": float(dl.get("off", 0.1))}
	var of: Dictionary = d.get("offer", {}) as Dictionary
	if mine.has(String(of.get("id", ""))):
		offer = {"id": String(of["id"]), "price": int(of.get("price", 0))}
	received = int(d.get("received", 0))
	realized = int(d.get("realized", 0))
