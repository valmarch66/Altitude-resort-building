class_name Casino
extends RefCounted
## Le casino du village : un établissement à autoriser, bâtir, agrandir et exploiter. Le joueur en est le propriétaire,
## il n'y joue jamais (aucun jeu de mise dans l'application, pour la classification d'âge des magasins).
## Le bâtiment est un équipement de la carte (`City.civic`, id « casino »), comme les entreprises ; un seul par village.
## Clé de sauvegarde facultative « casino ».

const ID: String = "casino"
const ITEM: Dictionary = {"id": "casino", "name": "Casino", "short": "Casino", "kind": "civic", "casino": true, "cat": "loisirs", "cost": 3200000, "days": 120,
	"unique": true, "upkeep": 0, "radius": 0.0, "value": 0.0, "res": 0.0, "com": 0.06, "tour": 0.12, "attract": 4.0, "w": 22.0, "d": 20.0,
	"blurb": "Dôme, verrière et marquise Belle Époque.", "effect": "La station gagne en renom : attractivité et visiteurs en hausse."}

# Autorisation de la mairie
const NEED_TIER: int = 2             ## Commune
const NEED_LEVEL: int = 4            ## niveau de la station de ski
const NEED_MAIRIE: int = 55
const FILE_COST: int = 18000
const FILE_DAYS: int = 20
const GIFT_COST: int = 30000         ## mécénat : la fête du village
const GIFT_GAIN: float = 8.0
const GIFT_WAIT: int = 30

## Agrandissements, dans l'ordre. crowd : clientèle ; cap : visiteurs par jour ; table : dépense au restaurant et au spectacle par
## visiteur ; heads : emplois ; energy, fixed : par mois ; charm : attractivité.
const EXTS: Array[Dictionary] = [
	{"id": "salle", "name": "Grande salle", "cost": 900000, "days": 60, "crowd": 0.18, "cap": 80.0, "table": 2.0, "heads": 4, "energy": 1500, "fixed": 2500, "charm": 1.0,
		"blurb": "Verrière agrandie et salons : plus de monde les soirs d'affluence."},
	{"id": "spectacle", "name": "Restaurant et spectacle", "cost": 1600000, "days": 75, "crowd": 0.20, "cap": 25.0, "table": 19.0, "heads": 11, "energy": 2600, "fixed": 6000, "charm": 2.5,
		"blurb": "Une scène, un chef : les visiteurs dînent et restent plus tard."},
	{"id": "hotel", "name": "Hôtel de prestige", "cost": 4600000, "days": 110, "crowd": 0.10, "cap": 20.0, "table": 4.0, "heads": 15, "energy": 5200, "fixed": 12000, "charm": 2.5,
		"blurb": "Trente chambres avec vue, pour une clientèle qui reste."},
]
const ROOMS: int = 30
const ROOM_RATE: float = 250.0

## Politique de la maison. locals, tour, prem : clientèle attirée ; spend : dépense par visiteur ; staff : personnel ; noise : baisse de
## valeur des biens à moins de NOISE_M mètres ; mairie : relation par mois.
const POLICIES: Array[Dictionary] = [
	{"id": "village", "name": "Village", "title": "Maison du village", "locals": 1.6, "tour": 0.95, "prem": 0.6, "spend": 0.88, "staff": 0.92, "noise": 0.0, "mairie": 0.6,
		"text": "Tarifs doux, fermeture à minuit. Le quartier dort tranquille et la mairie apprécie."},
	{"id": "soirees", "name": "Soirées", "title": "Grandes soirées", "locals": 1.0, "tour": 1.30, "prem": 1.0, "spend": 1.0, "staff": 1.12, "noise": 0.06, "mairie": -0.8,
		"text": "Concerts et fêtes tard dans la nuit. Plus de monde, mais les voisins se plaignent."},
	{"id": "prestige", "name": "Prestige", "title": "Cercle de prestige", "locals": 0.35, "tour": 0.65, "prem": 1.8, "spend": 1.17, "staff": 1.28, "noise": 0.015, "mairie": 0.0,
		"text": "Tenue de soirée et service en gants blancs. Demande une station renommée (attractivité 70)."},
]
const NOISE_M: float = 62.0
const MAIRIE_MIN: float = 35.0       ## en dessous, le maire interdit les grandes soirées
const BASE_CAP: float = 95.0         ## visiteurs par jour, salle d'origine
const BASE_HEADS: int = 13
const WAGE: int = 3300
const SPEND: float = 58.0            ## recette des salles par visiteur
const BAR: float = 9.0
const FOOD_COST: float = 0.36
const BASE_ENERGY: int = 4200
const BASE_FIXED: int = 12500
## Prélèvement public sur la recette des salles, par tranche mensuelle : très lourd, comme dans la réalité.
const LEVY: Array[Array] = [[40000, 0.20], [100000, 0.42], [200000, 0.58], [1 << 40, 0.70]]
const LOAN_PART: float = 0.60
const LOAN_YEARS: int = 12
const PER: float = 6.0

var p: int = -1                      ## parcelle du casino, -1 sans casino
var file: int = -1                   ## jours restants du dossier ; -1 : pas déposé ; 0 : autorisé
var gift: int = -999                 ## jour du dernier mécénat
var policy: String = "village"
var ext: Dictionary = {}             ## agrandissement -> jours de travaux restants (0 : ouvert)
var paid: int = 0
var put: int = 0
var loan: int = 0
var rate: float = 0.0
var monthly: int = 0
var carry: int = 0                   ## déficit reportable
var got: int = 0                     ## résultat net versé au joueur depuis l'ouverture
var last: Dictionary = {}
var hist: Array[int] = []


static func policy_of(id: String) -> Dictionary:
	for q: Dictionary in POLICIES:
		if String(q["id"]) == id:
			return q
	return POLICIES[0]


static func ext_of(id: String) -> Dictionary:
	for e: Dictionary in EXTS:
		if String(e["id"]) == id:
			return e
	return {}


func exists() -> bool:
	return p >= 0


func is_open(g: Game) -> bool:
	return p >= 0 and g.city != null and int(g.city.civic_at(p).get("left", 1)) <= 0


func has(id: String) -> bool:
	return ext.has(id) and int(ext[id]) <= 0


func loan_left() -> int:
	return loan


# ---- Autorisation -------------------------------------------------------------------------------------

## Conditions de la mairie : [[texte, remplie]].
func conditions(g: Game) -> Array[Array]:
	return [["Village au rang %s (vous : %s)" % [String(City.TIERS[NEED_TIER]["name"]), g.city.tier_name()], g.city.tier >= NEED_TIER],
		["Station de ski au niveau %d (vous : %d)" % [NEED_LEVEL, g.city.domain.level], g.city.domain.level >= NEED_LEVEL],
		["Relation avec la mairie de %d (vous : %d)" % [NEED_MAIRIE, int(g.mairie)], g.mairie >= float(NEED_MAIRIE)]]


func ask_error(g: Game) -> String:
	if exists():
		return "Le village a déjà son casino."
	if file == 0:
		return "Déjà autorisé."
	if file > 0:
		return "Réponse de la mairie dans %s." % Catalog.days(file)
	for c: Array in conditions(g):
		if not bool(c[1]):
			return "Il manque : %s." % (String(c[0]).left(1).to_lower() + String(c[0]).substr(1))
	if g.cash < FILE_COST:
		return "Il vous manque %s pour le dossier." % Catalog.money(FILE_COST - g.cash)
	return ""


func ask(g: Game) -> String:
	var err: String = ask_error(g)
	if err != "":
		return err
	g.cash -= FILE_COST
	g.acc["build"] = int(g.acc["build"]) + FILE_COST
	file = FILE_DAYS
	g.push_news("Dossier du casino déposé en mairie. Réponse dans %s." % Catalog.days(FILE_DAYS), "info")
	g.changed.emit()
	return ""


func gift_error(g: Game) -> String:
	if g.day - gift < GIFT_WAIT:
		return "Prochaine fête dans %s." % Catalog.days(GIFT_WAIT - (g.day - gift))
	return "" if g.cash >= GIFT_COST else "Il vous manque %s." % Catalog.money(GIFT_COST - g.cash)


## Mécénat : la fête du village, pour retisser le lien avec la mairie.
func give(g: Game) -> String:
	var err: String = gift_error(g)
	if err != "":
		return err
	g.cash -= GIFT_COST
	g.acc["purchases"] = int(g.acc["purchases"]) + GIFT_COST
	gift = g.day
	g.mairie = minf(100.0, g.mairie + GIFT_GAIN)
	g.push_news("Vous offrez la fête du village : la mairie vous en est reconnaissante (relation %d)." % int(g.mairie), "good")
	g.changed.emit()
	return ""


func build_error(g: Game) -> String:
	if exists():
		return "Un seul casino par village."
	if file > 0:
		return "La mairie étudie votre dossier : réponse dans %s." % Catalog.days(file)
	if file < 0:
		return "Demandez d'abord l'autorisation : Mes biens, Entreprises, Casino."
	return ""


## Meilleure parcelle : à vous ou à la commune, bordée d'une rue, près du centre mais sans écraser les voisins.
func spot(g: Game) -> int:
	var c: City = g.city
	var best: int = -1
	var bv: float = -INF
	for q: int in City.parcel_count():
		if not c.is_empty(q) or not c.buildable[q] or not c.road_access(q) or not c.owner[q] in [City.PLAYER, City.COMMUNE]:
			continue
		var v: float = -absf(City.center(q).distance_to(City.CENTER) - 90.0) / 100.0 - 3.0 * c.live_bonus(g, q) + (0.2 if c.owner[q] == City.PLAYER else 0.0)
		if v > bv:
			bv = v
			best = q
	return best


# ---- Financement et travaux ---------------------------------------------------------------------------

## Comptant ou emprunt : la banque suit selon le résultat attendu de la maison.
func funding(g: Game, cost: int, credit: bool, more: String = "") -> Dictionary:
	var out: Dictionary = {"cost": cost, "commune": 0, "region": 0, "you": cost, "down": cost, "loan": 0, "monthly": 0}
	if not credit:
		return out
	var want: int = int(float(cost) * LOAN_PART / 1000.0) * 1000
	var r: float = g.firms.firm_rate(g)
	var room: int = maxi(0, int(float(int(year(g, more)["ebitda"])) / 12.0 / 1.2) - monthly)
	var m: int = Catalog.monthly_payment(want, r, LOAN_YEARS)
	if m > room:
		want = int(float(want) * float(room) / float(maxi(1, m)) / 1000.0) * 1000
		m = Catalog.monthly_payment(want, r, LOAN_YEARS) if want > 0 else 0
	out["loan"] = want
	out["monthly"] = m
	out["down"] = cost - want
	return out


func _finance(g: Game, plan: Dictionary) -> void:
	g.cash -= int(plan["down"])
	g.acc["build"] = int(g.acc["build"]) + int(plan["down"])
	put += int(plan["down"])
	paid += int(plan["cost"])
	var l: int = int(plan["loan"])
	if l > 0:
		var r: float = g.firms.firm_rate(g)
		rate = (rate * float(loan) + r * float(l)) / float(loan + l)
		loan += l
		monthly += int(plan["monthly"])


## Appelé par City.start_build une fois la parcelle réservée.
func create(g: Game, at: int, plan: Dictionary) -> void:
	p = at
	ext = {}
	hist = []
	last = {}
	carry = 0
	got = 0
	_finance(g, plan)
	g.flags["casino"] = true


func ext_error(g: Game, id: String, credit: bool = false) -> String:
	var e: Dictionary = ext_of(id)
	if e.is_empty() or not is_open(g):
		return "Attendez l'ouverture du casino."
	if ext.has(id):
		return "Déjà ouvert." if has(id) else "Travaux en cours."
	for k: Variant in ext:
		if int(ext[k]) > 0:
			return "Un agrandissement à la fois."
	var i: int = EXTS.find(e)
	if i > 0 and not has(String(EXTS[i - 1]["id"])):
		return "D'abord : %s." % String(EXTS[i - 1]["name"]).to_lower()
	var plan: Dictionary = funding(g, int(e["cost"]), credit, id)
	return "" if g.cash >= int(plan["down"]) else "Il vous manque %s." % Catalog.money(int(plan["down"]) - g.cash)


## Prochain agrandissement à proposer ({} quand tout est fait).
func next_ext() -> Dictionary:
	for e: Dictionary in EXTS:
		if not ext.has(String(e["id"])):
			return e
	return {}


func extend(g: Game, id: String, credit: bool) -> String:
	var err: String = ext_error(g, id, credit)
	if err != "":
		return err
	var e: Dictionary = ext_of(id)
	_finance(g, funding(g, int(e["cost"]), credit, id))
	ext[id] = int(e["days"])
	g.push_news("Le casino s'agrandit : %s, ouverture dans %s." % [String(e["name"]).to_lower(), Catalog.days(int(e["days"]))], "info")
	g.changed.emit()
	return ""


func policy_error(g: Game, id: String) -> String:
	if id == "soirees" and g.mairie < MAIRIE_MIN:
		return "Le maire refuse les grandes soirées : relation %d, il faut %d." % [int(g.mairie), int(MAIRIE_MIN)]
	return ""


func set_policy(g: Game, id: String) -> String:
	var err: String = policy_error(g, id)
	if err != "":
		return err
	policy = String(policy_of(id)["id"])
	if g.city != null and is_open(g):
		g.firms.refresh(g)
		g.city._apply_services(g)
	g.changed.emit()
	return ""


func repay(g: Game) -> String:
	if loan <= 0:
		return "Rien à rembourser."
	if g.cash < loan:
		return "Il vous manque %s." % Catalog.money(loan - g.cash)
	g.cash -= loan
	g.acc["purchases"] = int(g.acc["purchases"]) + loan
	put += loan
	loan = 0
	monthly = 0
	g.push_news("Le casino n'a plus de dette.", "good")
	g.changed.emit()
	return ""


## Le bâtiment est rasé : les prêts sont soldés, l'autorisation est perdue.
func removed(g: Game, at: int) -> void:
	if at != p or p < 0:
		return
	g.cash -= loan
	p = -1
	file = -1
	ext = {}
	paid = 0
	put = 0
	loan = 0
	monthly = 0
	last = {}
	hist = []
	g.firms.refresh(g)


# ---- Compte d'exploitation ------------------------------------------------------------------------------

## Agrandissements pris en compte : les ouverts, et `more` pour une estimation.
func _exts(more: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in EXTS:
		if has(String(e["id"])) or String(e["id"]) == more:
			out.append(e)
	return out


static func levy(gross: float) -> float:
	var t: float = 0.0
	var from: float = 0.0
	for b: Array in LEVY:
		var top: float = float(int(b[0]))
		if gross > from:
			t += (minf(gross, top) - from) * float(b[1])
		from = top
	return t


## Visiteurs attendus un jour de ce mois, avant la limite des salles.
func crowd(g: Game, mi: int, pol: Dictionary, more: String = "") -> float:
	var c: City = g.city
	var pp: Population = c.people
	var beds: float = pp.tour_supply[0] + pp.tour_supply[1] + pp.tour_supply[2]
	var stay: float = minf(beds * 0.95, pp.ski_cap * g.season_demand(mi))
	var prem: float = 0.12 * clampf(g.attract / 50.0, 0.5, 1.6)
	var day_ski: float = float(Resort.month_result(c.domain, c, mi)["day"])
	var n: float = float(c.pop) * 0.045 * float(pol["locals"]) + stay * (1.0 - prem) * 0.20 * float(pol["tour"]) + stay * prem * 0.55 * float(pol["prem"]) + day_ski * 0.05 * float(pol["tour"])
	n += (4.0 + 5.0 * float(c.tier)) * (0.5 + 0.5 * g.season_demand(mi))     # clients venus des villages voisins
	n *= 0.45 + g.station_attract() / 125.0
	if String(pol["id"]) == "prestige":
		n *= clampf(g.station_attract() / 70.0, 0.4, 1.1)      # sans renom, le beau monde reste chez lui
	var k: float = 1.0
	for e: Dictionary in _exts(more):
		k += float(e["crowd"])
	return n * k


## Un mois : {visitors, cap, gross, table, rooms, sales, levy, wages, food, energy, fixed, costs, ebitda}.
func month(g: Game, mi: int, more: String = "", pid: String = "") -> Dictionary:
	var pol: Dictionary = policy_of(policy if pid == "" else pid)
	var cap: float = BASE_CAP
	var heads: float = float(BASE_HEADS)
	var spend: float = BAR
	var energy: float = float(BASE_ENERGY)
	var fixed: float = float(BASE_FIXED)
	var hotel: bool = false
	for e: Dictionary in _exts(more):
		cap += float(e["cap"])
		heads += float(int(e["heads"]))
		spend += float(e["table"])
		energy += float(int(e["energy"]))
		fixed += float(int(e["fixed"]))
		hotel = hotel or String(e["id"]) == "hotel"
	var want: float = crowd(g, mi, pol, more)
	var v: float = minf(want, cap)
	var days: float = float(Catalog.DAYS_PER_MONTH)
	var gross: float = v * days * SPEND * float(pol["spend"])
	var table: float = v * days * spend * float(pol["spend"])
	var rooms: float = 0.0
	if hotel:
		var occ: float = clampf((0.22 + 0.72 * g.season_demand(mi)) * (0.5 + g.station_attract() / 160.0), 0.1, 0.95)
		rooms = float(ROOMS) * days * occ * ROOM_RATE * (1.12 if String(pol["id"]) == "prestige" else 1.0)
	energy *= (0.7 + 0.3 * minf(1.0, v / cap)) * (0.6 if g.firms.runs(g, "hydro") else 1.0)
	var saved: float = energy * g.team.energy_cut(g)
	energy -= saved
	var wages: float = heads * float(WAGE) * float(pol["staff"]) * (0.62 + 0.38 * minf(1.0, v / cap))
	var tax: float = levy(gross)
	var food: float = table * FOOD_COST + rooms * 0.22
	var sales: float = gross + table + rooms
	var costs: float = tax + wages + food + energy + fixed
	return {"visitors": int(round(v)), "want": int(round(want)), "cap": int(cap), "gross": int(gross), "table": int(table), "rooms": int(rooms), "sales": int(sales), "levy": int(tax),
		"wages": int(wages), "food": int(food), "energy": int(energy), "fixed": int(fixed), "costs": int(costs), "ebitda": int(sales) - int(costs), "e_saved": int(saved)}


## Une année aux réglages actuels : {sales, ebitda, energy, tax, net}. `more` : comme si cet agrandissement était ouvert.
func year(g: Game, more: String = "", pid: String = "") -> Dictionary:
	var out: Dictionary = {"sales": 0, "ebitda": 0, "energy": 0, "tax": 0, "net": 0}
	for mi: int in 12:
		var r: Dictionary = month(g, mi, more, pid)
		for k: String in ["sales", "ebitda", "energy"]:
			out[k] = int(out[k]) + int(r[k])
	var cost: int = maxi(paid, int(ITEM["cost"])) + (int(ext_of(more)["cost"]) if more != "" and not ext.has(more) else 0)
	var b: int = int(out["ebitda"]) - int(float(loan) * rate / 100.0)
	out["tax"] = maxi(0, int(float(b - int(float(cost) / 25.0)) * Firms.FIRM_TAX))
	out["net"] = b - int(out["tax"])
	return out


func jobs(g: Game) -> int:
	if not is_open(g):
		return 0
	var n: int = BASE_HEADS
	for e: Dictionary in _exts(""):
		n += int(e["heads"])
	return n


## Renom apporté par les agrandissements (le bâtiment compte déjà comme équipement).
func charm(g: Game) -> float:
	var t: float = 0.0
	if is_open(g):
		for e: Dictionary in _exts(""):
			t += float(e["charm"])
	return t


## Tapage nocturne : baisse de valeur des adresses à moins de NOISE_M mètres.
func noise(g: Game) -> float:
	if not is_open(g):
		return 0.0
	return float(policy_of(policy)["noise"]) * (1.3 if has("spectacle") else 1.0)


## Calme du quartier, de 0 (bruyant) à 100.
func calm() -> int:
	return clampi(int(100.0 - 900.0 * float(policy_of(policy)["noise"]) * (1.3 if has("spectacle") else 1.0)), 0, 100)


func worth(g: Game) -> int:
	if not exists():
		return 0
	var v: float = float(paid)
	if is_open(g):
		var y: Dictionary = year(g)
		v = clampf(0.4 * float(paid) + 0.6 * float(int(y["ebitda"])) * (1.0 - Firms.FIRM_TAX) * PER, 0.55 * float(paid), 1.5 * float(paid))
	return int(v / 1000.0) * 1000


# ---- Temps ------------------------------------------------------------------------------------------------

func step_day(g: Game) -> void:
	if file > 0:
		file -= 1
		if file == 0:
			g.push_news("La mairie autorise votre casino ! Choisissez son emplacement.", "good")
	for k: Variant in ext.keys():
		var left: int = int(ext[k])
		if left <= 0:
			continue
		ext[k] = left - 1
		if left == 1:
			g.push_news("Casino : %s ouvre ses portes." % String(ext_of(String(k))["name"]).to_lower(), "good")
			g.firms.refresh(g)


func close_month(g: Game) -> void:
	if not is_open(g):
		if exists() and loan > 0:
			var it0: int = int(float(loan) * rate / 1200.0)      # pendant les travaux, seuls les intérêts sont dus
			g.cash -= it0
			g.acc["casino"] = int(g.acc.get("casino", 0)) - it0
			got -= it0
		return
	var mi: int = (g.month_index() + 11) % 12
	var r: Dictionary = month(g, mi)
	var it: int = int(float(loan) * rate / 1200.0)
	var due: int = mini(monthly, loan + it)
	loan -= due - it
	if loan <= 0:
		loan = 0
		monthly = 0
	var base: int = int(r["ebitda"]) - it - int(float(paid) / 300.0) - carry
	carry = maxi(0, -base)
	var tax: int = g.team.after_tax(g, maxi(0, int(float(base) * Firms.FIRM_TAX)), true)
	g.team.book("energie", int(r["e_saved"]))
	var net: int = int(r["ebitda"]) - it - tax
	var cash: int = int(r["ebitda"]) - due - tax
	g.cash += cash
	g.acc["casino"] = int(g.acc.get("casino", 0)) + cash
	got += cash
	r["interest"] = it
	r["loan"] = due
	r["tax"] = tax
	r["net"] = net
	r["got"] = cash
	r["mi"] = mi
	last = r
	hist.append(net)
	if hist.size() > 36:
		hist.pop_front()
	g.mairie = clampf(g.mairie + float(policy_of(policy)["mairie"]), 0.0, 100.0)
	if policy == "soirees" and g.mairie < MAIRIE_MIN:
		set_policy(g, "village")
		g.push_news("Trop de plaintes : le maire met fin aux grandes soirées du casino.", "bad")


# ---- Sauvegarde -----------------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"p": p, "file": file, "gift": gift, "policy": policy, "ext": ext.duplicate(), "paid": paid, "put": put, "loan": loan, "rate": rate, "monthly": monthly,
		"carry": carry, "got": got, "last": last.duplicate(), "hist": hist.duplicate()}


static func from_dict(d: Dictionary, city: City) -> Casino:
	var c: Casino = Casino.new()
	c.file = int(d.get("file", -1))
	c.gift = int(d.get("gift", -999))
	c.policy = String(policy_of(String(d.get("policy", "village")))["id"])
	var at: int = int(d.get("p", -1))
	if at < 0 or city == null or String(city.civic_at(at).get("id", "")) != ID:
		return c
	c.p = at
	for k: String in ["paid", "put", "loan", "monthly", "carry", "got"]:
		c.set(k, int(d.get(k, 0)))
	c.rate = float(d.get("rate", 0.0))
	for k2: Variant in (d.get("ext", {}) as Dictionary):
		if not ext_of(String(k2)).is_empty():
			c.ext[String(k2)] = int((d["ext"] as Dictionary)[k2])
	c.last = (d.get("last", {}) as Dictionary).duplicate()
	for v: Variant in (d.get("hist", []) as Array):
		c.hist.append(int(v))
	return c
