extends RefCounted
## Étape 8, lot H : aires de départ, embranchements, arrivée automatique, améliorations de remontée,
## anciennes sauvegardes conservées.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


## Télésiège jusqu'en haut de la bande rouge du secteur central (toutes les couleurs en partent).
func _big_chair(area: SkiArea) -> Lift:
	var top_d: float = Heightfield.difficulty_band(Piste.Difficulty.RED, Heightfield.Lane.CENTER).y - 130.0
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(top_d))
	area.add_lift(l)
	return l


## Construit des pistes automatiques depuis l'aire de `l` (points de l'aire tout autour, 4 couleurs).
func _fill_station(area: SkiArea, l: Lift, want: int) -> int:
	var t: Vector2 = Vector2(l.top.x, l.top.z)
	var built: int = 0
	for k: int in 16:
		for c: int in [1, 2, 0, 3]:
			if built >= want:
				return built
			var st: Dictionary = area.start_at(t + Vector2.from_angle(TAU * float(k) / 16.0) * 40.0)
			if st.is_empty():
				continue
			var r: Dictionary = area.auto_piste(st, c)
			if not r.has("points"):
				continue
			var p: Piste = Piste.create(_h(), r["points"] as PackedVector2Array)
			area.check_new_piste(p)
			if p.is_valid() and area.add_piste(p) > 0:
				built += 1
	return built


func _to_open(sim: ResortSim) -> void:
	var guard: int = 0
	while sim.clock.minutes < GameClock.OPEN + 5.0 and guard < 20000:
		sim.step(0.5)
		guard += 1


func test_start_area_many_pistes_one_station() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = _big_chair(area)
	var t: Vector2 = Vector2(l.top.x, l.top.z)
	runner.check(area.start_at(t + Vector2(0.0, 50.0)).get("lift") == l, "point à 50 m de la gare : dans l'aire de départ")
	runner.check(area.start_at(t + Vector2(80.0, 0.0)).is_empty(), "à 80 m, hors de toute piste : pas de départ")
	var near: Dictionary = area.start_at(t + Vector2(3.0, 0.0))
	runner.check((near["xz"] as Vector2).distance_to(t) >= SkiArea.START_MIN - 0.1, "départ repoussé hors du bâtiment de la gare")
	var t0: int = Time.get_ticks_msec()
	var n: int = _fill_station(area, l, 6)
	print("    %d pistes depuis une gare en %d ms" % [n, Time.get_ticks_msec() - t0])
	runner.check(n >= 6, "6 pistes depuis la même gare, au-delà des 4 anciens départs (%d)" % n)
	var served: int = 0
	for p: Piste in area.pistes:
		if area.lifts_serving(p).has(l):
			served += 1
	runner.check(served == area.pistes.size(), "toutes desservies par le télésiège (%d)" % served)
	for p: Piste in area.pistes:
		var f: Vector2 = Vector2(p.finish().x, p.finish().z)
		var ok: bool = p.join_id != 0 or f.distance_to(Vector2(l.bottom.x, l.bottom.z)) <= SkiArea.LINK_RADIUS
		runner.check(ok, "%s : arrivée au pied ou jonction" % p.name)


func test_branch_from_piste() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = _big_chair(area)
	runner.check(_fill_station(area, l, 1) == 1, "piste mère construite")
	var mother: Piste = area.pistes[0]
	var k: int = mother.path.size() / 4
	var st: Dictionary = area.start_at(Vector2(mother.path[k].x + 3.0, mother.path[k].z))
	runner.check(st.get("parent") == mother, "toucher la piste : départ d'embranchement")
	var built: Piste = null
	for kk: int in [k, mother.path.size() / 3, mother.path.size() / 5, 3]:
		st = area.start_at(Vector2(mother.path[kk].x, mother.path[kk].z))
		for c: int in [0, 1, 2, 3]:
			if built != null or st.is_empty():
				break
			var r: Dictionary = area.auto_piste(st, c)
			if r.has("points"):
				var p: Piste = Piste.create(_h(), r["points"] as PackedVector2Array)
				area.check_new_piste(p)
				if p.is_valid() and area.add_piste(p) > 0:
					built = p
	runner.check(built != null, "embranchement tracé et construit")
	if built == null:
		return
	runner.check(built.branch_of == mother.id and built.branch_at > 0, "embranchement reconnu (piste %d, point %d)" % [built.branch_of, built.branch_at])
	runner.check(area.lifts_serving(built).has(l), "l'embranchement est desservi par la remontée de la piste mère")
	runner.check(area.chain_of("piste", built.id)["pistes"].has(mother.id), "mise en avant : la piste mère fait partie de la chaîne")
	# Simulation : des skieurs prennent l'embranchement en descendant la piste mère.
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, func() -> Dictionary: return {"beds": 400, "parking": 600, "ticket_capacity": 2000}, 3)
	runner.check(sim.linked_pistes().has(built), "embranchement compté parmi les pistes reliées")
	var took: bool = false
	_to_open(sim)
	for i: int in 4000:
		sim.step(0.25)
		for sk: ResortSkier in sim.skiers:
			if sk.state == ResortSkier.State.SKI and sk.piste_id == built.id:
				took = true
		if took:
			break
	runner.check(took, "un skieur emprunte l'embranchement")
	# Rechargement : l'embranchement se déduit du tracé.
	var again: SkiArea = SkiArea.new(_h())
	again.load_dict(area.to_dict())
	var b2: Piste = again.get_piste(built.id)
	runner.check(b2 != null and b2.branch_of == mother.id, "embranchement retrouvé au chargement")


## Tracé étalé sur plusieurs images (PisteRouteJob.step) : même résultat que d'un seul tenant.
func test_route_job_in_steps() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = _big_chair(area)
	_fill_station(area, l, 4)
	var st: Dictionary = area.start_at(Vector2(l.top.x, l.top.z) + Vector2(0.0, 40.0))
	var whole: Dictionary = area.auto_piste(st, Piste.Difficulty.BLUE)
	var job: PisteRouteJob = area.auto_piste_job(st, Piste.Difficulty.BLUE)
	var steps: int = 0
	while not job.step(3):
		steps += 1
	runner.check(steps > 1, "recherche découpée en plusieurs pas (%d)" % steps)
	runner.check(str(job.result()) == str(whole), "même tracé qu'en un seul calcul")


func test_auto_finish_rules() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = _big_chair(area)
	var b: Vector2 = Vector2(l.bottom.x, l.bottom.z)
	var near: Dictionary = area.auto_finish(b + Vector2(30.0, 10.0))
	runner.check(near.has("points") and String(near["how"]) == "lift", "arrivée près du pied : aimantée")
	var mid: Dictionary = area.auto_finish(_up(300, 200.0))
	runner.check(mid.has("points") and area.snap_point((mid["points"] as PackedVector2Array)[-1], "finish") != null,
			"arrivée au milieu de la pente : prolongée jusqu'au pied le plus proche")
	var lone: SkiArea = SkiArea.new(_h())
	var r: Dictionary = lone.auto_finish(_up(900))
	runner.check(r.has("error") and String(r["error"]).contains("pied d'une remontée"), "rien en aval : message clair (%s)" % r.get("error", ""))


func test_lift_upgrades() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var l: Lift = _big_chair(area)
	var cap0: float = l.capacity()
	var ride0: float = l.ride_seconds()
	var c1: int = l.upgrade_cost("capacity")
	runner.check(c1 > 0 and l.seats() == 2, "télésiège 2 places, amélioration à %d" % c1)
	runner.check(area.upgrade_lift(l.id, "capacity") and l.seats() == 4 and l.capacity() > cap0, "4 places : débit %d → %d" % [int(cap0), int(l.capacity())])
	var c2: int = l.upgrade_cost("capacity")
	runner.check(c2 > c1, "niveau suivant plus cher (%d > %d)" % [c2, c1])
	area.upgrade_lift(l.id, "capacity")
	runner.check(l.seats() == 6 and bool(l.look()["detachable"]) and l.upgrade_cost("capacity") == -1, "débrayable 6 places, niveau maximum")
	runner.check(not area.upgrade_lift(l.id, "capacity"), "au-delà du maximum : refusé")
	area.upgrade_lift(l.id, "speed")
	runner.check(l.ride_seconds() < ride0 * 0.85, "montée plus rapide (%d s → %d s)" % [int(ride0), int(l.ride_seconds())])
	runner.check(l.upkeep_factor() > 1.5 and l.upgrades_spent() == c1 + c2 + int(round(float(l.cost()) * 0.35 / 100.0)) * 100, "entretien et investissement suivis")
	var costs: Dictionary = Economy.daily_costs(area, 0)
	runner.check(int(costs["lifts"]) > int(Economy.LIFT_UPKEEP[Lift.Kind.CHAIR]), "entretien quotidien augmenté (%d)" % int(costs["lifts"]))
	var back: Lift = Lift.from_dict(_h(), l.to_dict())
	runner.check(back.capacity_level == 2 and back.speed_level == 1, "améliorations sauvegardées")
	var old: Lift = Lift.from_dict(_h(), {"id": 3, "kind": Lift.Kind.TBAR, "from": [100.0, 100.0], "to": [100.0, 400.0]})
	runner.check(old.capacity_level == 0 and old.speed_level == 0, "ancienne remontée : niveaux d'origine")


## Files d'attente : à demande égale, un télésiège amélioré attend moins.
func test_upgrade_shortens_queue() -> void:
	var waits: Array[float] = []
	for lv: int in [0, 2]:
		var area: SkiArea = SkiArea.new(_h())
		var l: Lift = _big_chair(area)
		_fill_station(area, l, 2)
		for i: int in lv:
			area.upgrade_lift(l.id, "capacity")
		var sim: ResortSim = ResortSim.new()
		sim.setup(area, func() -> Dictionary: return {"beds": 2000, "parking": 3000, "ticket_capacity": 4000}, 5)
		_to_open(sim)
		var total: float = 0.0
		for i: int in 2400:
			sim.step(0.25)
			if i % 40 == 0:
				total += sim.queue_wait_minutes(l.id)
		waits.append(total)
	runner.check(waits[1] < waits[0] * 0.8, "attente cumulée plus courte après amélioration (%d → %d)" % [int(waits[0]), int(waits[1])])


## Vraie partie avancée (v7) : rechargée avec le nouveau raccordement, aucune piste gardée ne perd sa remontée.
func test_old_save_keeps_links() -> void:
	var d: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	village.add_starter_layout()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	SaveGame.restore_world(d, area, village, sim)
	runner.check(area.pistes.size() >= 15 and area.lifts.size() == 5, "partie chargée (%d pistes, %d remontées)" % [area.pistes.size(), area.lifts.size()])
	var linked_old: int = 0
	var linked_new: int = 0
	for p: Piste in area.pistes:
		for l: Lift in area.lifts:
			if Vector2(l.top.x, l.top.z).distance_to(Vector2(p.start().x, p.start().z)) <= SkiArea.LINK_RADIUS:
				linked_old += 1
				break
		if not area.lifts_serving(p).is_empty():
			linked_new += 1
	runner.check(linked_new >= linked_old, "pistes desservies : %d (avant : %d)" % [linked_new, linked_old])
	var ids: Array[int] = []
	for p: Piste in area.pistes:
		ids.append(p.id)
	var again: SkiArea = SkiArea.new(_h())
	again.load_dict(area.to_dict())
	var same: bool = again.pistes.size() == ids.size()
	for id: int in ids:
		same = same and again.get_piste(id) != null
	runner.check(same, "sauvegarde puis rechargement : toutes les pistes gardées")


## Outil : toucher n'importe où dans l'aire, glisser depuis l'aire jusqu'à mi-pente (arrivée automatique).
func test_build_controller_area_and_drag() -> void:
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var area: SkiArea = SkiArea.new(_h())
	var bc: BuildController = BuildController.new()
	world.add_child(bc)
	bc.setup(_h(), area, null, world)
	bc.money = 500000
	var l: Lift = _big_chair(area)
	var t: Vector2 = Vector2(l.top.x, l.top.z)
	bc.select_tool("pistes")
	runner.check(bc.markers.area_count() == 1, "aire de départ affichée")
	bc.set_piste_color(Piste.Difficulty.BLUE)
	bc.tap_ground(t + Vector2(-25.0, -30.0))
	runner.check(bc.can_build() or bc.route_error != "", "toucher dans l'aire : tracé ou message (%s)" % bc.last_error)
	bc.cancel()
	var s: Variant = bc.drag_start_for_ground(t + Vector2(20.0, -35.0))
	runner.check(s is Vector2, "glisser depuis l'aire accepté")
	bc.drag_begin(s)
	var mid: Vector2 = (s as Vector2).lerp(Vector2(l.bottom.x, l.bottom.z), 0.55) + Vector2(60.0, 0.0)
	for i: int in range(1, 21):
		bc.drag_ground((s as Vector2).lerp(mid, float(i) / 20.0))
	runner.check(bc.draft_piste != null and int(bc.status().get("difficulty", -1)) >= 0, "couleur prévue en direct pendant le glisser")
	bc.drag_end_ground(mid)
	var last: Vector2 = bc.waypoints[bc.waypoints.size() - 1]
	runner.check(area.snap_point(last, "finish") != null or area.piste_at(last, 4.0) != null, "arrivée raccordée automatiquement")
	runner.check(bc.can_build(), "piste glissée constructible : %s" % bc.last_error)
	# Fiche et amélioration depuis l'outil.
	var c: int = l.upgrade_cost("speed")
	runner.check(bc.upgrade_lift(l.id, "speed") == c and l.speed_level == 1, "amélioration payée (%d)" % c)
	runner.check(int(bc.lift_info(l.id)["speed"]["level"]) == 1, "fiche à jour")
	world.queue_free()
