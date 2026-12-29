extends RefCounted
## Entreprises du groupe (sim/firms.gd) : création, comptes, capital, synergies, fiscalité, trésorerie, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash = 5000000
	g.city.tier = 1
	return g


## Crée et ouvre aussitôt une entreprise.
func _open(g: Game, id: String, credit: bool = false) -> Dictionary:
	var p: int = g.firms.spot(g, id)
	var err: String = g.city.start_build(g, id, p, g.city.facing(p), {"credit": credit})
	check(err == "", "%s créée (%s)" % [id, err])
	g.city.civic[str(p)]["left"] = 0
	g.firms.refresh(g)
	return g.firms.find(id)


func test_create_and_finance() -> void:
	var g: Game = _game()
	g.city.pop = 260
	g.city.tourists = 220
	var cash: int = g.cash
	var worth: int = g.net_worth()
	var p: int = g.firms.spot(g, "fromagerie")
	check(p >= 0, "une parcelle est conseillée")
	var cost: int = int(Firms.item("fromagerie")["cost"])
	var plan: Dictionary = g.city.funding(g, "fromagerie", cost, true)
	check(int(plan["down"]) + int(plan["loan"]) == cost, "apport et prêt couvrent le coût")
	check(int(plan["loan"]) > 0, "la banque suit une affaire rentable (%d)" % int(plan["loan"]))
	check(g.city.start_build(g, "fromagerie", p, 0.0, {"credit": true}) == "", "chantier lancé")
	check(int(g.firms.find("fromagerie")["put"]) == int(plan["down"]) and g.cash > cash - cost, "seul l'apport est payé (%d, %d, %d)" % [int(g.firms.find("fromagerie")["put"]), int(plan["down"]), cash - g.cash])
	check(absi(g.net_worth() - worth) < 60000, "créer ne crée pas de richesse (%d)" % (g.net_worth() - worth))
	check(g.city.start_build(g, "fromagerie", g.firms.spot(g, "fromagerie"), 0.0) != "", "une seule par métier")
	for i: int in 46:
		g.step_day()
	check(Firms.is_open(g, g.firms.find("fromagerie")), "ouverte après les travaux")
	check(g.city.firm_jobs >= 4.0, "des emplois sont créés")


func test_month_accounts() -> void:
	var g: Game = _game()
	var f: Dictionary = _open(g, "scierie", true)
	var due: int = int(f["loan"])
	f["cash"] = 400000
	var cash: int = g.cash
	g.day = 240
	g.firms.close_month(g)
	check(int(f["loan"]) <= due, "le prêt se rembourse")
	check(g.cash > cash, "l'excédent de caisse est versé en dividendes")
	var r: Dictionary = f["last"]
	check(int(r["sales"]) - int(r["mat"]) - int(r["energy"]) - int(r["wages"]) - int(r["fixed"]) - int(r["ebitda"]) in range(-4, 5), "le compte tombe juste")
	f["cash"] = -20000
	f["price"] = 1
	cash = g.cash
	g.firms.close_month(g)
	check(int(f["cash"]) >= 0, "une caisse vide appelle votre argent")


func test_capital() -> void:
	var g: Game = _game()
	g.firms.settle(g, "menuiserie", g.firms.spot(g, "menuiserie"))
	var f: Dictionary = g.firms.find("menuiserie")
	check(float(f["share"]) == 0.0 and g.firms.value(g) == 0, "entreprise familiale : rien n'est à vous")
	check(g.city.demolish(g, int(f["p"]), -1) != "", "on ne rase pas l'entreprise d'autrui")
	var before: int = g.net_worth()
	check(g.firms.buy_share(g, f, 0.3) == "", "entrée au capital")
	check(not g.firms.runs(g, "menuiserie"), "30 % ne donnent pas le contrôle")
	check(g.firms.buy_share(g, f, 0.7) == "", "rachat du reste")
	check(g.firms.runs(g, "menuiserie"), "contrôle acquis")
	check(g.net_worth() <= before, "acheter coûte des frais, jamais un gain")
	var mid: int = g.net_worth()
	check(g.firms.sell_share(g, f, 1.0) == "", "revente")
	check(g.net_worth() <= mid + 1000, "acheter et revendre aussitôt ne rapporte rien")


func test_synergies() -> void:
	var g: Game = _game()
	var it: Dictionary = City.item("immeuble")
	var base: int = g.city.priced(it)
	var days: int = int(g.city.project("immeuble", {})["days"])
	var l: Lot = g.lots[0]
	var works: int = g.works_cost(l, Catalog.WORKS[0], 0)
	var f: Dictionary = _open(g, "btp")
	var mat: int = int(g.firms.month(g, f, 5)["mat"])
	var e1: int = int(g.firms.month(g, f, 5)["energy"])
	check(g.city.priced(it) < base, "votre entreprise de construction baisse le coût des chantiers")
	check(int(g.city.project("immeuble", {})["days"]) < days, "et leur durée")
	_open(g, "scierie")
	check(float(int(g.firms.month(g, f, 5)["mat"])) < float(mat) * 0.9, "la scierie baisse ses achats de bois")
	_open(g, "hydro")
	check(int(g.firms.month(g, f, 5)["energy"]) < e1, "la centrale baisse l'énergie")
	_open(g, "menuiserie")
	check(g.works_cost(l, Catalog.WORKS[0], 0) < works, "la menuiserie baisse le prix des rénovations")
	var y: int = Resort.year_net(g.city.domain, g.city)
	_open(g, "cars")
	check(Resort.year_net(g.city.domain, g.city) >= y, "les autocars remplissent les pistes")


func test_growth_and_price() -> void:
	var g: Game = _game()
	g.city.pop = 900
	g.city.tourists = 900
	g.attract = 70.0
	var f: Dictionary = _open(g, "fromagerie")
	var one: int = g.firms.year_ebitda(g, f)
	check(g.firms.grow(g, f, false) == "", "agrandissement lancé")
	for i: int in Firms.GROW_DAYS:
		g.firms.step_day(g)
	check(int(f["level"]) == 2, "taille supérieure")
	g.city.pop = 900
	g.city.tourists = 900
	check(g.firms.year_ebitda(g, f) > one, "dans une grande ville, grandir rapporte")
	g.city.pop = 41
	g.city.tourists = 20
	var big: int = g.firms.year_ebitda(g, f)
	f["level"] = 1
	check(g.firms.year_ebitda(g, f) > big, "dans un hameau, trop grand coûte")


func test_tax_structures() -> void:
	var g: Game = _game()
	for i: int in 3:
		var l: Lot = g.listings()[0]
		g.buy(l, l.ask, 1.0, 20)
	var plain: int = g.firms.property_tax(g, 10000, 0, false)
	check(plain == int(10000.0 * Catalog.RENT_TAX), "en nom propre, rien ne change")
	check(g.firms.set_structure(g, 2) != "", "pas de holding sans société")
	check(g.firms.set_structure(g, 1) == "", "société créée")
	check(g.firms.property_tax(g, 10000, 0, false) < plain, "la société allège l'impôt sur les loyers")
	check(g.firms.property_tax(g, 1000, 30000) == 0 and g.firms.deficit > 0, "les travaux créent un déficit reporté")
	var l2: Lot = g.my_lots()[0]
	l2.buy_day = -3600
	var tax: int = int(g.sale_breakdown(l2, l2.buy_price * 2)["tax"])
	check(tax > 0, "mais la revente est taxée même après dix ans")
	_open(g, "scierie")
	_open(g, "blanchisserie")
	check(g.firms.dividend_tax() > 0.2, "dividendes taxés au prix fort")
	check(g.firms.set_structure(g, 2) == "", "holding créée")
	check(g.firms.dividend_tax() < 0.05, "dividendes presque sans impôt")


func test_treasury() -> void:
	var g: Game = _game()
	var worth: int = g.net_worth()
	g.firms.set_sweep(g, true, 200000)
	check(g.cash == 200000 and g.firms.deposit == 4800000, "l'excédent part au compte à terme")
	check(g.net_worth() == worth, "le patrimoine ne bouge pas")
	g.cash = 50000
	g.firms.balance_cash(g)
	check(g.cash == 200000, "la réserve se reconstitue")
	g.firms.set_sweep(g, false, 0)
	check(g.firms.deposit == 0 and g.cash > 4800000, "tout revient à l'arrêt")
	for i: int in 3:
		var l: Lot = g.listings()[0]
		g.buy(l, l.ask, 1.0, 20)
		g.set_rent(l, "annee", g.fair_month(l))
	var room: int = g.firms.refi_room(g)
	worth = g.net_worth()
	if room > 0:
		check(g.firms.refinance(g, room) == "", "avance obtenue contre les biens")
		check(g.net_worth() == worth, "emprunter n'enrichit pas")
		check(g.firms.refi_room(g) < room, "la capacité baisse")
		check(g.firms.repay_loan(g, 0) == "" and g.firms.loans.is_empty(), "crédit soldé")
	else:
		check(false, "aucune avance possible contre trois biens payés comptant")


func test_save_and_old_games() -> void:
	var g: Game = _game()
	var f: Dictionary = _open(g, "scierie", true)
	g.firms.set_sweep(g, true, 100000)
	g.firms.structure = 1
	for i: int in 65:
		g.step_day()
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	var h: Game = Game.new()
	check(h.from_dict(d), "partie relue")
	check(h.firms.list.size() == g.firms.list.size() and h.firms.structure == 1 and h.firms.deposit == g.firms.deposit, "groupe retrouvé")
	check(int(h.firms.find("scierie")["loan"]) == int(f["loan"]), "prêt retrouvé")
	check(absi(h.net_worth() - g.net_worth()) < 2000, "même patrimoine (%d / %d)" % [h.net_worth(), g.net_worth()])
	check(h.city.build_rebate > 0.0, "synergies rétablies")
	d.erase("firms")
	for k: Variant in (d["city"]["civic"] as Dictionary).keys():
		(d["city"]["civic"] as Dictionary).erase(k)
	var o: Game = Game.new()
	check(o.from_dict(d) and o.firms.list.is_empty() and o.firms.structure == 0, "une ancienne partie s'ouvre sans entreprise")
	for i2: int in 31:
		o.step_day()
	check(o.day > 0, "et continue")


func test_cycle_and_families() -> void:
	var g: Game = _game()
	var seen: Dictionary = {}
	for i: int in 40:
		g.city.tier = 1
		g.firms.close_month(g)
		seen[g.firms.phase] = true
		g.day += 30
	check(seen.size() == 4, "les quatre phases défilent")
	check(g.firms.list.size() >= 1 and g.firms.list.size() <= Firms.NPC_MAX, "des familles s'installent (%d)" % g.firms.list.size())
	check(g.rate > 1.5 and g.rate < 7.0, "les taux restent raisonnables (%.2f)" % g.rate)
