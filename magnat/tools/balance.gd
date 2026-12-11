extends SceneTree
## Partie automatique simple pour juger l'équilibrage : achète, loue, rénove, revend, construit.

func _initialize() -> void:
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
	quit()
