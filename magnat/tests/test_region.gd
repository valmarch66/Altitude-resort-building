extends RefCounted
## Phase 6 : territoires, voyage sans perte, liaisons, services communs, secteurs, sauvegardes.

var runner: Object


func check(ok: bool, what: String) -> void:
	runner.call("check", ok, what)


func _rich(open: Array[int] = []) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(7)
	g.city.tier = 1
	g.cash = 60000000
	for p: int in open:
		check(g.region.found(g, p, 300000) == "", "ouverture de %s" % Region.pname(p))
	return g


func test_every_village_stands() -> void:
	City.relief = Terrain.height
	for p: int in Region.PLACES.size():
		var g: Game = Game.new()
		g.new_village(p, 5, 600000)
		check(City.place == p and g.city_name() == Region.pname(p), "territoire %d" % p)
		for b: Building in g.buildings:
			var q: int = City.parcel_at(b.x, b.z)
			check(q >= 0 and g.city.road_access(q) and g.city.buildable[q], "%s : %s sur une rue et sur un terrain bâtissable" % [g.city_name(), b.name])
		for q2: int in City.parcel_count():
			var c: Vector2 = City.center(q2)
			if City.lake_d(c.x, c.y) < 1.2:
				check(not g.city.buildable[q2], "rien ne se bâtit sur le lac")
				break
		check(not g.listings().is_empty(), "%s : des biens à vendre à l'arrivée" % g.city_name())
		check(g.city.domain.lifts.size() == 1 and g.city.domain.pistes.size() == 1, "une remontée et une piste")
		for d: int in 60:
			g.step_day()
		check(g.day == 60, "deux mois passent")
	City.place = 0


## Le fond de vallée d'origine n'a pas bougé (hauteurs relevées avant la phase 6) : les biens des parties en cours restent posés.
## Le versant des pistes (z < -242), élargi le 29 décembre à la demande de Valentin, est contrôlé à part.
func test_home_relief_unchanged() -> void:
	City.place = 0
	for e: Variant in HEIGHTS:
		var a: Array = e as Array
		check(absf(Terrain.height(float(a[0]), float(a[1])) - float(a[2])) < 0.001, "relief en %s, %s" % [a[0], a[1]])


const HEIGHTS: Array = [[-300.0, -214.0, 8.321], [-300.0, 131.0, -4.9843], [-237.9, -30.0, 1.5144], [-237.9, 315.0, -9.378], [-175.8, -191.0, 8.9931], [-175.8, 154.0, -5.8858], [-113.7, -7.0, -1.5625], [-113.7, 338.0, -12.9806], [-51.6, -168.0, 4.5736], [-51.6, 177.0, -6.9028], [10.5, 16.0, 0.2146], [10.5, 361.0, -11.2029], [72.6, -145.0, 5.9624], [72.6, 200.0, -5.9399], [134.7, 39.0, -1.5054], [196.8, -122.0, 11.6405], [196.8, 223.0, 0.7334], [258.9, 62.0, 16.7681], [500.0, 0.0, 126.3099], [-500.0, 100.0, 87.5088]]


func test_wide_ski_face() -> void:
	City.place = 0
	for x: float in [-450.0, -225.0, 0.0, 225.0, 450.0]:
		var foot: float = Terrain.height(x, -260.0)
		var top: float = Terrain.height(x, -900.0)
		check(top - foot > 150.0, "la montagne monte en x %d (%d m)" % [int(x), int(top - foot)])


func test_found_conditions() -> void:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(7)
	g.cash = 60000000
	check(g.region.found(g, 1, 300000) != "", "Arcelles doit d'abord être un village")
	g.city.tier = 1
	g.cash = 1900000
	check(g.region.found_error(g, 5, 300000) != "", "patrimoine exigé pour la station de prestige")
	g.cash = 60000000
	var w: int = g.group_worth()
	check(g.region.found(g, 1, 300000) == "", "fondation")
	check(g.region.found(g, 1, 300000) != "", "pas deux fois")
	check(g.cash == 60000000 - 750000, "droits et dotation payés une fois")
	check(absi(g.group_worth() - w) < 400000, "le patrimoine du groupe ne fond pas : %d puis %d" % [w, g.group_worth()])
	check(g.net_worth() < g.group_worth(), "le groupe compte les autres villages")


func test_travel_keeps_everything() -> void:
	var g: Game = _rich([1, 2])
	for d: int in 40:
		g.step_day()
	var a0: Dictionary = g.to_dict()
	var worth: int = g.group_worth()
	var placed: int = g.markets.value()
	check(g.region.travel(g, 1) == "", "départ")
	check(g.place == 1 and City.place == 1 and g.city_name() == "Soléane", "arrivée à Soléane")
	check(g.region.opened(g) == ([0, 1, 2] as Array[int]), "trois villages ouverts")
	check(absi(g.group_worth() - worth) < 2, "même patrimoine de groupe : %d / %d" % [worth, g.group_worth()])
	check(g.markets.value() == placed, "les placements suivent")
	check(g.region.travel(g, 0) == "", "retour")
	var a1: Dictionary = g.to_dict()
	(a0["city"] as Dictionary).erase("people")   # nombres d'habitants arrondis au centième à l'enregistrement
	(a1["city"] as Dictionary).erase("people")
	for k: String in ["cash", "day", "lots", "buildings", "city", "guide", "worth_history", "rng"]:
		check(JSON.stringify(a0[k]) == JSON.stringify(a1[k]), "aller-retour identique : %s" % k)


func test_away_villages_live() -> void:
	var g: Game = _rich([1])
	var v: Game = g.region.away[1]
	var l: Lot = v.listings()[0]
	check(v.buy(l, l.ask, 1.0, 20) == "", "achat à Soléane")
	v.set_rent(l, "annee", v.fair_month(l))
	var c0: int = v.cash
	for d: int in 95:
		g.step_day()
	check(v.day == g.day and g.place == City.place, "même calendrier")
	check(v.cash != c0, "la caisse de Soléane vit : %d puis %d" % [c0, v.cash])
	check(int(v.last_report["salary"]) == 0, "un seul salaire")
	# En jeu, les villages lointains sont rattrapés par petites étapes : même résultat.
	g.region.lazy = true
	for d2: int in 3:
		g.step_day()
	check(v.day == g.day - 3, "en attente")
	while g.region.tick(g):
		pass
	check(v.day == g.day and City.place == 0, "rattrapé")


func test_capital_and_pool() -> void:
	var g: Game = _rich([1])
	var v: Game = g.region.away[1]
	var sum: int = g.cash + v.cash
	check(g.region.transfer(g, 0, 1, 500000) == "" and g.cash + v.cash == sum and v.cash == 800000, "envoi")
	check(g.region.transfer(g, 1, 0, 900000) != "", "pas plus que la caisse")
	g.region.pool = true
	g.region.keep = 100000
	for d: int in 30:
		g.step_day()
	check(v.cash == 100000, "l'excédent remonte en fin de mois : %d" % v.cash)
	v.cash = -40000
	for d2: int in 30:
		g.step_day()
	check(v.cash >= 0, "le découvert est couvert : %d" % v.cash)


func test_links_and_services() -> void:
	var g: Game = _rich([1, 2])
	var a0: float = g.station_attract()
	check(g.region.build_link(g, 0, 1, "cable") != "", "pas de téléphérique sur cette route")
	check(g.region.build_link(g, 1, 2, "bus") != "", "pas de route directe Soléane-Valmire")
	check(g.region.build_link(g, 0, 1, "bus") == "", "autocar")
	for d: int in 21:
		g.step_day()
	check(g.group_charm > 0.0 and g.group_tour > 0.0, "la ligne attire")
	check(g.region.build_link(g, 0, 1, "train") == "" and g.region.links.size() == 1, "le train remplace l'autocar")
	var c0: int = g.city.item_cost(City.item("chalet")) if g.city.has_method("item_cost") else 0
	check(g.region.start_service(g, "marque") == "", "marque du groupe")
	check(g.region.start_service(g, "fiscal") != "", "l'intégration demande la holding")
	check(g.region.start_service(g, "achats") == "" and g.city.group_rebate > 0.0, "centrale d'achats %d" % c0)
	check(g.station_attract() > a0 or a0 > 95.0, "plus attractif")
	g.firms.structure = 2
	check(g.region.start_service(g, "fiscal") == "", "intégration fiscale avec la holding")
	(g.region.away[1] as Game).firms.deficit = 50000
	g.last_report["tax"] = 1000
	g.region._share_losses(g)
	check(g.firms.deficit >= 50000 and (g.region.away[1] as Game).firms.deficit == 0, "la perte de Soléane réduit l'impôt ici")


func test_sectors() -> void:
	var g: Game = _rich()
	check(Sectors.buy(g, "alpage") != "", "l'alpage attend la station")
	g.city.tier = 2
	for s: Dictionary in Sectors.LIST:
		var id: String = String(s["id"])
		var w: int = g.net_worth()
		check(Sectors.buy(g, id) == "" and g.net_worth() == w, "%s acheté, compté au patrimoine" % id)
		check(Sectors.buy(g, id) != "", "une seule fois")
		check(Sectors.build(g, id, String(((s["options"] as Array)[0] as Dictionary)["id"])) == "", "aménagement")
		check(Sectors.build(g, id, String(((s["options"] as Array)[1] as Dictionary)["id"])) != "", "un seul aménagement")
	for d: int in 130:
		g.step_day()
	check(Sectors.active(g.city).size() == 4, "quatre secteurs ouverts")
	check(Sectors.rebate(g.city) > 0.0, "la forêt baisse le prix des chantiers")
	for d2: int in 30:
		g.step_day()
	check(g.last_report.has("sectors"), "ligne au bilan")
	var h: Game = Game.new()
	check(h.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary) and h.city.sectors == g.city.sectors, "secteurs sauvegardés")


func test_saves() -> void:
	var g: Game = _rich([1, 3, 5])
	g.region.build_link(g, 0, 1, "bus")
	g.region.pool = true
	g.region.travel(g, 3)
	for d: int in 12:
		g.step_day()
	var t: String = JSON.stringify(g.to_dict())
	var h: Game = Game.new()
	check(h.from_dict(JSON.parse_string(t) as Dictionary), "relecture")
	check(h.place == 3 and h.region.opened(h) == ([0, 1, 3, 5] as Array[int]), "villages retrouvés")
	check(h.region.links.size() == 1 and h.region.pool, "liaisons et trésorerie retrouvées")
	check(h.group_worth() == g.group_worth(), "même patrimoine : %d / %d" % [h.group_worth(), g.group_worth()])
	var d1: Dictionary = h.to_dict()
	var d2: Dictionary = JSON.parse_string(t) as Dictionary
	for x: Dictionary in [d1, d2]:   # nombres d'habitants arrondis au centième à l'enregistrement
		(x["city"] as Dictionary).erase("people")
		for k: Variant in ((x["region"] as Dictionary)["away"] as Dictionary):
			(((x["region"] as Dictionary)["away"] as Dictionary)[k]["city"] as Dictionary).erase("people")
	var j1: Dictionary = JSON.parse_string(JSON.stringify(d1)) as Dictionary
	for k2: Variant in d2:
		check(JSON.stringify(j1.get(k2)) == JSON.stringify(d2[k2]), "sauvegarde stable : %s" % k2)
	check(JSON.stringify(JSON.parse_string(JSON.stringify(d1))) == JSON.stringify(d2), "sauvegarde stable")
	var z: String = SaveStore._pack(t)
	check(SaveStore._unpack(z) == t and SaveStore._unpack("{}") == "{}", "compression sans perte")
	check(z.length() < 900000, "taille dans le navigateur : %d signes au lieu de %d" % [z.length(), t.length()])
	# Une partie d'avant la phase 6 : aucune des nouvelles clés.
	var o: Game = Game.new()
	o.new_hameau(3)
	var d0: Dictionary = o.to_dict()
	d0.erase("place")
	d0.erase("region")
	(d0["city"] as Dictionary).erase("sectors")
	var o2: Game = Game.new()
	check(o2.from_dict(d0) and o2.place == 0 and o2.region != null and o2.region.away.is_empty() and o2.cash == o.cash, "ancienne partie reprise à Arcelles")
	City.place = 0


## Ce que le décor lit de la région : empreinte des liaisons, arrêt d'autocar relié au centre, temps qu'il fait reproductible.
func test_link_scenery() -> void:
	var g: Game = _rich([1, 2])
	var k0: String = LinksView.state_key(g)
	g.region.build_link(g, 0, 1, "bus")
	var k1: String = LinksView.state_key(g)
	check(k0 != k1, "une nouvelle ligne redessine le décor")
	for d: int in 21:
		g.step_day()
	check(LinksView.state_key(g) != k1, "l'ouverture aussi")
	var end: Vector2i = LinksView._road_end(g.city)
	check(end.x >= 0 and not g.city.node_edges(end).is_empty(), "l'arrêt est sur une rue")
	var wet: int = 0
	for d2: int in 120:
		check(Weather.snow_on(d2, 0, 1.0) == 0.0 and Weather.rain_on(d2, 0, 0.0) == 0.0, "ni neige l'été ni pluie l'hiver")
		wet += 1 if Weather.rain_on(d2, 0, 1.0) > 0.0 else 0
	check(wet > 3 and wet < 60, "de la pluie, pas tout l'été : %d jours" % wet)
	check(Weather.mist_on(4, 0, 0.55, 14.0) == 0.0, "la brume est levée l'après-midi")
	City.place = 0
