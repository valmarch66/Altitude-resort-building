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
