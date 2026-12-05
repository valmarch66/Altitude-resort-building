extends RefCounted
## Étape 10, lot O : sites de station (SiteCatalog), relief et domaine paramétrés.

var runner: Object

static var _cache: Dictionary = {}


func _hf(id: String) -> Heightfield:
	if not _cache.has(id):
		_cache[id] = Heightfield.for_site(id)
	return _cache[id] as Heightfield


## Le site d'origine est strictement inchangé : hauteurs échantillonnées avant le paramétrage
## (tests/fixtures/heights_origin.json, tools/dump_heights.gd).
func test_origin_heights_unchanged() -> void:
	var f: FileAccess = FileAccess.open("res://tests/fixtures/heights_origin.json", FileAccess.READ)
	var ref: Dictionary = JSON.parse_string(f.get_as_text()) as Dictionary
	var hs: Array = ref["heights"] as Array
	var step: int = int(ref["step"])
	for hf: Heightfield in [_hf("origin"), Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)]:
		var i: int = 0
		var worst: float = 0.0
		for z: int in range(0, hf.size, step):
			for x: int in range(0, hf.size, step):
				worst = maxf(worst, absf(hf.height_at_vertex(x, z) - float(hs[i])))
				i += 1
		runner.check(i == hs.size() and worst < 0.002, "relief d'origine identique (%d points, écart max %.4f m)" % [i, worst])
	var o: Heightfield = _hf("origin")
	runner.check(o.band(2) == Heightfield.difficulty_band(2) and o.suggest_zone(3) == o.fall_line(
			(Heightfield.difficulty_band(3).x + Heightfield.difficulty_band(3).y) * 0.5, Heightfield.Lane.RIGHT),
			"bandes et suggestions d'origine inchangées")
	runner.check(Domain.display_altitude(o, Heightfield.FLOOR_H) == 1450, "fond de vallée d'origine à 1 450 m")


func test_catalog_lists_four_sites() -> void:
	var ids: Array[String] = SiteCatalog.ids()
	for id: String in ["origin", "haute_altitude", "alpage", "grand_domaine"]:
		runner.check(ids.has(id), "site %s au catalogue" % id)
		var info: Dictionary = SiteCatalog.info(id)
		runner.check(String(info["name"]) != "" and int(info["top_alt"]) > int(info["village_alt"]), "infos de %s" % id)
	runner.check(int(SiteCatalog.info("haute_altitude")["village_alt"]) == 1850, "haute altitude : village à 1 850 m")
	runner.check(int(SiteCatalog.info("alpage")["village_alt"]) == 1100, "alpage : village à 1 100 m")
	runner.check(SiteCatalog.info("inconnu")["id"] == "origin", "id inconnu : site d'origine")


## Chaque nouveau site : une piste de chaque couleur se trace avec suggest_run (là où le site l'offre),
## altitudes affichées conformes au catalogue, téléski du tutoriel valide.
func test_each_site_offers_each_color() -> void:
	for id: String in ["haute_altitude", "alpage", "grand_domaine"]:
		var hf: Heightfield = _hf(id)
		var colors: int = 0
		for dif: int in 4:
			if not hf.has_band(dif):
				continue
			var p: Piste = Piste.create(hf, hf.suggest_run(dif))
			var ok: bool = p.is_valid() and p.difficulty == dif
			runner.check(ok, "%s : piste %s suggérée → %s (%.0f %%) %s" % [id, Piste.difficulty_name(dif),
				Piste.difficulty_name(p.difficulty), p.max_slope_pct, str(p.errors)])
			runner.check(hf.ski_domain_rect().has_point(hf.suggest_zone(dif)), "%s : zone %s dans le domaine" % [id, Piste.difficulty_name(dif)])
			if ok:
				colors += 1
		runner.check(colors == 4, "%s : quatre couleurs (%d)" % [id, colors])
		var info: Dictionary = SiteCatalog.info(id)
		var vil: Vector2 = hf.village_rect().get_center()
		var va: int = Domain.altitude_at(hf, vil)
		var top: int = Domain.display_altitude(hf, hf.summit_position().y)
		runner.check(absi(va - int(info["village_alt"])) < 25, "%s : village à %d m" % [id, va])
		runner.check(absi(top - int(info["top_alt"])) < 40, "%s : sommet à %d m (catalogue %d)" % [id, top, int(info["top_alt"])])
		var b: Rect2 = Village.new(hf).buildable_rect()
		var bottom: Vector2 = Vector2(b.get_center().x, b.position.y - 25.0)
		var lift: Lift = Lift.create(hf, Lift.Kind.TBAR, bottom, bottom + Vector2(0.0, -300.0))
		runner.check(lift.is_valid(), "%s : téléski du tutoriel valide %s" % [id, str(lift.errors)])


func test_site_characters() -> void:
	var ha: Heightfield = _hf("haute_altitude")
	var al: Heightfield = _hf("alpage")
	var gd: Heightfield = _hf("grand_domaine")
	runner.check(ha.glacier_height() > 0.0 and ha.summit_position().y > ha.glacier_height() + 300.0, "glacier sous le sommet")
	runner.check(al.glacier_height() < 0.0 and gd.glacier_height() < 0.0, "pas de glacier ailleurs")
	# Alpage : versants plus doux que la haute altitude (pente moyenne du centre jusqu'à d = 1 400 m).
	runner.check(_mean_slope(al, 1400.0) < _mean_slope(ha, 1400.0) - 3.0, "alpage plus doux (%.1f° < %.1f°)" % [
		_mean_slope(al, 1400.0), _mean_slope(ha, 1400.0)])
	runner.check(float(SiteCatalog.forest("alpage")["density"]) > float(SiteCatalog.forest("haute_altitude")["density"]), "alpage plus boisé")
	# Grand domaine : arête entre les deux vallées, abaissée en un col.
	var col: Vector2 = gd.fall_line(1120.0, Heightfield.Lane.CENTER)
	var ridge: Vector2 = gd.fall_line(1700.0, Heightfield.Lane.CENTER)
	var hc: float = gd.height_at(col.x, col.y)
	var west: Vector2 = gd.fall_line(1120.0, Heightfield.Lane.LEFT)
	var east: Vector2 = gd.fall_line(1120.0, Heightfield.Lane.RIGHT)
	runner.check(hc > gd.height_at(west.x, west.y) + 15.0 and hc > gd.height_at(east.x, east.y) + 15.0, "col au-dessus des deux vallées")
	var side: float = gd.height_at(col.x, col.y - 180.0)
	runner.check(side > hc + 40.0, "le col est un passage (arête plus haute au-dessus : %.0f > %.0f)" % [side, hc])
	runner.check(gd.height_at(ridge.x, ridge.y) > hc + 150.0, "arête haute au-dessus du col")


func test_domain_for_site() -> void:
	for id: String in ["origin", "haute_altitude", "alpage", "grand_domaine"]:
		var dom: Domain = Domain.for_site(id, _hf(id))
		for s: int in Domain.count():
			runner.check(dom.sector_at(dom.sector_anchor(s)) == s, "%s : panneau de %s dans son secteur" % [id, dom.name_of(s)])
		dom.open_sector(2)
		var back: Domain = Domain.for_site(id, _hf(id))
		back.load_dict(dom.to_dict())
		runner.check(back.is_sector_open(2) and not back.is_sector_open(1), "%s : secteurs sauvegardés" % id)
		runner.check(dom.price_of(0) == 0 and dom.price_of(3) > dom.price_of(1), "%s : prix" % id)
	runner.check(Domain.for_site("origin", _hf("origin")).name_of(1) == Domain.sector_name(1), "noms d'origine inchangés")
	runner.check(Domain.for_site("grand_domaine", _hf("grand_domaine")).name_of(3) == "Le Col", "grand domaine : secteur du col")


func test_snow_per_site() -> void:
	var o: SnowCover = SnowCover.new()
	var o2: SnowCover = SnowCover.new()
	o2.apply_site("origin")
	runner.check(o2.depth_at(0, 2000.0) == o.depth_at(0, 2000.0) and o2.high_alt == SnowCover.HIGH_ALT, "neige d'origine inchangée")
	var ha: SnowCover = SnowCover.new()
	ha.apply_site("haute_altitude")
	var al: SnowCover = SnowCover.new()
	al.apply_site("alpage")
	runner.check(ha.depth_at(0, 1850.0) > al.depth_at(0, 1100.0), "plus de neige en haute altitude qu'à l'alpage")
	var a0: float = al.depth_at(0, 1100.0)
	var h0: float = ha.depth_at(0, 1850.0)
	for i: int in 3:
		ha.advance_day(ResortEvents.Weather.SUNNY, ResortEvents.NONE, 1)
		al.advance_day(ResortEvents.Weather.SUNNY, ResortEvents.NONE, 1)
	runner.check(a0 - al.depth_at(0, 1100.0) > h0 - ha.depth_at(0, 1850.0), "l'alpage fond plus vite")


func _mean_slope(hf: Heightfield, top_d: float) -> float:
	var sum: float = 0.0
	var n: int = 0
	var d: float = 100.0
	while d <= top_d:
		var p: Vector2 = hf.fall_line(d, Heightfield.Lane.CENTER)
		sum += hf.slope_deg(p.x, p.y)
		n += 1
		d += 50.0
	return sum / n
