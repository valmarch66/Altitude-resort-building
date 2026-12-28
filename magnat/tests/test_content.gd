extends RefCounted
## Étape 2 : placements, activités commerciales, garages, programmes haut et bas standing, anciennes sauvegardes.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	var g: Game = Game.new()
	g.new_game(7)
	return g


func _venue(g: Game, vid: String) -> Lot:
	for l: Lot in g.lots:
		if l.venture == vid:
			return l
	return null


func test_world_has_new_buildings() -> void:
	var g: Game = _game()
	var kinds: Dictionary = {}
	for l: Lot in g.lots:
		kinds[l.venture if l.venture != "" else l.kind] = true
	for k: String in ["garage", "parking", "bar", "skishop", "resto", "patinoire", "spa", "boulangerie"]:
		check(kinds.has(k), "présent dans la station : " + k)
	var low: bool = false
	var high: bool = false
	for l2: Lot in g.lots:
		low = low or (l2.standing == 1 and l2.kind == "studio")
		high = high or (l2.standing == 5 and l2.kind == "penthouse")
	check(low and high, "biens modestes et de prestige")
	var listed: Array[String] = []
	for l3: Lot in g.listings():
		listed.append(l3.venture if l3.venture != "" else l3.kind)
	check(listed.has("garage") and listed.has("bar"), "un garage et un bar à vendre au départ (%s)" % str(listed))


func test_markets_buy_sell_tax() -> void:
	var g: Game = _game()
	g.cash = 200000
	g.flags["m_invested"] = true  # primes de défis déjà touchées : on ne mesure que le placement
	g.flags["m_market_gain"] = true
	var m: Markets = g.markets
	check(m.buy(g, "index", 100000) == "", "achat")
	check(g.cash == 100000, "trésorerie débitée")
	var w0: int = g.net_worth()
	check(absi(w0 - (100000 + 99500 + _owned_value(g))) < 50, "placement compté dans le patrimoine (frais déduits)")
	check(m.buy(g, "index", 500000) != "", "pas d'achat à découvert")
	# Hausse forcée : vente avec plus-value imposée à 30 %.
	m.prices["index"] = m.price("index") * 1.2
	var s: Dictionary = m.sale_preview("index", 1.0)
	check(int(s["gain"]) > 18000 and int(s["tax"]) == int(float(int(s["gain"])) * Catalog.FLAT_TAX), "flat tax sur la plus-value")
	var c0: int = g.cash
	check(m.sell(g, "index", 1.0) == "", "vente")
	check(g.cash == c0 + int(s["net"]) and m.units_of("index") == 0.0, "net encaissé, ligne soldée")
	check(g.flags.has("market_gain"), "défi plus-value")
	# Moins-value reportée puis imputée.
	m.buy(g, "glisse", 50000)
	m.prices["glisse"] = m.price("glisse") * 0.8
	m.sell(g, "glisse", 1.0)
	check(m.loss_carry > 9000, "moins-value reportée (%d)" % m.loss_carry)
	m.buy(g, "har", 50000)
	m.prices["har"] = m.price("har") * 1.1
	var s2: Dictionary = m.sale_preview("har", 1.0)
	check(int(s2["tax"]) < int(float(int(s2["gain"])) * Catalog.FLAT_TAX), "moins-value imputée sur le gain suivant")


func _owned_value(g: Game) -> int:
	var w: int = 0
	for l: Lot in g.my_lots():
		w += g.value_of(l)
	return w


func test_markets_livret_bonds_and_prices_move() -> void:
	var g: Game = _game()
	g.cash = 100000
	var m: Markets = g.markets
	check(m.livret_deposit(g, 50000) == "" and m.livret == Catalog.LIVRET_CAP, "livret plafonné")
	check(m.buy_bond(g, 20000) == "", "obligations souscrites")
	var p0: float = m.price("crs")
	var c0: int = g.cash
	for i: int in Catalog.BOND_DAYS + 2:
		g.step_day()
	check(m.livret > Catalog.LIVRET_CAP, "intérêts du livret capitalisés")
	check(m.bonds.is_empty(), "obligations remboursées à l'échéance")
	check(m.price("crs") != p0 and (m.history["crs"] as Array).size() > 300, "cours simulés chaque jour")
	check(g.cash > c0, "capital et intérêts reversés")


func test_markets_dividends_plans_and_stops() -> void:
	var g: Game = _game()
	g.cash = 1000000
	var m: Markets = g.markets
	check((m.history["monde"] as Array).size() == 360, "un an de cours dès le départ")
	m.buy(g, "fonciere", 200000)
	m.set_plan("monde", 5000)
	for i: int in 95:
		g.step_day()
	check(m.income > 0, "dividendes versés au trimestre")
	check(m.position_basis("monde") >= 15000, "trois versements mensuels (%d)" % m.position_basis("monde"))
	m.set_stop("fonciere", 0.0, 0.1)
	m.prices["fonciere"] = m.price("fonciere") * 0.7
	g.step_day()
	check(m.units_of("fonciere") == 0.0 and m.stops.is_empty(), "vente automatique au seuil de perte")
	check(m.buy_bond(g, 100000, 1800) == "" and m.bond_rate(g, 1800) > m.bond_rate(g, 360), "obligations longues mieux payées")
	var m2: Markets = Markets.new()
	m2.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())) as Dictionary, 1)
	check(m2.plans == m.plans and m2.income == m.income and is_equal_approx(m2.price("neo"), m.price("neo")), "sauvegarde complète")


func test_index_long_run_return() -> void:
	# Sur 30 trajectoires de 10 ans, l'indice rapporte en moyenne autour de 6 % par an.
	var s: float = 0.0
	var g: Game = _game()
	for t: int in 30:
		var m: Markets = Markets.new()
		m.reset(t * 31 + 5)
		for d: int in 3600:
			m.step_day(g)
		s += pow(m.price("index") / 250.0, 0.1) - 1.0
	var avg: float = s / 30.0
	check(avg > 0.03 and avg < 0.09, "rendement moyen de l'indice %.1f %%" % (avg * 100.0))


func test_venture_open_run_and_sell() -> void:
	var g: Game = _game()
	var shop: Lot = null
	for l: Lot in g.lots:
		if l.kind == "commerce" and g.building_of(l).district == "front":
			shop = l
			break
	shop.owner = 0
	shop.listed = false
	g.cash = 500000
	check(Ventures.open_in(g, shop, "spa") != "", "pas de spa dans un local")
	check(Ventures.open_in(g, shop, "bar") == "", "bar ouvert")
	check(shop.is_open() and g.flags.has("venture"), "exploitation en direct")
	check(Ventures.est_month_profit(g, shop) > 0, "bar rentable au Front de neige")
	var v0: int = g.value_of(shop)
	g.day = 59  # fin décembre : pleine saison
	var c0: int = g.cash
	for i: int in 31:
		g.step_day()
	check(shop.v_profit > 0 and g.cash > c0 - 20000, "bénéfice d'hiver (%s)" % Catalog.money(shop.v_profit))
	check(shop.review != "", "avis des clients")
	check(int(g.last_report.get("ventures", 0)) != 0, "bilan mensuel avec les commerces")
	check(g.attract_bonus > 0.0, "l'établissement améliore l'attractivité (%.2f)" % g.attract_bonus)
	check(g.venue_boost[0] > 0.0, "et les prix du quartier")
	check(Ventures.upgrade(g, shop) == "" and shop.v_level == 1, "amélioration")
	Ventures.set_staff(g, shop, 1)
	var t1: float = Ventures.target_rating(g, shop)
	Ventures.set_staff(g, shop, 3)
	check(Ventures.target_rating(g, shop) > t1, "plus de personnel, meilleure note")
	check(v0 > 0, "valeur avec fonds")
	var c1: int = g.cash
	check(Ventures.sell_goodwill(g, shop) == "", "fonds revendu")
	check(g.cash > c1 and shop.venture == "" and shop.rent_mode == "", "local libre, argent encaissé")


func test_venture_summer_costs_and_leasing() -> void:
	var g: Game = _game()
	var sk: Lot = _venue(g, "skishop")
	sk.owner = 0
	sk.rent_mode = "exploit"
	g.day = 180  # mai : boutique de skis quasi vide
	var c0: int = g.cash
	for i: int in 30:
		g.step_day()
	check(sk.v_profit < 0, "la location de skis perd de l'argent en mai (%s)" % Catalog.money(sk.v_profit))
	check(g.rent_modes(sk) == ["annee"], "mise en gérance possible")
	check(g.set_rent(sk, "annee", g.fair_month(sk)) == "" and not sk.is_open(), "en gérance")
	check(g.fair_month(sk) > 0 and c0 != g.cash, "loyer de gérance")


func test_buy_listed_venue_takes_over_business() -> void:
	var g: Game = _game()
	var bar: Lot = _venue(g, "bar")
	check(bar.listed, "bar à vendre")
	g.cash = 3000000
	var err: String = g.buy(bar, bar.ask, 0.9, 20)
	check(err == "", "achat murs et fonds : " + err)
	check(bar.is_open(), "l'affaire tourne dès l'achat")
	check(g.est_month_rent(bar) == Ventures.est_month_profit(g, bar), "la banque compte le bénéfice")


func test_garages_rent_and_mission() -> void:
	var g: Game = _game()
	var n: int = 0
	for l: Lot in g.lots:
		if (l.kind == "garage" or l.kind == "parking") and n < 3:
			l.owner = 0
			l.listed = false
			n += 1
			check(g.rent_modes(l) == ["annee"], "garage loué à l'année")
			check(g.set_rent(l, "annee", g.fair_month(l)) == "", "garage en location")
			check(g.value_of(l) < 120000 and g.value_of(l) > 15000, "petit ticket (%s)" % Catalog.money(g.value_of(l)))
	g._check_objectives()
	check(g.mission_done("garages"), "défi des trois garages")


func test_new_programs() -> void:
	var g: Game = _game()
	g.cash = 30000000
	g.mairie = 100.0
	var social: Dictionary = Catalog.program("social")
	check(Game.program_standing(social, 5) == 2, "résidence sociale plafonnée au standing 2")
	check(g.program_cost(social, 2) < int(600.0 * 2700.0 * 1.08 * 0.75), "aide de la mairie déduite")
	check(Game.program_standing(Catalog.program("palace"), 3) == 5, "palace toujours en prestige")
	var cretes: Building = null
	for b: Building in g.buildings:
		if b.name == "Terrain des Crêtes":
			cretes = b
	check(cretes != null and cretes.sdp_max >= 1600, "grand terrain pour le palace")
	# Parking souterrain livré : 32 places.
	var p: Building = null
	for b2: Building in g.plot_listings():
		if b2.sdp_max >= 640:
			p = b2
			break
	check(g.buy_plot(p) == "", "terrain acheté")
	g.objective = 12  # rang non bloquant pour le test
	check(g.start_program(p, "parking", 3) == "", "permis du parking déposé")
	var n0: int = g.lots.size()
	for i: int in 260:
		g.step_day()
		if p.phase == "" and p.kind == "plot":
			g.start_program(p, "parking", 3)
	check(p.kind == "parking" and g.lots.size() == n0 + 32, "parking livré (%s, %d places)" % [p.kind, g.lots.size() - n0])


func test_patinoire_program_opens() -> void:
	var g: Game = _game()
	g.cash = 30000000
	g.mairie = 100.0
	var p: Building = null
	for b: Building in g.plot_listings():
		if b.sdp_max >= 1200:
			p = b
			break
	g.buy_plot(p)
	var a0: float = g.station_attract()
	check(g.start_program(p, "patinoire", 3) == "", "patinoire lancée")
	check(g.presell(p, 1) != "", "pas de vente sur plan d'un établissement")
	for i: int in 260:
		g.step_day()
		if p.phase == "" and p.kind == "plot":
			g.start_program(p, "patinoire", 3)
	var rink: Lot = g.lots[g.lots.size() - 1]
	check(p.kind == "venue_patinoire" and rink.is_open(), "patinoire livrée et ouverte")
	check(g.station_attract() > a0 - 0.5 or g.attract_bonus > 0.0, "attractivité soutenue (bonus %.1f)" % g.attract_bonus)


func test_old_save_gets_new_content() -> void:
	# Sauvegarde de l'étape 1 : ni placements, ni nouveaux bâtiments, ni champs d'activité.
	var g: Game = _game()
	var nb: int = WorldGen.LAYOUT.size() + WorldGen.PLOTS.size()
	var l0: Lot = null
	for l: Lot in g.listings():
		if l.building < nb and l.kind == "studio":
			l0 = l
			break
	check(g.buy(l0, l0.ask, 0.2, 20) == "", "achat avant sauvegarde")
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	var old_lots: Array = []
	for ld: Variant in (d["lots"] as Array):
		var ldd: Dictionary = ld as Dictionary
		if int(ldd["building"]) < nb:
			for k: String in ["social", "venture", "v_gamme", "v_staff", "v_level", "v_profit", "v_revenue"]:
				ldd.erase(k)
			old_lots.append(ldd)
	d["lots"] = old_lots
	d["buildings"] = (d["buildings"] as Array).slice(0, nb)
	(d["flags"] as Dictionary).erase("content2")
	d.erase("markets")
	(d["acc"] as Dictionary).erase("ventures")
	(d["acc"] as Dictionary).erase("invest")
	var g2: Game = Game.new()
	check(g2.from_dict(d), "ancienne sauvegarde chargée")
	check(g2.lot(l0.id).owner == 0 and g2.cash == g.cash, "biens et trésorerie conservés")
	check(g2.buildings.size() == g.buildings.size(), "nouveaux bâtiments ajoutés (%d)" % g2.buildings.size())
	check(g2.markets.value() == 0 and g2.markets.price("index") == 250.0, "placements vides au départ")
	var text: String = JSON.stringify(g2.to_dict())
	var g3: Game = Game.new()
	g3.from_dict(JSON.parse_string(text) as Dictionary)
	check(g3.buildings.size() == g2.buildings.size(), "pas d'ajout en double au rechargement")
	for i: int in 40:
		g2.step_day()
	check(g2.day == g.day + 40, "la partie continue")


func test_save_roundtrip_with_investments() -> void:
	var g: Game = _game()
	g.cash = 400000
	g.markets.buy(g, "crs", 50000)
	g.markets.buy_bond(g, 10000)
	var bar: Lot = _venue(g, "bar")
	bar.owner = 0
	bar.rent_mode = "exploit"
	bar.v_level = 2
	for i: int in 45:
		g.step_day()
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary), "chargement")
	check(g2.net_worth() == g.net_worth(), "patrimoine identique (%d / %d)" % [g2.net_worth(), g.net_worth()])
	check(g2.lot(bar.id).is_open() and g2.lot(bar.id).v_level == 2, "établissement conservé")
	g.step_day()
	g2.step_day()
	check(g2.cash == g.cash, "même trésorerie le lendemain (%d / %d)" % [g2.cash, g.cash])
	check(is_equal_approx(g2.markets.price("crs"), g.markets.price("crs")), "même cours le lendemain")
