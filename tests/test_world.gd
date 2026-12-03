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
