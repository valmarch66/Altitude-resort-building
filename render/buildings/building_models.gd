class_name BuildingModels
extends RefCounted
## Assemblage des bâtiments à partir du kit (BuildingKit), par type et par niveau.
## Repère local : centre de l'emprise, y = 0 au sol fini (plancher), façade principale vers +Z.
## Les trois niveaux gardent la même silhouette de base (bible) :
## - niveau 1 « standard » : bois brut, petites fenêtres, une cheminée, enseigne simple ;
## - niveau 2 « amélioré » : étage en plus ou annexe, volets rouges, balcons, lampadaires, terrasse/auvent ;
## - niveau 3 « premium » : soubassement plus haut, grandes baies, guirlandes, drapeaux, équipements.
## Silhouettes reconnaissables (bible) : billetterie = auvent rayé et guichets ; location = vitrine et
## râteliers de skis ; restaurant = terrasse à parasols ; hôtel = long corps et lucarnes ;
## parking = places tracées sur enrobé (voitures : TrafficView) ; école = jardin des neiges clôturé et tapis.

## Résultat de generate() :
## { "mesh": ArrayMesh (1 surface, sans matériau), "tris": int, "pin": Vector3 (ancre du repère lointain),
##   "smoke": PackedVector3Array (sorties de cheminée, pour une future fumée animée),
##   "fx": Array[Dictionary] (animations : patineurs, lugeurs, vapeur ; voir BuildingFx) }
## L'Hôtel, le Chalet, les loisirs et le décor sont assemblés par TourismModels.
## Étape 12 : personnalisation du joueur (Building.custom, voir BuildingStyle) pendant generate(), lue par
## body() (style, façade, volets, étages, balcons) et BuildingKit.roof (couverture). Vide hors de generate.
static var ctx: Dictionary = {}


## `custom` : Building.custom (vide = modèle d'origine, identique aux versions précédentes).
static func generate(type_id: String, level: int, foundation: float, seed_value: int, custom: Dictionary = {}) -> Dictionary:
	ctx = _make_ctx(type_id, custom)
	BuildingKit.set_roof(str(BuildingStyle.choice(custom, BuildingStyle.ROOF).get("id", "")) if ctx.has("roof") else "")
	var info: Dictionary = _generate(type_id, level, foundation, seed_value, custom)
	ctx = {}
	BuildingKit.set_roof("")
	return info


static func _make_ctx(type_id: String, custom: Dictionary) -> Dictionary:
	var c: Dictionary = {}
	var opts: Array[String] = BuildingStyle.options_for(type_id)
	if custom.is_empty() or opts.is_empty():
		return c
	c["style"] = str(BuildingStyle.choice(custom, BuildingStyle.STYLE).get("id", "traditional"))
	c["facade"] = BuildingStyle.facade_id(custom)
	c["fcolor"] = BuildingStyle.facade_color(custom)
	c["shutter"] = BuildingStyle.shutter_color(custom)
	c["standing"] = str(BuildingStyle.choice(custom, BuildingStyle.STANDING).get("id", "comfort")) if BuildingStyle.STANDING in opts else "comfort"
	if custom.has(BuildingStyle.ROOF):
		c["roof"] = true
	c["floors_left"] = mini(BuildingStyle.floors(custom), BuildingStyle.max_floors(type_id)) if BuildingStyle.FLOORS in opts else 0
	c["balcony"] = BuildingStyle.BALCONY in opts and BuildingStyle.has_flag(custom, BuildingStyle.BALCONY)
	c["terrace"] = BuildingStyle.TERRACE in opts and BuildingStyle.has_flag(custom, BuildingStyle.TERRACE)
	c["main_done"] = false
	c["max_total"] = 6 if BuildingCatalog.is_hotel(type_id) else 4
	# Hôtel équipé ou bâtiment agrandi : fenêtres allégées partout (budget des détails ajoutés).
	c["lite"] = BuildingCatalog.is_hotel(type_id) and (custom.has(BuildingStyle.STARS) or custom.has(BuildingStyle.AMENITIES)) \
			or int(c["floors_left"]) > 0
	return c


static func _generate(type_id: String, level: int, foundation: float, seed_value: int, custom: Dictionary) -> Dictionary:
	var k: MeshKit = MeshKit.new()
	var info: Dictionary = {"pin": Vector3(0, 10, 0), "smoke": PackedVector3Array(), "fx": []}
	var col: Color = BuildingCatalog.color_of(type_id)
	var glyph: String = BuildingCatalog.glyph_of(type_id)
	var size: Vector2 = BuildingCatalog.size_of(type_id)
	var lv: int = clampi(level, 1, 3)
	# Étape 14 (lot W) : établissement d'enseigne = modèle du bar après-ski ou du restaurant, peint à la couleur
	# de l'enseigne (enseigne, auvents), plus riche selon le standing.
	if BuildingCatalog.is_chain(type_id):
		col = Color.html(str(custom.get("chain_color", col.to_html(false))))
		lv = clampi(int(custom.get("chain_standing", 0)) + 1, 1, 3)
	var pad_col: Color = BuildingKit.SNOW * 0.97 if BuildingCatalog.category_of(type_id) == BuildingCatalog.CAT_DECOR else BuildingKit.TRODDEN
	BuildingKit.pad(k, size.x - 0.8, size.y - 0.8, 0.0, foundation, pad_col)
	match type_id:
		BuildingCatalog.TICKETS:
			_tickets(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.RENTAL:
			_rental(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.RESTAURANT, BuildingCatalog.CHAIN_RESTAURANT:
			_restaurant(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.CHAIN_TEAROOM:
			ResortModels.build(k, BuildingCatalog.APRES_SKI, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.PARKING:
			_parking(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SCHOOL:
			_school(k, lv, foundation, seed_value, col, glyph, info)
		_:
			if not CatalogModels.build(k, type_id, lv, foundation, seed_value, col, glyph, info) \
					and not ResortModels.build(k, type_id, lv, foundation, seed_value, col, glyph, info):
				TourismModels.build(k, type_id, lv, foundation, seed_value, col, glyph, info)
	# Niveaux 4 et 5 : même modèle que le niveau 3, enrichi de la parure de prestige ; le standing Prestige,
	# et un hôtel de 4 étoiles ou plus, la reçoivent aussi (palace et 5 étoiles : couronne dorée).
	ResortModels.prestige(k, level, size, seed_value, info)
	# Parure légère du standing choisi (sans doublon avec celle des niveaux 4 et 5).
	var tier: int = 1 if str(ctx.get("standing", "")) == "prestige" else 0
	if BuildingCatalog.is_hotel(type_id):
		var stars: int = clampi(int(custom.get(BuildingStyle.STARS, BuildingCatalog.default_stars(type_id, level))), 1, 6)
		if custom.has(BuildingStyle.STARS):
			tier = maxi(tier, stars - 3)
		CatalogModels.hotel_dressing(k, type_id, stars, custom, size, seed_value, info)
	if tier > 0 and level < 4:
		CatalogModels.standing_parure(k, tier, size, info)
	if bool(ctx.get("terrace", false)):
		CatalogModels.terrace(k, size, foundation, col)
	info["tris"] = k.tri_count
	info["mesh"] = k.commit()
	return info


## Corps de chalet : soubassement, murs en madriers, pignons, toit enneigé, fenêtres, porte, cheminée.
## ridge_x : faîtage parallèle à la façade (long pan vers l'avant) ; sinon pignon vers l'avant.
## opts : shutter (Color), door ("front" | "side" | "none"), front_windows (bool), spacing (float),
##        french_from / french_to (int : étages à portes-fenêtres sur la façade, pour les balcons),
##        chimney (bool), wood (Color), red_door (bool), stucco_floors (int : étages bas crépis), stucco (Color).
## Renvoie { xform, walls, front (mur avant, repère xform), eave, ridge_top, lw, ld }.
static func body(k: MeshKit, center: Vector3, w_x: float, d_z: float, base_h: float, floors: int,
		ridge_x: bool, foundation: float, seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var saved: Transform3D = k.xform
	var lw: float = d_z if ridge_x else w_x
	var ld: float = w_x if ridge_x else d_z
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5 if ridge_x else 0.0), center)
	k.xform = saved * xf
	var wood: Color = opts.get("wood", BuildingKit.WOOD)
	var shutter: Color = opts.get("shutter", Color(0, 0, 0, 0))
	var spacing: float = float(opts.get("spacing", 3.2))
	var win_w: float = 1.1
	var win_h: float = 1.35
	var lintel: bool = true
	var extra_balcony: bool = false
	if not ctx.is_empty():
		# Personnalisation (étape 12) : le premier corps du modèle reçoit les étages en plus.
		if not bool(ctx["main_done"]):
			ctx["main_done"] = true
			# Bible : chalets et petits bâtiments 4 étages au plus, hôtels 6 (grand hôtel).
			var add: int = mini(int(ctx["floors_left"]), maxi(0, int(ctx["max_total"]) - floors))
			if add > 0:
				# Même nombre de fenêtres au total (budget de triangles) : un peu plus espacées.
				spacing *= float(floors + add) / float(floors)
				floors += add
			extra_balcony = bool(ctx["balcony"]) and not opts.has("french_from")
		var style: String = str(ctx["style"])
		var fc: Color = ctx["fcolor"]
		if style == "contemporary":
			wood = Color(0.60, 0.53, 0.44)
			win_w = 1.7
			win_h = 1.9
			spacing *= 0.9
			lintel = false
		elif style == "savoyard" and int(opts.get("stucco_floors", 0)) == 0:
			opts = opts.duplicate()
			opts["stucco_floors"] = 1
			opts["stucco"] = BuildingKit.STONE
		match str(ctx["facade"]):
			"wood":
				if fc.a > 0.0:
					wood = fc
			"stone":
				opts = opts.duplicate()
				opts["stucco_floors"] = maxi(1, int(opts.get("stucco_floors", 0)))
				opts["stucco"] = fc if fc.a > 0.0 else BuildingKit.STONE
				opts["stone_walls"] = true
			"render":
				opts = opts.duplicate()
				opts["stucco_floors"] = maxi(int(opts.get("stucco_floors", 0)), maxi(1, floors - 1))
				opts["stucco"] = fc if fc.a > 0.0 else BuildingKit.STUCCO
				opts["stone_walls"] = false
		var sc: Color = ctx["shutter"]
		if sc.a > 0.0:
			shutter = sc
		if str(ctx["standing"]) == "budget":
			shutter = Color(0, 0, 0, 0)
			wood = wood.darkened(0.12)
	BuildingKit.plinth(k, lw, ld, base_h, foundation + center.y, seed_value)
	var eave: float = base_h + floors * BuildingKit.STOREY
	# Étages crépis (hôtel) : murs enduits crème sous les madriers, bandeau de bois à la jonction.
	var stucco_floors: int = clampi(int(opts.get("stucco_floors", 0)), 0, floors)
	var wood_y: float = base_h + stucco_floors * BuildingKit.STOREY
	if stucco_floors > 0:
		var sc: Color = opts.get("stucco", BuildingKit.STUCCO)
		var stone: bool = bool(opts.get("stone_walls", sc.is_equal_approx(BuildingKit.STONE)))   # pierre : pas de colombages
		var back_i: int = 1 if ridge_x else 2   # mur arrière : crépi nu (budget de triangles)
		var swl: Array[Array] = BuildingKit.walls(lw, ld)
		for wi0: int in 4:
			var wl: Array = swl[wi0]
			k.wall_rect(wl[0], wl[1], wl[2], 0.0, base_h, wl[3], wood_y, 0.0, MeshKit.jitter(sc, seed_value, 0.02), BuildingKit.KIND_STONE if stone else BuildingKit.KIND_STUCCO)
			k.wall_rect(wl[0], wl[1], wl[2], -0.1, wood_y - 0.22, float(wl[3]) + 0.1, wood_y, 0.08, BuildingKit.WOOD_DARK, BuildingKit.KIND_WOOD)
			if float(wl[3]) >= 3.0 and wi0 != back_i and not stone:
				_half_timber(k, wl, base_h, stucco_floors)
	if wood_y < eave - 0.01:
		BuildingKit.log_walls(k, lw, ld, wood_y, eave, wood, seed_value)
	var rise: float = BuildingKit.rise_of(lw)
	BuildingKit.gable_fill(k, lw, ld, eave, rise, wood, seed_value)
	var ridge_top: float = BuildingKit.roof(k, lw, ld, eave)
	var ws: Array[Array] = BuildingKit.walls(lw, ld)
	var stone_ws: Array[Array] = BuildingKit.walls(lw + 0.24, ld + 0.24)
	var front_i: int = 3 if ridge_x else 0
	var door_mode: String = str(opts.get("door", "front"))
	BuildingKit.lite_windows = not ctx.is_empty() and (floors >= 3 or bool(ctx.get("lite", false)))
	for wi: int in 4:
		var is_front: bool = wi == front_i
		if is_front and not bool(opts.get("front_windows", true)):
			continue
		var length: float = ws[wi][3]
		if length < 2.4:
			continue
		# Volets et linteaux sur la façade et les pignons seulement (l'arrière reste sobre : moins de triangles).
		if wi == (front_i + 2) % 4 and not ctx.is_empty():
			continue   # bâtiment personnalisé : arrière sans fenêtres (budget des détails choisis)
		var sh: Color = Color(0, 0, 0, 0) if wi == (front_i + 2) % 4 else shutter
		var tf: int = int(opts.get("french_from", 99)) if is_front else 99
		var tt: int = int(opts.get("french_to", 99))
		BuildingKit.window_rows(k, ws[wi], base_h, floors, spacing * (1.25 if wi == (front_i + 2) % 4 else 1.0), sh, false, win_w, win_h, tf, tt, lintel and wi != (front_i + 2) % 4)
	BuildingKit.lite_windows = false
	# Balcons choisis par le joueur (étape 12) : un balcon filant par étage, sur la façade.
	if extra_balcony and ws[front_i][3] >= 4.0:
		var bwood: Color = BuildingKit.WOOD_NEW * 0.9 if str(ctx.get("style", "")) != "contemporary" else BuildingKit.METAL_DARK
		if floors <= 1:
			CatalogModels.flat_balcony(k, ws[front_i], 0.4, float(ws[front_i][3]) - 0.4, eave - 0.15, 1.1, bwood)
		for f: int in range(1, floors):
			CatalogModels.flat_balcony(k, ws[front_i], 0.4, float(ws[front_i][3]) - 0.4, base_h + f * BuildingKit.STOREY - 0.08, 1.35, bwood)
	# Fenêtre de pignon sous le faîtage.
	for wi: int in [0, 2]:
		if rise > 2.2:
			BuildingKit.window(k, ws[wi][0], ws[wi][1], ws[wi][2], lw * 0.5, eave + 0.35, 0.9, 1.0, shutter)
	var red_door: bool = bool(opts.get("red_door", false))
	if door_mode == "front":
		var sw: Array = stone_ws[front_i]
		BuildingKit.door(k, sw[0], sw[1], sw[2], float(sw[3]) * 0.5, 0.0, red_door)
	elif door_mode == "side":
		var side_i: int = 0 if ridge_x else 1
		var sw2: Array = stone_ws[side_i]
		BuildingKit.door(k, sw2[0], sw2[1], sw2[2], float(sw2[3]) * 0.5, 0.0, red_door)
	var smoke: Vector3 = Vector3.INF
	if bool(opts.get("chimney", true)):
		var cx: float = lw * 0.22
		var cz: float = -ld * 0.22
		var roof_y: float = eave + rise - absf(cx) * tan(deg_to_rad(BuildingKit.PITCH_DEG))
		smoke = k.xform * BuildingKit.chimney(k, cx, cz, roof_y, ridge_top + 0.9)
		smoke = saved.affine_inverse() * smoke
	k.xform = saved
	return {"xform": saved * xf, "walls": ws, "front": ws[front_i], "stone_front": stone_ws[front_i],
			"eave": eave, "ridge_top": ridge_top, "lw": lw, "ld": ld, "rise": rise, "smoke": smoke}


## Colombages sur les étages crépis : poteaux tous les ~3,4 m, sablières à chaque étage et contrefiches
## obliques dans les travées d'angle (bois brun sur enduit clair, typique des grands chalets-hôtels).
static func _half_timber(k: MeshKit, wl: Array, base_h: float, floors: int) -> void:
	var o: Vector3 = wl[0]
	var r: Vector3 = wl[1]
	var n: Vector3 = wl[2]
	var length: float = wl[3]
	var bays: int = maxi(1, int(round(length / 3.4)))
	var step: float = length / float(bays)
	var tw: float = 0.11
	var off: float = 0.035
	for f: int in floors:
		var y0: float = base_h + f * BuildingKit.STOREY
		var y1: float = y0 + BuildingKit.STOREY - 0.22
		k.wall_rect(o, r, n, 0.0, y0, length, y0 + 0.2, off, BuildingKit.TIMBER, BuildingKit.KIND_WOOD)
		for i: int in bays + 1:
			var u: float = clampf(i * step, tw, length - tw)
			k.wall_rect(o, r, n, u - tw, y0 + 0.2, u + tw, y1, off, BuildingKit.TIMBER, BuildingKit.KIND_WOOD)
		# Contrefiches dans les travées d'angle (en V vers le coin), au premier étage crépi seulement.
		for side: int in ([0, 1] if f == 0 else []):
			var ua: float = tw if side == 0 else length - tw
			var ub: float = ua + (step * 0.55 if side == 0 else -step * 0.55)
			var base: Vector3 = o + n * (off + 0.005)
			var pa: Vector3 = base + r * ua + Vector3.UP * (y0 + 0.25)
			var pb: Vector3 = base + r * ub + Vector3.UP * (y1 - 0.1)
			var dir: Vector3 = (pb - pa).normalized()
			var perp: Vector3 = dir.cross(n).normalized() * tw
			k.quad(pa - perp, pb - perp, pb + perp, pa + perp, BuildingKit.TIMBER * 0.92, BuildingKit.KIND_WOOD, n)


static func _add_smoke(info: Dictionary, b: Dictionary) -> void:
	var s: Vector3 = b["smoke"]
	if s != Vector3.INF:
		# Étape 14 : un PackedVector3Array est copié par valeur ; on réécrit le tableau dans `info`
		# (l'ancien append sur la copie castée ne gardait aucun point).
		var arr: PackedVector3Array = info["smoke"]
		arr.append(s)
		info["smoke"] = arr


## Enseigne posée sur le faîtage (deux jambes), face vers +z ; renvoie le sommet.
static func _roof_sign(k: MeshKit, at: Vector3, radius: float, col: Color, glyph: String) -> Vector3:
	var c: Vector3 = at + Vector3(0, radius * 1.15, 0)
	for sx: float in [-radius * 0.6, radius * 0.6]:
		k.box(at + Vector3(sx, radius * 0.4, 0), Vector3(0.1, radius * 0.45, 0.1), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
	BuildingKit.sign_plate(k, Transform3D(Basis.IDENTITY, c), radius, col, glyph)
	k.box(c + Vector3(0, radius * 1.17, 0), Vector3(radius * 0.55, 0.08, 0.16), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	return c + Vector3(0, radius * 1.25, 0)


# --- Billetterie : auvent rayé et guichets ---------------------------------------------------------
static func _tickets(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var w: float = 8.0 if lv < 3 else 10.0
	var base_h: float = 0.9 if lv < 3 else 1.6
	var floors: int = 1 if lv == 1 else 2
	var shutter: Color = BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0)
	var b: Dictionary = body(k, Vector3(0, 0, -1.6), w, 6.0, base_h, floors, true, foundation, seed_value,
			{"shutter": shutter, "front_windows": false, "door": "side"})
	_add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	# Guichets : grandes ouvertures vitrées avec comptoir, sous un auvent rayé.
	var count: int = 2 if lv < 3 else 3
	for i: int in count:
		var uc: float = length * (i + 0.5) / count
		BuildingKit.bay(k, front[0], front[1], front[2], uc - 0.95, uc + 0.95, base_h + 0.45, base_h + 1.95)
		k.wall_rect(front[0], front[1], front[2], uc - 1.1, base_h + 0.3, uc + 1.1, base_h + 0.45, 0.35, BuildingKit.WOOD_DARK)
	if floors >= 2:
		for i: int in 3:
			var uc2: float = length * (i + 0.5) / 3.0
			if lv >= 3:
				BuildingKit.bay(k, front[0], front[1], front[2], uc2 - 0.9, uc2 + 0.9, base_h + 3.6, base_h + 5.3)
			else:
				BuildingKit.window(k, front[0], front[1], front[2], uc2, base_h + 3.85, 1.1, 1.35, shutter)
	BuildingKit.awning(k, front, -0.3, length + 0.3, base_h + 2.55, 2.3)
	if lv >= 3:
		var o: Vector3 = front[0]
		var r: Vector3 = front[1]
		var n: Vector3 = front[2]
		BuildingKit.string_lights(k, o + n * 2.4 + Vector3.UP * (base_h + 1.55), o + r * length + n * 2.4 + Vector3.UP * (base_h + 1.55), 0.25, 14)
	k.xform = saved
	var ridge_top: float = b["ridge_top"]
	info["pin"] = _roof_sign(k, Vector3(0, ridge_top - 0.3, -1.6), 1.5 + 0.25 * lv, col, glyph)
	if lv >= 2:
		# Portiques d'accès (tourniquets) devant les guichets.
		for i: int in 4:
			var x: float = -3.0 + i * 2.0
			k.box(Vector3(x, 0.55, 4.6), Vector3(0.22, 0.55, 0.5), BuildingKit.METAL, BuildingKit.KIND_METAL)
			k.box(Vector3(x, 1.15, 4.6), Vector3(0.25, 0.06, 0.55), BuildingKit.RED)
			if i < 3:
				k.box(Vector3(x + 1.0, 0.9, 4.6), Vector3(0.75, 0.04, 0.04), BuildingKit.METAL_DARK)
		BuildingKit.lamp(k, Vector3(-5.0, 0, 4.8))
		BuildingKit.lamp(k, Vector3(5.0, 0, 4.8))
	if lv >= 3:
		BuildingKit.flag(k, Vector3(-5.2, 0, 2.6), 8.0)
		BuildingKit.flag(k, Vector3(5.2, 0, 2.6), 8.0)


# --- Location de skis : vitrine et râteliers ------------------------------------------------------
static func _rental(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 1 if lv < 3 else 2
	var shutter: Color = BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0)
	var bx: float = -1.2 if lv >= 2 else -0.5
	var b: Dictionary = body(k, Vector3(bx, 0, -1.3), 7.0, 6.5, 0.8, floors, false, foundation, seed_value,
			{"shutter": shutter, "front_windows": false, "door": "none"})
	_add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var sf: Array = b["stone_front"]
	# Vitrine (bas, sur le soubassement) et porte.
	BuildingKit.bay(k, front[0], front[1], front[2], 0.6, 4.2, 0.95, 2.75)
	BuildingKit.door(k, sf[0], sf[1], sf[2], 5.6, 0.0, true)
	if floors >= 2:
		if lv >= 3:
			BuildingKit.bay(k, front[0], front[1], front[2], 1.0, 6.0, 4.3, 5.9)
		BuildingKit.balcony(k, front, 0.4, 6.6, 3.75, 1.2, BuildingKit.WOOD)
	BuildingKit.awning(k, front, 0.3, 4.5, 3.25, 1.3, lv >= 2)
	k.xform = saved
	info["pin"] = BuildingKit.sign_post(k, Vector3(4.6, 0, 4.6), 3.0, 1.1 + 0.15 * lv, col, glyph)
	BuildingKit.ski_rack(k, Vector3(bx - 0.5, 0, 3.9), 3.4, seed_value)
	if lv >= 2:
		# Annexe d'entretien (petit volume accolé, toit enneigé).
		var a: Dictionary = body(k, Vector3(bx + 5.3, 0, -2.0), 3.6, 4.6, 0.6, 1, false, foundation, seed_value + 5,
				{"shutter": shutter, "door": "front", "chimney": false, "spacing": 3.6})
		_add_smoke(info, a)
		BuildingKit.ski_rack(k, Vector3(-5.3, 0, 0.0), 3.0, seed_value + 3, PI * 0.5)
		BuildingKit.lamp(k, Vector3(1.6, 0, 4.9))
	if lv >= 3:
		BuildingKit.ski_rack(k, Vector3(bx + 3.2, 0, 4.4), 2.6, seed_value + 9)
		BuildingKit.flag(k, Vector3(-5.0, 0, 4.8), 7.5)
		BuildingKit.string_lights(k, Vector3(-4.8, 3.4, 2.1), Vector3(4.4, 3.3, 4.6), 0.4, 12)


# --- Restaurant : terrasse ------------------------------------------------------------------------
static func _restaurant(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var w: float = 10.0 if lv < 3 else 11.5
	var floors: int = 1 if lv == 1 else 2
	var shutter: Color = BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0)
	var cx: float = -10.8 + w * 0.5
	var b: Dictionary = body(k, Vector3(cx, 0, -1.2), w, 7.5, 0.9, floors, true, foundation, seed_value,
			{"shutter": shutter, "front_windows": lv < 3, "door": "front", "spacing": 3.0})
	_add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	if lv >= 3:
		BuildingKit.bay(k, front[0], front[1], front[2], 0.6, length * 0.5 - 1.3, 1.3, 3.2)
		BuildingKit.bay(k, front[0], front[1], front[2], length * 0.5 + 1.3, length - 0.6, 1.3, 3.2)
		BuildingKit.bay(k, front[0], front[1], front[2], 0.8, length - 0.8, 4.6, 6.2)
	if lv >= 2:
		BuildingKit.balcony(k, front, 0.3, length - 0.3, 3.75, 1.3, BuildingKit.WOOD)
	k.xform = saved
	var ridge_top: float = b["ridge_top"]
	info["pin"] = _roof_sign(k, Vector3(cx, ridge_top - 0.3, -1.2), 1.6 + 0.2 * lv, col, glyph)
	# Terrasse en bois (plancher surélevé) à droite.
	var tx0: float = cx + w * 0.5 + 0.4
	var tx1: float = 11.2
	var tz0: float = -4.6 if lv >= 2 else -3.0
	var tz1: float = 5.0
	var deck_y: float = 0.45
	k.box(Vector3((tx0 + tx1) * 0.5, deck_y * 0.5 - foundation * 0.5, (tz0 + tz1) * 0.5),
			Vector3((tx1 - tx0) * 0.5, (deck_y + foundation) * 0.5, (tz1 - tz0) * 0.5), BuildingKit.WOOD_NEW, MeshKit.KIND_PLAIN, true, BuildingKit.WOOD_DARK)
	var p0: Vector3 = Vector3(tx0, deck_y, tz1)
	BuildingKit.fence(k, p0, Vector3(tx1, deck_y, tz1), BuildingKit.WOOD)
	BuildingKit.fence(k, Vector3(tx1, deck_y, tz0), Vector3(tx1, deck_y, tz1), BuildingKit.WOOD)
	var spots: Array[Vector3] = [Vector3(tx0 + 2.5, deck_y, 2.4), Vector3(tx1 - 2.4, deck_y, 1.0)]
	if lv >= 2:
		spots.append(Vector3(tx0 + 2.5, deck_y, -2.2))
		spots.append(Vector3(tx1 - 2.4, deck_y, -2.8))
	for i: int in spots.size():
		BuildingKit.parasol(k, spots[i], BuildingKit.RED if i % 2 == 0 else col)
	if lv >= 2:
		BuildingKit.lamp(k, Vector3(tx0 - 0.2, 0, 5.4))
	if lv >= 3:
		# Terrasse chauffée : brise-vent vitrés, chauffages, guirlandes, drapeaux.
		for z: float in [tz0, tz1]:
			k.box(Vector3((tx0 + tx1) * 0.5, deck_y + 0.95, z), Vector3((tx1 - tx0) * 0.5, 0.55, 0.04), Color(0.72, 0.82, 0.88), MeshKit.KIND_PLAIN)
		for hp: Vector3 in [Vector3(tx0 + 5.0, deck_y, 0.0), Vector3(tx1 - 0.8, deck_y, 4.2)]:
			k.box(hp + Vector3(0, 1.1, 0), Vector3(0.07, 1.1, 0.07), BuildingKit.METAL, BuildingKit.KIND_METAL)
			k.box(hp + Vector3(0, 2.3, 0), Vector3(0.35, 0.12, 0.35), BuildingKit.GLASS, MeshKit.KIND_GLOW)
		for i: int in 3:
			var z2: float = lerpf(tz0 + 1.0, tz1 - 0.5, float(i) / 2.0)
			BuildingKit.string_lights(k, Vector3(tx0, 3.6, z2), Vector3(tx1, 3.2, z2), 0.4, 10)
		BuildingKit.flag(k, Vector3(tx1 - 0.3, deck_y, tz0 + 0.3), 7.5)


# --- Parking : lot de ParkingLot.STALLS places tracées (les voitures sont dessinées par TrafficView) ---
static func _parking(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var asphalt: Color = Color(0.30, 0.31, 0.34)
	var line_col: Color = Color(0.92, 0.92, 0.90)
	# Enrobé sur toute la dalle (au-dessus du pad).
	k.quad(Vector3(-11.6, 0.02, -11.6), Vector3(11.6, 0.02, -11.6), Vector3(11.6, 0.02, 11.6), Vector3(-11.6, 0.02, 11.6),
			asphalt, MeshKit.KIND_PLAIN, Vector3.UP)
	# Lignes des emplacements (traits de séparation) et numéro de rang (bande de fond).
	var hd: float = ParkingLot.STALL_DEPTH * 0.5
	for i: int in ParkingLot.STALLS:
		var p: Vector3 = ParkingLot.stall_local(i)
		for sx: float in [-0.5, 0.5]:
			var x: float = p.x + sx * ParkingLot.STALL_W
			k.quad(Vector3(x - 0.06, 0.04, p.y - hd), Vector3(x + 0.06, 0.04, p.y - hd),
					Vector3(x + 0.06, 0.04, p.y + hd), Vector3(x - 0.06, 0.04, p.y + hd), line_col, MeshKit.KIND_PLAIN, Vector3.UP)
		# Butée au fond de la place.
		var back: float = p.y - hd if p.z > 1.0 else p.y + hd
		k.box(Vector3(p.x, 0.1, back), Vector3(0.7, 0.08, 0.12), Color(0.80, 0.78, 0.74))
	# Flèches de circulation sur la voie d'entrée et l'allée.
	for z: float in [9.0, 3.0]:
		_arrow(k, Vector3(ParkingLot.LANE_X, 0.05, z), PI, line_col)
	_arrow(k, Vector3(2.0, 0.05, ParkingLot.AISLE_Z), -PI * 0.5, line_col)
	# Bande d'entrée : bordure de neige devant les places, guérite, barrière et grand panneau P.
	k.box(Vector3(-2.0, 0.2, 6.6), Vector3(9.6, 0.2, 0.5), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	var hut: Dictionary = body(k, Vector3(-8.5, 0, 9.4), 3.2, 3.0, 0.5, 1, false, foundation, seed_value,
			{"door": "front", "chimney": lv >= 2, "spacing": 4.0, "shutter": BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0)})
	_add_smoke(info, hut)
	k.box(Vector3(ParkingLot.LANE_X - 2.3, 0.55, 10.8), Vector3(0.18, 0.55, 0.18), BuildingKit.WOOD_DARK)
	k.box(Vector3(ParkingLot.LANE_X - 0.6, 1.05, 10.8), Vector3(1.6, 0.06, 0.06), BuildingKit.RED)
	info["pin"] = BuildingKit.sign_post(k, Vector3(-3.0, 0, 10.6), 3.6, 1.3 + 0.15 * lv, col, glyph)
	if lv >= 2:
		for p: Vector3 in [Vector3(-11.2, 0, -3.0), Vector3(0.0, 0, -11.3), Vector3(11.2, 0, -3.0)]:
			BuildingKit.lamp(k, p)
	if lv >= 3:
		# Abri à navettes : poteaux, toit enneigé, banc.
		for sx: float in [-2.2, 2.2]:
			for sz: float in [9.4, 11.2]:
				k.box(Vector3(2.2 + sx, 1.3, sz), Vector3(0.1, 1.3, 0.1), BuildingKit.WOOD_DARK)
		var saved: Transform3D = k.xform
		k.xform = saved * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(2.2, 0, 10.3))
		BuildingKit.roof(k, 2.4, 5.0, 2.6, 0.3)
		k.xform = saved
		k.box(Vector3(2.2, 0.45, 10.9), Vector3(2.0, 0.06, 0.3), BuildingKit.RED)
		BuildingKit.flag(k, Vector3(-11.2, 0, 11.2), 8.0)


## Flèche peinte au sol (pointe vers yaw ; 0 = +z).
static func _arrow(k: MeshKit, at: Vector3, yaw: float, col: Color) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	k.quad(Vector3(-0.15, 0, -1.0), Vector3(0.15, 0, -1.0), Vector3(0.15, 0, 0.3), Vector3(-0.15, 0, 0.3), col, MeshKit.KIND_PLAIN, Vector3.UP)
	k.tri(Vector3(-0.55, 0, 0.3), Vector3(0.55, 0, 0.3), Vector3(0, 0, 1.1), col, MeshKit.KIND_PLAIN, Vector3.UP)
	k.xform = saved


# --- École de ski : chalet des moniteurs et jardin des neiges ------------------------------------
static func _school(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 1 if lv < 3 else 2
	var shutter: Color = BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0)
	var b: Dictionary = body(k, Vector3(-7.0, 0, -1.0), 8.0, 7.5, 0.8, floors, false, foundation, seed_value,
			{"shutter": shutter, "door": "front", "red_door": true, "spacing": 3.0})
	_add_smoke(info, b)
	if lv >= 2:
		var saved: Transform3D = k.xform
		k.xform = b["xform"]
		BuildingKit.awning(k, b["front"], 1.5, 6.5, 3.2, 1.4, true)
		k.xform = saved
	info["pin"] = BuildingKit.sign_post(k, Vector3(-1.6, 0, 4.8), 3.4, 1.2 + 0.15 * lv, col, glyph)
	# Jardin des neiges clôturé (piquets alternés rouge / bois).
	var gx0: float = 0.4
	var gx1: float = 11.3
	var gz0: float = -5.2
	var gz1: float = 5.2
	BuildingKit.fence(k, Vector3(gx0, 0, gz1), Vector3(gx1, 0, gz1), BuildingKit.WOOD, true)
	BuildingKit.fence(k, Vector3(gx1, 0, gz0), Vector3(gx1, 0, gz1), BuildingKit.WOOD, true)
	BuildingKit.fence(k, Vector3(gx0, 0, gz0), Vector3(gx1, 0, gz0), BuildingKit.WOOD, true)
	# Piquets de slalom (rouge alpin / crème) et bonhomme de neige.
	for i: int in 3:
		var p: Vector3 = Vector3(7.9 + i * 1.1, 0, -3.4 + (i % 2) * 1.6)
		k.box(p + Vector3(0, 0.6, 0), Vector3(0.06, 0.6, 0.06), BuildingKit.RED if i % 2 == 0 else BuildingKit.CREAM)
	var sm: Vector3 = Vector3(9.6, 0, 3.2)
	k.box(sm + Vector3(0, 0.45, 0), Vector3(0.5, 0.45, 0.5), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	k.box(sm + Vector3(0, 1.15, 0), Vector3(0.36, 0.3, 0.36), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	k.box(sm + Vector3(0, 1.58, 0), Vector3(0.25, 0.18, 0.25), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	k.box(sm + Vector3(0, 1.62, 0.3), Vector3(0.05, 0.05, 0.12), Color(0.9, 0.5, 0.2))
	k.box(sm + Vector3(0, 1.3, 0), Vector3(0.4, 0.07, 0.4), BuildingKit.RED)
	if lv >= 2:
		_carpet(k, Vector3(3.0, 0, 3.8), 8.0)
	if lv >= 3:
		_carpet(k, Vector3(6.2, 0, 3.8), 8.0)
		# Arche d'arrivée et drapeaux.
		for sx: float in [1.4, 4.6]:
			k.box(Vector3(sx, 1.4, 4.4), Vector3(0.12, 1.4, 0.12), BuildingKit.CREAM)
		k.box(Vector3(3.0, 2.85, 4.4), Vector3(1.75, 0.3, 0.08), BuildingKit.RED)
		BuildingKit.flag(k, Vector3(11.0, 0, -4.8), 7.0)
		BuildingKit.flag(k, Vector3(-11.2, 0, 4.8), 7.0)


## Tapis roulant des débutants : bande sombre en légère pente, arceaux de la galerie.
static func _carpet(k: MeshKit, start: Vector3, length: float) -> void:
	var a: Vector3 = start
	var b: Vector3 = start + Vector3(0, 1.2, -length)
	var hw: float = 0.6
	k.quad(a + Vector3(-hw, 0.08, 0), a + Vector3(hw, 0.08, 0), b + Vector3(hw, 0.08, 0), b + Vector3(-hw, 0.08, 0), Color(0.2, 0.22, 0.26), MeshKit.KIND_PLAIN, Vector3.UP)
	for sx: float in [-hw - 0.1, hw + 0.1]:
		k.quad(a + Vector3(sx, -0.3, 0), b + Vector3(sx, -0.3, 0), b + Vector3(sx, 0.2, 0), a + Vector3(sx, 0.2, 0), BuildingKit.METAL, BuildingKit.KIND_METAL, Vector3(signf(sx), 0, 0))
	for i: int in 5:
		var p: Vector3 = a.lerp(b, (i + 0.5) / 5.0)
		k.box(p + Vector3(-hw - 0.1, 0.9, 0), Vector3(0.05, 0.8, 0.05), BuildingKit.METAL, BuildingKit.KIND_METAL)
		k.box(p + Vector3(hw + 0.1, 0.9, 0), Vector3(0.05, 0.8, 0.05), BuildingKit.METAL, BuildingKit.KIND_METAL)
		k.box(p + Vector3(0, 1.72, 0), Vector3(hw + 0.15, 0.05, 0.05), BuildingKit.CREAM)
