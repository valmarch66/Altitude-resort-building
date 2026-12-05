extends SceneTree
## Rapport du relief (outil de conception) : altitudes et pentes le long des secteurs, carte ASCII des
## pentes, pistes types de suggest_run et leur couleur calculée par Piste.
## Usage : godot --headless --path . --script res://tools/terrain_report.gd [-- carte.png]


func _initialize() -> void:
	var t0: int = Time.get_ticks_msec()
	var site: String = OS.get_environment("ALTITUDE_SITE")
	var hf: Heightfield = Heightfield.new() if site == "" else Heightfield.for_site(site)
	var quiet: bool = OS.get_environment("REPORT_MAP") == "off"
	print("génération %d ms, taille %.0f m" % [Time.get_ticks_msec() - t0, hf.world_size()])
	for lane: int in 3:
		var line: String = "secteur %d : " % lane
		for d: float in [0.0, 200.0, 450.0, 600.0, 800.0, 1000.0, 1200.0, 1400.0, 1600.0, 1800.0, 2000.0]:
			var p: Vector2 = hf.fall_line(d, lane)
			line += "%d:%.0fm/%.0f° " % [int(d), hf.height_at(p.x, p.y), hf.slope_deg(p.x, p.y)]
		print(line)
	# Carte des pentes : . <14 %  g ≤25 %  b ≤40 %  r ≤60 %  n ≤100 %  # au-delà  (sur le relief)
	var s: float = hf.world_size()
	var step: float = 60.0
	var z: float = 0.0
	while z < s and not quiet:
		var row: String = ""
		var x: float = 0.0
		while x < s:
			var pct: float = tan(deg_to_rad(hf.slope_deg(x, z))) * 100.0
			var ch: String = "."
			if pct > 100.0: ch = "#"
			elif pct > 60.0: ch = "n"
			elif pct > 40.0: ch = "r"
			elif pct > 25.0: ch = "b"
			elif pct > 12.0: ch = "g"
			if hf.village_rect().has_point(Vector2(x, z)): ch = "V"
			row += ch
			x += step
		print("%4d %4.0f %s" % [int(z), hf.height_at(s * 0.5, z), row])
		z += step
	for dif: int in 4:
		if not hf.has_band(dif):
			print("suggest_run(%s) : absente de ce site" % Piste.difficulty_name(dif))
			continue
		var run: PackedVector2Array = hf.suggest_run(dif)
		var p: Piste = Piste.create(hf, run)
		print("suggest_run(%s) zone=%s : %s pente max %.0f %% long %.0f m dénivelé %.0f m err=%s" % [
			Piste.difficulty_name(dif), hf.suggest_zone(dif), Piste.difficulty_name(p.difficulty), p.max_slope_pct,
			p.length, p.drop, p.errors])
	# Verte du tutoriel : téléski de 300 m depuis le haut de la zone constructible.
	var vil: Village = Village.new(hf)
	var b: Vector2 = Vector2(vil.buildable_rect().get_center().x, vil.buildable_rect().position.y - 25.0)
	var l: Lift = Lift.create(hf, Lift.Kind.TBAR, b, b + Vector2(0, -300))
	var g: Piste = Piste.create(hf, PackedVector2Array([Vector2(l.top.x + 30, l.top.z), b + Vector2(60, -150), Vector2(b.x + 20, b.y - 10)]))
	print("téléski tuto valide=%s %s ; verte depuis son sommet : %s %.0f %% %s" % [l.is_valid(), l.errors, Piste.difficulty_name(g.difficulty), g.max_slope_pct, g.errors])
	print("summit ", hf.summit_position(), " altitude ", Domain.display_altitude(hf, hf.summit_position().y))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_save_map(hf, args[0])
	quit()


## Carte vue de dessus : ombrage du relief et couleur de difficulté de la pente (vert, bleu, rouge, noir).
func _save_map(hf: Heightfield, path: String) -> void:
	var n: int = 480
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGB8)
	var s: float = hf.world_size()
	var light: Vector3 = Vector3(-0.5, 0.8, -0.4).normalized()
	var cols: Array[Color] = [Color(0.55, 0.8, 0.55), Color(0.5, 0.65, 0.95), Color(0.95, 0.5, 0.5), Color(0.35, 0.35, 0.35), Color(0.6, 0.55, 0.5)]
	for j: int in n:
		for i: int in n:
			var x: float = (i + 0.5) / n * s
			var z: float = (j + 0.5) / n * s
			var e: float = s / n
			var dx: float = hf.height_at(x + e, z) - hf.height_at(x - e, z)
			var dz: float = hf.height_at(x, z + e) - hf.height_at(x, z - e)
			var nrm: Vector3 = Vector3(-dx, 2.0 * e, -dz).normalized()
			var shade: float = clampf(nrm.dot(light) * 0.8 + 0.3, 0.0, 1.0)
			var pct: float = tan(deg_to_rad(hf.slope_deg(x, z))) * 100.0
			var k: int = 4 if pct > 100.0 else Piste.difficulty_for(pct)
			var c: Color = cols[k] if pct > 8.0 else Color(0.92, 0.92, 0.9)
			if hf.village_rect().has_point(Vector2(x, z)):
				c = Color(0.9, 0.75, 0.3)
			img.set_pixel(i, j, c * shade)
	for dif: int in 4:
		for p: Vector2 in hf.suggest_run(dif):
			for a: int in range(-2, 3):
				for b: int in range(-2, 3):
					img.set_pixel(clampi(int(p.x / s * n) + a, 0, n - 1), clampi(int(p.y / s * n) + b, 0, n - 1), Color.WHITE if dif < 3 else Color.BLACK)
	img.save_png(path)
	print("carte ", path)
