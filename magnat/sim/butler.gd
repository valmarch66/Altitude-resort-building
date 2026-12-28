class_name Butler
extends RefCounted
## Le majordome : gestionnaire de tout le parc locatif du joueur. Selon ses consignes, il loue les biens libres dans le
## mode le plus rentable, remet les prix au marché, entretient, rénove les passoires et renégocie les prêts.
## L'état est le dictionnaire Game.butler (clé de sauvegarde facultative) ; il ne touche jamais aux biens à vendre.

const WAGE: int = 900              ## salaire mensuel
const FEE: float = 0.04            ## intéressement sur les loyers des biens confiés (l'agence prend 7 %)
const JOURNAL_MAX: int = 24
const REPAIR_UNDER: float = 58.0   ## sous cet état, un rafraîchissement est programmé
const ORDERS: Array[Dictionary] = [
	{"id": "rent", "name": "Louer les biens libres", "blurb": "Dès l'achat ou la livraison, dans le mode qui rapporte le plus."},
	{"id": "price", "name": "Mettre les loyers à jour", "blurb": "Au prix du marché chaque mois. Un bail en cours n'est jamais modifié."},
	{"id": "care", "name": "Entretenir et isoler", "blurb": "Peintures quand un bien fatigue, isolation des biens interdits à la location."},
	{"id": "loan", "name": "Renégocier les prêts", "blurb": "Quand les taux baissent assez pour rembourser les frais en deux ans."},
]


static func fresh() -> Dictionary:
	return {"on": false, "rent": true, "price": true, "care": true, "loan": true, "reserve": 100000, "log": [], "done": 0}


static func load_state(d: Dictionary) -> Dictionary:
	var s: Dictionary = fresh()
	for k: String in ["on", "rent", "price", "care", "loan"]:
		s[k] = bool(d.get(k, s[k]))
	s["reserve"] = int(d.get("reserve", s["reserve"]))
	s["done"] = int(d.get("done", 0))
	for e: Variant in (d.get("log", []) as Array):
		(s["log"] as Array).append({"day": int((e as Dictionary).get("day", 0)), "text": String((e as Dictionary).get("text", ""))})
	return s


## Biens confiés au majordome : tout ce qui est à vous, sauf les ventes, les commerces exploités et vos exceptions.
static func handles(g: Game, l: Lot) -> bool:
	return bool(g.butler.get("on", false)) and l.owner == 0 and not l.selling and not l.butler_off and l.rent_mode != "exploit" and l.venture == ""


static func hire(g: Game, on: bool) -> void:
	g.butler["on"] = on
	if on:
		g.flags["butler"] = true
		for l: Lot in g.lots:
			if handles(g, l):
				l.agency = false   # il remplace l'agence
		g.push_news("Votre majordome prend ses fonctions : il s'occupe de vos locations.", "good")
		round_trip(g)
	else:
		g.push_news("Votre majordome vous rend les clés : vos locations restent en place, à vous de les suivre.", "info")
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
	if g.day % Catalog.DAYS_PER_MONTH == 2:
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
		if g.cash - cost < int(g.butler["reserve"]):
			continue
		if g.start_works(l, wid, 1) == "":
			_note(g, "%s : %s, %s." % ["Isolation" if wid == "energy" else "Rafraîchissement", _name(g, l), Catalog.money(cost)])


static func _loans(g: Game) -> void:
	for l: Lot in g.lots:
		if not handles(g, l) or not g.can_renegotiate(l):
			continue
		var fee: int = g.renegotiate_fee(l)
		var gain: float = float(l.loan_left) * (l.loan_rate - g.loan_rate(20)) / 100.0
		if gain * 2.0 < float(fee) or g.cash - fee < int(g.butler["reserve"]):
			continue
		if g.renegotiate(l) == "":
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
	return WAGE if bool(g.butler.get("on", false)) else 0
