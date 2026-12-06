extends RefCounted
## Étape 12, ville vivante : emplois, logements, besoins, quartiers, trafic, paliers, ancienne sauvegarde.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _village() -> Village:
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	return v


func _add(v: Village, type_id: String) -> Building:
	if not BuildingCatalog.has_type(type_id):
		# Bâtiment pas encore au catalogue (ajouté par l'agent « archi ») : la table de la ville suffit.
		var x: Building = Building.create(type_id, Heightfield.VILLAGE_CENTER * _h().scale() + Vector2(40.0 * v.buildings.size(), 400.0))
		x.id = 9000 + v.buildings.size()
		v.buildings.append(x)
		return x
	var b: Building = v.find_spot(type_id, VillageZones.target_for(_h(), type_id, Heightfield.VILLAGE_CENTER * _h().scale()), 0)
	if b == null:
		b = Building.create(type_id, Heightfield.VILLAGE_CENTER * _h().scale() + Vector2(300.0, 300.0 + 30.0 * v.buildings.size()))
	v.add_building(b)
	return b


func _ctx(v: Village, extra: Dictionary = {}) -> Dictionary:
	var c: Dictionary = {"hf": _h(), "buildings": v.buildings, "lifts": 2, "pistes": 3, "instructors": 2,
		"patrollers": 2, "visitors": 300.0, "guests": float(v.totals()["beds"]) * 0.7, "car_share": 0.8, "snowy": false}
	c.merge(extra, true)
	return c


func test_hotel_changes_jobs_housing_traffic_and_appeal() -> void:
	var v: Village = _village()
	var city: CitySim = CitySim.new()
	var a: Dictionary = city.compute(_ctx(v))
	_add(v, BuildingCatalog.HOTEL)
	var b: Dictionary = city.compute(_ctx(v))
	runner.check(int(b["total_jobs"]) > int(a["total_jobs"]), "un hôtel crée des emplois (%d → %d)" % [a["total_jobs"], b["total_jobs"]])
	runner.check(int((b["jobs"] as Dictionary)["hotel"]) > int((a["jobs"] as Dictionary)["hotel"]), "emplois d'hôtel")
	runner.check(float(b["seasonal_need"]) >= float(a["seasonal_need"]), "autant ou plus de saisonniers à loger")
	runner.check(float(b["pressure"]) > float(a["pressure"]), "pression sur le logement (%.2f → %.2f)" % [a["pressure"], b["pressure"]])
	runner.check(float(b["cars"]) > float(a["cars"]), "plus de trafic (%.0f → %.0f)" % [a["cars"], b["cars"]])
	runner.check(float(b["guests"]) > float(a["guests"]), "plus de touristes logés")
	runner.check(float((b["tourists"] as Dictionary)["couples"]) > 0.0, "clientèle de l'hôtel : couples")
	runner.check(float(b["attract"]) != float(a["attract"]) or (b["cells"] as Array).size() >= (a["cells"] as Array).size(), "quartier touché")


func test_staff_housing_fills_jobs() -> void:
	var v: Village = _village()
	for i: int in 4:
		_add(v, BuildingCatalog.LUXURY_HOTEL)
	var city: CitySim = CitySim.new()
	var a: Dictionary = city.compute(_ctx(v))
	runner.check(float(a["staffing"]) < 1.0, "sans logements saisonniers : postes vacants (%.2f)" % float(a["staffing"]))
	runner.check(float(a["capacity_factor"]) >= CitySim.STAFF_FLOOR, "services tenus au moins à 75 %")
	var has_reason: bool = false
	for r: Dictionary in a["reasons"]:
		has_reason = has_reason or str(r["text"]).contains("Personnel introuvable")
	runner.check(has_reason, "plainte : personnel introuvable")
	for i2: int in 4:
		_add(v, CityAttributes.STAFF_HOUSING)
	_add(v, CityAttributes.BUS_STATION)
	var b: Dictionary = city.compute(_ctx(v))
	runner.check(float(b["staffing"]) > float(a["staffing"]), "logements du personnel : plus de postes pourvus (%.2f → %.2f)" % [a["staffing"], b["staffing"]])
	runner.check(float(b["staff_housing"]) > 0.0, "capacité de logement saisonnier")


func test_needs_and_municipal_services() -> void:
	var v: Village = _village()
	var city: CitySim = CitySim.new()
	city.pop = {"residents": 900.0, "seasonal": 200.0}
	var a: Dictionary = city.compute(_ctx(v, {"guests": 400.0, "visitors": 900.0}))
	runner.check(float((a["cover"] as Dictionary)["admin"]) < 0.8, "sans mairie : services publics insuffisants")
	var names: Array[String] = []
	for u: Dictionary in a["unmet"]:
		names.append(str(u["need"]))
	runner.check(names.has("safety") and names.has("health"), "besoins non couverts listés : %s" % ", ".join(names))
	_add(v, CityAttributes.TOWN_HALL)
	_add(v, CityAttributes.POLICE)
	_add(v, CityAttributes.MEDICAL)
	var b: Dictionary = city.compute(_ctx(v, {"guests": 400.0, "visitors": 900.0}))
	for n: String in ["admin", "safety", "health"]:
		runner.check(float((b["cover"] as Dictionary)[n]) > float((a["cover"] as Dictionary)[n]), "service municipal : %s mieux couvert" % n)


func test_traffic_snow_clearing() -> void:
	var v: Village = _village()
	var city: CitySim = CitySim.new()
	var dry: Dictionary = city.compute(_ctx(v, {"visitors": 700.0}))
	var snowy: Dictionary = city.compute(_ctx(v, {"visitors": 700.0, "snowy": true}))
	runner.check(float(snowy["congestion"]) > float(dry["congestion"]), "route enneigée : plus de bouchons")
	_add(v, CityAttributes.SNOW_CLEARING)
	var cleared: Dictionary = city.compute(_ctx(v, {"visitors": 700.0, "snowy": true}))
	runner.check(float(cleared["congestion"]) < float(snowy["congestion"]), "déneigement : moins de bouchons")
	runner.check(float(cleared["demand_factor"]) >= float(snowy["demand_factor"]), "déneigement : demande préservée")


func test_districts_noise_and_historic_core() -> void:
	var k: float = _h().scale()
	var c: Vector2 = Heightfield.VILLAGE_CENTER * k
	var list: Array[Building] = []
	list.append(Building.create(BuildingCatalog.PLAZA, c + Vector2(6.0, 6.0)))
	list.append(Building.create(BuildingCatalog.CHALET, c + Vector2(-150.0, 60.0)))
	list.append(Building.create(BuildingCatalog.APRES_SKI, c + Vector2(-150.0 + CityDistricts.CELL, 60.0)))
	var cells: Array[Dictionary] = CityDistricts.classify(_h(), list)
	var by: Dictionary = {}
	for cell: Dictionary in cells:
		by[str(cell["district"])] = cell
	runner.check(by.has(CityDistricts.HISTORIC), "la place au centre : centre historique")
	runner.check(by.has(CityDistricts.APRES_SKI), "quartier après-ski")
	runner.check(by.has(CityDistricts.TRADITIONAL) and bool((by[CityDistricts.TRADITIONAL] as Dictionary)["conflict"]), "chalet voisin de l'après-ski : gêné par le bruit")
	runner.check(float((by[CityDistricts.HISTORIC] as Dictionary)["land"]) > float(CityDistricts.SPECS[CityDistricts.LOGISTICS]["land"]), "foncier : centre > logistique")
	for d: String in CityDistricts.ALL:
		runner.check(CityDistricts.SPECS.has(d) and CityDistricts.district_name(d) != "", "quartier décrit : %s" % d)


func test_tiers_need_population_and_town_hall() -> void:
	var v: Village = _village()
	var city: CitySim = CitySim.new()
	var a: Dictionary = city.compute(_ctx(v, {"guests": 20.0}))
	runner.check(int(a["tier"]) <= 1, "petite commune : hameau ou village (%s)" % a["tier_name"])
	city.pop = {"residents": 700.0, "seasonal": 150.0}
	var b: Dictionary = city.compute(_ctx(v, {"guests": 200.0}))
	runner.check(int(b["tier"]) == 1, "sans mairie : pas de station (%s)" % b["tier_name"])
	runner.check(str(b["next_tier"]).contains("mairie"), "palier suivant expliqué : %s" % b["next_tier"])
	_add(v, CityAttributes.TOWN_HALL)
	var c: Dictionary = city.compute(_ctx(v, {"guests": 200.0}))
	runner.check(int(c["tier"]) == 2, "mairie : station (%s)" % c["tier_name"])
	runner.check(float(c["demand_factor"]) > float(b["demand_factor"]) * 1.01, "palier : plus de visiteurs")
	var r: Dictionary = city.end_day(c, 300.0, 200.0)
	runner.check(bool(r["tier_up"]) and city.tier_max == 2, "palier annoncé une fois")
	runner.check(not bool(city.end_day(c, 300.0, 200.0)["tier_up"]), "pas d'annonce répétée")
	runner.check(int(c["tax"]) > 0, "taxe de séjour à partir du village")


func test_growth_is_gradual_and_saved() -> void:
	var v: Village = _village()
	for i: int in 3:
		_add(v, CityAttributes.APARTMENTS)
	var city: CitySim = CitySim.new()
	city.pop = {"residents": 50.0, "seasonal": 0.0}
	var s: Dictionary = city.compute(_ctx(v))
	city.end_day(s, 300.0, 100.0)
	var r1: float = float(city.pop["residents"])
	runner.check(r1 > 50.0 and r1 < float(s["residents_target"]), "croissance progressive (%.0f vers %.0f)" % [r1, s["residents_target"]])
	var copy: CitySim = CitySim.new()
	copy.load_dict(JSON.parse_string(JSON.stringify(city.to_dict())) as Dictionary)
	runner.check(is_equal_approx(float(copy.pop["residents"]), r1) and copy.last_guests == 100.0, "aller-retour de sauvegarde")
	var empty: CitySim = CitySim.new()
	empty.load_dict({})
	runner.check(empty.pop.is_empty() and empty.tier_max == 0, "clé absente : valeurs par défaut")


func test_old_saves_get_a_population() -> void:
	for path: String in ["res://tests/fixtures/save_v1.json", "res://tests/fixtures/save_v1_advanced.json", "res://tests/fixtures/save_v2.json"]:
		var raw: Dictionary = SaveGame.read(path)
		var area: SkiArea = SkiArea.new(_h())
		var village: Village = Village.new(_h())
		var sim: ResortSim = ResortSim.new()
		sim.setup(area, village.totals, 7)
		sim.set_village(village)
		var money_before: int = int((((raw.get("resort", {}) as Dictionary).get("economy", {})) as Dictionary).get("money", -1))
		SaveGame.restore_world(raw, area, village, sim)
		var refund: int = maxi(0, int(raw.get("migration_refund", 0)))
		runner.check(sim.economy.money == money_before + refund, "%s : argent conservé" % path.get_file())
		var ci: Dictionary = sim.city_info()
		runner.check(not ci.is_empty() and float(ci["residents"]) > 50.0, "%s : habitants déduits (%.0f)" % [path.get_file(), float(ci.get("residents", 0.0))])
		runner.check(int(ci["total_jobs"]) > 0, "%s : emplois déduits (%d)" % [path.get_file(), int(ci.get("total_jobs", 0))])
		var sat: int = sim.satisfaction()
		runner.check(sat >= 0 and sat <= 100, "%s : satisfaction calculée" % path.get_file())
		var d: Dictionary = sim.to_dict()
		runner.check(d.has("city"), "%s : la ville est sauvegardée" % path.get_file())


func test_resort_day_report_and_taxes() -> void:
	var raw: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.set_village(village)
	SaveGame.restore_world(raw, area, village, sim)
	sim.city.pop = {"residents": 500.0, "seasonal": 80.0}
	sim.city.last_guests = 120.0
	var got: Array = []
	sim.day_ended.connect(func(r: Dictionary) -> void: got.append(r))
	var guard: int = 0
	while got.is_empty() and guard < 20000:
		sim.step(1.0)
		guard += 1
	runner.check(not got.is_empty(), "une journée passe")
	if got.is_empty():
		return
	var rep: Dictionary = got[0]
	runner.check(rep.has("city") and int((rep["city"] as Dictionary)["population"]) > 0, "rapport du soir : ville")
	runner.check(int((rep["revenue"] as Dictionary).get("taxes", 0)) > 0, "taxes locales encaissées (%d)" % int((rep["revenue"] as Dictionary).get("taxes", 0)))


func _loaded_sim() -> ResortSim:
	var raw: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.set_village(village)
	SaveGame.restore_world(raw, area, village, sim)
	return sim


func test_pedestrian_mix_follows_population() -> void:
	var sim: ResortSim = _loaded_sim()
	var weights: Dictionary = PedestrianView.mix_weights(sim.city_info())
	var walkers: Array[Dictionary] = []
	var rng: SimRng = SimRng.new(3)
	for i: int in 140:
		walkers.append({"pick": rng.next_float(), "color": Color.WHITE, "scale": 1.0, "profile": ""})
	PedestrianView.assign_profiles(walkers, weights)
	var counts: Dictionary = {}
	var kids: int = 0
	for w: Dictionary in walkers:
		counts[w["profile"]] = int(counts.get(w["profile"], 0)) + 1
		if float(w["scale"]) < 1.0:
			kids += 1
	runner.check(int(counts.get("couples", 0)) + int(counts.get("families", 0)) > int(counts.get("residents", 0)), "station touristique : surtout des touristes (%s)" % counts)
	runner.check(kids > 0, "des enfants dans les familles (%d)" % kids)
	var only_res: Dictionary = {"residents": 1.0}
	PedestrianView.assign_profiles(walkers, only_res)
	runner.check(walkers.all(func(w: Dictionary) -> bool: return w["profile"] == "residents"), "mélange suivi exactement")


func test_city_panel_builds() -> void:
	var sim: ResortSim = _loaded_sim()
	var p: CityPanel = CityPanel.new()
	p.sim = sim
	p.layout_size_override = Vector2(390, 844)
	p.simulated_safe_insets = Vector4(0, 47, 0, 34)
	(runner as SceneTree).root.add_child(p)
	if p._built_key < 0:
		p._relayout()
	var toggles: Array[bool] = []
	p.map_toggled.connect(func(on: bool) -> void: toggles.append(on))
	p.open_panel()
	runner.check(p.is_open(), "panneau Ville ouvert")
	var texts: PackedStringArray = PackedStringArray()
	for l: Node in p._content.find_children("*", "Label", true, false):
		texts.append((l as Label).text)
	var all: String = "\n".join(texts)
	for want: String in ["POPULATION", "EMPLOIS", "LOGEMENT", "BESOINS", "QUARTIERS", "Saisonniers", "Moniteurs"]:
		runner.check(all.contains(want), "panneau : %s" % want)
	(p.find_child("MapToggle", true, false) as Button).pressed.emit()
	runner.check(toggles == [true], "voir sur la carte")
	p.close_sheet()
	runner.check(toggles == [true, false], "fermer : calque masqué")
	p.free()
