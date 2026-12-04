extends RefCounted

var runner: Object


func test_rng_is_deterministic() -> void:
	var a: SimRng = SimRng.new(42)
	var b: SimRng = SimRng.new(42)
	var same: bool = true
	for i: int in 1000:
		if a.next_u32() != b.next_u32():
			same = false
	runner.check(same, "même graine, même suite")
	runner.check(SimRng.new(1).next_u32() != SimRng.new(2).next_u32(), "graines différentes, suites différentes")


func test_rng_known_values() -> void:
	# Valeurs de référence figées : toute modification de l'algorithme casse les sauvegardes.
	var r: SimRng = SimRng.new(12345)
	var got: Array[int] = [r.next_u32(), r.next_u32(), r.next_u32()]
	runner.check(got == [3336926330, 1697253807, 2816511904], "suite de référence xorshift32 : %s" % str(got))


func test_rng_float_range() -> void:
	var r: SimRng = SimRng.new(7)
	var ok: bool = true
	for i: int in 10000:
		var f: float = r.next_float()
		if f < 0.0 or f >= 1.0:
			ok = false
	runner.check(ok, "next_float dans [0,1)")


func test_heightfield_reproducible() -> void:
	var a: Heightfield = Heightfield.new(65, 16.0, 7)
	var b: Heightfield = Heightfield.new(65, 16.0, 7)
	runner.check(a.heights == b.heights, "même graine, même relief")
	var c: Heightfield = Heightfield.new(65, 16.0, 8)
	runner.check(a.heights != c.heights, "autre graine, autre relief")


func test_heightfield_has_real_relief() -> void:
	var h: Heightfield = Heightfield.new(129, 8.0, 7)
	var lo: float = INF
	var hi: float = -INF
	for v: float in h.heights:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	# Petite carte (1 024 m) : même composition, mise à l'échelle (altitudes comprises).
	runner.check(hi - lo > h.world_size() * 0.4, "dénivelé > 40 %% de la taille (obtenu %.0f m)" % (hi - lo))
	# Le village (devant) est plus bas que le sommet (fond).
	var s: float = h.world_size()
	runner.check(h.height_at(s * 0.5, s * 0.95) < h.height_at(s * 0.5, s * 0.1) - 300.0, "vallée devant, sommet derrière")
	# Fond de vallée constructible : pente faible.
	runner.check(h.slope_deg(s * 0.5, s * 0.96) < 12.0, "fond de vallée en pente douce")


# --- Relief de la carte par défaut (241 × 12 m = 2 880 m) ---

func _hf() -> Heightfield:
	return Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)


func test_default_map_size() -> void:
	var h: Heightfield = Heightfield.new()
	runner.check(is_equal_approx(h.world_size(), 2880.0), "carte de 2 880 m (%.0f)" % h.world_size())


func test_village_is_buildable() -> void:
	var h: Heightfield = _hf()
	var r: Rect2 = h.village_rect()
	runner.check(r.size.x >= 400.0 and r.size.y >= 200.0, "village au moins 400 × 200 m (%s)" % str(r.size))
	var s: float = h.world_size()
	runner.check(Rect2(0.0, 0.0, s, s).encloses(r), "village dans la carte")
	var worst: float = 0.0
	var lo: float = INF
	var hi: float = -INF
	var x: float = r.position.x
	while x <= r.end.x:
		var z: float = r.position.y
		while z <= r.end.y:
			worst = maxf(worst, h.slope_deg(x, z))
			lo = minf(lo, h.height_at(x, z))
			hi = maxf(hi, h.height_at(x, z))
			z += 5.0
		x += 5.0
	runner.check(worst < 6.0, "pente du village < 6° (max %.2f°)" % worst)
	runner.check(hi - lo < 8.0, "village quasi plat (écart %.1f m)" % (hi - lo))
	# Toute la zone constructible (agrandie par Village) reste en fond de vallée.
	var b: Rect2 = Village.new(h).buildable_rect()
	runner.check(b.position.y > h.foot_z(), "zone constructible sous le pied du versant")


func test_versant_vertical_and_progression() -> void:
	var h: Heightfield = _hf()
	var top: Vector2 = h.fall_line(Heightfield.DOMAIN_TOP_D)
	var foot: Vector2 = h.fall_line(0.0)
	var drop: float = h.height_at(top.x, top.y) - h.height_at(foot.x, foot.y)
	runner.check(drop >= 650.0 and drop <= 1000.0, "dénivelé du domaine 650–1 000 m (obtenu %.0f m)" % drop)
	# Pente moyenne dans la ligne de pente (%), par bande de difficulté du secteur central.
	var expect: Array[Vector2] = [Vector2(10, 20), Vector2(25, 40), Vector2(40, 60), Vector2(60, 100)]
	for dif: int in 4:
		var band: Vector2 = Heightfield.difficulty_band(dif, Heightfield.Lane.CENTER)
		var g: float = _grade(h, band.x + 30.0, band.y - 30.0, Heightfield.Lane.CENTER)
		runner.check(g > expect[dif].x and g < expect[dif].y, "secteur central, bande %s : %.0f %%" % [Piste.difficulty_name(dif), g])
	# Le tablier débutant est large : vert dans les trois secteurs.
	for lane: int in 3:
		var m: float = _mean_slope(h, 60.0, 400.0, lane)
		runner.check(m < 11.5, "tablier doux dans le secteur %d (%.1f°)" % [lane, m])


## Une piste de chaque couleur se trace « sans chercher » : suggest_run donne la bonne couleur.
func test_suggest_run_gives_each_color() -> void:
	var h: Heightfield = _hf()
	for dif: int in 4:
		var p: Piste = Piste.create(h, h.suggest_run(dif))
		runner.check(p.is_valid() and p.difficulty == dif, "piste %s suggérée : %s (%.0f %%) %s" % [
			Piste.difficulty_name(dif), Piste.difficulty_name(p.difficulty), p.max_slope_pct, str(p.errors)])
		var z: Vector2 = h.suggest_zone(dif)
		runner.check(h.ski_domain_rect().has_point(z), "zone %s dans le domaine" % Piste.difficulty_name(dif))
	# Plus la couleur est difficile, plus la zone est haute (au moins aussi haute).
	var g: Vector2 = h.suggest_zone(Piste.Difficulty.GREEN)
	var k: Vector2 = h.suggest_zone(Piste.Difficulty.BLACK)
	runner.check(h.height_at(k.x, k.y) > h.height_at(g.x, g.y) + 200.0, "noire bien au-dessus de la verte")
	# Verte du tutoriel : téléski de 300 m depuis le haut du village, piste depuis son sommet.
	var b: Rect2 = Village.new(h).buildable_rect()
	var bottom: Vector2 = Vector2(b.get_center().x, b.position.y - 25.0)
	var lift: Lift = Lift.create(h, Lift.Kind.TBAR, bottom, bottom + Vector2(0.0, -300.0))
	runner.check(lift.is_valid(), "téléski du tutoriel valide : %s" % str(lift.errors))
	var green: Piste = Piste.create(h, PackedVector2Array([Vector2(lift.top.x + 30.0, lift.top.z),
		bottom + Vector2(70.0, -150.0), bottom + Vector2(25.0, -12.0)]))
	runner.check(green.is_valid() and green.difficulty == Piste.Difficulty.GREEN,
		"verte depuis le sommet du téléski : %s (%.0f %%)" % [Piste.difficulty_name(green.difficulty), green.max_slope_pct])


func test_summit_and_layout() -> void:
	var h: Heightfield = _hf()
	var s: float = h.world_size()
	var top: Vector3 = h.summit_position()
	runner.check(top.y > 1200.0, "sommet marquant > 1 200 m (%.0f m)" % top.y)
	runner.check(top.z < s * 0.15, "sommet au fond de la carte (z = %.0f)" % top.z)
	runner.check(absf(top.x - s * 0.5) < s * 0.2, "sommet principal au-dessus du domaine (x = %.0f)" % top.x)
	runner.check(top == _hf().summit_position(), "sommet reproductible")
	runner.check(not h.village_rect().intersects(h.ski_area_rect()), "village et secteur central disjoints")
	runner.check(not h.village_rect().intersects(h.ski_domain_rect()), "village et domaine skiable disjoints")
	runner.check(h.ski_area_rect().position.y > top.z, "domaine skiable devant le sommet")
	runner.check(h.playable_rect().encloses(h.ski_domain_rect()), "domaine rendu en pleine résolution")
	# Épaulements entre secteurs : plus hauts que l'axe du secteur central à mi-hauteur.
	var c: Vector2 = h.fall_line(1300.0)
	var spur: float = 0.0
	for i: int in 40:
		spur = maxf(spur, h.height_at(c.x + 150.0 + i * 8.0, c.y))
	runner.check(spur > h.height_at(c.x, c.y) + 40.0, "épaulement au-dessus du secteur central (%.0f vs %.0f m)" % [
		spur, h.height_at(c.x, c.y)])


func _grade(h: Heightfield, d0: float, d1: float, lane: int) -> float:
	var a: Vector2 = h.fall_line(d0, lane)
	var b: Vector2 = h.fall_line(d1, lane)
	return (h.height_at(b.x, b.y) - h.height_at(a.x, a.y)) / a.distance_to(b) * 100.0


func _mean_slope(h: Heightfield, d0: float, d1: float, lane: int) -> float:
	var total: float = 0.0
	for i: int in 10:
		var p: Vector2 = h.fall_line(lerpf(d0, d1, (i + 0.5) / 10.0), lane)
		total += h.slope_deg(p.x, p.y)
	return total / 10.0
