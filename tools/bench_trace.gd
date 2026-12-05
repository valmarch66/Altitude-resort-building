extends SceneTree
## Banc du tracé automatique (lot H) : une gare porte déjà N pistes, puis 32 touchers tout autour de son
## aire de départ dans les 4 couleurs. Mesure le temps de calcul complet de chaque toucher (SkiArea.auto_piste).
## Usage : godot --headless --path . --script res://tools/bench_trace.gd -- [N pistes, défaut 10]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var want: int = int(args[0]) if args.size() > 0 else 10
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var area: SkiArea = SkiArea.new(hf)
	var top_d: float = Heightfield.difficulty_band(Piste.Difficulty.RED, Heightfield.Lane.CENTER).y - 130.0
	var l: Lift = Lift.create(hf, Lift.Kind.CHAIR, hf.fall_line(20.0), hf.fall_line(top_d))
	area.add_lift(l)
	var t: Vector2 = Vector2(l.top.x, l.top.z)
	var built: int = 0
	for k: int in 16:
		for c: int in [1, 2, 0, 3]:
			if built >= want:
				break
			var st: Dictionary = area.start_at(t + Vector2.from_angle(TAU * float(k) / 16.0) * 40.0)
			if st.is_empty():
				continue
			var r: Dictionary = area.auto_piste(st, c)
			if not r.has("points"):
				continue
			var p: Piste = Piste.create(hf, r["points"] as PackedVector2Array)
			area.check_new_piste(p)
			if p.is_valid() and area.add_piste(p) > 0:
				built += 1
	var times: Array[float] = []
	var fails: int = 0
	var evals: int = 0
	var worst_evals: int = 0
	var worst_frame: float = 0.0
	var worst_frames: int = 0
	for k: int in 8:
		for c: int in 4:
			var st: Dictionary = area.start_at(t + Vector2.from_angle(TAU * float(k) / 8.0 + 0.2) * 36.0)
			if st.is_empty():
				continue
			var t0: int = Time.get_ticks_usec()
			var job: PisteRouteJob = area.auto_piste_job(st, c)
			var frames: int = 0
			while not job.done:
				var f0: int = Time.get_ticks_usec()
				while not job.done and Time.get_ticks_usec() - f0 < 30000:
					job.step(1)
				worst_frame = maxf(worst_frame, float(Time.get_ticks_usec() - f0) / 1000.0)
				frames += 1
			worst_frames = maxi(worst_frames, frames)
			var r: Dictionary = job.result()
			times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			evals += job.evals
			worst_evals = maxi(worst_evals, job.evals)
			if not r.has("points"):
				fails += 1
	times.sort()
	var sum: float = 0.0
	for x: float in times:
		sum += x
	print("BENCH_TRACE pistes=%d touchers=%d echecs=%d moyenne=%.0f ms mediane=%.0f ms max=%.0f ms evaluations=%d (max %d par toucher, %.1f ms chacune)" % [
		built, times.size(), fails, sum / maxf(1.0, float(times.size())), times[times.size() / 2], times[-1], evals, worst_evals, sum / maxf(1.0, float(evals))])
	print("BENCH_TRACE etale (30 ms/image) : pire image %.0f ms, au plus %d images par toucher" % [worst_frame, worst_frames])
	quit()
