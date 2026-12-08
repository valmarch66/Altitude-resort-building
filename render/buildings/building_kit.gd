class_name BuildingKit
extends RefCounted
## Kit modulaire des bâtiments du village (bible graphique) : soubassement en pierre, murs en madriers
## deux tons, pignons, toit à 35° avec débord total de 1/4 de la largeur et coussin de neige de 0,5 m,
## fenêtres (verre bleu sombre le jour, chaud la nuit), volets et accents rouge alpin, balcons, auvents,
## enseignes à pictogramme, lampadaires, drapeaux, guirlandes, parasols, râteliers, voitures.
## Toutes les pièces s'ajoutent à un MeshKit dans son repère courant (k.xform) : origine au centre,
## y = 0 au niveau du sol fini, façade principale vers +Z. Couleurs par sommet, genres de MeshKit
## (UV.y) + KIND_METAL (4), KIND_SIGN (5, enseigne légèrement lumineuse le soir) et KIND_BULB (6, ampoules).

const STONE: Color = Color(0.549, 0.502, 0.471)       ## #8C8078
const STONE_DARK: Color = Color(0.353, 0.333, 0.376)  ## #5A5560
const STONE_DEEP: Color = Color(0.247, 0.231, 0.267)  ## #3F3B44
const WOOD_DARK: Color = Color(0.420, 0.255, 0.149)   ## #6B4126
const WOOD: Color = Color(0.659, 0.439, 0.247)        ## #A8703F
const WOOD_NEW: Color = Color(0.851, 0.659, 0.424)    ## #D9A86C
const RED: Color = Color(0.784, 0.196, 0.235)         ## #C8323C rouge alpin
const CREAM: Color = Color(0.93, 0.90, 0.84)
const SNOW: Color = Color(0.957, 0.949, 0.933)        ## #F4F2EE
const GLASS: Color = Color(1.0, 0.769, 0.420)         ## #FFC46B (couleur de la lumière la nuit)
const METAL: Color = Color(0.369, 0.431, 0.525)       ## #5E6E86
const METAL_DARK: Color = Color(0.165, 0.188, 0.227)  ## #2A303A
const TRODDEN: Color = Color(0.80, 0.765, 0.72)       ## neige tassée (chemins, parvis)
const ROOF_WOOD: Color = Color(0.36, 0.23, 0.15)
const STUCCO: Color = Color(0.91, 0.87, 0.79)         ## crépi crème des étages bas de l'hôtel
const FIR: Color = Color(0.16, 0.33, 0.25)            ## sapin (vert profond bleuté)
const ICE: Color = Color(0.80, 0.89, 0.95)            ## glace de patinoire, bassin gelé
const WATER: Color = Color(0.22, 0.70, 0.76)          ## eau chauffée du spa
const SKIN: Color = Color(0.93, 0.76, 0.62)
const JACKETS: Array[Color] = [
	Color(0.784, 0.196, 0.235), Color(0.165, 0.435, 0.851), Color(0.949, 0.702, 0.239), Color(0.180, 0.620, 0.322),
	Color(0.478, 0.310, 0.710), Color(0.878, 0.400, 0.180), Color(0.118, 0.561, 0.639), Color(0.957, 0.949, 0.933),
]

const KIND_METAL: float = 4.0
const KIND_SIGN: float = 5.0
const KIND_BULB: float = 6.0   ## ampoule / lanterne : jaune chaud le jour, lumineuse le soir
## Matériaux procéduraux (BuildingView.SHADER_CODE, étape 9) : veinage, appareillage, crépi, lauzes.
const KIND_WOOD: float = 7.0
const KIND_STONE: float = 8.0
const KIND_STUCCO: float = 9.0
const KIND_SLATE: float = 10.0
const TIMBER: Color = Color(0.30, 0.19, 0.12)          ## colombages et rives (bois brun foncé)
const WOOD_AGED: Color = Color(0.50, 0.36, 0.25)       ## mélèze vieilli (chalets-hôtels premium)
const PITCH_DEG: float = 35.0
const STOREY: float = 3.0
const SNOW_T: float = 0.5
const BAND: float = 0.5   ## hauteur d'une bande de madriers (deux tons alternés)

## Étape 12 : couverture choisie par le joueur (BuildingModels.generate la règle puis la remet à zéro) :
## tavaillons (défaut, bois), lauzes (pierre épaisse grise), bac acier (tôle sombre, neige plus mince).
static var roof_under: Color = ROOF_WOOD * 0.75
static var roof_edge: Color = WOOD_DARK
static var roof_kind: float = KIND_WOOD
static var roof_thick: float = 0.3
static var roof_snow: float = 1.0
## Fenêtres allégées (sans linteau ni croisillons) : grands bâtiments personnalisés (budget de triangles).
static var lite_windows: bool = false


static func set_roof(roof_id: String) -> void:
	roof_under = ROOF_WOOD * 0.75
	roof_edge = WOOD_DARK
	roof_kind = KIND_WOOD
	roof_thick = 0.3
	roof_snow = 1.0
	match roof_id:
		"slate":
			roof_under = Color(0.33, 0.33, 0.36)
			roof_edge = Color(0.45, 0.45, 0.48)
			roof_kind = KIND_SLATE
			roof_thick = 0.45
		"metal":
			roof_under = Color(0.22, 0.24, 0.27)
			roof_edge = Color(0.30, 0.34, 0.38)
			roof_kind = KIND_METAL
			roof_thick = 0.16
			roof_snow = 0.55


static func h01(a: int, b: int) -> float:
	return float(SimRng.hash2(a, b, 4243)) / 4294967295.0


## Murs d'un rectangle (origine, direction, normale, longueur) : avant (+z), droite (+x), arrière, gauche.
static func walls(w: float, d: float) -> Array[Array]:
	var hx: float = w * 0.5
	var hz: float = d * 0.5
	return [
		[Vector3(-hx, 0, hz), Vector3.RIGHT, Vector3.BACK, w],
		[Vector3(hx, 0, hz), Vector3.FORWARD, Vector3.RIGHT, d],
		[Vector3(hx, 0, -hz), Vector3.LEFT, Vector3.FORWARD, w],
		[Vector3(-hx, 0, -hz), Vector3.BACK, Vector3.LEFT, d],
	]


## Soubassement en pierre : assises de moellons gris chaud de y = -foundation à y_top, corniche sombre.
static func plinth(k: MeshKit, w: float, d: float, y_top: float, foundation: float, seed_value: int) -> void:
	var key: int = seed_value * 131
	var ws: Array[Array] = walls(w + 0.24, d + 0.24)
	for wi: int in ws.size():
		var o: Vector3 = ws[wi][0]
		var r: Vector3 = ws[wi][1]
		var n: Vector3 = ws[wi][2]
		var length: float = ws[wi][3]
		var y: float = -foundation
		var row: int = 0
		while y < y_top - 0.01:
			var under: bool = y < -0.3   # assises sous le plancher (visibles seulement côté pente) : plus grosses
			var y1: float = minf(y + (0.95 if under else 0.62) + h01(row, key) * 0.18, y_top)
			if y_top - y1 < 0.25:
				y1 = y_top
			var u: float = 0.0 if row % 2 == 0 else -0.55
			while u < length - 0.01:
				key += 1
				var u1: float = minf(u + (2.2 if under else 1.3) + h01(key, 7) * 1.0, length)   # pierres plus grandes (le shader dessine le grain)
				if length - u1 < 0.4:
					u1 = length
				var col: Color = MeshKit.jitter(STONE, key, 0.09)
				if h01(key, 3) < 0.18:
					col = col.lerp(STONE_DARK, 0.4)
				k.wall_rect(o, r, n, maxf(u, 0.0), y, u1, y1, 0.0, col, KIND_STONE)
				u = u1
			y = y1
			row += 1
		# Corniche (rebord sombre en saillie).
		k.wall_rect(o, r, n, -0.12, y_top - 0.12, length + 0.12, y_top, 0.1, STONE_DARK, KIND_STONE)
	k.quad(Vector3(-w * 0.5 - 0.22, y_top, -d * 0.5 - 0.22), Vector3(w * 0.5 + 0.22, y_top, -d * 0.5 - 0.22),
			Vector3(w * 0.5 + 0.22, y_top, d * 0.5 + 0.22), Vector3(-w * 0.5 - 0.22, y_top, d * 0.5 + 0.22), STONE_DARK, MeshKit.KIND_PLAIN, Vector3.UP)


## Murs en madriers (bandes deux tons) de y0 à y1, abouts croisés aux angles.
static func log_walls(k: MeshKit, w: float, d: float, y0: float, y1: float, wood: Color, seed_value: int, corner_logs: bool = true) -> void:
	var ws: Array[Array] = walls(w, d)
	for wi: int in ws.size():
		var o: Vector3 = ws[wi][0]
		var r: Vector3 = ws[wi][1]
		var n: Vector3 = ws[wi][2]
		var length: float = ws[wi][3]
		var y: float = y0
		var row: int = 0
		while y < y1 - 0.01:
			var yt: float = minf(y + BAND, y1)
			var col: Color = MeshKit.jitter(wood, row * 13 + wi + seed_value, 0.04) * (1.0 if row % 2 == 0 else 0.84)
			col.a = 1.0
			k.wall_rect(o, r, n, 0.0, y, length, yt, 0.0, col, KIND_WOOD)
			y = yt
			row += 1
	if not corner_logs:
		return
	# Abouts de madriers aux 4 angles (une bande sur deux).
	var dark: Color = wood * 0.78
	dark.a = 1.0
	var y2: float = y0 + BAND * 0.5
	var i: int = 0
	while y2 < y1:
		if i % 2 == 0:
			# Seules les faces extérieures et le dessus (6 triangles par about au lieu de 10).
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p: Vector3 = Vector3(c.x * (w * 0.5 + 0.24), y2, c.y * (d * 0.5 + 0.24))
				var hb: float = BAND * 0.5
				var ix: Vector3 = Vector3(-c.x * 0.48, 0, 0)
				var iz: Vector3 = Vector3(0, 0, -c.y * 0.48)
				var dn: Vector3 = Vector3(0, -hb, 0)
				var upv: Vector3 = Vector3(0, hb, 0)
				k.quad(p + dn, p + iz + dn, p + iz + upv, p + upv, dark, KIND_WOOD, Vector3(c.x, 0, 0))
				k.quad(p + dn, p + ix + dn, p + ix + upv, p + upv, dark * 0.92, KIND_WOOD, Vector3(0, 0, c.y))
				k.quad(p + upv, p + ix + upv, p + ix + iz + upv, p + iz + upv, dark, KIND_WOOD, Vector3.UP)
		y2 += BAND
		i += 1


## Triangles de pignon (avant et arrière, faîtage selon z) remplis de madriers.
static func gable_fill(k: MeshKit, w: float, d: float, eave: float, rise: float, wood: Color, seed_value: int) -> void:
	var hx: float = w * 0.5
	var ws: Array[Array] = walls(w, d)
	for wi: int in [0, 2]:
		var o: Vector3 = ws[wi][0]
		var r: Vector3 = ws[wi][1]
		var n: Vector3 = ws[wi][2]
		var y: float = eave
		var row: int = 0
		while y < eave + rise - 0.01:
			var y1: float = minf(y + BAND, eave + rise)
			var t0: float = (y - eave) / rise
			var t1: float = (y1 - eave) / rise
			var col: Color = MeshKit.jitter(wood, row * 29 + wi + seed_value, 0.04) * (0.92 if row % 2 == 0 else 0.8)
			col.a = 1.0
			var hw0: float = hx * (1.0 - t0)
			var hw1: float = hx * (1.0 - t1)
			if hw1 < 0.02:
				k.tri(o + r * (hx - hw0) + Vector3.UP * y, o + r * (hx + hw0) + Vector3.UP * y, o + r * hx + Vector3.UP * y1, col, KIND_WOOD, n)
			else:
				k.quad(o + r * (hx - hw0) + Vector3.UP * y, o + r * (hx + hw0) + Vector3.UP * y,
						o + r * (hx + hw1) + Vector3.UP * y1, o + r * (hx - hw1) + Vector3.UP * y1, col, KIND_WOOD, n)
			y = y1
			row += 1


static func rise_of(w: float) -> float:
	return w * 0.5 * tan(deg_to_rad(PITCH_DEG))


## Toit à deux pans, faîtage selon z, pente 35°, débord d'égout = 1/8 de la largeur de chaque côté
## (1/4 au total), coussin de neige de 0,5 m aux bords arrondis. Renvoie l'altitude du dessus de la neige au faîtage.
static func roof(k: MeshKit, w: float, d: float, eave: float, gable_over: float = -1.0) -> float:
	var tp: float = tan(deg_to_rad(PITCH_DEG))
	var ridge: float = eave + rise_of(w)
	var xe: float = w * 0.5 + w * 0.125
	var zg: float = d * 0.5 + (gable_over if gable_over >= 0.0 else 0.5 + d * 0.04)
	var thick: float = roof_thick
	var snow_t: float = SNOW_T * roof_snow
	for side: int in [-1, 1]:
		var s: float = float(side)
		var ye: float = ridge - xe * tp
		var b0: Vector3 = Vector3(0.0, ridge, -zg)
		var b1: Vector3 = Vector3(s * xe, ye, -zg)
		var b2: Vector3 = Vector3(s * xe, ye, zg)
		var b3: Vector3 = Vector3(0.0, ridge, zg)
		var up: Vector3 = Vector3(0.0, thick, 0.0)
		k.quad(b0, b1, b2, b3, roof_under, roof_kind, Vector3(s * tp, -1.0, 0.0))
		# Toit épais : rive d'égout en deux planches (claire sur sombre) et planches de rive des pignons.
		k.quad(b1, b2, b2 + up, b1 + up, roof_edge, roof_kind, Vector3(s, 0.0, 0.0))
		k.quad(b0, b1, b1 + up, b0 + up, TIMBER, KIND_WOOD, Vector3.FORWARD)
		k.quad(b3, b2, b2 + up, b3 + up, TIMBER, KIND_WOOD, Vector3.BACK)
		var dn: Vector3 = Vector3(0.0, -0.22, 0.0)
		k.quad(b0 + dn, b1 + dn, b1, b0, WOOD_NEW * 0.8, KIND_WOOD, Vector3.FORWARD)
		k.quad(b3 + dn, b2 + dn, b2, b3, WOOD_NEW * 0.8, KIND_WOOD, Vector3.BACK)
		# Chéneau en cuivre patiné sous l'égout (demi-caisson) + stalactites de glace.
		if d >= 6.0 and w >= 6.0:   # grands toits seulement (budget de triangles)
			var gx: float = s * (xe - 0.12)
			var g0: Vector3 = Vector3(gx, ye - 0.16, -zg + 0.15)
			var g1: Vector3 = Vector3(gx, ye - 0.16, zg - 0.15)
			var gw: Vector3 = Vector3(s * 0.16, 0.0, 0.0)
			var gh: Vector3 = Vector3(0.0, 0.16, 0.0)
			var cu: Color = Color(0.42, 0.33, 0.24)
			k.quad(g0 + gw, g1 + gw, g1 + gw + gh, g0 + gw + gh, cu, KIND_METAL, Vector3(s, 0.0, 0.0))
			var ice_n: int = int(d / 2.6)
			for ii: int in ice_n:
				var iz: float = -zg + 0.5 + (2.0 * zg - 1.0) * (float(ii) + h01(ii, int(d * 7.0)) * 0.6) / float(maxi(ice_n, 1))
				var il: float = 0.25 + h01(ii, int(w * 13.0)) * 0.55
				var ip: Vector3 = Vector3(gx + s * 0.1, ye - 0.16, iz)
				k.tri(ip + Vector3(0.0, 0.0, -0.07), ip + Vector3(0.0, 0.0, 0.07), ip + Vector3(s * 0.02, -il, 0.0), Color(0.86, 0.93, 0.98), MeshKit.KIND_SNOW, Vector3(s, 0.0, 0.0))
		# Coussin de neige : bord débordant, renflement, dessus en retrait.
		var layers: Array[Vector2] = [Vector2(0.14, -0.04), Vector2(0.16, snow_t * 0.55), Vector2(0.02, snow_t * 0.92), Vector2(-0.3, snow_t * 1.1)]
		if w < 6.0:   # lucarnes, auvents : coussin simple
			layers = [Vector2(0.1, 0.0), Vector2(0.06, snow_t * 0.68), Vector2(0.02, snow_t * 0.92), Vector2(-0.22, snow_t)]
		var loops: Array[PackedVector3Array] = []
		for l: Vector2 in layers:
			var ex: float = xe + l.x
			var ez: float = zg + l.x
			var pts: PackedVector3Array = PackedVector3Array()
			for p: Vector2 in [Vector2(0.0, -ez), Vector2(ex, -ez), Vector2(ex, ez), Vector2(0.0, ez)]:
				pts.append(Vector3(s * p.x, ridge + thick - p.x * tp + l.y, p.y))
			loops.append(pts)
		var outs: Array[Vector3] = [Vector3(0, 0.3, -1), Vector3(s, 0.3, 0), Vector3(0, 0.3, 1)]
		for li: int in loops.size() - 1:
			var lo: PackedVector3Array = loops[li]
			var hi: PackedVector3Array = loops[li + 1]
			for e: int in 3:
				k.quad(lo[e], lo[e + 1], hi[e + 1], hi[e], SNOW * ([0.93, 0.97, 1.0][li] as float), MeshKit.KIND_SNOW, outs[e])
		var top: PackedVector3Array = loops[3]
		k.quad(top[0], top[1], top[2], top[3], SNOW, MeshKit.KIND_SNOW, Vector3(s * tp, 1.0, 0.0))
	# Pannes (faîtière et intermédiaires) qui portent le débord du pignon : abouts visibles sous la rive.
	if w >= 4.0 and zg - d * 0.5 > 0.35:
		var pz: float = zg - 0.05
		var pl: float = (zg - d * 0.5) * 0.5
		for px: float in ([0.0, -w * 0.3, w * 0.3] if w >= 9.5 else [0.0]):
			var py: float = ridge - absf(px) * tp - 0.2
			for sz: float in [-1.0, 1.0]:
				# About et deux flancs seulement (le dessus est caché sous la couverture).
				var c: Vector3 = Vector3(px, py, sz * (pz - pl))
				var e: Vector3 = Vector3(0.0, 0.0, sz * pl)
				var hx: Vector3 = Vector3(0.14, 0.0, 0.0)
				var hy: Vector3 = Vector3(0.0, 0.17, 0.0)
				var pc: Color = WOOD_DARK * 0.8
				pc.a = 1.0
				k.quad(c + e - hx - hy, c + e + hx - hy, c + e + hx + hy, c + e - hx + hy, pc, MeshKit.KIND_PLAIN, Vector3(0.0, 0.0, sz))
				for sx: float in [-1.0, 1.0]:
					k.quad(c - e + hx * sx - hy, c + e + hx * sx - hy, c + e + hx * sx + hy, c - e + hx * sx + hy, pc.darkened(0.15), MeshKit.KIND_PLAIN, Vector3(sx, 0.0, 0.0))
	return ridge + thick + snow_t * 1.1


## Fenêtre : cadre sombre, vitre (genre lumière), croisillons, appui enneigé, volets facultatifs.
static func window(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, uc: float, v0: float, w: float, h: float, shutter: Color = Color(0, 0, 0, 0), lintel: bool = true) -> void:
	var u0: float = uc - w * 0.5
	var u1: float = uc + w * 0.5
	k.wall_rect(o, r, n, u0 - 0.13, v0 - 0.13, u1 + 0.13, v0 + h + 0.13, 0.04, WOOD_DARK)
	glass(k, o, r, n, u0, v0, u1, v0 + h, 0.07)
	# Linteau en saillie (ombre portée sur la vitre : profondeur de l'embrasure).
	if lintel and not lite_windows:
		k.wall_rect(o, r, n, u0 - 0.18, v0 + h + 0.1, u1 + 0.18, v0 + h + 0.24, 0.11, WOOD_DARK * 0.85)
	if not lite_windows:
		k.wall_rect(o, r, n, uc - 0.05, v0, uc + 0.05, v0 + h, 0.09, WOOD_DARK)
		k.wall_rect(o, r, n, u0, v0 + h * 0.55 - 0.05, u1, v0 + h * 0.55 + 0.05, 0.09, WOOD_DARK)
	k.wall_rect(o, r, n, u0 - 0.16, v0 - 0.22, u1 + 0.16, v0 - 0.1, 0.14, SNOW, MeshKit.KIND_SNOW)
	if shutter.a > 0.0:
		var sw: float = w * 0.5 + 0.04
		k.wall_rect(o, r, n, u0 - 0.15 - sw, v0 - 0.08, u0 - 0.15, v0 + h + 0.08, 0.06, shutter)
		k.wall_rect(o, r, n, u1 + 0.15, v0 - 0.08, u1 + 0.15 + sw, v0 + h + 0.08, 0.06, shutter * 0.9)


## Vitre émissive : chaque vitre reçoit un seuil d'allumage (UV.x) et une nuance chaude propres,
## pour que le soir les fenêtres s'allument une à une et pas toutes au même ton (vie intérieure).
static func glass(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, u0: float, v0: float, u1: float, v1: float, off: float, shop: bool = false) -> void:
	var key: int = int(absf((k.xform * (o + r * u0)).dot(Vector3(3.17, 7.31, 5.03))) * 10.0) + int(v0 * 13.0)
	var lit: float = h01(key, 19) * 0.95   # 0 = s'allume dès le crépuscule … 0,95 = reste souvent éteinte
	if shop:
		lit = 0.005   # vitrine : éclairée de jour comme de nuit (BuildingView : seuil < 0,02)
	var col: Color = GLASS.lerp(Color(1.0, 0.62, 0.34), h01(key, 23) * 0.6).lerp(Color(1.0, 0.88, 0.70), h01(key, 29) * 0.35)
	var base: Vector3 = o + n * off
	var a: Vector3 = base + r * u0 + Vector3.UP * v0
	var b: Vector3 = base + r * u1 + Vector3.UP * v0
	var c: Vector3 = base + r * u1 + Vector3.UP * v1
	var d: Vector3 = base + r * u0 + Vector3.UP * v1
	k.tri(a, b, c, col, MeshKit.KIND_GLOW, n, lit, lit, lit)
	k.tri(a, c, d, col, MeshKit.KIND_GLOW, n, lit, lit, lit)


## Grande baie vitrée (meneaux tous les ~1,3 m).
static func bay(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, u0: float, u1: float, v0: float, v1: float) -> void:
	k.wall_rect(o, r, n, u0 - 0.15, v0 - 0.15, u1 + 0.15, v1 + 0.15, 0.04, WOOD_DARK)
	glass(k, o, r, n, u0, v0, u1, v1, 0.07, v0 < 3.0)   # baie de rez-de-chaussée = vitrine éclairée
	var count: int = maxi(1, int(round((u1 - u0) / 1.3)))
	for i: int in range(1, count):
		var u: float = lerpf(u0, u1, float(i) / count)
		k.wall_rect(o, r, n, u - 0.06, v0, u + 0.06, v1, 0.09, WOOD_DARK)
	k.wall_rect(o, r, n, u0 - 0.2, v0 - 0.24, u1 + 0.2, v0 - 0.12, 0.14, SNOW, MeshKit.KIND_SNOW)


## Porte (2,2 m sur 1,1 m, proportions réelles) avec imposte vitrée et lanterne.
static func door(k: MeshKit, o: Vector3, r: Vector3, n: Vector3, uc: float, v0: float, red: bool = false) -> void:
	var hw: float = 0.55
	var h: float = 2.2
	k.wall_rect(o, r, n, uc - hw - 0.14, v0, uc + hw + 0.14, v0 + h + 0.16, 0.04, WOOD_DARK)
	k.wall_rect(o, r, n, uc - hw, v0, uc + hw, v0 + h - 0.45, 0.07, RED if red else Color(0.45, 0.28, 0.17))
	glass(k, o, r, n, uc - hw, v0 + h - 0.38, uc + hw, v0 + h, 0.07)
	# Panneaux de la porte (deux caissons en creux).
	var pc: Color = (RED if red else Color(0.45, 0.28, 0.17)) * 0.78
	pc.a = 1.0
	k.wall_rect(o, r, n, uc - hw + 0.14, v0 + 0.25, uc + hw - 0.14, v0 + 0.85, 0.08, pc)
	k.wall_rect(o, r, n, uc - hw + 0.14, v0 + 1.05, uc + hw - 0.14, v0 + h - 0.6, 0.08, pc)
	var lp: Vector3 = o + r * (uc + hw + 0.45) + Vector3.UP * (v0 + h - 0.2) + n * 0.25
	lantern(k, lp)


static func lantern(k: MeshKit, at: Vector3) -> void:
	k.box(at, Vector3(0.14, 0.18, 0.14), GLASS, KIND_BULB)
	k.box(at + Vector3.UP * 0.23, Vector3(0.19, 0.05, 0.19), METAL_DARK)


## Fenêtres régulières sur un mur, pour chaque étage de [y0, y0 + floors × 3].
## [tall_from, tall_to[ : étages à portes-fenêtres (2,1 m) qui donnent sur les balcons.
static func window_rows(k: MeshKit, wall: Array, y0: float, floors: int, spacing: float, shutter: Color, skip_center: bool = false, w: float = 1.1, h: float = 1.35, tall_from: int = 99, tall_to: int = 99, lintel: bool = true) -> void:
	var length: float = wall[3]
	var count: int = maxi(1, int(round(length / spacing)))
	for f: int in floors:
		var tall: bool = f >= tall_from and f < tall_to
		var v0: float = y0 + f * STOREY + (0.3 if tall else 0.85)
		for i: int in count:
			var uc: float = length * (i + 0.5) / count
			if skip_center and f == 0 and absf(uc - length * 0.5) < 1.4:
				continue
			window(k, wall[0], wall[1], wall[2], uc, v0, w, 2.1 if tall else h, shutter, lintel)


## Balcon le long d'un mur : plancher, consoles, garde-corps à planches découpées, main courante enneigée.
static func balcony(k: MeshKit, wall: Array, u0: float, u1: float, y: float, depth: float, wood: Color) -> void:
	var o: Vector3 = wall[0]
	var r: Vector3 = wall[1]
	var n: Vector3 = wall[2]
	var a: Vector3 = o + r * u0 + Vector3.UP * y
	var b: Vector3 = o + r * u1 + Vector3.UP * y
	var fa: Vector3 = a + n * depth
	var fb: Vector3 = b + n * depth
	var t: Vector3 = Vector3.UP * 0.18
	k.quad(a + t, b + t, fb + t, fa + t, WOOD_DARK, MeshKit.KIND_PLAIN, Vector3.UP)
	k.quad(a, b, fb, fa, WOOD_DARK * 0.7, MeshKit.KIND_PLAIN, Vector3.DOWN)
	k.quad(fa, fb, fb + t, fa + t, WOOD_DARK, MeshKit.KIND_PLAIN, n)
	var rail: float = 1.05
	var slat: float = 0.46
	var count: int = int((u1 - u0) / slat)
	for i: int in count:
		var s0: Vector3 = fa + r * (i * slat) + t
		var notch: float = 0.16 if i % 2 == 1 else 0.0
		var col: Color = wood * (1.08 if i % 2 == 0 else 0.92)
		col.a = 1.0
		k.quad(s0, s0 + r * slat, s0 + r * slat + Vector3.UP * (rail - notch), s0 + Vector3.UP * (rail - notch), col, MeshKit.KIND_PLAIN, n)
		# Planche découpée (ajourée) : jour sombre en losange au milieu d'une planche haute sur deux.
		if i % 4 == 0:
			var cm: Vector3 = s0 + r * (slat * 0.5) + Vector3.UP * (rail * 0.55) + n * 0.02
			k.quad(cm - Vector3.UP * 0.2, cm + r * 0.11, cm + Vector3.UP * 0.2, cm - r * 0.11, WOOD_DARK * 0.45, MeshKit.KIND_PLAIN, n)
	# Dos du garde-corps : un seul panneau sombre (au lieu d'un dos par planche).
	var back_top: float = rail - 0.16
	k.quad(fa + t, fa + t + r * (count * slat), fa + t + r * (count * slat) + Vector3.UP * back_top, fa + t + Vector3.UP * back_top, wood * 0.55, MeshKit.KIND_PLAIN, -n)
	var mid: Vector3 = (fa + fb) * 0.5 + Vector3.UP * (rail + 0.22)
	var half_len: float = (u1 - u0) * 0.5
	var bx: Basis = Basis(r, Vector3.UP, n)
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(bx, mid)
	k.box(Vector3.ZERO, Vector3(half_len + 0.06, 0.06, 0.09), WOOD_DARK)
	k.box(Vector3(0, 0.11, 0), Vector3(half_len + 0.03, 0.06, 0.11), SNOW, MeshKit.KIND_SNOW)
	k.xform = saved
	for u: float in [u0 + 0.3, (u0 + u1) * 0.5, u1 - 0.3]:
		var c: Vector3 = o + r * u + Vector3.UP * (y - 0.35) + n * (depth * 0.4)
		k.xform = saved * Transform3D(bx, c)
		k.box(Vector3.ZERO, Vector3(0.1, 0.3, depth * 0.4), WOOD_DARK)
		k.xform = saved


## Auvent rayé (rouge alpin / crème) le long d'un mur, de u0 à u1, accroché à la hauteur y.
static func awning(k: MeshKit, wall: Array, u0: float, u1: float, y: float, depth: float, striped: bool = true) -> void:
	var o: Vector3 = wall[0]
	var r: Vector3 = wall[1]
	var n: Vector3 = wall[2]
	var drop: float = depth * 0.45
	var stripe: float = 0.7
	var count: int = maxi(1, int(round((u1 - u0) / stripe)))
	var sw: float = (u1 - u0) / count
	for i: int in count:
		var a: float = u0 + i * sw
		var col: Color = RED if (i % 2 == 0 or not striped) else CREAM
		var p0: Vector3 = o + r * a + Vector3.UP * y + n * 0.05
		var p1: Vector3 = p0 + r * sw
		var q0: Vector3 = p0 + n * depth - Vector3.UP * drop
		var q1: Vector3 = p1 + n * depth - Vector3.UP * drop
		k.quad(p0, p1, q1, q0, col, MeshKit.KIND_PLAIN, Vector3.UP + n * 0.5)
		k.quad(p0, p1, q1, q0, col * 0.72, MeshKit.KIND_PLAIN, -Vector3.UP - n * 0.5)
		# Lambrequin (bande verticale à l'avant).
		k.quad(q0, q1, q1 - Vector3.UP * 0.35, q0 - Vector3.UP * 0.35, col * 0.92, MeshKit.KIND_PLAIN, n)
		k.quad(q0, q1, q1 - Vector3.UP * 0.35, q0 - Vector3.UP * 0.35, col * 0.7, MeshKit.KIND_PLAIN, -n)


## Cheminée en pierre posée sur le toit ; renvoie le point de sortie de la fumée.
static func chimney(k: MeshKit, x: float, z: float, roof_y: float, top_y: float) -> Vector3:
	var hh: float = (top_y - roof_y + 0.8) * 0.5
	k.box(Vector3(x, top_y - hh, z), Vector3(0.45, hh, 0.45), STONE, MeshKit.KIND_PLAIN, true, STONE * 0.92)
	# Chapeau savoyard : bouche sombre, petite toiture à deux pans enneigée posée au-dessus.
	k.quad(Vector3(x - 0.34, top_y + 0.01, z - 0.34), Vector3(x + 0.34, top_y + 0.01, z - 0.34),
			Vector3(x + 0.34, top_y + 0.01, z + 0.34), Vector3(x - 0.34, top_y + 0.01, z + 0.34), STONE_DEEP * 0.6, MeshKit.KIND_PLAIN, Vector3.UP)
	var y0: float = top_y + 0.16
	var a: Vector3 = Vector3(x - 0.62, y0, z - 0.6)
	var b: Vector3 = Vector3(x + 0.62, y0, z - 0.6)
	var ra: Vector3 = Vector3(x, y0 + 0.42, z - 0.6)
	var dz: Vector3 = Vector3(0, 0, 1.2)
	k.quad(a, ra, ra + dz, a + dz, STONE_DARK, MeshKit.KIND_PLAIN, Vector3(-1, 1.4, 0))
	k.quad(b, ra, ra + dz, b + dz, STONE_DARK, MeshKit.KIND_PLAIN, Vector3(1, 1.4, 0))
	var sn: Vector3 = Vector3(0, 0.12, 0)
	k.quad(a + sn * 0.6 + Vector3(0.08, 0, 0.05), ra + sn, ra + sn + dz - Vector3(0, 0, 0.1), a + sn * 0.6 + dz + Vector3(0.08, 0, -0.05), SNOW, MeshKit.KIND_SNOW, Vector3(-1, 1.4, 0))
	k.quad(b + sn * 0.6 - Vector3(0.08, 0, -0.05), ra + sn, ra + sn + dz - Vector3(0, 0, 0.1), b + sn * 0.6 + dz - Vector3(0.08, 0, 0.05), SNOW, MeshKit.KIND_SNOW, Vector3(1, 1.4, 0))
	return Vector3(x, top_y + 0.5, z)


## Enseigne ronde à pictogramme (disque de couleur, liseré bois, pictogramme crème), face vers +z
## (dans le repère `at`), dos uni. `radius` en mètres.
static func sign_plate(k: MeshKit, at: Transform3D, radius: float, col: Color, glyph: String) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * at
	var segs: int = 12
	var ring: float = radius * 1.14
	for i: int in segs:
		var a0: float = TAU * i / segs
		var a1: float = TAU * (i + 1) / segs
		var p0: Vector3 = Vector3(cos(a0), sin(a0), 0.0)
		var p1: Vector3 = Vector3(cos(a1), sin(a1), 0.0)
		k.quad(p0 * radius + Vector3(0, 0, 0.12), p1 * radius + Vector3(0, 0, 0.12), p1 * ring + Vector3(0, 0, 0.08), p0 * ring + Vector3(0, 0, 0.08), WOOD_DARK, MeshKit.KIND_PLAIN, Vector3.BACK)
		k.quad(p0 * ring + Vector3(0, 0, 0.08), p1 * ring + Vector3(0, 0, 0.08), p1 * ring + Vector3(0, 0, -0.08), p0 * ring + Vector3(0, 0, -0.08), WOOD_DARK, MeshKit.KIND_PLAIN, (p0 + p1))
		k.tri(Vector3(0, 0, 0.12), p0 * radius + Vector3(0, 0, 0.12), p1 * radius + Vector3(0, 0, 0.12), col, KIND_SIGN, Vector3.BACK)
		k.tri(Vector3(0, 0, -0.08), p0 * ring + Vector3(0, 0, -0.08), p1 * ring + Vector3(0, 0, -0.08), col * 0.8, KIND_SIGN, Vector3.FORWARD)
	var tris: PackedVector2Array = BuildingGlyphs.triangles(glyph)
	var gs: float = radius * 0.68
	for i: int in range(0, tris.size(), 3):
		k.tri(Vector3(tris[i].x * gs, tris[i].y * gs, 0.16), Vector3(tris[i + 1].x * gs, tris[i + 1].y * gs, 0.16),
				Vector3(tris[i + 2].x * gs, tris[i + 2].y * gs, 0.16), CREAM, KIND_SIGN, Vector3.BACK)
	k.xform = saved


## Mât d'enseigne : poteau sombre + enseigne ronde au sommet. Renvoie le haut de l'enseigne.
static func sign_post(k: MeshKit, at: Vector3, height: float, radius: float, col: Color, glyph: String, yaw: float = 0.0) -> Vector3:
	k.box(at + Vector3(0, 0.2, 0), Vector3(0.32, 0.2, 0.32), STONE_DARK)
	k.box(at + Vector3(0, height * 0.5, 0), Vector3(0.11, height * 0.5, 0.11), METAL_DARK, KIND_METAL)
	var c: Vector3 = at + Vector3(0, height + radius * 0.9, 0)
	sign_plate(k, Transform3D(Basis(Vector3.UP, yaw), c), radius, col, glyph)
	k.box(c + Vector3(0, radius * 1.18, 0), Vector3(radius * 0.5, 0.08, 0.14), SNOW, MeshKit.KIND_SNOW)
	return c + Vector3(0, radius * 1.2, 0)


## Lampadaire : socle, poteau sombre, lanterne chaude, chapeau enneigé.
static func lamp(k: MeshKit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.2, 0), Vector3(0.28, 0.2, 0.28), STONE_DARK)
	k.box(at + Vector3(0, 1.9, 0), Vector3(0.08, 1.6, 0.08), METAL_DARK, KIND_METAL)
	k.box(at + Vector3(0, 3.6, 0), Vector3(0.22, 0.26, 0.22), GLASS, KIND_BULB)
	k.box(at + Vector3(0, 3.92, 0), Vector3(0.32, 0.07, 0.32), METAL_DARK)
	k.box(at + Vector3(0, 4.04, 0), Vector3(0.27, 0.07, 0.27), SNOW, MeshKit.KIND_SNOW)


## Mât et drapeau de la station (rouge alpin, sans logo).
static func flag(k: MeshKit, at: Vector3, height: float, col: Color = RED) -> void:
	k.box(at + Vector3(0, height * 0.5, 0), Vector3(0.07, height * 0.5, 0.07), CREAM * 0.9)
	k.box(at + Vector3(0, height + 0.08, 0), Vector3(0.12, 0.08, 0.12), GLASS * 0.8)
	var top: Vector3 = at + Vector3(0.07, height - 0.1, 0)
	var a: Vector3 = top
	var b: Vector3 = top + Vector3(2.0, -0.15, 0.25)
	var c: Vector3 = top + Vector3(2.0, -1.35, 0.25)
	var dd: Vector3 = top + Vector3(0, -1.3, 0)
	k.quad(a, b, c, dd, col, MeshKit.KIND_PLAIN, Vector3.BACK)
	k.quad(a, b, c, dd, col * 0.75, MeshKit.KIND_PLAIN, Vector3.FORWARD)
	# Bande crème (deux tons, sans emblème).
	var m0: Vector3 = a.lerp(dd, 0.42)
	var m1: Vector3 = b.lerp(c, 0.42)
	var m2: Vector3 = b.lerp(c, 0.58)
	var m3: Vector3 = a.lerp(dd, 0.58)
	k.quad(m0, m1, m2, m3, CREAM, MeshKit.KIND_PLAIN, Vector3.BACK)


## Guirlande lumineuse entre a et b (ampoules chaudes le long d'une chaînette).
static func string_lights(k: MeshKit, a: Vector3, b: Vector3, sag: float, bulbs: int) -> void:
	for i: int in bulbs:
		var t: float = (i + 0.5) / bulbs
		var p: Vector3 = a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		bulb(k, p, 0.11, GLASS, KIND_BULB)
	# Fil : fine bande sombre.
	var steps: int = 6
	for i: int in steps:
		var t0: float = float(i) / steps
		var t1: float = float(i + 1) / steps
		var p0: Vector3 = a.lerp(b, t0) - Vector3.UP * sag * 4.0 * t0 * (1.0 - t0)
		var p1: Vector3 = a.lerp(b, t1) - Vector3.UP * sag * 4.0 * t1 * (1.0 - t1)
		k.quad(p0, p1, p1 + Vector3.UP * 0.05, p0 + Vector3.UP * 0.05, METAL_DARK, MeshKit.KIND_PLAIN, Vector3.BACK)
		k.quad(p0, p1, p1 + Vector3.UP * 0.05, p0 + Vector3.UP * 0.05, METAL_DARK, MeshKit.KIND_PLAIN, Vector3.FORWARD)


## Petite pierre facettée (bipyramide à base triangulaire, 6 triangles) : ampoule, boule de sapin.
static func bulb(k: MeshKit, c: Vector3, r: float, col: Color, kind: float = MeshKit.KIND_PLAIN) -> void:
	var top: Vector3 = c + Vector3(0, r * 1.2, 0)
	var bot: Vector3 = c - Vector3(0, r * 1.2, 0)
	var ring: Array[Vector3] = []
	for i: int in 3:
		var a: float = TAU * i / 3.0 + 0.5
		ring.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
	for i: int in 3:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 3]
		var out: Vector3 = ((a + b) * 0.5 - c)
		k.tri(a, b, top, col, kind, out + Vector3.UP * r)
		k.tri(a, b, bot, col * 0.85, kind, out - Vector3.UP * r)


## Parasol rayé + table (terrasse).
static func parasol(k: MeshKit, at: Vector3, col: Color = RED) -> void:
	k.box(at + Vector3(0, 0.45, 0), Vector3(0.55, 0.04, 0.55), WOOD_DARK)
	k.box(at + Vector3(0, 0.22, 0), Vector3(0.06, 0.22, 0.06), WOOD_DARK)
	for sx: float in [-0.85, 0.85]:
		k.box(at + Vector3(sx, 0.25, 0), Vector3(0.18, 0.04, 0.45), WOOD)
	k.box(at + Vector3(0, 1.35, 0), Vector3(0.05, 1.35, 0.05), WOOD_DARK)
	var segs: int = 8
	var r: float = 1.6
	var tip: Vector3 = at + Vector3(0, 2.95, 0)
	for i: int in segs:
		var a0: float = TAU * i / segs
		var a1: float = TAU * (i + 1) / segs
		var p0: Vector3 = at + Vector3(cos(a0) * r, 2.35, sin(a0) * r)
		var p1: Vector3 = at + Vector3(cos(a1) * r, 2.35, sin(a1) * r)
		var c: Color = col if i % 2 == 0 else CREAM
		k.tri(tip, p0, p1, c, MeshKit.KIND_PLAIN, Vector3.UP)
		k.tri(tip, p0, p1, c * 0.6, MeshKit.KIND_PLAIN, Vector3.DOWN)


## Râtelier à skis : barre et paires de skis dressées, couleurs de la palette des vestes.
static func ski_rack(k: MeshKit, at: Vector3, length: float, seed_value: int, yaw: float = 0.0) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	k.box(Vector3(0, 0.9, 0), Vector3(length * 0.5, 0.06, 0.1), WOOD_DARK)
	for sx: float in [-length * 0.5, length * 0.5]:
		k.box(Vector3(sx, 0.5, 0), Vector3(0.08, 0.5, 0.08), WOOD_DARK)
	var count: int = int(length / 0.42)
	for i: int in count:
		var x: float = -length * 0.5 + 0.2 + i * 0.42
		var col: Color = JACKETS[SimRng.hash2(i, seed_value, 77) % JACKETS.size()]
		var tilt: Basis = Basis(Vector3.RIGHT, -0.18)
		k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at) * Transform3D(tilt, Vector3(x, 0.85, 0.12))
		k.box(Vector3(-0.07, 0, 0), Vector3(0.05, 0.85, 0.03), col)
		k.box(Vector3(0.07, 0, 0), Vector3(0.05, 0.85, 0.03), col * 0.85)
		k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	k.xform = saved


## Petite voiture (caisse, habitacle vitré, neige sur le toit), longueur selon z.
static func car(k: MeshKit, at: Vector3, yaw: float, col: Color) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	k.box(Vector3(0, 0.55, 0), Vector3(0.9, 0.35, 2.0), col)
	k.box(Vector3(0, 1.12, -0.15), Vector3(0.8, 0.26, 1.1), Color(0.16, 0.2, 0.27), MeshKit.KIND_PLAIN)
	k.box(Vector3(0, 1.42, -0.15), Vector3(0.78, 0.06, 1.05), SNOW, MeshKit.KIND_SNOW)
	for p: Vector2 in [Vector2(-0.82, 1.3), Vector2(0.82, 1.3), Vector2(-0.82, -1.3), Vector2(0.82, -1.3)]:
		k.box(Vector3(p.x, 0.3, p.y), Vector3(0.12, 0.3, 0.34), METAL_DARK)
	k.xform = saved


## Parvis / dalle : dessus en neige tassée à y, jupe en pierre jusqu'à -foundation.
static func pad(k: MeshKit, w: float, d: float, y: float, foundation: float, col: Color = TRODDEN) -> void:
	var hx: float = w * 0.5
	var hz: float = d * 0.5
	k.quad(Vector3(-hx, y, -hz), Vector3(hx, y, -hz), Vector3(hx, y, hz), Vector3(-hx, y, hz), col, MeshKit.KIND_PLAIN, Vector3.UP)
	for wl: Array in walls(w, d):
		k.wall_rect(wl[0], wl[1], wl[2], 0.0, -foundation, wl[3], y, 0.0, STONE * 0.9)
	# Bordure de neige (petit talus) pour fondre la dalle dans le paysage.
	for wl: Array in walls(w, d):
		var o: Vector3 = wl[0]
		var r: Vector3 = wl[1]
		var n: Vector3 = wl[2]
		var length: float = wl[3]
		var a: Vector3 = o + Vector3.UP * y
		var b: Vector3 = a + r * length
		k.quad(a, b, b + n * 0.6 + Vector3.UP * 0.15, a + n * 0.6 + Vector3.UP * 0.15, SNOW * 0.97, MeshKit.KIND_SNOW, Vector3.UP + n)
		k.quad(a + n * 0.6 + Vector3.UP * 0.15, b + n * 0.6 + Vector3.UP * 0.15, b + n * 1.4 - Vector3.UP * (foundation + 0.2), a + n * 1.4 - Vector3.UP * (foundation + 0.2), SNOW, MeshKit.KIND_SNOW, Vector3.UP + n)


## Barrière basse (piquets et lisses) de a à b.
static func fence(k: MeshKit, a: Vector3, b: Vector3, col: Color = WOOD, red_tops: bool = false) -> void:
	var length: float = a.distance_to(b)
	var count: int = maxi(1, int(length / 1.6))
	for i: int in count + 1:
		var p: Vector3 = a.lerp(b, float(i) / count)
		k.box(p + Vector3(0, 0.45, 0), Vector3(0.07, 0.45, 0.07), RED if (red_tops and i % 2 == 0) else col * 0.8)
	var dir: Vector3 = (b - a).normalized()
	var side: Vector3 = dir.cross(Vector3.UP)
	for y: float in [0.4, 0.75]:
		var p0: Vector3 = a + Vector3.UP * y
		var p1: Vector3 = b + Vector3.UP * y
		k.quad(p0, p1, p1 + Vector3.UP * 0.1, p0 + Vector3.UP * 0.1, col, MeshKit.KIND_PLAIN, side)
		k.quad(p0, p1, p1 + Vector3.UP * 0.1, p0 + Vector3.UP * 0.1, col * 0.8, MeshKit.KIND_PLAIN, -side)
