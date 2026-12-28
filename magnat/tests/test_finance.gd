extends RefCounted
## Construction du Hameau : crédit contrôlé, dette de chantier visible, marge raisonnable, parcours guidé finançable.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _hameau(seed_value: int = 11) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(seed_value)
	return g


func _parcels(g: Game, n: int) -> Array[int]:
	var out: Array[int] = []
	for p: int in City.parcel_count():
		if out.size() < n and g.city.can_buy(p) == "" and g.city.road_access(p):
			g.city.buy_parcel(g, p)
			out.append(p)
	return out


func test_site_debt_is_visible() -> void:
	var g: Game = _hameau()
	g.cash = 2000000
	var p: int = _parcels(g, 1)[0]
	var worth: int = g.net_worth()
	check(g.city.start_build(g, "chalet", p, 0.0) == "", "chalet lancé")
	var pend: Dictionary = g.city.pending(g)
	check(int(pend["debt"]) > 0 and g.total_debt() == int(pend["debt"]), "le prêt du chantier compte dans la dette")
	check(absi(g.net_worth() - worth) < 1000, "lancer un chantier ne change pas le patrimoine")


func test_bank_limits_projects() -> void:
	var g: Game = _hameau()
	g.cash = 20000000
	var lent: Array[int] = []
	for p: int in _parcels(g, 4):
		var plan: Dictionary = g.city.finance(g, City.item("immeuble"))
		check(int(plan["down"]) + int(plan["loan"]) == int(City.item("immeuble")["cost"]), "apport + prêt = coût")
		lent.append(int(plan["loan"]))
		g.city.start_build(g, "immeuble", p, 0.0)
	check(lent[0] > lent[2], "la banque prête moins à chaque chantier (%s)" % str(lent))
	check(g.borrow_room() >= -50, "les engagements restent sous la limite (%d)" % g.borrow_room())


func test_margin_is_reasonable() -> void:
	for id: String in ["chalet", "immeuble", "commerce", "garage"]:
		var ratio: float = 0.0
		for seed_value: int in range(11, 23):   # douze parties : quatre laissaient trop de place au hasard du marché
			var g: Game = _hameau(seed_value)
			g.cash = 20000000
			var p: int = _parcels(g, 1)[0]
			var b: int = g.buildings.size()
			g.city.start_build(g, id, p, 0.0)
			for i: int in 55:
				g.step_day()
			for l: int in g.buildings[b].lots:
				ratio += float(g.value_of(g.lots[l])) / float(City.item(id)["cost"]) / 12.0
		check(ratio > 1.15 and ratio < 1.95, "%s : valeur livrée / coût = %.2f" % [id, ratio])


func test_first_chalet_within_reach() -> void:
	for seed_value: int in [11, 13, 20261212]:
		var g: Game = _hameau(seed_value)
		var l: Lot = g.listings()[0]
		check(g.buy(l, l.ask, 0.2, 20) == "", "studio acheté")
		var mode: String = g.rent_modes(l)[0]
		g.set_rent(l, mode, g.fair_week(l) if mode != "annee" else g.fair_month(l))
		for i: int in 60:
			g.step_day()
		var p: int = g.guide_parcel("buy")
		check(g.city.buy_parcel(g, p) == "", "parcelle achetée")
		var err: String = g.city.can_build(g, "chalet", p)
		check(err == "", "premier chalet finançable avec l'argent du départ, il reste %s (%s)" % [Catalog.money(g.cash), err])
