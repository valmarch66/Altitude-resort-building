extends RefCounted
## Grands domaines (sim/holdings.gd) : achat par parts, banque, revenus, montée en gamme, offres, sauvegarde, rendement tenu.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game(cash: int = 20000000) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash = cash
	return g


func test_buy_and_sell() -> void:
	var g: Game = _game()
	var h: Holdings = g.markets.holdings
	g.flags["invested"] = true
	g._check_objectives()
	var worth: int = g.net_worth()
	check(h.buy(g, "refuge", 0.25) == "" and absf(h.share("refuge") - 0.25) < 0.001, "un quart du refuge")
	check(absi(worth - g.net_worth() - int(float(h.price("refuge")) * 0.25 * Holdings.FEE)) <= 2, "le patrimoine ne perd que les frais")
	check(h.improve(g, "refuge") != "", "sans la moitié du capital, on ne décide pas")
	check(h.buy(g, "refuge", 1.0) == "" and h.share("refuge") > 0.999, "le reste du capital, jamais plus de 100 %")
	check(h.buy(g, "refuge", 0.1) != "", "rien de plus à acheter")
	var s: Dictionary = h.sale_preview("refuge", 1.0)
	var cash: int = g.cash
	check(h.sell(g, "refuge", 0.5) == "" and absf(h.share("refuge") - 0.5) < 0.001, "vente de la moitié")
	check(h.sell(g, "refuge", 1.0) == "" and absi(g.cash - cash - int(s["net"])) < 5 and h.mine.is_empty(), "deux ventes valent une vente entière")
	g.cash = 1000
	check(h.buy(g, "alpage", 0.1) != "", "pas d'achat sans trésorerie")


func test_bank_and_income() -> void:
	var g: Game = _game()
	var h: Holdings = g.markets.holdings
	check(int(h.quote("quais", 0.1, true)["loan"]) == 0, "la banque ne suit pas une petite part")
	var worth: int = g.net_worth()
	check(h.buy(g, "quais", 1.0, true) == "" and h.debt() == int(h.quote("quais", 1.0, true)["loan"]) + h.debt(), "achat avec la banque")
	check(h.debt() > 1500000 and g.net_worth() < worth and worth - g.net_worth() < 90000, "la dette est déduite du patrimoine")
	check(h.month_net(g, "quais") > 0, "le domaine se paie tout seul")
	var cash: int = g.cash
	var got: int = h.close_month(g)
	check(g.cash == cash + got and got != 0, "le revenu arrive sur le compte")
	check(h.repay(g, "quais") == "" and h.debt() == 0, "prêt soldé")
	h.set_mode("quais", "grow")
	h.sell(g, "quais", 0.4)
	var part: float = h.share("quais")
	h.close_month(g)
	check(h.share("quais") > part, "les revenus rachètent des parts")


func test_works_and_offer() -> void:
	var g: Game = _game()
	var h: Holdings = g.markets.holdings
	h.buy(g, "campus", 1.0)
	var before: int = h.month_net(g, "campus")
	check(h.improve(g, "campus") == "" and h.improve(g, "campus") != "", "un seul chantier à la fois")
	check(h.month_net(g, "campus", true) < before, "les travaux coûtent des loyers")
	for m: int in Holdings.WORKS_MONTHS:
		h.close_month(g)
	check(h.grade("campus") == 1 and h.month_net(g, "campus") > before, "rénové : mieux loué")
	for m2: int in 120:
		h.close_month(g)
		if not h.offer.is_empty():
			break
	check(not h.offer.is_empty(), "une offre finit par arriver")
	if not h.offer.is_empty():
		var id: String = String(h.offer["id"])
		check(int(h.offer["price"]) > h.price(id) and h.accept(g) == "" and not h.mine.has(id), "offre acceptée au-dessus du prix")


## L'affaire du mois ne se revend pas le jour même avec un gain : la remise s'efface avec le temps.
func test_deal_is_not_a_pump() -> void:
	var g: Game = _game()
	var h: Holdings = g.markets.holdings
	g.flags["invested"] = true
	g._check_objectives()
	h.deal = {"id": "quais", "off": 0.16}
	var cash: int = g.cash
	check(h.buy(g, "quais", 1.0, true) == "" and h.deal.is_empty(), "affaire du mois achetée")
	check(h.sale_preview("quais", 1.0)["net"] + g.cash < cash, "revente immédiate : une perte, pas un gain")
	for m: int in 14:
		h.close_month(g)
	check(h.haircut("quais") < 0.02, "un an plus tard, la remise est acquise")


func test_save_and_old_save() -> void:
	var g: Game = _game()
	var h: Holdings = g.markets.holdings
	h.buy(g, "clos", 0.5, true)
	h.improve(g, "clos")
	for m: int in 3:
		h.close_month(g)
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	var g2: Game = Game.new()
	check(g2.from_dict(d), "partie relue")
	var h2: Holdings = g2.markets.holdings
	check(h2.value() == h.value() and h2.share("clos") == h.share("clos") and g2.net_worth() == g.net_worth(), "même valeur")
	check(h2.close_month(g2) == h.close_month(g), "même mois suivant")
	(d["markets"] as Dictionary).erase("holdings")
	var g3: Game = Game.new()
	check(g3.from_dict(d) and g3.markets.holdings.mine.is_empty() and g3.markets.holdings.price("clos") == 4600000, "ancienne partie : aucun domaine, prix de départ")


## Sur vingt ans et plusieurs tirages, chaque famille garde sa promesse sans devenir une machine à billets.
func test_long_run() -> void:
	for it: Dictionary in Holdings.ITEMS:
		var id: String = String(it["id"])
		var sum: float = 0.0
		for sd: int in 6:
			var h: Holdings = Holdings.new()
			h.reset(sd * 17 + 3)
			var g: Game = Game.new()
			for m: int in 120:
				h.close_month(g)
			sum += float(h.price(id)) / float(it["cost"])
		var yearly: float = pow(sum / 6.0, 0.1) - 1.0
		check(yearly > -0.02 and yearly < 0.11, "%s : %.1f %% par an" % [id, yearly * 100.0])
		check(ResourceLoader.exists("res://assets/domaines/%s.webp" % id), "illustration de %s" % id)
