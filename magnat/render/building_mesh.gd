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
## Crépis des immeubles modestes : gris beige, jaune pâle, saumon passé.
const MODEST_PLASTERS: Array[Color] = [Color(0.80, 0.77, 0.71), Color(0.86, 0.81, 0.64), Color(0.82, 0.68, 0.58)]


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
		scaffold(k, b)
	return k.commit()


static func _weathered(c: Color, wear: float) -> Color:
	var grey: float = (c.r + c.g + c.b) / 3.0
	var g: Color = Color(grey, grey, grey * 0.98)
	var out: Color = c.lerp(g, wear * 0.75) * (1.0 - wear * 0.22)
	out.a = 1.0
	return out


static func _chalet(k: MeshKit, b: Building, standing: float, wear: float) -> void:
	var c: Chalet = chalet_for(b, standing, wear)
	c.emit(k, Transform3D.IDENTITY)
	if c.width >= 12.5:
		Chalet.dormer_x(k, c, 1.0, c.depth * 0.12)
		if b.kind != "ferme":
			Chalet.dormer_x(k, c, -1.0, c.depth * 0.22)
	_chalet_extras(k, b, c, standing)


## Paramètres du chalet d'un bâtiment (même tirage à chaque appel : forme, cheminée, couleurs).
static func chalet_for(b: Building, standing: float, wear: float) -> Chalet:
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
	c.standing = clampi(int(round(standing)), 1, 5)
	var prestige: bool = b.kind == "chalet_luxe" or standing >= 4.5
	if b.kind == "ferme":
		c.style = 0
		c.lights = false
	elif standing < 2.5:
		c.style = mini(c.style, 1)
		c.lights = false
	elif prestige:
		c.lights = true
		if c.style == 1:
			c.plaster = Chalet.PLASTERS[2]
	var wood: Color = c.wood
	if b.kind == "ferme":
		wood = WOOD_GREY.lerp(c.wood, clampf((standing - 1.0) / 3.0, 0.0, 1.0))
	elif prestige:
		wood = c.wood.lerp(Chalet.WOODS[2], 0.5)
	c.plaster = _weathered(c.plaster, wear * 0.8)
	c.wood = _weathered(wood, wear)
	c.shutter = _weathered(c.shutter, wear)
	c.foundation = 3.0
	return c


## Points de sortie des fumées (repère local du bâtiment) : cheminée des chalets, souches des immeubles.
static func chimney_points(b: Building, standing: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	match b.kind:
		"chalet", "chalet_luxe", "ferme":
			var c: Chalet = chalet_for(b, standing, 0.0)
			out.append(Vector3(c.chimney_x * c.width * 0.5, c.ridge_h() + 2.4, -c.depth * 0.18))
		"immeuble", "residence", "hotel":
			var tier: int = 0 if standing < 2.5 else (1 if standing < 4.0 else 2)
			if b.kind == "hotel":
				tier = maxi(tier, 1)
			for cp: Vector3 in _block_chimneys(b, tier):
				out.append(cp + Vector3(0.0, 0.9, 0.0))
	return out


## Souches de cheminée d'un immeuble (sommet, repère local) : sur le pan arrière, près du faîtage.
static func _block_chimneys(b: Building, tier: int) -> Array[Vector3]:
	var hx: float = b.w * 0.5
	var hz: float = b.d * 0.5
	var top: float = 3.8 + 3.0 * float(maxi(0, b.floors - 1))
	var tp: float = tan(deg_to_rad(24.0 if tier > 0 else 20.0))
	var ridge: float = top + hz * tp
	var z: float = -hz * 0.3
	var out: Array[Vector3] = []
	for sx: float in [-0.55, 0.5]:
		out.append(Vector3(sx * hx, ridge - absf(z) * tp + 2.2, z))
	return out


static func _chalet_extras(k: MeshKit, b: Building, c: Chalet, standing: float) -> void:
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


## Immeuble ou résidence, décliné par standing :
##   modeste (1-2) : crépi uni, volets roulants, garde-corps métalliques, soubassement enduit ;
##   confort (3)   : soubassement en pierre, crépi coloré, dernier niveau en bois, volets peints, balcons bois ;
##   prestige (4-5): pierre, bois sombre, grandes baies, balcons ouvragés, guirlandes, pignon vitré.
static func _block(k: MeshKit, b: Building, floors: int, standing: float, wear: float, roof: bool, hotel: bool) -> void:
	var w: float = b.w
	var d: float = b.d
	var hx: float = w * 0.5
	var hz: float = d * 0.5
	var base_h: float = 3.8
	var fh: float = 3.0
	var top: float = base_h + fh * float(maxi(0, floors - 1))
	var tier: int = 0 if standing < 2.5 else (1 if standing < 4.0 else 2)
	if hotel:
		tier = maxi(tier, 1)
	var key: int = b.style_seed
	var plaster: Color
	var wood: Color
	var wood_from: float = top
	match tier:
		0:
			plaster = MODEST_PLASTERS[(b.facade + key) % MODEST_PLASTERS.size()]
			wood = WOOD
		1:
			plaster = Chalet.PLASTERS[(b.facade * 3 + key) % Chalet.PLASTERS.size()]
			wood = Chalet.WOODS[(b.facade + key) % 2]
			if b.facade % 2 == 0:
				wood_from = base_h + fh * float(maxi(1, floors - 2))
		_:
			plaster = Chalet.PLASTERS[2] if (b.facade + key) % 3 != 0 else Chalet.PLASTERS[0]
			wood = Chalet.WOODS[2]
			wood_from = base_h + fh * float(maxi(1, floors - 3))
	if hotel:
		plaster = Chalet.PLASTERS[1] if b.facade % 2 == 0 else Chalet.PLASTERS[2]
	plaster = _weathered(plaster, wear)
	wood = _weathered(wood, wear)
	var stone: Color = _weathered(STONE, wear * 0.5)
	var shutter: Color = _weathered(Chalet.SHUTTERS[(key + b.facade) % Chalet.SHUTTERS.size()], wear)
	var trim: Color = _weathered(Color(0.95, 0.93, 0.88), wear)
	# Fondations (rattrapent la pente) et rez-de-chaussée.
	k.box(Vector3(0.0, base_h * 0.5 - 1.5, 0.0), Vector3(hx + 0.2, base_h * 0.5 + 1.5, hz + 0.2), stone if tier > 0 else plaster * 0.8)
	if tier > 0:
		_stones(k, hx + 0.2, hz + 0.2, -0.6, base_h - 0.15, key)
	# Étages : corps en crépi puis en bois.
	if floors > 1:
		if wood_from > base_h + 0.1:
			k.box(Vector3(0.0, (base_h + wood_from) * 0.5, 0.0), Vector3(hx, (wood_from - base_h) * 0.5, hz), plaster, MeshKit.KIND_PLAIN, true)
		if wood_from < top - 0.1:
			k.box(Vector3(0.0, (wood_from + top) * 0.5, 0.0), Vector3(hx, (top - wood_from) * 0.5, hz), wood, MeshKit.KIND_PLAIN, true)
			# Bandeaux de planches (rythme horizontal) et lisse sombre à la jonction.
			var y: float = wood_from + 0.45
			while y < top - 0.2:
				for wl: Array in _walls(hx, hz):
					k.wall_rect(wl[0], wl[1], wl[2], 0.0, y, wl[3], y + 0.06, 0.02, wood * 0.8)
				y += 0.72
			for wl2: Array in _walls(hx, hz):
				k.wall_rect(wl2[0], wl2[1], wl2[2], -0.05, wood_from - 0.1, wl2[3] + 0.05, wood_from + 0.1, 0.05, WOOD_DARK)
		# Chaînes d'angle claires sur le crépi (confort et prestige).
		if tier > 0 and wood_from > base_h + 0.5:
			for wl3: Array in _walls(hx, hz):
				var qy: float = base_h + 0.2
				var qi: int = 0
				while qy < wood_from - 0.5:
					var qw: float = 0.7 if qi % 2 == 0 else 0.45
					k.wall_rect(wl3[0], wl3[1], wl3[2], 0.0, qy, qw, qy + 0.5, 0.02, trim * 0.92)
					k.wall_rect(wl3[0], wl3[1], wl3[2], float(wl3[3]) - qw, qy, wl3[3], qy + 0.5, 0.02, trim * 0.92)
					qy += 0.56
					qi += 1
	# Corniche entre rez-de-chaussée et étages.
	k.box(Vector3(0.0, base_h, 0.0), Vector3(hx + 0.35, 0.14, hz + 0.35), STONE_DARK if tier > 0 else plaster * 0.7)
	# Rez-de-chaussée : vitrines (commerces) en façade avant, guirlandes au Front de neige.
	var festive: bool = b.district == "front" or hotel or tier == 2
	var shops: int = maxi(1, int(w / 8.0))
	for i: int in shops:
		var cx: float = -hx + w * (float(i) + 0.5) / float(shops)
		var sw: float = minf(5.6, w / float(shops) - 1.4)
		k.box(Vector3(cx, 1.55, hz + 0.22), Vector3(sw * 0.5 + 0.18, 1.38, 0.06), WOOD_DARK)
		k.box(Vector3(cx, 1.5, hz + 0.27), Vector3(sw * 0.5, 1.2, 0.05), GLASS, MeshKit.KIND_GLOW)
		k.box(Vector3(cx, 1.5, hz + 0.33), Vector3(0.05, 1.2, 0.03), WOOD_DARK)
		var awning: Color = RED if hotel or (i + b.facade) % 3 == 0 else (Color(0.18, 0.27, 0.36) if (i + key) % 2 == 0 else Color(0.20, 0.33, 0.26))
		var a0: Vector3 = Vector3(cx - sw * 0.5 - 0.2, 3.25, hz + 0.25)
		var a1: Vector3 = Vector3(cx + sw * 0.5 + 0.2, 3.25, hz + 0.25)
		var a2: Vector3 = Vector3(cx + sw * 0.5 + 0.2, 2.75, hz + 1.3)
		var a3: Vector3 = Vector3(cx - sw * 0.5 - 0.2, 2.75, hz + 1.3)
		k.quad(a0, a1, a2, a3, awning, MeshKit.KIND_PLAIN, Vector3(0, 1, 1))
		# Rayures claires du store et lambrequin.
		var ns: int = int(sw / 0.9)
		for si: int in ns:
			if si % 2 == 1:
				var t0: float = float(si) / float(ns)
				var t1: float = float(si + 1) / float(ns)
				k.quad(a0.lerp(a1, t0) + Vector3(0, 0.01, 0.01), a0.lerp(a1, t1) + Vector3(0, 0.01, 0.01), a3.lerp(a2, t1) + Vector3(0, 0.01, 0.01), a3.lerp(a2, t0) + Vector3(0, 0.01, 0.01), Color(0.94, 0.91, 0.84), MeshKit.KIND_PLAIN, Vector3(0, 1, 1))
		k.quad(a3, a2, a2 - Vector3(0, 0.3, 0), a3 - Vector3(0, 0.3, 0), awning * 0.85, MeshKit.KIND_PLAIN, Vector3.BACK)
		if festive:
			_garland(k, a3 + Vector3(0, -0.32, 0.03), a2 + Vector3(0, -0.32, 0.03), 0.25, Vector3.BACK)
	# Fenêtres et balcons des étages.
	var lit_key: int = key
	var walls: Array[Array] = _walls(hx, hz)
	for f: int in range(1, floors):
		var v0: float = base_h + fh * float(f - 1) + (0.75 if tier < 2 else 0.35)
		var on_wood: bool = v0 + 0.5 > wood_from
		var wh: float = 1.5 if tier < 2 else 2.2
		for wi: int in walls.size():
			var wl4: Array = walls[wi]
			var length: float = wl4[3]
			var n_win: int = maxi(2, int(round(length / 3.4))) if wi % 2 == 0 else maxi(1, int(round(length / 5.0)))
			for i2: int in n_win:
				var uc: float = length * (float(i2) + 0.5) / float(n_win)
				lit_key += 1
				var glow: bool = float(SimRng.hash2(lit_key, f, 77)) / 4294967295.0 > 0.15 + wear * 0.5
				var ww: float = 1.05 if tier == 0 else (1.15 if tier == 1 else 1.55)
				_bwin(k, wl4[0], wl4[1], wl4[2], uc, v0, ww, wh, tier, on_wood, glow, shutter, trim)
		# Balcon filant côté façade avant (et arrière en prestige).
		var by: float = base_h + fh * float(f - 1) + 0.1
		for zs: float in ([1.0, -1.0] if tier == 2 else [1.0]):
			k.xform = Transform3D(Basis(Vector3.UP, 0.0 if zs > 0.0 else PI), Vector3.ZERO)
			_balcony(k, hx - 0.6, hz, by, tier, wood, festive and zs > 0.0)
			k.xform = Transform3D.IDENTITY
	if roof:
		var pitch: float = deg_to_rad(24.0 if tier > 0 else 20.0)
		var over: float = 1.4 if tier > 0 else 0.9
		var ridge: float = top + hz * tan(pitch)
		var rive: Color = _weathered(wood * 0.8 if tier > 0 else Color(0.40, 0.36, 0.33), wear)
		k.xform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
		Chalet.snow_roof(k, hz + over, hx + over * 0.8, ridge, tan(pitch), 0.35, 0.95 if tier > 0 else 0.8, _weathered(ROOF, wear * 0.4), key, rive, festive)
		k.xform = Transform3D.IDENTITY
		_gables(k, hx, hz, top, ridge, pitch, tier, wood, key)
		# Chiens-assis sur le pan avant (un par travée de 5 m) et souches de cheminée sur le pan arrière.
		var nd: int = maxi(1, int(w / 5.5))
		for di: int in nd:
			var dx: float = -hx + w * (float(di) + 0.5) / float(nd)
			Chalet.dormer(k, Transform3D.IDENTITY, dx, hz * 0.55, ridge + 0.35, tan(pitch), 0.95 if tier > 0 else 0.8, wood if tier > 0 else rive, true)
		for cp: Vector3 in _block_chimneys(b, tier):
			var base_y: float = ridge - absf(cp.z) * tan(pitch) - 0.6
			k.box(Vector3(cp.x, (base_y + cp.y) * 0.5, cp.z), Vector3(0.55, (cp.y - base_y) * 0.5, 0.42), stone if tier > 0 else plaster * 0.9, MeshKit.KIND_PLAIN, true)
			k.box(Vector3(cp.x, cp.y + 0.06, cp.z), Vector3(0.68, 0.08, 0.55), STONE_DARK)
			k.box(Vector3(cp.x, cp.y + 0.2, cp.z), Vector3(0.72, 0.1, 0.6), SNOW, MeshKit.KIND_SNOW)
	if hotel:
		# Enseigne laiton, lanternes et drapeaux.
		k.box(Vector3(0.0, base_h + 0.5, hz + 0.5), Vector3(4.5, 0.45, 0.08), BRASS)
		k.box(Vector3(0.0, base_h + 0.5, hz + 0.56), Vector3(4.2, 0.3, 0.04), WOOD_DARK)
		for fx: float in [-hx + 1.0, hx - 1.0]:
			k.box(Vector3(fx, 4.5, hz + 2.5), Vector3(0.06, 4.5, 0.06), STEEL)
			k.box(Vector3(fx + 0.7, 8.2, hz + 2.5), Vector3(0.7, 0.45, 0.02), RED)
	if tier == 2 or hotel:
		for lx: float in [-hx + 0.6, hx - 0.6]:
			k.box(Vector3(lx, 2.6, hz + 0.45), Vector3(0.16, 0.24, 0.16), GLASS, MeshKit.KIND_GLOW)
			k.box(Vector3(lx, 2.92, hz + 0.45), Vector3(0.22, 0.06, 0.22), BRASS)


## Murs d'un parallélépipède : (origine, direction, normale, longueur) avant, droite, arrière, gauche.
static func _walls(hx: float, hz: float) -> Array[Array]:
	return [
		[Vector3(-hx, 0, hz), Vector3.RIGHT, Vector3.BACK, hx * 2.0],
		[Vector3(hx, 0, hz), Vector3.FORWARD, Vector3.RIGHT, hz * 2.0],
		[Vector3(hx, 0, -hz), Vector3.LEFT, Vector3.FORWARD, hx * 2.0],
		[Vector3(-hx, 0, -hz), Vector3.BACK, Vector3.LEFT, hz * 2.0],
	]


## Appareillage de pierres (moellons) sur les quatre faces d'un soubassement.
static func _stones(k: MeshKit, hx: float, hz: float, y0: float, y1: float, key: int) -> void:
	var n: int = key
	for wl: Array in _walls(hx, hz):
		var length: float = wl[3]
		var y: float = y0
		var row: int = 0
		while y < y1 - 0.05:
			var ya: float = minf(y + 0.62, y1)
			var u: float = -0.6 if row % 2 == 1 else 0.0
			while u < length:
				n += 1
				var hsh: float = float(SimRng.hash2(n, key, 41)) / 4294967295.0
				var u1: float = minf(u + 1.0 + hsh * 0.9, length)
				var col: Color = MeshKit.jitter(STONE, n, 0.1)
				if hsh < 0.2:
					col = col.lerp(Color(0.64, 0.56, 0.46), 0.45)
				k.wall_rect(wl[0], wl[1], wl[2], maxf(u, 0.0) + 0.03, y + 0.03, u1 - 0.03, ya - 0.03, 0.015, col)
				u = u1
			y = ya
			row += 1


## Fenêtre d'immeuble selon le standing.
static func _bwin(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, uc: float, v0: float, w: float, h: float, tier: int, on_wood: bool, glow: bool, shutter: Color, trim: Color) -> void:
	var u0: float = uc - w * 0.5
	var u1: float = uc + w * 0.5
	var glass: Color = GLASS if glow else GLASS_DARK
	var gk: float = MeshKit.KIND_GLOW if glow else MeshKit.KIND_PLAIN
	if tier == 0:
		k.wall_rect(o, r, n, u0 - 0.1, v0 - 0.1, u1 + 0.1, v0 + h + 0.35, 0.03, Color(0.86, 0.85, 0.82))
		k.wall_rect(o, r, n, u0, v0, u1, v0 + h, 0.05, glass, gk)
		k.wall_rect(o, r, n, u0, v0 + h, u1, v0 + h + 0.28, 0.06, Color(0.55, 0.55, 0.54))
		k.wall_rect(o, r, n, uc - 0.03, v0, uc + 0.03, v0 + h, 0.07, Color(0.86, 0.85, 0.82))
		return
	if not on_wood:
		k.wall_rect(o, r, n, u0 - 0.22, v0 - 0.22, u1 + 0.22, v0 + h + 0.22, 0.03, trim)
	k.wall_rect(o, r, n, u0 - 0.08, v0 - 0.08, u1 + 0.08, v0 + h + 0.08, 0.05, WOOD_DARK)
	k.wall_rect(o, r, n, u0, v0, u1, v0 + h, 0.07, glass, gk)
	k.wall_rect(o, r, n, uc - 0.04, v0, uc + 0.04, v0 + h, 0.09, WOOD_DARK)
	k.wall_rect(o, r, n, u0, v0 + h * 0.62 - 0.04, u1, v0 + h * 0.62 + 0.04, 0.09, WOOD_DARK)
	if tier == 1 or not on_wood:
		var sw: float = w * 0.5 + 0.04
		var g: float = 0.24 if not on_wood else 0.12
		k.wall_rect(o, r, n, u0 - g - sw, v0 - 0.08, u0 - g, v0 + h + 0.08, 0.05, shutter)
		k.wall_rect(o, r, n, u1 + g, v0 - 0.08, u1 + g + sw, v0 + h + 0.08, 0.05, shutter * 0.92)
		var bar: Color = shutter * 0.72
		bar.a = 1.0
		k.wall_rect(o, r, n, u0 - g - sw, v0 + h * 0.5, u0 - g, v0 + h * 0.5 + 0.07, 0.07, bar)
		k.wall_rect(o, r, n, u1 + g, v0 + h * 0.5, u1 + g + sw, v0 + h * 0.5 + 0.07, 0.07, bar)


## Balcon filant (repère courant : façade vers +Z) : dalle, garde-corps selon le standing, neige, guirlande.
static func _balcony(k: MeshKit, hw: float, hz: float, by: float, tier: int, wood: Color, garland: bool) -> void:
	var depth: float = 1.5
	var zf: float = hz + depth
	k.box(Vector3(0.0, by, hz + depth * 0.5), Vector3(hw, 0.12, depth * 0.5), WOOD_DARK if tier > 0 else Color(0.78, 0.77, 0.74), MeshKit.KIND_PLAIN, false)
	var rail_h: float = 1.0
	if tier == 0:
		# Garde-corps métallique : lisse haute, lisse basse, barreaux espacés.
		k.wall_rect(Vector3(-hw, by, zf), Vector3.RIGHT, Vector3.BACK, 0.0, 0.95, hw * 2.0, 1.05, 0.0, Color(0.36, 0.38, 0.40))
		k.wall_rect(Vector3(-hw, by, zf), Vector3.RIGHT, Vector3.BACK, 0.0, 0.15, hw * 2.0, 0.22, 0.0, Color(0.36, 0.38, 0.40))
		var x: float = 0.0
		while x < hw * 2.0:
			k.wall_rect(Vector3(-hw, by, zf), Vector3.RIGHT, Vector3.BACK, x, 0.15, x + 0.05, 1.0, 0.0, Color(0.40, 0.42, 0.44))
			x += 0.6
	else:
		# Garde-corps en planches découpées (bande pleine + jours sombres), plus ouvragé en prestige.
		var pc: Color = wood * 0.95
		pc.a = 1.0
		k.wall_rect(Vector3(-hw, by, zf), Vector3.RIGHT, Vector3.BACK, 0.0, 0.1, hw * 2.0, rail_h, 0.0, pc)
		k.wall_rect(Vector3(hw, by, zf), Vector3.LEFT, Vector3.FORWARD, 0.0, 0.1, hw * 2.0, rail_h, 0.0, pc * 0.7)
		var step: float = 0.5 if tier == 1 else 0.36
		var x2: float = step * 0.5
		var i: int = 0
		while x2 < hw * 2.0 - 0.1:
			if tier == 1:
				k.wall_rect(Vector3(-hw, by, zf), Vector3.RIGHT, Vector3.BACK, x2 - 0.03, 0.2, x2 + 0.03, rail_h - 0.1, 0.01, WOOD_DARK)
			else:
				# Découpe en losange (motif alpin).
				var c: Vector3 = Vector3(-hw + x2, by + rail_h * 0.55, zf + 0.01)
				k.quad(c + Vector3(0, -0.22, 0), c + Vector3(0.09, 0, 0), c + Vector3(0, 0.22, 0), c + Vector3(-0.09, 0, 0), WOOD_DARK * 0.8, MeshKit.KIND_PLAIN, Vector3.BACK)
			x2 += step
			i += 1
	for sx: float in [-hw, hw]:
		k.quad(Vector3(sx, by, hz), Vector3(sx, by, zf), Vector3(sx, by + rail_h, zf), Vector3(sx, by + rail_h, hz), WOOD_DARK if tier > 0 else Color(0.40, 0.42, 0.44), MeshKit.KIND_PLAIN, Vector3(signf(sx), 0, 0))
	k.box(Vector3(0.0, by + rail_h + 0.05, zf), Vector3(hw + 0.05, 0.05, 0.08), WOOD_DARK if tier > 0 else Color(0.36, 0.38, 0.40))
	k.box(Vector3(0.0, by + rail_h + 0.15, zf), Vector3(hw, 0.06, 0.1), SNOW, MeshKit.KIND_SNOW)
	if garland:
		_garland(k, Vector3(-hw, by + rail_h - 0.05, zf + 0.12), Vector3(hw, by + rail_h - 0.05, zf + 0.12), 0.3, Vector3.BACK)


## Guirlande d'ampoules en festons entre deux points (petits carrés émissifs face à `n`).
static func _garland(k: MeshKit, a: Vector3, b: Vector3, sag: float, n: Vector3) -> void:
	var length: float = a.distance_to(b)
	var count: int = maxi(2, int(length / 0.42))
	var span: float = 1.8
	var side: Vector3 = (b - a).normalized()
	for i: int in count + 1:
		var t: float = float(i) / float(count)
		var p: Vector3 = a.lerp(b, t)
		var tt: float = fposmod(t * length, span) / span
		p.y -= sin(tt * PI) * sag
		var s: Vector3 = side * 0.07
		k.quad(p - s - Vector3(0, 0.07, 0), p + s - Vector3(0, 0.07, 0), p + s + Vector3(0, 0.07, 0), p - s + Vector3(0, 0.07, 0), GLASS, MeshKit.KIND_GLOW, n)


## Pignons (faîtage selon X) : bois, fenêtre ou grande verrière triangulaire en prestige ; cheminées ; lucarne.
static func _gables(k: MeshKit, hx: float, hz: float, eave: float, ridge: float, pitch: float, tier: int, wood: Color, key: int) -> void:
	for sx: float in [-hx, hx]:
		var s: float = signf(sx)
		var out: Vector3 = Vector3(s, 0.0, 0.0)
		k.tri(Vector3(sx, eave, -hz), Vector3(sx, eave, hz), Vector3(sx, ridge, 0.0), wood * 0.92, MeshKit.KIND_PLAIN, out)
		var x: float = sx + s * 0.05
		if tier == 2:
			var gy: float = eave + 0.4
			var gh: float = (ridge - gy) * 0.8
			var gw: float = gh / tan(pitch) * 0.9
			k.tri(Vector3(x, gy - 0.15, -gw - 0.2), Vector3(x, gy - 0.15, gw + 0.2), Vector3(x, gy + gh + 0.15, 0.0), WOOD_DARK, MeshKit.KIND_PLAIN, out)
			k.tri(Vector3(x + s * 0.03, gy, -gw), Vector3(x + s * 0.03, gy, gw), Vector3(x + s * 0.03, gy + gh, 0.0), GLASS, MeshKit.KIND_GLOW, out)
			for zz: float in [-gw * 0.5, 0.0, gw * 0.5]:
				var hh: float = gh * (1.0 - absf(zz) / gw)
				k.quad(Vector3(x + s * 0.06, gy, zz - 0.05), Vector3(x + s * 0.06, gy, zz + 0.05), Vector3(x + s * 0.06, gy + hh, zz + 0.05), Vector3(x + s * 0.06, gy + hh, zz - 0.05), WOOD_DARK, MeshKit.KIND_PLAIN, out)
		else:
			var wy: float = eave + (ridge - eave) * 0.3
			k.quad(Vector3(x, wy - 0.7, -0.75), Vector3(x, wy - 0.7, 0.75), Vector3(x, wy + 0.7, 0.75), Vector3(x, wy + 0.7, -0.75), WOOD_DARK, MeshKit.KIND_PLAIN, out)
			k.quad(Vector3(x + s * 0.03, wy - 0.55, -0.6), Vector3(x + s * 0.03, wy - 0.55, 0.6), Vector3(x + s * 0.03, wy + 0.55, 0.6), Vector3(x + s * 0.03, wy + 0.55, -0.6), GLASS, MeshKit.KIND_GLOW, out)
	# Cheminées en pierre coiffées de neige.
	var tp: float = tan(pitch)
	var n: int = 2 if hx > 12.0 else 1
	for i: int in n:
		var cx: float = -hx * 0.5 + hx * float(i)
		var cz: float = -hz * 0.35
		var ry: float = ridge - absf(cz) * tp
		k.box(Vector3(cx, ry + 1.3, cz), Vector3(0.6, 1.8, 0.6), STONE)
		k.box(Vector3(cx, ry + 3.15, cz), Vector3(0.78, 0.08, 0.78), STONE_DARK)
		k.box(Vector3(cx, ry + 3.6, cz), Vector3(0.8, 0.07, 0.8), WOOD_DARK)
		k.box(Vector3(cx, ry + 3.78, cz), Vector3(0.86, 0.12, 0.86), SNOW, MeshKit.KIND_SNOW)
	if key % 3 == 0 or tier == 2:
		# Lucarnes en façade avant.
		var nl: int = 1 if hx < 12.0 else 2
		for li: int in nl:
			var lx: float = (hx * 0.3) if nl == 1 else (-hx * 0.35 + hx * 0.7 * float(li))
			var lz: float = hz * 0.45
			var ly: float = ridge - lz * tp
			k.box(Vector3(lx, ly + 0.2, lz), Vector3(1.0, 1.0, 1.0), wood * 0.85)
			k.box(Vector3(lx, ly + 0.15, lz + 1.02), Vector3(0.6, 0.55, 0.03), GLASS, MeshKit.KIND_GLOW)
			k.box(Vector3(lx, ly + 1.4, lz + 0.1), Vector3(1.25, 0.28, 1.25), SNOW, MeshKit.KIND_SNOW)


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


## Terrain en commercialisation : bureau de vente en bois, grand panneau du programme, fanions.
static func _sales_office(k: MeshKit, b: Building) -> void:
	var hz: float = b.d * 0.5
	k.box(Vector3(-3.0, 1.5, 0.0), Vector3(3.4, 1.5, 2.3), WOOD)
	k.box(Vector3(-3.0, 1.55, 2.33), Vector3(2.5, 1.0, 0.04), Color(1.0, 0.84, 0.55))
	k.box(Vector3(-3.0, 3.12, 0.1), Vector3(3.8, 0.12, 2.8), WOOD_DARK)
	k.box(Vector3(-3.0, 3.34, 0.1), Vector3(3.8, 0.14, 2.8), SNOW, MeshKit.KIND_SNOW)
	for sx: float in [2.6, 7.0]:
		k.box(Vector3(sx, 2.4, hz * 0.4), Vector3(0.1, 2.4, 0.1), WOOD_DARK)
	k.box(Vector3(4.8, 3.6, hz * 0.4 + 0.1), Vector3(2.7, 1.5, 0.07), Color(0.95, 0.94, 0.90))
	k.box(Vector3(4.8, 4.75, hz * 0.4 + 0.18), Vector3(2.7, 0.32, 0.04), RED)
	k.box(Vector3(4.3, 3.35, hz * 0.4 + 0.18), Vector3(1.1, 0.75, 0.03), Color(0.62, 0.45, 0.30))
	k.box(Vector3(6.2, 3.35, hz * 0.4 + 0.18), Vector3(0.5, 0.5, 0.03), Color(0.35, 0.48, 0.40))
	for i: int in 5:
		var fx: float = -b.w * 0.5 + b.w * float(i) / 4.0
		k.box(Vector3(fx, 2.2, hz + 1.0), Vector3(0.05, 2.2, 0.05), STEEL)
		k.box(Vector3(fx + 0.45, 3.9, hz + 1.0), Vector3(0.42, 0.4, 0.02), RED if i % 2 == 0 else Color(0.95, 0.93, 0.88))


static func _site(k: MeshKit, b: Building) -> void:
	if b.phase == "sale":
		_sales_office(k, b)
		return
	var p: Dictionary = Catalog.program(b.program)
	var town: bool = b.plot_area == 0   # chantier du Hameau : gabarit du projet lui-même
	var floors: int = b.floors if town else int(p["floors"])
	var built: int = clampi(int(ceil(b.progress() * float(floors + 1))), 1, floors)
	var w: float = 16.0
	var d: float = 12.0
	if town:
		w = b.w * 0.92
		d = b.d * 0.92
	elif String(p["kind"]).begins_with("chalet"):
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
	scaffold(k, tmp, y_top)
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


static func scaffold(k: MeshKit, b: Building, top: float = -1.0) -> void:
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
