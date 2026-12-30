extends SceneTree
## Équilibrage de « Mon équipe » et du casino : une partie automatique, et chaque année ce que rapporterait chaque candidat
## et chaque version du casino. godot --headless --path . --script res://tools/balance_team.gd [-- --hire]
## Avec --hire : la même partie avec une équipe embauchée dès qu'elle est rentable, comparée à la partie sans équipe.

func _initialize() -> void:
	City.relief = Terrain.height
	if "--hire" in OS.get_cmdline_user_args():
		for sd: int in [11, 12]:
			var alone: int = _play(sd, false, false).net_worth()
			var g: Game = _play(sd, true, false)
			var t: int = 0
			var p: int = 0
			for k: Variant in g.team.staff:
				t += int((g.team.staff[k] as Dictionary)["total"])
				p += int((g.team.staff[k] as Dictionary)["paid"])
			print("graine %d, 4 ans : sans équipe %s, avec %s (%d en poste, économisé %s, payé %s)" % [sd, Catalog.money(alone), Catalog.money(g.net_worth()), g.team.count(g), Catalog.money(t), Catalog.money(p)])
	else:
		if not "--station" in OS.get_cmdline_user_args():
			_play(11, false, true)
		_station()
	quit()


func _play(sd: int, hire: bool, show: bool) -> Game:
	var g: Game = Game.new()
	g.new_hameau(sd)
	for d: int in 360 * 4:
		if d % 10 == 0:
			_turn(g)
		g.step_day()
		if hire and g.day % 30 == 3:
			for p: Dictionary in Team.POSTS:
				if String(p["id"]) != Team.RENTAL and g.team.holder(g, String(p["id"])).is_empty():
					var b: Dictionary = g.team.best(g, String(p["id"]))
					if not b.is_empty():
						g.team.hire(g, String(b["id"]))
		if show and g.day % 360 == 0:
			_table(g)
	return g


## Une station développée (joueur automatique du Hameau, huit ans, trésorerie large) : là où le casino a sa place.
func _station() -> void:
	var g: Game = Game.new()
	g.new_hameau(12)
	var seen: bool = false
	for d: int in 360 * 6:
		if d % 30 == 0:
			g.cash = maxi(g.cash, 3000000)
			AutoPlayer.play_hameau(g)
		if d % 200 == 0 and g.city.domain.level < 7:
			SkiPlan.start(g, g.city, g.city.domain)
		g.step_day()
		if not seen and g.city.tier >= Casino.NEED_TIER and g.city.domain.level >= Casino.NEED_LEVEL:
			seen = true
			_table(g)
		if g.day % 720 == 0:
			_table(g)
			if g.day >= 720:
				return


func _table(g: Game) -> void:
	print("== an %d | net %s, dette %s, %d biens | pop %d tour %d tier %d attract %d niveau %d" % [g.day / 360, Catalog.money(g.net_worth()), Catalog.money(g.total_debt()), g.my_lots().size(),
		g.city.pop, g.city.tourists, g.city.tier, int(g.attract), g.city.domain.level])
	var b: Dictionary = g.team.base(g)
	print("   base/mois ", b)
	var s: String = "   net/mois :"
	for p: Dictionary in Team.PEOPLE:
		s += " %s %d" % [String(p["id"]), int(g.team.forecast(g, p, b)["net"])]
	print(s)
	for pol: Dictionary in Casino.POLICIES:
		var line: String = "   casino %s :" % String(pol["id"])
		g.casino.ext = {}
		var cost: int = int(Casino.ITEM["cost"])
		for k: int in 4:
			if k > 0:
				g.casino.ext[String(Casino.EXTS[k - 1]["id"])] = 0
				cost += int(Casino.EXTS[k - 1]["cost"])
			g.casino.paid = cost
			var y: Dictionary = g.casino.year(g, "", String(pol["id"]))
			var jan: Dictionary = g.casino.month(g, 1, "", String(pol["id"]))
			line += "  [%d] %dk = %.1f%% (févr %d/%d vis, prél %dk)" % [k, int(y["net"]) / 1000, 100.0 * float(int(y["net"])) / float(cost), int(jan["want"]), int(jan["cap"]), int(jan["levy"]) / 1000]
		print(line)
	g.casino.ext = {}
	g.casino.paid = 0


func _turn(g: Game) -> void:
	for l: Lot in g.my_lots():
		if l.rent_mode == "" and not l.selling and not l.in_works():
			var m: String = g.rent_modes(l)[0]
			g.set_rent(l, m, g.fair_week(l, m) if m != "annee" else g.fair_month(l))
	AutoPlayer._zone_by_demand(g)
	for id: String in ["residence", "immeuble", "chalet"]:
		var spec: Dictionary = {"standing": 3, "sale": false, "price": 0.96, "floors": 5}
		for p: int in City.parcel_count():
			if g.city.owner[p] == City.PLAYER and g.city.is_empty(p) and g.city.can_build(g, id, p, spec) == "":
				g.city.start_build(g, id, p, 0.0, spec)
				return
	for p2: int in City.parcel_count():
		if g.city.owner[p2] == City.PLAYER and g.city.is_empty(p2):
			return
	for p3: int in City.parcel_count():
		if g.city.can_buy(p3) == "" and g.city.road_access(p3) and g.cash > g.city.parcel_price(g, p3) + 120000:
			g.city.buy_parcel(g, p3)
			return
