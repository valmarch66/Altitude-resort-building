extends RefCounted
## Étape 9, lot « vie » : météo affichée, dameuses du soir, base motoneige (catalogue, emplacement,
## déblocage, recettes), compatibilité des anciennes parties.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func test_weather_look() -> void:
	var sunny: Vector2 = EventView.weather_look(ResortEvents.Weather.SUNNY)
	var fresh: Vector2 = EventView.weather_look(ResortEvents.Weather.FRESH_SNOW)
	var bad: Vector2 = EventView.weather_look(ResortEvents.Weather.BAD)
	var none: Vector2 = EventView.weather_look(ResortEvents.NONE)
	runner.check(sunny == Vector2.ZERO, "grand beau : ni neige ni nuages")
	runner.check(fresh.x >= 0.7 and fresh.y >= 0.5, "neige fraîche : vraie chute de neige, ciel bas")
	runner.check(bad.x >= fresh.x and bad.y >= fresh.y, "mauvais temps : au moins autant")
	runner.check(none.x > 0.0 and none.x < fresh.x, "sans météo : neige légère, temps couvert")


func test_groomers() -> void:
	runner.check(GroomerView.groomer_count(0, ResortStaff.Grooming.FULL) == 0, "pas de piste ouverte : pas de dameuse")
	var light: int = GroomerView.groomer_count(8, ResortStaff.Grooming.LIGHT)
	var full: int = GroomerView.groomer_count(8, ResortStaff.Grooming.FULL)
	runner.check(light >= 1 and full > light, "damage complet : plus de machines (%d contre %d)" % [full, light])
	runner.check(full <= GroomerView.MAX_GROOMERS, "nombre borné")
	var morning: float = GroomerView.freshness(540.0, 0.0, ResortStaff.Grooming.FULL)
	var afternoon: float = GroomerView.freshness(900.0, 0.0, ResortStaff.Grooming.FULL)
	runner.check(morning > 0.9 and afternoon < 0.05, "velours frais le matin, effacé l'après-midi")
	runner.check(GroomerView.freshness(540.0, 0.0, ResortStaff.Grooming.LIGHT) < morning, "damage léger moins net")
	runner.check(GroomerView.freshness(1100.0, 0.5, ResortStaff.Grooming.FULL) > 0.9, "damé au cœur de la nuit")


func test_snowmobile_catalog_and_site() -> void:
	var t: String = BuildingCatalog.SNOWMOBILE
	runner.check(t in BuildingCatalog.ORDER, "base motoneige au catalogue")
	runner.check(BuildingCatalog.category_of(t) == BuildingCatalog.CAT_LEISURE, "dans les Loisirs")
	runner.check(BuildingCatalog.build_cost(t) > 0 and BuildingCatalog.upkeep(t, 1) > 0, "coût et entretien")
	var e: Dictionary = BuildingCatalog.effects(t, 1)
	runner.check(int(e.get("leisure_capacity", 0)) > 0 and int(e.get("revenue_per_visitor", 0)) > 0, "recettes de loisirs")
	runner.check(ObjectiveCatalog.LOCKABLE.has(BuildingCatalog.lock_feature(t)), "déblocage par palier")
	var v: Village = Village.new(_h())
	var br: Rect2 = v.buildable_rect()
	var inside: Building = Building.create(t, br.get_center(), 0)
	runner.check(not v.check_building(inside), "refusée dans le village")
	var far: Building = Building.create(t, Vector2(br.get_center().x, br.position.y - 600.0), 0)
	runner.check(not v.check_building(far), "refusée loin de la station")
	var spot: Building = v.find_spot(t, Vector2(br.get_center().x, br.position.y - 60.0), 0)
	runner.check(spot != null, "une place au pied du domaine, juste au-dessus du village")
	if spot != null:
		runner.check(v.add_building(spot) > 0, "posée")
		var tot: Dictionary = v.totals()
		runner.check(int(tot["leisure_capacity"]) >= int(e["leisure_capacity"]), "capacité de loisirs comptée")
	for lv: int in [1, 2, 3]:
		runner.check(SnowmobileView.day_count(lv) > 0 and SnowmobileView.convoy_count(lv) >= SnowmobileView.day_count(lv),
				"niv %d : machines le jour et convoi le soir" % lv)


## Une partie déjà au palier 3 (objectif « Skieurs ravis » rempli) gagne le déblocage au rechargement.
func test_old_progress_unlocks_snowmobile() -> void:
	var p: Progression = Progression.new()
	runner.check(not p.is_unlocked("building_snowmobile"), "verrouillée en début de partie")
	p.load_dict({"done": ["happy_70"], "unlocked": ["building_shuttle"]})
	runner.check(p.is_unlocked("building_snowmobile"), "débloquée pour une ancienne partie au bon palier")
	p.load_dict({"done": [], "unlocked": []})
	runner.check(not p.is_unlocked("building_snowmobile"), "toujours verrouillée sans le palier")
