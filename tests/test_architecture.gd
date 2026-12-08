extends RefCounted
## Étape 12 (agent « archi ») : catalogue enrichi, personnalisation des bâtiments, hôtellerie à étoiles
## (équipements, personnel, réputation, palace), rendu des variantes, sauvegardes anciennes intactes.

var runner: Object
var _hf: Heightfield = null

const NEW_TYPES: Array[String] = ["chalet_family", "chalet_luxury", "second_home", "apartments", "staff_housing",
	"residence_club", "hotel_boutique", "hotel_lodge", "hotel_grand", "bistro", "gourmet", "bar_lounge", "bakery",
	"boutique", "grocery", "kids_club", "guides_office", "sports_center", "pool", "ice_rink", "bus_station",
	"parking_covered", "town_hall", "police", "medical", "snow_clearing", "warehouse"]


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _b(type_id: String, id: int = 1, level: int = 1) -> Building:
	var b: Building = Building.create(type_id, Vector2(100.0 * id, 0.0), 0, level)
	b.id = id
	return b


func test_new_types_buildable_and_saved() -> void:
	var v: Village = Village.new(_h())
	v.add_starter_layout()
	var cats: Dictionary = {}
	for t: String in NEW_TYPES:
		runner.check(BuildingCatalog.has_type(t) and t in BuildingCatalog.ORDER, "%s au catalogue" % t)
		runner.check(BuildingCatalog.build_cost(t) > 0 and BuildingCatalog.upkeep(t, 1) > 0, "%s : coût et entretien" % t)
		var e: Dictionary = BuildingCatalog.effects(t, 1)
		var useful: bool = false
		for k: String in BuildingCatalog.EFFECT_KEYS:
			if int(e[k]) > 0:
				useful = true
		runner.check(useful, "%s : un effet chiffré" % t)
		runner.check(BuildingCatalog.zone_hint(t) in VillageZones.ALL, "%s : quartier conseillé" % t)
		cats[BuildingCatalog.category_of(t)] = int(cats.get(BuildingCatalog.category_of(t), 0)) + 1
		var b: Building = v.find_spot(t, VillageZones.target_for(_h(), t, v.buildable_rect().get_center()), 0)
		runner.check(b != null and v.add_building(b) > 0, "%s : constructible dans le village" % t)
	runner.check(int(cats.get(BuildingCatalog.CAT_CIVIC, 0)) >= 6, "onglet Ville : services municipaux et transports")
	runner.check(BuildingCatalog.types_in(BuildingCatalog.CAT_LODGING).size() >= 12, "hébergement : nombreuses variantes")
	# Sauvegarde : types et personnalisation relus à l'identique.
	var b0: Building = v.buildings[v.buildings.size() - 1]
	b0.custom = {"style": "savoyard", "shutter": 2}
	var d: Dictionary = v.to_dict()
	var v2: Village = Village.new(_h())
	v2.load_dict(d)
	runner.check(v2.buildings.size() == v.buildings.size(), "village relu complet")
	var r0: Building = v2.get_building(b0.id)
	runner.check(r0 != null and r0.custom == b0.custom and r0.type_id == b0.type_id, "personnalisation relue")


func test_old_fixtures_unchanged() -> void:
	for f: String in ["save_v1", "save_v1_advanced", "save_v2"]:
		var txt: String = FileAccess.get_file_as_string("res://tests/fixtures/%s.json" % f)
		var d: Variant = JSON.parse_string(txt)
		runner.check(d is Dictionary, "%s lisible" % f)
		var bs: Array = ((d as Dictionary).get("village", {}) as Dictionary).get("buildings", [])
		runner.check(not bs.is_empty(), "%s : des bâtiments" % f)
		for bd: Variant in bs:
			var b: Building = Building.from_dict(bd as Dictionary)
			runner.check(b.custom.is_empty() and not b.to_dict().has("cust"), "%s : %s sans personnalisation" % [f, b.type_id])
			runner.check(b.effects() == BuildingCatalog.effects(b.type_id, b.level) and b.upkeep() == BuildingCatalog.upkeep(b.type_id, b.level),
					"%s : %s mêmes chiffres qu'avant" % [f, b.type_id])
	var h: Hospitality = Hospitality.new()
	h.load_dict({"settings": {}})
	runner.check(h.reputation.is_empty() and h.prestige == 0.0, "ancien hôtel : réputation par défaut")


func test_customisation_effects() -> void:
	var c: Building = _b(BuildingCatalog.CHALET)
	var base: Dictionary = c.effects()
	var up0: int = c.upkeep()
	runner.check(BuildingStyle.options_for(c.type_id).size() >= 8, "chalet : style, façade, teinte, volets, toit, étages, balcons, terrasse, standing")
	runner.check(BuildingStyle.change_cost(c.type_id, c.custom, "style", "savoyard") > 0, "changer de style coûte")
	runner.check(BuildingStyle.set_option(c, "style", "savoyard") and int(c.effects()["night_price"]) > int(base["night_price"]), "savoyard : nuit plus chère")
	runner.check(c.upkeep() > up0, "savoyard : entretien plus élevé")
	BuildingStyle.set_option(c, "floors", 1)
	runner.check(int(c.effects()["beds"]) > int(base["beds"]), "étage en plus : plus de lits")
	runner.check(BuildingStyle.change_cost(c.type_id, c.custom, "floors", 2) < 0, "chalet : un étage de plus au maximum")
	var a0: int = int(c.effects()["attractiveness"])
	BuildingStyle.set_option(c, "balcony", true)
	runner.check(int(c.effects()["attractiveness"]) > a0, "balcons : attrait")
	BuildingStyle.set_option(c, "standing", "prestige")
	runner.check(int(c.effects()["attractiveness"]) >= a0 + 3, "standing prestige : attrait")
	BuildingStyle.set_option(c, "standing", "comfort")
	runner.check(not c.custom.has("standing"), "retour au défaut : clé retirée")
	# Harmonie : volets verts sur un chalet savoyard.
	var a1: int = int(c.effects()["attractiveness"])
	BuildingStyle.set_option(c, "shutter", 2)
	runner.check(int(c.effects()["attractiveness"]) == a1 + 1, "volets accordés au style : attrait +1")
	runner.check(int(c.custom["paid"]) > 0 and c.invested() > BuildingCatalog.build_cost(c.type_id), "personnalisation comptée dans l'investissement")
	# Terrasse d'un restaurant : plus de couverts.
	var r: Building = _b(BuildingCatalog.BISTRO, 2)
	var f0: int = int(r.effects()["food_capacity"])
	BuildingStyle.set_option(r, "terrace", true)
	runner.check(int(r.effects()["food_capacity"]) > f0, "terrasse : plus de couverts")
	runner.check(BuildingStyle.options_for(BuildingCatalog.PARKING).is_empty(), "parking : rien à personnaliser")
	runner.check(BuildingStyle.sanitize({"style": "x", "floors": "a", "amen": ["spa", "nope"]}) == {"amen": ["spa"]}, "lecture prudente")


func test_hotel_standing_and_amenities() -> void:
	var h: Hospitality = Hospitality.new()
	var eco: Economy = Economy.new()
	eco.set_money(1000000)
	var b: Building = _b(BuildingCatalog.HOTEL, 1, 3)
	runner.check(Hospitality.star_of(b) == 3, "hôtel niveau 3 : 3 étoiles par défaut")
	runner.check(h.stars_block(b, 4) != "", "4 étoiles : il faut un spa")
	runner.check(h.set_amenity(b, "restaurant", true, eco) == "" and h.set_amenity(b, "spa", true, eco) == "", "équipements construits")
	runner.check(eco.money < 1000000, "équipements payés")
	var p3: int = int(b.effects()["night_price"])
	var m0: int = eco.money
	runner.check(h.set_stars(b, 4, eco) == "" and Hospitality.star_of(b) == 4 and eco.money < m0, "4 étoiles : rénovation payée")
	runner.check(int(b.effects()["night_price"]) > p3, "4 étoiles : nuit plus chère")
	runner.check(Hospitality.staff_of(b) > Hospitality.base_staff(b) and Hospitality.extra_operating(b) > 0, "personnel et frais en plus")
	runner.check(h.stars_block(b, 5) != "", "5 étoiles : piscine et voiturier exigés")
	h.set_amenity(b, "pool", true, eco)
	h.set_amenity(b, "valet", true, eco)
	runner.check(h.set_stars(b, 5, eco) == "", "5 étoiles atteintes")
	runner.check(h.stars_block(b, 6) != "", "palace : ski aux pieds, agrandissement et réputation exigés")
	h.set_amenity(b, "ski_in", true, eco)
	runner.check(h.extend(b, eco) == "" and BuildingStyle.floors(b.custom) == 1, "agrandissement")
	h.reputation[str(b.id)] = 80.0
	runner.check(h.set_stars(b, 6, eco) == "" and Hospitality.star_of(b) == 6, "palace")
	runner.check(int(b.effects()["attractiveness"]) > int(BuildingCatalog.effects(b.type_id, 3)["attractiveness"]) + 20, "palace : attrait de la station")
	runner.check(h.set_stars(b, 2, eco) == "" and Hospitality.star_of(b) == 2, "baisser le standing est gratuit")
	var poor: Economy = Economy.new()
	poor.set_money(10)
	runner.check(h.set_amenity(_b(BuildingCatalog.HOTEL, 9), "spa", true, poor) != "", "sans argent : refusé")


func test_five_stars_strategic() -> void:
	# Même station : un 5 étoiles bien équipé fait venir une clientèle aisée en plus et le prestige.
	var eco: Economy = Economy.new()
	eco.set_money(1000000)
	var h: Hospitality = Hospitality.new()
	var lux: Building = _b(BuildingCatalog.HOTEL_GRAND, 1, 3)
	for a: String in ["restaurant", "spa", "pool", "valet"]:
		h.set_amenity(lux, a, true, eco)
	var std: Building = _b(BuildingCatalog.HOTEL, 2, 3)
	var list: Array[Building] = [lux, std]
	var r: Dictionary = h.simulate(list, 400, 30, true)
	runner.check(int(r["premium"]) > 0, "clientèle aisée attirée (%d)" % int(r["premium"]))
	runner.check(h.prestige > 0.0 and h.spend_bonus() > 0.0, "prestige : dépense des visiteurs en hausse")
	var row: Dictionary = r["rows"][0]
	runner.check(String(row["clientele"]).contains("aisée") and int(row["staff"]) > 0, "clientèle et personnel affichés")
	# Réputation : un 5 étoiles sans ses équipements perd la confiance des clients.
	var bare: Building = _b(BuildingCatalog.HOTEL_GRAND, 3, 3)
	var h2: Hospitality = Hospitality.new()
	for i: int in 5:
		h2.simulate([bare] as Array[Building], 300, 30 + i, true)
	runner.check(h2.rep_of(bare.id) < Hospitality.REP_DEFAULT, "équipements absents : réputation en baisse (%d)" % int(h2.rep_of(bare.id)))
	var d: Dictionary = h2.to_dict()
	var h3: Hospitality = Hospitality.new()
	h3.load_dict(d)
	runner.check(is_equal_approx(h3.rep_of(bare.id), h2.rep_of(bare.id)), "réputation sauvegardée")


func test_custom_views_budget_and_visible() -> void:
	for t: String in [BuildingCatalog.CHALET, BuildingCatalog.HOTEL, BuildingCatalog.HOTEL_GRAND, BuildingCatalog.HOTEL_LODGE,
			BuildingCatalog.APARTMENTS, BuildingCatalog.BISTRO, BuildingCatalog.RESTAURANT, BuildingCatalog.LUXURY_HOTEL]:
		var plain: Dictionary = BuildingModels.generate(t, 3, 0.5, 5)
		var full: Dictionary = {"style": "savoyard", "facade": "stone", "fcolor": 1, "shutter": 2, "roof": "slate",
			"floors": BuildingStyle.max_floors(t), "balcony": true, "terrace": true, "standing": "prestige"}
		if BuildingCatalog.is_hotel(t):
			full["stars"] = 6
			full["amen"] = ["restaurant", "spa", "pool", "valet", "ski_in"]
		var m: Dictionary = BuildingModels.generate(t, 3, 0.5, 5, full)
		runner.check(int(m["tris"]) < 3000, "%s tout personnalisé : %d triangles (< 3 000)" % [t, int(m["tris"])])
		runner.check(int(m["tris"]) != int(plain["tris"]), "%s : la personnalisation se voit" % t)
		var c2: Dictionary = BuildingModels.generate(t, 3, 0.5, 5, {"style": "contemporary", "roof": "metal", "facade": "render"})
		runner.check(int(c2["tris"]) < 3000 and (c2["mesh"] as ArrayMesh).get_surface_count() == 1, "%s contemporain : un seul maillage" % t)
	# Budget : chaque type, chaque niveau, tout personnalisé (avec et sans agrandissement) < 3 000 triangles.
	var worst: Dictionary = {"style": "savoyard", "facade": "stone", "fcolor": 1, "shutter": 2, "roof": "slate",
		"floors": 2, "balcony": true, "terrace": true, "standing": "prestige", "stars": 6,
		"amen": ["restaurant", "spa", "pool", "valet", "ski_in"]}
	var no_floor: Dictionary = worst.duplicate()
	no_floor.erase("floors")
	var over: PackedStringArray = PackedStringArray()
	for t2: String in BuildingCatalog.ORDER:
		for lv: int in range(1, BuildingCatalog.max_level(t2) + 1):
			for cu: Dictionary in [worst, no_floor]:
				var n: int = int(BuildingModels.generate(t2, lv, 0.5, 5, cu)["tris"])
				if n >= 3000:
					over.append("%s/%d=%d" % [t2, lv, n])
	runner.check(over.is_empty(), "budget de triangles tenu partout : %s" % ", ".join(over))
	runner.check(BuildingModels.ctx.is_empty() and BuildingKit.roof_snow == 1.0, "contexte remis à zéro après generate")


func test_sheet_customise_flow() -> void:
	var c: Building = _b(BuildingCatalog.CHALET_FAMILY)
	var choices: Array = BuildingSheet._choices(c.type_id, "fcolor", c.custom)
	runner.check(choices.size() == 4, "4 teintes de bois")
	runner.check(BuildingSheet._choices(c.type_id, "shutter", c.custom).size() == BuildingStyle.SHUTTER_TONES.size(), "teintes de volets")
	runner.check(BuildingSheet._choices(BuildingCatalog.HOTEL, "standing", {}).size() == 3, "standing proposé")
