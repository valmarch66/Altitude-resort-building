extends RefCounted
## Étape 8, lot G : occupation par hébergement, prix de la nuit, services, séjours, marketing, panier moyen,
## ancienne sauvegarde rechargée sans perte.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _hotel(id: int, type_id: String = BuildingCatalog.HOTEL, level: int = 1) -> Building:
	var b: Building = Building.create(type_id, Vector2(100.0 * id, 0.0), 0, level)
	b.id = id
	return b


func test_occupancy_per_lodging() -> void:
	var h: Hospitality = Hospitality.new()
	var list: Array[Building] = [_hotel(1), _hotel(2, BuildingCatalog.CHALET)]
	var r: Dictionary = h.simulate(list, 200, 30, true)
	var rows: Array = r["rows"]
	runner.check(rows.size() == 2, "une ligne par hébergement")
	var row: Dictionary = rows[0]
	runner.check(int(row["beds"]) == 80 and int(row["occupied"]) > 0 and int(row["occupied"]) <= 80, "lits occupés (%d/80)" % int(row["occupied"]))
	runner.check(int(row["rate"]) == int(round(100.0 * float(row["occupied"]) / 80.0)), "taux = occupés / lits")
	runner.check(int(row["revenue"]) == int(row["occupied"]) * int(row["price"]), "recette = nuits × prix")
	runner.check(int(r["beds"]) == 90 and int(r["revenue"]) > 0, "total de la station")
	# Séjours : des clients restent la nuit suivante, même sans nouveaux visiteurs.
	var r2: Dictionary = h.simulate(list, 0, 31, true)
	runner.check(int(r2["occupied"]) > 0 and int(r2["occupied"]) < int(r["occupied"]), "séjours de plusieurs nuits (%d)" % int(r2["occupied"]))


func test_price_moves_occupancy() -> void:
	var h: Hospitality = Hospitality.new()
	var list: Array[Building] = [_hotel(1)]
	var base: int = int(h.simulate(list, 1000, 30, false)["occupied"])
	h.set_price_pct(1, 200)
	var dear: int = int(h.simulate(list, 1000, 30, false)["occupied"])
	runner.check(dear < base / 2, "trop cher : hôtel moins rempli (%d contre %d)" % [dear, base])
	h.set_price_pct(1, 80)
	var cheap: int = int(h.simulate(list, 1000, 30, false)["occupied"])
	runner.check(cheap >= base, "moins cher : au moins aussi rempli")
	runner.check(h.set_price_pct(1, 999) == Hospitality.PRICE_MAX_PCT, "prix borné")


func test_services_stars_campaigns() -> void:
	var h: Hospitality = Hospitality.new()
	var b: Building = _hotel(1, BuildingCatalog.HOTEL, 3)
	runner.check(Hospitality.stars_of(BuildingCatalog.HOTEL, 3) == 3 and Hospitality.stars_of(BuildingCatalog.LUXURY_HOTEL, 1) == 3, "étoiles liées au niveau")
	var p0: int = h.price_of(b)
	h.set_service(1, "breakfast", true)
	runner.check(h.price_of(b) > p0, "petit-déjeuner : prix acceptable plus haut")
	runner.check(h.service_satisfaction([b] as Array[Building]) > 0, "services : satisfaction")
	runner.check(h.start_campaign("national") and not h.start_campaign("national"), "une campagne à la fois par type")
	runner.check(h.demand_factor() > 1.0 and h.lodging_factor() > 1.0, "la publicité attire du monde")
	for i: int in 7:
		h.end_day()
	runner.check(not h.campaign_active("national"), "campagne finie après sa durée")
	h.set_offer("week", true)
	runner.check(h.average_stay(30) > Hospitality.BASE_STAY + 1.0 and h.charged_price(b) < h.price_of(b), "offre semaine : longs séjours, remise")


func test_resort_with_village_and_save() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	village.add_starter_layout()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.set_village(village)
	sim.economy.set_money(40000)
	var ov: Dictionary = sim.lodging_overview()
	runner.check((ov["rows"] as Array).size() == sim.lodgings().size(), "aperçu : tous les hébergements")
	runner.check(sim.launch_campaign("region") and sim.economy.money == 40000 - 1500, "campagne payée tout de suite")
	runner.check(not sim.launch_campaign("region"), "pas deux fois la même campagne")
	var rep: Dictionary = sim.economy.close_day(1, {}, 100, 60, [] as Array[String])
	runner.check(int((rep["expenses"] as Dictionary)["marketing"]) == 1500 and sim.economy.money == 38500, "publicité au bilan, payée une seule fois")
	var b: Dictionary = ResortSim.basket({"visitors": 100, "revenue": {"tickets": 3000, "food": 900, "lodging": 2000}})
	runner.check(int(b["tickets"]) == 30 and int(b["lodging"]) == 20 and int(b["total"]) == 59, "panier moyen par visiteur")
	if not sim.lodgings().is_empty():
		sim.set_lodging_price(sim.lodgings()[0].id, 130)
	sim.set_offer("family", true)
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var sim2: ResortSim = ResortSim.new()
	sim2.setup(area, village.totals, 7)
	sim2.load_dict(d)
	runner.check(sim2.hotel.campaign_active("region") and sim2.hotel.offer_active("family"), "marketing rechargé")
	if not sim.lodgings().is_empty():
		runner.check(sim2.hotel.price_pct(sim.lodgings()[0].id) == 130, "prix de la nuit rechargé")


func test_old_save_loads_without_loss() -> void:
	var raw: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.set_village(village)
	var money_before: int = int((((raw.get("resort", {}) as Dictionary).get("economy", {})) as Dictionary).get("money", -1))
	SaveGame.restore_world(raw, area, village, sim)
	var refund: int = maxi(0, int(raw.get("migration_refund", 0)))
	runner.check(sim.economy.money == money_before + refund, "argent conservé (%d = %d + %d)" % [sim.economy.money, money_before, refund])
	runner.check(sim.hotel.campaigns.is_empty() and sim.hotel.settings.is_empty(), "ancienne partie : prix conseillés, pas de campagne")
	var ov: Dictionary = sim.lodging_overview()
	runner.check((ov["rows"] as Array).size() == sim.lodgings().size() and sim.lodgings().size() > 0, "hébergements de l'ancienne partie listés (%d)" % sim.lodgings().size())
