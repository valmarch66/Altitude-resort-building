class_name Chalet
extends RefCounted
## Générateur de chalet alpin procédural low-poly : soubassement en pierre appareillée, étage(s) en madriers
## ou en crépi coloré (ocre, sang de bœuf, blanc cassé...), encadrements, volets peints, toit à deux pans
## débordant couvert d'un épais coussin de neige arrondi avec stalactites, planches de rive dentelées,
## pannes apparentes, balcon ouvragé (guirlande lumineuse possible), cheminée, fenêtres chaudes émissives
## (genre KIND_GLOW, intensité réglée par le shader).
## Repère local : origine au niveau du plancher (sol fini), pignon principal face à +Z, faîtage selon Z.

const STONE: Color = Color(0.57, 0.54, 0.50)
const STONE_DARK: Color = Color(0.42, 0.40, 0.38)
const WOOD_DARK: Color = Color(0.30, 0.19, 0.12)
const WOOD_ROOF: Color = Color(0.36, 0.23, 0.15)
const SNOW: Color = Color(0.97, 0.965, 0.955)
const ICE: Color = Color(0.86, 0.92, 0.98)
const GLASS: Color = Color(1.0, 0.74, 0.42)
const PLANK_H: float = 0.36
const FLOOR_H: float = 2.7

## Teintes de crépi : ocre, sang de bœuf, blanc cassé, rose ancien, jaune paille.
const PLASTERS: Array[Color] = [Color(0.86, 0.64, 0.36), Color(0.56, 0.19, 0.16), Color(0.93, 0.90, 0.83),
	Color(0.84, 0.63, 0.53), Color(0.90, 0.80, 0.56)]
## Bois : miel, brun, brun foncé, roux.
const WOODS: Array[Color] = [Color(0.68, 0.48, 0.31), Color(0.50, 0.33, 0.20), Color(0.38, 0.25, 0.16), Color(0.62, 0.39, 0.23)]
## Volets : bois, vert sapin, rouge, bleu-gris, brun.
const SHUTTERS: Array[Color] = [Color(0.44, 0.24, 0.18), Color(0.20, 0.36, 0.27), Color(0.62, 0.17, 0.15),
	Color(0.33, 0.43, 0.51), Color(0.36, 0.22, 0.17)]

var width: float = 10.0          ## largeur du pignon (X)
var depth: float = 12.0          ## profondeur (Z)
var base_h: float = 2.4          ## hauteur du soubassement en pierre
var floors: int = 1              ## étages sous le toit
var pitch_deg: float = 24.0
var overhang_eave: float = 1.2
var overhang_gable: float = 1.6
var foundation: float = 1.0      ## profondeur de pierre sous le plancher (rattrape la pente)
var balcony: bool = true
var chimney_x: float = 0.25      ## position de la cheminée (fraction de la demi-largeur, signée)
var wood: Color = Color(0.68, 0.48, 0.31)
var shutter: Color = Color(0.44, 0.24, 0.18)
var style: int = 0               ## 0 madriers, 1 premier niveau en crépi puis bois, 2 tout en crépi (rives bois)
var plaster: Color = Color(0.93, 0.90, 0.83)
var trim: Color = Color(0.95, 0.93, 0.88)   ## encadrements de fenêtres sur crépi
var standing: int = 3            ## 1-2 modeste, 3 confort, 4-5 prestige (taille des baies, décor)
var lights: bool = false         ## guirlande lumineuse sur le balcon et le débord de toit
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
	# Variantes d'habillage tirées du germe (sans consommer le générateur : l'implantation du décor reste stable).
	c.vary()
	return c


## Tire style, teintes et guirlande à partir du germe du chalet.
func vary() -> void:
	var r: float = _h(201)
	style = 0 if r < 0.42 else (1 if r < 0.78 else 2)
	plaster = PLASTERS[int(_h(202) * 4.999)]
	wood = wood.lerp(WOODS[int(_h(203) * 3.999)], 0.6)
	wood.a = 1.0
	if style > 0 or _h(204) < 0.3:
		shutter = SHUTTERS[int(_h(205) * 4.999)]
	trim = Color(0.95, 0.93, 0.88) if plaster.r - plaster.b < 0.3 or _h(206) < 0.5 else Color(0.93, 0.89, 0.80)
	if plaster.r < 0.7:
		trim = Color(0.94, 0.91, 0.85)   # sang de bœuf : encadrements clairs bien marqués
	lights = _h(207) < 0.3


func eave_h() -> float:
	return base_h + FLOOR_H * floors


func ridge_h() -> float:
	return eave_h() + width * 0.5 * tan(deg_to_rad(pitch_deg))


## Hauteur jusqu'où monte le crépi (au-dessus : madriers).
func plaster_top() -> float:
	match style:
		1:
			return base_h + FLOOR_H * float(maxi(1, floors - 1))
		2:
			return eave_h()
	return base_h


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
	var row_h: float = 0.52
	var key: int = 0
	var buried: float = -0.7   # sous ce niveau la pierre est le plus souvent enterrée : un seul pan
	for w: Array in _walls(hx, hz):
		var o: Vector3 = w[0]
		var r: Vector3 = w[1]
		var n: Vector3 = w[2]
		var length: float = w[3]
		k.wall_rect(o, r, n, 0.0, -foundation, length, buried, 0.0, STONE_DARK * 1.08)
		var y: float = buried
		var row: int = 0
		while y < base_h - 0.01:
			var y1: float = minf(y + row_h * (0.85 + _h(row * 31 + key) * 0.3), base_h)
			var u: float = 0.0 if row % 2 == 0 else -0.5
			while u < length:
				key += 1
				var u1: float = minf(u + 0.85 + _h(key) * 0.9, length)
				var col: Color = MeshKit.jitter(STONE, key + seed_value, 0.09)
				if _h(key * 3) < 0.18:
					col = col.lerp(Color(0.62, 0.55, 0.46), 0.4)
				k.wall_rect(o, r, n, maxf(u, 0.0), y, u1, y1, 0.0, col)
				u = u1
			y = y1
			row += 1
		# Rebord supérieur du soubassement (petite corniche).
		var a: Vector3 = o + Vector3.UP * base_h
		var b: Vector3 = a + r * length
		k.quad(a, b, b - n * 0.15 - r * 0.15, a - n * 0.15 + r * 0.15, STONE_DARK, MeshKit.KIND_PLAIN, Vector3.UP)


func _wood(k: MeshKit) -> void:
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	var eave: float = eave_h()
	var ridge: float = ridge_h()
	var pt: float = plaster_top()
	var walls: Array[Array] = _walls(hx, hz)
	for wi: int in walls.size():
		var w: Array = walls[wi]
		var o: Vector3 = w[0]
		var r: Vector3 = w[1]
		var n: Vector3 = w[2]
		var length: float = w[3]
		var gable: bool = wi % 2 == 0
		# Crépi : un seul pan (peu coûteux), légère variation par mur, lisse de bois au sommet.
		if pt > base_h + 0.01:
			var pc: Color = MeshKit.jitter(plaster, wi + seed_value, 0.03)
			k.wall_rect(o, r, n, 0.0, base_h, length, pt, 0.0, pc)
			if style == 2 and gable:
				k.tri(o + Vector3.UP * eave, o + r * length + Vector3.UP * eave, o + r * hx + Vector3.UP * ridge, pc, MeshKit.KIND_PLAIN, n)
			if style == 1:
				k.wall_rect(o, r, n, -0.05, pt - 0.08, length + 0.05, pt + 0.08, 0.05, WOOD_DARK)
			# Chaînes d'angle en pierre claire (harpage).
			var qy: float = base_h
			var qi: int = 0
			while qy < pt - 0.3:
				var qw: float = 0.55 if qi % 2 == 0 else 0.35
				var qc: Color = MeshKit.jitter(Color(0.80, 0.77, 0.71), qi + wi * 13 + seed_value, 0.05)
				k.wall_rect(o, r, n, 0.0, qy, qw, qy + 0.42, 0.02, qc)
				k.wall_rect(o, r, n, length - qw, qy, length, qy + 0.42, 0.02, qc)
				qy += 0.46
				qi += 1
		var y: float = pt
		var row: int = 0
		var top: float = ridge if gable else eave
		if style == 2:
			top = eave if not gable else eave - 0.01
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
				k.quad(o + r * (hx - hw0) + Vector3.UP * y, o + r * (hx + hw0) + Vector3.UP * y,
					o + r * (hx + hw1) + Vector3.UP * y1, o + r * (hx - hw1) + Vector3.UP * y1, col, MeshKit.KIND_PLAIN, n)
			y = y1
			row += 1
		# Abouts de madriers croisés aux angles (une rangée sur deux), seulement dans la partie en bois.
		if (wi == 0 or wi == 2) and pt < eave - 0.1:
			for side: int in 2:
				var corner: Vector3 = o + r * (0.0 if side == 0 else length)
				var yy: float = pt + PLANK_H * 0.5
				var rr: int = 0
				while yy < eave:
					if rr % 2 == 0:
						var cc: Color = MeshKit.jitter(wood * 0.82, rr + side * 50 + wi, 0.08)
						cc.a = 1.0
						k.box(corner + Vector3(0.0, yy, 0.0), Vector3(0.28, PLANK_H * 0.5, 0.28), cc)
					yy += PLANK_H
					rr += 1


## Fenêtre : cadre (encadrement clair sur crépi), vitre chaude émissive, croisillons, volets peints.
func _window(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, uc: float, v0: float, w: float, h: float, shutters: bool = true) -> void:
	var u0: float = uc - w * 0.5
	var u1: float = uc + w * 0.5
	var on_plaster: bool = v0 + h * 0.5 < plaster_top() and v0 > base_h
	if on_plaster:
		k.wall_rect(o, r, n, u0 - 0.2, v0 - 0.2, u1 + 0.2, v0 + h + 0.2, 0.03, trim)
		k.wall_rect(o, r, n, u0 - 0.06, v0 - 0.06, u1 + 0.06, v0 + h + 0.06, 0.05, WOOD_DARK)
	else:
		k.wall_rect(o, r, n, u0 - 0.12, v0 - 0.14, u1 + 0.12, v0 + h + 0.12, 0.04, WOOD_DARK)
	k.wall_rect(o, r, n, u0, v0, u1, v0 + h, 0.07, GLASS, MeshKit.KIND_GLOW)
	k.wall_rect(o, r, n, uc - 0.04, v0, uc + 0.04, v0 + h, 0.09, WOOD_DARK)
	k.wall_rect(o, r, n, u0, v0 + h * 0.55 - 0.04, u1, v0 + h * 0.55 + 0.04, 0.09, WOOD_DARK)
	# Appui enneigé.
	k.wall_rect(o, r, n, u0 - 0.18, v0 - 0.24, u1 + 0.18, v0 - 0.1, 0.13, SNOW, MeshKit.KIND_SNOW)
	if shutters:
		var sw: float = w * 0.5 + 0.05
		var g: float = 0.22 if on_plaster else 0.14
		k.wall_rect(o, r, n, u0 - g - sw, v0 - 0.1, u0 - g, v0 + h + 0.08, 0.05, shutter)
		k.wall_rect(o, r, n, u1 + g, v0 - 0.1, u1 + g + sw, v0 + h + 0.08, 0.05, shutter * 0.92)
		# Barres et écharpe sombres.
		var bar: Color = shutter * 0.72
		bar.a = 1.0
		for vb: float in [v0 + 0.12, v0 + h - 0.16]:
			k.wall_rect(o, r, n, u0 - g - sw, vb, u0 - g, vb + 0.07, 0.07, bar)
			k.wall_rect(o, r, n, u1 + g, vb, u1 + g + sw, vb + 0.07, 0.07, bar)


func _windows(k: MeshKit) -> void:
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	var walls: Array[Array] = _walls(hx, hz)
	var stone_walls: Array[Array] = _walls(hx + 0.15, hz + 0.15)
	var ww: float = 0.95 if standing < 4 else 1.2
	var wh: float = 1.2 if standing < 4 else 1.5
	for wi: int in walls.size():
		var w: Array = walls[wi]
		var length: float = w[3]
		var count: int = maxi(1, int(round(length / 4.2)))
		if wi == 0:
			count = 3 if width > 11.0 else 2
		for f: int in floors:
			var v0: float = base_h + f * FLOOR_H + (0.75 if standing < 4 else 0.55)
			for i: int in count:
				var uc: float = length * (i + 0.5) / count
				_window(k, w[0], w[1], w[2], uc, v0, ww, wh)
		# Soubassement : petites fenêtres + porte sur le pignon avant.
		var sw: Array = stone_walls[wi]
		var sl: float = sw[3]
		if wi == 0:
			var mid: float = sl * 0.5
			k.wall_rect(sw[0], sw[1], sw[2], mid - 0.75, 0.0, mid + 0.75, 2.2, 0.04, WOOD_DARK)
			k.wall_rect(sw[0], sw[1], sw[2], mid - 0.6, 0.0, mid + 0.6, 2.05, 0.07, Color(0.42, 0.27, 0.17))
			k.wall_rect(sw[0], sw[1], sw[2], mid - 0.35, 1.5, mid + 0.35, 1.85, 0.09, GLASS, MeshKit.KIND_GLOW)
			# Auvent enneigé au-dessus de la porte.
			var ap: Vector3 = sw[0] + (sw[1] as Vector3) * mid + Vector3.UP * 2.45 + (sw[2] as Vector3) * 0.45
			k.box(ap, Vector3(1.05, 0.1, 0.45), WOOD_DARK)
			k.box(ap + Vector3.UP * 0.17, Vector3(1.1, 0.09, 0.5), SNOW, MeshKit.KIND_SNOW)
			# Lanterne à côté de la porte.
			var lp: Vector3 = sw[0] + (sw[1] as Vector3) * (mid + 1.1) + Vector3.UP * 1.9 + (sw[2] as Vector3) * 0.22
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
		_window(k, front[0], front[1], front[2], hx, eave + 0.15, 1.0 if standing < 4 else 1.6, 1.9, false)
	else:
		_window(k, front[0], front[1], front[2], hx, eave + 0.4, 0.8, 0.9)
	var back: Array = walls[2]
	_window(k, back[0], back[1], back[2], hx, eave + 0.4, 0.7, 0.8, false)


func _roof(k: MeshKit) -> void:
	var tp: float = tan(deg_to_rad(pitch_deg))
	var xe: float = width * 0.5 + overhang_eave
	var zg: float = depth * 0.5 + overhang_gable
	var rive: Color = WOOD_DARK * 1.25 if style == 2 else wood * 0.78
	rive.a = 1.0
	snow_roof(k, xe, zg, ridge_h(), tp, 0.32, 0.75 + width * 0.03, WOOD_ROOF, seed_value, rive, lights)
	# Pannes apparentes sous les débords de pignon.
	var ridge: float = ridge_h()
	for zs: float in [-1.0, 1.0]:
		var zc: float = zs * (depth * 0.5 + (zg - depth * 0.5) * 0.5)
		var hl: float = (zg - depth * 0.5) * 0.5 - 0.05
		for px: float in [0.0, -width * 0.3, width * 0.3]:
			k.box(Vector3(px, ridge - absf(px) * tp - 0.22, zc), Vector3(0.13, 0.14, hl), WOOD_DARK)


## Toit à deux pans (faîtage selon Z dans le repère courant) : dalle, rives dentelées, coussin de neige
## arrondi qui déborde, stalactites sous l'égout, guirlande lumineuse facultative. Réutilisé par les immeubles.
static func snow_roof(k: MeshKit, xe: float, zg: float, ridge: float, tp: float, thick: float, snow_t: float, roof_col: Color, key: int, rive: Color, garland: bool = false) -> void:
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
		k.quad(b0, b1, b2, b3, roof_col * 0.8, MeshKit.KIND_PLAIN, Vector3(s * tp, -1.0, 0.0))
		k.quad(b1, b2, b2 + up, b1 + up, roof_col, MeshKit.KIND_PLAIN, out_side)
		# Planches de rive larges, bord inférieur dentelé (motif alpin).
		for zs: float in [-1.0, 1.0]:
			var zz: float = zs * (zg + 0.04)
			var outz: Vector3 = Vector3(0.0, 0.0, zs)
			var top_r: Vector3 = Vector3(0.0, yb_r + thick, zz)
			var top_e: Vector3 = Vector3(s * xe, yb_e + thick, zz)
			k.quad(top_r, top_e, top_e - Vector3(0.0, 0.55, 0.0), top_r - Vector3(0.0, 0.55, 0.0), rive, MeshKit.KIND_PLAIN, outz)
			var nd: int = int(xe / 0.55)
			for i: int in nd:
				var x0: float = xe * float(i) / float(nd)
				var x1: float = xe * float(i + 1) / float(nd)
				var y0: float = yb_r + thick - 0.55 - x0 * tp
				var y1: float = yb_r + thick - 0.55 - x1 * tp
				# Feston adouci (lobe à fond plat) plutôt qu'une dent pointue.
				var q1: Vector3 = Vector3(s * lerpf(x0, x1, 0.25), lerpf(y0, y1, 0.25) - 0.18, zz)
				var q3: Vector3 = Vector3(s * lerpf(x0, x1, 0.75), lerpf(y0, y1, 0.75) - 0.18, zz)
				k.quad(Vector3(s * x0, y0, zz), q1, q3, Vector3(s * x1, y1, zz), rive * 0.92, MeshKit.KIND_PLAIN, outz)
		# Coussin de neige : 4 couches au profil en quart de rond (base débordante, bourrelet bombé,
		# épaule, dessus en retrait), coins arrondis vus de dessus.
		var layers: Array[Vector3] = [Vector3(0.14, -0.10, 0.0), Vector3(0.36, snow_t * 0.3, 0.0), Vector3(0.24, snow_t * 0.74, 0.0),
			Vector3(-0.30, snow_t, 0.0)]
		var loops: Array[PackedVector3Array] = []
		for l: Vector3 in layers:
			var ex: float = xe + l.x
			var ez: float = zg + l.x
			var c: float = 0.7
			var r2: float = c * 0.29
			var pts: PackedVector3Array = PackedVector3Array()
			for p: Vector2 in [Vector2(0.0, -ez), Vector2(ex - c, -ez), Vector2(ex - r2, -ez + r2), Vector2(ex, -ez + c), Vector2(ex, ez - c),
					Vector2(ex - r2, ez - r2), Vector2(ex - c, ez), Vector2(0.0, ez)]:
				var y: float = ridge + thick - p.x * tp + l.y
				pts.append(Vector3(s * p.x, y, p.y))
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
				var col: Color = SNOW * (0.94 if li == 0 else (0.98 if li == 1 else 1.0))
				col.a = 1.0
				k.quad(lo[i], lo[i + 1], hi[i + 1], hi[i], col, MeshKit.KIND_SNOW, out + Vector3.UP * (0.2 + 0.3 * float(li)))
		var top: PackedVector3Array = loops[loops.size() - 1]
		for i: int in range(1, top.size() - 1):
			k.tri(top[0], top[i], top[i + 1], SNOW, MeshKit.KIND_SNOW, Vector3(s * tp, 1.0, 0.0))
		# Stalactites discrètes sous l'égout.
		var xi: float = s * (xe + 0.12)
		var z: float = -zg + 0.5
		var j: int = 0
		while z < zg - 0.4:
			var hsh: float = float(SimRng.hash2(j, key + side * 7, 313)) / 4294967295.0
			if hsh < 0.7:
				var ln: float = 0.25 + hsh * 0.9
				k.tri(Vector3(xi, yb_e - 0.02, z - 0.09), Vector3(xi, yb_e - 0.02, z + 0.09), Vector3(xi, yb_e - ln, z), ICE, MeshKit.KIND_SNOW, out_side)
			z += 0.45 + hsh * 0.3
			j += 1
		# Guirlande lumineuse sous l'égout (ampoules en festons).
		if garland:
			var gz: float = -zg + 0.6
			var gx: float = s * (xe + 0.08)
			while gz < zg - 0.5:
				var t: float = fposmod(gz + zg, 1.8) / 1.8
				var gy: float = yb_e - 0.15 - sin(t * PI) * 0.35
				k.quad(Vector3(gx, gy - 0.08, gz - 0.07), Vector3(gx, gy - 0.08, gz + 0.07), Vector3(gx, gy + 0.08, gz + 0.07), Vector3(gx, gy + 0.08, gz - 0.07), GLASS, MeshKit.KIND_GLOW, out_side)
				gz += 0.45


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
	if lights:
		# Guirlande en festons le long de la main courante.
		var gx: float = -hw + 0.2
		while gx < hw - 0.1:
			var t: float = fposmod(gx + hw, 1.6) / 1.6
			var gy: float = y + rail_h - 0.12 - sin(t * PI) * 0.3
			k.quad(Vector3(gx - 0.07, gy - 0.07, zf + 0.12), Vector3(gx + 0.07, gy - 0.07, zf + 0.12), Vector3(gx + 0.07, gy + 0.07, zf + 0.12), Vector3(gx - 0.07, gy + 0.07, zf + 0.12), GLASS, MeshKit.KIND_GLOW, Vector3.BACK)
			gx += 0.4


func _woodpile(k: MeshKit) -> void:
	if _h(99) < 0.35:
		return
	var x: float = -(width * 0.5 + 0.15 + 0.45)
	var z: float = depth * 0.1
	var len_z: float = minf(3.2, depth * 0.35)
	var end_col: Color = Color(0.78, 0.62, 0.42)
	k.box(Vector3(x, 0.7, z), Vector3(0.45, 0.7, len_z * 0.5), WOOD_DARK * 1.2, MeshKit.KIND_PLAIN, true, end_col)
	k.box(Vector3(x - 0.02, 1.48, z), Vector3(0.5, 0.08, len_z * 0.5 + 0.05), SNOW, MeshKit.KIND_SNOW)


## Chien-assis (lucarne à deux pans) sur un pan de toit canonique : faîtage selon X en z = 0, pan qui descend vers +Z.
## cx : position le long du faîtage ; zf : distance de la façade de la lucarne au faîtage ; ridge_y : dessus de la
## dalle au faîtage ; tp : pente ; snow_t : épaisseur du coussin de neige (la fenêtre reste au-dessus).
static func dormer(k: MeshKit, frame: Transform3D, cx: float, zf: float, ridge_y: float, tp: float, snow_t: float, wood: Color, glow: bool) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * frame
	var yf: float = ridge_y - zf * tp
	var h: float = snow_t + 1.35
	var zb: float = zf - (h + 0.2) / maxf(tp, 0.15)
	var hw: float = 0.95
	k.box(Vector3(cx, yf + (h - 0.6) * 0.5, (zf + zb) * 0.5), Vector3(hw, (h + 0.6) * 0.5, (zf - zb) * 0.5), wood, MeshKit.KIND_PLAIN, true)
	var wy: float = yf + snow_t + 0.2
	k.box(Vector3(cx, wy + 0.45, zf + 0.03), Vector3(0.58, 0.55, 0.03), WOOD_DARK)
	k.box(Vector3(cx, wy + 0.45, zf + 0.07), Vector3(0.44, 0.42, 0.03), GLASS, MeshKit.KIND_GLOW if glow else MeshKit.KIND_PLAIN)
	k.box(Vector3(cx, wy + 0.45, zf + 0.11), Vector3(0.04, 0.42, 0.02), WOOD_DARK)
	# Petit toit à deux pans (faîtage perpendiculaire au grand toit), coiffé de neige, pignon en bois.
	var ey: float = yf + h
	var ry: float = ey + 0.8
	var e: float = hw + 0.3
	var z0: float = zf + 0.45
	var z1: float = zb
	for s: float in [-1.0, 1.0]:
		var a: Vector3 = Vector3(cx, ry, z0)
		var b: Vector3 = Vector3(cx + s * e, ey, z0)
		var c: Vector3 = Vector3(cx + s * e, ey, z1)
		var d: Vector3 = Vector3(cx, ry, z1)
		k.quad(a, b, c, d, WOOD_ROOF, MeshKit.KIND_PLAIN, Vector3(s * 0.8, 1.0, 0.0))
		var up: Vector3 = Vector3(0.0, 0.2, 0.0)
		k.quad(a + up, b + up + Vector3(s * 0.08, 0.0, 0.0), c + up, d + up, SNOW, MeshKit.KIND_SNOW, Vector3(s * 0.8, 1.0, 0.0))
		k.quad(b, b + up + Vector3(s * 0.08, 0.0, 0.0), c + up, c, SNOW * 0.96, MeshKit.KIND_SNOW, Vector3(s, 0.0, 0.0))
	k.tri(Vector3(cx - hw, ey, zf + 0.01), Vector3(cx + hw, ey, zf + 0.01), Vector3(cx, ry - 0.05, zf + 0.01), wood * 0.9, MeshKit.KIND_PLAIN, Vector3.BACK)
	k.quad(Vector3(cx - e, ey + 0.2, z0), Vector3(cx, ry + 0.2, z0), Vector3(cx, ry, z0), Vector3(cx - e, ey, z0), SNOW * 0.94, MeshKit.KIND_SNOW, Vector3.BACK)
	k.quad(Vector3(cx, ry + 0.2, z0), Vector3(cx + e, ey + 0.2, z0), Vector3(cx + e, ey, z0), Vector3(cx, ry, z0), SNOW * 0.94, MeshKit.KIND_SNOW, Vector3.BACK)
	k.xform = saved


## Chien-assis sur un pan latéral d'un chalet (faîtage selon Z) : side = +1 (pan +X) ou -1, z = position le long du faîtage.
static func dormer_x(k: MeshKit, c: Chalet, side: float, z: float) -> void:
	var tp: float = tan(deg_to_rad(c.pitch_deg))
	var frame: Transform3D = Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
	var cx: float = -z * side
	dormer(k, frame, cx, c.width * 0.27, c.ridge_h() + 0.32, tp, 0.75 + c.width * 0.03, c.wood if c.style != 2 else WOOD_DARK * 1.3, c.standing >= 2)
