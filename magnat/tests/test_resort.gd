extends RefCounted
## La station appartient au joueur (sim/resort.gd) : forfait, recettes, équipements ; cofinancement et foncier (sim/city.gd).

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _hameau() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	return g


func test_new_start() -> void:
	var g: Game = _hameau()
	check(g.cash == 1000000, "un million au départ")
	check(g.city.domain.lifts.size() == 1 and g.city.domain.pistes.size() == 1, "une remontée, une piste")
	check(g.city.rounds.is_empty() and g.city.civic.is_empty(), "ni rond-point ni équipement")
	for b: Building in g.buildings:
		check(g.city.road_access(City.parcel_at(b.x, b.z)), "%s donne sur une rue" % b.name)


func test_pass_price() -> void:
	var g: Game = _hameau()
	var d: SkiDomain = g.city.domain
	var fair: int = Resort.fair_price(d)
	check(fair >= 18 and fair <= 30, "prix juste de départ plausible (%d)" % fair)
	var ok: Dictionary = Resort.month_result(d, g.city, 1, fair)
	check(int(Resort.month_result(d, g.city, 1, fair * 2)["riders"]) < int(ok["riders"]) / 2, "un forfait hors de prix vide les pistes")
	check(int(ok["net"]) > 0, "février rapporte (%d)" % int(ok["net"]))
	check(int(Resort.month_result(d, g.city, 4)["net"]) < 0, "mai coûte")
	var y: int = Resort.year_net(d, g.city, Resort.best_price(d, g.city))
	check(y > 15000 and y < 200000, "une année de la petite station rapporte un peu (%d)" % y)
	Resort.set_price(g, d, 500)
	check(d.pass_price == Resort.PRICE_MAX, "prix borné")


func test_month_close_and_save() -> void:
	var g: Game = _hameau()
	var cash: int = g.cash
	for i: int in 60:
		g.step_day()
	check(g.city.domain.history.size() == 2, "deux mois de comptes")
	check(int(g.last_report["resort"]) == g.city.domain.history[1], "le bilan montre le domaine")
	check(g.cash != cash, "la caisse rejoint la trésorerie")
	g.city.domain.works["school"] = 3
	g.city.domain.pass_price = 31
	g.city.credits.append({"name": "École", "left": 50000, "rate": 4.0, "monthly": 900})
	var g2: Game = Game.new()
	g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary)
	check(g2.city.domain.pass_price == 31 and int(g2.city.domain.works["school"]) == 3, "prix et travaux sauvegardés")
	check(g2.city.credit_debt() == 50000 and g2.city.treasury == g.city.treasury, "emprunts et caisse sauvegardés")


func test_old_save_gets_domain() -> void:
	var g: Game = _hameau()
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	(d["flags"] as Dictionary).erase("resort_owned")
	var ski: Dictionary = (d["city"] as Dictionary)["ski"]
	for k: String in ["pass_price", "works", "history"]:
		ski.erase(k)
	(d["city"] as Dictionary).erase("treasury")
	var g2: Game = Game.new()
	check(g2.from_dict(d), "ancienne partie chargée")
	check(g2.cash == g.cash, "trésorerie intacte")
	check(g2.flags.has("resort_owned") and String(g2.news[0]["text"]).contains("cède"), "la commune cède le domaine")
	check(g2.city.domain.pass_price == Resort.fair_price(g2.city.domain), "forfait au prix juste")


func test_upgrades() -> void:
	var g: Game = _hameau()
	var d: SkiDomain = g.city.domain
	for u: Dictionary in Resort.UPGRADES:
		var gain: int = Resort.upgrade_gain(d, g.city, String(u["id"]))
		check(not d.works.has(String(u["id"])), "l'estimation ne construit rien")
		check(gain < int(u["cost"]) * 1.2, "%s ne se rembourse pas en un an (%d)" % [String(u["name"]), gain])
	var a: float = Resort.appeal(d)
	check(Resort.build_upgrade(g, d, "school") == "", "école lancée")
	check(Resort.build_upgrade(g, d, "school") != "", "pas deux fois")
	for i: int in 21:
		g.step_day()
	check(Resort.has(d, "school") and Resort.appeal(d) > a, "école ouverte, domaine plus attirant")


func test_funding() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	var f: Dictionary = c.funding(g, "ecole", 260000, true)
	check(int(f["commune"]) + int(f["region"]) + int(f["you"]) == 260000, "chacun sa part")
	check(int(f["down"]) + int(f["loan"]) == int(f["you"]) and int(f["down"]) < int(f["you"]) / 5, "petit apport à crédit")
	c.treasury = 0
	check(int(c.funding(g, "ecole", 260000, false)["commune"]) == 0, "caisse vide : la commune ne peut rien")
	c.treasury = 150000
	var p: int = c.civic_spot(g, "mairie")
	var cash: int = g.cash
	check(c.start_build(g, "mairie", p, 0.0, {"credit": true}) == "", "mairie à crédit")
	check(cash - g.cash < 12000 and c.credits.size() == 1, "seul l'apport sort de la caisse")
	var debt: int = c.credit_debt()
	for i: int in 31:
		g.step_day()
	check(c.credit_debt() < debt, "la mensualité rembourse")
	check(c.treasury > 0, "la commune encaisse ses impôts")


func test_land_appreciates() -> void:
	var g: Game = _hameau()
	g.cash = 5000000
	var c: City = g.city
	var p: int = -1
	for q: int in City.parcel_count():
		if c.can_buy(q) == "" and c.road_access(q) and City.center(q).distance_to(City.CENTER) < 110.0:
			p = q
			break
	var price: int = c.parcel_price(g, p)
	var worth: int = g.net_worth()
	check(c.buy_parcel(g, p) == "", "terrain acheté")
	check(g.net_worth() == worth, "un terrain nu compte dans le patrimoine")
	var spot: int = -1
	for q2: int in City.parcel_count():
		if q2 != p and c.can_build(g, "parc", q2) == "" and City.center(q2).distance_to(City.center(p)) < 70.0:
			spot = q2
			break
	var gain: int = c.gain_if_open(g, "parc", spot)
	check(gain > 0, "un parc à côté fera monter le terrain (%d)" % gain)
	check(c.start_build(g, "parc", spot, 0.0) == "", "parc lancé")
	for i: int in 40:
		g.step_day()
	check(c.parcel_price(g, p) > price * 1.05, "le terrain a pris de la valeur (%d puis %d)" % [price, c.parcel_price(g, p)])
	var cash: int = g.cash
	check(c.sell_parcel(g, p) == "" and g.cash > cash + price, "revendu avec une plus-value")
	check(c.sell_parcel(g, p) != "", "déjà vendu")


func test_parking_and_offers() -> void:
	var g: Game = _hameau()
	var d: SkiDomain = g.city.domain
	d.level = 5
	var fair: int = Resort.fair_price(d)
	var a: Dictionary = Resort.day_trips(d, 1, fair)
	check(float(a["want"]) > float(a["room"]) and float(a["come"]) <= float(a["room"]) + 1.0, "sans parking, on fait demi-tour")
	check(Resort.upgrade_error(g, d, "parking2") != "", "le grand parking demande le premier")
	g.cash = 9000000
	check(Resort.build_upgrade(g, d, "parking1") == "", "parking lancé")
	for i: int in 40:
		Resort.step_day(g, d)
	check(Resort.spots(d) == Resort.FREE_SPOTS + 70, "70 places de plus")
	check(float(Resort.day_trips(d, 1, fair)["come"]) > float(a["come"]), "plus de skieurs à la journée")
	check(Resort.upgrade_gain(d, g.city, "tickets") > 0, "le guichet rapporte")
	var n: int = 0
	for o: Dictionary in Resort.OFFERS:
		if Resort.offer_error(d, String(o["id"])) == "":
			Resort.toggle_offer(g, d, String(o["id"]))
			n += 1
	check(d.offers.size() == Resort.MAX_OFFERS and n == Resort.MAX_OFFERS, "trois offres à la fois")
	check(float(Resort.offer_effect(d)["crowd"]) > 1.0, "les offres attirent")
	check(int(Resort.month_result(d, g.city, 1)["promo"]) > 0, "les offres ont un coût")
