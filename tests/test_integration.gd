extends RefCounted
## Intégration (étape 3) : BuildController branché sur l'économie, le village et la démolition ;
## horloge qui avance ; textes flottants agrégés ; remplissage des remontées.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


## Point sur l'axe du secteur central, à d m (horizontaux) au-dessus du pied du versant, décalé de
## side m en x. Repères : Heightfield.difficulty_band (vert ≈ 30–450, bleu ≈ 620–1030…).
func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


## Contrôleur complet (économie + village de départ), sans caméra ni barre.
func _make(money: int = 40000) -> Dictionary:
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	village.add_starter_layout()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 3)
	sim.economy.set_money(money)
	var bc: BuildController = BuildController.new()
	world.add_child(bc)
	bc.setup(_h(), area, null, world)
	bc.set_economy(sim.economy)
	bc.setup_village(village)
	return {"bc": bc, "area": area, "village": village, "sim": sim, "world": world}


func _done(ctx: Dictionary) -> void:
	(ctx["world"] as Node3D).queue_free()


func test_money_is_the_economy() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var sim: ResortSim = ctx["sim"]
	runner.check(bc.money == 40000, "le contrôleur lit l'argent de l'économie")
	sim.economy.earn("tickets", 500, Vector3.ZERO)
	runner.check(bc.money == 40500, "une recette se voit aussitôt dans le contrôleur")
	bc.money = 1234
	runner.check(sim.economy.money == 1234, "écrire money écrit l'économie (un seul compteur)")
	_done(ctx)


func test_build_building_debits() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var village: Village = ctx["village"]
	var sim: ResortSim = ctx["sim"]
	var log: Array[int] = []
	bc.building_built.connect(func(id: int) -> void: log.append(id))
	bc.select_tool("village")
	runner.check(bc.tool == "village", "outil Village disponible avec un village")
	runner.check(String(bc.status()["title"]).contains("Choisis"), "consigne : choisir une carte")
	bc.select_building_type(BuildingCatalog.RESTAURANT)
	var spot: Building = village.find_spot(BuildingCatalog.RESTAURANT, village.buildings[0].xz + Vector2(0.0, 40.0), 0)
	runner.check(spot != null, "une place libre existe")
	bc.tap_ground(spot.xz)
	runner.check(bc.draft_building != null and bc.can_build(), "fantôme valide : %s" % bc.last_error)
	var before: int = village.buildings.size()
	var id: int = bc.confirm()
	var cost: int = BuildingCatalog.build_cost(BuildingCatalog.RESTAURANT)
	runner.check(id > 0 and village.buildings.size() == before + 1, "bâtiment ajouté au village")
	runner.check(sim.economy.money == 40000 - cost, "argent débité dans l'économie (%d)" % sim.economy.money)
	runner.check(log == [id], "signal building_built(id)")
	runner.check(bc.building_pos == null and bc.building_type == "", "retour au choix des cartes")
	# Rotation et refus sur une place prise.
	bc.select_building_type(BuildingCatalog.RESTAURANT)
	bc.tap_ground(spot.xz + Vector2(200.0, 0.0))
	bc.rotate_building()
	runner.check(bc.draft_building.rotation == 90, "tourner : quart de tour")
	var other: Vector2 = village.buildings[0].xz
	bc.building_pos = other
	bc.rotate_building()
	runner.check(not bc.can_build() and bc.last_error != "", "place prise refusée : %s" % bc.last_error)
	runner.check(bc.confirm() == 0, "confirm() refuse")
	_done(ctx)


func test_building_too_expensive() -> void:
	var ctx: Dictionary = _make(2000)
	var bc: BuildController = ctx["bc"]
	bc.select_tool("village")
	bc.select_building_type(BuildingCatalog.HOTEL)
	runner.check(bc.last_error.contains("argent"), "refus clair avant même de poser : %s" % bc.last_error)
	_done(ctx)


func test_upgrade_building() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var village: Village = ctx["village"]
	var sim: ResortSim = ctx["sim"]
	var b: Building = village.buildings[0]
	# Sans outil : toucher un bâtiment ouvre sa fiche.
	bc.tap_ground(b.xz)
	runner.check(bc.sheet_id == b.id, "fiche ouverte sur le bâtiment touché")
	var info: Dictionary = bc.building_info(b.id)
	runner.check(int(info["level"]) == 1 and int(info["upgrade_cost"]) > 0 and String(info["now"]) != "", "fiche : niveau, prix, effet")
	var cost: int = int(info["upgrade_cost"])
	var lv: Array[int] = []
	bc.building_upgraded.connect(func(_id: int, level: int) -> void: lv.append(level))
	runner.check(bc.upgrade_building(b.id) == cost, "amélioration payée")
	runner.check(b.level == 2 and sim.economy.money == 40000 - cost, "niveau 2, argent débité")
	runner.check(lv == [2], "signal building_upgraded")
	sim.economy.set_money(10)
	runner.check(bc.upgrade_building(b.id) == -1 and bc.last_error.contains("argent") and b.level == 2, "trop cher : refus clair")
	bc.tap_ground(Vector2(5.0, 5.0))
	runner.check(bc.sheet_id == 0, "toucher ailleurs ferme la fiche")
	_done(ctx)


func test_demolish_refunds_half() -> void:
	var ctx: Dictionary = _make(100000)
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var village: Village = ctx["village"]
	var sim: ResortSim = ctx["sim"]
	# Une piste à démolir (tracé automatique depuis un départ du télésiège).
	var chair: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(360))
	area.add_lift(chair)
	bc.select_tool("pistes")
	bc.tap_ground(Vector2(chair.top.x, chair.top.z))
	var pid: int = bc.confirm()
	runner.check(pid > 0, "piste construite : %s" % bc.last_error)
	var pcost: int = area.get_piste(pid).cost()
	var m0: int = sim.economy.money
	var log: Array = []
	bc.demolished.connect(func(k: String, id: int, r: int) -> void: log.append([k, id, r]))
	bc.select_tool("demolish")
	var mid: Vector3 = area.get_piste(pid).path[area.get_piste(pid).path.size() / 2]
	bc.tap_ground(Vector2(mid.x, mid.z))
	runner.check(String(bc.demolish_target.get("kind", "")) == "piste", "piste visée")
	runner.check(String(bc.status()["title"]).begins_with("Démolir"), "confirmation demandée")
	runner.check(bc.confirm() == pid, "démolition confirmée")
	runner.check(area.get_piste(pid) == null and bc.view_for(pid) == null, "piste et vue retirées")
	runner.check(sim.economy.money == m0 + int(round(pcost * 0.5)), "remboursement de 50 %")
	runner.check(log.size() == 1 and log[0][0] == "piste", "signal demolished")
	# Bâtiment : la dernière billetterie est protégée, un hôtel se démolit.
	var tickets: Building = null
	var hotel: Building = null
	for b: Building in village.buildings:
		if b.type_id == BuildingCatalog.TICKETS:
			tickets = b
		elif b.type_id == BuildingCatalog.HOTEL:
			hotel = b
	bc.tap_ground(tickets.xz)
	runner.check(not bc.can_build() and bc.last_error.contains("billetterie"), "dernière billetterie protégée : %s" % bc.last_error)
	runner.check(bc.confirm() == 0 and village.get_building(tickets.id) != null, "rien démoli")
	var m1: int = sim.economy.money
	bc.tap_ground(hotel.xz)
	runner.check(bc.confirm() == hotel.id and village.get_building(hotel.id) == null, "hôtel démoli")
	runner.check(sim.economy.money == m1 + int(round(hotel.invested() * 0.5)), "50 % de l'investi remboursé")
	bc.tap_ground(Vector2(10.0, 10.0))
	runner.check(bc.demolish_target.is_empty() and bc.status()["info"] != "", "rien ici : consigne")
	_done(ctx)


func test_piste_refuses_building_footprint() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var r: Rect2 = Rect2(_up(360) - Vector2(10.0, 10.0), Vector2(20.0, 20.0))
	area.obstacle_provider = func() -> Array: return [{"rect": r, "label": "la Billetterie"}]
	var p: Piste = Piste.create(_h(), PackedVector2Array([_up(500), _up(360), _up(210)]))
	area.check_piste(p)
	runner.check(not p.is_valid() and str(p.errors).contains("Billetterie"), "piste sur un bâtiment refusée : %s" % str(p.errors))
	var q: Piste = Piste.create(_h(), PackedVector2Array([_up(500, 120.0), _up(360, 120.0), _up(210, 120.0)]))
	area.check_piste(q)
	runner.check(not str(q.errors).contains("Billetterie"), "piste à côté acceptée par la règle des bâtiments")
	# Et par le contrôleur, avec les vrais bâtiments du village.
	area.obstacle_provider = Callable()
	bc.setup_village(ctx["village"])
	var b: Building = (ctx["village"] as Village).buildings[0]
	var t: Piste = Piste.create(_h(), PackedVector2Array([b.xz + Vector2(0, -150), b.xz, b.xz + Vector2(0, 150)]))
	area.check_piste(t)
	runner.check(str(t.errors).contains("contourne"), "emprise du village refusée : %s" % str(t.errors))
	# Les bâtiments évitent les pistes (blocages croisés).
	runner.check(area.blockers().is_empty(), "aucune piste : aucun blocage")
	_done(ctx)


func test_drag_draws_piste() -> void:
	var ctx: Dictionary = _make(100000)
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var chair: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(500))
	area.add_lift(chair)
	bc.select_tool("pistes")
	runner.check(not bc.drag_begin(), "glisser impossible sans départ")
	var a: Vector2 = area.start_points(chair)[0]
	runner.check(bc.drag_begin(a), "glisser depuis un point de départ")
	var b: Vector2 = area.finish_points(chair)[0]
	if area.finish_points(chair)[1].distance_to(a) < b.distance_to(a):
		b = area.finish_points(chair)[1]
	for i: int in range(1, 41):
		bc.drag_ground(a.lerp(b, float(i) / 40.0))
	bc.drag_end_ground(b)
	runner.check(bc.waypoints.size() >= 5, "un point tous les ~40 m (%d points)" % bc.waypoints.size())
	runner.check(bc.can_build(), "piste glissée valide : %s" % bc.last_error)
	runner.check(not bc.dragging, "glisser terminé")
	_done(ctx)


func test_max_climb_tolerant() -> void:
	runner.check(is_equal_approx(Piste.MAX_CLIMB, 8.0), "bosse tolérée : 8 m")


func test_day_advances() -> void:
	var ctx: Dictionary = _make()
	var sim: ResortSim = ctx["sim"]
	var days: Array[int] = []
	sim.day_ended.connect(func(r: Dictionary) -> void: days.append(int(r["day"])))
	var h0: float = sim.clock.hour()
	sim.step(10.0)
	runner.check(sim.clock.hour() > h0, "l'heure avance")
	var guard: int = 0
	while days.is_empty() and guard < 5000:
		sim.step(1.0)
		guard += 1
	runner.check(days == [1], "fin de la journée 1 (bilan émis)")
	var g2: int = 0
	while sim.clock.day == 1 and g2 < 1000:
		sim.step(0.5)
		g2 += 1
	runner.check(sim.clock.day == 2 and g2 < 60, "nuit courte : jour 2 en %.0f s de simulation" % (g2 * 0.5))
	_done(ctx)


func test_floating_text_aggregates() -> void:
	var ft: FloatingText = FloatingText.new()
	for i: int in 20:
		ft.add_gain(30, Vector3(100.0, 0.0, 100.0))
	ft.add_gain(15, Vector3(400.0, 0.0, 400.0))
	runner.check(ft.pending_count() == 2, "gains agrégés par lieu")
	ft.advance(0.05)
	runner.check(ft.shown_count == 2, "un texte par lieu")
	ft.add_gain(30, Vector3(100.0, 0.0, 100.0))
	ft.advance(0.1)
	runner.check(ft.shown_count == 2, "pas plus d'un texte par 0,5 s et par lieu")
	ft.advance(0.5)
	runner.check(ft.shown_count == 3, "le cumul suivant s'affiche après la fenêtre")
	ft.free()


func test_lift_view_occupancy() -> void:
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(400))
	l.id = 5
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var lv: LiftView = LiftView.new()
	world.add_child(lv)
	lv.build(l)
	lv.commit()
	runner.check(lv.up_line_places() > 0, "places offertes en montée")
	lv.occupancy = 0.0
	lv._update_dynamic()
	runner.check(lv.riders_visible == 0, "remontée vide : aucun skieur affiché")
	lv.occupancy = 1.0
	lv._update_dynamic()
	var full: int = lv.riders_visible
	lv.occupancy = 0.3
	lv._update_dynamic()
	runner.check(full > 0 and lv.riders_visible > 0 and lv.riders_visible < full, "remplissage proportionnel (%d / %d)" % [lv.riders_visible, full])
	world.queue_free()


func test_locks_and_empty_stars() -> void:
	var ctx: Dictionary = _make(100000)
	var bc: BuildController = ctx["bc"]
	var sim: ResortSim = ctx["sim"]
	var prog: Progression = Progression.new()
	bc.lock_reason = func(f: String) -> String: return "" if prog.is_unlocked(f) else "débloqué plus tard"
	bc.select_tool("lifts")
	bc.set_lift_kind(Lift.Kind.CHAIR)
	runner.check(bc.lift_kind == Lift.Kind.TBAR and bc.last_error.contains("verrouillé"), "télésiège verrouillé : %s" % bc.last_error)
	runner.check((bc.status()["locked"] as Dictionary).has(Lift.Kind.CHAIR), "verrou transmis à la barre")
	bc.select_tool("village")
	bc.select_building_type(BuildingCatalog.SCHOOL)
	runner.check(bc.building_type == "" and bc.last_error.contains("verrouillé"), "école verrouillée")
	var b: Building = (ctx["village"] as Village).buildings[0]
	runner.check(bc.upgrade_building(b.id) == -1 and String(bc.building_info(b.id)["locked"]) != "", "niveau 2 verrouillé")
	# À vide (aucun visiteur), la station n'a pas d'étoile (paliers) et aucun objectif de satisfaction
	# ne se valide, même avec une satisfaction « de base » élevée.
	prog.evaluate({"satisfaction": sim.satisfaction(), "buildings_by_type": {"tickets": 1},
		"days_completed": 1, "last_day_visitors": 0, "last_day_satisfaction": 100})
	runner.check(prog.tier() == 0, "0 étoile sans palier terminé (%d)" % prog.tier())
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		if String(o["metric"]).begins_with("happy_day."):
			runner.check(not prog.is_done(String(o["id"])), "%s non validé à 0 visiteur" % o["id"])
	_done(ctx)


## Tracé vide : un glisser qui part de la gare d'arrivée du téléski commence la piste (point aimanté),
## un glisser parti ailleurs (loin de toute gare) reste pour la caméra.
func test_drag_starts_from_lift_top() -> void:
	var ctx: Dictionary = _make(100000)
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var bottom: Vector2 = _up(20)
	var top: Vector2 = _up(360)
	area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, bottom, top))
	bc.select_tool("pistes")
	var start: Variant = bc.drag_start_for_ground(top + Vector2(10.0, 5.0))
	runner.check(start is Vector2 and area.start_area_lift(start as Vector2) != null, "départ pris dans l'aire de la gare d'arrivée")
	runner.check(bc.drag_start_for_ground(_up(690, 300.0)) == null, "loin de toute gare : le glisser déplace la caméra")
	runner.check(bc.drag_begin(start), "glisser commencé depuis le sommet")
	var a: Vector2 = start as Vector2
	var end: Vector2 = area.snap_point(bottom) as Vector2
	for i: int in range(1, 41):
		bc.drag_ground(a.lerp(end, float(i) / 40.0))
	bc.drag_end_ground(end)
	runner.check(bc.waypoints.size() >= 3 and bc.can_build(), "piste glissée du sommet au pied : %s" % bc.last_error)
	_done(ctx)


## Première bleue atteignable : télésiège du bas de la combe jusqu'à mi-pente (v = 0,60), piste tout
## droit de sa gare d'arrivée à son pied = bleue valide.
func test_first_blue_reachable() -> void:
	var h: Heightfield = _h()
	var area: SkiArea = SkiArea.new(h)
	# Télésiège depuis le pied jusqu'au milieu de la bande bleue du secteur central.
	var band: Vector2 = Heightfield.difficulty_band(Piste.Difficulty.BLUE, Heightfield.Lane.CENTER)
	var b: Vector2 = _up(20)
	var t: Vector2 = _up((band.x + band.y) * 0.5)
	runner.check(area.add_lift(Lift.create(h, Lift.Kind.CHAIR, b, t)) > 0, "télésiège posé")
	var a: Vector2 = area.snap_point(t) as Vector2
	var e: Vector2 = area.snap_point(b) as Vector2
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 9:
		pts.append(a.lerp(e, float(i) / 8.0))
	var p: Piste = Piste.create(h, pts)
	area.check_piste(p)
	runner.check(p.is_valid() and p.difficulty == Piste.Difficulty.BLUE,
			"piste bleue valide (%d, %.0f %%) %s" % [p.difficulty, p.max_slope_pct, p.errors])


## Pendant le tracé, la barre reçoit la couleur prévue (pastille + mot dans la consigne) et ce que la
## piste apporte à l'objectif actif ; la barre l'affiche (ligne « objectif »), et une piste trop raide
## pour l'objectif de couleur reçoit un conseil.
func test_planned_color_and_goal_while_drawing() -> void:
	var ctx: Dictionary = _make(100000)
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var bar: BuildBar = BuildBar.new()
	bar.layout_size_override = Vector2(390, 844)
	bar._ready()   # hors arbre (le lanceur tourne avant la première image) : construction directe
	bc.bar = bar
	var prog: Progression = Progression.new()
	bc.goal_provider = func(d: int, linked: bool) -> Dictionary: return prog.piste_feedback(d, linked)
	var bottom: Vector2 = _up(20)
	var top: Vector2 = _up(360)
	area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, bottom, top))
	prog.evaluate({"lifts_by_kind": {"tbar": 1}, "buildings_by_type": {"tickets": 1}})
	runner.check(String(prog.current()["id"]) == "first_piste", "objectif : première descente")
	bc.select_tool("pistes")
	bar.open("pistes")
	var start: Vector2 = bc.drag_start_for_ground(top) as Vector2
	bc.drag_begin(start)
	var end: Vector2 = area.snap_point(bottom) as Vector2
	var saw_color: bool = false
	for i: int in range(1, 41):
		bc.drag_ground(start.lerp(end, float(i) / 40.0))
		var st: Dictionary = bc.status()
		if int(st.get("difficulty", -1)) >= 0:
			saw_color = true
			var word: String = Piste.difficulty_name(int(st["difficulty"])).to_lower()
			runner.check(String(st["title"]).contains(word), "couleur dans la consigne en direct : %s" % st["title"])
			break
	runner.check(saw_color, "couleur prévue affichée pendant le glisser (avant de lever le doigt)")
	bc.drag_end_ground(end)
	bc.piste_color = bc.draft_piste.difficulty   # couleur choisie = couleur tracée : la ligne parle de l'objectif
	var st2: Dictionary = bc.status()
	var goal: Dictionary = st2.get("goal", {})
	runner.check(bool(goal.get("ok", false)) and String(goal["text"]).contains("Première descente"),
			"la barre dit que la piste remplit l'objectif (%s)" % goal)
	bc._refresh()
	runner.check(bar._chip.visible and bar._chip_label.text == Piste.difficulty_name(int(st2["difficulty"])), "pastille couleur affichée")
	runner.check(bar._goal_box.visible and bar._goal_label.text.replace("\n", " ").contains("Première descente"), "ligne objectif affichée")
	# Bonus verte actif après une première noire : une piste plus raide qu'une verte reçoit un conseil.
	prog.evaluate({"lifts_by_kind": {"tbar": 1}, "buildings_by_type": {"tickets": 1}, "linked_by_color": {"black": 1}})
	var diff: int = int(st2["difficulty"])
	var g2: Dictionary = prog.piste_feedback(Piste.Difficulty.RED, true)
	runner.check(not bool(g2["ok"]) and String(g2["text"]).contains("Trop raide pour une verte"), "conseil : %s" % g2)
	runner.check(diff >= 0, "couleur connue")
	bc.bar = null
	bar.free()
	_done(ctx)
