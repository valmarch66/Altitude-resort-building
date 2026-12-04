extends RefCounted
## Étape 6 (lot contenu) : nouvelles remontées (tapis, télécabine, téléphérique), nouveaux bâtiments,
## niveaux 4 et 5, déblocages ; sauvegarde sans perte (ADR-005).

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0, lane: int = Heightfield.Lane.CENTER) -> Vector2:
	return _h().fall_line(d, lane) + Vector2(side, 0.0)


func test_lift_kinds_order_and_specs() -> void:
	# Ordre figé : les sauvegardes stockent l'entier du type.
	runner.check(Lift.Kind.TBAR == 0 and Lift.Kind.CHAIR == 1, "anciens types inchangés")
	runner.check(Lift.Kind.CARPET == 2 and Lift.Kind.GONDOLA == 3 and Lift.Kind.CABLE_CAR == 4, "nouveaux types en fin d'énumération")
	var c: Dictionary = Lift.SPECS[Lift.Kind.CARPET]
	var g: Dictionary = Lift.SPECS[Lift.Kind.GONDOLA]
	var t: Dictionary = Lift.SPECS[Lift.Kind.CABLE_CAR]
	var ch: Dictionary = Lift.SPECS[Lift.Kind.CHAIR]
	runner.check(int(c["cost_base"]) < int(Lift.SPECS[Lift.Kind.TBAR]["cost_base"]) and float(c["speed"]) < 1.5, "tapis : lent et très bon marché")
	runner.check(float(g["speed"]) > float(ch["speed"]) and int(g["capacity"]) > int(ch["capacity"]) and int(g["cost_base"]) > int(ch["cost_base"]), "télécabine : rapide, gros débit, chère")
	runner.check(float(t["max_len"]) > float(g["max_len"]) and float(t["pylon_span"]) > float(g["pylon_span"]) * 3.0, "téléphérique : très long, peu de pylônes")
	for k: int in Lift.SPECS:
		runner.check(Economy.LIFT_UPKEEP.has(k) and SkiArea.START_FAN.has(k), "%s : entretien et départs" % Lift.SPECS[k]["name"])
	runner.check((SkiArea.START_FAN[Lift.Kind.CARPET] as Array).size() == 1, "tapis : 1 départ")
	runner.check((SkiArea.START_FAN[Lift.Kind.GONDOLA] as Array).size() == 4 and (SkiArea.START_FAN[Lift.Kind.CABLE_CAR] as Array).size() == 4, "télécabine et téléphérique : 4 départs")


func test_new_lifts_build_on_relief() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var carpet: Lift = Lift.create(_h(), Lift.Kind.CARPET, _up(20.0, -150.0), _up(110.0, -150.0))
	runner.check(carpet.is_valid() and carpet.pylons.is_empty(), "tapis valide, sans pylône %s" % str(carpet.errors))
	var gondola: Lift = Lift.create(_h(), Lift.Kind.GONDOLA, _up(20.0, 70.0), _up(1400.0, 70.0))
	runner.check(gondola.is_valid() and gondola.pylons.size() >= 4, "télécabine valide (%d pylônes) %s" % [gondola.pylons.size(), str(gondola.errors)])
	var tram: Lift = Lift.create(_h(), Lift.Kind.CABLE_CAR, _up(20.0, 0.0, Heightfield.Lane.RIGHT), _up(1900.0, 0.0, Heightfield.Lane.RIGHT))
	runner.check(tram.is_valid(), "téléphérique valide %s" % str(tram.errors))
	runner.check(tram.pylons.size() < gondola.pylons.size(), "téléphérique : moins de pylônes (%d)" % tram.pylons.size())
	runner.check(tram.carrier_count() == 2, "téléphérique : deux cabines")
	var long_carpet: Lift = Lift.create(_h(), Lift.Kind.CARPET, _up(20.0, -150.0), _up(600.0, -150.0))
	runner.check(not long_carpet.is_valid(), "tapis trop long refusé")
	runner.check(area.add_lift(carpet) > 0, "tapis posé")
	# Depuis le tapis : verte seulement.
	var sp: Vector2 = area.start_points(carpet)[0]
	runner.check(area.lift_at_start(sp) == carpet, "départ du tapis retrouvé")
	var red: Piste = Piste.create(_h(), PackedVector2Array([sp, sp + Vector2(0.0, 60.0)]))
	red.difficulty = Piste.Difficulty.RED
	area.check_new_piste(red)
	var refused: bool = false
	for e: String in red.errors:
		refused = refused or e.contains("vertes")
	runner.check(refused, "piste rouge refusée depuis le tapis")


func test_lift_views_new_kinds() -> void:
	for k: int in [Lift.Kind.CARPET, Lift.Kind.GONDOLA, Lift.Kind.CABLE_CAR]:
		var l: Lift = Lift.create(_h(), k, _up(20.0, 70.0), _up(110.0 if k == Lift.Kind.CARPET else 1400.0, 70.0))
		l.id = 9 + k
		var v: LiftView = LiftView.new()
		v.heightfield = _h()
		v.build(l)
		v.commit()
		v._process(0.5)
		runner.check(v.carrier_count == l.carrier_count(), "%s : un agrès par emplacement" % l.spec()["name"])
		runner.check(v.static_triangles > 0 and v.triangle_count() < 60000, "%s : %d triangles" % [l.spec()["name"], v.triangle_count()])
		v.free()


func test_new_buildings_catalog_and_models() -> void:
	var news: Array[String] = [BuildingCatalog.ALTITUDE_RESTAURANT, BuildingCatalog.SPORT_SHOP, BuildingCatalog.APRES_SKI,
		BuildingCatalog.RESIDENCE, BuildingCatalog.LUXURY_HOTEL, BuildingCatalog.AQUATIC, BuildingCatalog.SHUTTLE, BuildingCatalog.FIRST_AID]
	for t: String in news:
		runner.check(BuildingCatalog.ORDER.has(t), "%s : au catalogue" % t)
		var f: String = BuildingCatalog.lock_feature(t)
		runner.check(ObjectiveCatalog.LOCKABLE.has(f), "%s : déblocage %s" % [t, f])
		var unlocked_by: bool = false
		for o: Dictionary in ObjectiveCatalog.CHAIN:
			unlocked_by = unlocked_by or (o["unlocks"] as Array).has(f)
		runner.check(unlocked_by, "%s : débloqué par un objectif" % t)
		runner.check(BuildingGlyphs.index_of(BuildingCatalog.glyph_of(t)) >= 0, "%s : pictogramme" % t)
	for t2: String in [BuildingCatalog.TICKETS, BuildingCatalog.HOTEL, BuildingCatalog.CHALET]:
		var m: Dictionary = BuildingModels.generate(t2, 5, 0.5, 3)
		var m3: Dictionary = BuildingModels.generate(t2, 3, 0.5, 3)
		runner.check(int(m["tris"]) > int(m3["tris"]) and int(m["tris"]) < 3600, "%s niveau 5 : rendu enrichi (%d triangles)" % [t2, int(m["tris"])])
	for f2: String in ["lift_carpet", "lift_gondola", "lift_cable_car", "building_level_4", "building_level_5"]:
		var by: bool = false
		for o2: Dictionary in ObjectiveCatalog.CHAIN:
			by = by or (o2["unlocks"] as Array).has(f2)
		runner.check(by, "%s : débloqué par un objectif" % f2)


func test_shuttle_brings_visitors_without_cars() -> void:
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	var before: Dictionary = v.totals()
	var spot: Building = v.find_spot(BuildingCatalog.SHUTTLE, VillageZones.target_for(_h(), BuildingCatalog.SHUTTLE, v.buildings[0].xz), 0)
	runner.check(spot != null and v.add_building(spot) > 0, "gare des navettes posée")
	var after: Dictionary = v.totals()
	runner.check(int(after["shuttle"]) > 0 and int(after["parking"]) == int(before["parking"]), "navettes : visiteurs sans place de parking")
	var sim: ResortSim = ResortSim.new()
	sim.setup(SkiArea.new(_h()), v.totals, 3)
	runner.check(sim._access_cap() >= float(after["parking"]) * 2.5 + float(after["beds"]) + float(after["shuttle"]) - 0.01, "accès augmenté par les navettes")


func test_altitude_restaurant_needs_summit() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var lift: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20.0, 60.0), _up(1100.0, 60.0))
	area.add_lift(lift)
	var v: Village = Village.new(_h())
	v.set_summit_sites(func() -> Array: return [Vector2(lift.top.x, lift.top.z)])
	var in_village: Building = Building.create(BuildingCatalog.ALTITUDE_RESTAURANT, v.buildable_rect().get_center())
	runner.check(not v.check_building(in_village), "refusé au village")
	var far: Building = Building.create(BuildingCatalog.ALTITUDE_RESTAURANT, _up(700.0, 60.0))
	runner.check(not v.check_building(far), "refusé loin d'une gare d'arrivée")
	var ok: bool = false
	var dir: Vector2 = Vector2(lift.top.x - lift.bottom.x, lift.top.z - lift.bottom.z).normalized()
	for d: float in [36.0, 48.0, 60.0, 75.0, 90.0]:
		for side: float in [-1.0, 1.0]:
			var b: Building = Building.create(BuildingCatalog.ALTITUDE_RESTAURANT, Vector2(lift.top.x, lift.top.z) + dir.orthogonal() * side * d)
			if v.check_building(b):
				ok = true
	runner.check(ok, "accepté près de la gare du haut")


func test_save_roundtrip_new_content_and_old_progress() -> void:
	var area: SkiArea = SkiArea.new(_h())
	area.add_lift(Lift.create(_h(), Lift.Kind.GONDOLA, _up(20.0, 70.0), _up(1400.0, 70.0)))
	area.add_lift(Lift.create(_h(), Lift.Kind.CARPET, _up(20.0, -150.0), _up(110.0, -150.0)))
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	var hotel: Building = null
	for b: Building in v.buildings:
		if b.type_id == BuildingCatalog.HOTEL:
			hotel = b
	hotel.level = 5
	var spot: Building = v.find_spot(BuildingCatalog.AQUATIC, VillageZones.target_for(_h(), BuildingCatalog.AQUATIC, v.buildings[0].xz), 0)
	v.add_building(spot)
	var area2: SkiArea = SkiArea.new(_h())
	area2.load_dict(JSON.parse_string(JSON.stringify(area.to_dict())))
	runner.check(area2.lifts.size() == 2 and area2.lifts[0].kind == Lift.Kind.GONDOLA and area2.lifts[1].kind == Lift.Kind.CARPET, "remontées nouvelles rechargées")
	var v2: Village = Village.new(_h())
	v2.load_dict(JSON.parse_string(JSON.stringify(v.to_dict())))
	runner.check(v2.get_building(hotel.id).level == 5 and v2.count_type(BuildingCatalog.AQUATIC) == 1, "niveau 5 et centre aquatique rechargés")
	# Type inconnu (sauvegarde d'une version future) : téléski par défaut, jamais de plantage.
	var odd: Lift = Lift.from_dict(_h(), {"id": 7, "kind": 99, "from": [area.lifts[0].bottom.x, area.lifts[0].bottom.z], "to": [area.lifts[0].top.x, area.lifts[0].top.z]})
	runner.check(odd.kind == Lift.Kind.TBAR, "type inconnu lu comme téléski")
	# Ancienne progression : les nouveaux déblocages des objectifs déjà finis sont accordés au chargement.
	var p: Progression = Progression.new()
	p.load_dict({"done": ["tickets_ready", "first_tbar", "first_piste", "open_day", "visitors_50"], "unlocked": ["lift_chair"]})
	runner.check(p.is_unlocked("lift_chair") and p.is_unlocked("lift_carpet") and p.is_unlocked("building_first_aid"), "anciens objectifs : nouveaux déblocages accordés")
	runner.check(not p.is_unlocked("lift_gondola"), "télécabine encore verrouillée")
