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
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var rig: CameraRig = CameraRig.new()
	rig.set_height_sampler(hf.height_at)
	var worst: float = 0.0
	for d: float in [1900.0, 1450.0, 1000.0, 600.0, 100.0]:
		var p: Vector2 = hf.fall_line(d)
		var g: Vector3 = Vector3(p.x, 0.0, p.y)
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


# --- Dégagement du relief (portrait, retours de Valentin : facettes géantes au premier plan) -------

## Hauteur max du relief le long du segment a → b (échantillonné finement).
func _max_ground_excess(hf: Heightfield, a: Vector3, b: Vector3) -> float:
	var worst: float = -INF
	for i: int in range(1, 64):
		var p: Vector3 = a.lerp(b, float(i) / 64.0)
		worst = maxf(worst, hf.height_at(p.x, p.z) - p.y)
	return worst


func test_camera_never_grazes_terrain() -> void:
	var hf: Heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	var rig: CameraRig = _make_rig()
	rig.set_height_sampler(hf.height_at)
	rig.max_distance = 2300.0  # comme Main
	rig.pitch_far_deg = 44.0
	rig.pitch_near_deg = 32.0
	var s: float = hf.world_size()
	var tested: int = 0
	var below: int = 0
	var crossed: int = 0
	var unclear: int = 0
	var worst_msg: String = ""
	for u: float in [0.22, 0.36, 0.5, 0.64, 0.78]:
		for v: float in [0.15, 0.3, 0.45, 0.6, 0.75, 0.9]:
			for d: float in [60.0, 160.0, 420.0, 900.0, 1900.0]:
				for yaw: float in [0.0, 90.0, 180.0, 270.0]:
					rig.yaw_deg = yaw
					rig.focus_on(Vector3(u * s, 0.0, v * s), d, 0.0)
					var cam: Vector3 = rig.camera.position
					var tgt: Vector3 = rig.target
					tested += 1
					# Sous la caméra : au moins la marge de base au-dessus du sol.
					if cam.y < hf.height_at(cam.x, cam.z) + CameraRig.GROUND_CLEARANCE - 0.01:
						below += 1
						worst_msg = "sous le sol en %s" % str(cam)
					# Segment caméra → cible (hors voisinage immédiat de la cible) : jamais traversé.
					var mid_from: Vector3 = tgt.lerp(cam, 0.1)
					if _max_ground_excess(hf, mid_from, cam) > 0.0:
						crossed += 1
						worst_msg = "relief traversé (u=%.2f v=%.2f d=%d yaw=%d)" % [u, v, int(d), int(yaw)]
					if not rig.view_is_clear(cam):
						unclear += 1
	runner.check(below == 0, "caméra au-dessus du sol partout (%d/%d) %s" % [below, tested, worst_msg])
	runner.check(crossed == 0, "aucun relief entre caméra et cible (%d/%d) %s" % [crossed, tested, worst_msg])
	# Marge confortable (sol sous la caméra, segment et bas de l'écran) : partout sauf cas extrêmes.
	runner.check(unclear * 50 <= tested, "vue dégagée avec marge dans ≥ 98 %% des cas (%d/%d non dégagées)" % [unclear, tested])
	rig.queue_free()


func test_bottom_of_screen_does_not_hit_close_ground() -> void:
	# Cible au pied d'un mur raide, caméra en contrebas : l'angle doit se relever.
	var rig: CameraRig = _make_rig()
	rig.set_height_sampler(func(_x: float, z: float) -> float: return maxf(0.0, (z - 520.0) * 1.2))
	rig.yaw_deg = 0.0
	rig.focus_on(Vector3(500.0, 0.0, 500.0), 400.0, 0.0)
	runner.check(rig.view_pitch_deg > rig.pitch_deg + 1.0, "inclinaison relevée par le relief (%.1f° > %.1f°)" % [rig.view_pitch_deg, rig.pitch_deg])
	runner.check(rig.view_is_clear(rig.camera.position) or rig.view_pitch_deg >= CameraRig.PITCH_SAFE_MAX - 0.01, "vue dégagée après relèvement")
	rig.queue_free()


func test_inertia_is_short_and_capped() -> void:
	var rig: CameraRig = _make_rig()
	rig._track_velocity(Vector2(400.0, 0.0), Vector2(20000.0, 0.0))
	runner.check(rig._velocity.length() <= CameraRig.FLING_MAX + 0.01, "vitesse de lancer bornée (%.0f px/s)" % rig._velocity.length())
	var x0: float = rig.target.x
	_run(rig, 1.2)
	runner.check(rig._velocity.length() < 2.5, "l'inertie s'arrête en ~1 s")
	var travelled: float = absf(rig.target.x - x0)
	runner.check(travelled < 200.0, "glissade d'inertie courte (%.0f m à 400 m de distance)" % travelled)
	rig.queue_free()


func test_portrait_lens_keeps_width() -> void:
	var rig: CameraRig = CameraRig.new()
	rig._ready()
	rig.aspect_override = 390.0 / 844.0
	rig._update_lens()
	runner.check(rig.camera.keep_aspect == Camera3D.KEEP_WIDTH, "portrait : angle horizontal constant")
	runner.check(rig.vertical_fov() > rig.camera.fov and rig.vertical_fov() < 100.0, "angle vertical déduit (%.1f°)" % rig.vertical_fov())
	rig.aspect_override = 1600.0 / 900.0
	rig._update_lens()
	runner.check(rig.camera.keep_aspect == Camera3D.KEEP_HEIGHT and is_equal_approx(rig.vertical_fov(), CameraRig.FOV_LANDSCAPE), "paysage : angle vertical constant")
	rig.free()


# --- HUD et barre de construction : aucun chevauchement sur iPhone ---------------------------------

## Le lanceur de tests tourne avant que l'arbre de scène soit actif (thèmes et conteneurs inactifs) :
## la mise en page est mesurée dans un second processus Godot (tools/capture.gd --layout-check).
func _measure_layout(w: int, h: int) -> Dictionary:
	var out: Array = []
	var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tools/capture.gd", "--", "--layout-check=%dx%d" % [w, h]]
	OS.execute(OS.get_executable_path(), args, out, true)
	for chunk: Variant in out:
		for line: String in String(chunk).split("\n"):
			if line.begins_with("LAYOUT_JSON "):
				var parsed: Variant = JSON.parse_string(line.substr(12))
				if parsed is Dictionary:
					return parsed
	return {}


func _rect(a: Variant) -> Rect2:
	var v: Array = a
	return Rect2(float(v[0]), float(v[1]), float(v[2]), float(v[3]))


func _overlaps(rects: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var keys: Array = rects.keys()
	for i: int in keys.size():
		for j: int in range(i + 1, keys.size()):
			var a: Rect2 = rects[keys[i]]
			var b: Rect2 = rects[keys[j]]
			if a.grow(-0.5).intersects(b.grow(-0.5)):
				out.append("%s/%s" % [keys[i], keys[j]])
	return out


func _check_hud_at(w: int, h: int) -> void:
	var data: Dictionary = _measure_layout(w, h)
	runner.check(not data.is_empty(), "%dx%d : mesure de la mise en page obtenue" % [w, h])
	if data.is_empty():
		return
	var ins: Array = data["insets"]
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(w, h))
	var rects: Dictionary = {}
	for k: String in (data["rects"] as Dictionary):
		rects[k] = _rect(data["rects"][k])
	for need: String in ["money", "time", "stars", "speed", "visitors", "objectives", "hint", "tools", "build_bar", "build_message"]:
		runner.check(rects.has(need), "%dx%d : %s visible" % [w, h, need])
	var ov: Array[String] = _overlaps(rects)
	runner.check(ov.is_empty(), "%dx%d : aucun chevauchement (HUD + barre de construction) %s" % [w, h, str(ov)])
	for k2: String in rects:
		var r: Rect2 = rects[k2]
		runner.check(screen.encloses(r), "%dx%d : %s dans l'écran %s" % [w, h, k2, str(r)])
		runner.check(r.position.y >= float(ins[1]) - 0.01 and r.end.y <= h - float(ins[3]) + 0.01,
				"%dx%d : %s hors encoche et barre d'accueil" % [w, h, k2])
		if not k2.begins_with("build_"):
			runner.check(r.size.y >= Hud.TOUCH_MIN - 0.01, "%dx%d : %s ≥ 44 pt de haut (%.1f)" % [w, h, k2, r.size.y])
	for m: Variant in (data["tools"] as Array):
		var t: Array = m
		runner.check(float(t[0]) >= 44.0 and float(t[1]) >= 44.0 and float(t[2]) <= float(t[0]),
				"%dx%d : bouton d'outil ≥ 44 pt, légende entière (%s)" % [w, h, str(t)])
	for sp: Variant in (data["speeds"] as Array):
		var b: Array = sp
		runner.check(float(b[0]) >= 44.0 and float(b[1]) >= 44.0, "%dx%d : bouton de vitesse ≥ 44 pt (%s)" % [w, h, str(b)])
	var tools: Rect2 = rects.get("tools", Rect2())
	runner.check(float(data["bottom_reserved"]) >= h - tools.position.y - 0.01, "%dx%d : zone réservée en bas" % [w, h])
	var top_bottom: float = 0.0
	for k3: String in ["money", "time", "stars", "speed", "visitors", "objectives", "hint"]:
		top_bottom = maxf(top_bottom, (rects.get(k3, Rect2()) as Rect2).end.y)
	var top_res: float = float(data["top_reserved"])
	runner.check(top_res >= top_bottom - 0.01 and top_res < tools.position.y, "%dx%d : zone réservée en haut (%.0f)" % [w, h, top_res])
	var bar: Rect2 = rects.get("build_bar", Rect2())
	runner.check(bar.end.y <= h - float(data["bottom_reserved"]) + 0.01, "%dx%d : barre de construction au-dessus des outils" % [w, h])
	runner.check(bool(data["texts_fit"]), "%dx%d : consigne et message lisibles en entier" % [w, h])
func test_hud_portrait_iphone_390x844() -> void:
	_check_hud_at(390, 844)


func test_hud_portrait_iphone_430x932() -> void:
	_check_hud_at(430, 932)


func test_hud_portrait_iphone_se_375x667() -> void:
	_check_hud_at(375, 667)


func test_hud_landscape_desktop_1280x720() -> void:
	_check_hud_at(1280, 720)


# --- Filtre d'entrée : échos souris du tactile (export web) ----------------------------------------

func test_touch_echo_filter_pure() -> void:
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.device = 32   # souris du navigateur (export web) : réelle sur PC, écho du doigt sur téléphone
	runner.check(not CameraRig.is_touch_echo(mm, 0, 100000), "souris réelle (aucun doigt) : gardée")
	runner.check(CameraRig.is_touch_echo(mm, 1, 100000), "souris pendant qu'un doigt est posé : ignorée")
	runner.check(CameraRig.is_touch_echo(mm, 0, 100), "souris juste après un doigt levé : ignorée")
	mm.device = InputEvent.DEVICE_ID_EMULATION
	runner.check(CameraRig.is_touch_echo(mm, 0, 100000), "souris émulée par Godot : ignorée")
	mm.device = 0
	runner.check(not CameraRig.is_touch_echo(mm, 0, 100000), "souris PC (device 0) : gardée")
	runner.check(not CameraRig.is_touch_echo(InputEventScreenDrag.new(), 1, 0), "le tactile n'est jamais filtré")


## Sur l'export web, un glisser arrive en ScreenDrag ET en MouseMotion (device 32) : un seul déplacement.
func test_web_drag_moves_once() -> void:
	var rig: CameraRig = _make_rig()
	var start: Vector3 = rig._raw_target
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(300, 600)
	rig._input(touch)
	rig._unhandled_input(touch)
	for i: int in 10:
		var d: InputEventScreenDrag = InputEventScreenDrag.new()
		d.position = Vector2(300, 600 - 10 * (i + 1))
		d.relative = Vector2(0, -10)
		rig._input(d)
		rig._unhandled_input(d)
		var m: InputEventMouseMotion = InputEventMouseMotion.new()
		m.device = 32
		m.position = d.position
		m.relative = d.relative
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		rig._input(m)
		rig._unhandled_input(m)
	var touch_only: float = rig._raw_target.distance_to(start)
	# Même glisser, tactile seul, sur une caméra neuve : même déplacement.
	var rig2: CameraRig = _make_rig()
	var start2: Vector3 = rig2._raw_target
	rig2._input(touch)
	rig2._unhandled_input(touch)
	for i: int in 10:
		var d2: InputEventScreenDrag = InputEventScreenDrag.new()
		d2.position = Vector2(300, 600 - 10 * (i + 1))
		d2.relative = Vector2(0, -10)
		rig2._input(d2)
		rig2._unhandled_input(d2)
	var ref: float = rig2._raw_target.distance_to(start2)
	runner.check(ref > 1.0 and absf(touch_only - ref) < 0.01, "glisser web : 1:1 (%.2f m contre %.2f m)" % [touch_only, ref])
	# Souris réelle (aucun doigt depuis longtemps) : elle déplace toujours la caméra.
	rig2._last_finger_up_ms = -100000
	rig2._fingers.clear()
	var before: Vector3 = rig2._raw_target
	var b: InputEventMouseButton = InputEventMouseButton.new()
	b.device = 32
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = true
	rig2._unhandled_input(b)
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.device = 32
	mm.relative = Vector2(0, -40)
	mm.position = Vector2(300, 400)
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	rig2._unhandled_input(mm)
	runner.check(rig2._raw_target.distance_to(before) > 1.0, "souris réelle du navigateur : la carte bouge")
	rig.queue_free()
	rig2.queue_free()


# --- Gestes simulés (vue portrait 390×844, relief vallonné) ---------------------------------------

const DT: float = 1.0 / 60.0


func _hills(x: float, z: float) -> float:
	return 300.0 + 45.0 * sin(x / 90.0) * cos(z / 130.0) + x * 0.15


func _gesture_rig() -> CameraRig:
	var rig: CameraRig = _make_rig()
	rig.viewport_override = Vector2(390.0, 844.0)
	rig._update_lens()
	rig.set_height_sampler(_hills)
	rig.bounds_min = Vector3(-2000.0, -100.0, -2000.0)
	rig.bounds_max = Vector3(3000.0, 2000.0, 3000.0)
	rig.focus_on(Vector3(500.0, 0.0, 500.0), 400.0, 0.0)
	_run(rig, 1.0)
	return rig


func _ev(rig: CameraRig, e: InputEvent) -> void:
	rig._input(e)
	rig._unhandled_input(e)


func _press(rig: CameraRig, idx: int, pos: Vector2, down: bool) -> void:
	var t: InputEventScreenTouch = InputEventScreenTouch.new()
	t.index = idx
	t.position = pos
	t.pressed = down
	_ev(rig, t)


func _move(rig: CameraRig, idx: int, from: Vector2, to: Vector2) -> void:
	var d: InputEventScreenDrag = InputEventScreenDrag.new()
	d.index = idx
	d.position = to
	d.relative = to - from
	d.velocity = (to - from) / DT
	_ev(rig, d)


func _ground_shown(rig: CameraRig, pos: Vector2) -> Vector3:
	var xf: Transform3D = rig.shown_view()
	return rig.ray_to_ground(xf.origin, rig.ray_dir(xf, pos))


## Pincement + torsion + déplacement à deux doigts, sur `frames` images. Renvoie les mesures :
## dérive finale du point sous chaque doigt (fraction de la largeur d'écran), dérive maximale pendant
## le geste, plus grand saut de caméra d'une image à l'autre (fraction de la distance).
func _two_finger(rig: CameraRig, a0: Vector2, b0: Vector2, a1: Vector2, b1: Vector2, frames: int) -> Dictionary:
	var pa: Vector3 = _ground_shown(rig, a0)
	var pb: Vector3 = _ground_shown(rig, b0)
	var pm: Vector3 = _ground_shown(rig, (a0 + b0) * 0.5)
	_press(rig, 0, a0, true)
	_press(rig, 1, b0, true)
	var a: Vector2 = a0
	var b: Vector2 = b0
	var live: float = 0.0
	var jump: float = 0.0
	var prev_cam: Vector3 = rig.shown_view().origin
	for i: int in frames:
		var t: float = float(i + 1) / float(frames)
		var na: Vector2 = a0.lerp(a1, t)
		var nb: Vector2 = b0.lerp(b1, t)
		_move(rig, 0, a, na)
		_move(rig, 1, b, nb)
		a = na
		b = nb
		rig._process(DT)
		var xf: Transform3D = rig.shown_view()
		live = maxf(live, rig.project(xf, pm).distance_to((a + b) * 0.5) / 390.0)
		jump = maxf(jump, xf.origin.distance_to(prev_cam) / rig.distance)
		prev_cam = xf.origin
	_run(rig, 0.6)  # doigts encore posés : la vue rattrape
	var xf2: Transform3D = rig.shown_view()
	var da: float = rig.project(xf2, pa).distance_to(a) / 390.0
	var db: float = rig.project(xf2, pb).distance_to(b) / 390.0
	var dm: float = rig.project(xf2, pm).distance_to((a + b) * 0.5) / 390.0
	_press(rig, 0, a, false)
	_press(rig, 1, b, false)
	return {"a": da, "b": db, "m": dm, "live": live, "jump": jump}


func test_ray_math_matches_godot_projection() -> void:
	var rig: CameraRig = _gesture_rig()
	var xf: Transform3D = rig.shown_view()
	var size: Vector2 = rig.viewport_size()
	# Optique Godot (KEEP_WIDTH en portrait : angle horizontal) comparée à project() du rig.
	var proj: Projection = Projection.create_perspective(rig.camera.fov, size.x / size.y, 2.0, 9000.0, true)
	var worst: float = 0.0
	for w: Vector3 in [rig.target, rig.target + Vector3(80, 10, -60), rig.target + Vector3(-120, -5, 40)]:
		var l: Vector3 = xf.affine_inverse() * w
		var c: Vector4 = proj * Vector4(l.x, l.y, l.z, 1.0)
		var ndc: Vector2 = Vector2(c.x / c.w, c.y / c.w)
		var px: Vector2 = Vector2((ndc.x + 1.0) * 0.5 * size.x, (1.0 - ndc.y) * 0.5 * size.y)
		worst = maxf(worst, px.distance_to(rig.project(xf, w)))
		var back: Vector3 = rig.ray_dir(xf, px)
		worst = maxf(worst, back.angle_to(w - xf.origin) * 1000.0)
	runner.check(worst < 0.5, "optique du rig = projection Godot (écart %.3f)" % worst)
	rig.queue_free()


func test_pinch_zoom_in_keeps_fingers_anchored() -> void:
	var rig: CameraRig = _gesture_rig()
	var d0: float = rig.distance
	var m: Dictionary = _two_finger(rig, Vector2(150, 520), Vector2(250, 560), Vector2(60, 470), Vector2(340, 610), 30)
	runner.check(rig.distance < d0 * 0.5, "pincer en écartant rapproche (%.0f → %.0f m)" % [d0, rig.distance])
	runner.check(m["m"] < 0.02, "point focal (milieu des doigts) : dérive %.2f %%" % (m["m"] * 100.0))
	runner.check(m["a"] < 0.06 and m["b"] < 0.06, "points sous les doigts : %.2f %% / %.2f %%" % [m["a"] * 100.0, m["b"] * 100.0])
	runner.check(m["jump"] < 0.08, "aucun saut de caméra (max %.3f × distance par image)" % m["jump"])
	runner.check(m["live"] < 0.06, "suivi pendant le geste : retard max %.1f %% de l'écran" % (m["live"] * 100.0))
	print("    mesure pincement : focal %.2f%%, doigts %.2f%% / %.2f%%, retard %.2f%%, saut %.3f" % [m["m"] * 100.0, m["a"] * 100.0, m["b"] * 100.0, m["live"] * 100.0, m["jump"]])
	rig.queue_free()


func test_pinch_zoom_out_and_pan_keeps_fingers_anchored() -> void:
	var rig: CameraRig = _gesture_rig()
	rig.focus_on(Vector3(500.0, 0.0, 500.0), 200.0, 0.0)
	_run(rig, 1.0)
	var m: Dictionary = _two_finger(rig, Vector2(80, 400), Vector2(320, 520), Vector2(170, 330), Vector2(250, 380), 25)
	runner.check(rig.distance > 300.0, "pincer en rapprochant recule (%.0f m)" % rig.distance)
	runner.check(m["m"] < 0.02 and m["a"] < 0.06, "zoom arrière + déplacement : focal %.2f %%, doigt %.2f %%" % [m["m"] * 100.0, m["a"] * 100.0])
	rig.queue_free()


func test_twist_rotates_with_fingers() -> void:
	var rig: CameraRig = _gesture_rig()
	var yaw0: float = rig.yaw_deg
	var c: Vector2 = Vector2(195, 500)
	var r: Vector2 = Vector2(110, 0)
	var rot: Vector2 = r.rotated(deg_to_rad(50.0))
	var m: Dictionary = _two_finger(rig, c - r, c + r, c - rot, c + rot, 30)
	runner.check(absf(rig.yaw_deg - yaw0) > 30.0, "torsion de 50° : la carte tourne (%.1f°)" % (rig.yaw_deg - yaw0))
	runner.check(m["m"] < 0.02, "torsion : point focal fixe (dérive %.2f %%, doigts %.1f %% / %.1f %%)" % [m["m"] * 100.0, m["a"] * 100.0, m["b"] * 100.0])
	rig.queue_free()


func test_pure_pinch_does_not_rotate() -> void:
	var rig: CameraRig = _gesture_rig()
	var yaw0: float = rig.yaw_deg
	# Écartement franc avec un léger tremblement d'angle (5°) : pas de rotation.
	var m: Dictionary = _two_finger(rig, Vector2(150, 500), Vector2(240, 500), Vector2(60, 495), Vector2(330, 520), 30)
	runner.check(absf(rig.yaw_deg - yaw0) < 0.01, "pincer sans tourner : cap inchangé (%.2f°)" % (rig.yaw_deg - yaw0))
	runner.check(m["m"] < 0.02, "dérive du point focal %.2f %%" % (m["m"] * 100.0))
	rig.queue_free()


func test_parallel_two_finger_drag_pans_without_zoom() -> void:
	var rig: CameraRig = _gesture_rig()
	var d0: float = rig.distance
	var yaw0: float = rig.yaw_deg
	var m: Dictionary = _two_finger(rig, Vector2(140, 500), Vector2(250, 500), Vector2(140, 380), Vector2(250, 380), 20)
	runner.check(absf(rig.distance - d0) < 1.0 and absf(rig.yaw_deg - yaw0) < 0.01, "glisser à deux doigts : ni zoom ni rotation")
	runner.check(m["m"] < 0.02 and m["a"] < 0.03, "glisser à deux doigts : la carte suit (%.2f %%)" % (m["m"] * 100.0))
	rig.queue_free()


func test_one_finger_drag_tracks_finger_on_terrain() -> void:
	var rig: CameraRig = _gesture_rig()
	var a0: Vector2 = Vector2(200, 600)
	var p: Vector3 = _ground_shown(rig, a0)
	var tapped: Array[Vector2] = []
	rig.tapped.connect(func(s: Vector2) -> void: tapped.append(s))
	_press(rig, 0, a0, true)
	var a: Vector2 = a0
	for i: int in 20:
		var na: Vector2 = a0 + Vector2(-4.0, -12.0) * float(i + 1)
		_move(rig, 0, a, na)
		a = na
		rig._process(DT)
	_run(rig, 0.5)
	var drift: float = rig.project(rig.shown_view(), p).distance_to(a) / 390.0
	runner.check(drift < 0.02, "glisser à un doigt sur le relief : dérive %.2f %%" % (drift * 100.0))
	_press(rig, 0, a, false)
	rig._process(DT)
	rig._pending_tap_ms -= 1000
	rig._process(DT)
	runner.check(tapped.is_empty(), "un glisser ne donne jamais de tap (pas de pose)")
	rig.queue_free()


func test_tap_while_gliding_only_stops() -> void:
	var rig: CameraRig = _gesture_rig()
	var tapped: Array[Vector2] = []
	rig.tapped.connect(func(s: Vector2) -> void: tapped.append(s))
	rig._velocity = Vector2(600.0, 0.0)
	_press(rig, 0, Vector2(200, 500), true)
	_press(rig, 0, Vector2(200, 500), false)
	rig._pending_tap_ms -= 1000
	rig._process(DT)
	runner.check(tapped.is_empty() and rig._velocity == Vector2.ZERO, "toucher pendant une glissade : arrêt, pas de pose")
	_press(rig, 0, Vector2(200, 500), true)
	_press(rig, 0, Vector2(203, 502), false)
	rig._pending_tap_ms -= 1000
	rig._process(DT)
	runner.check(tapped.size() == 1, "tap immobile : un tap confirmé")
	rig.queue_free()


func test_double_tap_zooms_at_point() -> void:
	var rig: CameraRig = _gesture_rig()
	var pos: Vector2 = Vector2(120, 560)
	var p: Vector3 = _ground_shown(rig, pos)
	var d0: float = rig.distance
	rig._animated_zoom(CameraRig.DOUBLE_TAP_ZOOM, pos)
	rig._zoom_step(1.0)
	rig._kill_tween()
	_run(rig, 1.5)
	var drift: float = rig.project(rig.shown_view(), p).distance_to(pos) / 390.0
	runner.check(rig.distance < d0 * 0.6, "double tap : zoom avant (%.0f → %.0f m)" % [d0, rig.distance])
	runner.check(drift < 0.02, "double tap : le point touché reste sous le doigt (%.2f %%)" % (drift * 100.0))
	rig.queue_free()


func test_wheel_zoom_at_cursor() -> void:
	var rig: CameraRig = _gesture_rig()
	var pos: Vector2 = Vector2(300, 300)
	var p: Vector3 = _ground_shown(rig, pos)
	var worst: float = 0.0
	for i: int in 6:
		rig._zoom_at(CameraRig.WHEEL_STEP, pos)
		_run(rig, 0.05)
	_run(rig, 1.5)
	worst = rig.project(rig.shown_view(), p).distance_to(pos) / 390.0
	runner.check(worst < 0.02, "molette : le point sous le curseur reste en place (%.2f %%)" % (worst * 100.0))
	rig.queue_free()


func test_twist_threshold_grows_with_pinch() -> void:
	runner.check(CameraRig.twist_threshold(0.0) == CameraRig.TWIST_DEADZONE, "seuil de base")
	runner.check(CameraRig.twist_threshold(log(2.0)) > CameraRig.TWIST_DEADZONE + 10.0, "pincement franc : torsion plus exigeante")
