extends RefCounted
## Étape 2 : pistes, remontées et domaine skiable (simulation pure).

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


func _up_line(d0: float, d1: float, n: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		pts.append(_up(lerpf(d0, d1, float(i) / float(n - 1))))
	return pts


func test_piste_resample_and_measures() -> void:
	var p: Piste = Piste.create(_h(), _up_line(1000, 40, 6))
	runner.check(p.is_valid(), "piste de combe valide : %s" % str(p.errors))
	runner.check(p.path.size() > 30, "tracé rééchantillonné (%d points)" % p.path.size())
	var ok_step: bool = true
	for i: int in range(1, p.path.size() - 1):
		var d: float = Vector2(p.path[i].x - p.path[i - 1].x, p.path[i].z - p.path[i - 1].z).length()
		if absf(d - Piste.SAMPLE_STEP) > 0.6:
			ok_step = false
	runner.check(ok_step, "pas de 10 m le long du tracé")
	runner.check(absf(p.path[0].y - _h().height_at(p.path[0].x, p.path[0].z)) < 0.01, "tracé posé sur le relief")
	runner.check(p.drop > 100.0, "dénivelé mesuré (%.0f m)" % p.drop)
	runner.check(p.cost() > Piste.COST_BASE, "coût proportionnel à la longueur (%d)" % p.cost())


func test_piste_difficulty_follows_slope() -> void:
	runner.check(Piste.difficulty_for(15.0) == Piste.Difficulty.GREEN, "15 % = verte")
	runner.check(Piste.difficulty_for(35.0) == Piste.Difficulty.BLUE, "35 % = bleue")
	runner.check(Piste.difficulty_for(50.0) == Piste.Difficulty.RED, "50 % = rouge")
	runner.check(Piste.difficulty_for(80.0) == Piste.Difficulty.BLACK, "80 % = noire")
	# Sur le relief : le bas de combe est plus facile que le haut.
	var low: Piste = Piste.create(_h(), _up_line(250, 20, 4))
	var high: Piste = Piste.create(_h(), _up_line(1250, 980, 4))
	runner.check(low.difficulty < high.difficulty, "bas de combe (%s) plus facile que le haut (%s)"
			% [Piste.difficulty_name(low.difficulty), Piste.difficulty_name(high.difficulty)])


func test_piste_rejections() -> void:
	var up: Piste = Piste.create(_h(), _up_line(40, 500, 5))
	runner.check(not up.is_valid(), "une piste qui monte est refusée")
	var short: Piste = Piste.create(_h(), _up_line(210, 170, 2))
	runner.check(not short.is_valid(), "une piste trop courte est refusée")
	var one: Piste = Piste.create(_h(), PackedVector2Array([_up(400)]))
	runner.check(not one.is_valid() and one.errors.size() > 0, "un seul point : refusé avec un message")


func test_tbar_on_beginner_slope() -> void:
	var l: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(20), _up(330))
	runner.check(l.is_valid(), "téléski en bas de combe valide : %s" % str(l.errors))
	runner.check(l.rise > 30.0, "le téléski monte (%.0f m)" % l.rise)
	runner.check(l.cable.size() == l.pylons.size() + 2, "câble = 2 gares + pylônes")
	runner.check(l.point_on_cable(0.0).distance_to(l.cable[0]) < 0.01, "t = 0 : gare aval")
	runner.check(l.point_on_cable(1.0).distance_to(l.cable[l.cable.size() - 1]) < 0.01, "t = 1 : gare amont")
	runner.check(l.ride_seconds() > 30.0 and l.carrier_count() > 10, "durée %.0f s, %d perches" % [l.ride_seconds(), l.carrier_count()])


func test_chairlift_clears_terrain() -> void:
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(980))
	runner.check(l.is_valid(), "télésiège long valide : %s" % str(l.errors))
	runner.check(l.pylons.size() >= 4, "pylônes répartis (%d)" % l.pylons.size())
	var min_gap: float = INF
	var station_gap: float = INF
	for i: int in 200:
		var t: float = float(i) / 199.0
		var c: Vector3 = l.point_on_cable(t)
		var gap: float = c.y - _h().height_at(c.x, c.z)
		var dist: float = minf(t, 1.0 - t) * l.length
		if dist > Lift.STATION_ZONE:
			min_gap = minf(min_gap, gap)
		else:
			station_gap = minf(station_gap, gap)
	runner.check(min_gap > 4.0, "le câble reste au-dessus du sol entre les gares (marge min %.1f m)" % min_gap)
	runner.check(station_gap > 2.0, "le câble ne touche pas le sol près des gares (marge min %.1f m)" % station_gap)


func test_lift_rejections() -> void:
	var down: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(790), _up(60))
	runner.check(not down.is_valid(), "une remontée qui descend est refusée")
	var steep_tbar: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(1720), _up(2000))
	runner.check(not steep_tbar.is_valid(), "téléski refusé dans le mur du haut : %s" % str(steep_tbar.errors))
	var long_tbar: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(20), _up(1000))
	runner.check(not long_tbar.is_valid(), "téléski trop long refusé")


func test_ski_area_links_and_save() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var lift: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(690))
	var lid: int = area.add_lift(lift)
	runner.check(lid > 0, "remontée ajoutée")
	var pts: PackedVector2Array = _up_line(690, 20, 5)
	pts[0] = Vector2(lift.top.x + 10.0, lift.top.z)
	pts[pts.size() - 1] = Vector2(lift.bottom.x - 10.0, lift.bottom.z - 5.0)
	var piste: Piste = Piste.create(_h(), pts)
	var pid: int = area.add_piste(piste)
	runner.check(pid > 0 and pid != lid, "piste ajoutée avec un id distinct")
	runner.check(area.lifts_serving(piste).size() == 1, "la piste part de la gare amont")
	runner.check(area.pistes_returning_to(lift).size() == 1, "la piste ramène à la gare aval")
	runner.check(area.snap_point(Vector2(lift.top.x + 20.0, lift.top.z)) != null, "aimantation sur une gare")
	runner.check(area.add_piste(Piste.create(_h(), _up_line(40, 500, 3))) == 0, "piste invalide refusée")
	var saved: Dictionary = area.to_dict()
	var copy: SkiArea = SkiArea.new(_h())
	copy.load_dict(JSON.parse_string(JSON.stringify(saved)))
	runner.check(copy.pistes.size() == 1 and copy.lifts.size() == 1, "sauvegarde puis rechargement")
	runner.check(copy.get_piste(pid) != null and absf(copy.get_piste(pid).length - piste.length) < 0.5, "piste identique après rechargement")
	runner.check(copy.get_lift(lid).pylons.size() == lift.pylons.size(), "pylônes identiques après rechargement")
	runner.check(area.remove(pid) and area.get_piste(pid) == null, "suppression")


func test_footprint_rules() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var chair: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(790))
	runner.check(area.add_lift(chair) > 0, "télésiège de référence")
	var twin: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20) + Vector2(8.0, 0.0), _up(790) + Vector2(8.0, 0.0))
	area.check_lift(twin)
	runner.check(not twin.is_valid(), "remontée superposée refusée : %s" % str(twin.errors))
	var cross: Lift = Lift.create(_h(), Lift.Kind.TBAR, _up(60) + Vector2(-150.0, 0.0), _up(290) + Vector2(150.0, 0.0))
	area.check_lift(cross)
	runner.check(not cross.is_valid(), "remontées qui se croisent refusées")
	var over: Piste = Piste.create(_h(), PackedVector2Array([_up(980), _up(790), _up(500)]))
	area.check_piste(over)
	runner.check(not over.is_valid(), "piste sur une gare refusée : %s" % str(over.errors))
	var s: float = _h().world_size()
	var vil: Piste = Piste.create(_h(), PackedVector2Array([_up(210), Vector2(s * 0.5, s * 0.9)]))
	area.check_piste(vil)
	runner.check(not vil.is_valid(), "piste dans le village refusée")
	var snap: Variant = area.snap_point(Vector2(chair.top.x, chair.top.z))
	runner.check(snap != null and (snap as Vector2).distance_to(Vector2(chair.top.x, chair.top.z)) > SkiArea.STATION_CLEAR + Piste.WIDTH * 0.5,
			"l'aimantation place le départ à côté de la gare, pas dessus")
	var zig: PackedVector2Array = PackedVector2Array()
	for i: int in 12:
		zig.append(_up(500.0 - i * 35.0) + Vector2(38.0 if i % 2 == 0 else -38.0, 0.0))
	runner.check(not Piste.create(_h(), zig).is_valid(), "zig-zag qui se recoupe refusé")
	runner.check(Piste.create(_h(), PackedVector2Array([_up(400)])).errors.has("Trace au moins deux points."), "un seul point : message clair")


func test_load_never_reuses_ids() -> void:
	var area: SkiArea = SkiArea.new(_h())
	area.load_dict({"next_id": 1, "pistes": [], "lifts": [{"id": 7, "name": "X", "kind": 0,
		"from": [_up(20).x, _up(20).y], "to": [_up(330).x, _up(330).y]}]})
	var id: int = area.add_piste(Piste.create(_h(), PackedVector2Array([_up(290) + Vector2(60, 0), _up(40) + Vector2(60, 0)])))
	runner.check(id > 7, "nouvel id au-delà des ids chargés (%d)" % id)


## Points de départ définis : 3 par téléski, 4 par télésiège, autour de la gare amont, reliés à la
## remontée ; arrivées au pied ; plus d'aimantation ailleurs.
func test_start_points_per_lift() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var tbar: Lift = Lift.create(_h(), Lift.Kind.TBAR, (_up(20) + Vector2(-120.0, 0.0)), (_up(210) + Vector2(-120.0, 0.0)))
	var chair: Lift = Lift.create(_h(), Lift.Kind.CHAIR, (_up(20) + Vector2(120.0, 0.0)), (_up(690) + Vector2(120.0, 0.0)))
	runner.check(area.add_lift(tbar) > 0 and area.add_lift(chair) > 0, "remontées posées")
	runner.check(area.start_points(tbar).size() == 3, "3 départs par téléski")
	runner.check(area.start_points(chair).size() == 4, "4 départs par télésiège")
	var starts: int = 0
	for ap: Dictionary in area.access_points():
		if String(ap["kind"]) == "start":
			starts += 1
			var top: Lift = area.lift_of_start(ap["xz"] as Vector2)
			runner.check(top != null and (ap["xz"] as Vector2).distance_to(Vector2(top.top.x, top.top.z)) <= SkiArea.LINK_RADIUS,
					"départ relié à sa remontée")
	runner.check(starts == 7, "7 départs en tout (%d)" % starts)
	var mid: Vector2 = Vector2(chair.top.x, chair.top.z).lerp(Vector2(chair.bottom.x, chair.bottom.z), 0.5)
	runner.check(area.snap_point(mid + Vector2(60.0, 0.0)) == null, "aucune aimantation au milieu de la pente")
	runner.check(area.snap_point(Vector2(chair.bottom.x, chair.bottom.z), "start") == null, "pas de départ au pied")
	runner.check(area.snap_point(Vector2(chair.bottom.x, chair.bottom.z), "finish") != null, "arrivée aimantée au pied")


## Choix de la couleur : depuis le même télésiège, une verte (lacets) et une noire (ligne directe)
## sont réalisables par le tracé automatique.
func test_route_green_and_black_from_same_chair() -> void:
	# Nouvelle carte : la verte se trace depuis un télésiège du tablier débutant ; bleue, rouge et noire
	# depuis un télésiège qui monte jusqu'en haut de la bande rouge du secteur central.
	var area: SkiArea = SkiArea.new(_h())
	var low: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, -150.0), _up(400, -150.0))
	var top_d: float = Heightfield.difficulty_band(Piste.Difficulty.RED, Heightfield.Lane.CENTER).y - 130.0
	var chair: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20, 60.0), _up(top_d, 60.0))
	runner.check(area.add_lift(low) > 0 and area.add_lift(chair) > 0, "télésièges posés")
	var found: Dictionary = {}
	var t0: int = Time.get_ticks_msec()
	for d: int in 4:
		var by: Lift = low if d == Piste.Difficulty.GREEN else chair
		var sp: PackedVector2Array = area.start_points(by)
		var fin: PackedVector2Array = area.finish_points(by)
		for s: Vector2 in sp:
			for f: Vector2 in fin:
				if found.has(d):
					break
				var r: Dictionary = area.route_piste(s, f, d)
				if r.has("points"):
					var p: Piste = Piste.create(_h(), r["points"] as PackedVector2Array)
					area.check_piste(p)
					if p.is_valid() and p.difficulty == d and area.lifts_serving(p).size() == 1:
						found[d] = p
				elif d == 3:
					print("    noire : ", r["error"])
	print("    tracés auto : %d ms, couleurs %s" % [Time.get_ticks_msec() - t0, found.keys()])
	runner.check(found.has(Piste.Difficulty.GREEN), "verte réalisable (lacets)")
	runner.check(found.has(Piste.Difficulty.BLACK), "noire réalisable (ligne directe)")
	runner.check(found.has(Piste.Difficulty.BLUE) and found.has(Piste.Difficulty.RED), "bleue et rouge aussi")
	# Impossible : message qui dit où aller.
	var gentle: Dictionary = area.route_piste((_up(-100) + Vector2(200.0, 0.0)), (_up(-270) + Vector2(200.0, 0.0)), Piste.Difficulty.BLACK)
	runner.check(gentle.has("error") and String(gentle["error"]).length() > 20, "message clair si impossible : %s" % gentle.get("error", ""))
