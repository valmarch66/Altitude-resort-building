extends SceneTree
## Partie automatique simple pour juger l'équilibrage : achète, loue, rénove, revend, construit.

func _initialize() -> void:
	if "--promo" in OS.get_cmdline_user_args():
		_promo()
		quit()
		return
	if "--hameau" in OS.get_cmdline_user_args():
		_hameau()
		quit()
		return
	var g: Game = Game.new()
	g.new_game(11)
	for l: Lot in g.listings():
		print("%s %s %s  val %s  sem %s  mois-an %s  moy-saison %s" % [l.title(), g.building_of(l).name, l.motive, Catalog.money(l.ask), Catalog.money(g.fair_week(l)), Catalog.money(g.fair_month(l)), Catalog.money(g.est_month_rent(l, g.rent_modes(l)[0]))])
	for d: int in 360 * 4:
		if d % 10 == 0:
			AutoPlayer.play(g)
		g.step_day()
		if g.day % 90 == 0:
			print("%s  cash %s  dette %s  patrimoine %s  rang %s  lots %d  obj %d  idx %.2f taux %.2f" % [g.date_label(), Catalog.money(g.cash),
				Catalog.money(g.total_debt()), Catalog.money(g.net_worth()), g.rank_name(), g.my_lots().size(), g.objective, g.district_idx[1], g.rate])
	for n: Dictionary in g.news.slice(0, 12):
		print("  - ", n["text"])
	# Comparaison : même partie, tout l'argent placé sur l'indice chaque mois (aucun immobilier).
	for sd: int in [11, 12, 13, 14, 15]:
		var a: Game = Game.new()
		a.new_game(sd)
		var bmk: Game = Game.new()
		bmk.new_game(sd)
		for d2: int in 360 * 4:
			if d2 % 10 == 0:
				AutoPlayer.play(a)
			if bmk.day % 30 == 1 and bmk.cash > 6000:
				bmk.markets.buy(bmk, "index", bmk.cash - 5000)
			a.step_day()
			bmk.step_day()
		print("graine %d, 4 ans : immobilier (joueur auto) %s  |  tout en bourse (indice) %s  |  indice x%.2f" % [sd,
			Catalog.money(a.net_worth()), Catalog.money(bmk.net_worth()), bmk.markets.price("index") / 250.0])
	quit()


## Hameau : 8 ans de joueur automatique (AutoPlayer.play_hameau) sur 3 graines ; rangs, habitants par profil,
## satisfaction, emplois, logements. godot --headless --path . --script res://tools/balance.gd -- --hameau
func _hameau() -> void:
	City.relief = Terrain.height
	for sd: int in [11, 12, 13]:
		var g: Game = Game.new()
		g.new_hameau(sd)
		var reached: Array[String] = []
		for d: int in 360 * 8:
			if d % 30 == 0:
				AutoPlayer.play_hameau(g)
			g.step_day()
			var c: City = g.city
			if reached.size() < c.tier:
				reached.append("%s an %.1f" % [c.tier_name(), float(g.day) / 360.0])
			if g.day % 360 == 45:   # mi-février : pleine saison
				var pp: Population = c.people
				var prof: String = ""
				for p: Dictionary in Population.PROFILES:
					prof += "%s %d  " % [String(p["short"]), int(pp.get_count(String(p["id"])))]
				print("graine %d %s  %s  %d hab. (%d %%)  bât. %d  emplois %d (vacants %d, chômeurs %d)  logements b/m/h %d/%d/%d pour %d/%d/%d  lits %d/%d  trésorerie %s" % [sd,
					g.date_label(), c.tier_name(), c.pop, int(pp.resident_sat() * 100.0), g.buildings.size(), c.jobs, int(pp.vacant_jobs), int(pp.unemployed),
					int(pp.res_supply[0]), int(pp.res_supply[1]), int(pp.res_supply[2]), int(pp.res_demand[0]), int(pp.res_demand[1]), int(pp.res_demand[2]),
					c.beds, int(pp.ski_cap), Catalog.money(g.cash)])
				print("    ", prof)
		print("graine %d : rangs %s" % [sd, ", ".join(PackedStringArray(reached))])


## Promotion : 3 ans de joueur attentif, selon qu'il construit pour vendre sur plan ou pour louer.
## godot --headless --path . --script res://tools/balance.gd -- --promo
func _promo() -> void:
	City.relief = Terrain.height
	for sale: bool in [true, false]:
		for sd: int in [11, 12, 13]:
			var g: Game = Game.new()
			g.new_hameau(sd)
			var line: String = ""
			var built: int = 0
			for d: int in 360 * 3:
				if d % 10 == 0:
					built += _promo_turn(g, sale)
				g.step_day()
				if g.day % 180 == 0:
					line += "  %s (dispo %s)" % [Catalog.money(g.net_worth()), Catalog.money(g.cash)]
			print("%s graine %d, tous les 6 mois :%s  · %d projets, %s" % ["vendre" if sale else "louer ", sd, line, built, g.city.tier_name()])


func _promo_turn(g: Game, sale: bool) -> int:
	for l: Lot in g.my_lots():
		if l.rent_mode == "" and not l.selling:
			if sale and l.is_new:
				g.list_for_sale(l, g.value_of(l))
			else:
				var m: String = g.rent_modes(l)[0]
				g.set_rent(l, m, g.fair_week(l, m) if m != "annee" else g.fair_month(l))
	AutoPlayer._zone_by_demand(g)
	for id: String in ["residence", "immeuble", "chalet"]:
		var spec: Dictionary = {"standing": 3, "sale": sale, "price": 0.96, "floors": 5}
		for p: int in City.parcel_count():
			if g.city.owner[p] == City.PLAYER and g.city.is_empty(p):
				if g.city.can_build(g, id, p, spec) == "":
					g.city.start_build(g, id, p, 0.0, spec)
					return 1
	for p2: int in City.parcel_count():
		if g.city.owner[p2] == City.PLAYER and g.city.is_empty(p2):
			return 0
	for p3: int in City.parcel_count():
		if g.city.can_buy(p3) == "" and g.city.road_access(p3) and g.cash > g.city.parcel_price(g, p3) + 120000:
			g.city.buy_parcel(g, p3)
			return 0
	return 0
