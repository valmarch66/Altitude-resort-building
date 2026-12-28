extends RefCounted
## Majordome (sim/butler.gd) : location, prix, entretien, exceptions, réserve, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	for i: int in 3:
		var l: Lot = g.listings()[0]
		g.buy(l, l.ask, 1.0, 20)
	return g


func test_butler_rents_and_updates() -> void:
	var g: Game = _game()
	var mine: Array[Lot] = g.my_lots()
	check(mine.size() == 3, "trois biens achetés (%d)" % mine.size())
	check(int(Butler.todo(g)["free"]) == 3, "trois biens libres signalés")
	for l1: Lot in mine:
		l1.condition = 90.0
		l1.dpe = 3
	mine[2].butler_off = true
	Butler.hire(g, true)
	for i: int in 2:
		check(mine[i].rent_mode != "" or mine[i].in_works(), "bien %d loué ou en travaux" % i)
	check(mine[2].rent_mode == "" and not mine[2].in_works(), "l'exception reste à vous")
	check(g.flags.has("rented"), "l'étape du parcours est franchie")
	var l: Lot = mine[0] if not mine[0].in_works() else mine[1]
	if l.rent_mode != "" and not l.tenant:
		l.rent_mode = "saison"
		l.rent_price = g.fair_week(l) * 2
		Butler.round_trip(g)
		check(l.rent_price <= maxi(g.fair_week(l), g.fair_month(l)), "prix ramené au marché")
	check((g.butler["log"] as Array).size() >= 2, "le journal raconte")


func test_butler_care_and_reserve() -> void:
	var g: Game = _game()
	for l0: Lot in g.my_lots():
		l0.condition = 90.0
		l0.dpe = 3
	var l: Lot = g.my_lots()[0]
	l.condition = 30.0
	g.butler["reserve"] = g.cash
	Butler.hire(g, true)
	check(not l.in_works(), "sous la réserve, pas de travaux")
	g.butler["reserve"] = 0
	Butler.round_trip(g)
	check(l.in_works() or (l.rent_mode == "annee" and l.tenant), "bien fatigué rafraîchi")
	for i: int in 60:
		g.step_day()
	check(l.condition > 50.0 and l.rent_mode != "", "remis en état puis reloué")


func test_butler_leaves_tenant_and_sales() -> void:
	var g: Game = _game()
	var a: Lot = g.my_lots()[0]
	var b: Lot = g.my_lots()[1]
	for l: Lot in [a, b]:
		l.condition = 90.0
		l.dpe = 3
	a.rent_mode = "annee"
	a.tenant = true
	a.rent_price = 123
	g.list_for_sale(b, g.value_of(b) * 3)
	Butler.hire(g, true)
	check(a.rent_price == 123 and a.tenant, "le bail en cours n'est pas touché")
	check(b.selling and b.rent_mode == "", "un bien à vendre n'est pas loué")


func test_butler_save() -> void:
	var g: Game = _game()
	Butler.hire(g, true)
	g.butler["reserve"] = 250000
	var g2: Game = Game.new()
	g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary)
	check(bool(g2.butler["on"]) and int(g2.butler["reserve"]) == 250000, "consignes sauvegardées")
	var old: Dictionary = g.to_dict()
	old.erase("butler")
	check(g2.from_dict(old) and not bool(g2.butler["on"]), "ancienne partie : pas de majordome imposé")


func test_butler_people_really_differ() -> void:
	var g: Game = _game()
	for l: Lot in g.my_lots():
		l.condition = 90.0
		l.dpe = 3
		l.rent_mode = "saison"
		l.rent_price = g.fair_week(l)
	var l1: Lot = g.my_lots()[0]
	var alone: int = g.est_month_rent(l1)
	Butler.hire(g, true, "ines")
	check(Butler.month_wage(g) == 900 and is_equal_approx(Butler.fee(g), 0.04), "Inès garde les conditions d'avant")
	Butler.hire(g, true, "emile")
	check(Butler.month_wage(g) == 4200, "le salaire suit la personne")
	if l1.rent_mode == "saison":
		check(g.est_month_rent(l1, "saison", g.fair_week(l1)) > alone, "un majordome expérimenté remplit mieux")
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary) and String(g2.butler["who"]) == "emile", "la personne est sauvegardée")
	var old: Dictionary = g.to_dict()
	(old["butler"] as Dictionary).erase("who")
	check(g2.from_dict(old) and String(g2.butler["who"]) == "ines", "ancienne partie : conditions inchangées")


func test_wealth_sums_to_net_worth() -> void:
	var g: Game = _game()
	g.cash = 900000
	g.markets.buy(g, "monde", 100000)
	for i: int in 40:
		g.step_day()
	var d: Dictionary = PagesWealth.assets(g)
	var sum: int = int(d["immo"]) + int(d["terrain"]) + int(d["placement"]) + int(d["cash"]) - int(d["debt"])
	check(absi(sum - g.net_worth()) <= 1, "le détail retombe sur le patrimoine net (%d / %d)" % [sum, g.net_worth()])
