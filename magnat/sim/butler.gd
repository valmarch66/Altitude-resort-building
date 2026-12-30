class_name Butler
extends RefCounted
## Le majordome : gestionnaire de tout le parc locatif du joueur. Selon ses consignes, il loue les biens libres dans le
## mode le plus rentable, remet les prix au marché, entretient, rénove les passoires et renégocie les prêts.
## Le joueur choisit la personne : âge, expérience, salaire, part des loyers et points forts changent vraiment le résultat.
## L'état est le dictionnaire Game.butler (clé de sauvegarde facultative) ; il ne touche jamais aux biens à vendre.

## Candidats (personnages inventés, portraits dans assets/people). wage : salaire mensuel ; fee : part des loyers (l'agence
## prend 7 %) ; fill : remplissage en plus ; works : remise sur les travaux ; rounds : tournées complètes par mois ;
## loan : remise sur les frais de renégociation.
const PEOPLE: Array[Dictionary] = [
	{"id": "ines", "name": "Inès Carraz", "age": 27, "xp": 3, "wage": 900, "fee": 0.04, "fill": 0.0, "works": 0.0, "rounds": 1, "loan": 0.0,
		"job": "Débute après un BTS tourisme", "talent": "La moins chère", "bio": "Sérieuse et volontaire. Elle fait tout, une fois par mois, et apprend vite."},
	{"id": "hugo", "name": "Hugo Blanc", "age": 34, "xp": 9, "wage": 1500, "fee": 0.04, "fill": 0.06, "works": 0.0, "rounds": 2, "loan": 0.0,
		"job": "Ancien agent de location", "talent": "Remplit vos biens", "bio": "Il connaît les bons sites et répond aux voyageurs dans l'heure."},
	{"id": "jeanne", "name": "Jeanne Rochat", "age": 38, "xp": 14, "wage": 2400, "fee": 0.035, "fill": 0.10, "works": 0.05, "rounds": 4, "loan": 0.0,
		"job": "Ex-gouvernante générale d'hôtel", "talent": "Accueil quatre étoiles", "bio": "Avec elle, un studio se loue comme une chambre d'hôtel. Idéale dès que le parc grandit."},
	{"id": "nadia", "name": "Nadia Perrin", "age": 45, "xp": 18, "wage": 1800, "fee": 0.035, "fill": 0.02, "works": 0.18, "rounds": 2, "loan": 0.0,
		"job": "Ancienne conductrice de travaux", "talent": "Travaux moins chers", "bio": "Elle tutoie tous les artisans de la vallée et négocie chaque devis."},
	{"id": "thomas", "name": "Thomas Weiss", "age": 52, "xp": 24, "wage": 2000, "fee": 0.02, "fill": 0.0, "works": 0.05, "rounds": 2, "loan": 0.6,
		"job": "Ancien expert-comptable", "talent": "Frais au plus bas", "bio": "Il prend deux fois moins sur les loyers et fait plier la banque sur les frais de dossier."},
	{"id": "emile", "name": "Émile Favre", "age": 61, "xp": 35, "wage": 4200, "fee": 0.03, "fill": 0.13, "works": 0.12, "rounds": 4, "loan": 0.3,
		"job": "Trente ans chef concierge de palace", "talent": "Le meilleur partout", "bio": "Une légende de la vallée. Cher, mais les clients reviennent pour lui."},
]
const LEARN: float = 0.01          ## remplissage gagné par année passée chez vous
const LEARN_MAX: float = 0.04
const JOURNAL_MAX: int = 24
const REPAIR_UNDER: float = 58.0   ## sous cet état, un rafraîchissement est programmé
const ORDERS: Array[Dictionary] = [
	{"id": "rent", "name": "Louer les biens libres", "blurb": "Dès l'achat ou la livraison, dans le mode qui rapporte le plus."},
	{"id": "price", "name": "Mettre les loyers à jour", "blurb": "Au prix du marché chaque mois. Un bail en cours n'est jamais modifié."},
	{"id": "care", "name": "Entretenir et isoler", "blurb": "Peintures quand un bien fatigue, isolation des biens interdits à la location."},
	{"id": "loan", "name": "Renégocier les prêts", "blurb": "Quand les taux baissent assez pour rembourser les frais en deux ans."},
]


static func fresh() -> Dictionary:
	return {"on": false, "rent": true, "price": true, "care": true, "loan": true, "reserve": 100000, "log": [], "done": 0, "who": "", "since": 0}


static func load_state(d: Dictionary) -> Dictionary:
	var s: Dictionary = fresh()
	for k: String in ["on", "rent", "price", "care", "loan"]:
		s[k] = bool(d.get(k, s[k]))
	s["reserve"] = int(d.get("reserve", s["reserve"]))
	s["done"] = int(d.get("done", 0))
	s["since"] = int(d.get("since", 0))
	# Parties d'avant le choix : la personne en poste garde ses conditions, celles d'Inès.
	s["who"] = String(d.get("who", "ines" if bool(s["on"]) else ""))
	for e: Variant in (d.get("log", []) as Array):
		(s["log"] as Array).append({"day": int((e as Dictionary).get("day", 0)), "text": String((e as Dictionary).get("text", ""))})
	return s


## Biens confiés au majordome : tout ce qui est à vous, sauf les ventes, les commerces exploités et vos exceptions.
static func handles(g: Game, l: Lot) -> bool:
	return bool(g.butler.get("on", false)) and l.owner == 0 and not l.selling and not l.butler_off and l.rent_mode != "exploit" and l.venture == ""


static func person(id: String) -> Dictionary:
	for p: Dictionary in PEOPLE:
		if String(p["id"]) == id:
			return p
	return PEOPLE[0]


## La personne en poste (ou la dernière à l'avoir été).
static func current(g: Game) -> Dictionary:
	return person(String(g.butler.get("who", "")))


## Années passées à votre service.
static func years(g: Game) -> int:
	return maxi(0, int(float(g.day - int(g.butler.get("since", g.day))) / 360.0)) if bool(g.butler.get("on", false)) else 0


static func fee(g: Game) -> float:
	return float(current(g)["fee"])


## Remplissage en plus sur un bien confié : le métier de la personne, et ce qu'elle a appris chez vous.
static func fill(g: Game, l: Lot) -> float:
	if not handles(g, l):
		return 0.0
	return float(current(g)["fill"]) + minf(LEARN_MAX, LEARN * float(years(g)))


## Ce que la personne coûterait ou rapporterait par mois sur le parc actuel, estimation.
static func forecast(g: Game, p: Dictionary) -> Dictionary:
	var rent: int = 0
	var lease: int = 0
	for l: Lot in g.lots:
		if l.owner == 0 and not l.selling and not l.butler_off and l.rent_mode != "exploit" and l.venture == "" and l.rent_mode != "":
			if l.rent_mode == "annee":
				lease += g.est_month_rent(l)      # bail à l'année : rien à remplir en plus
			else:
				rent += g.est_month_rent(l)
	var now: float = float(current(g)["fill"]) + minf(LEARN_MAX, LEARN * float(years(g))) if bool(g.butler.get("on", false)) else 0.0
	var base: float = float(rent) / (1.0 + now)
	var gain: int = int(base * float(p["fill"]))
	var cut: int = int((base * (1.0 + float(p["fill"])) + float(lease)) * float(p["fee"]))
	return {"rent": int(base) + lease, "gain": gain, "cut": cut, "net": gain - cut - int(p["wage"])}


static func hire(g: Game, on: bool, who: String = "ines") -> void:
	var old: String = String(g.butler.get("who", ""))
	var was: bool = bool(g.butler.get("on", false))
	g.butler["on"] = on
	if on:
		g.butler["who"] = who
		if not was or old != who:
			g.butler["since"] = g.day
		g.flags["butler"] = true
		for l: Lot in g.lots:
			if handles(g, l):
				l.agency = false   # il remplace l'agence
		g.push_news("%s prend ses fonctions et s'occupe de vos locations." % String(current(g)["name"]), "good")
		round_trip(g)
	else:
		g.push_news("%s vous rend les clés : vos locations restent en place, à vous de les suivre." % String(current(g)["name"]), "info")
	g.changed.emit()


static func _note(g: Game, text: String) -> void:
	var log: Array = g.butler["log"]
	log.push_front({"day": g.day, "text": text})
	if log.size() > JOURNAL_MAX:
		log.pop_back()
	g.butler["done"] = int(g.butler["done"]) + 1


static func _name(g: Game, l: Lot) -> String:
	return "%s, %s" % [l.title(), g.building_of(l).name]


static func price_for(g: Game, l: Lot, mode: String) -> int:
	return g.fair_month(l) if mode == "annee" else g.fair_week(l, mode)


## Mode de location le plus rentable sur l'année au prix du marché.
static func best_mode(g: Game, l: Lot) -> String:
	var best: String = ""
	var bv: int = -1
	for m: String in g.rent_modes(l):
		var v: int = g.est_month_rent(l, m, price_for(g, l, m))
		if v > bv:
			bv = v
			best = m
	return best


## Tournée quotidienne : biens libres seulement (rapide). La tournée complète a lieu en début de mois.
static func step_day(g: Game) -> void:
	if not bool(g.butler.get("on", false)):
		return
	if bool(g.butler["rent"]):
		_rent_free(g)
	if g.day % maxi(1, int(float(Catalog.DAYS_PER_MONTH) / float(int(current(g)["rounds"])))) == 2:
		round_trip(g)


static func round_trip(g: Game) -> void:
	# Les travaux d'abord : un bien en mauvais état se rénove avant d'être reloué.
	if bool(g.butler["care"]):
		_care(g)
	if bool(g.butler["rent"]):
		_rent_free(g)
	if bool(g.butler["price"]):
		_prices(g)
	if bool(g.butler["loan"]):
		_loans(g)


static func _rent_free(g: Game) -> void:
	for l: Lot in g.lots:
		if not handles(g, l) or l.in_works() or l.rent_mode != "" or l.dpe >= 6:
			continue
		var m: String = best_mode(g, l)
		if m == "" or g.set_rent(l, m, price_for(g, l, m)) != "":
			continue
		_note(g, "Mis en location : %s, %s." % [_name(g, l), Game.mode_name(m).to_lower()])


static func _prices(g: Game) -> void:
	for l: Lot in g.lots:
		if not handles(g, l) or l.rent_mode == "" or l.in_works():
			continue
		if l.rent_mode == "annee" and l.tenant:
			continue   # un bail en cours ne se touche pas
		var m: String = best_mode(g, l)
		var now: int = g.est_month_rent(l)
		# Changer de formule n'en vaut la peine que pour un vrai gain.
		if m != l.rent_mode and g.est_month_rent(l, m, price_for(g, l, m)) > int(float(now) * 1.15) + 50:
			g.set_rent(l, m, price_for(g, l, m))
			_note(g, "Nouvelle formule : %s passe en %s." % [_name(g, l), Game.mode_name(m).to_lower()])
			continue
		var p: int = price_for(g, l, l.rent_mode)
		if absf(float(p) / maxf(1.0, float(l.rent_price)) - 1.0) < 0.02:
			continue
		var old: int = l.rent_price
		l.rent_price = p
		_note(g, "Loyer mis à jour : %s, %s au lieu de %s." % [_name(g, l), Catalog.money(p), Catalog.money(old)])


static func _care(g: Game) -> void:
	for l: Lot in g.lots:
		if not handles(g, l) or l.in_works() or (l.rent_mode == "annee" and l.tenant and l.dpe < 6):
			continue
		var wid: String = "energy" if l.dpe >= 6 else ("refresh" if l.condition < REPAIR_UNDER else "")
		if wid == "":
			continue
		var cost: int = g.works_cost(l, Catalog.work(wid), 1)
		var off: int = int(float(cost) * float(current(g)["works"]))
		cost -= off
		if g.cash - cost < int(g.butler["reserve"]):
			continue
		if g.start_works(l, wid, 1) == "":
			g.cash += off
			g.acc["works"] = int(g.acc["works"]) - off
			g.team.book_rental(g, off, 0)
			_note(g, "%s : %s, %s." % ["Isolation" if wid == "energy" else "Rafraîchissement", _name(g, l), Catalog.money(cost)])


static func _loans(g: Game) -> void:
	for l: Lot in g.lots:
		if not handles(g, l) or not g.can_renegotiate(l):
			continue
		var full: int = g.renegotiate_fee(l)
		var off: int = int(float(full) * float(current(g)["loan"]))
		var due: int = full - off
		var gain: float = float(l.loan_left) * (l.loan_rate - g.loan_rate(20)) / 100.0
		if gain * 2.0 < float(due) or g.cash - due < int(g.butler["reserve"]):
			continue
		if g.renegotiate(l) == "":
			g.cash += off
			g.acc["purchases"] = int(g.acc["purchases"]) - off
			g.team.book_rental(g, off, 0)
			_note(g, "Prêt renégocié : %s, environ %s d'intérêts en moins par an." % [_name(g, l), Catalog.money(int(gain))])


## Ce qui attend le joueur (affiché même sans majordome, pour montrer ce qu'il ferait).
static func todo(g: Game) -> Dictionary:
	var t: Dictionary = {"free": 0, "price": 0, "care": 0, "lots": 0}
	for l: Lot in g.lots:
		if l.owner != 0 or l.selling or l.venture != "" or l.butler_off or l.in_works():
			continue
		t["lots"] = int(t["lots"]) + 1
		if l.dpe >= 6 or l.condition < REPAIR_UNDER:
			t["care"] = int(t["care"]) + 1
		if l.rent_mode == "":
			t["free"] = int(t["free"]) + 1
		elif not (l.rent_mode == "annee" and l.tenant) and absf(float(price_for(g, l, l.rent_mode)) / maxf(1.0, float(l.rent_price)) - 1.0) >= 0.05:
			t["price"] = int(t["price"]) + 1
	return t


static func month_wage(g: Game) -> int:
	return int(current(g)["wage"]) if bool(g.butler.get("on", false)) else 0
