extends RefCounted
## Simulation : marché, achat à crédit, location, travaux, revente, programme neuf, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	var g: Game = Game.new()
	g.new_game(7)
	return g


func _starter(g: Game) -> Lot:
	for l: Lot in g.listings():
		if l.kind == "studio" and g.building_of(l).district == "centre":
			return l
	return null


func test_new_game_has_listings_and_plots() -> void:
	var g: Game = _game()
	check(g.lots.size() > 50, "assez de lots (%d)" % g.lots.size())
	check(g.listings().size() >= 6, "des annonces au départ")
	check(g.plot_listings().size() >= 3, "des terrains à vendre")
	check(_starter(g) != null, "un studio au centre à vendre")


func test_starter_studio_is_affordable() -> void:
	var g: Game = _game()
	var l: Lot = _starter(g)
	var q: Dictionary = g.quote(l, l.ask, 0.15, 20)
	check(bool(q["ok"]), "studio finançable au départ : " + String(q["reason"]))


func test_buy_rent_month_cycle() -> void:
	var g: Game = _game()
	var l: Lot = _starter(g)
	check(g.buy(l, l.ask, 0.15, 20) == "", "achat")
	check(l.owner == 0 and l.loan_left > 0, "prêt en cours")
	check(g.set_rent(l, "saison", g.fair_week(l)) == "", "location")
	for i: int in 70:
		g.step_day()
	check(not g.last_report.is_empty(), "bilan mensuel")
	check(g.objective >= 2, "objectifs avancent (%d)" % g.objective)


func test_offer_logic() -> void:
	var g: Game = _game()
	var l: Lot = g.listings()[0]
	var r: Dictionary = g.make_offer(l, int(float(l.ask) * 0.5))
	check(String(r["result"]) == "refused", "offre à 50 % refusée")
	var r2: Dictionary = g.make_offer(l, l.ask)
	check(String(r2["result"]) == "accepted", "offre au prix accepté")


func test_works_raise_value() -> void:
	var g: Game = _game()
	var l: Lot = _starter(g)
	g.cash = 2000000
	g.buy(l, l.ask, 1.0, 20)
	var before: int = g.value_of(l)
	check(g.start_works(l, "full", 1) == "", "travaux lancés")
	for i: int in 90:
		g.step_day()
	check(not l.in_works(), "travaux finis")
	check(g.value_of(l) > before, "valeur en hausse après rénovation")


func test_program_delivers_lots() -> void:
	var g: Game = _game()
	g.cash = 9000000
	g.mairie = 100.0
	var p: Building = g.plot_listings()[0]
	check(g.buy_plot(p) == "", "terrain acheté")
	check(g.start_program(p, "chalet", 4) == "", "permis déposé")
	var n0: int = g.lots.size()
	for i: int in 400:
		g.step_day()
		if p.phase == "" and p.kind == "plot":
			g.start_program(p, "chalet", 4)
	check(p.phase == "done", "programme livré (phase %s)" % p.phase)
	check(g.lots.size() == n0 + 1, "un lot neuf")


func test_save_roundtrip() -> void:
	var g: Game = _game()
	var l: Lot = _starter(g)
	g.buy(l, l.ask, 0.2, 20)
	for i: int in 40:
		g.step_day()
	var text: String = JSON.stringify(g.to_dict())
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(text) as Dictionary), "chargement")
	check(g2.cash == g.cash and g2.day == g.day, "trésorerie et date conservées")
	check(g2.net_worth() == g.net_worth(), "patrimoine identique")
	g.step_day()
	g2.step_day()
	check(g2.cash == g.cash, "même suite après chargement (déterminisme)")


func _auction_target(g: Game) -> Lot:
	for l: Lot in g.lots:
		if l.owner < 0 and not l.listed and l.kind == "studio":
			return l
	return null


func test_auction_player_wins() -> void:
	var g: Game = _game()
	var l: Lot = _auction_target(g)
	g.start_auction(l)
	g.auction["caps"] = [0, 0, 0]
	check(g.place_bid(0.2, 20) == "", "enchère acceptée")
	check(int(g.auction["leader"]) == 0, "joueur en tête")
	for i: int in 12:
		g.step_day()
	check(l.owner == 0, "lot adjugé au joueur")
	check(g.auction.is_empty(), "vente close")


func test_auction_rival_outbids() -> void:
	var g: Game = _game()
	var l: Lot = _auction_target(g)
	g.start_auction(l)
	var v: int = g.value_of(l)
	g.auction["caps"] = [v, v, v]
	check(g.place_bid(0.2, 20) == "", "première enchère")
	for i: int in 30:
		g.step_day()
		if g.auction.is_empty():
			break
	check(l.owner > 0, "un rival remporte la vente (propriétaire %d)" % l.owner)
	var text: String = JSON.stringify(g.to_dict())
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(text) as Dictionary), "sauvegarde relue")


func test_split_creates_twin_lot() -> void:
	var g: Game = _game()
	g.cash = 5000000
	var l: Lot = null
	for x: Lot in g.lots:
		if x.kind in ["t3", "duplex", "ferme"] and x.surface >= 60:
			l = x
			break
	l.listed = true
	l.ask = g.value_of(l)
	check(g.buy(l, l.ask, 1.0, 20) == "", "achat comptant")
	var n0: int = g.lots.size()
	var s0: int = l.surface
	var v0: int = g.value_of(l)
	check(g.start_works(l, "split", 1) == "", "division lancée")
	for i: int in 120:
		g.step_day()
	check(g.lots.size() == n0 + 1, "un lot de plus")
	var twin: Lot = g.lots[n0]
	check(twin.owner == 0 and l.surface + twin.surface >= s0 - 1, "surfaces conservées")
	check(g.building_of(l).lots.has(twin.id), "lot rattaché au bâtiment")
	check(g.value_of(l) + g.value_of(twin) > v0, "valeur totale en hausse")


func test_renegotiate_and_repay() -> void:
	var g: Game = _game()
	var l: Lot = _starter(g)
	check(g.buy(l, l.ask, 0.2, 20) == "", "achat à crédit")
	l.loan_rate = g.loan_rate(20) + 1.5
	var m0: int = l.loan_monthly
	check(g.can_renegotiate(l), "renégociation proposée")
	g.cash = 1000000
	check(g.renegotiate(l) == "", "renégocié")
	check(l.loan_rate < g.loan_rate(20) + 0.01 and not g.can_renegotiate(l), "taux du marché appliqué")
	check(g.repay_loan(l) == "" and l.loan_left == 0 and l.loan_monthly == 0, "prêt soldé")
	check(m0 > 0, "mensualité initiale")


## Une sauvegarde de la toute première version (sans les clés ajoutées ensuite) doit toujours se charger.
func test_old_save_still_loads() -> void:
	var g: Game = _game()
	var l: Lot = _starter(g)
	g.buy(l, l.ask, 0.2, 20)
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	d.erase("auction")
	d.erase("next_auction_day")
	d.erase("markets")
	(d["flags"] as Dictionary).erase("content2")
	(d["acc"] as Dictionary).erase("ventures")
	(d["acc"] as Dictionary).erase("invest")
	for ld: Variant in (d["lots"] as Array):
		for k: String in ["review", "review_by", "extended", "agency", "social", "venture", "v_gamme", "v_staff", "v_level",
				"v_profit", "v_revenue"]:
			(ld as Dictionary).erase(k)
	for bd: Variant in (d["buildings"] as Array):
		(bd as Dictionary).erase("restored")
	var g2: Game = Game.new()
	check(g2.from_dict(d), "ancienne sauvegarde chargée")
	check(g2.lot(l.id).owner == 0 and g2.cash == g.cash, "biens et trésorerie conservés")
	check(g2.buildings.size() == g.buildings.size(), "pas de bâtiments en double")
	check(g2.markets.value() == 0, "placements vides par défaut")
	for i: int in 60:
		g2.step_day()
	check(g2.day == g.day + 60, "la partie continue")


func test_hotel_operation() -> void:
	var g: Game = _game()
	var h: Lot = null
	for l: Lot in g.lots:
		if l.kind == "hotel":
			h = l
			break
	check(h != null, "un hôtel existe")
	h.owner = 0
	check(g.rent_modes(h).has("hotel"), "mode exploitation proposé")
	check(g.set_rent(h, "hotel", g.fair_week(h, "hotel")) == "", "exploitation lancée")
	var c0: int = g.cash
	for i: int in 90:
		g.step_day()
	check(int(g.stats.get("bought", 0)) == 0 and g.cash != c0, "l'hôtel tourne")
	check(g.est_month_rent(h) > g.fair_month(h) * 0.5, "recette mensuelle plausible (%s)" % Catalog.money(g.est_month_rent(h)))
