extends RefCounted
## Étape 3 : vie de la station (horloge, économie, skieurs, satisfaction) — simulation pure.

var runner: Object
var _hf: Heightfield = null

## Tracés éprouvés sur la carte de graine 7 (téléski à gauche de la combe, télésiège au centre).


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


## Repères de la station de test, calculés sur le relief : d = mètres au-dessus du pied du versant le long
## de l'axe d'un secteur (Heightfield.fall_line), side = décalage en x. Tablier débutant (vert) au centre,
## rouge en haut du secteur central (d ≈ 1 300–1 500), noire dans le mur du secteur droit (d ≈ 1 120–1 370).
func _up(d: float, side: float = 0.0, lane: int = Heightfield.Lane.CENTER) -> Vector2:
	return _h().fall_line(d, lane) + Vector2(side, 0.0)


func _tbar() -> Lift:
	return Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0))


## Verte du sommet du téléski jusqu'à côté de sa gare aval.
func _green() -> Array[Vector2]:
	return [_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)]


## Télésiège du secteur central jusqu'au haut de la rouge, et rouge qui en descend.
func _chair() -> Lift:
	return Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 60.0), _up(1500, 60.0))


func _red() -> Array[Vector2]:
	return [_up(1490, 80.0), _up(1300, 10.0), _up(900, 0.0), _up(400, 70.0), _up(20, 110.0)]


## Télésiège en biais, du pied (près du village) jusqu'en haut du mur du secteur droit, et noire qui
## descend ce mur puis rejoint sa gare aval par le tablier débutant.
func _chair_right() -> Lift:
	return Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 170.0), _up(1440, 0.0, Heightfield.Lane.RIGHT))


func _black() -> Array[Vector2]:
	var r: int = Heightfield.Lane.RIGHT
	return [_up(1430, 25.0, r), _up(1250, 50.0, r), _up(900, 40.0, r), _up(500, 40.0, r), _up(200, 300.0), _up(20, 230.0)]


## Station de test : téléski (+ piste verte si `green`), et si `full` un télésiège avec rouge et noire.
func _station(green: bool = true, full: bool = false) -> SkiArea:
	var area: SkiArea = SkiArea.new(_h())
	area.add_lift(_tbar())
	if green:
		_add_piste(area, _green())
	if full:
		area.add_lift(_chair())
		_add_piste(area, _red())
		area.add_lift(_chair_right())
		_add_piste(area, _black())
	return area


func _add_piste(area: SkiArea, pts: Array[Vector2]) -> void:
	var id: int = area.add_piste(Piste.create(_h(), PackedVector2Array(pts)))
	runner.check(id > 0, "piste de test valide")


func _sim(area: SkiArea, totals: Dictionary = {}, seed_value: int = 1) -> ResortSim:
	var sim: ResortSim = ResortSim.new()
	var t: Dictionary = {"ticket_capacity": 400, "parking": 200, "beds": 0}
	t.merge(totals, true)
	sim.setup(area, func() -> Dictionary: return t, seed_value)
	return sim


## Avance jusqu'à la fin de la journée en cours ; renvoie le bilan.
func _run_day(sim: ResortSim) -> Dictionary:
	var report: Array[Dictionary] = []
	var cb: Callable = func(r: Dictionary) -> void: report.append(r)
	sim.day_ended.connect(cb)
	var guard: int = 0
	while report.is_empty() and guard < 2000:
		sim.step(0.5)
		guard += 1
	sim.day_ended.disconnect(cb)
	return report[0] if not report.is_empty() else {}


func _run_until(sim: ResortSim, minute: float) -> void:
	var guard: int = 0
	while sim.clock.minutes < minute and guard < 5000:
		sim.step(0.5)
		guard += 1


func test_clock_day_cycle() -> void:
	var c: GameClock = GameClock.new()
	var events: Array[String] = []
	c.lifts_opened.connect(func(_d: int) -> void: events.append("open"))
	c.lifts_closed.connect(func(_d: int) -> void: events.append("close"))
	c.day_ended.connect(func(_d: int) -> void: events.append("end"))
	c.day_started.connect(func(_d: int) -> void: events.append("start"))
	runner.check(c.day == 1 and c.minute_of_day() == 480 and not c.is_open(), "jour 1 à 8 h 00, remontées fermées")
	var t_open: float = -1.0
	var t_close: float = -1.0
	var t: float = 0.0
	while events.size() < 4 and t < 2000.0:
		c.step(0.1)
		t += 0.1
		if t_open < 0.0 and events.has("open"):
			t_open = t
		if t_close < 0.0 and events.has("close"):
			t_close = t
	runner.check(events == ["open", "close", "end", "start"], "ordre des événements : %s" % str(events))
	runner.check(absf((t_close - t_open) - 360.0) < 1.0, "journée de ski = 6 min à ×1 (%.1f s)" % (t_close - t_open))
	runner.check(t - t_close < 40.0, "fin de journée et nuit rapides (%.1f s)" % (t - t_close))
	runner.check(c.day == 2 and c.minute_of_day() == 480, "lendemain 8 h 00 (jour %d, %s)" % [c.day, c.label()])


func test_minimal_station_profitable_first_day() -> void:
	var sim: ResortSim = _sim(_station())
	var gains: Array[int] = []
	sim.money_gained.connect(func(a: int, _p: Vector3, _k: String) -> void: gains.append(a))
	var r: Dictionary = _run_day(sim)
	runner.check(not r.is_empty(), "bilan de fin de journée émis")
	var rev: Dictionary = r.get("revenue", {})
	runner.check(int(rev.get("tickets", 0)) > 0, "recettes de forfaits > 0 (%s)" % str(rev))
	runner.check(int(r.get("profit", 0)) > 0, "premier jour rentable : bénéfice %d" % int(r.get("profit", 0)))
	runner.check(int(r.get("visitors", 0)) >= 60, "fréquentation honorable (%d visiteurs)" % int(r.get("visitors", 0)))
	runner.check(gains.size() > 20, "des « +N » à afficher (%d)" % gains.size())
	runner.check(int((r.get("expenses", {}) as Dictionary).get("lifts", 0)) == 200, "entretien du téléski : 200 €")
	runner.check(sim.economy.money == int(r.get("profit", 0)), "l'argent suit le bilan")


func test_skiers_follow_pistes_and_levels() -> void:
	var area: SkiArea = _station(true, true)
	var sim: ResortSim = _sim(area, {"attractiveness": 150})
	var beginners_ok: bool = true
	var near_ok: bool = true
	var worst: float = 0.0
	var seen_ski: int = 0
	var seen_queue: int = 0
	var seen_black: int = 0
	while sim.clock.minutes < 900.0:
		sim.step(0.5)
		for sk: ResortSkier in sim.skiers:
			if sk.state == ResortSkier.State.QUEUE:
				seen_queue += 1
			if sk.state != ResortSkier.State.SKI:
				continue
			seen_ski += 1
			var p: Piste = area.get_piste(sk.piste_id)
			if p.difficulty == Piste.Difficulty.BLACK:
				seen_black += 1
			if sk.level == ResortSkier.Level.BEGINNER and p.difficulty > Piste.Difficulty.BLUE:
				beginners_ok = false
			var d: float = _dist_to_path(Vector2(sk.pos.x, sk.pos.z), p.path)
			worst = maxf(worst, d)
			if d > Piste.WIDTH * 0.5:
				near_ok = false
	runner.check(seen_ski > 500 and seen_queue > 0, "des skieurs descendent et font la queue (%d, %d)" % [seen_ski, seen_queue])
	runner.check(seen_black > 0, "les experts prennent la noire")
	runner.check(beginners_ok, "jamais de débutant sur une rouge ou une noire")
	runner.check(near_ok, "skieurs sur la largeur damée (écart max %.1f m)" % worst)


func _dist_to_path(q: Vector2, path: PackedVector3Array) -> float:
	var best: float = INF
	for i: int in range(1, path.size()):
		var a: Vector2 = Vector2(path[i - 1].x, path[i - 1].z)
		var b: Vector2 = Vector2(path[i].x, path[i].z)
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)))
	return best


func test_queue_when_capacity_too_low() -> void:
	var area: SkiArea = _station()
	var sim: ResortSim = _sim(area, {"attractiveness": 3000, "ticket_capacity": 5000, "parking": 3000})
	_run_until(sim, 660.0)
	var lid: int = area.lifts[0].id
	var people: int = sim.queue_people(lid)
	runner.check(people > 100, "longue file au téléski (%d personnes)" % people)
	runner.check(sim.queue_wait_minutes(lid) > ResortSim.WAIT_LIMIT_MIN, "attente > 10 min (%.0f)" % sim.queue_wait_minutes(lid))
	var found: bool = false
	for c: String in sim.top_complaints(3):
		if c.begins_with("Files d'attente trop longues au Téléski 1"):
			found = true
	runner.check(found, "plainte sur la file : %s" % str(sim.top_complaints(3)))
	runner.check(sim.skiers.size() <= ResortSim.MAX_SKIERS, "plafond de skieurs simulés respecté (%d)" % sim.skiers.size())
	runner.check(sim.present() > sim.skiers.size(), "foule agrégée : %d présents pour %d simulés" % [sim.present(), sim.skiers.size()])


func test_satisfaction_drops_without_linked_piste() -> void:
	var with_piste: ResortSim = _sim(_station(true))
	var without: ResortSim = _sim(_station(false))
	runner.check(without.satisfaction() < with_piste.satisfaction() - 20,
			"satisfaction plus basse sans piste reliée (%d contre %d)" % [without.satisfaction(), with_piste.satisfaction()])
	var c: Array[String] = without.top_complaints(3)
	runner.check(not c.is_empty() and c[0] == "Aucune piste reliée à une remontée", "bonne raison en tête : %s" % str(c))
	_run_until(without, 700.0)
	runner.check(without.visitors_today() == 0 and without.present() == 0, "personne ne paie pour rien skier")
	runner.check(with_piste.top_complaints(5).has("Pas de restaurant"), "plainte « Pas de restaurant »")
	var none: ResortSim = _sim(SkiArea.new(_h()))
	runner.check(none.top_complaints(1) == ["Aucune remontée mécanique"], "station vide : %s" % str(none.top_complaints(1)))


func test_beginners_need_easy_piste() -> void:
	var area: SkiArea = SkiArea.new(_h())
	area.add_lift(_chair())
	_add_piste(area, _red())
	var sim: ResortSim = _sim(area)
	runner.check(sim.top_complaints(5).has("Aucune piste facile pour les débutants"), "plainte débutants : %s" % str(sim.top_complaints(5)))


func test_save_and_reload() -> void:
	var area: SkiArea = _station(true, true)
	var a: ResortSim = _sim(area, {"attractiveness": 100}, 5)
	_run_until(a, 640.0)
	var saved: Dictionary = a.to_dict()
	var text: String = JSON.stringify(saved, "", true, true)
	var parsed: Dictionary = JSON.parse_string(text)
	var b: ResortSim = _sim(area, {"attractiveness": 100}, 99)
	b.load_dict(parsed)
	runner.check(b.clock.day == a.clock.day and b.economy.money == a.economy.money, "horloge et argent rechargés")
	runner.check(b.present() == a.present() and b.visitors_today() == a.visitors_today(), "skieurs rechargés (%d présents)" % a.present())
	for i: int in 200:
		a.step(0.5)
		b.step(0.5)
	runner.check(a.economy.money == b.economy.money and a.present() == b.present(),
			"même suite après rechargement (%d / %d €)" % [a.economy.money, b.economy.money])
	var same_pos: bool = true
	for i: int in a.skiers.size():
		if a.skiers[i].pos.distance_to(b.skiers[i].pos) > 0.01 or a.skiers[i].state != b.skiers[i].state:
			same_pos = false
	runner.check(same_pos, "mêmes positions après rechargement")


func test_determinism() -> void:
	var area: SkiArea = _station(true, true)
	var a: ResortSim = _sim(area, {}, 3)
	var b: ResortSim = _sim(area, {}, 3)
	# Découpages de temps différents : le pas fixe garantit le même résultat.
	for i: int in 600:
		a.step(0.25)
	for i: int in 300:
		b.step(0.5)
	runner.check(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "même graine, même état")
	var c: ResortSim = _sim(area, {}, 4)
	for i: int in 300:
		c.step(0.5)
	runner.check(JSON.stringify(a.to_dict()) != JSON.stringify(c.to_dict()), "autre graine, autre état")


func test_defaults_without_village_and_price() -> void:
	var area: SkiArea = _station()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, Callable())
	runner.check(int(sim.village_totals()["ticket_capacity"]) == 400, "totaux par défaut sans village")
	var base: int = sim.expected_visitors()
	runner.check(base > 50, "visiteurs attendus sans village (%d)" % base)
	sim.set_ticket_price(sim.suggested_ticket_price() * 3)
	runner.check(sim.expected_visitors() < base, "prix élevé : moins de visiteurs")
	runner.check(sim.top_complaints(5)[0].begins_with("Forfait trop cher") or sim.top_complaints(5).any(
			func(c: String) -> bool: return c.begins_with("Forfait trop cher")), "plainte prix")
	sim.set_ticket_price(1000)
	runner.check(sim.economy.ticket_price == Economy.MAX_TICKET_PRICE, "prix borné")


func test_skier_view_reads_sim() -> void:
	var area: SkiArea = _station(true, true)
	var sim: ResortSim = _sim(area, {"attractiveness": 2000, "ticket_capacity": 5000, "parking": 3000})
	_run_until(sim, 630.0)
	var view: SkierView = SkierView.new()
	view.setup(sim)
	var cam: Camera3D = Camera3D.new()
	view.camera = cam
	# En retrait dans le village : la file du téléski est proche, son sommet (270 m plus haut) lointain.
	cam.position = area.lifts[0].bottom + Vector3(0.0, 60.0, 250.0)
	view.refresh(0.016)
	var expected: int = 0
	for sk: ResortSkier in sim.skiers:
		if sk.is_visible():
			expected += 1
	runner.check(expected > 40 and view.visible_count() == expected, "tous les skieurs visibles dessinés (%d / %d)" % [view.visible_count(), expected])
	runner.check(view.near_count + view.walk_count > 0 and view.far_count > 0, "LOD proche et lointain utilisés (proches %d, à pied %d, lointains %d)" % [view.near_count, view.walk_count, view.far_count])
	var worst: int = SkierView.mesh_triangles("ski")
	runner.check(worst <= 300 and worst * ResortSim.MAX_SKIERS < 40000, "budget : %d triangles par skieur" % worst)
	runner.check(view.get_child_count() == 3, "3 MultiMesh (3 appels de dessin au plus)")
	cam.free()
	view.free()


## Tourisme : loisirs (poste « leisure » du bilan), nuitées au prix moyen des lits, attractivité et
## satisfaction des loisirs.
func test_tourism_leisure_and_lodging() -> void:
	var base: ResortSim = _sim(_station(), {"beds": 100, "lodging_revenue": 100 * 30})
	var r0: Dictionary = _run_day(base)
	runner.check(int((r0["revenue"] as Dictionary).get("leisure", -1)) == 0, "sans loisirs : poste Loisirs à 0")
	runner.check(int(r0.get("guests", -1)) > 0, "nuitées dans le bilan (%d)" % int(r0.get("guests", -1)))
	var rich: Dictionary = {"beds": 100, "lodging_revenue": 100 * 80, "leisure_capacity": 300,
		"leisure_revenue": 300 * 10, "leisure_satisfaction": 12, "attractiveness": 60}
	var sim: ResortSim = _sim(_station(), rich)
	var r1: Dictionary = _run_day(sim)
	var rev: Dictionary = r1["revenue"]
	var clients: int = int(r1.get("leisure_clients", 0))
	runner.check(clients > 0 and clients == mini(300, int(round(float(r1["visitors"]) * ResortSim.LEISURE_SHARE))), "clients des loisirs = 50 %% des visiteurs, plafonnés (%d)" % clients)
	runner.check(int(rev.get("leisure", 0)) == clients * 10, "recette Loisirs = clients × prix moyen (%d)" % int(rev.get("leisure", 0)))
	runner.check(int(rev.get("lodging", 0)) == int(r1["guests"]) * 80, "nuits payées au prix moyen des lits (hôtel cher)")
	runner.check(int(r1["visitors"]) > int(r0["visitors"]), "plus d'attractivité = plus de visiteurs (%d > %d)" % [int(r1["visitors"]), int(r0["visitors"])])
	var found: bool = false
	for r: Dictionary in sim.satisfaction_reasons():
		if String(r["text"]).begins_with("Loisirs") and int(r["points"]) == 12:
			found = true
	runner.check(found, "les loisirs comptent dans la satisfaction")
	runner.check(sim.lodging_income(10) == 800 and base.lodging_income(10) == 300, "prix moyen de la nuit")
