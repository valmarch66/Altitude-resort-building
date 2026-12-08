class_name CatalogModels
extends RefCounted
## Modèles de l'étape 12 (catalogue architectural) : chalets (familial, de luxe), résidence secondaire,
## immeuble, logements saisonniers, résidence-club, hôtels (de charme, lodge, grand hôtel), bistrot,
## restaurant gastronomique, bar lounge, boulangerie, boutique de luxe, supérette, club enfants, bureau
## des guides, centre sportif, piscine, patinoire couverte, gare routière, parking couvert, mairie,
## gendarmerie, centre médical, centre de déneigement, plateforme logistique.
## Plus la parure des hôtels (équipements visibles : piscine, spa, voiturier, ski aux pieds, restaurant ;
## palace illuminé) et la terrasse choisie par le joueur.
## Même repère et même kit que BuildingModels (centre de l'emprise, y = 0 au sol fini, façade vers +Z,
## couleurs par sommet, un seul maillage par bâtiment, < 3 000 triangles).

const LARCH: Color = Color(0.60, 0.53, 0.44)    ## mélèze grisé (contemporain)
const CONCRETE: Color = Color(0.70, 0.70, 0.68)
const BLUE_GENDARME: Color = Color(0.16, 0.24, 0.48)
const ORANGE: Color = Color(0.92, 0.54, 0.12)


## Construit le type s'il appartient à ce lot ; renvoie faux sinon.
static func build(k: MeshKit, type_id: String, lv: int, foundation: float, seed_value: int, col: Color,
		glyph: String, info: Dictionary) -> bool:
	match type_id:
		BuildingCatalog.CHALET_FAMILY:
			_chalet_family(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.CHALET_LUXURY:
			_chalet_luxury(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SECOND_HOME:
			_second_home(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.APARTMENTS:
			_apartments(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.STAFF_HOUSING:
			_staff_housing(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.RESIDENCE_CLUB:
			_residence_club(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.HOTEL_BOUTIQUE:
			_hotel_boutique(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.HOTEL_LODGE:
			_hotel_lodge(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.HOTEL_GRAND:
			_hotel_grand(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.BISTRO, BuildingCatalog.BAKERY, BuildingCatalog.BOUTIQUE, BuildingCatalog.GROCERY, BuildingCatalog.BAR_LOUNGE:
			_shop(k, type_id, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.GOURMET:
			_gourmet(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.KIDS_CLUB:
			_kids_club(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.GUIDES_OFFICE:
			_guides(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SPORTS_CENTER, BuildingCatalog.ICE_RINK:
			_hall(k, type_id, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.POOL:
			_pool(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.BUS_STATION:
			_bus_station(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.PARKING_COVERED:
			_parking_covered(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.TOWN_HALL:
			_town_hall(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.POLICE, BuildingCatalog.MEDICAL:
			_office(k, type_id, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SNOW_CLEARING, BuildingCatalog.WAREHOUSE:
			_depot(k, type_id, lv, foundation, seed_value, col, glyph, info)
		_:
			return false
	return true


# --- Pièces communes ------------------------------------------------------------------------------

static func _house(k: MeshKit, x: float, z: float, w: float, d: float, base_h: float, floors: int, ridge_x: bool,
		foundation: float, seed_value: int, info: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var b: Dictionary = BuildingModels.body(k, Vector3(x, 0, z), w, d, base_h, floors, ridge_x, foundation, seed_value, opts)
	BuildingModels._add_smoke(info, b)
	return b


## Enseigne de faîtage (pictogramme du type) ; renvoie l'ancre du repère lointain.
static func _ridge_sign(k: MeshKit, b: Dictionary, x: float, z: float, col: Color, glyph: String, lv: int) -> Vector3:
	return BuildingModels._roof_sign(k, Vector3(x, float(b["ridge_top"]) - 0.3, z), 1.3 + 0.2 * lv, col, glyph)


## Vitrine éclairée et auvent sur la façade d'un corps (repère du corps).
static func _shopfront(k: MeshKit, b: Dictionary, lv: int, base_h: float, awning: bool, striped: bool = true) -> void:
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	BuildingKit.bay(k, front[0], front[1], front[2], 0.6, length * 0.5 - 0.9, base_h + 0.15, base_h + 2.3)
	if lv >= 2 or length > 8.0:
		BuildingKit.bay(k, front[0], front[1], front[2], length * 0.5 + 0.9, length - 0.6, base_h + 0.15, base_h + 2.3)
	if awning:
		BuildingKit.awning(k, front, 0.3, length - 0.3, base_h + 2.75, 1.2, striped)
	k.xform = saved


static func _deck(k: MeshKit, x0: float, x1: float, z0: float, z1: float, foundation: float, y: float = 0.4) -> void:
	k.box(Vector3((x0 + x1) * 0.5, y * 0.5 - foundation * 0.5, (z0 + z1) * 0.5),
			Vector3((x1 - x0) * 0.5, (y + foundation) * 0.5, (z1 - z0) * 0.5), BuildingKit.WOOD_NEW, MeshKit.KIND_PLAIN, true, BuildingKit.WOOD_DARK)


static func _glass_box(k: MeshKit, c: Vector3, h: Vector3) -> void:
	k.box(c, h, Color(0.42, 0.56, 0.64), MeshKit.KIND_GLOW)
	k.box(c + Vector3(0, h.y + 0.1, 0), Vector3(h.x + 0.2, 0.1, h.z + 0.2), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
	k.box(c + Vector3(0, h.y + 0.26, 0), Vector3(h.x + 0.1, 0.08, h.z + 0.1), BuildingKit.SNOW, MeshKit.KIND_SNOW)


## Terrasse en bois devant la façade (choix du joueur) : plancher, garde-corps, deux parasols.
static func terrace(k: MeshKit, size: Vector2, foundation: float, col: Color) -> void:
	var hx: float = minf(size.x * 0.5 - 1.0, 7.0)
	var z1: float = size.y * 0.5 - 0.5
	var z0: float = z1 - 1.9
	_deck(k, -hx, hx, z0, z1, foundation, 0.25)
	for sx: float in [-1.0, 1.0]:
		var x0: float = sx * 1.2
		var x1: float = sx * hx
		k.box(Vector3((x0 + x1) * 0.5, 0.75, z1 - 0.05), Vector3(absf(x1 - x0) * 0.5, 0.06, 0.05), BuildingKit.WOOD)
		k.box(Vector3(x1, 0.5, z1 - 0.05), Vector3(0.06, 0.25, 0.06), BuildingKit.WOOD_DARK)
	BuildingKit.parasol(k, Vector3(-hx * 0.55, 0.25, (z0 + z1) * 0.5), BuildingKit.RED)


## Parure d'un hôtel selon ses équipements et son standing (Hospitality.AMENITIES) : visibles devant et
## sur les côtés de l'emprise ; palace : guirlandes de façade et drapeaux.
static func hotel_dressing(k: MeshKit, type_id: String, _stars: int, custom: Dictionary, size: Vector2, seed_value: int, info: Dictionary) -> void:
	var am: Array = custom.get(BuildingStyle.AMENITIES, [])
	var fz: float = size.y * 0.5 - 0.9
	var hx: float = size.x * 0.5
	if am.has("pool"):
		# Bassin chauffé, margelle claire et vapeur.
		var pc: Vector3 = Vector3(hx * 0.45, 0.0, fz - 0.2)
		k.box(pc + Vector3(0, 0.12, 0), Vector3(3.6, 0.12, 0.75), BuildingKit.CREAM)
		k.box(pc + Vector3(0, 0.26, 0), Vector3(3.3, 0.03, 0.55), BuildingKit.WATER, BuildingKit.KIND_SIGN)
		TourismModels._fx(info, {"type": "steam", "at": pc + Vector3(0, 0.4, 0), "extent": Vector3(3.0, 0.1, 0.5), "amount": 10, "size": 2.4})
	if am.has("spa") and type_id != BuildingCatalog.LUXURY_HOTEL:   # l'hôtel de luxe montre déjà son bain fumant
		TourismModels.hot_tub(k, Vector3(-hx + 1.6, 0, fz - 0.2), 0.8, info)
	if am.has("valet"):
		BuildingKit.car(k, Vector3(-hx * 0.5, 0, fz + 0.2), PI * 0.5, Color(0.12, 0.13, 0.16))
	if am.has("ski_in"):
		BuildingKit.ski_rack(k, Vector3(hx - 1.4, 0, fz - 1.4), 0.9, seed_value, PI * 0.5)
	if am.has("restaurant") and not BuildingStyle.has_flag(custom, BuildingStyle.TERRACE):
		BuildingKit.parasol(k, Vector3(-hx * 0.25, 0, fz), BuildingKit.CREAM)



## Parure du standing (1 = 4 étoiles ou Prestige : tapis rouge et lanternes ; 2 = 5 étoiles : drapeaux dorés ;
## 3 = palace : couronne dorée et guirlande de façade). Plus légère que ResortModels.prestige (sans sapins).
static func standing_parure(k: MeshKit, tier: int, size: Vector2, info: Dictionary) -> void:
	var hx: float = size.x * 0.5 - 0.9
	var fz: float = size.y * 0.5 - 0.7
	k.box(Vector3(0, 0.03, fz - 0.9), Vector3(1.0, 0.03, 1.1), BuildingKit.RED)
	for sx: float in [-1.6, 1.6]:
		ResortModels._brass_lantern(k, Vector3(sx, 0, fz - 0.2))
	if tier >= 2:
		for sx2: float in [-hx + 0.4, hx - 0.4]:
			BuildingKit.flag(k, Vector3(sx2, 0, fz - 0.3), 8.5, ResortModels.GOLD)
	if tier >= 3 and not bool(info.get("crowned", false)):
		var pin: Vector3 = info.get("pin", Vector3(0, 10, 0))
		info["pin"] = ResortModels.crown(k, pin + Vector3(0, 0.3, 0), 1.0)
		BuildingKit.string_lights(k, Vector3(-hx, 3.0, fz), Vector3(hx, 3.0, fz), 0.35, 5)


## Balcon contemporain léger (plancher et garde-corps plein, main courante enneigée) : ~20 triangles.
static func flat_balcony(k: MeshKit, wall: Array, u0: float, u1: float, y: float, depth: float, col: Color) -> void:
	var o: Vector3 = wall[0]
	var r: Vector3 = wall[1]
	var n: Vector3 = wall[2]
	var a: Vector3 = o + r * u0 + Vector3.UP * y
	var b: Vector3 = o + r * u1 + Vector3.UP * y
	var fa: Vector3 = a + n * depth
	var fb: Vector3 = b + n * depth
	var t: Vector3 = Vector3.UP * 0.16
	var rail: Vector3 = Vector3.UP * 1.0
	k.quad(a + t, b + t, fb + t, fa + t, BuildingKit.WOOD_DARK, MeshKit.KIND_PLAIN, Vector3.UP)
	k.quad(a, b, fb, fa, BuildingKit.WOOD_DARK * 0.7, MeshKit.KIND_PLAIN, Vector3.DOWN)
	k.quad(fa, fb, fb + rail, fa + rail, col, MeshKit.KIND_PLAIN, n)
	k.quad(fa, fb, fb + rail, fa + rail, col * 0.8, MeshKit.KIND_PLAIN, -n)
	for e: Array in [[a, fa], [b, fb]]:
		var p0: Vector3 = e[0]
		var p1: Vector3 = e[1]
		k.quad(p0, p1, p1 + rail, p0 + rail, col * 0.9, MeshKit.KIND_PLAIN, r if p0 == b else -r)
	k.quad(fa + rail, fb + rail, fb + rail - n * 0.12 + Vector3.UP * 0.06, fa + rail - n * 0.12 + Vector3.UP * 0.06, BuildingKit.SNOW, MeshKit.KIND_SNOW, Vector3.UP)


# --- Hébergement ----------------------------------------------------------------------------------

static func _chalet_family(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var flip: float = 1.0 if (seed_value & 1) == 0 else -1.0
	var tones: Array[Color] = [BuildingKit.WOOD, Color(0.56, 0.36, 0.21), BuildingKit.WOOD_AGED]
	var wood: Color = tones[(seed_value >> 1) % tones.size()]
	var b: Dictionary = _house(k, 0, -0.8, 8.4, 8.0, 0.8, 2, false, foundation, seed_value, info,
			{"wood": wood, "shutter": BuildingKit.RED if lv >= 2 else BuildingKit.WOOD_DARK, "door": "front", "red_door": lv >= 2, "spacing": 3.4})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	BuildingKit.balcony(k, b["front"], 0.4, 8.0, 0.8 + BuildingKit.STOREY - 0.05, 1.2, wood * 1.1)
	if lv >= 3:
		BuildingKit.balcony(k, b["front"], 1.6, 6.8, float(b["eave"]) - 0.1, 0.9, wood * 1.1)
	k.xform = saved
	if lv >= 2:
		_deck(k, -4.6, 4.6, 3.4, 5.4, foundation, 0.3)
		BuildingKit.ski_rack(k, Vector3(-flip * 4.6, 0, 1.0), 1.4, seed_value, PI * 0.5)
	if lv >= 3:
		TourismModels.hot_tub(k, Vector3(flip * 4.3, 0, -3.8), 0.9, info)
	info["pin"] = Vector3(0, float(b["ridge_top"]) + 0.6, -0.8)


static func _chalet_luxury(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = _house(k, -4.0, -0.9, 12.0, 8.6, 1.0, 2, false, foundation, seed_value, info,
			{"wood": BuildingKit.WOOD_AGED, "stucco_floors": 1, "stucco": BuildingKit.STONE, "door": "side", "front_windows": false})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	# Pignon vitré sur toute la hauteur, balcon filant.
	BuildingKit.bay(k, front[0], front[1], front[2], 1.0, length - 1.0, 1.2, 3.6)
	BuildingKit.bay(k, front[0], front[1], front[2], 1.6, length - 1.6, 4.4, 6.6)
	BuildingKit.balcony(k, front, 0.3, length - 0.3, 1.0 + BuildingKit.STOREY - 0.05, 1.5, BuildingKit.WOOD_AGED * 1.2)
	k.xform = saved
	# Aile basse en pierre (niveau 3) ou carport en bois.
	if lv >= 3:
		var a: Dictionary = _house(k, 6.4, -2.0, 7.2, 6.4, 0.8, 1, true, foundation, seed_value + 5, info,
				{"wood": BuildingKit.WOOD_AGED, "stucco_floors": 1, "stucco": BuildingKit.STONE, "door": "none", "chimney": false})
		BuildingKit.car(k, Vector3(6.0, 0, 3.6), 0.0, Color(0.14, 0.15, 0.18))
		info["pin"] = Vector3(-4.0, float(a["ridge_top"]) + 4.0, -0.9)
	else:
		k.box(Vector3(6.4, 2.6, -1.0), Vector3(3.2, 0.12, 2.8), BuildingKit.WOOD_DARK)
		k.box(Vector3(6.4, 2.8, -1.0), Vector3(3.1, 0.1, 2.7), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		for p: Vector3 in [Vector3(3.4, 0, 1.6), Vector3(9.4, 0, 1.6), Vector3(3.4, 0, -3.6), Vector3(9.4, 0, -3.6)]:
			k.box(p + Vector3(0, 1.3, 0), Vector3(0.12, 1.3, 0.12), BuildingKit.WOOD_DARK)
	if lv >= 2:
		TourismModels.hot_tub(k, Vector3(-9.0, 0, 4.0), 1.0, info)
		_deck(k, -10.6, 1.8, 3.4, 5.4, foundation, 0.3)
		BuildingKit.lantern(k, Vector3(1.4, 1.2, 5.2))
	info["pin"] = Vector3(-4.0, float(b["ridge_top"]) + 0.6, -0.9)


static func _second_home(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 1 if lv < 3 else 2
	var closed: Color = BuildingKit.WOOD_DARK * 1.2 if lv == 1 else Color(0.20, 0.38, 0.28)
	var b: Dictionary = _house(k, 0, -0.6, 9.6, 7.2, 0.9, floors, true, foundation, seed_value, info,
			{"shutter": closed, "door": "none", "spacing": 2.6, "wood": Color(0.62, 0.42, 0.26)})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var sf: Array = b["stone_front"]
	BuildingKit.door(k, sf[0], sf[1], sf[2], 2.0, 0.0, false)
	BuildingKit.door(k, sf[0], sf[1], sf[2], float(sf[3]) - 2.0, 0.0, false)
	if lv >= 2:
		BuildingKit.balcony(k, b["front"], 0.4, float((b["front"] as Array)[3]) - 0.4, float(b["eave"]) - 0.15, 1.0, BuildingKit.WOOD)
	k.xform = saved
	# Mur mitoyen marqué par un pilastre de pierre.
	k.box(Vector3(0, 1.6, 3.1), Vector3(0.2, 1.6, 0.12), BuildingKit.STONE, BuildingKit.KIND_STONE)
	BuildingKit.fence(k, Vector3(-5.4, 0, 5.4), Vector3(-1.0, 0, 5.4), BuildingKit.WOOD)
	BuildingKit.fence(k, Vector3(1.0, 0, 5.4), Vector3(5.4, 0, 5.4), BuildingKit.WOOD)
	info["pin"] = Vector3(0, float(b["ridge_top"]) + 0.6, -0.6)


static func _apartments(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 3 if lv == 1 else 4
	var b: Dictionary = _house(k, 0, -0.9, 21.0, 9.0, 0.9, floors, true, foundation, seed_value, info,
			{"stucco_floors": 2 if lv < 3 else 1, "shutter": BuildingKit.WOOD_DARK * 1.2 if lv < 3 else BuildingKit.RED,
			"door": "front", "spacing": 3.0, "french_from": 1, "french_to": floors})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	for f: int in range(1, floors):
		BuildingKit.balcony(k, front, 0.6, float(front[3]) - 0.6, 0.9 + f * BuildingKit.STOREY - 0.05, 1.1, BuildingKit.METAL if lv < 3 else BuildingKit.WOOD_NEW * 0.9)
	k.xform = saved
	if lv >= 2:
		# Rampe du parking souterrain.
		k.box(Vector3(8.4, 0.02, 4.4), Vector3(1.8, 0.03, 1.3), Color(0.32, 0.33, 0.36))
		k.box(Vector3(8.4, 0.8, 3.1), Vector3(1.9, 0.12, 0.1), CONCRETE)
	info["pin"] = _ridge_sign(k, b, 0.0, -0.9, col, glyph, lv)


static func _staff_housing(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 2 if lv < 3 else 3
	var b: Dictionary = _house(k, 0, -0.9, 19.0, 8.0, 0.7, floors, true, foundation, seed_value, info,
			{"stucco_floors": 1, "stucco": Color(0.82, 0.80, 0.74), "door": "front", "spacing": 2.6, "chimney": false})
	if lv >= 2:
		_glass_box(k, Vector3(10.6, 1.4, 0.0), Vector3(1.2, 1.4, 2.0))
	if lv >= 3:
		BuildingKit.ski_rack(k, Vector3(-8.0, 0, 4.6), 3.0, seed_value)
	info["pin"] = _ridge_sign(k, b, 0.0, -0.9, col, glyph, lv)


static func _residence_club(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 2 if lv == 1 else 3
	var back: Dictionary = _house(k, 0, -7.0, 21.0, 8.0, 0.9, floors, true, foundation, seed_value, info,
			{"stucco_floors": 1, "shutter": BuildingKit.RED, "door": "front", "french_from": 1, "french_to": floors, "spacing": 3.6})
	var saved: Transform3D = k.xform
	k.xform = back["xform"]
	for f: int in range(1, floors):
		BuildingKit.balcony(k, back["front"], 0.6, 20.4, 0.9 + f * BuildingKit.STOREY - 0.05, 1.1, BuildingKit.WOOD_NEW * 0.9)
	k.xform = saved
	_house(k, -7.4, 4.2, 7.0, 12.0, 0.9, 2, false, foundation, seed_value + 3, info,
			{"stucco_floors": 1, "shutter": BuildingKit.RED, "door": "side", "chimney": false, "spacing": 4.2})
	if lv >= 3:
		_house(k, 7.4, 4.2, 7.0, 12.0, 0.9, 1, false, foundation, seed_value + 7, info,
				{"stucco_floors": 1, "door": "side", "chimney": false, "spacing": 4.2, "front_windows": false})
	if lv >= 2:
		# Piscine chauffée dans le patio.
		k.box(Vector3(1.4, 0.1, 2.2), Vector3(3.4, 0.1, 2.0), BuildingKit.CREAM)
		k.box(Vector3(1.4, 0.22, 2.2), Vector3(3.0, 0.03, 1.7), BuildingKit.WATER, BuildingKit.KIND_SIGN)
		TourismModels._fx(info, {"type": "steam", "at": Vector3(1.4, 0.4, 2.2), "extent": Vector3(2.6, 0.1, 1.4), "amount": 10, "size": 2.6})
		TourismModels._lounger(k, Vector3(1.0, 0, 5.4), 0.0)
		if lv < 3:
			TourismModels._lounger(k, Vector3(3.0, 0, 5.4), 0.0)
	info["pin"] = _ridge_sign(k, back, 0.0, -7.0, col, glyph, lv)


static func _hotel_boutique(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = _house(k, -3.2, -0.9, 15.0, 8.6, 1.1, 3, true, foundation, seed_value, info,
			{"stucco_floors": 1, "stucco": BuildingKit.STONE, "shutter": Color(0.20, 0.38, 0.28) if lv < 3 else BuildingKit.RED,
			"door": "front", "red_door": true, "spacing": 3.0, "french_from": 1, "french_to": 3})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	for f: int in [1, 2]:
		BuildingKit.balcony(k, b["front"], 0.8, 14.2, 1.1 + f * BuildingKit.STOREY - 0.05, 1.2, BuildingKit.WOOD_NEW * 0.85)
	k.xform = saved
	if lv >= 2:
		_deck(k, 5.2, 11.4, 0.2, 5.4, foundation)
		BuildingKit.parasol(k, Vector3(7.2, 0.4, 2.8), BuildingKit.RED)
		BuildingKit.parasol(k, Vector3(10.0, 0.4, 1.6), BuildingKit.CREAM)
		BuildingKit.lantern(k, Vector3(5.2, 1.2, 5.4))
	if lv >= 3:
		_glass_box(k, Vector3(8.2, 1.5, -3.0), Vector3(3.0, 1.5, 2.2))
	BuildingKit.lamp(k, Vector3(-11.0, 0, 5.2))
	info["pin"] = _ridge_sign(k, b, -3.2, -0.9, col, glyph, lv)


static func _hotel_lodge(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 3 if lv < 3 else 4
	var prev_under: Color = BuildingKit.roof_under
	if not BuildingModels.ctx.has("roof"):
		BuildingKit.set_roof("metal")
	var b: Dictionary = _house(k, 0, -0.9, 21.0, 8.6, 1.0, floors, true, foundation, seed_value, info,
			{"wood": LARCH, "door": "none", "spacing": 2.6, "front_windows": false, "chimney": lv >= 2})
	if not BuildingModels.ctx.has("roof"):
		BuildingKit.set_roof("")
		BuildingKit.roof_under = prev_under
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	# Façade vitrée : grandes baies à chaque étage, balcons à garde-corps sombres.
	for f: int in floors:
		var y0: float = 1.0 + f * BuildingKit.STOREY
		BuildingKit.bay(k, front[0], front[1], front[2], 0.8, length * 0.5 - 0.6, y0 + 0.3, y0 + 2.5)
		BuildingKit.bay(k, front[0], front[1], front[2], length * 0.5 + 0.6, length - 0.8, y0 + 0.3, y0 + 2.5)
		if f >= 1:
			BuildingKit.balcony(k, front, 0.5, length - 0.5, y0 - 0.05, 1.3, BuildingKit.METAL_DARK)
	var sf: Array = b["stone_front"]
	BuildingKit.door(k, sf[0], sf[1], sf[2], float(sf[3]) * 0.5, 0.0, false)
	k.xform = saved
	if lv >= 2:
		_deck(k, -10.4, -3.0, 3.6, 5.5, foundation, 0.3)
		for x: float in [-9.0, -5.4]:
			k.box(Vector3(x, 1.5, 4.5), Vector3(0.18, 0.3, 0.18), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
			k.box(Vector3(x, 1.9, 4.5), Vector3(0.22, 0.1, 0.22), BuildingKit.GLASS, MeshKit.KIND_GLOW)
	if lv >= 3:
		TourismModels.hot_tub(k, Vector3(8.6, 0, 4.4), 1.0, info)
	info["pin"] = _ridge_sign(k, b, 0.0, -0.9, col, glyph, lv)


static func _hotel_grand(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 4
	var b: Dictionary = _house(k, 0, -3.6, 19.0, 10.0, 1.3, floors, true, foundation, seed_value, info,
			{"stucco_floors": 2, "shutter": BuildingKit.RED, "door": "none", "spacing": 3.8, "french_from": 2, "french_to": floors})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var sf: Array = b["stone_front"]
	BuildingKit.door(k, sf[0], sf[1], sf[2], float(sf[3]) * 0.5 - 0.8, 1.25, true)
	BuildingKit.door(k, sf[0], sf[1], sf[2], float(sf[3]) * 0.5 + 0.8, 1.25, true)
	for f: int in range(2, floors):
		BuildingKit.balcony(k, front, 0.8, float(front[3]) - 0.8, 1.3 + f * BuildingKit.STOREY - 0.05, 1.2, BuildingKit.WOOD_NEW * 0.9)
	k.xform = saved
	# Deux tourelles d'angle, un étage plus haut que le corps (volume crépi simple, fenêtres en façade).
	var th: float = 1.3 + (floors + 1) * BuildingKit.STOREY
	for sx: float in [-1.0, 1.0]:
		var tc: Vector3 = Vector3(sx * 10.2, 0, -1.8)
		k.box(tc + Vector3(0, (th - foundation) * 0.5, 0), Vector3(2.3, (th + foundation) * 0.5, 2.3), BuildingKit.STUCCO, BuildingKit.KIND_STUCCO)
		for f: int in range(1, floors + 1):
			BuildingKit.window(k, tc + Vector3(-2.3, 0, 2.31), Vector3.RIGHT, Vector3.BACK, 2.3, 1.3 + f * BuildingKit.STOREY + 0.6, 1.1, 1.35, BuildingKit.RED)
		var tsaved: Transform3D = k.xform
		k.xform = tsaved * Transform3D(Basis.IDENTITY, tc)
		BuildingKit.roof(k, 4.6, 4.6, th)
		k.xform = tsaved
	# Marquise d'entrée et cour d'honneur.
	var fz: float = 1.4
	k.box(Vector3(0, 1.3 + 2.9, fz + 1.4), Vector3(3.0, 0.12, 1.5), BuildingKit.RED)
	k.box(Vector3(0, 1.3 + 3.06, fz + 1.4), Vector3(2.9, 0.06, 1.4), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	for x: float in [-2.8, 2.8]:
		k.box(Vector3(x, 2.1, fz + 2.8), Vector3(0.09, 2.1, 0.09), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
	k.box(Vector3(0, 0.02, 7.0), Vector3(6.0, 0.02, 3.6), BuildingKit.TRODDEN * 0.92)
	TourismModels.fir(k, Vector3(0, 0, 7.4), 3.0, 2 if lv >= 2 else 0, seed_value)
	if lv >= 2:
		# Galerie vitrée en avant-corps.
		_glass_box(k, Vector3(-6.8, 1.9, fz + 1.2), Vector3(3.2, 1.9, 1.3))
		_glass_box(k, Vector3(6.8, 1.9, fz + 1.2), Vector3(3.2, 1.9, 1.3))
	for sx2: float in [-11.0, 11.0]:
		BuildingKit.flag(k, Vector3(sx2, 0, 10.6), 9.5 if lv < 3 else 11.0)
	if lv >= 3:
		BuildingKit.lamp(k, Vector3(-6.0, 0, 10.6))
		BuildingKit.lamp(k, Vector3(6.0, 0, 10.6))
	info["pin"] = _ridge_sign(k, b, 0.0, -3.6, col, glyph, lv)


# --- Restaurants, bars et boutiques ---------------------------------------------------------------

static func _shop(k: MeshKit, type_id: String, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var w: float = 9.0
	var floors: int = 2
	var opts: Dictionary = {"door": "front", "front_windows": false, "spacing": 3.0}
	match type_id:
		BuildingCatalog.BISTRO:
			floors = 1 if lv == 1 else 2
			opts["shutter"] = BuildingKit.RED
		BuildingCatalog.BAKERY:
			opts["stucco_floors"] = 1
			opts["stucco"] = Color(0.92, 0.84, 0.66)
			opts["shutter"] = Color(0.27, 0.36, 0.48)
		BuildingCatalog.BOUTIQUE:
			opts["stucco_floors"] = 1
			opts["stucco"] = BuildingKit.STONE
			opts["wood"] = BuildingKit.WOOD_AGED
		BuildingCatalog.GROCERY:
			w = 10.0
			floors = 1 if lv < 3 else 2
			opts["shutter"] = Color(0.20, 0.38, 0.28)
		BuildingCatalog.BAR_LOUNGE:
			floors = 1 if lv < 3 else 2
			opts["wood"] = BuildingKit.WOOD_DARK * 1.2
	var b: Dictionary = _house(k, 0, -1.4, w, 7.4, 0.7, floors, true, foundation, seed_value, info, opts)
	_shopfront(k, b, lv, 0.7, type_id != BuildingCatalog.BAR_LOUNGE and type_id != BuildingCatalog.BOUTIQUE, type_id != BuildingCatalog.GROCERY)
	var fz: float = 2.4
	match type_id:
		BuildingCatalog.BISTRO:
			if lv >= 2:
				_deck(k, -4.6, 4.6, fz + 0.4, 5.4, foundation, 0.25)
				BuildingKit.parasol(k, Vector3(-2.4, 0.25, 4.2), BuildingKit.RED)
				BuildingKit.parasol(k, Vector3(2.4, 0.25, 4.2), BuildingKit.CREAM)
		BuildingCatalog.BAKERY:
			if lv >= 3:
				BuildingKit.parasol(k, Vector3(-3.0, 0, 4.4), BuildingKit.CREAM)
		BuildingCatalog.BOUTIQUE:
			BuildingKit.lantern(k, Vector3(-2.0, 1.3, fz + 0.3))
			BuildingKit.lantern(k, Vector3(2.0, 1.3, fz + 0.3))
			k.box(Vector3(0, 0.03, fz + 1.4), Vector3(0.7, 0.02, 1.3), BuildingKit.RED)
			if lv >= 3:
				BuildingKit.car(k, Vector3(3.4, 0, 4.6), PI * 0.5, Color(0.12, 0.12, 0.14))
		BuildingCatalog.GROCERY:
			for i: int in 3:
				k.box(Vector3(-3.6 + i * 0.9, 0.3, fz + 0.8), Vector3(0.35, 0.3, 0.3), Color(0.62, 0.44, 0.26))
				k.box(Vector3(-3.6 + i * 0.9, 0.64, fz + 0.8), Vector3(0.3, 0.05, 0.26), [Color(0.86, 0.30, 0.20), Color(0.90, 0.72, 0.20), Color(0.40, 0.62, 0.26)][i])
		BuildingCatalog.BAR_LOUNGE:
			if lv >= 2:
				_deck(k, -4.4, 4.4, fz + 0.4, 5.4, foundation, 0.25)
				BuildingKit.string_lights(k, Vector3(-4.4, 2.8, 5.3), Vector3(4.4, 2.8, 5.3), 0.35, 10)
				k.box(Vector3(0, 0.6, 4.2), Vector3(0.3, 0.35, 0.3), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
				k.box(Vector3(0, 1.0, 4.2), Vector3(0.2, 0.08, 0.2), BuildingKit.GLASS, MeshKit.KIND_GLOW)
	info["pin"] = _ridge_sign(k, b, 0.0, -1.4, col, glyph, lv)


static func _gourmet(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = _house(k, -3.0, -1.0, 15.0, 8.4, 1.0, 2, true, foundation, seed_value, info,
			{"stucco_floors": 1, "stucco": BuildingKit.STONE, "wood": BuildingKit.WOOD_AGED, "door": "front", "front_windows": false, "shutter": BuildingKit.WOOD_DARK})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	BuildingKit.bay(k, front[0], front[1], front[2], 0.8, 6.0, 1.3, 3.4)
	BuildingKit.bay(k, front[0], front[1], front[2], 9.0, 14.2, 1.3, 3.4)
	BuildingKit.bay(k, front[0], front[1], front[2], 1.2, 13.8, 4.4, 6.0)
	k.xform = saved
	# Cave vitrée et salon d'hiver.
	_glass_box(k, Vector3(8.4, 1.6, -1.6), Vector3(2.8, 1.6, 2.6))
	BuildingKit.lantern(k, Vector3(-6.0, 1.3, 4.6))
	BuildingKit.lantern(k, Vector3(0.0, 1.3, 4.6))
	if lv >= 2:
		_deck(k, 5.4, 11.4, 2.0, 5.4, foundation, 0.3)
		BuildingKit.parasol(k, Vector3(8.4, 0.3, 3.8), BuildingKit.CREAM)
	if lv >= 3:
		k.box(Vector3(-3.0, 0.03, 4.4), Vector3(0.8, 0.02, 1.2), BuildingKit.RED)
		BuildingKit.flag(k, Vector3(-11.0, 0, 5.0), 7.5, ResortModels.GOLD)
	info["pin"] = _ridge_sign(k, b, -3.0, -1.0, col, glyph, lv)


# --- Écoles ---------------------------------------------------------------------------------------

static func _kids_club(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = _house(k, -6.4, -1.2, 10.0, 8.0, 0.7, 1 if lv == 1 else 2, true, foundation, seed_value, info,
			{"shutter": Color(0.96, 0.70, 0.18), "door": "front", "red_door": true, "spacing": 2.8})
	_shopfront(k, b, lv, 0.7, false)
	# Jardin des neiges clôturé, tapis roulant, bonhommes de neige.
	BuildingKit.fence(k, Vector3(0.2, 0, -5.4), Vector3(11.4, 0, -5.4), BuildingKit.WOOD, true)
	BuildingKit.fence(k, Vector3(11.4, 0, -5.4), Vector3(11.4, 0, 5.4), BuildingKit.WOOD, true)
	BuildingKit.fence(k, Vector3(0.2, 0, 5.4), Vector3(11.4, 0, 5.4), BuildingKit.WOOD, true)
	BuildingModels._carpet(k, Vector3(5.8, 0, 3.8), 7.0)
	for i: int in (2 if lv < 3 else 3):
		var c: Vector3 = Vector3(2.4 + i * 3.0, 0, -2.6)
		TourismModels.blob(k, c + Vector3(0, 0.45, 0), 0.45, 0.45, BuildingKit.SNOW, MeshKit.KIND_SNOW, 8)
		k.box(c + Vector3(0, 0.75, 0), Vector3(0.3, 0.3, 0.3), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		k.box(c + Vector3(0, 1.1, 0), Vector3(0.2, 0.08, 0.2), BuildingKit.JACKETS[i % BuildingKit.JACKETS.size()])
	if lv >= 2:
		BuildingKit.flag(k, Vector3(11.0, 0, 5.0), 6.0, Color(0.96, 0.70, 0.18))
	info["pin"] = _ridge_sign(k, b, -6.4, -1.2, col, glyph, lv)


static func _guides(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = _house(k, 0, -1.0, 7.6, 7.6, 0.8, 1 if lv == 1 else 2, false, foundation, seed_value, info,
			{"stucco_floors": 1, "stucco": BuildingKit.STONE, "door": "front", "shutter": Color(0.27, 0.36, 0.48)})
	# Tableau des sorties et râtelier.
	k.box(Vector3(3.0, 1.2, 3.6), Vector3(0.9, 0.6, 0.05), BuildingKit.WOOD_DARK)
	k.box(Vector3(3.0, 1.2, 3.66), Vector3(0.8, 0.5, 0.02), BuildingKit.CREAM)
	k.box(Vector3(2.4, 0.6, 3.6), Vector3(0.05, 0.6, 0.05), BuildingKit.WOOD_DARK)
	k.box(Vector3(3.6, 0.6, 3.6), Vector3(0.05, 0.6, 0.05), BuildingKit.WOOD_DARK)
	BuildingKit.ski_rack(k, Vector3(-3.4, 0, 4.4), 1.6, seed_value)
	if lv >= 3:
		# Mur d'escalade sur le pignon latéral (prises colorées).
		for i: int in 8:
			k.box(Vector3(4.05, 1.0 + (i % 4) * 1.1, -3.0 + (i / 4) * 1.6 + (i % 2) * 0.5), Vector3(0.08, 0.12, 0.14),
					BuildingKit.JACKETS[i % BuildingKit.JACKETS.size()])
	info["pin"] = _ridge_sign(k, b, 0.0, -1.0, col, glyph, lv)


# --- Loisirs --------------------------------------------------------------------------------------

## Grande halle (centre sportif, patinoire couverte) : corps bas et large, grandes baies, annexe.
static func _hall(k: MeshKit, type_id: String, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var rink: bool = type_id == BuildingCatalog.ICE_RINK
	var b: Dictionary = _house(k, 0, -2.0, 21.0, 15.0, 0.6, 2, false, foundation, seed_value, info,
			{"wood": BuildingKit.WOOD if not rink else Color(0.56, 0.42, 0.30), "door": "none", "front_windows": false, "chimney": false, "spacing": 3.6})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	BuildingKit.bay(k, front[0], front[1], front[2], 1.0, length - 1.0, 0.9, 5.4)
	var sf: Array = b["stone_front"]
	BuildingKit.door(k, sf[0], sf[1], sf[2], length * 0.5, 0.0, true)
	k.xform = saved
	if rink:
		# Glace visible derrière les baies, gradins, buvette.
		k.box(Vector3(0, 0.05, -2.0), Vector3(8.6, 0.04, 5.6), BuildingKit.ICE)
		if lv >= 2:
			_house(k, 8.4, 8.0, 6.0, 5.6, 0.5, 1, true, foundation, seed_value + 4, info, {"door": "front", "shutter": BuildingKit.RED})
	else:
		if lv >= 2:
			for i: int in 10:
				k.box(Vector3(10.55, 1.0 + (i % 5) * 1.0, -6.0 + (i / 5) * 3.0 + (i % 2) * 0.8), Vector3(0.1, 0.14, 0.16),
						BuildingKit.JACKETS[i % BuildingKit.JACKETS.size()])
		if lv >= 3:
			_glass_box(k, Vector3(-7.4, 1.6, 8.0), Vector3(3.4, 1.6, 2.2))
	for x: float in [-9.6, 9.6]:
		BuildingKit.lamp(k, Vector3(x, 0, 10.8))
	if lv >= 3:
		BuildingKit.flag(k, Vector3(0, 0, 10.8), 9.0, col)
	info["pin"] = _ridge_sign(k, b, 0.0, -2.0, col, glyph, lv)


static func _pool(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = _house(k, -8.4, -1.6, 6.0, 7.6, 0.6, 1, false, foundation, seed_value, info,
			{"stucco_floors": 1, "stucco": BuildingKit.CREAM, "door": "front", "spacing": 2.4})
	# Bassin chauffé, plages en bois et vapeur.
	_deck(k, -4.8, 11.4, -5.4, 5.4, foundation, 0.15)
	k.box(Vector3(3.4, 0.2, 0.0), Vector3(7.0, 0.08, 3.6), BuildingKit.CREAM)
	k.box(Vector3(3.4, 0.27, 0.0), Vector3(6.6, 0.03, 3.2), BuildingKit.WATER, BuildingKit.KIND_SIGN)
	TourismModels._fx(info, {"type": "steam", "at": Vector3(3.4, 0.5, 0.0), "extent": Vector3(6.0, 0.1, 2.8), "amount": 14, "size": 3.0})
	if lv >= 2:
		for i: int in 4:
			TourismModels._lounger(k, Vector3(-1.8 + i * 2.2, 0.15, 4.6), 0.0)
	if lv >= 3:
		for x: float in [-4.0, 10.8]:
			BuildingKit.lamp(k, Vector3(x, 0.15, -4.8))
		k.box(Vector3(3.4, 0.31, 0.0), Vector3(6.4, 0.01, 0.05), BuildingKit.CREAM)
	info["pin"] = _ridge_sign(k, b, -8.4, -1.6, col, glyph, lv)


# --- Ville : transports, services municipaux, logistique ------------------------------------------

static func _bus_station(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var b: Dictionary = _house(k, -8.6, -1.8, 6.0, 7.6, 0.6, 1, false, foundation, seed_value, info,
			{"stucco_floors": 1, "door": "front", "spacing": 2.4})
	if lv >= 2:
		_shopfront(k, b, lv, 0.6, false)
	# Halle : toiture sur poteaux, quais.
	var y: float = 4.6
	k.box(Vector3(3.6, y, -0.4), Vector3(8.0, 0.18, 5.0), BuildingKit.WOOD_DARK)
	k.box(Vector3(3.6, y + 0.22, -0.4), Vector3(7.9, 0.08, 4.9), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	for x: float in [-3.8, 1.2, 6.2, 11.0]:
		for z: float in [-4.8, 4.0]:
			k.box(Vector3(x, y * 0.5, z), Vector3(0.14, y * 0.5, 0.14), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
	for i: int in (2 if lv < 3 else 3):
		k.box(Vector3(3.6, 0.1, -3.6 + i * 3.0), Vector3(7.4, 0.1, 0.3), CONCRETE)
	ResortModels._bus(k, Vector3(3.6, 0, -2.0), seed_value)
	if lv >= 2:
		ResortModels._bus(k, Vector3(3.6, 0, 1.4), seed_value + 1)
	if lv >= 3:
		k.box(Vector3(-3.8, 3.4, 4.1), Vector3(1.2, 0.4, 0.06), BuildingKit.METAL_DARK)
		k.box(Vector3(-3.8, 3.4, 4.17), Vector3(1.1, 0.3, 0.02), BuildingKit.GLASS, MeshKit.KIND_GLOW)
	info["pin"] = _ridge_sign(k, b, -8.6, -1.8, col, glyph, lv)


static func _parking_covered(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var decks: int = lv + 1
	var h: float = 2.8
	for i: int in decks:
		var y: float = i * h
		k.box(Vector3(0, y + h - 0.2, -0.6), Vector3(10.6, 0.2, 10.2), CONCRETE, MeshKit.KIND_PLAIN, false, CONCRETE * 0.85)
		for x: float in [-10.2, -3.4, 3.4, 10.2]:
			for z: float in [-10.4, -0.6, 9.2]:
				k.box(Vector3(x, y + (h - 0.2) * 0.5, z), Vector3(0.25, (h - 0.2) * 0.5, 0.25), CONCRETE * 0.9)
		# Garde-corps de façade (bandeau bois) à chaque niveau.
		k.box(Vector3(0, y + h + 0.35, 9.5), Vector3(10.6, 0.35, 0.08), BuildingKit.WOOD)
		k.box(Vector3(0, y + h + 0.35, -10.7), Vector3(10.6, 0.35, 0.08), BuildingKit.WOOD)
	var top: float = decks * h + 0.02
	k.box(Vector3(0, top, -0.6), Vector3(10.4, 0.06, 10.0), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	# Rampe d'accès et quelques voitures sous la neige au dernier niveau.
	k.box(Vector3(-8.6, 0.5, 10.6), Vector3(1.6, 0.06, 1.0), Color(0.32, 0.33, 0.36))
	var cols: Array[Color] = [Color(0.62, 0.12, 0.14), Color(0.20, 0.28, 0.44), Color(0.82, 0.82, 0.80), Color(0.15, 0.15, 0.17)]
	for i: int in 3 + lv:
		BuildingKit.car(k, Vector3(-7.5 + i * 3.0, top, -4.0 + (i % 2) * 6.0), 0.0, cols[(seed_value + i) % cols.size()])
	k.box(Vector3(9.0, top + 1.6, 8.8), Vector3(0.12, 1.6, 0.12), BuildingKit.METAL_DARK)
	info["pin"] = BuildingKit.sign_post(k, Vector3(9.0, 0, 10.8), 2.2, 0.7, col, glyph)
	info["pin"] = Vector3(0, top + 3.0, 0)


static func _town_hall(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 2 if lv < 3 else 3
	var b: Dictionary = _house(k, 0, -1.2, 17.0, 9.0, 1.2, floors, true, foundation, seed_value, info,
			{"stucco_floors": 2, "shutter": Color(0.20, 0.38, 0.28), "door": "front", "red_door": false, "spacing": 3.0})
	var ridge: float = b["ridge_top"]
	# Horloge au fronton (cadran clair sur le toit, face à la place).
	k.box(Vector3(0, float(b["eave"]) + 0.9, 3.6), Vector3(0.75, 0.75, 0.08), BuildingKit.CREAM)
	k.box(Vector3(0, float(b["eave"]) + 1.0, 3.7), Vector3(0.05, 0.45, 0.02), BuildingKit.METAL_DARK)
	k.box(Vector3(0.18, float(b["eave"]) + 0.9, 3.7), Vector3(0.25, 0.04, 0.02), BuildingKit.METAL_DARK)
	# Escalier et drapeaux.
	k.box(Vector3(0, 0.15, 4.4), Vector3(2.2, 0.15, 0.7), BuildingKit.STONE, BuildingKit.KIND_STONE)
	BuildingKit.flag(k, Vector3(-2.6, 0, 4.6), 7.0, Color(0.16, 0.24, 0.48))
	BuildingKit.flag(k, Vector3(2.6, 0, 4.6), 7.0, BuildingKit.RED)
	if lv >= 2:
		BuildingKit.lamp(k, Vector3(-8.0, 0, 5.2))
		BuildingKit.lamp(k, Vector3(8.0, 0, 5.2))
	var pin: Vector3 = Vector3(0, ridge + 0.6, -1.2)
	if lv >= 3:
		# Clocheton sur le faîtage.
		_house(k, 0, -1.2, 2.0, 2.0, ridge - 0.4, 1, false, 0.0, seed_value + 2, info, {"door": "none", "chimney": false, "front_windows": true})
		pin = Vector3(0, ridge + 5.0, -1.2)
	info["pin"] = pin


static func _office(k: MeshKit, type_id: String, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var police: bool = type_id == BuildingCatalog.POLICE
	var floors: int = 2 if (police or lv >= 2) else 1
	var b: Dictionary = _house(k, 0, -1.4, 9.4, 7.6, 0.8, floors, true, foundation, seed_value, info,
			{"stucco_floors": 1, "stucco": BuildingKit.CREAM if police else Color(0.94, 0.94, 0.92),
			"shutter": BLUE_GENDARME if police else Color(0, 0, 0, 0), "door": "front", "spacing": 2.8})
	if not police:
		k.box(Vector3(0, 2.8, 2.5), Vector3(0.6, 0.2, 0.06), Color(0.16, 0.62, 0.42), BuildingKit.KIND_SIGN)
		k.box(Vector3(0, 2.8, 2.5), Vector3(0.2, 0.6, 0.06), Color(0.16, 0.62, 0.42), BuildingKit.KIND_SIGN)
	var vcol: Color = BLUE_GENDARME if police else Color(0.94, 0.94, 0.92)
	BuildingKit.car(k, Vector3(3.2, 0, 4.4), PI * 0.5, vcol)
	if lv >= 3:
		if police:
			k.box(Vector3(-3.2, 0.03, 4.0), Vector3(1.6, 0.02, 1.6), Color(0.32, 0.33, 0.36))
			k.box(Vector3(-3.2, 0.06, 4.0), Vector3(0.9, 0.02, 0.12), BuildingKit.CREAM)
		else:
			BuildingKit.car(k, Vector3(-3.0, 0, 4.4), PI * 0.5, Color(0.94, 0.94, 0.92))
	info["pin"] = _ridge_sign(k, b, 0.0, -1.4, col, glyph, lv)


static func _depot(k: MeshKit, type_id: String, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var snow: bool = type_id == BuildingCatalog.SNOW_CLEARING
	var b: Dictionary = _house(k, -1.0, -1.6, 18.0, 8.6, 0.4, 2, true, foundation, seed_value, info,
			{"wood": Color(0.48, 0.34, 0.24), "door": "none", "front_windows": false, "chimney": false})
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var doors: int = 3 if lv < 3 else 4
	for i: int in doors:
		var u: float = lerpf(2.2, float(front[3]) - 2.2, float(i) / float(doors - 1))
		k.wall_rect(front[0], front[1], front[2], u - 1.5, 0.4, u + 1.5, 4.2, 0.05, Color(0.30, 0.32, 0.36) if snow else Color(0.42, 0.44, 0.46), BuildingKit.KIND_METAL)
		k.wall_rect(front[0], front[1], front[2], u - 1.6, 4.2, u + 1.6, 4.4, 0.07, ORANGE if snow else BuildingKit.WOOD_DARK)
	k.xform = saved
	if snow:
		# Chasse-neige orange à lame, dôme de sel.
		for i: int in (1 if lv == 1 else 2):
			var at: Vector3 = Vector3(-6.0 + i * 6.0, 0, 4.4)
			k.box(at + Vector3(0, 1.1, 0), Vector3(1.8, 0.7, 1.0), ORANGE, MeshKit.KIND_PLAIN, true, ORANGE * 0.8)
			k.box(at + Vector3(1.2, 2.1, 0), Vector3(0.6, 0.4, 0.95), ORANGE * 0.9)
			k.box(at + Vector3(2.4, 0.55, 0), Vector3(0.12, 0.5, 1.4), Color(0.86, 0.80, 0.16))
			for wx: float in [-1.2, 1.0]:
				for s: float in [-1.0, 1.0]:
					k.box(at + Vector3(wx, 0.42, s * 1.0), Vector3(0.42, 0.42, 0.12), BuildingKit.METAL_DARK)
		if lv >= 2:
			TourismModels.blob(k, Vector3(9.6, 1.2, 3.2), 1.6, 1.6, Color(0.78, 0.78, 0.76), MeshKit.KIND_PLAIN, 10)
			k.box(Vector3(9.6, 0.6, 3.2), Vector3(1.6, 0.6, 1.6), Color(0.56, 0.52, 0.48))
	else:
		# Quais de livraison, caisses, camion.
		k.box(Vector3(-1.0, 0.6, 3.4), Vector3(8.4, 0.6, 0.9), CONCRETE)
		for i: int in 4:
			k.box(Vector3(-6.0 + i * 1.1, 1.55, 3.4), Vector3(0.45, 0.35, 0.45), Color(0.62, 0.46, 0.28))
		k.box(Vector3(4.0, 1.9, 5.2), Vector3(2.6, 1.3, 1.1), BuildingKit.CREAM, MeshKit.KIND_PLAIN, true, CONCRETE)
		k.box(Vector3(7.4, 1.3, 5.2), Vector3(0.8, 0.8, 1.05), Color(0.20, 0.40, 0.62))
		if lv >= 3:
			BuildingKit.car(k, Vector3(-8.0, 0, 5.0), 0.0, Color(0.92, 0.92, 0.90))
	info["pin"] = _ridge_sign(k, b, -1.0, -1.6, col, glyph, lv)
