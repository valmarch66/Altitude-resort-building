extends RefCounted
## Étape 6, lot E : enneigement (SnowCover), personnel et damage (ResortStaff), calendrier de saison
## (SeasonCalendar), branchés dans ResortSim ; ancienne sauvegarde rechargée sans fermer de piste.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d, Heightfield.Lane.CENTER) + Vector2(side, 0.0)


## Station minimale : téléski + verte reliée (comme test_save).
func _game() -> Dictionary:
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	village.add_starter_layout()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.economy.set_money(40000)
	area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0)))
	var pts: PackedVector2Array = PackedVector2Array([_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)])
	area.add_piste(Piste.create(_h(), pts))
	return {"area": area, "village": village, "sim": sim}


func test_calendar_dates_and_holidays() -> void:
	runner.check(SeasonCalendar.date_label(1) == "15 déc.", "jour 1 = 15 déc. (%s)" % SeasonCalendar.date_label(1))
	runner.check(SeasonCalendar.date_label(18) == "1er janv.", "jour 18 = 1er janv. (%s)" % SeasonCalendar.date_label(18))
	runner.check(SeasonCalendar.date_label(122) == "15 avr.", "jour 122 = 15 avr. (%s)" % SeasonCalendar.date_label(122))
	runner.check(SeasonCalendar.date_label(123) == "15 déc." and SeasonCalendar.season_of(123) == 2, "saison 2 au jour 123")
	runner.check(SeasonCalendar.holiday_of(3) < 0 and SeasonCalendar.holiday_of(6) == 0, "vacances de Noël le 20 déc.")
	runner.check(SeasonCalendar.holiday_notice(5).begins_with("Demain : début des vacances de noël"), "annonce la veille : %s" % SeasonCalendar.holiday_notice(5))
	runner.check(SeasonCalendar.demand_factor(10) > 1.2 and SeasonCalendar.demand_factor(30) == 1.0, "pic de visiteurs en vacances")


func test_season_report_on_last_day() -> void:
	var c: SeasonCalendar = SeasonCalendar.new()
	var out: Dictionary = {}
	for d: int in range(1, 123):
		out = c.record_day(d, 100 + (50 if d == 40 else 0), 1000, 70)
		if d == 121:
			runner.check(out.is_empty(), "pas de bilan de saison avant la fin")
	runner.check(int(out.get("days", 0)) == 122 and int(out.get("visitors", 0)) == 122 * 100 + 50, "total de la saison")
	runner.check(String(out.get("best_date", "")) == SeasonCalendar.date_label(40), "meilleur jour (%s)" % out.get("best_date", ""))
	runner.check(int(out.get("stars", 0)) == 4, "note 4 étoiles pour 70 %% de satisfaction")
	runner.check(c.season == 2 and c.days == 0, "compteurs remis à zéro pour la saison 2")


func test_snow_melts_low_first_and_falls() -> void:
	var s: SnowCover = SnowCover.new()
	for i: int in 3:
		s.advance_day(ResortEvents.Weather.SUNNY, ResortEvents.Weather.SUNNY, 4)   # avril, grand beau
	runner.check(s.low[0] < SnowCover.CLOSE_CM and s.high[0] > 80.0, "le bas fond, le haut tient (%.0f / %.0f)" % [s.low[0], s.high[0]])
	runner.check(s.low[1] < s.low[2], "le versant Soleil fond plus vite que la Combe")
	var before: float = s.high[0]
	s.advance_day(ResortEvents.Weather.FRESH_SNOW, ResortEvents.Weather.FRESH_SNOW, 1)
	runner.check(s.high[0] > before, "neige fraîche : le haut remonte")
	runner.check(s.piste_depth(5, 1, 1450.0) < SnowCover.CLOSE_CM, "piste sans canon : neige insuffisante")
	s.install(5)
	runner.check(s.piste_depth(5, 1, 1450.0) >= SnowCover.CANNON_MIN_CM, "canons : neige garantie")


func test_closed_piste_and_cannons_in_sim() -> void:
	var g: Dictionary = _game()
	var sim: ResortSim = g["sim"]
	var p: Piste = (g["area"] as SkiArea).pistes[0]
	runner.check(not sim.is_piste_closed(p.id), "début de saison : piste ouverte (%d cm)" % int(sim.piste_snow_cm(p)))
	var demand_open: float = sim._raw_demand()
	for i: int in sim.snow.low.size():
		sim.snow.low[i] = 0.0
		sim.snow.high[i] = 0.0
	sim._topo_dirty = true
	runner.check(sim.is_piste_closed(p.id) and sim.piste_closed_reason(p.id).begins_with("Fermée"), "sans neige : piste fermée")
	var lift: Lift = (g["area"] as SkiArea).lifts[0]
	runner.check(sim.pistes_for(lift, ResortSkier.Level.BEGINNER).is_empty(), "aucun skieur sur une piste fermée")
	runner.check(sim._raw_demand() < demand_open, "moins de visiteurs attendus")
	var found: bool = false
	for r: Dictionary in sim.satisfaction_reasons():
		if String(r["text"]).contains("pas assez de neige"):
			found = true
	runner.check(found, "plainte « pas assez de neige »")
	var money: int = sim.economy.money
	runner.check(sim.install_cannons(p.id) and sim.economy.money == money - SnowCover.cannon_cost(p), "canons posés et payés")
	runner.check(not sim.is_piste_closed(p.id), "canons : piste rouverte")
	runner.check(not sim.install_cannons(p.id), "pas deux fois")


func test_staff_costs_and_effects() -> void:
	var g: Dictionary = _game()
	var sim: ResortSim = g["sim"]
	runner.check(sim.patrollers_needed() == 1, "1 pisteur conseillé pour une verte")
	sim.set_staff("patrollers", 0)
	var warned: bool = false
	for r: Dictionary in sim.satisfaction_reasons():
		if String(r["text"]).contains("pisteurs"):
			warned = true
	runner.check(warned, "manque de pisteurs signalé")
	sim.set_staff("patrollers", 2)
	sim.set_staff("instructors", 3)
	sim.set_staff("grooming", ResortStaff.Grooming.FULL)
	var sat_full: int = sim.satisfaction()
	sim.set_staff("grooming", ResortStaff.Grooming.LIGHT)
	runner.check(sat_full > sim.satisfaction(), "damage complet : skieurs plus contents")
	sim.set_staff("grooming", ResortStaff.Grooming.FULL)
	# Journée complète : salaires, damage et bilan enrichi.
	var report: Dictionary = {}
	sim.day_ended.connect(func(r: Dictionary) -> void: report.merge(r))
	for i: int in 9000:
		sim.step(0.1)
		if not report.is_empty():
			break
	var ex: Dictionary = report.get("expenses", {})
	runner.check(int(ex.get("staff", 0)) == 2 * ResortStaff.PATROLLER_WAGE + 3 * ResortStaff.INSTRUCTOR_WAGE, "salaires prélevés (%d)" % int(ex.get("staff", 0)))
	runner.check(int(ex.get("pistes", 0)) == sim.groom.wages() + sim.groom.last_cost, "dameuses et damage payés (%d)" % int(ex.get("pistes", 0)))
	runner.check(String(report.get("date", "")) == "15 déc.", "bilan daté")
	var sn: Dictionary = report.get("snow", {})
	runner.check(int(sn.get("high", 0)) > int(sn.get("low", 0)) and int(sn.get("low", 0)) >= SnowCover.CLOSE_CM, "neige annoncée au bilan (%s)" % str(sn))
	runner.check(int((report.get("staff", {}) as Dictionary).get("patrollers", -1)) == 2, "personnel au bilan")


func test_round_trip_and_old_save() -> void:
	var g: Dictionary = _game()
	var sim: ResortSim = g["sim"]
	sim.set_staff("patrollers", 3)
	sim.set_staff("grooming", ResortStaff.Grooming.FULL)
	sim.snow.low[0] = 33.0
	sim.snow.install((g["area"] as SkiArea).pistes[0].id)
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var sim2: ResortSim = ResortSim.new()
	sim2.setup(g["area"], (g["village"] as Village).totals, 7)
	sim2.load_dict(d)
	runner.check(sim2.staff.patrollers == 3 and sim2.staff.grooming == ResortStaff.Grooming.FULL, "personnel rechargé")
	runner.check(is_equal_approx(sim2.snow.low[0], 33.0) and sim2.snow.cannons.size() == 1, "neige et canons rechargés")
	# Vraie sauvegarde v1 (avant l'étape 6) : aucune piste fermée, pisteurs au nombre conseillé, argent intact.
	var raw: Dictionary = SaveGame.read("res://tests/fixtures/save_v1.json")
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	var sim3: ResortSim = ResortSim.new()
	sim3.setup(area, village.totals, 7)
	SaveGame.restore_world(raw, area, village, sim3)
	runner.check(area.pistes.size() >= 3, "pistes de l'ancienne partie conservées (%d)" % area.pistes.size())
	var closed: int = 0
	for p: Piste in area.pistes:
		if sim3.is_piste_closed(p.id):
			closed += 1
	runner.check(closed == 0, "aucune piste fermée au rechargement")
	runner.check(sim3.staff.patrollers == sim3.patrollers_needed() and sim3.staff.patrollers > 0, "pisteurs au nombre conseillé")
	runner.check(sim3.economy.money == 23456, "argent conservé (%d)" % sim3.economy.money)


## Étape 14 : « Annuler » (10 s) après la pose de canons : canons retirés, prix rendu.
func test_undo_cannons() -> void:
	var g: Dictionary = _game()
	var sim: ResortSim = g["sim"]
	var area: SkiArea = g["area"]
	var p: Piste = area.pistes[0]
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var bc: BuildController = BuildController.new()
	world.add_child(bc)
	bc.setup(_h(), area, null, world)
	bc.set_economy(sim.economy)
	bc.snow_provider = sim
	bc.select_tool("pistes")
	bc.set_piste_color(BuildController.SNOW_CHOICE)
	bc.snow_target = p.id
	var money: int = sim.economy.money
	runner.check(bc.confirm() == p.id and sim.snow.has_cannons(p.id), "canons posés : %s" % bc.last_error)
	runner.check(bc.can_undo_build(), "pose de canons annulable")
	runner.check(bc.undo_last_build() == SnowCover.cannon_cost(p), "prix des canons rendu")
	runner.check(not sim.snow.has_cannons(p.id) and sim.economy.money == money, "canons retirés, solde d'origine")
	world.queue_free()
