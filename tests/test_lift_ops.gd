extends RefCounted
## Étape 11, lot Q : files d'attente (abandons), vent par type de remontée (« Lent » / « Normal »,
## arrêts, fermeture), confort autour d'une remontée, fiche et sauvegardes facultatives.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


## Téléski et verte (même station que test_resort).
func _station() -> SkiArea:
	var area: SkiArea = SkiArea.new(_h())
	area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0)))
	var pts: Array[Vector2] = [_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)]
	runner.check(area.add_piste(Piste.create(_h(), PackedVector2Array(pts))) > 0, "piste de test valide")
	return area


func _sim(area: SkiArea, crowd: bool, seed_value: int = 1) -> ResortSim:
	var sim: ResortSim = ResortSim.new()
	var t: Dictionary = {"ticket_capacity": 400, "parking": 200, "beds": 0}
	if crowd:
		t.merge({"attractiveness": 3000, "ticket_capacity": 5000, "parking": 3000}, true)
	sim.setup(area, func() -> Dictionary: return t, seed_value)
	return sim


func _run_until(sim: ResortSim, minute: float) -> void:
	var guard: int = 0
	while sim.clock.minutes < minute and guard < 5000:
		sim.step(0.5)
		guard += 1


## Vent constant (aucune rafale) pour les tests.
func _set_wind(sim: ResortSim, kmh: float) -> void:
	sim.ops.base_kmh = kmh
	sim.ops.hourly.clear()


func test_queue_abandons_hurt_satisfaction() -> void:
	var area: SkiArea = _station()
	var sim: ResortSim = _sim(area, true)
	_set_wind(sim, 0.0)
	_run_until(sim, 700.0)
	var lid: int = area.lifts[0].id
	runner.check(sim.abandons_today(lid) > 0.0, "des clients abandonnent une file trop longue (%.0f)" % sim.abandons_today(lid))
	var worst: float = 0.0
	for slot: int in sim.queues.get(lid, []):
		worst = maxf(worst, sim.clock.minutes - sim.skiers[slot].queue_since)
	runner.check(worst <= ResortSim.ABANDON_MIN + 3.0, "personne ne reste au-delà du seuil d'abandon (%.0f min)" % worst)
	var found: bool = false
	for r: Dictionary in sim.satisfaction_reasons():
		if String(r["text"]).begins_with("Des clients abandonnent la file") and int(r["points"]) < 0:
			found = true
	runner.check(found, "l'abandon pèse sur la satisfaction")
	runner.check(int((sim.stats()["queues"] as Dictionary)[lid]["abandons"]) > 0, "abandons dans les statistiques")


func test_no_abandon_with_short_queue() -> void:
	var area: SkiArea = _station()
	var sim: ResortSim = _sim(area, false)
	_set_wind(sim, 0.0)
	_run_until(sim, 700.0)
	runner.check(sim.abandons_today(area.lifts[0].id) == 0.0, "file courte : aucun abandon")


func test_wind_thresholds_per_kind() -> void:
	var ops: LiftOps = LiftOps.new(3)
	var chair: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 60.0), _up(1500, 60.0))
	chair.id = 1
	var carpet: Lift = Lift.create(_h(), Lift.Kind.CARPET, _up(20, -40.0), _up(120, -40.0))
	carpet.id = 2
	var lim: Dictionary = LiftOps.limits(Lift.Kind.CHAIR)
	ops.base_kmh = float(lim["slow"]) - 5.0
	runner.check(ops.status(chair, 600.0) == LiftOps.Status.CALM and ops.throughput_factor(chair, 600.0) == 1.0, "vent faible : marche normale")
	ops.base_kmh = float(lim["slow"]) + 5.0
	runner.check(ops.status(chair, 600.0) == LiftOps.Status.RISKY and ops.throughput_factor(chair, 600.0) == 1.0, "vent fort, « Normal » : plein débit mais risque")
	chair.wind_slow = true
	runner.check(ops.status(chair, 600.0) == LiftOps.Status.SLOWED and is_equal_approx(ops.throughput_factor(chair, 600.0), 0.5), "vent fort, « Lent » : débit ÷ 2")
	runner.check(ops.status(carpet, 600.0) == LiftOps.Status.CALM, "le tapis supporte ce vent")
	ops.base_kmh = float(lim["close"]) + 1.0
	runner.check(ops.is_closed(chair, 600.0) and ops.throughput_factor(chair, 600.0) == 0.0, "au-delà du seuil : fermé, même en « Lent »")
	ops.tick([chair, carpet] as Array[Lift], 600.0, 1.0)
	runner.check(ops.closed_today.has(1) and not ops.closed_today.has(2), "fermeture du jour notée")
	runner.check(not ops.satisfaction_reasons([chair] as Array[Lift]).is_empty(), "fermeture : raison de satisfaction")


func test_normal_mode_stops_slow_mode_never() -> void:
	var ops: LiftOps = LiftOps.new(5)
	var a: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 60.0), _up(1500, 60.0))
	a.id = 1
	var b: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 160.0), _up(1500, 160.0))
	b.id = 2
	b.wind_slow = true
	ops.base_kmh = float(LiftOps.limits(Lift.Kind.CHAIR)["slow"]) + 5.0
	var m: float = 540.0
	var stopped_seen: bool = false
	for i: int in 400:   # ~ 6 h 40 d'horloge, minute par minute
		ops.tick([a, b] as Array[Lift], m, 1.0)
		stopped_seen = stopped_seen or ops.status(a, m) == LiftOps.Status.STOPPED
		m += 1.0
	runner.check(stopped_seen and int(ops.stops_today.get(1, 0)) > 0, "« Normal » par vent fort : arrêts (%d)" % int(ops.stops_today.get(1, 0)))
	runner.check(int(ops.stops_today.get(2, 0)) == 0, "« Lent » : aucun arrêt")
	var until: float = float(ops.stopped_until[1])
	runner.check(ops.status(a, until + 0.1) != LiftOps.Status.STOPPED, "l'arrêt se termine")


func test_wind_follows_weather() -> void:
	var calm: float = 0.0
	var storm: float = 0.0
	var ops: LiftOps = LiftOps.new(11)
	for i: int in 40:
		ops.start_day(ResortEvents.Weather.SUNNY)
		calm += ops.wind_at(720.0)
		ops.start_day(ResortEvents.Weather.BAD)
		storm += ops.wind_at(720.0)
	runner.check(storm > calm * 2.0, "mauvais temps nettement plus venteux (%.0f contre %.0f)" % [storm / 40.0, calm / 40.0])
	var x: LiftOps = LiftOps.new(4)
	var y: LiftOps = LiftOps.new(4)
	x.start_day(ResortEvents.Weather.FRESH_SNOW)
	y.start_day(ResortEvents.Weather.FRESH_SNOW)
	runner.check(is_equal_approx(x.wind_at(633.0), y.wind_at(633.0)), "vent déterministe (SimRng)")
	runner.check(not is_equal_approx(x.wind_at(540.0), x.wind_at(900.0)), "rafales qui varient dans la journée")


func test_closed_lift_empties_queue_and_slow_boards_less() -> void:
	var area: SkiArea = _station()
	var sim: ResortSim = _sim(area, true)
	_set_wind(sim, 0.0)
	_run_until(sim, 620.0)
	var l: Lift = area.lifts[0]
	runner.check(sim.queue_people(l.id) > 0, "file formée")
	_set_wind(sim, 200.0)
	_run_until(sim, sim.clock.minutes + 3.0)
	runner.check(sim.queue_people(l.id) == 0, "remontée fermée par le vent : la file se vide")
	runner.check(int(sim.lift_ops_info(l.id)["status"]) == LiftOps.Status.CLOSED, "fiche : fermée")
	var found: bool = false
	for c: Dictionary in sim.satisfaction_reasons():
		found = found or String(c["text"]).contains("fermé à cause du vent")
	runner.check(found, "fermeture citée dans la satisfaction")
	# Même journée, même graine : « Lent » par vent fort embarque moins que par vent faible.
	var boarded: Array[float] = []
	for slow: bool in [false, true]:
		var a2: SkiArea = _station()
		var s2: ResortSim = _sim(a2, true, 9)
		_set_wind(s2, 0.0 if not slow else 60.0)
		a2.lifts[0].wind_slow = slow
		_run_until(s2, 720.0)
		boarded.append(float((s2._today["wait_n"] as Dictionary).get(str(a2.lifts[0].id), 0.0)))
	runner.check(boarded[1] < boarded[0] * 0.8, "« Lent » : moins d'embarquements (%.0f contre %.0f)" % [boarded[1], boarded[0]])


func test_comfort_bands() -> void:
	var l: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0))
	var foot: Vector2 = Vector2(l.bottom.x, l.bottom.z)
	var none: Dictionary = LiftOps.comfort(l, [] as Array[Building])
	runner.check(String(none["toilets"]["word"]) == "Aucune" and int(none["food"]["level"]) == 3, "sans bâtiment : « Aucune », niveau Loin")
	var bs: Array[Building] = [Building.create(BuildingCatalog.TICKETS, foot + Vector2(60.0, 0.0)),
		Building.create(BuildingCatalog.RESTAURANT, foot + Vector2(0.0, 500.0))]
	var c: Dictionary = LiftOps.comfort(l, bs)
	runner.check(String(c["toilets"]["word"]) == "Proche", "billetterie à 60 m : toilettes proches (%s)" % String(c["toilets"]["word"]))
	runner.check(String(c["food"]["word"]) == "Éloigné", "restaurant à 500 m : restauration éloignée (%s)" % String(c["food"]["word"]))
	runner.check(LiftOps.comfort_level(100.0) == 0 and LiftOps.comfort_level(300.0) == 1 and LiftOps.comfort_level(5000.0) == 3, "paliers Proche → Loin")


func test_saves_optional_and_round_trip() -> void:
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 60.0), _up(1500, 60.0))
	runner.check(not l.to_dict().has("wind_slow"), "consigne « Normal » : rien d'écrit")
	runner.check(not Lift.from_dict(_h(), l.to_dict()).wind_slow, "ancienne remontée : « Normal »")
	l.wind_slow = true
	runner.check(Lift.from_dict(_h(), l.to_dict()).wind_slow, "consigne « Lent » conservée")
	var area: SkiArea = _station()
	var sim: ResortSim = _sim(area, false)
	_run_until(sim, 600.0)
	sim.ops.stops_today[area.lifts[0].id] = 2
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var again: ResortSim = _sim(_station(), false)
	again.load_dict(d)
	runner.check(is_equal_approx(again.ops.wind_at(700.0), sim.ops.wind_at(700.0)), "vent du jour rechargé")
	runner.check(int(again.ops.stops_today.get(area.lifts[0].id, 0)) == 2, "arrêts du jour rechargés")
	d.erase("lift_ops")
	var old: ResortSim = _sim(_station(), false)
	old.load_dict(d)
	runner.check(is_equal_approx(old.ops.wind_at(700.0), LiftOps.CALM_KMH), "ancienne partie : vent calme")
	runner.check(old.ops.throughput_factor(old.ski_area.lifts[0], 700.0) == 1.0, "ancienne partie : aucune remontée ralentie")


func test_lift_sheet_wind_comfort_and_new_piste() -> void:
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var area: SkiArea = _station()
	var sim: ResortSim = _sim(area, false)
	var bc: BuildController = BuildController.new()
	world.add_child(bc)
	bc.setup(_h(), area, null, world)
	var sheet: LiftSheet = LiftSheet.new()
	sheet.root = Control.new()   # le lanceur tourne avant la première image : construction directe, hors arbre
	sheet.add_child(sheet.root)
	sheet._build()
	bc.set_lift_sheet(sheet)
	bc.ops_provider = func(lid: int) -> Dictionary: return sim.lift_ops_info(lid)
	var l: Lift = area.lifts[0]
	bc.open_lift_sheet(l.id)
	runner.check(bc.lift_info(l.id).has("ops"), "fiche : file, vent et confort fournis")
	var t: Dictionary = sheet.ops_texts()
	runner.check(String(t["queue"]).begins_with("File :") and String(t["wind"]).contains("km/h"), "lignes file et vent : %s / %s" % [t["queue"], t["wind"]])
	sheet.press("slow")
	runner.check(l.wind_slow and bool(sheet.ops_texts()["slow"]), "« Lent » choisi sur la fiche")
	sheet.press("normal")
	runner.check(not l.wind_slow, "retour à « Normal »")
	sheet.press("new_piste")
	runner.check(bc.tool == BuildController.TOOL_PISTES and not bc.waypoints.is_empty(), "nouvelle piste : outil Pistes, départ posé")
	var w0: Vector2 = bc.waypoints[0]
	runner.check(area.start_area_lift(w0) == l, "le tracé part de la gare amont")
	runner.check(not sheet.is_open(), "fiche refermée")
	world.queue_free()
	sheet.free()


func test_queue_view_barriers() -> void:
	var area: SkiArea = _station()
	var sim: ResortSim = _sim(area, false)
	var v: QueueView = QueueView.new()
	(runner as SceneTree).root.add_child(v)
	v.setup(sim)
	var one: int = v.instance_count()
	runner.check(one > 0 and one == v.barrier_transforms(area.lifts[0], 1).size(), "chicane posée à la gare (%d travées)" % one)
	runner.check(QueueView.lanes_for(0) == 1 and QueueView.lanes_for(30) == 3 and QueueView.lanes_for(500) == QueueView.MAX_LANES, "couloirs selon la file")
	runner.check(v.barrier_transforms(area.lifts[0], 3).size() > one, "file plus longue : plus de barrières")
	runner.check(QueueView.barrier_mesh().get_faces().size() / 3 <= 64, "travée légère (≤ 64 triangles)")
	v.queue_free()
