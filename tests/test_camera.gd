extends RefCounted
## Tests de la logique pure de la caméra (aucun écran nécessaire).

var runner: Object


func test_pitch_curve_endpoints() -> void:
	var near: float = CameraRig.pitch_for_distance(60.0, 60.0, 1100.0)
	var far: float = CameraRig.pitch_for_distance(1100.0, 60.0, 1100.0)
	runner.check(absf(near - CameraRig.PITCH_NEAR) < 0.01, "proche = rasant (%.2f)" % near)
	runner.check(absf(far - CameraRig.PITCH_FAR) < 0.01, "loin = plongeant (%.2f)" % far)
	runner.check(near < far, "proche plus rasant que loin")


func test_pitch_curve_clamped_and_monotonic() -> void:
	runner.check(is_equal_approx(CameraRig.pitch_for_distance(10.0, 60.0, 1100.0), CameraRig.PITCH_NEAR), "sous le min : borné")
	runner.check(is_equal_approx(CameraRig.pitch_for_distance(5000.0, 60.0, 1100.0), CameraRig.PITCH_FAR), "au-delà du max : borné")
	var prev: float = -INF
	var ok: bool = true
	var d: float = 60.0
	while d <= 1100.0:
		var p: float = CameraRig.pitch_for_distance(d, 60.0, 1100.0)
		if p < prev - 0.0001:
			ok = false
		prev = p
		d += 10.0
	runner.check(ok, "inclinaison croissante avec la distance")
	var mid: float = CameraRig.pitch_for_distance(sqrt(60.0 * 1100.0), 60.0, 1100.0)
	runner.check(absf(mid - (CameraRig.PITCH_NEAR + CameraRig.PITCH_FAR) * 0.5) < 0.5, "milieu logarithmique = angle moyen (%.2f)" % mid)


func test_rubber_band_inside_is_identity() -> void:
	runner.check(CameraRig.rubber_band(5.0, 0.0, 10.0, 3.0) == 5.0, "identité dans les limites")
	runner.check(CameraRig.rubber_band(0.0, 0.0, 10.0, 3.0) == 0.0, "identité au bord")


func test_rubber_band_bounded_and_monotonic() -> void:
	var give: float = 3.0
	var ok: bool = true
	var prev: float = -INF
	var x: float = -200.0
	while x <= 210.0:
		var y: float = CameraRig.rubber_band(x, 0.0, 10.0, give)
		if y < prev - 0.00001 or y < -give - 0.0001 or y > 10.0 + give + 0.0001:
			ok = false
		prev = y
		x += 0.5
	runner.check(ok, "élastique monotone et jamais au-delà de give")
	var over: float = CameraRig.rubber_band(12.0, 0.0, 10.0, give)
	runner.check(over > 10.0 and over < 12.0, "dépassement compressé (%.3f)" % over)
	runner.check(CameraRig.rubber_band(50.0, 0.0, 10.0, 0.0) == 10.0, "give nul = clamp dur")


func test_clamp_xz_keeps_height() -> void:
	var p: Vector3 = CameraRig.clamp_xz(Vector3(-5.0, 777.0, 50.0), Vector3(0.0, 0.0, 0.0), Vector3(10.0, 10.0, 10.0))
	runner.check(p == Vector3(0.0, 777.0, 10.0), "x,z bornés, y libre : %s" % str(p))
	var q: Vector3 = CameraRig.rubber_band_xz(Vector3(5.0, -3.0, 5.0), Vector3.ZERO, Vector3(10.0, 10.0, 10.0), 2.0)
	runner.check(q == Vector3(5.0, -3.0, 5.0), "élastique xz : identité dedans")


func test_ray_plane() -> void:
	var hit: Variant = CameraRig.ray_plane_y(Vector3(0.0, 100.0, 0.0), Vector3(0.0, -1.0, 0.0), 20.0)
	runner.check(hit != null and (hit as Vector3).is_equal_approx(Vector3(0.0, 20.0, 0.0)), "rayon vertical touche le plan")
	runner.check(CameraRig.ray_plane_y(Vector3(0.0, 100.0, 0.0), Vector3(1.0, 0.0, 0.0), 20.0) == null, "rayon parallèle : rien")
	runner.check(CameraRig.ray_plane_y(Vector3(0.0, 100.0, 0.0), Vector3(0.0, 1.0, 0.0), 20.0) == null, "plan derrière : rien")


func test_smooth_factor_framerate_independent() -> void:
	# Deux pas de 1/60 s = un pas de 1/30 s.
	var a: float = CameraRig.smooth_factor(10.0, 1.0 / 60.0)
	var two: float = 1.0 - (1.0 - a) * (1.0 - a)
	runner.check(absf(two - CameraRig.smooth_factor(10.0, 1.0 / 30.0)) < 0.00001, "lissage indépendant du framerate")


# --- Comportement du nœud (simulé sans écran, en appelant _process à la main) ---------------------

func _make_rig() -> CameraRig:
	var rig: CameraRig = CameraRig.new()
	(runner as SceneTree).root.add_child(rig)
	if rig.camera == null:
		rig._ready()  # pendant _initialize du lanceur, la racine n'appelle pas encore _ready
	rig.set_process(false)
	rig.set_process_unhandled_input(false)
	rig.focus_on(Vector3(500.0, 0.0, 500.0), 400.0, 0.0)
	return rig


func _run(rig: CameraRig, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds:
		rig._process(1.0 / 60.0)
		t += 1.0 / 60.0


func test_drag_pans_opposite_to_finger() -> void:
	var rig: CameraRig = _make_rig()
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	rig._unhandled_input(touch)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.relative = Vector2(50.0, 0.0)
	drag.position = Vector2(50.0, 0.0)
	rig._unhandled_input(drag)
	_run(rig, 0.5)
	runner.check(rig.target.x < 499.0, "glisser à droite déplace la vue vers la gauche (x=%.1f)" % rig.target.x)
	rig.queue_free()


func test_soft_bounds_spring_back() -> void:
	var rig: CameraRig = _make_rig()
	rig.bounds_min = Vector3(0.0, -100.0, 0.0)
	rig.bounds_max = Vector3(600.0, 900.0, 600.0)
	rig.target = Vector3(900.0, 0.0, 300.0)
	_run(rig, 2.0)
	runner.check(rig.target.x <= 601.0, "retour élastique dans les limites (x=%.1f)" % rig.target.x)
	rig.queue_free()


func test_follows_terrain_and_stays_above() -> void:
	var rig: CameraRig = _make_rig()
	rig.set_height_sampler(func(x: float, _z: float) -> float: return 300.0 + x * 0.5)
	_run(rig, 2.0)
	var expected: float = 300.0 + rig.target.x * 0.5
	runner.check(absf(rig.target.y - expected) < 2.0, "cible posée sur le relief (y=%.1f, sol=%.1f)" % [rig.target.y, expected])
	var cam: Vector3 = rig.camera.position
	runner.check(cam.y > 300.0 + cam.x * 0.5, "caméra au-dessus du sol")
	rig.queue_free()


func test_zoom_changes_pitch() -> void:
	var rig: CameraRig = _make_rig()
	rig.focus_on(Vector3(500.0, 0.0, 500.0), rig.max_distance, 0.0)
	var far_pitch: float = rig.pitch_deg
	rig.focus_on(Vector3(500.0, 0.0, 500.0), rig.min_distance, 0.0)
	var near_pitch: float = rig.pitch_deg
	runner.check(far_pitch > 50.0 and near_pitch < 32.0, "zoom → inclinaison (loin %.1f°, proche %.1f°)" % [far_pitch, near_pitch])
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	rig._unhandled_input(wheel)
	_run(rig, 1.0)
	runner.check(rig.distance > rig.min_distance * 1.05, "molette arrière = dézoom (%.1f)" % rig.distance)
	rig.queue_free()


## Aller-retour : un rayon visant un point du relief doit retomber sur ce point (pente comprise).
func test_ray_to_ground_round_trip_on_slopes() -> void:
	var hf: Heightfield = Heightfield.new(161, 12.0, 7)
	var rig: CameraRig = CameraRig.new()
	rig.set_height_sampler(hf.height_at)
	var s: float = hf.world_size()
	var worst: float = 0.0
	for v: float in [0.25, 0.4, 0.55, 0.7, 0.8]:
		var g: Vector3 = Vector3(Heightfield.combe_axis_u(v) * s, 0.0, v * s)
		g.y = hf.height_at(g.x, g.z)
		var pitch: float = deg_to_rad(35.0)
		var o: Vector3 = g + Vector3(0.0, sin(pitch), cos(pitch)) * 1100.0
		var hit: Variant = rig.ray_to_ground(o, (g - o).normalized())
		if hit == null:
			worst = INF
		else:
			worst = maxf(worst, (hit as Vector3).distance_to(g))
	runner.check(worst < 2.0, "le point touché est le point visé (écart max %.2f m)" % worst)
	rig.free()
