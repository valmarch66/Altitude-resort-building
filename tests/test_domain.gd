extends RefCounted
## Secteurs achetables (Domain), altitudes affichées, migration : une partie existante garde tout.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func test_sectors_layout() -> void:
	var hf: Heightfield = _h()
	var dom: Domain = Domain.new(hf)
	runner.check(dom.sector_at(hf.village_rect().get_center()) == Domain.Sector.FRONT, "village : front de neige")
	runner.check(dom.sector_at(hf.fall_line(200.0)) == Domain.Sector.FRONT, "tablier débutant : front de neige")
	runner.check(dom.sector_at(hf.fall_line(800.0)) == Domain.Sector.FRONT, "bleue du centre : front de neige")
	runner.check(dom.sector_at(hf.fall_line(1500.0)) == Domain.Sector.CRETES, "rouge du centre : Les Crêtes")
	runner.check(dom.sector_at(hf.fall_line(1000.0, Heightfield.Lane.LEFT)) == Domain.Sector.SOLEIL, "gauche : Versant Soleil")
	runner.check(dom.sector_at(hf.fall_line(700.0, Heightfield.Lane.RIGHT)) == Domain.Sector.COMBE, "droite : Combe Noire")
	runner.check(dom.is_open(hf.fall_line(300.0)) and not dom.is_open(hf.fall_line(700.0, Heightfield.Lane.RIGHT)),
		"seul le front de neige est ouvert au départ")
	runner.check(dom.owned_count() == 0 and dom.locked_sectors().size() == 3, "trois secteurs à acheter")
	for s: int in Domain.count():
		runner.check(dom.sector_at(dom.sector_anchor(s)) == s, "panneau de %s dans son secteur" % Domain.sector_name(s))


func test_buy_rules() -> void:
	var dom: Domain = Domain.new(_h())
	var s: int = Domain.Sector.SOLEIL
	runner.check(dom.buy_block_reason(s, 0, 999999).contains("étoiles"), "étoiles requises")
	runner.check(dom.buy_block_reason(s, 5, 10).contains("manque"), "argent requis")
	runner.check(dom.buy_block_reason(s, 5, 999999) == "", "achat possible")
	runner.check(dom.open_sector(s) and dom.is_sector_open(s) and dom.owned_count() == 1, "secteur ouvert")
	runner.check(not dom.open_sector(s), "pas deux fois")
	var back: Domain = Domain.new(_h())
	back.load_dict(dom.to_dict())
	runner.check(back.is_sector_open(s) and back.owned_count() == 1, "sauvegarde relue")


func test_check_blocks_locked_construction() -> void:
	var hf: Heightfield = _h()
	var dom: Domain = Domain.new(hf)
	var a: Vector2 = hf.fall_line(560.0, Heightfield.Lane.RIGHT)
	var b: Vector2 = hf.fall_line(880.0, Heightfield.Lane.RIGHT)
	var l: Lift = Lift.create(hf, Lift.Kind.CHAIR, a, b)
	var n: int = l.errors.size()
	dom.check_lift(l)
	runner.check(l.errors.size() == n + 1 and l.errors[n].contains("Combe Noire"), "remontée refusée hors domaine : %s" % ", ".join(l.errors))
	var ok: Lift = Lift.create(hf, Lift.Kind.TBAR, hf.fall_line(20.0), hf.fall_line(290.0))
	var m: int = ok.errors.size()
	dom.check_lift(ok)
	runner.check(ok.errors.size() == m, "remontée du front de neige acceptée")


func test_existing_constructions_open_sector() -> void:
	var hf: Heightfield = _h()
	var area: SkiArea = SkiArea.new(hf)
	var l: Lift = Lift.create(hf, Lift.Kind.CHAIR, hf.fall_line(560.0, Heightfield.Lane.RIGHT), hf.fall_line(880.0, Heightfield.Lane.RIGHT))
	area.lifts.append(l)
	var dom: Domain = Domain.new(hf)
	var opened: Array[int] = dom.load_dict({}, area)
	runner.check(opened == [Domain.Sector.COMBE] and dom.is_sector_open(Domain.Sector.COMBE),
		"sauvegarde sans secteurs : la Combe Noire, déjà construite, est ouverte (%s)" % [opened])


## Vraie sauvegarde v1 : après migration, toutes les pistes et remontées gardées restent constructibles.
func test_v1_save_keeps_everything_in_domain() -> void:
	var d: Dictionary = SaveGame.read("res://tests/fixtures/save_v1.json")
	var hf: Heightfield = _h()
	var area: SkiArea = SkiArea.new(hf)
	var village: Village = Village.new(hf)
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	SaveGame.restore_world(d, area, village, sim)
	var dom: Domain = Domain.new(hf)
	dom.load_dict(d.get("domain", {}) if d.get("domain", {}) is Dictionary else {}, area)
	var all_ok: bool = true
	for p: Piste in area.pistes:
		var n: int = p.errors.size()
		dom.check_piste(p)
		all_ok = all_ok and p.errors.size() == n
	for l: Lift in area.lifts:
		var m: int = l.errors.size()
		dom.check_lift(l)
		all_ok = all_ok and l.errors.size() == m
	runner.check(area.pistes.size() + area.lifts.size() >= 2 and all_ok,
		"fixture v1 : %d pistes et %d remontées, toutes dans le domaine ouvert" % [area.pistes.size(), area.lifts.size()])


func test_display_altitudes() -> void:
	var hf: Heightfield = _h()
	var valley: int = Domain.altitude_at(hf, hf.village_rect().get_center())
	runner.check(absi(valley - 1450) <= 6, "village vers 1 450 m (%d)" % valley)
	var top: int = Domain.display_altitude(hf, hf.summit_position().y)
	runner.check(top >= 2800 and top <= 2950, "sommet vers 2 900 m (%d)" % top)
	runner.check(Domain.altitude_text(2310) == "2 310 m", "format « 2 310 m »")
	# Petite carte de test : mêmes altitudes affichées (mise à l'échelle).
	var small: Heightfield = Heightfield.new(61, 12.0, 7)
	var top_s: int = Domain.display_altitude(small, small.summit_position().y)
	runner.check(absi(top_s - top) < 120, "échelle conservée sur petite carte (%d / %d)" % [top_s, top])


## Étape 9 : front de neige élargi. Il contient tout l'ancien front de neige (480 m, 1 000-1 890 m,
## 1 240 m), les vertes des trois couloirs et le bas de la rouge du centre ; les autres secteurs restent à acheter.
func test_front_enlarged_superset() -> void:
	var hf: Heightfield = _h()
	var dom: Domain = Domain.new(hf)
	var k: float = hf.scale()
	var lost: int = 0
	var gained: int = 0
	for gz: int in range(0, 2880, 40):
		for gx: int in range(0, 2880, 40):
			var p: Vector2 = Vector2(gx, gz)
			var d: float = Heightfield.FOOT_Z - p.y
			var old_front: bool = d < 0.0 or (d < 480.0 and p.x >= 1000.0 and p.x <= 1890.0) \
					or (d >= 480.0 and p.x >= Domain.spur_x(0, d) and p.x <= Domain.spur_x(1, d) and d < 1240.0)
			var now_front: bool = dom.sector_at(p * k) == Domain.Sector.FRONT
			if old_front and not now_front:
				lost += 1
			if now_front and not old_front:
				gained += 1
	runner.check(lost == 0 and gained > 150, "front de neige élargi : %d points gagnés, %d perdus" % [gained, lost])
	runner.check(dom.sector_at(hf.fall_line(300.0, Heightfield.Lane.LEFT)) == Domain.Sector.FRONT, "verte de gauche : front de neige")
	runner.check(dom.sector_at(hf.fall_line(300.0, Heightfield.Lane.RIGHT)) == Domain.Sector.FRONT, "verte de droite : front de neige")
	runner.check(dom.sector_at(hf.fall_line(1380.0)) == Domain.Sector.FRONT, "bas de la rouge du centre : front de neige")
	runner.check(Domain.sector_price(Domain.Sector.SOLEIL) < Domain.sector_price(Domain.Sector.COMBE)
			and Domain.sector_price(Domain.Sector.COMBE) < Domain.sector_price(Domain.Sector.CRETES), "prix croissants des secteurs")


## Vraie partie avancée (fixture v1) : rien n'est perdu et la zone élargie est ouverte d'office.
func test_advanced_save_gains_enlarged_front() -> void:
	var d: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	var hf: Heightfield = _h()
	var area: SkiArea = SkiArea.new(hf)
	var village: Village = Village.new(hf)
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	SaveGame.restore_world(d, area, village, sim)
	var dom: Domain = Domain.new(hf)
	dom.load_dict(d.get("domain", {}) if d.get("domain", {}) is Dictionary else {}, area)
	var bad: int = 0
	for p: Piste in area.pistes:
		var n: int = p.errors.size()
		dom.check_piste(p)
		bad += p.errors.size() - n
	for l: Lift in area.lifts:
		var m: int = l.errors.size()
		dom.check_lift(l)
		bad += l.errors.size() - m
	runner.check(area.pistes.size() > 3 and bad == 0, "partie avancée : %d pistes, %d remontées, %d hors domaine" % [area.pistes.size(), area.lifts.size(), bad])
	runner.check(dom.is_open(hf.fall_line(1380.0)) and dom.is_open(hf.fall_line(300.0, Heightfield.Lane.LEFT)),
			"partie avancée : zone élargie ouverte")
