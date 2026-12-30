extends RefCounted
## Concurrents du Hameau et ventes aux enchères en trois temps.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game(seed_value: int = 5) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(seed_value)
	return g


func _sale(g: Game) -> Lot:
	for l: Lot in g.lots:
		if l.owner < 0 and not l.listed and l.kind != "hotel":
			Auctions.open(g, l)
			return l
	return null


func test_announce_and_visit() -> void:
	var g: Game = _game()
	var l: Lot = _sale(g)
	check(Auctions.stage(g) == "annonce" and int(g.auction["low"]) < int(g.auction["high"]), "une fourchette d'estimation")
	check(int(g.auction["start"]) < g.value_of(l), "mise à prix sous la valeur")
	check((g.auction["ins"] as Array).size() <= 3, "trois concurrents au plus en normal")
	var cash: int = g.cash
	check(Auctions.visit(g) == "" and g.cash == cash - Auctions.VISIT_COST, "visite payée une fois")
	Auctions.visit(g)
	check(g.cash == cash - Auctions.VISIT_COST, "pas deux fois")


func test_player_wins_then_pays() -> void:
	var g: Game = _game()
	var l: Lot = _sale(g)
	Auctions.enter(g)
	g.auction["ins"] = [0]
	g.auction["caps"] = {"0": 0}
	var cash: int = g.cash
	check(Auctions.act(g, "bid") == "", "enchère acceptée")
	check(Auctions.won(g) and l.owner < 0 and g.cash == cash, "adjugé, rien n'est encore payé")
	check(Auctions.pay(g, 0.35, 20) == "" and l.owner == 0, "acte signé")
	check(g.auction.is_empty() and g.cash < cash, "vente close et payée")


func test_maximum_and_log() -> void:
	var g: Game = _game()
	_sale(g)
	g.cash = 900000
	var tip: int = Auctions.suggest(g)
	check(tip >= int(g.auction["start"]) and tip < Auctions.worth_guess(g), "conseil entre la mise à prix et la valeur")
	Auctions.set_max(g, tip)
	check(bool(g.auction["attend"]) and Auctions.my_max(g) == tip, "fixer son maximum inscrit d'office")
	g.auction["ins"] = [0]
	g.auction["caps"] = {"0": 90000000}
	Auctions.enter(g)
	var n: int = 0
	while Auctions.can_auto(g) and n < 200:
		Auctions.act(g, "bid")
		n += 1
	check(n > 0 and n < 200 and Auctions.stage(g) == "vente", "l'enchère automatique s'arrête seule")
	check(int(g.auction["leader"]) == 1, "sans dépasser le maximum")
	for e: Variant in (g.auction["log"] as Array):
		check(int((e as Dictionary)["who"]) != 0 or int((e as Dictionary)["amount"]) <= tip, "aucune enchère au-delà")
	Auctions.act(g, "leave")
	check(g.auction_log.size() == 1 and int(g.auction_log[0]["who"]) == 1, "vente au registre")
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary) and g2.auction_log.size() == 1, "registre relu")
	var old: Dictionary = g.to_dict()
	old.erase("auction_log")
	check(Game.new().from_dict(JSON.parse_string(JSON.stringify(old)) as Dictionary), "partie sans registre relue")


func test_time_is_suspended() -> void:
	var g: Game = _game()
	_sale(g)
	Auctions.attend(g, true)
	for i: int in 14:
		g.step_day()
	check(Auctions.stage(g) == "annonce" and bool(g.auction["late"]), "la vente attend le joueur inscrit")
	Auctions.enter(g)
	var bid: int = int(g.auction["bid"])
	for i2: int in 5:
		g.step_day()
	check(Auctions.stage(g) == "vente" and int(g.auction["bid"]) == bid, "rien ne bouge sans décision")


func test_rivals_stop_at_their_limit() -> void:
	for sd: int in 12:
		var g: Game = _game(100 + sd)
		var l: Lot = _sale(g)
		var caps: Dictionary = (g.auction["caps"] as Dictionary).duplicate()
		var top: int = int(g.auction["start"])
		for k: Variant in caps:
			top = maxi(top, int(caps[k]))
		Auctions.enter(g)
		Auctions.act(g, "leave")
		check(Auctions.stage(g) == "adjuge", "la séance se termine")
		check(int(g.auction["bid"]) <= top, "personne ne dépasse son plafond")
		check(l.owner > 0 or caps.is_empty(), "un concurrent l'emporte sans vous")


func test_bluff_once() -> void:
	var g: Game = _game()
	_sale(g)
	g.auction["ins"] = [0, 1]
	g.auction["caps"] = {"0": 9000000, "1": 9000000}
	g.rival_cash[0] = 20000000
	Auctions.enter(g)
	var m: int = g.rivals.mood[0]
	check(Auctions.act(g, "bluff") == "", "intimidation jouée")
	check(g.rivals.mood[0] < m, "elle vexe")
	if Auctions.stage(g) == "vente":
		check(Auctions.act(g, "bluff") != "", "une seule fois par vente")


func test_unpaid_lot_is_handled() -> void:
	var g: Game = _game()
	var l: Lot = _sale(g)
	g.auction["ins"] = []
	g.auction["caps"] = {}
	Auctions.enter(g)
	Auctions.act(g, "bid")
	g.cash = 0
	for i: int in Auctions.PAY_DAYS + 1:
		g.step_day()
	check(g.auction.is_empty() and l.owner != 0, "lot perdu faute de paiement")


func test_old_auction_is_migrated() -> void:
	var g: Game = _game()
	var l: Lot = null
	for x: Lot in g.lots:
		if x.owner < 0 and not x.listed:
			l = x
			break
	g.auction = {"lot": l.id, "start": 50000, "bid": 60000, "step": 2000, "leader": 0, "end_day": g.day + 5, "caps": [1, 2, 3], "log": [], "down": 0.2, "years": 20}
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary), "relue")
	g2.step_day()
	check(Auctions.stage(g2) == "annonce" and bool(g2.auction["attend"]), "l'ancienne vente redevient une annonce")


func test_rivals_live_and_leave_room() -> void:
	var g: Game = _game(8)
	g.rivals.level = 2
	g.city.tier = 2
	for m: int in 24:
		for d: int in 30:
			g.step_day()
		check(g.rivals.lands.size() <= 6, "terrains réservés limités")
		for l: Dictionary in g.rivals.lands:
			check(g.city.owner[int(l["p"])] == int(l["who"]), "parcelle et réservation d'accord")
	var own: int = 0
	for i: int in 6:
		own += g.rival_count(i) + g.rivals.sites_of(g, i) + g.rivals.lands_of(i).size()
		check(g.rival_cash[i] >= 0, "pas de caisse négative (%s %d)" % [Catalog.RIVALS[i]["name"], g.rival_cash[i]])
	check(own > 0, "ils possèdent quelque chose (%d)" % own)
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary), "relue")
	check(g2.rivals.lands.size() == g.rivals.lands.size() and g2.rivals.level == 2 and g2.net_worth() == g.net_worth(), "concurrents conservés")


func test_partnership_and_land() -> void:
	var g: Game = _game()
	g.cash = 2000000
	g.rivals.offers = [{"kind": "copro", "who": 3, "until": g.day + 40, "put": 200000, "months": 2}] as Array[Dictionary]
	var w: int = g.net_worth()
	check(g.rivals.accept(g, 0) == "" and g.cash == 1800000, "mise versée")
	check(g.net_worth() == w, "la mise reste dans le patrimoine")
	g.rivals.deals[0]["chance"] = 1.0
	g.rivals._step_deals(g)
	g.rivals._step_deals(g)
	check(g.cash > 2000000 and g.rivals.deals.is_empty(), "retour avec gain")
	g.rivals.mood[3] = 50
	g.rival_cash[3] = 5000000
	g.rivals._grab_land(g, 3)
	check(g.rivals.lands.size() == 1, "un terrain réservé")
	if not g.rivals.lands.is_empty():
		var d: Dictionary = g.rivals.lands[0]
		check(g.city.can_buy(int(d["p"])) != "", "plus à vendre par la commune")
		check(g.rivals.buy_land(g, d) == "" and g.city.owner[int(d["p"])] == City.PLAYER, "racheté au concurrent")


func test_takeover() -> void:
	var g: Game = _game()
	g.cash = 6000000
	var n: int = 0
	for l: Lot in g.lots:
		if l.owner < 0 and n < 4 and l.kind != "hotel":
			l.owner = 2
			n += 1
	g.rivals.trouble[1] = 5
	var price: int = g.rivals.takeover_price(g, 1)
	var w: int = g.net_worth()
	check(g.rivals.takeover(g, 1) == "", "groupe racheté")
	check(g.my_lots().size() == n and g.rivals.gone[1], "ses biens sont à vous")
	check(g.cash == 6000000 - price and g.net_worth() > w, "au rabais")
	check(g.rivals.takeover(g, 1) != "", "une seule fois")
