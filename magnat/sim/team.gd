class_name Team
extends RefCounted
## « Mon équipe » : les personnes qui font baisser les dépenses du joueur (architecte, fiscaliste, courtier, énergie, travaux),
## à côté du gestionnaire de location (sim/butler.gd, dont l'état reste dans Game.butler).
## Chaque euro économisé est compté au moment où la dépense est payée : `book` reçoit l'écart entre le prix sans la personne et
## le prix payé. L'état (postes occupés, comptes, volume de travaux des douze derniers mois) est la clé facultative « team ».

const RENTAL: String = "gerant"       ## poste tenu par Butler
const START: float = 0.5              ## efficacité le jour de l'embauche, pleine après RAMP jours
const RAMP: int = 90
const NOTICE: float = 1.0             ## préavis payé au départ, en mois de salaire
const LOCAL_OVERRUN: float = 0.06     ## surcoût moyen des rénovations quand un chantier dérape (fréquence x facture en plus)

const POSTS: Array[Dictionary] = [
	{"id": "gerant", "name": "Gestionnaire de location", "short": "Location", "does": "Loue vos biens, remet les loyers à jour et entretient."},
	{"id": "architecte", "name": "Architecte", "short": "Architecte", "does": "Fait baisser le prix de vos chantiers et rénovations."},
	{"id": "fiscaliste", "name": "Fiscaliste", "short": "Fiscaliste", "does": "Déduit tout ce que la loi permet : vous payez moins d'impôt."},
	{"id": "courtier", "name": "Courtier en prêts", "short": "Courtier", "does": "Renégocie le taux et l'assurance de tous vos prêts."},
	{"id": "energie", "name": "Ingénieure énergie", "short": "Énergie", "does": "Réduit les charges de vos biens et l'énergie de vos affaires."},
	{"id": "travaux", "name": "Conducteur de travaux", "short": "Travaux", "does": "Évite retards et mauvaises surprises, et surveille l'entretien."},
]

## Candidats (personnages inventés, portraits assets/people/<id>.webp, initiales si l'image manque). Effets, à pleine efficacité :
## build, reno : prix des chantiers neufs et des rénovations ; speed : durée ; tax : impôt ; points : points de taux ; fee : frais de
## renégociation ; energy : charges des biens et énergie des entreprises ; lifts : entretien des remontées ; risk : dérapages évités ;
## upkeep : contrats d'entretien (charges des biens) ; wear : usure des biens ; damage : facture des sinistres.
const PEOPLE: Array[Dictionary] = [
	{"id": "alix", "post": "architecte", "name": "Alix Morand", "age": 34, "xp": 8, "wage": 1900, "build": 0.025, "reno": 0.06, "speed": 0.10,
		"plus": "Chantiers 10 % plus rapides", "minus": "Remise plus modeste sur les prix", "bio": "Plans simples, chantiers rapides."},
	{"id": "bruno", "post": "architecte", "name": "Bruno Salvi", "age": 58, "xp": 33, "wage": 3600, "build": 0.04, "reno": 0.09, "speed": 0.0,
		"plus": "Les meilleurs prix de la vallée", "minus": "Ne presse personne : délais inchangés", "bio": "Trente ans de devis négociés ligne par ligne."},
	{"id": "clara", "post": "fiscaliste", "name": "Clara Fontanel", "age": 45, "xp": 19, "wage": 900, "tax": 0.14,
		"plus": "Honoraires doux", "minus": "Prudente : elle écarte tout cas discutable", "bio": "Frais réels, travaux, assurances : rien n'est oublié."},
	{"id": "denis", "post": "fiscaliste", "name": "Denis Aubry", "age": 39, "xp": 14, "wage": 1900, "tax": 0.24,
		"plus": "Va au bout de chaque déduction", "minus": "Cher tant que vos loyers sont modestes", "bio": "Ancien inspecteur : il connaît le code des deux côtés."},
	{"id": "fanny", "post": "courtier", "name": "Fanny Leroux", "age": 31, "xp": 6, "wage": 450, "points": 0.20, "fee": 0.3,
		"plus": "Peu coûteuse", "minus": "Moins de poids face aux banques", "bio": "Elle compare les assurances de prêt chaque trimestre."},
	{"id": "gaspard", "post": "courtier", "name": "Gaspard Milliet", "age": 52, "xp": 27, "wage": 1100, "points": 0.36, "fee": 0.6,
		"plus": "Obtient les meilleurs taux", "minus": "Utile surtout au-delà de 4 M€ de dette", "bio": "Trois directeurs d'agence le tutoient."},
	{"id": "lison", "post": "energie", "name": "Lison Garnier", "age": 29, "xp": 5, "wage": 1300, "energy": 0.16, "lifts": 0.12,
		"plus": "Agit sur vos biens et vos remontées", "minus": "Peu d'effet sur un petit parc", "bio": "Elle traque les fuites de chaleur et les contrats trop chers."},
	{"id": "marc", "post": "travaux", "name": "Marc Tissier", "age": 47, "xp": 24, "wage": 1400, "risk": 0.75, "upkeep": 0.10, "wear": 0.35, "damage": 0.5, "lifts": 0.05, "speed": 0.05,
		"plus": "Trois dérapages sur quatre évités", "minus": "Rentable si vous rénovez souvent", "bio": "Sur place à sept heures, il repère le problème avant la facture."},
]

var staff: Dictionary = {}            ## poste -> compte {who, since, month, last, total, paid}
var flow: Array[int] = []             ## travaux et chantiers commandés, par mois (12 au plus, le plus récent en dernier)
var flow_reno: Array[int] = []        ## dont rénovations
var now_build: int = 0
var now_reno: int = 0


static func post(id: String) -> Dictionary:
	for p: Dictionary in POSTS:
		if String(p["id"]) == id:
			return p
	return POSTS[0]


static func person(id: String) -> Dictionary:
	for p: Dictionary in PEOPLE:
		if String(p["id"]) == id:
			return p
	return {}


static func candidates(post_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in PEOPLE:
		if String(p["post"]) == post_id:
			out.append(p)
	return out


## Personne en poste ({} si le poste est libre).
func holder(g: Game, post_id: String) -> Dictionary:
	if post_id == RENTAL:
		return Butler.current(g) if bool(g.butler.get("on", false)) else {}
	return person(String((staff.get(post_id, {}) as Dictionary).get("who", "")))


func count(g: Game) -> int:
	var n: int = 0
	for p: Dictionary in POSTS:
		if not holder(g, String(p["id"])).is_empty():
			n += 1
	return n


func days_in(g: Game, post_id: String) -> int:
	if post_id == RENTAL:
		return maxi(0, g.day - int(g.butler.get("since", g.day)))
	return maxi(0, g.day - int((staff.get(post_id, {}) as Dictionary).get("since", g.day)))


## Part de son efficacité : moitié à l'arrivée, pleine après trois mois (le temps de reprendre les dossiers).
func grip(g: Game, post_id: String) -> float:
	return START + (1.0 - START) * clampf(float(days_in(g, post_id)) / float(RAMP), 0.0, 1.0)


## Effet en vigueur aujourd'hui (0 si le poste est libre).
func effect(g: Game, post_id: String, key: String) -> float:
	if not staff.has(post_id):
		return 0.0
	return float(holder(g, post_id).get(key, 0.0)) * grip(g, post_id)


# ---- Embaucher, se séparer ------------------------------------------------------------------------

static func _account(who: String, day: int) -> Dictionary:
	return {"who": who, "since": day, "month": 0, "last": 0, "total": 0, "paid": 0}


func hire(g: Game, who: String) -> String:
	var p: Dictionary = person(who)
	if p.is_empty():
		return "Personne inconnue."
	var post_id: String = String(p["post"])
	if String((staff.get(post_id, {}) as Dictionary).get("who", "")) == who:
		return "Déjà dans votre équipe."
	if staff.has(post_id):
		_leave(g, post_id)
	staff[post_id] = _account(who, g.day)
	g.flags["team"] = true
	refresh(g)
	g.push_news("%s rejoint votre équipe : %s." % [String(p["name"]), String(post(post_id)["name"]).to_lower()], "good")
	g.changed.emit()
	return ""


## Ce que coûte un départ aujourd'hui : les jours du mois déjà travaillés et le préavis.
func leave_cost(g: Game, post_id: String) -> int:
	var p: Dictionary = holder(g, post_id)
	if p.is_empty() or post_id == RENTAL:
		return 0
	return int(float(int(p["wage"])) * (NOTICE + _month_part(g, post_id)))


func _leave(g: Game, post_id: String) -> void:
	var due: int = leave_cost(g, post_id)
	g.cash -= due
	g.acc["team"] = int(g.acc.get("team", 0)) + due
	staff.erase(post_id)


func dismiss(g: Game, post_id: String) -> String:
	var p: Dictionary = holder(g, post_id)
	if p.is_empty() or post_id == RENTAL:
		return "Ce poste est libre."
	_leave(g, post_id)
	refresh(g)
	g.push_news("%s quitte votre équipe, préavis réglé." % String(p["name"]), "info")
	g.changed.emit()
	return ""


## Part du mois en cours à payer : au plus un mois, moins si la personne vient d'arriver.
func _month_part(g: Game, post_id: String) -> float:
	var d: int = g.day % Catalog.DAYS_PER_MONTH
	return clampf(float(mini(d, days_in(g, post_id))) / float(Catalog.DAYS_PER_MONTH), 0.0, 1.0)


# ---- Compter les économies --------------------------------------------------------------------------

func book(post_id: String, amount: int) -> void:
	if amount <= 0 or not staff.has(post_id):
		return
	var s: Dictionary = staff[post_id]
	s["month"] = int(s["month"]) + amount
	s["total"] = int(s["total"]) + amount


## Gestionnaire de location : son compte s'ouvre tout seul, même s'il était là avant cette page.
func book_rental(g: Game, gain: int, cost: int) -> void:
	var who: String = String(g.butler.get("who", ""))
	if String((staff.get(RENTAL, {}) as Dictionary).get("who", "")) != who:
		staff[RENTAL] = _account(who, g.day)
	var s: Dictionary = staff[RENTAL]
	s["month"] = int(s["month"]) + gain
	s["total"] = int(s["total"]) + gain
	s["paid"] = int(s["paid"]) + cost


## Volume de travaux commandé (sert aux estimations avant embauche).
func order_build(cost: int) -> void:
	now_build += cost


func order_reno(cost: int) -> void:
	now_reno += cost


# ---- Effets sur les dépenses ------------------------------------------------------------------------

## Répercute l'équipe sur la ville et le domaine (valeurs non sauvegardées).
func refresh(g: Game) -> void:
	if g.city == null:
		return
	g.city.team_rebate = effect(g, "architecte", "build")
	g.city.team_speed = speed(g)
	g.city.domain.saver = clampf(effect(g, "energie", "lifts") + effect(g, "travaux", "lifts"), 0.0, 0.5)


func speed(g: Game) -> float:
	return (1.0 - effect(g, "architecte", "speed")) * (1.0 - effect(g, "travaux", "speed"))


func reno_factor(g: Game) -> float:
	return 1.0 - effect(g, "architecte", "reno")


## Impôt après le passage du fiscaliste ; `real` : l'impôt est vraiment payé, l'économie est comptée.
func after_tax(g: Game, tax: int, real: bool, share: float = 1.0) -> int:
	var cut: int = int(float(maxi(0, tax)) * effect(g, "fiscaliste", "tax"))
	if real:
		book("fiscaliste", int(float(cut) * share))
	return tax - cut


## Charges mensuelles des biens après contrats d'énergie et d'entretien.
func after_charges(g: Game, charges: int, real: bool) -> int:
	var a: int = int(float(charges) * effect(g, "energie", "energy"))
	var b: int = int(float(charges) * effect(g, "travaux", "upkeep"))
	if real:
		book("energie", a)
		book("travaux", b)
	return charges - a - b


## Énergie d'une entreprise : part économisée.
func energy_cut(g: Game) -> float:
	return effect(g, "energie", "energy")


## Entretien du domaine skiable payé en moins ce mois-ci.
func book_lifts(g: Game, saved: int) -> void:
	var a: float = effect(g, "energie", "lifts")
	var b: float = effect(g, "travaux", "lifts")
	if saved > 0 and a + b > 0.0:
		book("energie", int(float(saved) * a / (a + b)))
		book("travaux", int(float(saved) * b / (a + b)))


## Toutes les dettes sur lesquelles le courtier travaille (vos parts pour les entreprises).
static func debt(g: Game) -> int:
	var t: int = g.firms.loan_debt() + g.casino.loan_left()
	for l: Lot in g.lots:
		if l.owner == 0:
			t += l.loan_left
	if g.city != null:
		t += g.city.credit_debt()
	for f: Dictionary in g.firms.list:
		t += int(float(int(f["loan"])) * float(f["share"]))
	return t


## Intérêts et assurance rendus par les banques ce mois-ci.
func loan_rebate(g: Game, real: bool) -> int:
	var pts: float = effect(g, "courtier", "points")
	if pts <= 0.0:
		return 0
	var cut: int = int(float(debt(g)) * pts / 1200.0)
	if real:
		book("courtier", cut)
	return cut


# ---- Temps ------------------------------------------------------------------------------------------

func step_day(g: Game) -> void:
	refresh(g)
	_tip(g)


## Un seul conseil, discret, quelques jours après le premier bien loué ou le premier chantier.
func _tip(g: Game) -> void:
	if g.branch or g.flags.has("team_tip") or g.day % 10 != 5:
		return
	if count(g) > 0:
		g.flags["team_tip"] = true
	elif g.flags.has("works") or g.flags.has("city_house"):
		g.flags["team_tip"] = true
		g.push_news("Conseil : un architecte fait baisser le prix des chantiers. Voir Mes biens, « Mon équipe ».", "info")
	elif g.flags.has("rent_month"):
		g.flags["team_tip"] = true
		g.push_news("Conseil : un gestionnaire peut s'occuper de vos locations. Voir Mes biens, « Mon équipe ».", "info")


## Salaires du mois (le gestionnaire est payé avec les frais de location, comme avant).
func pay(g: Game) -> int:
	var t: int = 0
	for k: Variant in staff:
		if String(k) == RENTAL:
			continue
		var wage: int = int(holder(g, String(k)).get("wage", 0))
		var due: int = int(float(wage) * clampf(float(days_in(g, String(k))) / float(Catalog.DAYS_PER_MONTH), 0.0, 1.0))
		(staff[k] as Dictionary)["paid"] = int((staff[k] as Dictionary)["paid"]) + due
		t += due
	return t


## Salaires d'un mois plein, hors gestionnaire de location.
func wages(g: Game) -> int:
	var t: int = 0
	for k: Variant in staff:
		if String(k) != RENTAL:
			t += int(holder(g, String(k)).get("wage", 0))
	return t


## Fin de mois, une fois tout payé : renvoie les économies du mois.
func close_month(_g: Game) -> int:
	var t: int = 0
	for k: Variant in staff:
		var s: Dictionary = staff[k]
		if String(k) != RENTAL:
			t += int(s["month"])
		s["last"] = int(s["month"])
		s["month"] = 0
	flow.append(now_build)
	flow_reno.append(now_reno)
	now_build = 0
	now_reno = 0
	while flow.size() > 12:
		flow.pop_front()
		flow_reno.pop_front()
	return t


# ---- Estimations ------------------------------------------------------------------------------------

## Dépenses d'un mois ordinaire, sans l'équipe : {build, reno, charges, tax, debt, lifts, energy}. C'est la base des estimations.
func base(g: Game) -> Dictionary:
	var months: float = float(maxi(1, flow.size() + 1))
	var b: int = now_build
	var r: int = now_reno
	for i: int in flow.size():
		b += flow[i]
		r += flow_reno[i]
	if flow.is_empty() and g.city != null:
		for k: Variant in g.city.sites:              # partie d'avant cette page : on part des chantiers en cours
			var s: Dictionary = g.city.sites[k]
			b += int(s["cost"]) if int(s["owner"]) == City.PLAYER and b == 0 else 0
		months = 12.0
	var charges: int = 0
	var income: int = 0
	var interest: int = 0
	for l: Lot in g.lots:
		if l.owner != 0:
			continue
		charges += Game.lot_charges(l)
		interest += int(float(l.loan_left) * l.loan_rate / 1200.0)
		if l.rent_mode != "" and not l.in_works():
			var m: int = g.est_month_rent(l)
			income += m - (0 if l.rent_mode == "exploit" else int(float(m) * g._manager_fee(l)))
	var keep: Variant = staff.get("fiscaliste", null)
	staff.erase("fiscaliste")                        # l'impôt tel qu'il serait sans fiscaliste
	var tax: int = g.firms.property_tax(g, income - charges - interest, 0, false)
	var energy: float = 0.0
	var cut: float = 1.0 - energy_cut(g)
	for f: Dictionary in g.firms.mine():
		if Firms.is_open(g, f):
			var e: int = g.firms.year_ebitda(g, f) - int(float(int(f["loan"])) * float(f["rate"]) / 100.0) - int(float(int(f["paid"])) / 15.0)
			tax += int(float(maxi(0, e)) * Firms.FIRM_TAX / 12.0 * float(f["share"]))
			for mi: int in 12:
				energy += float(int(g.firms.month(g, f, mi)["energy"])) / maxf(0.1, cut) / 12.0 * float(f["share"])
	if g.casino.is_open(g):
		var cy: Dictionary = g.casino.year(g)
		tax += int(float(int(cy["tax"])) / 12.0)
		energy += float(int(cy["energy"])) / maxf(0.1, cut) / 12.0
	if keep != null:
		staff["fiscaliste"] = keep
	var lifts: float = 0.0
	if g.city != null:
		var d: SkiDomain = g.city.domain
		for m2: int in 12:
			lifts += float(int(Resort.month_result(d, g.city, m2)["upkeep"])) / maxf(0.1, 1.0 - d.saver) / 12.0
	return {"build": int(float(b) / months), "reno": int(float(r) / months), "charges": charges, "tax": tax, "debt": debt(g), "lifts": int(lifts), "energy": int(energy)}


## Ce que la personne ferait gagner chaque mois, une fois en place : {saved, cost, net}.
func forecast(g: Game, p: Dictionary, b: Dictionary = {}) -> Dictionary:
	if b.is_empty():
		b = base(g)
	var s: float = float(int(b["build"])) * float(p.get("build", 0.0)) + float(int(b["reno"])) * float(p.get("reno", 0.0))
	s += float(int(b["tax"])) * float(p.get("tax", 0.0))
	s += float(int(b["debt"])) * float(p.get("points", 0.0)) / 1200.0
	s += float(int(b["charges"]) + int(b["energy"])) * float(p.get("energy", 0.0)) + float(int(b["lifts"])) * float(p.get("lifts", 0.0))
	s += float(int(b["charges"])) * float(p.get("upkeep", 0.0)) + float(int(b["reno"])) * LOCAL_OVERRUN * float(p.get("risk", 0.0))
	return {"saved": int(s), "cost": int(p["wage"]), "net": int(s) - int(p["wage"])}


## Le candidat le plus rentable aujourd'hui pour un poste libre, ou {}.
func best(g: Game, post_id: String, b: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {}
	var top: int = 0
	for p: Dictionary in candidates(post_id):
		var n: int = int(forecast(g, p, b)["net"])
		if n > top:
			top = n
			out = p
	return out


## Compte affiché : {cost (par mois), month, last, total, paid}. Le mois en cours ajoute la part déjà courue des économies
## qui se règlent en fin de mois (charges, impôt, intérêts).
func ledger(g: Game, post_id: String) -> Dictionary:
	var p: Dictionary = holder(g, post_id)
	var s: Dictionary = staff.get(post_id, {}) as Dictionary
	if p.is_empty():
		return {"cost": 0, "month": 0, "last": 0, "total": 0, "paid": 0}
	if post_id == RENTAL:
		var ok: bool = String(s.get("who", "")) == String(p["id"])
		var fee: int = int(float(int(Butler.forecast(g, p)["cut"])))
		return {"cost": int(p["wage"]) + fee, "month": int(s.get("month", 0)) if ok else 0, "last": int(s.get("last", 0)) if ok else 0,
			"total": int(s.get("total", 0)) if ok else 0, "paid": int(s.get("paid", 0)) if ok else 0}
	var run: Dictionary = p.duplicate()
	for k: String in ["build", "reno", "risk"]:
		run.erase(k)                                  # ces économies-là sont comptées à la commande
	var due: int = int(float(int(forecast(g, run)["saved"])) * grip(g, post_id) * _month_part(g, post_id))
	return {"cost": int(p["wage"]), "month": int(s["month"]) + due, "last": int(s["last"]), "total": int(s["total"]) + due, "paid": int(s["paid"])}


# ---- Sauvegarde -------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"staff": staff.duplicate(true), "flow": flow.duplicate(), "reno": flow_reno.duplicate(), "now": [now_build, now_reno]}


static func from_dict(d: Dictionary) -> Team:
	var t: Team = Team.new()
	var st: Dictionary = d.get("staff", {}) as Dictionary
	for k: Variant in st:
		var s: Dictionary = st[k] as Dictionary
		var who: String = String(s.get("who", ""))
		if String(k) != RENTAL and String(person(who).get("post", "")) != String(k):
			continue
		var a: Dictionary = _account(who, int(s.get("since", 0)))
		for f: String in ["month", "last", "total", "paid"]:
			a[f] = int(s.get(f, 0))
		t.staff[String(k)] = a
	for v: Variant in (d.get("flow", []) as Array):
		t.flow.append(int(v))
	for v2: Variant in (d.get("reno", []) as Array):
		t.flow_reno.append(int(v2))
	while t.flow_reno.size() < t.flow.size():
		t.flow_reno.append(0)
	t.flow_reno.resize(t.flow.size())
	var n: Array = d.get("now", []) as Array
	if n.size() == 2:
		t.now_build = int(n[0])
		t.now_reno = int(n[1])
	return t
