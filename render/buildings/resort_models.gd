class_name ResortModels
extends RefCounted
## Modèles de l'étape 6 (contenu) : restaurant d'altitude, magasin de sport, bar après-ski, résidence de
## tourisme, hôtel de luxe, centre aquatique, gare des navettes, poste de secours ; et la « parure de
## prestige » des niveaux 4 et 5 (lanternes de laiton, tapis rouge, couronne dorée, illuminations).
## Même repère et même kit que BuildingModels / TourismModels (centre de l'emprise, y = 0 au sol fini,
## façade vers +Z, couleurs par sommet, un seul maillage). Budget : < 3 000 triangles par bâtiment.

const GOLD: Color = Color(0.86, 0.68, 0.24)
const GOLD_DARK: Color = Color(0.62, 0.46, 0.14)
const BRASS: Color = Color(0.78, 0.62, 0.30)
const GLASS_DAY: Color = Color(0.62, 0.78, 0.86)
const BUS_COL: Color = Color(0.20, 0.52, 0.36)
const RESCUE: Color = Color(0.86, 0.16, 0.18)


## Construit le type s'il appartient à ce lot ; renvoie faux sinon (l'appelant passe la main).
static func build(k: MeshKit, type_id: String, lv: int, foundation: float, seed_value: int, col: Color,
		glyph: String, info: Dictionary) -> bool:
	match type_id:
		BuildingCatalog.ALTITUDE_RESTAURANT:
			_altitude_restaurant(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SPORT_SHOP:
			_sport_shop(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.APRES_SKI:
			_apres_ski(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.RESIDENCE:
			_residence(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.LUXURY_HOTEL:
			_luxury_hotel(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.AQUATIC:
			_aquatic(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SHUTTLE:
			_shuttle(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.FIRST_AID:
			_first_aid(k, lv, foundation, seed_value, col, glyph, info)
		_:
			return false
	return true


# --- Parure de prestige (niveaux 4 et 5) ----------------------------------------------------------
## Niveau 4 : lanternes de laiton sur l'avant, tapis rouge devant l'entrée, deux sapins décorés.
## Niveau 5 : en plus, couronne dorée au-dessus de l'enseigne, guirlande dorée et drapeaux or.
static func prestige(k: MeshKit, level: int, size: Vector2, seed_value: int, info: Dictionary) -> void:
	if level < 4:
		return
	var hx: float = size.x * 0.5 - 0.9
	var fz: float = size.y * 0.5 - 0.7
	# Tapis rouge et lanternes de laiton de part et d'autre.
	k.box(Vector3(0, 0.03, fz - 0.9), Vector3(1.0, 0.03, 1.1), BuildingKit.RED)
	for sx: float in [-1.6, 1.6]:
		_brass_lantern(k, Vector3(sx, 0, fz - 0.2))
	if BuildingModels.ctx.is_empty():   # personnalisé : la parure des équipements remplace les sapins
		for sx2: float in [-hx, hx]:
			TourismModels.fir(k, Vector3(sx2, 0, fz - 0.4), 2.6, 2, seed_value + int(sx2))
	if level < 5:
		return
	var pin: Vector3 = info.get("pin", Vector3(0, 10, 0))
	if not bool(info.get("crowned", false)):
		info["pin"] = crown(k, pin + Vector3(0, 0.3, 0), 1.0)
		info["crowned"] = true
	for sx3: float in [-hx + 1.6, hx - 1.6]:
		BuildingKit.flag(k, Vector3(sx3, 0, fz - 0.3), 8.5, GOLD)
	BuildingKit.string_lights(k, Vector3(-hx, 3.0, fz), Vector3(hx, 3.0, fz), 0.35, 12 if BuildingModels.ctx.is_empty() else 6)


## Lanterne de laiton sur pied (plus basse et plus chaude qu'un lampadaire).
static func _brass_lantern(k: MeshKit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.15, 0), Vector3(0.22, 0.15, 0.22), BuildingKit.STONE_DARK)
	k.box(at + Vector3(0, 1.0, 0), Vector3(0.06, 0.85, 0.06), GOLD_DARK, BuildingKit.KIND_METAL)
	k.box(at + Vector3(0, 2.0, 0), Vector3(0.2, 0.24, 0.2), BuildingKit.GLASS, BuildingKit.KIND_BULB)
	k.box(at + Vector3(0, 2.3, 0), Vector3(0.26, 0.06, 0.26), GOLD)


## Couronne dorée (5 pointes) centrée en c ; renvoie son sommet.
static func crown(k: MeshKit, c: Vector3, r: float) -> Vector3:
	var segs: int = 10
	for i: int in segs:
		var a0: float = TAU * i / segs
		var a1: float = TAU * (i + 1) / segs
		var p0: Vector3 = c + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1: Vector3 = c + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var out: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		var h: float = r * (1.1 if i % 2 == 0 else 0.55)
		k.quad(p0 + Vector3.UP * r * 0.5, p1 + Vector3.UP * r * 0.5, p1, p0, GOLD, BuildingKit.KIND_METAL, out)
		k.tri(p0 + Vector3.UP * r * 0.5, p0.lerp(p1, 0.5) + Vector3.UP * (r * 0.5 + h), p1 + Vector3.UP * r * 0.5, GOLD, BuildingKit.KIND_METAL, out)
		k.tri(p1 + Vector3.UP * r * 0.5, p0.lerp(p1, 0.5) + Vector3.UP * (r * 0.5 + h), p0 + Vector3.UP * r * 0.5, GOLD_DARK, BuildingKit.KIND_METAL, -out)
	BuildingKit.bulb(k, c + Vector3(0, r * 0.4, 0), r * 0.32, BuildingKit.RED)
	return c + Vector3(0, r * 1.8, 0)


# --- Restaurant d'altitude : refuge de pierre et terrasse panoramique ----------------------------
static func _altitude_restaurant(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var w: float = 10.0
	var cx: float = -6.4
	var shutter: Color = BuildingKit.RED if lv >= 2 else BuildingKit.WOOD_DARK
	var b: Dictionary = BuildingModels.body(k, Vector3(cx, 0, -0.8), w, 8.6, 1.8, 1 if lv < 3 else 2, true, foundation, seed_value,
			{"shutter": shutter, "front_windows": lv < 2, "door": "front", "spacing": 3.0, "stucco_floors": 1, "stucco": BuildingKit.STONE})
	BuildingModels._add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	if lv >= 2:
		# Grande salle vitrée (baies panoramiques).
		BuildingKit.bay(k, front[0], front[1], front[2], 0.5, length * 0.5 - 1.1, 2.1, 4.4)
		BuildingKit.bay(k, front[0], front[1], front[2], length * 0.5 + 1.1, length - 0.5, 2.1, 4.4)
	k.xform = saved
	info["pin"] = BuildingModels._roof_sign(k, Vector3(cx, float(b["ridge_top"]) - 0.3, -0.8), 1.7 + 0.2 * lv, col, glyph)
	# Terrasse en bois sur pilotis (le plancher reste à niveau même sur la pente).
	var tx0: float = cx + w * 0.5 + 0.3
	var tx1: float = 11.4
	var tz0: float = -5.4
	var tz1: float = 5.4
	var deck_y: float = 1.2
	k.box(Vector3((tx0 + tx1) * 0.5, deck_y - 0.12, (tz0 + tz1) * 0.5), Vector3((tx1 - tx0) * 0.5, 0.12, (tz1 - tz0) * 0.5),
			BuildingKit.WOOD_NEW, MeshKit.KIND_PLAIN, true, BuildingKit.WOOD_DARK)
	for px: float in [tx0 + 0.4, (tx0 + tx1) * 0.5, tx1 - 0.4]:
		for pz: float in [tz0 + 0.4, tz1 - 0.4]:
			k.box(Vector3(px, (deck_y - foundation - 0.24) * 0.5, pz), Vector3(0.14, (deck_y + foundation) * 0.5, 0.14), BuildingKit.WOOD_DARK)
	BuildingKit.fence(k, Vector3(tx0, deck_y, tz1), Vector3(tx1, deck_y, tz1), BuildingKit.WOOD)
	BuildingKit.fence(k, Vector3(tx1, deck_y, tz0), Vector3(tx1, deck_y, tz1), BuildingKit.WOOD)
	BuildingKit.fence(k, Vector3(tx0, deck_y, tz0), Vector3(tx1, deck_y, tz0), BuildingKit.WOOD)
	var spots: Array[Vector3] = [Vector3(tx0 + 2.6, deck_y, 2.6), Vector3(tx1 - 2.6, deck_y, -2.2)]
	if lv >= 2:
		spots.append(Vector3(tx1 - 2.6, deck_y, 2.8))
	for i: int in spots.size():
		BuildingKit.parasol(k, spots[i], BuildingKit.RED if i % 2 == 0 else col)
	if lv >= 2:
		for i2: int in 3:
			TourismModels._lounger(k, Vector3(tx0 + 1.6 + i2 * 1.5, deck_y, -3.6), PI)
	if lv >= 3:
		# Longue-vue, brise-vent vitré, drapeaux.
		var tel: Vector3 = Vector3(tx1 - 1.0, deck_y, tz1 - 1.0)
		k.box(tel + Vector3(0, 0.6, 0), Vector3(0.07, 0.6, 0.07), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
		k.box(tel + Vector3(0, 1.3, -0.1), Vector3(0.16, 0.16, 0.42), BRASS, BuildingKit.KIND_METAL)
		k.box(Vector3(tx1 + 0.05, deck_y + 0.95, 0.0), Vector3(0.04, 0.55, (tz1 - tz0) * 0.5 - 0.6), GLASS_DAY)
		BuildingKit.flag(k, Vector3(tx0 + 0.4, deck_y, tz1 - 0.4), 7.5)
		BuildingKit.flag(k, Vector3(cx - w * 0.5 + 0.4, 0, 5.2), 7.5)


# --- Magasin de sport : vitrine, râtelier de skis neufs, enseigne bleue ---------------------------
static func _sport_shop(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 1 if lv < 2 else 2
	var b: Dictionary = BuildingModels.body(k, Vector3(-0.4, 0, -1.2), 8.4, 7.0, 0.8, floors, false, foundation, seed_value,
			{"shutter": BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0), "front_windows": false, "door": "none"})
	BuildingModels._add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var sf: Array = b["stone_front"]
	BuildingKit.bay(k, front[0], front[1], front[2], 0.5, 5.6, 0.95, 2.8)
	BuildingKit.door(k, sf[0], sf[1], sf[2], 7.0, 0.0, false)
	# Bandeau d'enseigne bleu au-dessus de la vitrine.
	k.wall_rect(front[0], front[1], front[2], 0.3, 2.95, 8.1, 3.5, 0.12, col)
	if floors >= 2:
		if lv >= 3:
			BuildingKit.bay(k, front[0], front[1], front[2], 0.8, 7.6, 4.2, 5.8)
		else:
			BuildingKit.window_rows(k, front, 3.8, 1, 2.8, BuildingKit.RED)
	k.xform = saved
	info["pin"] = BuildingKit.sign_post(k, Vector3(4.6, 0, 4.4), 3.2, 1.1 + 0.15 * lv, col, glyph)
	BuildingKit.ski_rack(k, Vector3(-1.5, 0, 3.6), 3.6, seed_value)
	if lv >= 2:
		BuildingKit.lamp(k, Vector3(-4.8, 0, 4.6))
		# Mannequin en veste (silhouette simple) devant la vitrine.
		k.box(Vector3(2.2, 0.9, 3.0), Vector3(0.22, 0.6, 0.15), col * 1.1, MeshKit.KIND_PLAIN)
		k.box(Vector3(2.2, 1.65, 3.0), Vector3(0.13, 0.13, 0.13), BuildingKit.SKIN)
	if lv >= 3:
		BuildingKit.flag(k, Vector3(-5.0, 0, 2.0), 7.0, col)
		BuildingKit.flag(k, Vector3(5.0, 0, 1.0), 7.0, BuildingKit.RED)


# --- Bar après-ski : chalet-bar, tonneaux, braseros, guirlandes ------------------------------------
static func _apres_ski(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = BuildingModels.body(k, Vector3(-1.8, 0, -2.2), 7.4, 6.0, 0.7, 1, true, foundation, seed_value,
			{"shutter": BuildingKit.RED, "front_windows": false, "door": "none", "wood": BuildingKit.WOOD_DARK * 1.1})
	BuildingModels._add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	# Comptoir ouvert sur la terrasse.
	BuildingKit.bay(k, front[0], front[1], front[2], 0.6, length - 0.6, 1.4, 2.7)
	k.wall_rect(front[0], front[1], front[2], 0.4, 0.6, length - 0.4, 1.4, 0.5, BuildingKit.WOOD)
	BuildingKit.awning(k, front, 0.0, length, 3.3, 1.6, true)
	k.xform = saved
	info["pin"] = BuildingModels._roof_sign(k, Vector3(-1.8, float(b["ridge_top"]) - 0.3, -2.2), 1.3 + 0.2 * lv, col, glyph)
	# Terrasse : tonneaux-tables et tabourets.
	var tables: Array[Vector3] = [Vector3(-3.6, 0, 3.0), Vector3(-0.6, 0, 3.6), Vector3(2.6, 0, 2.6)]
	if lv >= 2:
		tables.append(Vector3(3.8, 0, -1.2))
	for t: Vector3 in tables:
		k.box(t + Vector3(0, 0.5, 0), Vector3(0.38, 0.5, 0.38), BuildingKit.WOOD, MeshKit.KIND_PLAIN, true, BuildingKit.WOOD_DARK)
		k.box(t + Vector3(0, 1.03, 0), Vector3(0.44, 0.03, 0.44), BuildingKit.WOOD_DARK)
		for s: float in [-0.9, 0.9]:
			k.box(t + Vector3(s, 0.35, 0), Vector3(0.18, 0.35, 0.18), BuildingKit.WOOD_DARK)
	BuildingKit.string_lights(k, Vector3(-5.4, 3.0, 4.8), Vector3(5.4, 3.0, 4.8), 0.5, 10)
	if lv >= 2:
		# Braseros (lueur chaude) et deuxième guirlande.
		for bp: Vector3 in [Vector3(1.0, 0, 4.6), Vector3(4.6, 0, 1.4)]:
			k.box(bp + Vector3(0, 0.45, 0), Vector3(0.1, 0.45, 0.1), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
			k.box(bp + Vector3(0, 1.0, 0), Vector3(0.4, 0.12, 0.4), BuildingKit.GLASS, MeshKit.KIND_GLOW)
		BuildingKit.string_lights(k, Vector3(1.8, 3.2, -4.6), Vector3(5.4, 2.9, 4.8), 0.4, 8)
	if lv >= 3:
		# Petite scène et enceintes.
		k.box(Vector3(4.0, 0.25, -3.6), Vector3(1.6, 0.25, 1.4), BuildingKit.WOOD_DARK)
		for sx: float in [2.7, 5.3]:
			k.box(Vector3(sx, 1.1, -4.4), Vector3(0.3, 0.6, 0.3), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
		BuildingKit.flag(k, Vector3(-5.3, 0, 4.9), 7.0, col)


# --- Résidence de tourisme : long immeuble crépi à balcons filants --------------------------------
static func _residence(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = lv + 1
	var b: Dictionary = BuildingModels.body(k, Vector3(0, 0, -0.8), 21.0, 8.6, 0.9, floors, true, foundation, seed_value,
			{"shutter": BuildingKit.WOOD_DARK * 1.2, "door": "none", "spacing": 3.0, "stucco_floors": floors - 1,
			"stucco": BuildingKit.CREAM})
	BuildingModels._add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var sf: Array = b["stone_front"]
	var length: float = front[3]
	BuildingKit.door(k, sf[0], sf[1], sf[2], length * 0.5, 0.85, false)
	for f: int in range(1, floors):
		BuildingKit.balcony(k, front, 0.6, length * 0.5 - 1.2, 0.9 + f * BuildingKit.STOREY - 0.05, 1.1, BuildingKit.WOOD)
		BuildingKit.balcony(k, front, length * 0.5 + 1.2, length - 0.6, 0.9 + f * BuildingKit.STOREY - 0.05, 1.1, BuildingKit.WOOD)
	k.xform = saved
	info["pin"] = BuildingModels._roof_sign(k, Vector3(0, float(b["ridge_top"]) - 0.3, -0.8), 1.5 + 0.2 * lv, col, glyph)
	var fz: float = 3.5
	# Local à skis (niveau 2) : petite annexe accolée avec râtelier.
	if lv >= 2:
		BuildingKit.ski_rack(k, Vector3(-7.0, 0, fz + 1.4), 3.2, seed_value)
		BuildingKit.lamp(k, Vector3(-3.0, 0, fz + 1.8))
		BuildingKit.lamp(k, Vector3(3.0, 0, fz + 1.8))
	if lv >= 3:
		# Cage d'ascenseur vitrée sur le pignon et jardinières.
		var eave: float = b["eave"]
		k.box(Vector3(10.9, eave * 0.5, -0.8), Vector3(0.7, eave * 0.5, 0.9), GLASS_DAY, MeshKit.KIND_PLAIN, true, BuildingKit.METAL)
		k.box(Vector3(10.9, eave + 0.1, -0.8), Vector3(0.8, 0.1, 1.0), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		for x: float in [-9.0, 7.5]:
			k.box(Vector3(x, 0.35, fz + 1.0), Vector3(1.0, 0.35, 0.4), BuildingKit.WOOD)
			TourismModels.fir(k, Vector3(x, 0.6, fz + 1.0), 1.6, 0, seed_value + int(x))


# --- Hôtel de luxe : deux ailes de pierre et bois, cour d'honneur, tourelle -----------------------
static func _luxury_hotel(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 3
	var opts: Dictionary = {"shutter": BuildingKit.RED, "door": "none", "spacing": 4.4, "stucco_floors": 1, "stucco": BuildingKit.STONE}
	# Aile principale au fond (faîtage parallèle à la façade).
	var b: Dictionary = BuildingModels.body(k, Vector3(0, 0, -6.2), 21.0, 9.0, 1.3, floors, true, foundation, seed_value, opts)
	BuildingModels._add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var sf: Array = b["stone_front"]
	var length: float = front[3]
	BuildingKit.door(k, sf[0], sf[1], sf[2], length * 0.5 - 0.8, 1.25, true)
	BuildingKit.door(k, sf[0], sf[1], sf[2], length * 0.5 + 0.8, 1.25, true)
	for f: int in range(1, 2 if lv < 3 else 3):
		BuildingKit.balcony(k, front, 0.8, length - 0.8, 1.3 + f * BuildingKit.STOREY - 0.05, 1.2, BuildingKit.WOOD)
	k.xform = saved
	var ridge_top: float = b["ridge_top"]
	info["pin"] = BuildingModels._roof_sign(k, Vector3(0, ridge_top - 0.3, -6.2), 1.9 + 0.25 * lv, col, glyph)
	# Aile basse en retour, à gauche (pignon vers la cour).
	var wb: Dictionary = BuildingModels.body(k, Vector3(-7.4, 0, 4.4), 7.0, 11.0, 1.0, 2, false, foundation, seed_value + 3,
			{"shutter": BuildingKit.RED, "door": "front", "spacing": 3.2, "stucco_floors": 1, "stucco": BuildingKit.STONE})
	BuildingModels._add_smoke(info, wb)
	# Cour d'honneur : pavés, fontaine gelée ronde au centre, sapins.
	k.box(Vector3(3.4, 0.02, 4.6), Vector3(7.6, 0.02, 6.4), BuildingKit.TRODDEN * 0.95)
	var fc: Vector3 = Vector3(3.6, 0, 4.4)
	if BuildingModels.ctx.is_empty():
		var ring: PackedVector3Array = TourismModels.superellipse(fc + Vector3(0, 0.5, 0), 2.0, 2.0, 8, 1.0)
		TourismModels.ring_wall(k, ring, fc + Vector3(0, 0.5, 0), 0.0, 0.6, 0.25, BuildingKit.STONE, BuildingKit.STONE_DARK)
		TourismModels.blob(k, fc + Vector3(0, 0.45, 0), 1.9, 1.9, BuildingKit.ICE, MeshKit.KIND_PLAIN, 8)
	else:   # personnalisé : bassin simple (budget des équipements)
		k.box(fc + Vector3(0, 0.3, 0), Vector3(1.9, 0.3, 1.9), BuildingKit.STONE, MeshKit.KIND_PLAIN, true, BuildingKit.STONE_DARK)
		k.box(fc + Vector3(0, 0.62, 0), Vector3(1.7, 0.02, 1.7), BuildingKit.ICE)
	k.box(fc + Vector3(0, 1.1, 0), Vector3(0.3, 0.7, 0.3), BuildingKit.STONE)
	TourismModels.fir(k, Vector3(10.0, 0, 9.6), 3.4, 0 if not BuildingModels.ctx.is_empty() else 1, seed_value)
	if BuildingModels.ctx.is_empty():   # personnalisé : un sapin de moins (budget des équipements)
		TourismModels.fir(k, Vector3(-2.4, 0, 10.4), 3.0, 1, seed_value + 1)
	BuildingKit.lamp(k, Vector3(0.0, 0, 10.6))
	if BuildingModels.ctx.is_empty():
		BuildingKit.lamp(k, Vector3(7.2, 0, 10.6))
	if lv >= 2:
		# Tourelle d'angle (toit en pavillon) et spa privé fumant.
		var tc: Vector3 = Vector3(9.6, 0, -6.2)
		var th: float = 1.3 + (floors + 1) * BuildingKit.STOREY
		k.box(tc + Vector3(0, th * 0.5, 0), Vector3(1.6, th * 0.5, 1.6), BuildingKit.STONE, MeshKit.KIND_PLAIN, true, BuildingKit.STONE * 0.92)
		for i: int in 4:
			var a: float = TAU * i / 4.0
			var d: Vector3 = Vector3(cos(a), 0, sin(a))
			var e: Vector3 = Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5))
			var c0: Vector3 = tc + Vector3(0, th, 0) + (d + e) * 1.9
			var c1: Vector3 = tc + Vector3(0, th, 0) + (d - e) * 1.9
			k.tri(c0, c1, tc + Vector3(0, th + 3.4, 0), BuildingKit.ROOF_WOOD, MeshKit.KIND_PLAIN, d)
		BuildingKit.window(k, tc + Vector3(-1.6, 0, 1.61), Vector3.RIGHT, Vector3.BACK, 1.6, th - 2.4, 1.0, 1.3, BuildingKit.RED)
		TourismModels.hot_tub(k, Vector3(10.0, 0, 3.2), 1.4, info)
	if lv >= 3:
		for sx: float in [-3.4, 11.0]:
			BuildingKit.flag(k, Vector3(sx, 0, 11.2), 9.5, GOLD)
		info["pin"] = crown(k, (info["pin"] as Vector3) + Vector3(0, 0.3, 0), 1.0)
		info["crowned"] = true


# --- Centre aquatique : halle vitrée, bassins chauffés, toboggans ----------------------------------
static func _aquatic(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var lw: float = 20.0
	var ld: float = 11.0
	var cz: float = -5.6
	var eave: float = 4.6
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis.IDENTITY, Vector3(0, 0, cz))
	BuildingKit.plinth(k, lw, ld, 0.6, foundation, seed_value)
	var ws: Array[Array] = BuildingKit.walls(lw, ld)
	for wi: int in 4:
		var wl: Array = ws[wi]
		var length: float = wl[3]
		k.wall_rect(wl[0], wl[1], wl[2], 0.0, 0.6, length, eave, 0.0, BuildingKit.STUCCO)
		# Verrière : baies continues sur la façade et les pignons.
		var n_bays: int = maxi(1, int(length / 4.0))
		for i: int in n_bays:
			var u0: float = length * i / n_bays + 0.4
			var u1: float = length * (i + 1) / n_bays - 0.4
			BuildingKit.bay(k, wl[0], wl[1], wl[2], u0, u1, 1.0, eave - 0.4)
	var ridge: float = BuildingKit.roof(k, lw, ld, eave)
	var fw: Array = ws[0]
	BuildingKit.door(k, fw[0], fw[1], fw[2], 3.0, 0.0, true)
	k.xform = saved
	# Bandeau couleur sous l'avant-toit et enseigne.
	k.box(Vector3(0, eave - 0.2, cz + ld * 0.5 + 0.08), Vector3(lw * 0.5, 0.2, 0.06), col)
	info["pin"] = BuildingModels._roof_sign(k, Vector3(0, ridge - 0.3, cz), 1.9 + 0.2 * lv, col, glyph)
	# Bassin extérieur fumant (eau chaude) devant la halle.
	var pc: Vector3 = Vector3(2.0, 0, 5.4)
	var rx: float = 6.0 if lv >= 2 else 4.0
	var ring: PackedVector3Array = TourismModels.superellipse(pc + Vector3(0, 0.5, 0), rx, 3.2, 14, 0.45)
	TourismModels.ring_wall(k, ring, pc + Vector3(0, 0.5, 0), 0.0, 0.55, 0.3, BuildingKit.STONE, BuildingKit.STONE_DARK)
	TourismModels.blob(k, pc + Vector3(0, 0.42, 0), rx - 0.2, 3.0, BuildingKit.WATER, BuildingKit.KIND_SIGN, 14)
	TourismModels._fx(info, {"type": "steam", "at": pc + Vector3(0, 0.6, 0), "extent": Vector3(rx * 0.6, 0.1, 2.0), "amount": 14, "size": 3.0})
	if lv >= 2:
		_slide(k, Vector3(-8.4, 0, 4.4), 5.5, Color(0.98, 0.74, 0.16))
		for i: int in 3:
			TourismModels._lounger(k, Vector3(8.6 + (i % 2) * 0.3, 0, 2.0 + i * 1.6), -PI * 0.5)
	if lv >= 3:
		_slide(k, Vector3(10.0, 0, -0.4), 7.0, BuildingKit.RED)
		BuildingKit.string_lights(k, Vector3(-10.0, 3.2, 10.6), Vector3(10.0, 3.2, 10.6), 0.4, 12)
		BuildingKit.flag(k, Vector3(-10.6, 0, 10.4), 8.0, col)


## Toboggan : tour d'escalier et tube en spirale descendant (segments plats colorés).
static func _slide(k: MeshKit, at: Vector3, h: float, col: Color) -> void:
	k.box(at + Vector3(0, h * 0.5, 0), Vector3(0.8, h * 0.5, 0.8), BuildingKit.METAL, BuildingKit.KIND_METAL)
	k.box(at + Vector3(0, h + 0.1, 0), Vector3(1.0, 0.1, 1.0), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	var steps: int = 14
	var r: float = 2.0
	for i: int in steps:
		var t0: float = float(i) / steps
		var t1: float = float(i + 1) / steps
		var a0: float = t0 * TAU * 1.25
		var a1: float = t1 * TAU * 1.25
		var p0: Vector3 = at + Vector3(cos(a0) * r, h * (1.0 - t0) + 0.2, sin(a0) * r)
		var p1: Vector3 = at + Vector3(cos(a1) * r, h * (1.0 - t1) + 0.2, sin(a1) * r)
		var side0: Vector3 = Vector3(cos(a0), 0, sin(a0)) * 0.45
		var side1: Vector3 = Vector3(cos(a1), 0, sin(a1)) * 0.45
		k.quad(p0 - side0, p0 + side0, p1 + side1, p1 - side1, col, MeshKit.KIND_PLAIN, Vector3.UP)
		k.quad(p0 - side0, p0 + side0, p1 + side1, p1 - side1, col * 0.75, MeshKit.KIND_PLAIN, Vector3.DOWN)
		k.quad(p0 + side0, p0 + side0 + Vector3.UP * 0.4, p1 + side1 + Vector3.UP * 0.4, p1 + side1, col * 0.9, MeshKit.KIND_PLAIN, side0)


# --- Gare des navettes : abri sur poteaux, quais, cars garés --------------------------------------
static func _shuttle(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	# Quais (bordures) et marquage.
	k.box(Vector3(0, 0.02, 0.8), Vector3(11.4, 0.02, 4.8), BuildingKit.STONE_DARK * 1.25)
	# Marquage des quais : lignes blanches entre les places des cars.
	for z: float in [-0.4, 2.8]:
		k.box(Vector3(0, 0.05, z), Vector3(10.8, 0.03, 0.08), BuildingKit.SNOW)
	k.box(Vector3(0, 0.05, 1.2), Vector3(0.08, 0.03, 1.5), BuildingKit.SNOW)
	# Abri vitré au fond : toit plat débordant sur poteaux.
	var sw: float = 9.0 if lv < 3 else 20.0
	var roof_y: float = 3.4
	k.box(Vector3(0, 0.15, -4.4), Vector3(sw * 0.5 + 0.6, 0.15, 1.4), BuildingKit.STONE)
	for i2: int in int(sw / 3.0) + 1:
		var px: float = -sw * 0.5 + i2 * (sw / floorf(sw / 3.0))
		k.box(Vector3(px, roof_y * 0.5, -3.4), Vector3(0.1, roof_y * 0.5, 0.1), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
	k.box(Vector3(0, roof_y, -4.0), Vector3(sw * 0.5 + 0.8, 0.14, 2.2), BuildingKit.WOOD_DARK)
	k.box(Vector3(0, roof_y + 0.2, -4.0), Vector3(sw * 0.5 + 0.7, 0.08, 2.1), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	k.box(Vector3(0, 1.4, -5.6), Vector3(sw * 0.5, 1.25, 0.05), GLASS_DAY)
	k.box(Vector3(0, roof_y - 0.2, -1.84), Vector3(sw * 0.5 + 0.8, 0.2, 0.05), col)
	for bx: float in [-sw * 0.25, sw * 0.25]:
		TourismModels.bench(k, Vector3(bx, 0.3, -4.8), 0.0)
	# Cars garés le long des quais (avant vers +x).
	var buses: int = 1 if lv == 1 else (2 if lv == 2 else 3)
	var spots: Array[Vector3] = [Vector3(-5.2, 0, 1.2), Vector3(5.2, 0, 1.2), Vector3(-5.2, 0, 4.4)]
	for j: int in buses:
		_bus(k, spots[j], seed_value + j)
	info["pin"] = BuildingKit.sign_post(k, Vector3(10.6, 0, -4.6), 3.6, 1.3 + 0.15 * lv, col, glyph)
	if lv >= 2:
		# Horloge de gare sur poteau.
		k.box(Vector3(-10.4, 1.8, -2.6), Vector3(0.09, 1.8, 0.09), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
		k.box(Vector3(-10.4, 3.8, -2.6), Vector3(0.5, 0.5, 0.12), BuildingKit.CREAM, MeshKit.KIND_PLAIN, false, BuildingKit.METAL_DARK)
	if lv >= 3:
		# Panneau d'affichage des départs (lumineux).
		k.box(Vector3(5.0, 2.6, -3.6), Vector3(1.4, 0.4, 0.06), BuildingKit.GLASS, MeshKit.KIND_GLOW)
		BuildingKit.lamp(k, Vector3(-6.0, 0, 5.2))
		BuildingKit.lamp(k, Vector3(6.0, 0, 5.2))


## Car de montagne (autocar vert et crème) : caisse, vitres, roues ; avant vers +x.
static func _bus(k: MeshKit, at: Vector3, seed_value: int) -> void:
	var body: Color = MeshKit.jitter(BUS_COL, seed_value, 0.04)
	k.box(at + Vector3(0, 1.75, 0), Vector3(4.3, 1.25, 1.2), body, MeshKit.KIND_PLAIN, true, body * 0.85)
	k.box(at + Vector3(0, 3.05, 0), Vector3(4.2, 0.07, 1.15), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	k.box(at + Vector3(0, 0.85, 0), Vector3(4.32, 0.32, 1.22), BuildingKit.CREAM)
	for s: float in [-1.0, 1.0]:
		k.box(at + Vector3(-0.3, 2.15, s * 1.21), Vector3(3.6, 0.42, 0.02), Color(0.2, 0.26, 0.32))
	k.box(at + Vector3(4.31, 2.1, 0), Vector3(0.02, 0.6, 1.0), Color(0.2, 0.26, 0.32))
	for wx: float in [-2.8, 2.8]:
		for s2: float in [-1.0, 1.0]:
			k.box(at + Vector3(wx, 0.45, s2 * 1.15), Vector3(0.45, 0.45, 0.12), BuildingKit.METAL_DARK)


# --- Poste de secours : chalet crépi à croix rouge, traîneau, motoneige, hélisurface ----------------
static func _first_aid(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = BuildingModels.body(k, Vector3(-1.4, 0, -2.0), 7.2, 6.0, 0.7, 1, false, foundation, seed_value,
			{"shutter": BuildingKit.RED, "door": "front", "red_door": true, "stucco_floors": 1, "stucco": BuildingKit.SNOW * 0.98})
	BuildingModels._add_smoke(info, b)
	info["pin"] = BuildingModels._roof_sign(k, Vector3(-1.4, float(b["ridge_top"]) - 0.3, -2.0), 1.3 + 0.15 * lv, col, glyph)
	# Traîneau de secours (akja) rouge.
	_akja(k, Vector3(3.4, 0, 2.2))
	if lv >= 2:
		# Motoneige.
		var m: Vector3 = Vector3(-3.8, 0, 3.4)
		k.box(m + Vector3(0, 0.35, 0), Vector3(0.5, 0.25, 1.2), RESCUE, MeshKit.KIND_PLAIN, true, RESCUE * 0.8)
		k.box(m + Vector3(0, 0.72, 0.2), Vector3(0.3, 0.12, 0.5), BuildingKit.METAL_DARK)
		k.box(m + Vector3(0, 0.08, -0.6), Vector3(0.6, 0.05, 0.9), BuildingKit.METAL_DARK)
		BuildingKit.lamp(k, Vector3(1.2, 0, 4.8))
	if lv >= 3:
		# Hélisurface (disque sombre, croix blanche en H) et manche à air.
		var hc: Vector3 = Vector3(3.6, 0, -2.8)
		TourismModels.blob(k, hc + Vector3(0, 0.05, 0), 2.2, 2.2, BuildingKit.STONE_DARK, MeshKit.KIND_PLAIN, 14)
		k.box(hc + Vector3(-0.7, 0.08, 0), Vector3(0.14, 0.02, 1.0), BuildingKit.SNOW)
		k.box(hc + Vector3(0.7, 0.08, 0), Vector3(0.14, 0.02, 1.0), BuildingKit.SNOW)
		k.box(hc + Vector3(0, 0.08, 0), Vector3(0.6, 0.02, 0.14), BuildingKit.SNOW)
		var ws: Vector3 = Vector3(5.4, 0, 4.8)
		k.box(ws + Vector3(0, 2.0, 0), Vector3(0.06, 2.0, 0.06), BuildingKit.METAL, BuildingKit.KIND_METAL)
		k.box(ws + Vector3(0.6, 3.8, 0), Vector3(0.55, 0.16, 0.16), Color(0.98, 0.5, 0.1))


static func _akja(k: MeshKit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.22, 0), Vector3(0.45, 0.2, 1.1), RESCUE, MeshKit.KIND_PLAIN, true, RESCUE * 0.8)
	k.box(at + Vector3(0, 0.44, 0), Vector3(0.32, 0.03, 0.9), BuildingKit.CREAM)
	k.box(at + Vector3(0, 0.5, 1.25), Vector3(0.05, 0.05, 0.3), BuildingKit.METAL_DARK)
