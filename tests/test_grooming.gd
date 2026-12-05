extends RefCounted
## Étape 11, lot S : qualité de neige par piste (PisteGrooming), damage du soir choisi au bilan,
## gains par minute du groupe ; anciennes sauvegardes rechargées sans changement.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d, Heightfield.Lane.CENTER) + Vector2(side, 0.0)


func _game(with_pistes: bool = true) -> Dictionary:
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	village.add_starter_layout()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.economy.set_money(40000)
	if with_pistes:
		area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0)))
		var pts: PackedVector2Array = PackedVector2Array([_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)])
		area.add_piste(Piste.create(_h(), pts))
	return {"area": area, "village": village, "sim": sim}


func _ids(a: Array) -> Array[int]:
	var out: Array[int] = []
	for v: Variant in a:
		out.append(int(v))
	return out


func test_wear_weather_and_grooming() -> void:
	var g: PisteGrooming = PisteGrooming.new()
	runner.check(is_equal_approx(g.quality_of(1), PisteGrooming.DEFAULT_QUALITY), "piste neuve : qualité par défaut")
	for i: int in 400:
		g.wear_run(1, 1.0)
	runner.check(g.quality_of(1) < 70.0, "le passage use la neige (%.1f)" % g.quality_of(1))
	g.quality[2] = 60.0
	g.quality[3] = 60.0
	g.groomers = 0
	g.night(_ids([2, 3]), ResortStaff.Grooming.LIGHT, ResortEvents.Weather.SUNNY)
	var sunny: float = g.quality_of(2)
	g.quality[2] = 60.0
	g.night(_ids([2, 3]), ResortStaff.Grooming.LIGHT, ResortEvents.Weather.BAD)
	runner.check(g.quality_of(2) < sunny and sunny < 60.0, "nuit et mauvais temps dégradent (%.1f, %.1f)" % [sunny, g.quality_of(2)])
	g.set_groomers(1)
	g.quality[2] = 30.0
	g.quality[3] = 50.0
	g.night(_ids([2, 3]), ResortStaff.Grooming.LIGHT, ResortEvents.Weather.SUNNY)
	runner.check(g.quality_of(2) > 60.0 and g.quality_of(3) > 60.0, "léger : 2 pistes par dameuse remontent")
	runner.check(g.last_cost == 2 * ResortStaff.GROOMING_COST[0], "coût du damage léger (%d)" % g.last_cost)
	g.quality[2] = 30.0
	g.quality[3] = 50.0
	g.night(_ids([2, 3]), ResortStaff.Grooming.FULL, ResortEvents.Weather.SUNNY)
	runner.check(is_equal_approx(g.quality_of(2), 100.0) and g.quality_of(3) < 50.0, "complet : une piste parfaite par dameuse, la plus abîmée")
	runner.check(PisteGrooming.appeal(100.0) > PisteGrooming.appeal(80.0) and PisteGrooming.appeal(20.0) < 1.0, "attrait selon la neige")


func test_auto_plan_and_player_choice() -> void:
	var g: PisteGrooming = PisteGrooming.new()
	g.quality = {1: 90.0, 2: 20.0, 3: 55.0, 4: 35.0}
	g.set_groomers(1)
	var ids: Array[int] = _ids([1, 2, 3, 4])
	runner.check(g.auto_plan(ids, ResortStaff.Grooming.LIGHT) == _ids([2, 4]), "par défaut : les pires d'abord")
	g.refresh_plan(ids, ResortStaff.Grooming.LIGHT)
	runner.check(not g.toggle(1, ids, ResortStaff.Grooming.LIGHT), "dameuses toutes prises : refus")
	runner.check(g.toggle(4, ids, ResortStaff.Grooming.LIGHT) and g.toggle(1, ids, ResortStaff.Grooming.LIGHT), "le joueur échange une piste")
	runner.check(g.plan == _ids([2, 1]) and g.custom, "choix du joueur gardé")
	g.refresh_plan(ids, ResortStaff.Grooming.FULL)
	runner.check(g.plan == _ids([2]), "complet : plan ramené à la capacité")
	g.reset_auto(ids, ResortStaff.Grooming.LIGHT)
	runner.check(g.plan == _ids([2, 4]) and not g.custom, "retour au choix auto")
	var back: PisteGrooming = PisteGrooming.new()
	back.load_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	runner.check(back.plan == g.plan and back.groomers == 1 and is_equal_approx(back.quality_of(2), 20.0), "aller-retour de sauvegarde")
	var old: PisteGrooming = PisteGrooming.new()
	old.load_dict({})
	runner.check(old.groomers == PisteGrooming.DEFAULT_GROOMERS and old.plan.is_empty(), "sans données : valeurs par défaut")


func test_sim_day_grooming_and_satisfaction() -> void:
	var gm: Dictionary = _game()
	var sim: ResortSim = gm["sim"]
	var pid: int = (gm["area"] as SkiArea).pistes[0].id
	var report: Dictionary = {}
	sim.day_ended.connect(func(r: Dictionary) -> void: report.merge(r))
	for i: int in 9000:
		sim.step(0.1)
		if not report.is_empty():
			break
	runner.check(sim.piste_quality(pid) < PisteGrooming.DEFAULT_QUALITY, "une journée de ski use la piste (%.1f)" % sim.piste_quality(pid))
	var st: Dictionary = report.get("staff", {})
	var rows: Array = st.get("groom_pistes", [])
	runner.check(rows.size() == 1 and bool((rows[0] as Dictionary)["planned"]), "bilan : piste proposée au damage")
	runner.check(int(st.get("groom_capacity", 0)) == PisteGrooming.DEFAULT_GROOMERS * 2, "capacité au bilan")
	# Le joueur retire la piste du damage : le lendemain matin, elle n'est pas damée.
	sim.set_staff("groom_piste", pid)
	runner.check(not sim.groom.plan.has(pid), "piste retirée du plan")
	var before: float = sim.piste_quality(pid)
	sim.groom.night(sim.groom_ids(), sim.staff.grooming, ResortEvents.Weather.SUNNY)
	runner.check(sim.piste_quality(pid) < before and sim.groom.last_cost == 0, "non damée : la neige vieillit, rien à payer")
	sim.set_staff("groom_piste", pid)
	sim.groom.night(sim.groom_ids(), sim.staff.grooming, ResortEvents.Weather.SUNNY)
	runner.check(sim.piste_quality(pid) > before, "damée : la neige remonte")
	# Satisfaction : neige dégradée pénalisée.
	var good: int = sim.satisfaction()
	sim.groom.quality[pid] = 10.0
	var found: bool = false
	for r: Dictionary in sim.satisfaction_reasons():
		if String(r["text"]).contains("mauvais état"):
			found = true
	runner.check(found and sim.satisfaction() < good, "neige dégradée : skieurs moins contents (%d < %d)" % [sim.satisfaction(), good])
	sim.set_staff("groomers", 3)
	runner.check(sim.staff_info()["groomers"] == 3 and sim.groom.wages() == 3 * PisteGrooming.GROOMER_WAGE, "dameuses réglées au bilan")
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var sim2: ResortSim = ResortSim.new()
	sim2.setup(gm["area"], (gm["village"] as Village).totals, 7)
	sim2.load_dict(d)
	runner.check(is_equal_approx(sim2.piste_quality(pid), 10.0) and sim2.groom.groomers == 3, "qualité et dameuses rechargées")


func test_old_fixtures_load_unchanged() -> void:
	for path: String in ["res://tests/fixtures/save_v1.json", "res://tests/fixtures/save_v2.json", "res://tests/fixtures/save_v1_advanced.json"]:
		var d: Dictionary = SaveGame.read(path)
		runner.check(not d.is_empty(), "fixture lue : %s" % path)
		var gm: Dictionary = _game(false)
		var sim: ResortSim = gm["sim"]
		SaveGame.restore_world(d, gm["area"], gm["village"], sim)
		var area: SkiArea = gm["area"]
		runner.check(sim.groom.groomers == PisteGrooming.DEFAULT_GROOMERS and sim.groom.last_cost == 0, "damage par défaut : %s" % path)
		var neutral: bool = true
		for p: Piste in area.pistes:
			if not is_equal_approx(sim.piste_quality(p.id), PisteGrooming.DEFAULT_QUALITY):
				neutral = false
		runner.check(neutral, "pistes à la qualité par défaut : %s" % path)
		var gd: Variant = d.get("group", null)
		if gd is Dictionary:
			var grp: ResortGroup = ResortGroup.from_dict(gd as Dictionary)
			runner.check(grp.earnings.is_empty() and is_zero_approx(grp.total_earnings_per_minute()), "groupe sans gains : %s" % path)


func test_group_earnings_per_minute() -> void:
	var grp: ResortGroup = ResortGroup.new()
	runner.check(is_zero_approx(grp.earnings_per_minute(ResortGroup.ORIGIN)), "aucune journée : 0 €/min")
	for p: int in [1440, 2880, 0, 1440, 2880, 7200]:
		grp.record_profit(ResortGroup.ORIGIN, p)
	runner.check((grp.earnings[ResortGroup.ORIGIN] as Array).size() == ResortGroup.EARNINGS_DAYS, "derniers jours seulement")
	runner.check(is_equal_approx(grp.earnings_per_minute(ResortGroup.ORIGIN), 2.0), "moyenne des 5 derniers jours (%.2f)" % grp.earnings_per_minute(ResortGroup.ORIGIN))
	grp.record_profit("alpage", 99999)
	runner.check(not grp.earnings.has("alpage"), "station fermée : rien d'enregistré")
	grp.open.append("alpage")
	grp.record_profit("alpage", -1440)
	runner.check(is_equal_approx(grp.total_earnings_per_minute(), 1.0), "total du groupe (%.2f)" % grp.total_earnings_per_minute())
	runner.check(ResortGroup.per_minute_text(2.0) == "2,0 €/min" and ResortGroup.per_minute_text(-1.0).begins_with("−"), "texte €/min")
	var back: ResortGroup = ResortGroup.from_dict(JSON.parse_string(JSON.stringify(grp.to_dict())))
	runner.check(is_equal_approx(back.total_earnings_per_minute(), 1.0), "gains rechargés")
