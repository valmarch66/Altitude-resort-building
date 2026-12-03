extends RefCounted
## Étape 2 : pistes, remontées et domaine skiable (simulation pure).

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(161, 12.0, 7)
	return _hf


## Point sur l'axe de la combe à la fraction v de la carte (v = 0 au fond).
func _axis(v: float) -> Vector2:
	var s: float = _h().world_size()
	return Vector2(Heightfield.combe_axis_u(v) * s, v * s)


func _axis_line(v0: float, v1: float, n: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		pts.append(_axis(lerpf(v0, v1, float(i) / float(n - 1))))
	return pts


func test_piste_resample_and_measures() -> void:
	var p: Piste = Piste.create(_h(), _axis_line(0.55, 0.79, 6))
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
	var low: Piste = Piste.create(_h(), _axis_line(0.68, 0.80, 4))
	var high: Piste = Piste.create(_h(), _axis_line(0.16, 0.30, 4))
	runner.check(low.difficulty < high.difficulty, "bas de combe (%s) plus facile que le haut (%s)"
			% [Piste.difficulty_name(low.difficulty), Piste.difficulty_name(high.difficulty)])


func test_piste_rejections() -> void:
	var up: Piste = Piste.create(_h(), _axis_line(0.79, 0.55, 5))
	runner.check(not up.is_valid(), "une piste qui monte est refusée")
	var short: Piste = Piste.create(_h(), _axis_line(0.70, 0.72, 2))
	runner.check(not short.is_valid(), "une piste trop courte est refusée")
	var one: Piste = Piste.create(_h(), PackedVector2Array([_axis(0.6)]))
	runner.check(not one.is_valid() and one.errors.size() > 0, "un seul point : refusé avec un message")


func test_tbar_on_beginner_slope() -> void:
	var l: Lift = Lift.create(_h(), Lift.Kind.TBAR, _axis(0.80), _axis(0.64))
	runner.check(l.is_valid(), "téléski en bas de combe valide : %s" % str(l.errors))
	runner.check(l.rise > 30.0, "le téléski monte (%.0f m)" % l.rise)
	runner.check(l.cable.size() == l.pylons.size() + 2, "câble = 2 gares + pylônes")
	runner.check(l.point_on_cable(0.0).distance_to(l.cable[0]) < 0.01, "t = 0 : gare aval")
	runner.check(l.point_on_cable(1.0).distance_to(l.cable[l.cable.size() - 1]) < 0.01, "t = 1 : gare amont")
	runner.check(l.ride_seconds() > 30.0 and l.carrier_count() > 10, "durée %.0f s, %d perches" % [l.ride_seconds(), l.carrier_count()])


func test_chairlift_clears_terrain() -> void:
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _axis(0.80), _axis(0.30))
	runner.check(l.is_valid(), "télésiège long valide : %s" % str(l.errors))
	runner.check(l.pylons.size() >= 4, "pylônes répartis (%d)" % l.pylons.size())
	var min_gap: float = INF
	for i: int in 200:
		var c: Vector3 = l.point_on_cable(float(i) / 199.0)
		min_gap = minf(min_gap, c.y - _h().height_at(c.x, c.z))
	runner.check(min_gap > 4.0, "le câble reste au-dessus du sol (marge min %.1f m)" % min_gap)


func test_lift_rejections() -> void:
	var down: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _axis(0.40), _axis(0.78))
	runner.check(not down.is_valid(), "une remontée qui descend est refusée")
	var steep_tbar: Lift = Lift.create(_h(), Lift.Kind.TBAR, _axis(0.34), _axis(0.18))
	runner.check(not steep_tbar.is_valid(), "téléski refusé dans le mur du haut : %s" % str(steep_tbar.errors))
	var long_tbar: Lift = Lift.create(_h(), Lift.Kind.TBAR, _axis(0.80), _axis(0.20))
	runner.check(not long_tbar.is_valid(), "téléski trop long refusé")


func test_ski_area_links_and_save() -> void:
	var area: SkiArea = SkiArea.new(_h())
	var lift: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _axis(0.80), _axis(0.45))
	var lid: int = area.add_lift(lift)
	runner.check(lid > 0, "remontée ajoutée")
	var pts: PackedVector2Array = _axis_line(0.45, 0.80, 5)
	pts[0] = Vector2(lift.top.x + 10.0, lift.top.z)
	pts[pts.size() - 1] = Vector2(lift.bottom.x - 10.0, lift.bottom.z - 5.0)
	var piste: Piste = Piste.create(_h(), pts)
	var pid: int = area.add_piste(piste)
	runner.check(pid > 0 and pid != lid, "piste ajoutée avec un id distinct")
	runner.check(area.lifts_serving(piste).size() == 1, "la piste part de la gare amont")
	runner.check(area.pistes_returning_to(lift).size() == 1, "la piste ramène à la gare aval")
	runner.check(area.snap_point(Vector2(lift.top.x + 20.0, lift.top.z)) != null, "aimantation sur une gare")
	runner.check(area.add_piste(Piste.create(_h(), _axis_line(0.79, 0.55, 3))) == 0, "piste invalide refusée")
	var saved: Dictionary = area.to_dict()
	var copy: SkiArea = SkiArea.new(_h())
	copy.load_dict(JSON.parse_string(JSON.stringify(saved)))
	runner.check(copy.pistes.size() == 1 and copy.lifts.size() == 1, "sauvegarde puis rechargement")
	runner.check(copy.get_piste(pid) != null and absf(copy.get_piste(pid).length - piste.length) < 0.5, "piste identique après rechargement")
	runner.check(copy.get_lift(lid).pylons.size() == lift.pylons.size(), "pylônes identiques après rechargement")
	runner.check(area.remove(pid) and area.get_piste(pid) == null, "suppression")
