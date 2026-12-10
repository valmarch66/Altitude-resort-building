extends RefCounted
## Étape 13, lot U : dameuse pilotée, hélicoptère (secours, héliski), courses du stade, stations du monde,
## gains hors ligne, missions et succès ; les anciennes sauvegardes se rechargent sans changement.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d, Heightfield.Lane.CENTER) + Vector2(side, 0.0)


func _piste() -> Piste:
	var area: SkiArea = SkiArea.new(_h())
	var pts: PackedVector2Array = PackedVector2Array([_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)])
	var p: Piste = Piste.create(_h(), pts)
	area.add_piste(p)
	return p


func test_groomer_drive_raises_quality() -> void:
	var p: Piste = _piste()
	var g: PisteGrooming = PisteGrooming.new()
	g.quality[p.id] = 30.0
	var d: GroomerDrive = GroomerDrive.new()
	runner.check(d.setup(p), "séance prête")
	var c0: float = d.coverage()
	# Pilote automatique : suit le tracé vers le bas.
	var guard: int = 0
	while d.step(0.1, _steer(d)) and guard < 2000:
		guard += 1
	runner.check(d.time_left <= 0.0, "le chrono s'écoule")
	runner.check(d.coverage() > c0 + 0.2, "rouler dame des cellules (%.2f)" % d.coverage())
	var r: Dictionary = d.finish(g)
	runner.check(float(r["after"]) > 30.0 and g.quality_of(p.id) > 30.0, "la qualité monte (%.1f)" % float(r["after"]))
	runner.check(int(r["score"]) > 0, "score positif")
	# La nuit ne redescend pas une piste damée à la main sous sa valeur.
	var q: float = g.quality_of(p.id)
	g.night([p.id] as Array[int], ResortStaff.Grooming.LIGHT, ResortEvents.Weather.BAD)
	runner.check(g.quality_of(p.id) >= q - 0.01, "damage à la main gardé la nuit")
	runner.check(g.hand_groomed.is_empty(), "vidé au matin")


func _steer(d: GroomerDrive) -> Vector2:
	var i: int = mini(d.nearest_index() + 3, d.path.size() - 1)
	var to: Vector2 = Vector2(d.path[i].x, d.path[i].z) - d.pos
	var want: float = atan2(to.x, to.y)
	var diff: float = wrapf(want - d.heading, -PI, PI)
	return Vector2(clampf(-diff * 2.0, -1.0, 1.0), 0.8)


func test_helicopter_rescue_and_heliski() -> void:
	var h: HelicopterOps = HelicopterOps.new(5)
	var eco: Economy = Economy.new(40000)
	h.set_base(Vector3(0, 0, 0))
	h.start_day()
	runner.check(h.add_incident(Vector3(400, 50, 0), "Verte", 600.0), "un blessé")
	runner.check(h.dispatch_rescue(), "hélico envoyé")
	var t: int = 0
	while h.is_busy() and t < 1000:
		h.advance(0.1, 605.0, eco)
		t += 1
	runner.check(not h.is_busy() and h.total_rescues == 1, "aller-retour fait")
	runner.check(h.incident.is_empty(), "blessé pris en charge")
	var pts: int = 0
	for r: Dictionary in h.satisfaction_reasons():
		pts += int(r["points"])
	runner.check(pts > 0, "réponse rapide : satisfaction en hausse")
	runner.check(h.can_heliski() != "", "pas d'héliski sans héliport")
	runner.check(h.build_pad(Vector3(10, 0, 10), eco) and eco.money == 40000 - HelicopterOps.PAD_COST, "héliport payé")
	var m0: int = eco.money
	runner.check(h.start_heliski(Vector3(0, 900, -900)), "sortie héliski")
	t = 0
	while h.is_busy() and t < 2000:
		h.advance(0.1, 700.0, eco)
		t += 1
	runner.check(eco.money == m0 + HelicopterOps.heliski_income() and h.total_heliski == 1, "recette héliski")
	# Blessé oublié : mauvaise impression.
	h.start_day()
	h.add_incident(Vector3(1, 0, 1), "Rouge", 600.0)
	h.update_minutes(600.0 + HelicopterOps.EXPIRE_MIN + 1.0)
	runner.check(h.incident.is_empty() and int(h.satisfaction_reasons()[0]["points"]) < 0, "blessé oublié pénalisé")
	var h2: HelicopterOps = HelicopterOps.new()
	h2.load_dict(h.to_dict())
	runner.check(h2.has_pad and h2.total_rescues == 1 and h2.total_heliski == 1, "sauvegarde hélico")


func test_competition_race() -> void:
	var a: Dictionary = Competition.make_race(42, false, 260.0)
	var b: Dictionary = Competition.make_race(42, false, 260.0)
	runner.check(str(a) == str(b), "course déterministe")
	var rank: Array = a["ranking"]
	var racers: Array = a["racers"]
	runner.check(rank.size() == Competition.RACERS, "tous classés")
	for i: int in rank.size() - 1:
		runner.check(float(racers[int(rank[i])]["time"]) <= float(racers[int(rank[i + 1])]["time"]), "classement trié")
	var c: Competition = Competition.new()
	var eco: Economy = Economy.new(10000)
	runner.check(c.block_reason(3, false, 10000, false) != "", "pas de stade : refus")
	runner.check(not c.start(3, 1, false, true, 260.0, eco).is_empty(), "course du club")
	runner.check(eco.money == 10000 - Competition.CLUB_COST, "frais payés")
	runner.check(c.block_reason(3, true, 10000, false) != "", "une course par jour")
	var ev: ResortEvents = ResortEvents.new(1)
	var inc: int = c.finish(100, eco, ev, Vector3.ZERO)
	runner.check(inc == Competition.income_for(false, 100) and c.total_races == 1, "recette de course")
	runner.check(c.finish(100, eco, ev, Vector3.ZERO) == 0, "payée une fois")
	runner.check(Competition.time_text(61.234) == "1:01,23", "temps affiché (%s)" % Competition.time_text(61.234))


func test_world_sites_and_offline() -> void:
	for id: String in ResortGroup.WORLD_ORDER:
		runner.check(SiteCatalog.has(id) and ResortGroup.is_site(id), "site du monde %s" % id)
		var s: Dictionary = SiteCatalog.get_site(id)
		runner.check(s.has("relief") and s.has("sectors") and s.has("region"), "site complet %s" % id)
		runner.check(int(ResortGroup.SITES[id]["price"]) > 0, "prix d'ouverture %s" % id)
	runner.check(SiteCatalog.ids().size() == 4, "massif d'origine inchangé")
	var hf: Heightfield = Heightfield.for_site("fjellby")
	runner.check(hf.site_id == "fjellby" and hf.seed_value == 113, "relief à graine propre")
	var g: ResortGroup = ResortGroup.new()
	g.stats[ResortGroup.ORIGIN] = {"tier": 10}
	g.treasury = 200000
	runner.check(g.open_site("neste") and g.world_open_count() == 1, "station des Pyrénées ouverte")
	runner.check(not g.can_open("elk_basin"), "trésorerie insuffisante pour les Rocheuses")
	runner.check(g.shown_per_minute("elk_basin") > 0.0, "€/min annoncé")
	var g2: ResortGroup = ResortGroup.from_dict(g.to_dict())
	runner.check(g2.is_open("neste"), "groupe rechargé")
	runner.check(ResortGroup.offline_income(10.0, 60) == 0, "absence courte : rien")
	runner.check(ResortGroup.offline_income(10.0, 3600) == 600, "1 h à 10 €/min")
	runner.check(ResortGroup.offline_income(10.0, 48 * 3600) == 4800, "plafond de 8 h")
	runner.check(ResortGroup.offline_income(-5.0, 3600) == 0, "station en perte : rien")


func test_missions_and_achievements() -> void:
	var m: DailyMissions = DailyMissions.new()
	m.roll(4, 1.0, {"has_pad": false, "has_stadium": false})
	runner.check(m.today.size() == DailyMissions.PER_DAY, "trois missions")
	for t: Dictionary in m.today:
		runner.check(String(t["id"]) != "heliski" and String(t["id"]) != "race", "missions possibles seulement")
	var m2: DailyMissions = DailyMissions.new()
	m2.roll(4, 1.0, {"has_pad": false, "has_stadium": false})
	runner.check(str(m.today) == str(m2.today), "tirage déterministe")
	var facts: Dictionary = {}
	for t: Dictionary in m.today:
		facts[String(t["fact"])] = int(t["target"])
	facts["rescues"] = 1
	var got: Array[Dictionary] = m.evaluate(facts)
	var missions: int = 0
	var ach: int = 0
	for g: Dictionary in got:
		if String(g["kind"]) == "mission":
			missions += 1
		else:
			ach += 1
	runner.check(missions == 3 and ach >= 1, "missions et succès payés (%d, %d)" % [missions, ach])
	runner.check(m.evaluate(facts).is_empty(), "jamais payés deux fois")
	var st: GameplayState = GameplayState.new()
	st.missions = m
	st.note_groom({"stars": 3, "score": 900})
	var st2: GameplayState = GameplayState.new()
	st2.load_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
	runner.check(st2.missions.achieved == m.achieved and st2.best_groom_stars == 3 and st2.hand_grooms == 1, "état rechargé")
	var empty: GameplayState = GameplayState.new()
	empty.load_dict({})
	runner.check(empty.hand_grooms == 0 and not empty.heli.has_pad, "absent : valeurs par défaut")
