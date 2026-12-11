extends RefCounted
## Étape 14, lot W : enseignes (salons de thé, restaurants), établissements dans les stations du groupe,
## réputation, améliorations, bâtiments posés dans la station, sauvegarde facultative dans group.json.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


var _hf: Heightfield


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _eco(money: int) -> Economy:
	var e: Economy = Economy.new()
	e.set_money(money)
	return e


func test_brand_creation_limits_and_names() -> void:
	var n: ChainNetwork = ChainNetwork.new()
	var names: Array[String] = n.name_choices(ChainBrand.TEA, 0)
	check(names.size() == 4 and names[0] != "", "quatre noms proposés (%s)" % [names])
	check(n.name_choices(ChainBrand.TEA, 0) == names, "proposition déterministe")
	var e: Economy = _eco(100000)
	var b: ChainBrand = n.create_brand(ChainBrand.TEA, names[0], 2, 0, e, 3)
	check(b != null and e.money == 100000 - ChainNetwork.BRAND_COST, "enseigne créée, dépôt payé")
	check(not n.name_choices(ChainBrand.TEA, 0).has(names[0]), "nom pris : plus proposé")
	check(n.create_brand(ChainBrand.RESTO, names[0], 0, 0, e, 3) == null, "nom en double refusé")
	n.create_brand(ChainBrand.RESTO, "La Table du Sommet", 0, 2, e, 3)
	n.create_brand(ChainBrand.RESTO, "Le Coin du Feu", 1, 1, e, 3)
	check(n.brands.size() == 3 and n.create_brand(ChainBrand.TEA, "Le Petit Chamois", 0, 0, e, 3) == null
		and n.last_error.contains("Trois"), "trois enseignes au plus")


func test_hourly_peaks_and_weather() -> void:
	var n: ChainNetwork = ChainNetwork.new()
	var e: Economy = _eco(500000)
	var tea: ChainBrand = n.create_brand(ChainBrand.TEA, "Le Flocon d'Or", 0, 0, e, 1)
	var resto: ChainBrand = n.create_brand(ChainBrand.RESTO, "La Table du Sommet", 1, 0, e, 1)
	var o: Dictionary = {"aware": 1.0}
	var inp: Dictionary = {"visitors": 400, "guests": 200, "weather": 0}
	var ts: Array = n.serve(tea, o, inp)["slots"]
	var rs: Array = n.serve(resto, o, inp)["slots"]
	var tpeak: float = ChainNetwork.slot_hour(_argmax(ts))
	check(tpeak >= 15.5 and tpeak <= 18.0, "thé : pic entre 15 h 30 et 18 h (%.2f)" % tpeak)
	var lunch: float = 0.0
	var dinner: float = 0.0
	var afternoon: float = 0.0
	for i: int in rs.size():
		var h: float = ChainNetwork.slot_hour(i)
		if h >= 11.5 and h <= 13.5:
			lunch = maxf(lunch, float(rs[i]))
		elif h >= 19.0 and h <= 20.5:
			dinner = maxf(dinner, float(rs[i]))
		elif h >= 15.0 and h <= 17.0:
			afternoon = maxf(afternoon, float(rs[i]))
	check(lunch > afternoon * 3.0 and dinner > afternoon * 3.0, "restaurant : pics à midi et le soir (%.1f, %.1f, %.1f)" % [lunch, dinner, afternoon])
	var sunny: int = int(n.serve(tea, o, inp)["customers"])
	var snowy: int = int(n.serve(tea, o, {"visitors": 400, "guests": 200, "weather": 2})["customers"])
	check(snowy > sunny, "mauvais temps : plus de monde au salon de thé (%d > %d)" % [snowy, sunny])
	check(int(n.serve(tea, o, {"visitors": 800, "weather": 0})["customers"]) > sunny, "plus de visiteurs, plus de clients")


func _argmax(a: Array) -> int:
	var best: int = 0
	for i: int in a.size():
		if float(a[i]) > float(a[best]):
			best = i
	return best


func test_outlets_reputation_and_upgrades() -> void:
	var n: ChainNetwork = ChainNetwork.new()
	var e: Economy = _eco(400000)
	var b: ChainBrand = n.create_brand(ChainBrand.RESTO, "Le Vieux Mélèze", 3, 1, e, 1)
	var money: int = e.money
	var oid: int = n.open_outlet(b.id, ResortGroup.ORIGIN, e, 1)
	check(oid > 0 and e.money == money - ChainNetwork.opening_cost(b, ResortGroup.ORIGIN), "ouverture payée")
	check(n.open_outlet(b.id, ResortGroup.ORIGIN, e, 1) == 0, "une seule fois par station")
	check(ChainNetwork.opening_cost(b, "elk_basin") > ChainNetwork.opening_cost(b, ResortGroup.ORIGIN), "station prestigieuse : ouverture plus chère")
	var first_aware: float = float(n.get_outlet(oid)["aware"])
	var rep0: float = b.reputation
	var inp: Dictionary = {ResortGroup.ORIGIN: {"visitors": 600, "guests": 250, "weather": 0}}
	var day1: Dictionary = n.simulate_day(inp, 2)
	check(int(day1["revenue"]) > 0 and int(day1["costs"]) > 0, "recette et coûts du jour (%s)" % [day1])
	for d: int in 10:
		n.simulate_day(inp, 3 + d)
	check(b.reputation > rep0, "réputation en hausse (%.1f → %.1f)" % [rep0, b.reputation])
	var o2: int = n.open_outlet(b.id, "alpage", e, 13)
	check(float(n.get_outlet(o2)["aware"]) > first_aware, "enseigne connue : meilleur départ dans une nouvelle station")
	var before: int = int(n.serve(b, n.get_outlet(oid), inp[ResortGroup.ORIGIN])["revenue"])
	check(n.buy_upgrade(b.id, "chef", e) and not n.buy_upgrade(b.id, "chef", e), "chef étoilé : achat unique")
	check(int(n.serve(b, n.get_outlet(oid), inp[ResortGroup.ORIGIN])["revenue"]) > before, "amélioration appliquée à tous les établissements")
	var sum: Dictionary = n.simulate_day(inp, 20)
	check((sum["by_site"] as Dictionary).has("alpage"), "station non jouée : fréquentation supposée et météo tirée")
	check(n.close_outlet(o2) and n.outlets.size() == 1, "fermeture")


func test_round_trip_and_old_group() -> void:
	var g: ResortGroup = ResortGroup.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/group_v13.json")))
	check(g.open.size() == 3 and g.treasury == 41200 and g.display_name("origin") == "Val Joli", "ancien group.json : rien de perdu")
	check(g.chains.is_empty() and not g.to_dict().has("chains"), "pas d'enseigne : clé absente")
	var e: Economy = _eco(200000)
	var b: ChainBrand = g.chains.create_brand(ChainBrand.TEA, "L'Heure Bleue", 4, 2, e, 5)
	g.chains.buy_upgrade(b.id, "pastry", e)
	g.chains.open_outlet(b.id, "neste", e, 5)
	g.chains.simulate_day({}, 6)
	var g2: ResortGroup = ResortGroup.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	var b2: ChainBrand = g2.chains.get_brand(b.id)
	check(b2 != null and b2.name == "L'Heure Bleue" and b2.standing == 2 and b2.has_upgrade("pastry"), "enseigne relue")
	check(g2.chains.outlets.size() == 1 and String(g2.chains.outlets[0]["site"]) == "neste", "établissement relu")
	check(g2.chains.next_id > int(g2.chains.outlets[0]["id"]), "identifiants sans collision")
	var bad: ResortGroup = ResortGroup.from_dict({"chains": {"brands": [{"id": "x"}, 4], "outlets": [{"id": 9, "brand": 77, "site": "?"}]}})
	check(bad.chains.is_empty(), "clé invalide : ignorée sans erreur")


func test_buildings_in_station_and_old_save() -> void:
	var raw: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.set_village(village)
	var money_before: int = int((((raw.get("resort", {}) as Dictionary).get("economy", {})) as Dictionary).get("money", -1))
	SaveGame.restore_world(raw, area, village, sim)
	var count: int = village.buildings.size()
	check(sim.economy.money == money_before + maxi(0, int(raw.get("migration_refund", 0))), "ancienne partie : argent intact")
	var n: ChainNetwork = ChainNetwork.new()
	check((n.sync_village(village, ResortGroup.ORIGIN, village.buildable_rect().get_center())["added"] as Array).is_empty()
		and village.buildings.size() == count, "sans enseigne : village inchangé")
	var e: Economy = _eco(300000)
	var b: ChainBrand = n.create_brand(ChainBrand.TEA, "Le Flocon d'Or", 0, 1, e, 1)
	var oid: int = n.open_outlet(b.id, ResortGroup.ORIGIN, e, 1)
	var r: Dictionary = n.sync_village(village, ResortGroup.ORIGIN, village.buildable_rect().get_center())
	check((r["added"] as Array).size() == 1, "salon de thé posé dans la station")
	var bd: Building = village.get_building(int((r["added"] as Array)[0]))
	check(bd.type_id == BuildingCatalog.CHAIN_TEAROOM and int(bd.custom["chain_outlet"]) == oid
		and String(bd.custom["chain_color"]) == ChainNetwork.color_of(b).to_html(false), "bâtiment à la couleur de l'enseigne")
	# Le village sauvegardé garde l'établissement ; un second accord ne pose rien de plus.
	var v2: Village = Village.new(_h())
	v2.load_dict(village.to_dict())
	check((n.sync_village(v2, ResortGroup.ORIGIN, Vector2.ZERO)["added"] as Array).is_empty()
		and n.outlet_of_building(v2.get_building(bd.id)).get("id", 0) == oid, "rechargé : même bâtiment")
	n.close_outlet(oid)
	check((n.sync_village(v2, ResortGroup.ORIGIN, Vector2.ZERO)["removed"] as Array).size() == 1, "établissement fermé : bâtiment retiré")
