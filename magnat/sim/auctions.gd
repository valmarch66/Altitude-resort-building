class_name Auctions
extends RefCounted
## Vente aux enchères en trois temps : annonce (visite, inscription), séance au tour par tour, résultat puis financement.
## L'état vit dans Game.auction (dictionnaire sauvegardé). Pendant la séance, seul act() fait avancer la vente : le temps est suspendu.
##
## stage : "annonce", "vente", "adjuge". leader : -1 personne, 0 joueur, i + 1 concurrent i. ins : concurrents présents.

const ANNOUNCE_DAYS: int = 8
const PAY_DAYS: int = 12
const VISIT_COST: int = 600
const FORFEIT: float = 0.05
const LOG_MAX: int = 12       ## ventes passées gardées
## Ce que la visite révèle : [identifiant, texte, effet].
const SECRETS: Array[Array] = [
	["toit", "Toiture à reprendre et humidité : l'état réel est bien en dessous de l'annonce.", "bad"],
	["froid", "Mal isolé : le diagnostic énergétique est mauvais.", "bad"],
	["vue", "Vue dégagée sur les sommets, que l'annonce oublie de citer.", "good"],
	["soigne", "Très bien entretenu : rien à refaire avant de louer.", "good"],
	["rien", "Conforme à l'annonce, sans mauvaise surprise.", ""]]


static func secret(id: String) -> Array:
	for s: Array in SECRETS:
		if String(s[0]) == id:
			return s
	return SECRETS[4]


static func lot(g: Game) -> Lot:
	return g.lot(int(g.auction["lot"])) if not g.auction.is_empty() else null


static func stage(g: Game) -> String:
	return String(g.auction.get("stage", ""))


# ---- Étape 1 : annonce ----------------------------------------------------------------------------

static func open(g: Game, l: Lot) -> void:
	var before: int = g.value_of(l)
	var pick: String = String(SECRETS[g.rng.range_int(0, SECRETS.size() - 1)][0])
	match pick:
		"toit":
			l.condition = maxf(12.0, l.condition - 34.0)
		"froid":
			l.dpe = maxi(l.dpe, 5)
		"vue":
			l.quality *= 1.08
		"soigne":
			l.condition = maxf(l.condition, 90.0)
	var v: int = g.value_of(l)
	if absi(v - before) < int(float(before) * 0.01):
		pick = "rien"
	var step: int = maxi(1000, int(round(float(v) * 0.022 / 1000.0)) * 1000)
	var start: int = int(round(float(v) * g.rng.range_float(0.52, 0.62) / 1000.0)) * 1000
	var blur: float = g.rng.range_float(-0.04, 0.04)
	l.listed = false
	g.auction = {"stage": "annonce", "lot": l.id, "start": start, "bid": start, "step": step, "leader": -1, "end_day": g.day + ANNOUNCE_DAYS,
		"low": int(float(before) * (0.88 + blur) / 1000.0) * 1000, "high": int(float(before) * (1.10 + blur) / 1000.0) * 1000,
		"secret": pick, "visited": false, "attend": false, "bluffed": false, "ins": [], "caps": {}, "say": {}, "log": [], "late": false}
	_seat(g, l, v)
	g.push_news("Vente aux enchères le %s : %s, %s. Mise à prix %s." % [day_label(g, ANNOUNCE_DAYS), l.title(), g.building_of(l).name, Catalog.money(start)], "deal")


static func day_label(g: Game, ahead: int) -> String:
	return "dans %s" % Catalog.days(ahead) if ahead > 0 else "aujourd'hui"


## Les concurrents qui viennent et leur plafond secret, selon leurs goûts, leur caisse, leur humeur et la difficulté.
static func _seat(g: Game, l: Lot, v: int) -> void:
	var lv: int = g.rivals.level
	var list: Array[Array] = []
	for i: int in Rivals.total(g):
		if not g.rivals.active(g, i) or g.rivals.trouble[i] > 0 or l.owner == i + 1 or g.empire.at_peace(i) or g.markets.stake(i) >= Markets.BLOCK:
			continue
		var like: bool = likes(i, l)
		var k: float = g.rng.range_float(0.70, 0.94) + (0.08 if like else -0.03) + [-0.07, 0.0, 0.05][lv]
		if g.rivals.mood[i] < 30:
			k += 0.04
		elif g.rivals.mood[i] >= 70:
			k -= 0.05
		var cap: int = mini(int(float(v) * k), int(float(g.rival_cash[i]) * 0.8))
		if cap > int(g.auction["start"]):
			list.append([i, cap, float(cap) + (float(v) * 0.15 if like else 0.0)])
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) > float(b[2]))
	for n: int in mini(list.size(), [2, 3, 4][lv]):
		(g.auction["ins"] as Array).append(int(list[n][0]))
		(g.auction["caps"] as Dictionary)[str(list[n][0])] = int(list[n][1])


static func likes(i: int, l: Lot) -> bool:
	match String(Catalog.RIVALS[i]["taste"]):
		"luxe":
			return l.standing >= 4 or l.kind in ["chalet_luxe", "penthouse", "chalet"]
		"deal":
			return l.condition < 60.0
		"yield":
			return l.kind in ["studio", "t2", "t3", "commerce", "garage", "parking"]
		"firm":
			return l.kind in ["commerce", "venue"]
		"local":
			return l.kind in ["ferme", "chalet", "duplex"]
	return l.standing <= 3


static func visit(g: Game) -> String:
	if stage(g) != "annonce" or bool(g.auction["visited"]):
		return ""
	if g.cash < VISIT_COST:
		return "Il vous manque %s." % Catalog.money(VISIT_COST - g.cash)
	g.cash -= VISIT_COST
	g.acc["purchases"] = int(g.acc["purchases"]) + VISIT_COST
	g.auction["visited"] = true
	g.changed.emit()
	return ""


static func attend(g: Game, on: bool) -> void:
	if stage(g) == "annonce":
		g.auction["attend"] = on
		g.changed.emit()


## Valeur de référence pour le joueur : la vraie après une visite, sinon le milieu de l'estimation.
static func worth_guess(g: Game) -> int:
	if g.auction.is_empty():
		return 0
	if bool(g.auction["visited"]):
		return g.value_of(lot(g))
	return (int(g.auction["low"]) + int(g.auction["high"])) / 2


## Prix maximum conseillé : la valeur vérifiée après visite, 5 % sous l'estimation sinon, jamais au-delà des moyens. 0 : hors de portée.
## Mesuré par tools/balance_auction_tip.gd : en Normal, 63 ventes gagnées sur 80 avec visite (jamais trop payé), 35 sans.
static func suggest(g: Game) -> int:
	var most: int = limit(g)
	if most <= 0:
		return 0
	var want: int = int(round(float(worth_guess(g)) * (1.0 if bool(g.auction["visited"]) else 0.95) / 1000.0)) * 1000
	return mini(most, maxi(int(g.auction["start"]), want))


## Maximum choisi par le joueur, ou le conseil s'il n'a rien fixé.
static func my_max(g: Game) -> int:
	return int(g.auction["max"]) if g.auction.has("max") else suggest(g)


## Fixe le maximum et inscrit d'office le joueur.
static func set_max(g: Game, amount: int) -> void:
	if g.auction.is_empty():
		return
	g.auction["max"] = maxi(int(g.auction["start"]), amount)
	attend(g, true)


## « Enchérir pour moi » peut-il encore monter d'un cran sans dépasser le maximum ?
static func can_auto(g: Game) -> bool:
	return stage(g) == "vente" and int(g.auction["leader"]) != 0 and next_bid(g) <= my_max(g) and can_pay(g, next_bid(g)) >= 0.0


## Le joueur rejoint la salle : la séance commence.
static func enter(g: Game) -> void:
	if stage(g) != "annonce":
		return
	g.auction["attend"] = true
	if not g.auction.has("max"):
		g.auction["max"] = suggest(g)
	g.auction["stage"] = "vente"
	g.auction["opened"] = g.day
	g.auction["say"] = {"m": "Mise à prix : %s. Qui commence ?" % Catalog.money(int(g.auction["start"]))}
	g.changed.emit()


# ---- Étape 2 : la séance --------------------------------------------------------------------------

static func next_bid(g: Game, steps: int = 1) -> int:
	if g.auction.is_empty():
		return 0
	if int(g.auction["leader"]) < 0:
		return int(g.auction["bid"]) + int(g.auction["step"]) * (steps - 1)
	return int(g.auction["bid"]) + int(g.auction["step"]) * steps


## La banque ou la caisse suivent-elles jusqu'à ce montant ? Renvoie l'apport possible le plus faible, ou -1.
static func can_pay(g: Game, amount: int) -> float:
	var l: Lot = lot(g)
	for d: float in [0.2, 0.35, 0.5, 1.0]:
		if bool(g.quote(l, amount, d, 25)["ok"]):
			return d
	return -1.0


## Plus haute enchère que le joueur peut payer (les frais de notaire comptent).
static func limit(g: Game) -> int:
	var hi: int = next_bid(g)
	if can_pay(g, hi) < 0.0:
		return 0
	for n: int in 80:
		var up: int = hi + int(g.auction["step"])
		if can_pay(g, up) < 0.0:
			break
		hi = up
	return hi


static func _log(g: Game, who: int, amount: int) -> void:
	var e: Array = g.auction["log"] as Array
	e.push_front({"who": who, "amount": amount})
	if e.size() > 8:
		e.pop_back()


static func _name(who: int) -> String:
	return "Vous" if who == 0 else String(Catalog.RIVALS[who - 1]["name"])


## Une décision du joueur : "bid", "raise" (trois crans), "bluff" (une fois), "pass" (laisser courir), "leave".
static func act(g: Game, what: String) -> String:
	if stage(g) != "vente":
		return "La séance n'est pas ouverte."
	var a: Dictionary = g.auction
	var steps: int = 3 if what == "raise" else 1
	if what in ["bid", "raise", "bluff"]:
		if int(a["leader"]) == 0:
			return "Vous menez déjà."
		if what == "bluff" and bool(a["bluffed"]):
			return "Votre coup d'éclat est déjà passé."
		var amount: int = next_bid(g, steps)
		if can_pay(g, amount) < 0.0:
			return "Au-delà de vos moyens : ni la caisse ni la banque ne suivent à %s." % Catalog.money(amount)
		a["bid"] = amount
		a["leader"] = 0
		a["say"] = {"m": "%s, à vous !" % Catalog.money(amount)}
		_log(g, 0, amount)
		if what == "raise":
			_scare(g, amount)
		elif what == "bluff":
			_bluff(g)
		_answer(g, 0)
	elif what == "pass":
		if int(a["leader"]) == 0:
			return "Vous menez."
		a["say"] = {}
		_answer(g, int(a["leader"]))
	elif what == "leave":
		if int(a["leader"]) == 0:
			return "Vous menez : une enchère portée vous engage."
		a["left"] = true
		for n: int in 60:
			if stage(g) != "vente":
				break
			_answer(g, int(a["leader"]))
	g.changed.emit()
	return ""


## Un saut de trois crans décourage ceux qui étaient déjà proches de leur plafond.
static func _scare(g: Game, amount: int) -> void:
	for i: Variant in (g.auction["ins"] as Array).duplicate():
		var cap: int = int((g.auction["caps"] as Dictionary)[str(i)])
		if cap < int(float(amount) * 1.07) and g.rng.next_float() < 0.55:
			_out(g, int(i), "Trop raide pour moi.")


static func _bluff(g: Game) -> void:
	g.auction["bluffed"] = true
	for i: Variant in (g.auction["ins"] as Array).duplicate():
		var k: int = int(i)
		g.rivals.shift(k, -4)
		if g.rng.next_float() < (1.0 - float(Catalog.RIVALS[k]["nerve"])) * 0.75:
			_out(g, k, "Gardez-le, j'ai mieux à faire.")
		else:
			(g.auction["caps"] as Dictionary)[str(k)] = int(float(int((g.auction["caps"] as Dictionary)[str(k)])) * 1.035)
			(g.auction["say"] as Dictionary)[str(k)] = "Vous ne m'impressionnez pas."


static func _out(g: Game, i: int, words: String) -> void:
	(g.auction["ins"] as Array).erase(i)
	(g.auction["say"] as Dictionary)[str(i)] = words


## Réponse de la salle : ceux qui n'ont plus les moyens sortent, un autre surenchérit, sinon le marteau tombe.
static func _answer(g: Game, leader: int) -> void:
	var a: Dictionary = g.auction
	var nxt: int = next_bid(g)
	var able: Array[int] = []
	for v: Variant in (a["ins"] as Array).duplicate():
		var i: int = int(v)
		if leader == i + 1:
			continue
		if int((a["caps"] as Dictionary)[str(i)]) < nxt:
			_out(g, i, ["Je m'arrête là.", "Trop cher pour moi.", "Je passe la main."][i % 3])
		else:
			able.append(i)
	if able.is_empty():
		_hammer(g)
		return
	var pick: int = able[g.rng.range_int(0, able.size() - 1)]
	var cap: int = int((a["caps"] as Dictionary)[str(pick)])
	var jump: bool = int(a["leader"]) >= 0 and float(Catalog.RIVALS[pick]["nerve"]) > 0.6 and cap > nxt + int(a["step"]) * 5 and g.rng.next_float() < 0.35
	var amount: int = next_bid(g, 2) if jump else nxt
	a["bid"] = amount
	a["leader"] = pick + 1
	(a["say"] as Dictionary)[str(pick)] = "%s !" % Catalog.money(amount)
	(a["say"] as Dictionary)["m"] = "%s chez %s." % [Catalog.money(amount), String(Catalog.RIVALS[pick]["name"])]
	_log(g, pick + 1, amount)


# ---- Étape 3 : adjudication et paiement -------------------------------------------------------------

static func _hammer(g: Game) -> void:
	var a: Dictionary = g.auction
	var l: Lot = lot(g)
	var who: int = int(a["leader"])
	var price: int = int(a["bid"])
	a["stage"] = "adjuge"
	a["value"] = g.value_of(l)
	a["end_day"] = g.day + PAY_DAYS
	g.auction_log.push_front({"day": g.day, "name": "%s, %s" % [l.title(), g.building_of(l).name], "price": price, "value": int(a["value"]), "who": who, "in": bool(a["attend"])})
	if g.auction_log.size() > LOG_MAX:
		g.auction_log.resize(LOG_MAX)
	if who < 0:
		(a["say"] as Dictionary)["m"] = "Pas d'acquéreur, le lot est retiré."
		g.push_news("Enchères sans preneur : %s retourne chez son propriétaire." % l.title(), "info")
	elif who == 0:
		(a["say"] as Dictionary)["m"] = "Une fois, deux fois... adjugé à vous !"
		for v: Variant in (a["caps"] as Dictionary):
			g.rivals.shift(int(String(v)), -2)
		g.push_news("Adjugé à vous pour %s : %s, %s. Reste à choisir le financement." % [Catalog.money(price), l.title(), g.building_of(l).name], "goal")
	else:
		(a["say"] as Dictionary)["m"] = "Une fois, deux fois... adjugé à %s." % _name(who)
		g.rival_cash[who - 1] -= price
		if l.owner > 0:
			g.rival_cash[l.owner - 1] += price
		l.owner = who
		g.push_news("Adjugé à %s pour %s : %s, %s." % [_name(who), Catalog.money(price), l.title(), g.building_of(l).name], "rival")


static func won(g: Game) -> bool:
	return stage(g) == "adjuge" and int(g.auction["leader"]) == 0


static func pay(g: Game, down: float, years: int) -> String:
	if not won(g):
		return "Rien à payer."
	var l: Lot = lot(g)
	l.listed = true
	var err: String = g.buy(l, int(g.auction["bid"]), down, years)
	if err != "":
		l.listed = false
		return err
	g.flags["auction_won"] = true
	g.auction = {}
	g._check_objectives()
	g.changed.emit()
	return ""


## Fermer le résultat quand un autre l'emporte (ou personne).
static func close(g: Game) -> void:
	if stage(g) == "adjuge" and not won(g):
		g.auction = {}
		g.changed.emit()


# ---- Le calendrier ----------------------------------------------------------------------------------

static func step_day(g: Game) -> void:
	if g.auction.is_empty():
		if g.day >= g.next_auction_day:
			g.next_auction_day = g.day + g.rng.range_int(38, 64)
			var l: Lot = _choose(g)
			if l != null:
				open(g, l)
		return
	_migrate(g)
	match stage(g):
		"annonce":
			if g.day < int(g.auction["end_day"]):
				if g.day == int(g.auction["end_day"]) - 2 and not bool(g.auction["attend"]):
					g.push_news("Vente aux enchères dans deux jours : %s. Page Marché pour participer." % lot(g).title(), "deal")
				return
			if bool(g.auction["attend"]):
				# On vous attend : la vente ne commence pas sans vous, sauf si vous ne venez jamais.
				g.auction["late"] = true
				if g.day >= int(g.auction["end_day"]) + 20:
					_without_you(g)
			else:
				_without_you(g)
		"vente":
			if g.day >= int(g.auction.get("opened", g.day)) + 20:   # partie laissée ouverte très longtemps
				if int(g.auction["leader"]) == 0:
					_answer(g, 0)
				else:
					act(g, "leave")
		"adjuge":
			if not won(g):
				g.auction = {}
			elif g.day >= int(g.auction["end_day"]):
				_overdue(g)


static func _without_you(g: Game) -> void:
	g.auction["stage"] = "vente"
	g.auction["opened"] = g.day
	act(g, "leave")
	g.auction = {}


## Délai de paiement dépassé : on tente de financer pour vous, sinon le lot est perdu avec une pénalité.
static func _overdue(g: Game) -> void:
	for d: float in [0.2, 0.35, 0.5, 1.0]:
		if pay(g, d, 20) == "":
			return
	var fine: int = int(float(int(g.auction["bid"])) * FORFEIT)
	g.cash -= fine
	g.acc["purchases"] = int(g.acc["purchases"]) + fine
	g.push_news("Vente aux enchères non payée : le lot est perdu, pénalité %s." % Catalog.money(fine), "bad")
	g.auction = {}


## Trois fois sur quatre, un bien que le joueur peut vraiment s'offrir.
static func _choose(g: Game) -> Lot:
	var pool: Array[Lot] = []
	var near: Array[Lot] = []
	for l: Lot in g.lots:
		if l.owner >= 0 or l.listed or l.kind == "hotel" or l.social:
			continue
		pool.append(l)
		if bool(g.quote(l, int(float(g.value_of(l)) * 0.8), 0.35, 25)["ok"]):
			near.append(l)
	if pool.is_empty():
		return null
	if near.is_empty() or g.rng.next_float() > 0.78:
		near = pool
	# Parmi les possibles, plutôt un bien qui compte dans le patrimoine du joueur.
	near.sort_custom(func(a: Lot, b: Lot) -> bool: return g.value_of(a) > g.value_of(b))
	return near[g.rng.range_int(0, maxi(0, int(float(near.size()) * 0.6) - 1))]


## Vente commencée avec l'ancienne règle (dix jours, sans séance) : elle redevient une annonce.
static func _migrate(g: Game) -> void:
	if g.auction.has("stage"):
		return
	var l: Lot = g.lot(int(g.auction.get("lot", -1)))
	var left: int = maxi(1, int(g.auction.get("end_day", g.day + 5)) - g.day)
	var mine: bool = int(g.auction.get("leader", -1)) == 0
	g.auction = {}
	if l == null or l.owner >= 0:
		return
	open(g, l)
	g.auction["end_day"] = g.day + left
	g.auction["attend"] = mine
