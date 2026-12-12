class_name BuildingMesh
extends RefCounted
## Maillages des bâtiments de la station (couleurs par sommet, MeshKit). Repère local : origine au sol au
## centre de l'emprise, façade principale vers +Z, faîtage selon X. Le standing et l'état moyens des lots
## changent les matériaux ; un chantier ajoute échafaudages, bâches et grue.

const STONE: Color = Color(0.60, 0.57, 0.53)
const STONE_DARK: Color = Color(0.44, 0.42, 0.40)
const WOOD: Color = Color(0.66, 0.46, 0.29)
const WOOD_DARK: Color = Color(0.30, 0.19, 0.12)
const WOOD_GREY: Color = Color(0.46, 0.41, 0.37)
const RENDER: Color = Color(0.93, 0.89, 0.81)
const ROOF: Color = Color(0.34, 0.24, 0.17)
const SNOW: Color = Color(0.90, 0.895, 0.885)
const GLASS: Color = Color(1.0, 0.76, 0.45)
const GLASS_DARK: Color = Color(0.22, 0.26, 0.30)
const RED: Color = Color(0.66, 0.14, 0.17)
const BRASS: Color = Color(0.78, 0.63, 0.35)
const STEEL: Color = Color(0.62, 0.64, 0.66)
const CRANE: Color = Color(0.86, 0.62, 0.16)
const TARP: Color = Color(0.86, 0.87, 0.84)


## Construit le maillage d'un bâtiment. avg_standing / avg_condition : moyennes des lots ; works : chantier en cours.
static func build(b: Building, avg_standing: float, avg_condition: float, works: bool) -> ArrayMesh:
	if b.kind in ExtraMesh.KINDS: return ExtraMesh.build(b, avg_standing, avg_condition, works)
	var k: MeshKit = MeshKit.new()
	var wear: float = clampf(1.0 - avg_condition / 100.0, 0.0, 1.0)
	match b.kind:
		"chalet", "chalet_luxe", "ferme":
			_chalet(k, b, avg_standing, wear)
		"plot":
			_plot(k, b)
		"site":
			_site(k, b)
		_:
			_block(k, b, b.floors, avg_standing, wear, true, b.kind == "hotel")
	if works and b.kind != "site" and b.kind != "plot":
		_scaffold(k, b)
	return k.commit()


static func _weathered(c: Color, wear: float) -> Color:
	var grey: float = (c.r + c.g + c.b) / 3.0
	var g: Color = Color(grey, grey, grey * 0.98)
	var out: Color = c.lerp(g, wear * 0.75) * (1.0 - wear * 0.22)
	out.a = 1.0
	return out


static func _chalet(k: MeshKit, b: Building, standing: float, wear: float) -> void:
	var rng: SimRng = SimRng.new(b.style_seed + 7)
	var c: Chalet
	match b.kind:
		"ferme":
			c = Chalet.random(rng, 2)
			c.width = rng.range_float(14.0, 16.0)
			c.depth = rng.range_float(16.0, 19.0)
			c.floors = 1
			c.base_h = 3.0
			c.pitch_deg = 22.0
			c.balcony = rng.next_float() < 0.5
		"chalet_luxe":
			c = Chalet.random(rng, 2)
			c.width = rng.range_float(15.0, 17.0)
			c.depth = rng.range_float(15.0, 18.0)
			c.floors = 2
			c.base_h = 3.2
			c.balcony = true
		_:
			c = Chalet.random(rng, 1 if b.floors <= 1 else 2)
	c.overhang_eave = c.width * 0.12
	c.overhang_gable = c.width * 0.15
	var wood: Color = c.wood
	if b.kind == "ferme":
		wood = WOOD_GREY.lerp(c.wood, clampf((standing - 1.0) / 3.0, 0.0, 1.0))
	elif standing >= 4.5:
		wood = c.wood * 0.86
	c.wood = _weathered(wood, wear)
	c.shutter = _weathered(c.shutter, wear)
	c.foundation = 3.0
	c.emit(k, Transform3D.IDENTITY)
	# Prestige : grande verrière sur le pignon avant et terrasse en pierre.
	if b.kind == "chalet_luxe" or standing >= 4.5:
		var y0: float = c.base_h + 0.4
		var hw: float = c.width * 0.28
		k.box(Vector3(0.0, y0 + 2.2, c.depth * 0.5 + 0.12), Vector3(hw, 2.0, 0.06), GLASS, MeshKit.KIND_GLOW)
		for i: int in 5:
			var x: float = -hw + hw * 2.0 * float(i) / 4.0
			k.box(Vector3(x, y0 + 2.2, c.depth * 0.5 + 0.2), Vector3(0.08, 2.05, 0.08), WOOD_DARK)
		k.box(Vector3(0.0, 0.25, c.depth * 0.5 + 4.0), Vector3(c.width * 0.55, 0.25, 3.2), STONE, MeshKit.KIND_PLAIN, true)
		k.box(Vector3(0.0, 0.52, c.depth * 0.5 + 4.0), Vector3(c.width * 0.55, 0.04, 3.2), SNOW, MeshKit.KIND_SNOW)
	# Abords : petit muret de pierre et deux sapins taillés (rendus par la forêt).


## Immeuble ou résidence : soubassement en pierre (commerces), étages en bois ou enduit, balcons, toit enneigé.
static func _block(k: MeshKit, b: Building, floors: int, standing: float, wear: float, roof: bool, hotel: bool) -> void:
	var w: float = b.w
	var d: float = b.d
	var hx: float = w * 0.5
	var hz: float = d * 0.5
	var base_h: float = 3.8
	var fh: float = 3.0
	var top: float = base_h + fh * float(maxi(0, floors - 1))
	var facade: Color
	match b.facade % 4:
		0:
			facade = WOOD
		1:
			facade = RENDER
		2:
			facade = WOOD * 0.82
		_:
			facade = Color(0.84, 0.78, 0.68)
	facade.a = 1.0
	facade = _weathered(facade, wear)
	var stone: Color = _weathered(STONE, wear * 0.5)
	var lux: bool = standing >= 4.0
	# Fondations (rattrapent la pente) et soubassement.
	k.box(Vector3(0.0, base_h * 0.5 - 1.5, 0.0), Vector3(hx + 0.2, base_h * 0.5 + 1.5, hz + 0.2), stone)
	# Étages.
	if floors > 1:
		k.box(Vector3(0.0, (base_h + top) * 0.5, 0.0), Vector3(hx, (top - base_h) * 0.5, hz), facade, MeshKit.KIND_PLAIN, true)
		# Bandeaux de planches pour les façades bois (rythme horizontal).
		if b.facade % 2 == 0:
			var y: float = base_h + 0.6
			while y < top - 0.2:
				k.box(Vector3(0.0, y, hz + 0.02), Vector3(hx, 0.03, 0.02), facade * 0.85)
				k.box(Vector3(0.0, y, -hz - 0.02), Vector3(hx, 0.03, 0.02), facade * 0.85)
				y += 0.72
	# Corniche entre pierre et bois.
	k.box(Vector3(0.0, base_h, 0.0), Vector3(hx + 0.35, 0.12, hz + 0.35), STONE_DARK)
	# Rez-de-chaussée : vitrines (commerces) en façade avant.
	var shops: int = maxi(1, int(w / 8.0))
	for i: int in shops:
		var cx: float = -hx + w * (float(i) + 0.5) / float(shops)
		var sw: float = minf(5.6, w / float(shops) - 1.4)
		k.box(Vector3(cx, 1.55, hz + 0.22), Vector3(sw * 0.5 + 0.15, 1.35, 0.06), WOOD_DARK)
		k.box(Vector3(cx, 1.5, hz + 0.27), Vector3(sw * 0.5, 1.2, 0.05), GLASS, MeshKit.KIND_GLOW)
		var awning: Color = RED if hotel or (i + b.facade) % 3 == 0 else Color(0.18, 0.27, 0.36)
		k.quad(Vector3(cx - sw * 0.5 - 0.2, 3.25, hz + 0.25), Vector3(cx + sw * 0.5 + 0.2, 3.25, hz + 0.25),
			Vector3(cx + sw * 0.5 + 0.2, 2.75, hz + 1.3), Vector3(cx - sw * 0.5 - 0.2, 2.75, hz + 1.3), awning, MeshKit.KIND_PLAIN, Vector3(0, 1, 1))
	# Fenêtres et balcons des étages.
	var n_win: int = maxi(2, int(round(w / 3.4)))
	var lit_key: int = b.style_seed
	for f: int in range(1, floors):
		var v0: float = base_h + fh * float(f - 1) + 0.75
		for i: int in n_win:
			var u: float = -hx + w * (float(i) + 0.5) / float(n_win)
			var ww: float = 1.5 if lux else 1.05
			lit_key += 1
			var glow: bool = float(SimRng.hash2(lit_key, f, 77)) / 4294967295.0 > 0.18 + wear * 0.5
			for side: int in [1, -1]:
				var z: float = (hz + 0.04) * float(side)
				k.box(Vector3(u, v0 + 0.75, z), Vector3(ww * 0.5 + 0.12, 0.88, 0.04), WOOD_DARK)
				k.box(Vector3(u, v0 + 0.72, z + 0.04 * float(side)), Vector3(ww * 0.5, 0.75, 0.03), GLASS if glow else GLASS_DARK,
					MeshKit.KIND_GLOW if glow else MeshKit.KIND_PLAIN)
				if not lux:
					k.box(Vector3(u - ww * 0.5 - 0.35, v0 + 0.72, z + 0.06 * float(side)), Vector3(0.28, 0.8, 0.03), _weathered(Color(0.40, 0.22, 0.16), wear))
					k.box(Vector3(u + ww * 0.5 + 0.35, v0 + 0.72, z + 0.06 * float(side)), Vector3(0.28, 0.8, 0.03), _weathered(Color(0.40, 0.22, 0.16), wear))
		# Balcon filant côté façade avant.
		var by: float = base_h + fh * float(f - 1) + 0.1
		k.box(Vector3(0.0, by, hz + 0.8), Vector3(hx - 0.6, 0.12, 0.8), WOOD_DARK, MeshKit.KIND_PLAIN, false)
		k.box(Vector3(0.0, by + 0.55, hz + 1.58), Vector3(hx - 0.6, 0.45, 0.04), _weathered(WOOD * 0.9 if not lux else Color(0.28, 0.3, 0.32), wear))
		k.box(Vector3(0.0, by + 1.05, hz + 1.58), Vector3(hx - 0.55, 0.05, 0.08), SNOW, MeshKit.KIND_SNOW)
	# Côtés : quelques fenêtres.
	for f2: int in range(1, floors):
		var v1: float = base_h + fh * float(f2 - 1) + 0.75
		for side2: int in [1, -1]:
			var x: float = (hx + 0.04) * float(side2)
			k.box(Vector3(x, v1 + 0.72, 0.0), Vector3(0.04, 0.75, 0.55), GLASS, MeshKit.KIND_GLOW)
	if roof:
		_roof(k, hx, hz, top, b.style_seed, wear)
	if hotel:
		# Enseigne laiton et drapeaux.
		k.box(Vector3(0.0, base_h + 0.5, hz + 0.5), Vector3(4.5, 0.45, 0.08), BRASS)
		for fx: float in [-hx + 1.0, hx - 1.0]:
			k.box(Vector3(fx, 4.5, hz + 2.5), Vector3(0.06, 4.5, 0.06), STEEL)
			k.box(Vector3(fx + 0.7, 8.2, hz + 2.5), Vector3(0.7, 0.45, 0.02), RED)


static func _roof(k: MeshKit, hx: float, hz: float, eave: float, key: int, wear: float) -> void:
	var pitch: float = deg_to_rad(24.0)
	var over: float = 1.4
	var ex: float = hz + over          # le faîtage court selon X : les pans descendent vers ±Z
	var ox: float = hx + over * 0.8
	var ridge: float = eave + hz * tan(pitch)
	var roof_c: Color = _weathered(ROOF, wear * 0.4)
	for side: int in [-1, 1]:
		var s: float = float(side)
		var yb: float = ridge - ex * tan(pitch)
		var a: Vector3 = Vector3(-ox, ridge, 0.0)
		var b: Vector3 = Vector3(ox, ridge, 0.0)
		var c: Vector3 = Vector3(ox, yb, s * ex)
		var d: Vector3 = Vector3(-ox, yb, s * ex)
		k.quad(a, b, c, d, roof_c * 0.8, MeshKit.KIND_PLAIN, Vector3(0.0, -1.0, s * 0.3))
		var up: Vector3 = Vector3(0.0, 0.3, 0.0)
		k.quad(d, c, c + up, d + up, roof_c, MeshKit.KIND_PLAIN, Vector3(0.0, 0.0, s))
		# Neige : dalle épaisse au-dessus.
		var sn: Vector3 = Vector3(0.0, 0.85, 0.0)
		var a2: Vector3 = a + up + sn
		var b2: Vector3 = b + up + sn
		var c2: Vector3 = c + up + Vector3(0.0, 0.5, -s * 0.15)
		var d2: Vector3 = d + up + Vector3(0.0, 0.5, -s * 0.15)
		k.quad(a2, b2, c2, d2, SNOW, MeshKit.KIND_SNOW, Vector3(0.0, 1.0, s * 0.4))
		k.quad(d + up, c + up, c2, d2, SNOW * 0.96, MeshKit.KIND_SNOW, Vector3(0.0, 0.2, s))
		for ex2: float in [-ox, ox]:
			k.tri(a + up, a2, d2, SNOW * 0.95, MeshKit.KIND_SNOW, Vector3(signf(ex2), 0.0, 0.0))
			k.tri(Vector3(ex2, ridge + 0.3, 0.0), Vector3(ex2, ridge + 1.15, 0.0), Vector3(ex2, yb + 0.8, s * ex), SNOW * 0.94, MeshKit.KIND_SNOW, Vector3(signf(ex2), 0.0, 0.0))
	# Pignons (triangles de bois).
	for sx: float in [-hx, hx]:
		var col: Color = _weathered(WOOD * 0.9, wear)
		k.tri(Vector3(sx, eave, -hz), Vector3(sx, eave, hz), Vector3(sx, ridge, 0.0), col, MeshKit.KIND_PLAIN, Vector3(signf(sx), 0.0, 0.0))
		k.box(Vector3(sx * 1.002, eave + (ridge - eave) * 0.35, 0.0), Vector3(0.04, 0.55, 0.45), GLASS, MeshKit.KIND_GLOW)
	# Cheminées.
	var n: int = 2 if hx > 12.0 else 1
	for i: int in n:
		var cx: float = -hx * 0.5 + hx * float(i)
		var cz: float = -hz * 0.35
		var ry: float = ridge - absf(cz) * tan(pitch)
		k.box(Vector3(cx, ry + 1.0, cz), Vector3(0.55, 1.4, 0.55), STONE)
		k.box(Vector3(cx, ry + 2.55, cz), Vector3(0.75, 0.16, 0.75), SNOW, MeshKit.KIND_SNOW)
	if key % 3 == 0:
		# Lucarne.
		k.box(Vector3(hx * 0.3, ridge - 1.4, hz * 0.45), Vector3(0.9, 0.8, 0.9), WOOD * 0.85)
		k.box(Vector3(hx * 0.3, ridge - 1.4, hz * 0.45 + 0.92), Vector3(0.55, 0.5, 0.03), GLASS, MeshKit.KIND_GLOW)


static func _plot(k: MeshKit, b: Building) -> void:
	var h: float = b.w * 0.5
	var post: Color = Color(0.44, 0.30, 0.20)
	var n: int = int(h * 2.0 / 4.0)
	for side: int in 4:
		for i: int in n:
			var t: float = -h + h * 2.0 * float(i) / float(n)
			var p: Vector3 = Vector3(t, 0.0, -h) if side == 0 else (Vector3(h, 0.0, t) if side == 1 else (Vector3(-t, 0.0, h) if side == 2 else Vector3(-h, 0.0, -t)))
			k.box(p + Vector3(0.0, 0.6, 0.0), Vector3(0.09, 0.9, 0.09), post)
			k.box(p + Vector3(0.0, 1.55, 0.0), Vector3(0.12, 0.06, 0.12), SNOW, MeshKit.KIND_SNOW)
	# Rubalise rouge entre les piquets (bande continue).
	for side2: int in 4:
		var a: Vector3
		var c: Vector3
		match side2:
			0:
				a = Vector3(-h, 1.1, -h)
				c = Vector3(h, 1.1, -h)
			1:
				a = Vector3(h, 1.1, -h)
				c = Vector3(h, 1.1, h)
			2:
				a = Vector3(h, 1.1, h)
				c = Vector3(-h, 1.1, h)
			_:
				a = Vector3(-h, 1.1, h)
				c = Vector3(-h, 1.1, -h)
		var mid: Vector3 = (a + c) * 0.5
		var half: Vector3 = (c - a) * 0.5
		k.box(mid, Vector3(maxf(absf(half.x), 0.03), 0.05, maxf(absf(half.z), 0.03)), RED)
	# Panneau du terrain.
	k.box(Vector3(-h + 3.0, 1.2, h + 0.5), Vector3(0.08, 1.2, 0.08), post)
	k.box(Vector3(-h + 5.0, 1.2, h + 0.5), Vector3(0.08, 1.2, 0.08), post)
	k.box(Vector3(-h + 4.0, 2.2, h + 0.55), Vector3(1.3, 0.6, 0.05), Color(0.96, 0.93, 0.86))
	k.box(Vector3(-h + 4.0, 2.2, h + 0.6), Vector3(1.1, 0.12, 0.02), RED)


static func _site(k: MeshKit, b: Building) -> void:
	var p: Dictionary = Catalog.program(b.program)
	var floors: int = int(p["floors"])
	var built: int = clampi(int(ceil(b.progress() * float(floors + 1))), 1, floors)
	var w: float = 16.0
	var d: float = 12.0
	if String(p["kind"]).begins_with("chalet"):
		w = 13.0
		d = 14.0
	else:
		w = clampf(sqrt(float(p["sdp"]) / float(floors)) * 1.5, 16.0, 36.0)
		d = clampf(float(p["sdp"]) / float(floors) / w, 11.0, 18.0)
	var hx: float = w * 0.5
	var hz: float = d * 0.5
	var concrete: Color = Color(0.74, 0.73, 0.70)
	var y_top: float = 3.8 + 3.0 * float(built - 1)
	k.box(Vector3(0.0, y_top * 0.5 - 1.0, 0.0), Vector3(hx, y_top * 0.5 + 1.0, hz), concrete)
	# Ouvertures sombres (gros œuvre).
	for f: int in built:
		var v: float = 1.2 + 3.0 * float(f) + (0.8 if f > 0 else 0.0)
		var n: int = maxi(2, int(w / 3.4))
		for i: int in n:
			var u: float = -hx + w * (float(i) + 0.5) / float(n)
			k.box(Vector3(u, v + 0.6, hz + 0.03), Vector3(0.6, 0.75, 0.03), GLASS_DARK)
			k.box(Vector3(u, v + 0.6, -hz - 0.03), Vector3(0.6, 0.75, 0.03), GLASS_DARK)
	var tmp: Building = Building.new()
	tmp.w = w
	tmp.d = d
	tmp.floors = built
	_scaffold(k, tmp, y_top)
	# Grue à tour.
	var mast_x: float = hx + 4.0
	var mast_z: float = -hz - 2.0
	var mh: float = maxf(26.0, y_top + 14.0)
	k.box(Vector3(mast_x, mh * 0.5, mast_z), Vector3(0.7, mh * 0.5, 0.7), CRANE)
	var y: float = 2.0
	while y < mh:
		k.box(Vector3(mast_x, y, mast_z), Vector3(0.78, 0.06, 0.78), CRANE * 0.8)
		y += 2.4
	k.box(Vector3(mast_x - 12.0, mh + 0.6, mast_z), Vector3(17.0, 0.5, 0.5), CRANE)
	k.box(Vector3(mast_x + 6.5, mh + 0.3, mast_z), Vector3(1.6, 1.0, 1.0), STONE_DARK)
	k.box(Vector3(mast_x, mh + 2.5, mast_z), Vector3(0.5, 2.0, 0.5), CRANE)
	k.box(Vector3(mast_x - 1.2, mh - 1.0, mast_z), Vector3(1.1, 0.9, 0.9), Color(0.25, 0.3, 0.35))
	k.box(Vector3(mast_x - 18.0, mh - 3.0, mast_z), Vector3(0.04, 3.4, 0.04), STEEL)
	k.box(Vector3(mast_x - 18.0, mh - 6.6, mast_z), Vector3(0.9, 0.3, 0.9), WOOD)
	# Palissade et baraque de chantier.
	k.box(Vector3(0.0, 1.0, hz + 5.0), Vector3(hx + 4.0, 1.0, 0.06), Color(0.95, 0.93, 0.88))
	k.box(Vector3(0.0, 1.0, hz + 5.05), Vector3(hx + 4.0, 0.15, 0.03), RED)
	k.box(Vector3(-hx - 4.0, 1.3, hz + 1.0), Vector3(1.5, 1.3, 3.0), Color(0.2, 0.36, 0.5))
	k.box(Vector3(-hx - 4.0, 2.65, hz + 1.0), Vector3(1.6, 0.08, 3.1), SNOW, MeshKit.KIND_SNOW)


static func _scaffold(k: MeshKit, b: Building, top: float = -1.0) -> void:
	var hx: float = b.w * 0.5 + 1.2
	var hz: float = b.d * 0.5 + 1.2
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		hx = 9.5
		hz = 10.5
	var y_top: float = top if top > 0.0 else 3.8 + 3.0 * float(maxi(1, b.floors - 1)) + 0.5
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		y_top = 9.0
	var step: float = 2.6
	var x: float = -hx
	while x <= hx + 0.01:
		for zz: float in [-hz, hz]:
			k.box(Vector3(x, y_top * 0.5, zz), Vector3(0.06, y_top * 0.5, 0.06), STEEL)
		x += step
	var y: float = 2.0
	while y < y_top:
		for zz2: float in [-hz, hz]:
			k.box(Vector3(0.0, y, zz2), Vector3(hx, 0.05, 0.5), Color(0.62, 0.46, 0.3))
		y += 2.0
	# Bâche sur la façade avant.
	k.box(Vector3(hx * 0.35, y_top * 0.55, hz + 0.1), Vector3(hx * 0.5, y_top * 0.4, 0.03), TARP)
