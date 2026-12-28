extends SceneTree
## Mesure la concurrence : prix d'adjudication rapporté à la valeur, et vie des groupes sur trois ans, par niveau.


func _initialize() -> void:
	City.relief = Terrain.height
	for lv: int in 3:
		var ratios: Array[float] = []
		var wins: int = 0
		var seats: int = 0
		for sd: int in 60:
			var g: Game = Game.new()
			g.new_hameau(300 + sd)
			g.rivals.level = lv
			g.cash = 5000000
			var l: Lot = Auctions._choose(g)
			Auctions.open(g, l)
			seats += (g.auction["ins"] as Array).size()
			var v: int = g.value_of(l)
			Auctions.enter(g)
			for n: int in 60:
				if Auctions.stage(g) != "vente":
					break
				Auctions.act(g, "bid" if Auctions.next_bid(g) <= v else "leave")
			if Auctions.won(g):
				wins += 1
				ratios.append(float(g.auction["bid"]) / float(v))
		ratios.sort()
		print("niveau %d : présents %.1f, gagnées %d/60, prix/valeur médian %.2f (de %.2f à %.2f)" % [lv, seats / 60.0, wins, ratios[ratios.size() / 2], ratios[3], ratios[ratios.size() - 4]])
	for lv2: int in 3:
		var g2: Game = Game.new()
		g2.new_hameau(7)
		g2.rivals.level = lv2
		g2.city.tier = 1
		var news: Dictionary = {}
		var offers: int = 0
		for d: int in 1080:
			var o: int = g2.rivals.offers.size()
			g2.step_day()
			if g2.rivals.offers.size() > o:
				offers += 1
			if d == 720:
				g2.city.tier = 2
		var line: String = "niveau %d, 3 ans : %d propositions, " % [lv2, offers]
		for i: int in 6:
			line += "%s %d biens %d chantiers %d terrains caisse %dk%s · " % [Catalog.RIVALS[i]["id"], g2.rival_count(i), g2.rivals.sites_of(g2, i), g2.rivals.lands_of(i).size(), g2.rival_cash[i] / 1000, " CRISE" if g2.rivals.trouble[i] > 0 else ""]
		var free: int = 0
		for q: int in City.parcel_count():
			if g2.city.can_buy(q) == "" and g2.city.road_access(q):
				free += 1
		print(line, "parcelles encore libres ", free)
	quit()
