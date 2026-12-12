extends SceneTree
## Partie automatique simple pour juger l'équilibrage : achète, loue, rénove, revend, construit.

func _initialize() -> void:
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
