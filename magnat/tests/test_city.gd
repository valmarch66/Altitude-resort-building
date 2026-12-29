extends RefCounted
## Mode « Hameau » : routes, zonage, achat de parcelle, construction, croissance, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _hameau() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	return g


## Première parcelle de la commune, desservie et constructible.
func _free_parcel(g: Game) -> int:
	for p: int in City.parcel_count():
		if g.city.can_buy(p) == "" and g.city.road_access(p):
			return p
	return -1


func test_hameau_start() -> void:
	var g: Game = _hameau()
	check(g.city != null, "ville créée")
	check(g.cash == WorldGen.HAMEAU_CASH, "trésorerie de départ")
	check(g.buildings.size() == WorldGen.HAMEAU_HOUSES.size(), "six vieilles maisons (%d)" % g.buildings.size())
	check(g.city.roads.size() > 20, "une route de départ (%d tronçons)" % g.city.roads.size())
	check(g.city.tier == 0 and g.city.tier_name() == "Hameau", "rang hameau")
	check(g.city.pop > 5 and g.city.pop < 80, "quelques habitants (%d)" % g.city.pop)
	check(g.listings().size() >= 2, "des biens à vendre")
	var bad: int = 0
	for b: Building in g.buildings:
		if not g.city.road_access(City.parcel_at(b.x, b.z)):
			bad += 1
	check(bad == 0, "chaque maison donne sur la route")


func test_road_and_zone() -> void:
	var g: Game = _hameau()
	var n0: int = g.city.roads.size()
	var cash0: int = g.cash
	var path: Array[int] = City.road_path(Vector2i(13, 14), Vector2i(17, 14))
	check(path.size() == 4, "tracé de 4 tronçons")
	check(g.city.road_cost(path) == 4 * City.ROAD_COST, "coût affiché")
	check(g.city.build_road(g, Vector2i(13, 14), Vector2i(17, 14)) == "", "route tracée")
	check(g.city.roads.size() == n0 + 4 and g.cash == cash0 - 4 * City.ROAD_COST, "route payée")
	check(g.city.build_road(g, Vector2i(13, 14), Vector2i(17, 14)) != "", "pas de doublon")
	var p: int = City.pidx(15, 14)
	check(g.city.road_access(p), "parcelle desservie par la nouvelle rue")
	check(g.city.set_zone(g, p, City.Z_RES) == "" and g.city.zone[p] == City.Z_RES, "zonage résidentiel")
	check(g.city.demolish(g, p, -1) == "" and g.city.zone[p] == City.Z_NONE, "zonage effacé")
	var e: int = path[0]
	check(g.city.demolish(g, -1, e) == "" and not g.city.has_road(e), "tronçon démoli")
	check(g.city.set_zone(g, City.parcel_at(g.buildings[0].x, g.buildings[0].z), City.Z_COM) != "", "parcelle privée non zonable")


func test_buy_and_build() -> void:
	var g: Game = _hameau()
	var p: int = _free_parcel(g)
	check(p >= 0, "une parcelle à vendre")
	var price: int = g.city.parcel_price(g, p)
	check(price > 5000 and price < 60000, "prix de parcelle raisonnable (%s)" % Catalog.money(price))
	check(g.city.can_build(g, "chalet", p) != "", "pas de chantier sans la parcelle")
	check(g.city.buy_parcel(g, p) == "" and g.city.owner[p] == City.PLAYER, "parcelle achetée")
	var err: String = g.city.can_build(g, "chalet", p)
	check(err == "", "chalet possible : " + err)
	var nb: int = g.buildings.size()
	check(g.city.start_build(g, "chalet", p, 90.0) == "", "chantier lancé")
	check(g.buildings.size() == nb + 1 and g.buildings[nb].kind == "site", "chantier visible")
	check(g.city.is_empty(p) == false, "parcelle occupée")
	for i: int in int(City.item("chalet")["days"]) + 1:
		g.step_day()
	var b: Building = g.buildings[nb]
	check(b.kind == "chalet" and b.lots.size() == 1, "chalet livré (%s)" % b.kind)
	var l: Lot = g.lots[b.lots[0]]
	check(l.owner == 0 and l.is_new and l.loan_left > 0, "lot à vous, neuf, avec prêt")
	check(g.value_of(l) > 0, "valeur estimée")
	# Le système existant marche tel quel : location puis travaux.
	check(g.set_rent(l, "saison", g.fair_week(l)) == "", "mise en location")
	g.cash += 100000
	check(g.start_works(l, "spa", 1) == "", "travaux possibles")
	check(not b.is_plot(), "plus un chantier")


func test_place_and_rules() -> void:
	var g: Game = _hameau()
	var p: int = _free_parcel(g)
	check(g.city.can_build(g, "place", p) == "", "place publique sur parcelle communale")
	var price0: int = g.city.parcel_price(g, p + 1)
	check(g.city.start_build(g, "place", p, 0.0) == "", "place construite")
	check(g.city.feature[p] == City.F_PLACE, "place posée")
	check(g.city.parcel_price(g, p + 1) >= price0, "la place valorise la voisine")
	var far: int = City.pidx(2, 22)
	check(not g.city.road_access(far), "parcelle isolée")
	g.city.owner[far] = City.PLAYER
	check(g.city.can_build(g, "chalet", far).contains("route"), "pas de chantier sans route")


func test_growth_two_years() -> void:
	var g: Game = _hameau()
	var nb0: int = g.buildings.size()
	var pop0: int = g.city.pop
	for d: int in 720:
		if d % 30 == 0:
			g.city.autoplay(g)
		g.step_day()
	check(g.buildings.size() > nb0 + 8, "la ville grandit (%d bâtiments)" % g.buildings.size())
	check(g.city.pop > pop0 * 2, "habitants en hausse (%d -> %d)" % [pop0, g.city.pop])
	check(g.city.tier >= 1, "rang village atteint (%s)" % g.city.tier_name())
	check(g.city.built_npc > 0, "les promoteurs ont construit (%d)" % g.city.built_npc)
	check(g.buildings.size() < 90, "croissance mesurée pour le rendu (%d)" % g.buildings.size())


func test_hameau_save_roundtrip() -> void:
	var g: Game = _hameau()
	var p: int = _free_parcel(g)
	g.city.buy_parcel(g, p)
	g.city.start_build(g, "chalet", p, 0.0)
	g.city.build_road(g, Vector2i(13, 16), Vector2i(16, 16))
	g.city.set_zone(g, City.pidx(13, 15), City.Z_TOUR)
	for i: int in 10:
		g.step_day()
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	var g2: Game = Game.new()
	check(g2.from_dict(d), "partie du hameau chargée")
	check(g2.city != null, "ville rechargée")
	check(g2.city.roads.size() == g.city.roads.size(), "routes rechargées")
	check(g2.city.zone[City.pidx(13, 15)] == City.Z_TOUR, "zonage rechargé")
	check(g2.city.owner[p] == City.PLAYER and g2.city.is_player_site(g2.city.bld[p]), "chantier rechargé")
	check(g2.buildings.size() == g.buildings.size(), "pas de bâtiments de Val Sorbier ajoutés")
	check(absf(g2.price_factor - g.price_factor) < 0.0001, "coefficient du foncier")
	for i2: int in 80:
		g2.step_day()
	check(g2.building(g2.city.bld[p]).kind == "chalet", "le chantier se termine après chargement")


func test_station_save_untouched() -> void:
	# Val Sorbier : pas de ville, coefficient 1, une ancienne sauvegarde sans les nouvelles clés se charge.
	var g: Game = Game.new()
	g.new_game(7)
	check(g.city == null and g.price_factor == 1.0, "Val Sorbier sans ville")
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	check(not d.has("city"), "pas de clé ville dans la sauvegarde de Val Sorbier")
	d.erase("price_factor")
	var g2: Game = Game.new()
	check(g2.from_dict(d) and g2.city == null and g2.price_factor == 1.0, "ancienne sauvegarde chargée telle quelle")
	check(g2.district_price("centre") == g.district_price("centre"), "prix inchangés")
	check(SaveStore.path_for(true) != SaveStore.path_for(false), "fichiers de sauvegarde séparés")
	check(SaveStore.key_for(true) != SaveStore.key_for(false), "clés web séparées")


# =============================================================================================
# Cycle B : équipements publics, avenues, navettes, budget de la commune
# =============================================================================================

## Parcelle communale libre et desservie la plus proche d'un point.
func _commune_parcel_near(g: Game, at: Vector2, id: String) -> int:
	var best: int = -1
	var bd: float = INF
	for p: int in City.parcel_count():
		if g.city.owner[p] == City.COMMUNE and g.city.can_build(g, id, p) == "" and City.center(p).distance_to(at) < bd:
			bd = City.center(p).distance_to(at)
			best = p
	return best


func _open(g: Game, id: String, at: Vector2) -> int:
	g.cash += 500000
	var p: int = _commune_parcel_near(g, at, id)
	check(p >= 0 and g.city.start_build(g, id, p, 0.0) == "", "chantier public lancé : " + id)
	for i: int in int(City.item(id)["days"]) + 1:
		g.step_day()
	return p


func test_civic_mairie_and_ranks() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	var p: int = _commune_parcel_near(g, City.CENTER, "mairie")
	check(p >= 0, "une parcelle communale pour la mairie")
	check(c.permit_error("residence") != "" and c.can_build(g, "residence", p) != "", "pas de résidence sans mairie")
	c.pop = 100
	check(not c.tier_reached(1) and c.missing_for(1) == ["Mairie"], "Village : il manque la mairie")
	var cash0: int = g.cash
	check(c.start_build(g, "mairie", p, 0.0) == "", "mairie lancée")
	var full: int = int(City.item("mairie")["cost"])
	check(cash0 - g.cash > full / 3 and cash0 - g.cash < full * 0.6, "commune et région paient plus de la moitié (%d)" % (cash0 - g.cash))
	check(c.treasury == City.TREASURY_START - int(full * City.COMMUNE_SHARE), "la caisse de la commune a payé sa part")
	check(c.feature[p] == City.F_CIVIC and not c.is_empty(p), "parcelle occupée par le chantier")
	check(not c.has_civic("mairie") and c.has_civic("mairie", false), "en chantier, pas encore ouverte")
	check(c.can_build(g, "mairie", _commune_parcel_near(g, City.CENTER, "poste")) != "", "une seule mairie")
	var days: int = int(City.item("mairie")["days"])
	check(days >= 30 and days <= 60, "chantier de 1 à 2 mois (%d j)" % days)
	for i: int in days + 1:
		g.step_day()
	check(c.has_civic("mairie"), "mairie ouverte")
	check(c.permit_error("residence") == "" and c.permit_error("hotel") != "", "permis : résidence oui, hôtel sans caserne non")
	c.pop = 100
	check(c.tier_reached(1), "Village atteignable avec 100 habitants et la mairie")
	check(not c.tier_reached(2) and c.missing_for(2).size() == 2, "Commune : école et centre médical manquent")
	check(City.TIERS.size() == 4 and String(City.TIERS[3]["name"]) == "Station", "quatrième rang : Station")


func test_civic_value_and_demand() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	var b: Building = g.buildings[0]
	var bp: int = City.parcel_at(b.x, b.z)
	var l: Lot = g.lots[b.lots[0]]
	c.compute(g)
	var res0: float = c.civic_demand().x
	var v0: int = g.value_of(l)
	var w0: int = g.fair_week(l)
	var sp: int = _commune_parcel_near(g, City.center(bp), "ecole")
	var free: int = _free_parcel(g)
	var price0: int = c.parcel_price(g, sp + 1) if sp + 1 < City.parcel_count() else 0
	_open(g, "ecole", City.center(bp))
	check(c.covered("ecole", bp), "la maison est dans le rayon de l'école")
	check(c.service_bonus(bp) >= 0.069, "bonus de valeur de l'école (%.3f)" % c.service_bonus(bp))
	check(g.value_of(l) > int(float(v0) * 1.05), "valeur du bien en hausse (%d -> %d)" % [v0, g.value_of(l)])
	check(g.fair_week(l) > w0, "loyer de référence en hausse (%d -> %d)" % [w0, g.fair_week(l)])
	check(c.civic_demand().x >= res0 + 0.25, "l'école pousse la demande de logements (%.2f -> %.2f)" % [res0, c.civic_demand().x])
	if price0 > 0 and c.covered("ecole", sp + 1):
		check(c.parcel_price(g, sp + 1) > price0, "foncier en hausse autour")
	# Le bonus n'est appliqué qu'une fois aux lots.
	var v1: int = g.value_of(l)
	for i: int in 20:
		g.step_day()
	check(absf(float(g.value_of(l)) / float(v1) - 1.0) < 0.05, "bonus non cumulé dans le temps")
	# Office de tourisme : demande touristique ; saturation sans déchetterie.
	c.compute(g)
	var t0: float = c.civic_demand().z
	_open(g, "tourisme", City.CENTER)
	check(c.civic_demand().z >= t0 + 0.29, "l'office de tourisme attire des touristes")
	c.pop = 150
	check(c.saturated() and c.civic_demand().x < 0.0, "sans déchetterie la ville sature")
	_open(g, "dechets", Vector2(250, 200))
	c.pop = 150
	check(not c.saturated(), "déchetterie : plus de saturation")
	check(free >= 0, "parcelle libre")


func test_commune_budget() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	check(c.tax_share() == 0.0, "pas de part de taxe sans mairie")
	_open(g, "mairie", City.CENTER)
	_open(g, "parc", City.CENTER)
	check(c.tax_share() > 0.1, "part de taxe foncière avec mairie et parc (%.2f)" % c.tax_share())
	var bud: Dictionary = c.month_budget(g)
	check(int(bud["upkeep"]) == int(City.item("mairie")["upkeep"]) + int(City.item("parc")["upkeep"]), "entretien mensuel")
	check(int(bud["sub"]) > 0 and int(bud["tax"]) > 0, "subventions et taxe reversée")
	check(int(bud["net"]) == int(bud["tax"]) + int(bud["sub"]) + int(bud["fares"]) - int(bud["upkeep"]) - int(bud["lines"]), "solde cohérent")
	while g.day % Catalog.DAYS_PER_MONTH != Catalog.DAYS_PER_MONTH - 1:
		g.step_day()
	g.step_day()
	check(not c.budget.is_empty(), "bilan mensuel de la commune enregistré")


func test_avenue() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	var path: Array[int] = City.road_path(Vector2i(13, 14), Vector2i(16, 14))
	check(c.road_cost(path, City.ROAD_AVENUE) == 3 * City.AVENUE_COST, "avenue neuve plus chère")
	check(c.build_road(g, Vector2i(13, 14), Vector2i(16, 14)) == "", "rue tracée")
	check(c.road_cost(path, City.ROAD_AVENUE) == 3 * (City.AVENUE_COST - City.ROAD_COST), "élargir en avenue : la différence")
	var p: int = City.pidx(14, 14)
	var price0: int = c.parcel_price(g, p)
	var cash0: int = g.cash
	check(c.build_road(g, Vector2i(13, 14), Vector2i(16, 14), City.ROAD_AVENUE) == "", "rue élargie en avenue")
	check(g.cash == cash0 - 3 * (City.AVENUE_COST - City.ROAD_COST) and c.is_avenue(path[0]), "avenue payée")
	check(c.on_avenue(p) and c.parcel_price(g, p) > price0, "le foncier le long de l'avenue monte (%d -> %d)" % [price0, c.parcel_price(g, p)])
	check(c.build_road(g, Vector2i(13, 14), Vector2i(16, 14), City.ROAD_AVENUE) != "", "pas de doublon d'avenue")


func test_bus_line() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	c.build_road(g, Vector2i(13, 14), Vector2i(18, 14))
	var stops: Array = [Vector2i(13, 14), Vector2i(15, 14), Vector2i(18, 14)]
	check(c.line_error(g, [Vector2i(13, 14)]) != "", "il faut deux arrêts")
	check(c.line_error(g, [Vector2i(13, 14), Vector2i(2, 2)]) != "", "arrêt hors route refusé")
	check(c.line_route(stops).size() == 6, "itinéraire par la route (%d nœuds)" % c.line_route(stops).size())
	var p: int = City.pidx(15, 14)
	var price0: int = c.parcel_price(g, p)
	var cash0: int = g.cash
	check(c.open_line(g, stops) == "", "ligne ouverte")
	check(g.cash == cash0 - 3 * City.STOP_COST, "abris payés")
	check(c.served_by_line(p) and c.parcel_price(g, p) > price0, "parcelle desservie valorisée")
	check(c.civic_demand().z > 0.0, "la navette attire des touristes")
	var bud: Dictionary = c.month_budget(g)
	check(int(bud["lines"]) == City.LINE_MONTH + 3 * City.STOP_MONTH and int(bud["fares"]) > 0, "coût d'exploitation et recettes")
	var e: int = City.edge_key(14, 14, 0)
	check(c.edge_in_line(e) and c.demolish(g, -1, e) != "", "tronçon de la ligne protégé")
	c.close_line(g, 0)
	check(c.lines.is_empty() and c.demolish(g, -1, e) == "", "ligne fermée, tronçon démolissable")


func test_cycle_b_save() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	c.build_road(g, Vector2i(13, 14), Vector2i(18, 14), City.ROAD_AVENUE)
	c.open_line(g, [Vector2i(13, 14), Vector2i(18, 14)])
	var mp: int = _open(g, "mairie", City.CENTER)
	g.cash += 200000
	var sp: int = _commune_parcel_near(g, City.CENTER, "ecole")
	c.start_build(g, "ecole", sp, 90.0)
	g.step_day()
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	var g2: Game = Game.new()
	check(g2.from_dict(d) and g2.city != null, "partie rechargée")
	var c2: City = g2.city
	check(c2.has_civic("mairie") and c2.feature[mp] == City.F_CIVIC, "mairie rechargée")
	check(c2.has_civic("ecole", false) and not c2.has_civic("ecole") and int(c2.civic_at(sp)["left"]) == int(c.civic_at(sp)["left"]), "chantier d'école rechargé")
	check(c2.is_avenue(City.edge_key(14, 14, 0)), "avenue rechargée")
	check(c2.lines.size() == 1 and c2.lines[0][1] == Vector2i(18, 14), "ligne rechargée")
	check(c2.applied.size() == c.applied.size(), "coefficients de services rechargés")
	var l: Lot = g.lots[g.buildings[0].lots[0]]
	check(g2.value_of(g2.lots[l.id]) == g.value_of(l), "valeurs identiques après chargement")
	# Ancienne sauvegarde du Hameau (cycle A) : sans aucune des nouvelles clés.
	var old: Dictionary = JSON.parse_string(JSON.stringify(_hameau().to_dict())) as Dictionary
	var cd: Dictionary = old["city"]
	for k: String in ["avenues", "civic", "lines", "applied", "budget"]:
		cd.erase(k)
	var g3: Game = Game.new()
	check(g3.from_dict(old) and g3.city != null, "ancienne sauvegarde du Hameau chargée")
	check(g3.city.civic.is_empty() and g3.city.lines.is_empty() and g3.city.roads.size() > 20, "ville intacte, sans équipements")
	for i: int in 40:
		g3.step_day()
	check(g3.city.budget.is_empty(), "pas de budget sans équipements")
