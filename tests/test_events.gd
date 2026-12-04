extends RefCounted
## Étape 5 : événements (compétitions, week-end famille, nocturne) et météo du jour.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d, Heightfield.Lane.CENTER) + Vector2(side, 0.0)


## Station minimale (téléski + verte, village de départ), comme tests/test_save.gd.
func _game() -> Dictionary:
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	village.add_starter_layout()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.economy.set_money(40000)
	area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0)))
	area.add_piste(Piste.create(_h(), PackedVector2Array([_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)])))
	return {"area": area, "village": village, "sim": sim}


func _run_day(sim: ResortSim) -> Dictionary:
	var out: Array[Dictionary] = []
	var cb: Callable = func(r: Dictionary) -> void: out.append(r)
	sim.day_ended.connect(cb)
	var guard: int = 0
	while out.is_empty() and guard < 4000:
		sim.step(0.5)
		guard += 1
	sim.day_ended.disconnect(cb)
	return out[0] if not out.is_empty() else {}


func test_rules_and_calendar() -> void:
	var ctx: Dictionary = {"stadium": false, "snowpark": true, "restaurant": false}
	var pool: Array[int] = ResortEvents.eligible(ctx)
	runner.check(pool.has(ResortEvents.Kind.FREESTYLE) and pool.has(ResortEvents.Kind.FAMILY), "freestyle et famille possibles")
	runner.check(not pool.has(ResortEvents.Kind.GS_CUP) and not pool.has(ResortEvents.Kind.NIGHT), "coupe (stade) et nocturne (restaurant) exclues")
	runner.check(ResortEvents.missing_text(ResortEvents.Kind.GS_CUP, ctx).contains("stade"), "condition manquante en clair")
	var ev: ResortEvents = ResortEvents.new(3)
	runner.check(is_equal_approx(ev.demand_factor(), 1.0) and ev.satisfaction_reasons().is_empty(), "neutre au départ")
	ev.offer = ResortEvents.Kind.GS_CUP
	runner.check(ev.offer_info()["demand_pct"] == 30 and ev.offer_info()["cost"] == 8000, "proposition lisible (+30 %, 8 000)")
	runner.check(ev.accept() == 8000 and ev.scheduled == ResortEvents.Kind.GS_CUP and ev.offer == ResortEvents.NONE, "acceptée")
	ev.weather_next = ResortEvents.Weather.SUNNY
	ev.start_day()
	runner.check(ev.active == ResortEvents.Kind.GS_CUP and absf(ev.demand_factor() - 1.3 * 1.1) < 0.001, "jour J : demande × 1,3 × grand beau")
	runner.check(ev.banner_text() == "Coupe de géant aujourd'hui · Grand beau", "bandeau : %s" % ev.banner_text())
	var res: Dictionary = ev.end_day(5, 390, ev.event_income(390), {})
	runner.check(int(res["extra_visitors"]) == 90 and int(res["income"]) == 6000 + 6 * 390, "résultat : +90 visiteurs, recettes")
	runner.check(ev.reputation == 8 and ev.active == ResortEvents.NONE and ev.weather_next != ResortEvents.NONE, "renommée, fin d'événement, météo de demain")
	# Calendrier sur 30 soirs : des propositions, jamais impossibles.
	var offers: int = 0
	for d: int in range(6, 36):
		ev.end_day(d, 100, 0, ctx)
		if ev.offer != ResortEvents.NONE:
			offers += 1
			runner.check(pool.has(ev.offer), "proposition possible")
			ev.decline()
		ev.start_day()
	runner.check(offers >= 8 and offers <= 28, "propositions régulières (%d / 30)" % offers)


func test_event_day_in_sim() -> void:
	var g: Dictionary = _game()
	var sim: ResortSim = g["sim"]
	var r1: Dictionary = _run_day(sim)
	runner.check(not r1.is_empty() and r1.has("weather_next"), "météo de demain dans le bilan")
	runner.check(not sim.event_context()["stadium"], "pas de stade")
	sim.events.offer = ResortEvents.Kind.FAMILY
	var money0: int = sim.economy.money
	runner.check(sim.accept_event() and sim.economy.money == money0 - 2000, "organisé : 2 000 payés")
	sim.events.weather_next = ResortEvents.Weather.SUNNY
	var r2: Dictionary = _run_day(sim)
	runner.check(r2.has("event_result"), "résultat dans le bilan suivant")
	var res: Dictionary = r2.get("event_result", {})
	runner.check(int((r2["revenue"] as Dictionary).get("events", 0)) == int(res.get("income", -1)) and int(res.get("income", 0)) > 0, "recette « Événement » au bilan")
	runner.check(sim.events.reputation == 3, "renommée gagnée")
	sim.events.offer = ResortEvents.Kind.GS_CUP
	sim.economy.set_money(100)
	runner.check(not sim.accept_event() and sim.events.offer == ResortEvents.Kind.GS_CUP, "refusé faute d'argent, proposition gardée")


## ADR-005 : une partie d'avant les événements se recharge, sans perte ; aller-retour complet.
func test_save_optional_fields() -> void:
	var g: Dictionary = _game()
	var sim: ResortSim = g["sim"]
	_run_day(sim)
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var old: Dictionary = d.duplicate(true)
	old.erase("events")
	var revenue: Dictionary = (old["economy"] as Dictionary)["last_report"]["revenue"]
	revenue.erase("events")
	var s2: ResortSim = ResortSim.new()
	s2.setup(g["area"], (g["village"] as Village).totals, 7)
	s2.load_dict(old)
	runner.check(s2.economy.money == sim.economy.money and s2.clock.day == sim.clock.day, "ancienne partie : argent et jour conservés")
	runner.check(s2.events.weather_today == ResortEvents.NONE and s2.events.offer == ResortEvents.NONE and s2.events.reputation == 0, "ancienne partie : événements neutres")
	# Aller-retour.
	sim.events.scheduled = ResortEvents.Kind.NIGHT
	sim.events.reputation = 12
	var d2: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var s3: ResortSim = ResortSim.new()
	s3.setup(g["area"], (g["village"] as Village).totals, 7)
	s3.load_dict(d2)
	runner.check(s3.events.scheduled == ResortEvents.Kind.NIGHT and s3.events.reputation == 12
			and s3.events.weather_next == sim.events.weather_next, "événement programmé, renommée et prévision rechargés")
	# Valeurs corrompues : neutres, jamais de plantage.
	s3.events.load_dict({"active": 99, "offer": "x", "reputation": 999})
	runner.check(s3.events.active == ResortEvents.NONE and s3.events.offer == ResortEvents.NONE and s3.events.reputation == ResortEvents.REPUTATION_MAX, "valeurs invalides bornées")
