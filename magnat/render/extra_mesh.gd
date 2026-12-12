class_name ExtraMesh
extends RefCounted
## Maillages des bâtiments ajoutés à l'étape 2 : rangées de garages, parking souterrain, établissements
## (bar, location de skis, restaurant d'altitude, patinoire, spa, boulangerie). Un maillage fusionné par bâtiment.

const KINDS: Array[String] = ["garages", "parking", "venue_bar", "venue_skishop", "venue_resto", "venue_patinoire",
	"venue_spa", "venue_boulangerie"]

const STONE: Color = Color(0.60, 0.57, 0.53)
const WOOD: Color = Color(0.62, 0.43, 0.27)
const WOOD_DARK: Color = Color(0.30, 0.19, 0.12)
const SNOW: Color = Color(0.90, 0.895, 0.885)
const GLASS: Color = Color(1.0, 0.76, 0.45)
const ICE: Color = Color(0.80, 0.90, 0.96)
const WATER: Color = Color(0.36, 0.66, 0.78)
const CONCRETE: Color = Color(0.70, 0.69, 0.66)
const RED: Color = Color(0.62, 0.15, 0.16)
const BLUE: Color = Color(0.16, 0.32, 0.62)
const LIGHT: Color = Color(1.0, 0.84, 0.52)


static func build(b: Building, avg_standing: float, avg_condition: float, works: bool) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var wear: float = clampf(1.0 - avg_condition / 100.0, 0.0, 1.0)
	var wood: Color = WOOD.lerp(Color(0.45, 0.42, 0.40), wear * 0.6)
	match b.kind:
		"garages":
			_garages(k, b, wood)
		"parking":
			_parking(k, b)
		"venue_patinoire":
			_rink(k, b, wood)
		"venue_spa":
			_spa(k, b, wood)
		"venue_skishop":
			_shop(k, b, wood, true)
		"venue_bar", "venue_resto", "venue_boulangerie":
			_chalet_venue(k, b, wood, avg_standing)
		_:
			_shop(k, b, wood, false)
	if works:
		var hx: float = b.w * 0.5 + 0.8
		for sx: float in [-hx, hx]:
			k.box(Vector3(sx, 4.0, 0.0), Vector3(0.12, 4.0, b.d * 0.5 + 0.8), Color(0.86, 0.62, 0.16))
	return k.commit()


## Toit plat légèrement débordant, chargé de neige.
static func _flat_roof(k: MeshKit, hx: float, hz: float, y: float, over: float) -> void:
	k.box(Vector3(0.0, y + 0.15, 0.0), Vector3(hx + over, 0.15, hz + over), WOOD_DARK)
	k.box(Vector3(0.0, y + 0.55, 0.0), Vector3(hx + over - 0.1, 0.28, hz + over - 0.1), SNOW, MeshKit.KIND_SNOW)


## Toit à deux pans (faîtage selon X), neige épaisse.
static func _gable_roof(k: MeshKit, hx: float, hz: float, eave: float, pitch_deg: float, over: float, gable_col: Color) -> void:
	var t: float = tan(deg_to_rad(pitch_deg))
	var ridge: float = eave + hz * t
	var ex: float = hz + over
	var ox: float = hx + over
	var yb: float = ridge - ex * t
	for side: int in [-1, 1]:
		var s: float = float(side)
		var a: Vector3 = Vector3(-ox, ridge, 0.0)
		var bb: Vector3 = Vector3(ox, ridge, 0.0)
		var c: Vector3 = Vector3(ox, yb, s * ex)
		var d: Vector3 = Vector3(-ox, yb, s * ex)
		k.quad(a, bb, c, d, WOOD_DARK, MeshKit.KIND_PLAIN, Vector3(0.0, -1.0, s * 0.3))
		var up: Vector3 = Vector3(0.0, 0.7, 0.0)
		k.quad(a + up, bb + up, c + Vector3(0.0, 0.45, 0.0), d + Vector3(0.0, 0.45, 0.0), SNOW, MeshKit.KIND_SNOW, Vector3(0.0, 1.0, s * 0.4))
		k.quad(d, c, c + Vector3(0.0, 0.45, 0.0), d + Vector3(0.0, 0.45, 0.0), SNOW * 0.95, MeshKit.KIND_SNOW, Vector3(0.0, 0.0, s))
	for sx: float in [-hx, hx]:
		k.tri(Vector3(sx, eave, -hz), Vector3(sx, eave, hz), Vector3(sx, ridge, 0.0), gable_col, MeshKit.KIND_PLAIN, Vector3(signf(sx), 0.0, 0.0))
		k.tri(Vector3(sx * 1.0 + signf(sx) * over, ridge + 0.7, 0.0), Vector3(sx + signf(sx) * over, yb + 0.45, ex),
			Vector3(sx + signf(sx) * over, yb + 0.45, -ex), SNOW * 0.94, MeshKit.KIND_SNOW, Vector3(signf(sx), 0.0, 0.0))


## Rangée de boxes en bois sur soubassement de pierre, portes sur la face avant (+Z).
static func _garages(k: MeshKit, b: Building, wood: Color) -> void:
	var n: int = maxi(1, b.lots.size())
	var hx: float = b.w * 0.5
	var hz: float = b.d * 0.5
	k.box(Vector3(0.0, 0.4, 0.0), Vector3(hx, 0.4, hz), STONE)
	k.box(Vector3(0.0, 1.9, 0.0), Vector3(hx, 1.1, hz), wood)
	var cell: float = b.w / float(n)
	for i: int in n:
		var cx: float = -hx + cell * (float(i) + 0.5)
		var door: Color = MeshKit.jitter(WOOD_DARK * 1.3, b.style_seed + i, 0.12)
		k.box(Vector3(cx, 1.45, hz + 0.05), Vector3(cell * 0.38, 1.05, 0.06), door)
		for j: int in 3:
			k.box(Vector3(cx, 0.8 + 0.6 * float(j), hz + 0.12), Vector3(cell * 0.38, 0.04, 0.03), WOOD_DARK)
		if i > 0:
			k.box(Vector3(-hx + cell * float(i), 1.9, hz + 0.08), Vector3(0.12, 1.1, 0.1), WOOD_DARK)
		k.box(Vector3(cx, 2.75, hz + 0.1), Vector3(0.12, 0.08, 0.05), LIGHT, MeshKit.KIND_GLOW)
	_gable_roof(k, hx, hz, 3.0, 16.0, 0.7, wood * 0.9)


## Parking souterrain : dalle enneigée, trémie d'accès, édicule d'escalier et panneau « P ».
static func _parking(k: MeshKit, b: Building) -> void:
	var hx: float = b.w * 0.5
	var hz: float = b.d * 0.5
	k.box(Vector3(0.0, 0.3, 0.0), Vector3(hx, 0.3, hz), CONCRETE)
	k.box(Vector3(0.0, 0.66, 0.0), Vector3(hx - 0.2, 0.06, hz - 0.2), SNOW, MeshKit.KIND_SNOW)
	# Trémie : deux murets et une ouverture sombre.
	k.box(Vector3(hx * 0.45, 0.9, hz - 3.0), Vector3(3.2, 0.3, 3.0), CONCRETE * 0.85)
	k.box(Vector3(hx * 0.45, 0.9, hz + 0.02), Vector3(2.4, 0.6, 0.05), Color(0.12, 0.12, 0.13))
	k.box(Vector3(hx * 0.45, 1.65, hz + 0.05), Vector3(3.2, 0.15, 0.08), LIGHT, MeshKit.KIND_GLOW)
	# Édicule d'escalier en bois.
	k.box(Vector3(-hx * 0.55, 2.0, -hz * 0.3), Vector3(2.0, 1.4, 2.0), WOOD)
	k.box(Vector3(-hx * 0.55, 1.7, -hz * 0.3 + 2.02), Vector3(0.7, 1.0, 0.03), GLASS, MeshKit.KIND_GLOW)
	_flat_roof(k, 2.0, 2.0, 3.4, 0.4)
	# Panneau P.
	k.box(Vector3(hx - 1.0, 2.2, hz - 0.6), Vector3(0.08, 2.2, 0.08), CONCRETE * 0.6)
	k.box(Vector3(hx - 1.0, 4.2, hz - 0.5), Vector3(0.8, 0.8, 0.06), BLUE)
	k.box(Vector3(hx - 1.15, 4.2, hz - 0.43), Vector3(0.12, 0.55, 0.02), Color(0.95, 0.95, 0.95))
	k.box(Vector3(hx - 0.92, 4.45, hz - 0.43), Vector3(0.18, 0.12, 0.02), Color(0.95, 0.95, 0.95))


## Patinoire en plein air : glace, bandes en bois, poteaux et guirlandes, cabane de location des patins.
static func _rink(k: MeshKit, b: Building, wood: Color) -> void:
	var hx: float = b.w * 0.5
	var hz: float = b.d * 0.5
	k.box(Vector3(0.0, 0.2, 0.0), Vector3(hx + 1.5, 0.2, hz + 1.5), STONE * 0.9)
	k.box(Vector3(0.0, 0.45, 0.0), Vector3(hx, 0.05, hz), ICE)
	# Bandes.
	for sz: float in [-hz, hz]:
		k.box(Vector3(0.0, 0.85, sz), Vector3(hx, 0.4, 0.12), wood)
		k.box(Vector3(0.0, 1.3, sz), Vector3(hx, 0.05, 0.16), RED)
	for sx: float in [-hx, hx]:
		k.box(Vector3(sx, 0.85, 0.0), Vector3(0.12, 0.4, hz), wood)
		k.box(Vector3(sx, 1.3, 0.0), Vector3(0.16, 0.05, hz), RED)
	# Poteaux et guirlandes (points lumineux le long d'une chaînette).
	var posts: Array[Vector3] = []
	for i: int in 4:
		var px: float = -hx + b.w * float(i) / 3.0
		posts.append(Vector3(px, 0.0, -hz - 0.8))
		posts.append(Vector3(px, 0.0, hz + 0.8))
	for p: Vector3 in posts:
		k.box(p + Vector3(0.0, 2.6, 0.0), Vector3(0.1, 2.6, 0.1), WOOD_DARK)
		k.box(p + Vector3(0.0, 5.25, 0.0), Vector3(0.22, 0.08, 0.22), SNOW, MeshKit.KIND_SNOW)
	for row: int in 2:
		for i2: int in 3:
			var a: Vector3 = posts[i2 * 2 + row] + Vector3(0.0, 5.0, 0.0)
			var c: Vector3 = posts[(i2 + 1) * 2 + row] + Vector3(0.0, 5.0, 0.0)
			for j: int in 7:
				var t: float = float(j + 1) / 8.0
				var pt: Vector3 = a.lerp(c, t) - Vector3(0.0, sin(t * PI) * 0.9, 0.0)
				k.box(pt, Vector3(0.14, 0.14, 0.14), LIGHT, MeshKit.KIND_GLOW)
	# Guirlandes en travers (de part et d'autre de la glace).
	for i3: int in [1, 2]:
		var a2: Vector3 = posts[i3 * 2] + Vector3(0.0, 5.0, 0.0)
		var c2: Vector3 = posts[i3 * 2 + 1] + Vector3(0.0, 5.0, 0.0)
		for j2: int in 9:
			var t2: float = float(j2 + 1) / 10.0
			k.box(a2.lerp(c2, t2) - Vector3(0.0, sin(t2 * PI) * 1.4, 0.0), Vector3(0.13, 0.13, 0.13), LIGHT, MeshKit.KIND_GLOW)
	# Cabane des patins.
	var cx: float = hx + 4.5
	k.box(Vector3(cx, 0.4, 0.0), Vector3(3.0, 0.4, 3.6), STONE)
	k.box(Vector3(cx, 2.0, 0.0), Vector3(2.8, 1.2, 3.4), wood)
	k.box(Vector3(cx - 2.82, 2.0, 0.0), Vector3(0.03, 0.6, 1.6), GLASS, MeshKit.KIND_GLOW)
	var m: MeshKit = k
	m.xform = Transform3D(Basis(), Vector3(cx, 0.0, 0.0))
	_gable_roof(m, 2.8, 3.4, 3.2, 26.0, 0.6, wood * 0.9)
	m.xform = Transform3D.IDENTITY


## Spa : bâtiment bas à grandes baies, bardage bois, toit plat enneigé, bassin extérieur.
static func _spa(k: MeshKit, b: Building, wood: Color) -> void:
	var hx: float = b.w * 0.5
	var hz: float = b.d * 0.5
	var h: float = 3.4 * float(maxi(1, b.floors))
	k.box(Vector3(0.0, 0.6, 0.0), Vector3(hx, 0.6, hz), STONE)
	k.box(Vector3(0.0, 1.2 + h * 0.5, 0.0), Vector3(hx, h * 0.5, hz), wood)
	for f: int in maxi(1, b.floors):
		var y: float = 1.2 + 3.4 * float(f) + 1.7
		k.box(Vector3(0.0, y, hz + 0.03), Vector3(hx * 0.8, 1.1, 0.04), GLASS, MeshKit.KIND_GLOW)
		for i: int in 6:
			k.box(Vector3(-hx * 0.8 + hx * 1.6 * float(i) / 5.0, y, hz + 0.08), Vector3(0.08, 1.15, 0.05), WOOD_DARK)
	_flat_roof(k, hx, hz, 1.2 + h, 0.9)
	# Bassin extérieur fumant, plage de pierre.
	k.box(Vector3(0.0, 0.25, hz + 5.5), Vector3(hx * 0.75, 0.25, 4.0), STONE * 1.05)
	k.box(Vector3(0.0, 0.52, hz + 5.5), Vector3(hx * 0.6, 0.03, 2.8), WATER, MeshKit.KIND_GLOW)
	for i2: int in 4:
		k.box(Vector3(-hx * 0.5 + float(i2) * hx * 0.33, 0.62, hz + 8.8), Vector3(0.5, 0.1, 0.9), Color(0.93, 0.92, 0.88))


## Petite boutique (location de skis) : rez-de-chaussée vitré, étage bois, râteliers de skis colorés.
static func _shop(k: MeshKit, b: Building, wood: Color, skis: bool) -> void:
	var hx: float = b.w * 0.5
	var hz: float = b.d * 0.5
	k.box(Vector3(0.0, 1.8, 0.0), Vector3(hx, 1.8, hz), STONE)
	k.box(Vector3(0.0, 1.8, hz + 0.03), Vector3(hx * 0.8, 1.2, 0.04), GLASS, MeshKit.KIND_GLOW)
	k.box(Vector3(0.0, 4.9, 0.0), Vector3(hx, 1.3, hz), wood)
	for i: int in 3:
		k.box(Vector3(-hx * 0.6 + hx * 0.6 * float(i), 4.9, hz + 0.03), Vector3(0.6, 0.6, 0.04), GLASS, MeshKit.KIND_GLOW)
	# Enseigne.
	k.box(Vector3(0.0, 3.4, hz + 0.25), Vector3(hx * 0.55, 0.3, 0.06), RED if skis else BLUE)
	_gable_roof(k, hx, hz, 6.2, 22.0, 1.1, wood * 0.9)
	if skis:
		var cols: Array[Color] = [RED, BLUE, Color(0.95, 0.75, 0.15), Color(0.2, 0.6, 0.3), Color(0.95, 0.95, 0.95)]
		for i2: int in 10:
			var x: float = -hx + 0.8 + float(i2) * 0.55
			k.box(Vector3(x, 0.95, hz + 1.3), Vector3(0.05, 0.85, 0.04), cols[i2 % cols.size()])
		k.box(Vector3(-hx + 3.3, 1.2, hz + 1.25), Vector3(2.8, 0.05, 0.08), WOOD_DARK)


## Établissement en chalet (bar, restaurant d'altitude, boulangerie) avec terrasse et parasols.
static func _chalet_venue(k: MeshKit, b: Building, wood: Color, standing: float) -> void:
	var rng: SimRng = SimRng.new(b.style_seed + 11)
	var c: Chalet = Chalet.random(rng, 1 if b.floors <= 1 else 2)
	c.width = b.w * 0.75
	c.depth = b.d
	c.floors = maxi(1, b.floors)
	c.wood = wood
	c.foundation = 3.0
	c.balcony = b.kind != "venue_boulangerie"
	c.overhang_eave = c.width * 0.12
	c.overhang_gable = c.width * 0.15
	c.emit(k, Transform3D.IDENTITY)
	var hz: float = b.d * 0.5
	var hx: float = b.w * 0.5
	if b.kind == "venue_boulangerie":
		# Vitrine éclairée et auvent rayé.
		k.box(Vector3(0.0, 1.4, hz + 0.05), Vector3(c.width * 0.35, 0.9, 0.05), GLASS, MeshKit.KIND_GLOW)
		for i: int in 6:
			k.box(Vector3(-c.width * 0.35 + c.width * 0.7 * (float(i) + 0.5) / 6.0, 2.65, hz + 0.7), Vector3(c.width * 0.058, 0.06, 0.7),
				RED if i % 2 == 0 else Color(0.95, 0.93, 0.88))
		return
	# Terrasse en bois devant (+Z), tables et parasols.
	var tz: float = hz + 4.5
	k.box(Vector3(0.0, 0.35, tz), Vector3(hx, 0.35, 4.0), WOOD_DARK * 1.2)
	for sx: float in [-hx, hx]:
		k.box(Vector3(sx, 1.1, tz), Vector3(0.08, 0.4, 4.0), wood)
	k.box(Vector3(0.0, 1.1, tz + 4.0), Vector3(hx, 0.4, 0.08), wood)
	var n: int = 3 if hx < 9.0 else 4
	for i2: int in n:
		var x: float = -hx + b.w * (float(i2) + 0.5) / float(n)
		k.box(Vector3(x, 1.05, tz), Vector3(0.6, 0.04, 0.6), wood * 0.8)
		k.box(Vector3(x, 2.0, tz), Vector3(0.05, 1.3, 0.05), WOOD_DARK)
		var col: Color = RED if (i2 + b.id) % 2 == 0 else Color(0.93, 0.91, 0.86)
		var top: Vector3 = Vector3(x, 3.5, tz)
		for q: int in 4:
			var a: float = float(q) * PI * 0.5
			var p1: Vector3 = Vector3(x + cos(a) * 1.4, 2.9, tz + sin(a) * 1.4)
			var p2: Vector3 = Vector3(x + cos(a + PI * 0.5) * 1.4, 2.9, tz + sin(a + PI * 0.5) * 1.4)
			k.tri(top, p1, p2, col, MeshKit.KIND_PLAIN, Vector3.UP)
	if b.kind == "venue_bar" or standing >= 4.0:
		# Guirlande au-dessus de la terrasse.
		for j: int in 10:
			var t: float = float(j) / 9.0
			k.box(Vector3(-hx + b.w * t, 3.9 - sin(t * PI) * 0.6, tz + 3.9), Vector3(0.12, 0.12, 0.12), LIGHT, MeshKit.KIND_GLOW)
