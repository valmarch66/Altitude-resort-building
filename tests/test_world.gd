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
	runner.check(hi - lo > 500.0, "dénivelé > 500 m (obtenu %.0f m)" % (hi - lo))
	# Le village (devant) est plus bas que le sommet (fond).
	var s: float = h.world_size()
	runner.check(h.height_at(s * 0.5, s * 0.95) < h.height_at(s * 0.5, s * 0.1) - 300.0, "vallée devant, sommet derrière")
	# Fond de vallée constructible : pente faible.
	runner.check(h.slope_deg(s * 0.5, s * 0.96) < 12.0, "fond de vallée en pente douce")


# --- Étape 1 : relief du vertical slice (taille par défaut 161 × 12 m) ---

func test_village_is_buildable() -> void:
	var h: Heightfield = Heightfield.new(161, 12.0, 7)
	var r: Rect2 = h.village_rect()
	runner.check(r.size.x >= 250.0 and r.size.y >= 150.0, "village au moins 250 × 150 m (%s)" % str(r.size))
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


func test_combe_vertical_and_progression() -> void:
	var h: Heightfield = Heightfield.new(161, 12.0, 7)
	var r: Rect2 = h.ski_area_rect()
	var s: float = h.world_size()
	var top_v: float = r.position.y / s
	var foot_v: float = r.end.y / s
	var top_h: float = h.height_at(Heightfield.combe_axis_u(top_v) * s, r.position.y)
	var foot_h: float = h.height_at(Heightfield.combe_axis_u(foot_v) * s, r.end.y)
	var drop: float = top_h - foot_h
	runner.check(drop >= 500.0 and drop <= 800.0, "dénivelé de la combe 500–800 m (obtenu %.0f m)" % drop)
	# Pentes moyennes le long de l'axe : bas doux (débutants), haut raide (experts).
	var low: float = _mean_axis_slope(h, lerpf(foot_v, top_v, 0.05), lerpf(foot_v, top_v, 0.25))
	var high: float = _mean_axis_slope(h, lerpf(foot_v, top_v, 0.75), lerpf(foot_v, top_v, 0.95))
	runner.check(low < 14.0, "bas de combe doux (%.1f°)" % low)
	runner.check(high > 28.0 and high < 42.0, "haut de combe raide mais skiable (%.1f°)" % high)


func test_summit_and_layout() -> void:
	var h: Heightfield = Heightfield.new(161, 12.0, 7)
	var s: float = h.world_size()
	var top: Vector3 = h.summit_position()
	runner.check(top.y > 950.0, "sommet marquant > 950 m (%.0f m)" % top.y)
	runner.check(top.z < s * 0.2, "sommet au fond de la carte (z = %.0f)" % top.z)
	runner.check(top == Heightfield.new(161, 12.0, 7).summit_position(), "sommet reproductible")
	runner.check(not h.village_rect().intersects(h.ski_area_rect()), "village et domaine skiable disjoints")
	runner.check(h.ski_area_rect().position.y > top.z, "domaine skiable devant le sommet")
	# Crêtes plus hautes que le fond de combe à mi-hauteur.
	var v: float = 0.3
	var axis_h: float = h.height_at(Heightfield.combe_axis_u(v) * s, v * s)
	var side_max: float = 0.0
	for i: int in 40:
		var u: float = 0.5 + 0.1 + i * 0.005
		side_max = maxf(side_max, h.height_at(u * s, v * s))
	runner.check(side_max > axis_h + 60.0, "crête au-dessus de la combe (%.0f vs %.0f m)" % [side_max, axis_h])


func _mean_axis_slope(h: Heightfield, v0: float, v1: float) -> float:
	var s: float = h.world_size()
	var total: float = 0.0
	for i: int in 10:
		var v: float = lerpf(v0, v1, (i + 0.5) / 10.0)
		total += h.slope_deg(Heightfield.combe_axis_u(v) * s, v * s)
	return total / 10.0
