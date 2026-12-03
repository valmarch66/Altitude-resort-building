class_name Chalet
extends RefCounted
## Générateur de chalet alpin procédural low-poly : soubassement en pierre, étage(s) en madriers
## couleur miel, toit à deux pans débordant couvert d'un épais coussin de neige, balcon ouvragé,
## cheminée, fenêtres chaudes émissives (genre KIND_GLOW, intensité réglée par le shader).
## Repère local : origine au niveau du plancher (sol fini), pignon principal face à +Z, faîtage selon Z.

const STONE: Color = Color(0.57, 0.54, 0.50)
const STONE_DARK: Color = Color(0.42, 0.40, 0.38)
const WOOD_DARK: Color = Color(0.30, 0.19, 0.12)
const WOOD_ROOF: Color = Color(0.36, 0.23, 0.15)
const SNOW: Color = Color(0.96, 0.955, 0.94)
const GLASS: Color = Color(1.0, 0.74, 0.42)
const PLANK_H: float = 0.36
const FLOOR_H: float = 2.7

var width: float = 10.0          ## largeur du pignon (X)
var depth: float = 12.0          ## profondeur (Z)
var base_h: float = 2.4          ## hauteur du soubassement en pierre
var floors: int = 1              ## étages en bois sous le toit
var pitch_deg: float = 24.0
var overhang_eave: float = 1.2
var overhang_gable: float = 1.6
var foundation: float = 1.0      ## profondeur de pierre sous le plancher (rattrape la pente)
var balcony: bool = true
var chimney_x: float = 0.25      ## position de la cheminée (fraction de la demi-largeur, signée)
var wood: Color = Color(0.68, 0.48, 0.31)
var shutter: Color = Color(0.44, 0.24, 0.18)
var seed_value: int = 1
var tri_count: int = 0


## Chalet aléatoire : 0 = petit mazot, 1 = chalet familial, 2 = grand chalet.
static func random(rng: SimRng, size_class: int = -1) -> Chalet:
	var c: Chalet = Chalet.new()
	var sc: int = size_class if size_class >= 0 else rng.range_int(0, 2)
	c.seed_value = int(rng.next_u32() & 0xFFFF)
	match sc:
		0:
			c.width = rng.range_float(7.0, 8.5)
			c.depth = rng.range_float(8.0, 9.5)
			c.floors = 1
			c.base_h = rng.range_float(1.6, 2.1)
			c.balcony = rng.next_float() < 0.4
		1:
			c.width = rng.range_float(9.5, 11.0)
			c.depth = rng.range_float(11.0, 13.0)
			c.floors = 1
			c.balcony = true
		_:
			c.width = rng.range_float(12.0, 13.5)
			c.depth = rng.range_float(13.0, 15.5)
			c.floors = 2
			c.balcony = true
	c.pitch_deg = rng.range_float(21.0, 27.0)
	c.overhang_eave = c.width * 0.12
	c.overhang_gable = c.width * 0.15
	c.chimney_x = rng.range_float(0.2, 0.5) * (1.0 if rng.next_float() < 0.5 else -1.0)
	var wood_k: float = rng.range_float(0.9, 1.08)
	c.wood = Color(0.68 * wood_k, 0.48 * wood_k, 0.31 * wood_k * rng.range_float(0.94, 1.04))
	var shutters: Array[Color] = [Color(0.44, 0.24, 0.18), Color(0.30, 0.34, 0.28), Color(0.52, 0.42, 0.30), Color(0.36, 0.22, 0.17)]
	c.shutter = shutters[rng.range_int(0, shutters.size() - 1)]
	return c


func eave_h() -> float:
	return base_h + FLOOR_H * floors


func ridge_h() -> float:
	return eave_h() + width * 0.5 * tan(deg_to_rad(pitch_deg))


## Emprise au sol (demi-tailles XZ, débords de toit compris).
func half_extent() -> Vector2:
	return Vector2(width * 0.5 + overhang_eave + 0.3, depth * 0.5 + overhang_gable + (1.6 if balcony else 0.3))


## Point devant la porte d'entrée (repère local).
func door_point() -> Vector3:
	return Vector3(0.0, 0.0, depth * 0.5 + 3.0)


## Ajoute le chalet au maillage `k` avec la transformation `at` (origine = plancher).
func emit(k: MeshKit, at: Transform3D) -> void:
	var before: int = k.tri_count
	var saved: Transform3D = k.xform
	k.xform = at
	_stone(k)
	_wood(k)
	_windows(k)
	_roof(k)
	_chimney(k)
	if balcony:
		_balcony(k)
	_woodpile(k)
	k.xform = saved
	tri_count = k.tri_count - before


func _h(i: int) -> float:
	return float(SimRng.hash2(i, seed_value, 515)) / 4294967295.0


# --- Murs : (origine, direction, normale, longueur) dans l'ordre avant, droite, arrière, gauche.
func _walls(hx: float, hz: float) -> Array[Array]:
	return [
		[Vector3(-hx, 0, hz), Vector3.RIGHT, Vector3.BACK, hx * 2.0],
		[Vector3(hx, 0, hz), Vector3.FORWARD, Vector3.RIGHT, hz * 2.0],
		[Vector3(hx, 0, -hz), Vector3.LEFT, Vector3.FORWARD, hx * 2.0],
		[Vector3(-hx, 0, -hz), Vector3.BACK, Vector3.LEFT, hz * 2.0],
	]


func _stone(k: MeshKit) -> void:
	var hx: float = width * 0.5 + 0.15
	var hz: float = depth * 0.5 + 0.15
	var row_h: float = 0.5
	var key: int = 0
	for w: Array in _walls(hx, hz):
		var o: Vector3 = w[0]
		var r: Vector3 = w[1]
		var n: Vector3 = w[2]
		var length: float = w[3]
		var y: float = -foundation
		var row: int = 0
		while y < base_h - 0.01:
			var y1: float = minf(y + row_h * (0.85 + _h(row * 31 + key) * 0.3), base_h)
			var u: float = 0.0 if row % 2 == 0 else -0.45
			while u < length:
				key += 1
				var u1: float = minf(u + 0.75 + _h(key) * 0.75, length)
				var col: Color = MeshKit.jitter(STONE, key + seed_value, 0.08)
				if _h(key * 3) < 0.15:
					col = col.lerp(Color(0.60, 0.54, 0.47), 0.35)
				k.wall_rect(o, r, n, maxf(u, 0.0), y, u1, y1, 0.0, col)
				u = u1
			y = y1
			row += 1
		# Rebord supérieur du soubassement (petite corniche).
		var a: Vector3 = o + Vector3.UP * base_h
		var b: Vector3 = a + r * length
		k.quad(a, b, b - n * 0.15 - r * 0.15 * signf(1.0), a - n * 0.15 + r * 0.15, STONE_DARK, MeshKit.KIND_PLAIN, Vector3.UP)


func _wood(k: MeshKit) -> void:
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	var eave: float = eave_h()
	var ridge: float = ridge_h()
	var walls: Array[Array] = _walls(hx, hz)
	for wi: int in walls.size():
		var w: Array = walls[wi]
		var o: Vector3 = w[0]
		var r: Vector3 = w[1]
		var n: Vector3 = w[2]
		var length: float = w[3]
		var gable: bool = wi % 2 == 0
		var y: float = base_h
		var row: int = 0
		var top: float = ridge if gable else eave
		while y < top - 0.01:
			var y1: float = minf(y + PLANK_H, top)
			var col: Color = MeshKit.jitter(wood, row * 17 + wi + seed_value, 0.06)
			if row % 2 == 1:
				col = col * 0.9
			col.a = 1.0
			if y < eave - 0.01:
				k.wall_rect(o, r, n, 0.0, y, length, y1, 0.0, col)
			else:
				# Pignon : rangées de madriers rognées par la pente du toit.
				var t0: float = (y - eave) / (ridge - eave)
				var t1: float = (y1 - eave) / (ridge - eave)
				var hw0: float = hx * (1.0 - t0)
				var hw1: float = hx * (1.0 - t1)
				var base: Vector3 = o
				k.quad(base + r * (hx - hw0) + Vector3.UP * y, base + r * (hx + hw0) + Vector3.UP * y,
					base + r * (hx + hw1) + Vector3.UP * y1, base + r * (hx - hw1) + Vector3.UP * y1, col, MeshKit.KIND_PLAIN, n)
			y = y1
			row += 1
		# Abouts de madriers croisés aux angles (une rangée sur deux).
		if wi == 0 or wi == 2:
			for side: int in 2:
				var corner: Vector3 = o + r * (0.0 if side == 0 else length)
				var yy: float = base_h + PLANK_H * 0.5
				var rr: int = 0
				while yy < eave:
					if rr % 2 == 0:
						var cc: Color = MeshKit.jitter(wood * 0.82, rr + side * 50 + wi, 0.08)
						cc.a = 1.0
						k.box(corner + Vector3(0.0, yy, 0.0), Vector3(0.28, PLANK_H * 0.5, 0.28), cc)
					yy += PLANK_H
					rr += 1


## Fenêtre : cadre, vitre chaude émissive, croisillons, volets ouverts.
func _window(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, uc: float, v0: float, w: float, h: float, shutters: bool = true) -> void:
	var u0: float = uc - w * 0.5
	var u1: float = uc + w * 0.5
	k.wall_rect(o, r, n, u0 - 0.12, v0 - 0.14, u1 + 0.12, v0 + h + 0.12, 0.04, WOOD_DARK)
	k.wall_rect(o, r, n, u0, v0, u1, v0 + h, 0.07, GLASS, MeshKit.KIND_GLOW)
	k.wall_rect(o, r, n, uc - 0.04, v0, uc + 0.04, v0 + h, 0.09, WOOD_DARK)
	k.wall_rect(o, r, n, u0, v0 + h * 0.55 - 0.04, u1, v0 + h * 0.55 + 0.04, 0.09, WOOD_DARK)
	# Appui enneigé.
	k.wall_rect(o, r, n, u0 - 0.15, v0 - 0.2, u1 + 0.15, v0 - 0.1, 0.12, SNOW)
	if shutters:
		var sw: float = w * 0.5 + 0.05
		k.wall_rect(o, r, n, u0 - 0.14 - sw, v0 - 0.1, u0 - 0.14, v0 + h + 0.08, 0.05, shutter)
		k.wall_rect(o, r, n, u1 + 0.14, v0 - 0.1, u1 + 0.14 + sw, v0 + h + 0.08, 0.05, shutter * 0.92)


func _windows(k: MeshKit) -> void:
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	var walls: Array[Array] = _walls(hx, hz)
	var stone_walls: Array[Array] = _walls(hx + 0.15, hz + 0.15)
	for wi: int in walls.size():
		var w: Array = walls[wi]
		var length: float = w[3]
		var count: int = maxi(1, int(round(length / 4.2)))
		if wi == 0:
			count = 3 if width > 11.0 else 2
		for f: int in floors:
			var v0: float = base_h + f * FLOOR_H + 0.75
			for i: int in count:
				var uc: float = length * (i + 0.5) / count
				_window(k, w[0], w[1], w[2], uc, v0, 0.95, 1.2)
		# Soubassement : petites fenêtres + porte sur le pignon avant.
		var sw: Array = stone_walls[wi]
		var sl: float = sw[3]
		if wi == 0:
			var mid: float = sl * 0.5
			k.wall_rect(sw[0], sw[1], sw[2], mid - 0.75, 0.0, mid + 0.75, 2.2, 0.04, WOOD_DARK)
			k.wall_rect(sw[0], sw[1], sw[2], mid - 0.6, 0.0, mid + 0.6, 2.05, 0.07, Color(0.42, 0.27, 0.17))
			k.wall_rect(sw[0], sw[1], sw[2], mid - 0.35, 1.5, mid + 0.35, 1.85, 0.09, GLASS, MeshKit.KIND_GLOW)
			# Lanterne au-dessus de la porte.
			var lp: Vector3 = sw[0] + (sw[1] as Vector3) * (mid + 1.1) + Vector3.UP * 2.05 + (sw[2] as Vector3) * 0.22
			k.box(lp, Vector3(0.13, 0.17, 0.13), GLASS, MeshKit.KIND_GLOW)
			k.box(lp + Vector3.UP * 0.22, Vector3(0.18, 0.05, 0.18), WOOD_DARK)
			if base_h > 1.9:
				for s: int in 2:
					var uc2: float = mid + (2.1 if s == 0 else -2.1)
					if uc2 > 0.8 and uc2 < sl - 0.8:
						_window(k, sw[0], sw[1], sw[2], uc2, 0.9, 0.7, 0.6, false)
		elif base_h > 1.9:
			_window(k, sw[0], sw[1], sw[2], sl * 0.5, 0.9, 0.7, 0.6, false)
	# Pignon avant : porte-fenêtre (si balcon) ou fenêtre sous le faîtage.
	var front: Array = walls[0]
	var eave: float = eave_h()
	if balcony:
		_window(k, front[0], front[1], front[2], hx, eave + 0.15, 1.0, 1.9, false)
	else:
		_window(k, front[0], front[1], front[2], hx, eave + 0.4, 0.8, 0.9)
	var back: Array = walls[2]
	_window(k, back[0], back[1], back[2], hx, eave + 0.4, 0.7, 0.8, false)


func _roof(k: MeshKit) -> void:
	var tp: float = tan(deg_to_rad(pitch_deg))
	var ridge: float = ridge_h()
	var xe: float = width * 0.5 + overhang_eave
	var zg: float = depth * 0.5 + overhang_gable
	var thick: float = 0.32
	var snow_t: float = 0.55 + width * 0.02
	for side: int in [-1, 1]:
		var s: float = float(side)
		var yb_r: float = ridge
		var yb_e: float = ridge - xe * tp
		var out_side: Vector3 = Vector3(s, 0.0, 0.0)
		# Dalle de toit (dessous, rive d'égout, rives de pignon).
		var b0: Vector3 = Vector3(0.0, yb_r, -zg)
		var b1: Vector3 = Vector3(s * xe, yb_e, -zg)
		var b2: Vector3 = Vector3(s * xe, yb_e, zg)
		var b3: Vector3 = Vector3(0.0, yb_r, zg)
		var up: Vector3 = Vector3(0.0, thick, 0.0)
		k.quad(b0, b1, b2, b3, WOOD_ROOF * 0.8, MeshKit.KIND_PLAIN, Vector3(s * tp, -1.0, 0.0))
		k.quad(b1, b2, b2 + up, b1 + up, WOOD_ROOF, MeshKit.KIND_PLAIN, out_side)
		k.quad(b0, b1, b1 + up, b0 + up, WOOD_ROOF, MeshKit.KIND_PLAIN, Vector3.FORWARD)
		k.quad(b3, b2, b2 + up, b3 + up, WOOD_ROOF, MeshKit.KIND_PLAIN, Vector3.BACK)
		# Coussin de neige : 3 couches (base débordante, renflement, dessus en retrait).
		var layers: Array[Vector3] = [Vector3(0.14, -0.06, 0.0), Vector3(0.08, snow_t * 0.62, 0.0), Vector3(-0.32, snow_t, 0.0)]
		var loops: Array[PackedVector3Array] = []
		for l: Vector3 in layers:
			var ex: float = xe + l.x
			var ez: float = zg + l.x
			var c: float = 0.35
			var pts: PackedVector3Array = PackedVector3Array()
			for p: Vector2 in [Vector2(0.0, -ez), Vector2(ex - c, -ez), Vector2(ex, -ez + c), Vector2(ex, ez - c), Vector2(ex - c, ez), Vector2(0.0, ez)]:
				var x: float = p.x
				var y: float = ridge + thick - x * tp + l.y
				pts.append(Vector3(s * x, y, p.y))
			loops.append(pts)
		for li: int in loops.size() - 1:
			var lo: PackedVector3Array = loops[li]
			var hi: PackedVector3Array = loops[li + 1]
			for i: int in lo.size() - 1:
				var mid: Vector3 = (lo[i] + lo[i + 1]) * 0.5
				var out: Vector3 = Vector3(mid.x - s * xe * 0.5, 0.0, mid.z)
				if absf(mid.z) < zg - 0.5:
					out = out_side
				elif absf(mid.x) < xe - 0.5:
					out = Vector3(0.0, 0.0, signf(mid.z))
				var col: Color = SNOW * (0.97 if li == 0 else 1.0)
				col.a = 1.0
				k.quad(lo[i], lo[i + 1], hi[i + 1], hi[i], col, MeshKit.KIND_SNOW, out + Vector3.UP * 0.2)
		var top: PackedVector3Array = loops[loops.size() - 1]
		for i: int in range(1, top.size() - 1):
			k.tri(top[0], top[i], top[i + 1], SNOW, MeshKit.KIND_SNOW, Vector3(s * tp, 1.0, 0.0))
		# Joues de pignon du coussin (au faîtage, les deux pans se rejoignent).


func _chimney(k: MeshKit) -> void:
	var tp: float = tan(deg_to_rad(pitch_deg))
	var x: float = chimney_x * width * 0.5
	var z: float = -depth * 0.18
	var roof_y: float = ridge_h() - absf(x) * tp
	var top: float = ridge_h() + 1.5
	var c: Vector3 = Vector3(x, (roof_y - 1.0 + top) * 0.5, z)
	var hh: float = (top - roof_y + 1.0) * 0.5
	k.box(c, Vector3(0.45, hh, 0.45), STONE * 0.95, MeshKit.KIND_PLAIN, true)
	k.box(Vector3(x, top + 0.05, z), Vector3(0.6, 0.06, 0.6), STONE_DARK)
	k.box(Vector3(x, top + 0.42, z), Vector3(0.62, 0.07, 0.62), WOOD_ROOF)
	k.box(Vector3(x, top + 0.58, z), Vector3(0.66, 0.11, 0.66), SNOW, MeshKit.KIND_SNOW)
	for px: float in [-0.42, 0.42]:
		k.box(Vector3(x + px, top + 0.24, z), Vector3(0.06, 0.18, 0.06), STONE_DARK)


func _balcony(k: MeshKit) -> void:
	var y: float = eave_h() - 0.05
	var hw: float = width * 0.36
	var z0: float = depth * 0.5
	var dz: float = 1.35
	# Plancher.
	k.box(Vector3(0.0, y - 0.1, z0 + dz * 0.5), Vector3(hw, 0.1, dz * 0.5), WOOD_DARK, MeshKit.KIND_PLAIN, false)
	# Consoles.
	for px: float in [-hw * 0.8, 0.0, hw * 0.8]:
		k.box(Vector3(px, y - 0.45, z0 + 0.45), Vector3(0.12, 0.25, 0.45), WOOD_DARK)
	# Garde-corps à planches découpées (bandes alternées), main courante enneigée.
	var rail_h: float = 1.0
	var zf: float = z0 + dz
	var slat: float = 0.24
	var n: int = int(hw * 2.0 / slat)
	for i: int in n:
		var x0: float = -hw + i * slat
		var col: Color = wood * (0.95 if i % 2 == 0 else 0.78)
		col.a = 1.0
		var notch: float = 0.18 if i % 2 == 1 else 0.0
		k.quad(Vector3(x0, y, zf), Vector3(x0 + slat, y, zf), Vector3(x0 + slat, y + rail_h - notch, zf), Vector3(x0, y + rail_h - notch, zf), col, MeshKit.KIND_PLAIN, Vector3.BACK)
		k.quad(Vector3(x0, y, zf), Vector3(x0 + slat, y, zf), Vector3(x0 + slat, y + rail_h - notch, zf), Vector3(x0, y + rail_h - notch, zf), col * 0.7, MeshKit.KIND_PLAIN, Vector3.FORWARD)
	for sx: float in [-hw, hw]:
		var c2: Color = wood * 0.82
		c2.a = 1.0
		k.quad(Vector3(sx, y, z0), Vector3(sx, y, zf), Vector3(sx, y + rail_h, zf), Vector3(sx, y + rail_h, z0), c2, MeshKit.KIND_PLAIN, Vector3(signf(sx), 0, 0))
		k.quad(Vector3(sx, y, z0), Vector3(sx, y, zf), Vector3(sx, y + rail_h, zf), Vector3(sx, y + rail_h, z0), c2 * 0.7, MeshKit.KIND_PLAIN, Vector3(-signf(sx), 0, 0))
	k.box(Vector3(0.0, y + rail_h + 0.05, zf), Vector3(hw + 0.08, 0.06, 0.09), WOOD_DARK)
	k.box(Vector3(0.0, y + rail_h + 0.15, zf), Vector3(hw + 0.04, 0.06, 0.1), SNOW, MeshKit.KIND_SNOW)


func _woodpile(k: MeshKit) -> void:
	if _h(99) < 0.35:
		return
	var x: float = -(width * 0.5 + 0.15 + 0.45)
	var z: float = depth * 0.1
	var len_z: float = minf(3.2, depth * 0.35)
	var end_col: Color = Color(0.78, 0.62, 0.42)
	k.box(Vector3(x, 0.7, z), Vector3(0.45, 0.7, len_z * 0.5), WOOD_DARK * 1.2, MeshKit.KIND_PLAIN, true, end_col)
	k.box(Vector3(x - 0.02, 1.48, z), Vector3(0.5, 0.08, len_z * 0.5 + 0.05), SNOW, MeshKit.KIND_SNOW)
