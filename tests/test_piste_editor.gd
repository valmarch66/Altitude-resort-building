extends RefCounted
## Étape 12 (pistes) : largeur par tronçon, pente et faisabilité par tronçon, éditeur (annuler/rétablir,
## épingles déplaçables, modifier et prolonger), pylônes à garde au sol constante, anciennes parties.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


func _make(money: int = 200000) -> Dictionary:
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var area: SkiArea = SkiArea.new(_h())
	var bc: BuildController = BuildController.new()
	world.add_child(bc)
	bc.setup(_h(), area, null, world)
	bc.money = money
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(360))
	area.add_lift(l)
	return {"bc": bc, "area": area, "world": world, "lift": l}


func _done(ctx: Dictionary) -> void:
	(ctx["world"] as Node3D).queue_free()


func test_widths_sections_and_save() -> void:
	var pts: PackedVector2Array = PackedVector2Array([_up(340, 20.0), _up(200, 40.0), _up(60, 10.0)])
	var p: Piste = Piste.create(_h(), pts, PackedFloat32Array([40.0, 32.0]))
	runner.check(p.half_widths.size() == p.path.size(), "une demi-largeur par échantillon")
	runner.check(is_equal_approx(p.half_width_at(0), 20.0) and is_equal_approx(p.half_width_at(p.path.size() - 1), 16.0),
			"largeur du tronçon au départ (40 m) et à l'arrivée (32 m)")
	runner.check(is_equal_approx(p.max_half_width(), 20.0), "plus grande demi-largeur")
	var secs: Array[Dictionary] = p.sections()
	runner.check(secs.size() >= 2, "au moins deux tronçons (%d)" % secs.size())
	for s: Dictionary in secs:
		runner.check(float(s["max"]) >= float(s["mean"]) - 0.01 and float(s["mean"]) > 0.0, "pente moyenne ≤ max : %s" % str(s))
	runner.check(p.mean_slope_pct > 0.0 and p.mean_slope_pct <= p.max_slope_pct, "pente moyenne de la piste (%d %%)" % int(p.mean_slope_pct))
	var d: Dictionary = p.to_dict()
	runner.check(d.has("widths"), "largeurs sauvegardées")
	var q: Piste = Piste.from_dict(_h(), d)
	runner.check(q.widths == p.widths and is_equal_approx(q.mean_width(), p.mean_width()), "largeurs rechargées")
	# Ancienne piste : pas de clé, 28 m partout, prix d'avant.
	var old: Piste = Piste.create(_h(), pts)
	runner.check(not old.to_dict().has("widths") and is_equal_approx(old.mean_width(), Piste.WIDTH), "ancienne piste : 28 m, aucune clé")
	runner.check(old.cost() == Piste.COST_BASE + int(round(old.length * Piste.COST_PER_M)), "ancienne piste : même prix qu'avant")
	runner.check(p.cost() != old.cost(), "la largeur change le prix")


func test_flags_mark_steep_and_climb() -> void:
	# Un tracé qui remonte : les échantillons fautifs sont marqués (couleur de faisabilité).
	var pts: PackedVector2Array = PackedVector2Array([_up(300, 0.0), _up(80, 0.0), _up(260, 60.0)])
	var p: Piste = Piste.create(_h(), pts)
	runner.check(not p.is_valid(), "tracé qui remonte refusé")
	var bad: int = 0
	for f: int in p.flags:
		if f & Piste.FLAG_CLIMB:
			bad += 1
	runner.check(bad > 0, "échantillons qui remontent marqués (%d)" % bad)
	var any_bad_section: bool = false
	for s: Dictionary in p.sections():
		if not bool(s["ok"]):
			any_bad_section = true
	runner.check(any_bad_section, "un tronçon au moins est signalé")


func test_undo_redo_and_width() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var l: Lift = ctx["lift"]
	bc.select_tool("pistes")
	bc.tap_ground(Vector2(l.top.x, l.top.z) + Vector2(10.0, 10.0))
	var auto_pts: PackedVector2Array = bc.waypoints.duplicate()
	runner.check(auto_pts.size() >= 2, "tracé automatique (%d points)" % auto_pts.size())
	runner.check(is_equal_approx(bc.current_width(), Piste.default_width(Piste.Difficulty.GREEN)), "verte : largeur proposée %d m" % int(bc.current_width()))
	var cost0: int = bc.current_cost()
	bc.change_width(1)
	runner.check(is_equal_approx(bc.current_width(), Piste.default_width(0) + Piste.WIDTH_STEP), "élargie d'un cran")
	runner.check(bc.current_cost() > cost0, "plus large, plus cher (%d > %d)" % [bc.current_cost(), cost0])
	bc.undo_point()
	runner.check(is_equal_approx(bc.current_width(), Piste.default_width(0)), "annuler : largeur d'avant")
	runner.check(bc.status()["can_redo"] == true, "rétablir possible")
	bc.redo_point()
	runner.check(is_equal_approx(bc.current_width(), Piste.default_width(0) + Piste.WIDTH_STEP), "rétablir : de nouveau élargie")
	# Une épingle choisie : seuls ses tronçons changent.
	if bc.waypoints.size() >= 3:
		bc.select_pin(1)
		bc.change_width(-1)
		bc.change_width(-1)
		runner.check(bc.seg_widths[0] < bc.seg_widths[bc.seg_widths.size() - 1] or bc.seg_widths.size() <= 2,
				"tronçon choisi rétréci seul : %s" % str(bc.seg_widths))
		# Épingle déplacée puis annulée.
		var before: Vector2 = bc.waypoints[1]
		bc._push_history()
		bc.move_pin(1, before + Vector2(30.0, 0.0), true)
		runner.check(bc.waypoints[1].distance_to(before) > 20.0, "épingle déplacée")
		bc.undo_point()
		runner.check(bc.waypoints[1].distance_to(before) < 0.01, "annuler : épingle revenue")
	var id: int = bc.confirm()
	runner.check(id > 0, "piste construite avec ses largeurs : %s" % bc.last_error)
	var p: Piste = (ctx["area"] as SkiArea).get_piste(id)
	runner.check(p != null and not p.widths.is_empty(), "largeurs gardées par la piste")
	runner.check(not bc.status()["can_redo"], "historique remis à zéro")
	_done(ctx)


func test_edit_existing_piste() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var l: Lift = ctx["lift"]
	bc.select_tool("pistes")
	bc.tap_ground(Vector2(l.top.x, l.top.z) + Vector2(10.0, 10.0))
	var id: int = bc.confirm()
	runner.check(id > 0, "piste construite")
	var p: Piste = area.get_piste(id)
	var money0: int = bc.money
	# Toucher l'arrivée : la piste s'ouvre dans l'éditeur.
	bc.tap_ground(Vector2(p.finish().x, p.finish().z))
	runner.check(bc.editing_id == id and bc.waypoints.size() == p.waypoints.size(), "piste ouverte pour modification")
	runner.check(not (bc.view_for(id) as Node3D).visible, "vue d'origine masquée pendant la modification")
	runner.check(bc.current_cost() == 0, "rien à payer sans changement (%d)" % bc.current_cost())
	bc.change_width(1)
	var extra: int = bc.current_cost()
	runner.check(extra > 0, "élargir : on paie le surplus (%d)" % extra)
	var got: int = bc.confirm()
	runner.check(got == id and area.pistes.size() == 1, "même piste, modifiée : %s" % bc.last_error)
	runner.check(area.get_piste(id).mean_width() > p.mean_width(), "piste plus large")
	runner.check(area.get_piste(id).name == p.name, "nom conservé")
	runner.check(bc.money == money0 - extra, "seul le surplus est débité")
	runner.check(bc.view_for(id) is PisteView and (bc.view_for(id) as Node3D).visible, "nouvelle vue affichée")
	# Étape 14 : « Annuler » (10 s) aussi après une modification : tracé d'avant et surplus remboursé.
	runner.check(bc.can_undo_build(), "modification annulable")
	runner.check(bc.undo_last_build() == extra, "surplus remboursé")
	runner.check(bc.money == money0 and is_equal_approx(area.get_piste(id).mean_width(), p.mean_width()), "largeur d'origine revenue")
	runner.check(bc.view_for(id) is PisteView and (bc.view_for(id) as Node3D).visible, "vue d'origine reconstruite")
	# Annuler une modification réaffiche la piste d'origine.
	bc.tap_ground(Vector2(area.get_piste(id).finish().x, area.get_piste(id).finish().z))
	bc.cancel()
	runner.check((bc.view_for(id) as Node3D).visible, "annuler : piste d'origine réaffichée")
	_done(ctx)


func test_lift_info_and_pylons() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	bc.select_tool("lifts")
	bc.set_lift_kind(Lift.Kind.CHAIR)
	bc.tap_ground(_up(30, 200.0))
	bc.tap_ground(_up(900, 200.0))
	var info: String = String(bc.status()["info"])
	runner.check(info.contains("Dénivelé") and info.contains("skieurs/h"), "dénivelé et débit pendant le tracé : %s" % info)
	var dl: Lift = bc.draft_lift
	runner.check(dl.pylon_heights.size() == dl.pylons.size(), "une hauteur par pylône")
	var h: float = float(dl.spec()["cable_h"])
	var ok: bool = true
	for ph: float in dl.pylon_heights:
		if ph < h * Lift.PYLON_MIN_K - 0.01 or ph > h * Lift.PYLON_MAX_K + 0.01:
			ok = false
	runner.check(ok, "hauteurs dans les bornes : %s" % str(dl.pylon_heights))
	# Garde au sol respectée partout entre les pylônes (hors zones de gare).
	var worst: float = INF
	for k: int in range(1, dl.cable.size()):
		var a: Vector3 = dl.cable[k - 1]
		var b: Vector3 = dl.cable[k]
		for j: int in range(1, 10):
			var q: Vector3 = a.lerp(b, float(j) / 10.0)
			var from_b: float = Vector2(q.x - dl.bottom.x, q.z - dl.bottom.z).length()
			if from_b < Lift.STATION_ZONE or dl.length - from_b < Lift.STATION_ZONE:
				continue
			worst = minf(worst, q.y - _h().height_at(q.x, q.z))
	runner.check(worst >= float(dl.spec()["clearance"]) - 0.5, "garde au sol ≥ minimum (%.1f m)" % worst)
	_done(ctx)


func test_lift_bottom_links_to_piste_finish() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	# Piste libre (sans remontée au pied) : une remontée posée près de son arrivée s'y raccorde.
	var pts: PackedVector2Array = PackedVector2Array([_up(700, 400.0), _up(450, 420.0), _up(250, 400.0)])
	var p: Piste = Piste.create(_h(), pts)
	area.pistes.append(p)
	p.id = 999
	bc.select_tool("lifts")
	bc.tap_ground(Vector2(p.finish().x, p.finish().z) + Vector2(15.0, 5.0))
	runner.check(bc.lift_bottom != null and (bc.lift_bottom as Vector2).distance_to(Vector2(p.finish().x, p.finish().z)) <= SkiArea.LINK_RADIUS,
			"départ posé au pied de la piste")
	runner.check(String(bc.status()["info"]).contains("raccordé"), "raccord annoncé : %s" % bc.status()["info"])
	_done(ctx)


func test_old_fixtures_keep_widths_default() -> void:
	for path: String in ["res://tests/fixtures/save_v1.json", "res://tests/fixtures/save_v1_advanced.json"]:
		var d: Dictionary = SaveGame.read(path)
		var area: SkiArea = SkiArea.new(_h())
		var village: Village = Village.new(_h())
		var sim: ResortSim = ResortSim.new()
		sim.setup(area, village.totals, 7)
		SaveGame.restore_world(d, area, village, sim)
		var ok: bool = not area.pistes.is_empty()
		for p: Piste in area.pistes:
			if not p.widths.is_empty() or not is_equal_approx(p.mean_width(), Piste.WIDTH):
				ok = false
		runner.check(ok, "anciennes pistes : 28 m partout (%s, %d pistes)" % [path, area.pistes.size()])
