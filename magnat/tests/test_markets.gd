extends RefCounted
## Placements : années réelles rejouées, actions des concurrents, sauvegarde allégée (sim/markets.gd).

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	City.place = 0
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(33)
	return g


func test_real_years() -> void:
	var g: Game = _game()
	var m: Markets = g.markets
	for a: Dictionary in Catalog.ASSETS:
		if a.has("years"):
			check((a["years"] as Array).size() == 11, "%s : onze années" % a["name"])
			check(absf(m.change(String(a["id"]), 359) - Markets.real_return(a, 2025)) < 0.08, "%s : l'an passé est 2025" % a["name"])
	m.rng = SimRng.new(4)
	var start: Dictionary = m.prices.duplicate()
	for i: int in 360:
		g.day += 1
		m.step_day(g)
	check(m.played.size() == 1, "une année dévoilée")
	var y: int = int(m.played[0])
	for id: String in ["monde", "usa", "france", "japon", "or", "bitcoin"]:
		var got: float = m.price(id) / float(start[id]) - 1.0
		check(absf(got - Markets.real_return(Catalog.asset(id), y)) < 0.004, "%s rejoue %d (%.3f)" % [id, y, got])


func test_rival_shares() -> void:
	var g: Game = _game()
	var m: Markets = g.markets
	g.cash = 80000000
	var id: String = "r_carrel"
	check(m.buy(g, id, 5000000) != "", "le capital flottant est limité")
	check(m.buy(g, id, m.room(g, id)) == "" and m.stake(5) > 0.48 and m.stake(5) <= 0.4901, "49 %% au plus (%.3f)" % m.stake(5))
	var mood: int = g.rivals.mood[5]
	g.rivals.close_month(g)
	check(g.rivals.mood[5] >= mood, "siège au conseil")
	for i: int in 30:
		for l: Lot in g.lots:
			if l.owner < 0:
				g.auction = {}
				Auctions.open(g, l)
				if (g.auction["ins"] as Array).has(5):
					check(false, "Carrel n'enchérit plus contre son actionnaire")
				break
	g.auction = {}
	var p: float = m.price(id)
	g.rivals.trouble[5] = 7
	for i2: int in 90:
		g.day += 1
		m.step_day(g)
	check(m.price(id) < p * 0.85, "une crise du groupe fait plonger son action")
	check(m.buy(g, "bitcoin", 60000) != "" and m.buy(g, "bitcoin", 50000) == "", "bitcoin plafonné")


func test_takeover_uses_shares() -> void:
	var g: Game = _game()
	g.cash = 90000000
	var i: int = 1
	for l: Lot in g.lots.slice(0, 4):
		l.owner = i + 1
	var before: int = g.rivals.takeover_price(g, i)
	g.markets.buy(g, Markets.rival_id(i), mini(400000, g.markets.room(g, Markets.rival_id(i))))
	check(g.rivals.takeover_price(g, i) < before, "les actions réduisent le prix du rachat")
	check(g.rivals.takeover(g, i) == "", "rachat")
	check(g.markets.stake(i) < 0.05, "actions échangées")


func test_save() -> void:
	var g: Game = _game()
	for i: int in 200:
		g.day += 1
		g.markets.step_day(g)
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.markets.to_dict())) as Dictionary
	var m: Markets = Markets.new()
	m.from_dict(d, 1)
	check((m.history["usa"] as Array).size() == (g.markets.history["usa"] as Array).size(), "courbe de même longueur")
	g.day += 1
	m.step_day(g)
	g.markets.step_day(g)
	for id: String in ["usa", "or", "r_morel", "scpi"]:
		check(is_equal_approx(m.price(id), g.markets.price(id)), "même lendemain pour %s" % id)
	# Ancienne sauvegarde : courbes complètes, sans les nouveaux titres.
	var old: Dictionary = {"prices": {"index": 300.0}, "history": {"index": [290.0, 300.0]}, "units": {"index": 10.0}, "basis": {"index": 2500}}
	var o: Markets = Markets.new()
	o.from_dict(old, 1)
	check(o.price("index") == 300.0 and (o.history["index"] as Array).size() == 2 and o.price("usa") > 0.0, "ancienne partie lue")


func test_baskets() -> void:
	var g: Game = _game()
	g.cash = 5000000
	for b: Dictionary in Markets.BASKETS:
		var sum: float = 0.0
		for p: Array in (b["mix"] as Array):
			sum += float(p[1])
		check(is_equal_approx(sum, 1.0), "panier %s complet" % b["name"])
		var before: int = g.markets.value()
		check(g.markets.buy_basket(g, String(b["id"]), 100000) == "", "panier %s acheté" % b["name"])
		check(absi(g.markets.value() - before - 100000) < 1500, "placé, aux frais près")
	check(g.markets.risk() > 0.0 and g.markets.buy_basket(g, "vif", 900) != "", "minimum exigé")
