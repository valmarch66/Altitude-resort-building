class_name TourismModels
extends RefCounted
## Modèles du tourisme (bible graphique) : Hôtel de standing, Chalet de vacances, loisirs (patinoire,
## spa, boutiques, piste de luge, place du village) et petit décor (sapins décorés, lampadaires, arche).
## Même repère et même kit que BuildingModels (centre de l'emprise, y = 0 au sol fini, façade vers +Z,
## couleurs par sommet, un seul maillage). Trois niveaux sur une même silhouette :
## niveau 1 sobre, niveau 2 accents rouges et lumières, niveau 3 premium (guirlandes, drapeaux, verre).
## Les animations (patineurs, lugeurs, vapeur) sont décrites dans info["fx"] et jouées par BuildingFx.
## Budget : < 3 000 triangles par bâtiment (vérifié par tests/test_village.gd).


static func build(k: MeshKit, type_id: String, lv: int, foundation: float, seed_value: int, col: Color,
		glyph: String, info: Dictionary) -> void:
	match type_id:
		BuildingCatalog.HOTEL:
			_hotel(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.CHALET:
			_chalet(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SKATING:
			_skating(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SPA:
			_spa(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SHOPS:
			_shops(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.SLEDGE:
			_sledge(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.PLAZA:
			_plaza(k, lv, foundation, seed_value, col, glyph, info)
		BuildingCatalog.DECOR_TREES:
			_decor_trees(k, lv, seed_value, info)
		BuildingCatalog.DECOR_LAMPS:
			_decor_lamps(k, lv, seed_value, info)
		BuildingCatalog.DECOR_ARCH:
			_decor_arch(k, lv, seed_value, info)


static func _fx(info: Dictionary, d: Dictionary) -> void:
	(info["fx"] as Array).append(d)


# --- Pièces communes ------------------------------------------------------------------------------

## Sapin à trois étages coniques (pointes enneigées). deco : 0 nu, 1 boules rouges et dorées,
## 2 boules + guirlande lumineuse, 3 idem + étoile lumineuse au sommet. Renvoie le sommet.
static func fir(k: MeshKit, at: Vector3, h: float, deco: int, seed_value: int) -> Vector3:
	var trunk_h: float = h * 0.14
	k.box(at + Vector3(0, trunk_h * 0.5, 0), Vector3(h * 0.045, trunk_h * 0.5, h * 0.045), BuildingKit.WOOD_DARK)
	var tiers: int = 3
	var sides: int = 6
	var rot: float = BuildingKit.h01(seed_value, 5) * TAU
	var green: Color = MeshKit.jitter(BuildingKit.FIR, seed_value, 0.06)
	for t: int in tiers:
		var y0: float = trunk_h + (h - trunk_h) * 0.27 * t
		var y1: float = y0 + (h - trunk_h) * (0.46 if t < tiers - 1 else 0.48)
		if t == tiers - 1:
			y1 = h
		var r: float = h * (0.34 - 0.085 * t)
		var apex: Vector3 = at + Vector3(0, y1, 0)
		for i: int in sides:
			var a0: float = rot + TAU * i / sides
			var a1: float = rot + TAU * (i + 1) / sides
			var p0: Vector3 = at + Vector3(cos(a0) * r, y0, sin(a0) * r)
			var p1: Vector3 = at + Vector3(cos(a1) * r, y0, sin(a1) * r)
			var m0: Vector3 = p0.lerp(apex, 0.55)
			var m1: Vector3 = p1.lerp(apex, 0.55)
			var out: Vector3 = Vector3(cos((a0 + a1) * 0.5), 0.6, sin((a0 + a1) * 0.5))
			k.quad(p0, p1, m1, m0, green * (0.92 if i % 2 == 0 else 1.0), MeshKit.KIND_PLAIN, out)
			k.tri(m0, m1, apex, BuildingKit.SNOW, MeshKit.KIND_SNOW, out)
			k.tri(p0, p1, at + Vector3(0, y0 + 0.2, 0), green * 0.55, MeshKit.KIND_PLAIN, Vector3.DOWN)
		if deco >= 1:
			for j: int in 3:
				var a: float = rot + TAU * (j + 0.5 * t) / 3.0
				var p: Vector3 = at + Vector3(cos(a) * r * 0.78, y0 + 0.12 * h * 0.3, sin(a) * r * 0.78)
				var bc: Color = BuildingKit.RED if (j + t) % 2 == 0 else Color(0.95, 0.76, 0.32)
				BuildingKit.bulb(k, p, 0.2 * maxf(1.0, h / 5.0), bc)
		if deco >= 2:
			for j: int in 4:
				var a2: float = rot + TAU * (j + 0.5) / 4.0 + t * 0.4
				var p2: Vector3 = at + Vector3(cos(a2) * r * 0.62, lerpf(y0, y1, 0.32), sin(a2) * r * 0.62)
				BuildingKit.bulb(k, p2, 0.1 * maxf(1.0, h / 5.0), BuildingKit.GLASS, BuildingKit.KIND_BULB)
	var top: Vector3 = at + Vector3(0, h, 0)
	if deco >= 3:
		star(k, top + Vector3(0, h * 0.06, 0), h * 0.09)
	return top


## Étoile lumineuse plate (deux faces), face vers +z.
static func star(k: MeshKit, c: Vector3, r: float) -> void:
	var pts: PackedVector2Array = BuildingGlyphs._star_at(Vector2.ZERO, 1.0, 0.45)
	for i: int in pts.size():
		var a: Vector2 = pts[i] * r
		var b: Vector2 = pts[(i + 1) % pts.size()] * r
		k.tri(c, c + Vector3(a.x, a.y, 0.04), c + Vector3(b.x, b.y, 0.04), BuildingKit.GLASS, BuildingKit.KIND_BULB, Vector3.BACK)
		k.tri(c, c + Vector3(a.x, a.y, -0.04), c + Vector3(b.x, b.y, -0.04), BuildingKit.GLASS, BuildingKit.KIND_BULB, Vector3.FORWARD)


## Banc de bois (assise enneigée), dossier côté -z du repère tourné de `yaw`.
static func bench(k: MeshKit, at: Vector3, yaw: float) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	k.box(Vector3(0, 0.45, 0), Vector3(0.85, 0.05, 0.22), BuildingKit.WOOD)
	k.box(Vector3(0, 0.52, 0), Vector3(0.8, 0.03, 0.18), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	k.box(Vector3(0, 0.78, -0.2), Vector3(0.85, 0.2, 0.04), BuildingKit.WOOD)
	for sx: float in [-0.7, 0.7]:
		k.box(Vector3(sx, 0.22, 0), Vector3(0.05, 0.22, 0.18), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
	k.xform = saved


## Surface plane en « rectangle arrondi » (superellipse) centrée en c (fan de `segs` triangles).
static func blob(k: MeshKit, c: Vector3, rx: float, rz: float, col: Color, kind: float, segs: int = 24) -> PackedVector3Array:
	var ring: PackedVector3Array = superellipse(c, rx, rz, segs)
	for i: int in segs:
		k.tri(c, ring[i], ring[(i + 1) % segs], col, kind, Vector3.UP)
	return ring


static func superellipse(c: Vector3, rx: float, rz: float, segs: int, e: float = 0.45) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in segs:
		var a: float = TAU * i / segs
		var ca: float = cos(a)
		var sa: float = sin(a)
		out.append(c + Vector3(signf(ca) * pow(absf(ca), e) * rx, 0.0, signf(sa) * pow(absf(sa), e) * rz))
	return out


## Muret / bande autour d'un contour fermé (de y0 à y1), face extérieure, intérieure et dessus.
static func ring_wall(k: MeshKit, ring: PackedVector3Array, center: Vector3, y0: float, y1: float, thick: float,
		col: Color, top_col: Color, inner_col: Color = Color(0, 0, 0, 0)) -> void:
	var n: int = ring.size()
	var ic: Color = col * 0.9 if inner_col.a == 0.0 else inner_col
	for i: int in n:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % n]
		var da: Vector3 = (Vector3(a.x, 0, a.z) - Vector3(center.x, 0, center.z)).normalized() * thick
		var db: Vector3 = (Vector3(b.x, 0, b.z) - Vector3(center.x, 0, center.z)).normalized() * thick
		var out: Vector3 = ((a + b) * 0.5 - center) * Vector3(1, 0, 1)
		var ya: Vector3 = Vector3(0, y0 - a.y, 0)
		var yb: Vector3 = Vector3(0, y1 - a.y, 0)
		var yb2: Vector3 = Vector3(0, y1 - b.y, 0)
		var ya2: Vector3 = Vector3(0, y0 - b.y, 0)
		k.quad(a + da + ya, b + db + ya2, b + db + yb2, a + da + yb, col, MeshKit.KIND_PLAIN, out)
		k.quad(a + ya, b + ya2, b + yb2, a + yb, ic, MeshKit.KIND_PLAIN, -out)
		k.quad(a + yb, b + yb2, b + db + yb2, a + da + yb, top_col, MeshKit.KIND_PLAIN, Vector3.UP)


## Petit chalet du marché de Noël (comptoir éclairé, toit enneigé), façade vers +z du repère tourné.
static func stall(k: MeshKit, at: Vector3, yaw: float, wood: Color, seed_value: int) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	var w: float = 2.6
	var d: float = 2.0
	k.box(Vector3(0, 1.1, 0), Vector3(w * 0.5, 1.1, d * 0.5), wood, MeshKit.KIND_PLAIN, true, wood * 0.85)
	# Ouverture éclairée et comptoir.
	k.wall_rect(Vector3(-w * 0.5, 0, d * 0.5), Vector3.RIGHT, Vector3.BACK, 0.3, 1.0, w - 0.3, 2.0, 0.02, BuildingKit.GLASS, BuildingKit.KIND_BULB)
	k.box(Vector3(0, 0.95, d * 0.5 + 0.2), Vector3(w * 0.5 - 0.15, 0.06, 0.22), BuildingKit.WOOD_DARK)
	k.box(Vector3(-0.6, 1.08, d * 0.5 + 0.2), Vector3(0.14, 0.08, 0.14), BuildingKit.RED)
	k.box(Vector3(0.5, 1.08, d * 0.5 + 0.22), Vector3(0.18, 0.07, 0.12), Color(0.95, 0.76, 0.32))
	var rk: Transform3D = k.xform
	k.xform = rk * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, 0))
	BuildingKit.roof(k, d + 0.2, w + 0.2, 2.2, 0.3)
	k.xform = rk
	BuildingKit.string_lights(k, Vector3(-w * 0.5, 2.15, d * 0.5 + 0.45), Vector3(w * 0.5, 2.15, d * 0.5 + 0.45), 0.18, 5 + (seed_value % 2))
	k.xform = saved


## Bain nordique rond (bois, eau chaude) ; ajoute la vapeur.
static func hot_tub(k: MeshKit, at: Vector3, r: float, info: Dictionary) -> void:
	var ring: PackedVector3Array = superellipse(at + Vector3(0, 0.75, 0), r, r, 10, 1.0)
	ring_wall(k, ring, at + Vector3(0, 0.75, 0), 0.0, 0.85, 0.16, BuildingKit.WOOD, BuildingKit.WOOD_DARK)
	blob(k, at + Vector3(0, 0.7, 0), r, r, BuildingKit.WATER, BuildingKit.KIND_SIGN, 10)
	_fx(info, {"type": "steam", "at": at + Vector3(0, 0.9, 0), "extent": Vector3(r * 0.7, 0.1, r * 0.7), "amount": 10, "size": 2.6})


## Contour d'une boucle elliptique (chemin des patineurs).
static func loop_path(c: Vector3, rx: float, rz: float, segs: int) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in segs:
		var a: float = TAU * i / segs
		out.append(c + Vector3(cos(a) * rx, 0.0, sin(a) * rz))
	return out


# --- Hôtel de standing ----------------------------------------------------------------------------
## Grand volume : soubassement de pierre, rez-de-chaussée crépi, étages en madriers, 3 / 4 / 5 étages.
static func _hotel(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var w: float = 20.0 if lv < 3 else 21.0
	var d: float = 8.4
	var floors: int = lv + 2
	var base_h: float = 1.0 if lv < 3 else 1.3
	var shutter: Color = BuildingKit.RED if lv >= 2 else BuildingKit.WOOD_DARK * 1.15
	var cz: float = -0.9
	var b: Dictionary = BuildingModels.body(k, Vector3(0, 0, cz), w, d, base_h, floors, true, foundation, seed_value,
			{"shutter": shutter, "door": "none", "spacing": 3.4 if lv < 3 else 3.9, "stucco_floors": 1 if lv < 3 else 2,
			"french_from": 1 if lv < 3 else 2, "french_to": floors if lv < 3 else floors - 1})
	BuildingModels._add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var sf: Array = b["stone_front"]
	var length: float = front[3]
	var eave: float = b["eave"]
	# Entrée : double porte rouge au centre.
	BuildingKit.door(k, sf[0], sf[1], sf[2], length * 0.5 - 0.8, base_h - 0.05, true)
	BuildingKit.door(k, sf[0], sf[1], sf[2], length * 0.5 + 0.8, base_h - 0.05, true)
	# Balcons filants devant les portes-fenêtres des étages de bois (bois clair : se lit sur le bardage
	# sombre) ; au niveau 3 le dernier étage, sous les lucarnes, garde des fenêtres simples.
	var first_wood: int = 1 if lv < 3 else 2
	for f: int in range(first_wood, floors if lv < 3 else floors - 1):
		BuildingKit.balcony(k, front, 0.8, length - 0.8, base_h + f * BuildingKit.STOREY - 0.05, 1.25, BuildingKit.WOOD_NEW * 0.92)
	# Lucarnes du niveau 3 ; un hôtel agrandi (étage de chambres en plus) n'en a plus besoin.
	if lv >= 3 and int(BuildingModels.ctx.get("floors_left", 0)) == 0:
		var lw: float = b["lw"]
		var tp: float = tan(deg_to_rad(BuildingKit.PITCH_DEG))
		var x: float = -lw * 0.5 + 1.3
		var roof_y: float = eave + BuildingKit.rise_of(lw) - absf(x) * tp + 0.1
		var body_xf: Transform3D = k.xform
		for i: int in 3:
			var z: float = lerpf(-length * 0.32, length * 0.32, float(i) / 2.0)
			k.xform = body_xf * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(x, roof_y, z))
			BuildingKit.log_walls(k, 2.0, 2.6, -0.6, 1.4, BuildingKit.WOOD, seed_value + i, false)
			BuildingKit.gable_fill(k, 2.0, 2.6, 1.4, BuildingKit.rise_of(2.0), BuildingKit.WOOD, seed_value + i)
			BuildingKit.window(k, Vector3(-1.0, 0, 1.3), Vector3.RIGHT, Vector3.BACK, 1.0, 0.1, 0.9, 1.0, shutter)
			BuildingKit.roof(k, 2.0, 2.6, 1.4, 0.25)
		k.xform = body_xf
	k.xform = saved
	var front_z: float = cz + d * 0.5
	if lv == 2:
		# Marquise rouge au-dessus de l'entrée, sur deux poteaux.
		k.box(Vector3(0, base_h + 2.75, front_z + 1.3), Vector3(2.6, 0.12, 1.3), BuildingKit.RED)
		k.box(Vector3(0, base_h + 2.92, front_z + 1.3), Vector3(2.5, 0.06, 1.2), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		for sx: float in [-2.4, 2.4]:
			k.box(Vector3(sx, (base_h + 2.7) * 0.5, front_z + 2.4), Vector3(0.08, (base_h + 2.7) * 0.5, 0.08), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
	if lv >= 3:
		# Salon d'accueil (avant-corps crépi, grandes baies, toit-terrasse enneigé, bandeau rouge).
		var vz: float = front_z + 1.2
		var vw: float = 4.4
		var vh: float = base_h + 2.7
		var vws: Array[Array] = BuildingKit.walls(vw * 2.0, 2.4)
		for wi: int in [0, 1, 3]:
			var wl: Array = vws[wi]
			var o: Vector3 = (wl[0] as Vector3) + Vector3(0, 0, vz)
			k.wall_rect(o, wl[1], wl[2], 0.0, -0.3, wl[3], vh, 0.0, BuildingKit.STUCCO)
			if wi == 0:
				BuildingKit.bay(k, o, wl[1], wl[2], 0.7, vw - 1.0, base_h + 0.2, vh - 0.5)
				BuildingKit.bay(k, o, wl[1], wl[2], vw + 1.0, vw * 2.0 - 0.7, base_h + 0.2, vh - 0.5)
				BuildingKit.door(k, o, wl[1], wl[2], vw, 0.0, true)
			else:
				BuildingKit.bay(k, o, wl[1], wl[2], 0.4, 2.0, base_h + 0.2, vh - 0.5)
		k.box(Vector3(0, vh + 0.12, vz), Vector3(vw + 0.25, 0.14, 1.45), BuildingKit.WOOD_DARK)
		k.box(Vector3(0, vh + 0.34, vz), Vector3(vw + 0.15, 0.1, 1.35), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		k.box(Vector3(0, vh - 0.15, vz + 1.35), Vector3(vw + 0.25, 0.14, 0.08), BuildingKit.RED)
	var ridge_top: float = b["ridge_top"]
	info["pin"] = BuildingModels._roof_sign(k, Vector3(0.0, ridge_top - 0.3, cz), 1.6 + 0.25 * lv, col, glyph)
	if lv >= 2:
		BuildingKit.lamp(k, Vector3(-5.6, 0, 5.2))
		BuildingKit.lamp(k, Vector3(5.6, 0, 5.2))
	if lv >= 3:
		for sx: float in [-9.6, 9.6]:
			BuildingKit.flag(k, Vector3(sx, 0, 5.0), 9.5)


# --- Chalet de vacances ---------------------------------------------------------------------------
## Petit chalet à pignon sur rue (madriers, toit enneigé). Teinte du bois et côté des abords variés par
## la graine : posés en hameau, les chalets ne sont pas des copies.
static func _chalet(k: MeshKit, lv: int, foundation: float, seed_value: int, _col: Color, _glyph: String, info: Dictionary) -> void:
	var flip: float = 1.0 if (seed_value & 1) == 0 else -1.0
	var tones: Array[Color] = [BuildingKit.WOOD, Color(0.58, 0.37, 0.21), Color(0.72, 0.50, 0.29)]
	var wood: Color = tones[(seed_value >> 1) % tones.size()]
	var floors: int = 1 if lv < 3 else 2
	var base_h: float = 0.7
	var shutter: Color = BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0)
	var cz: float = -0.8
	var bw: float = 7.2
	var bd: float = 7.0
	var b: Dictionary = BuildingModels.body(k, Vector3(0, 0, cz), bw, bd, base_h, floors, false, foundation, seed_value,
			{"wood": wood, "shutter": shutter, "door": "front", "red_door": lv >= 2, "spacing": 3.6})
	BuildingModels._add_smoke(info, b)
	var eave: float = b["eave"]
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	if lv >= 2:
		BuildingKit.balcony(k, front, 0.5, bw - 0.5, eave - 0.15, 1.0, wood)
	if lv >= 3:
		BuildingKit.balcony(k, front, 0.5, bw - 0.5, base_h + BuildingKit.STOREY - 0.1, 1.0, wood)
	k.xform = saved
	var front_z: float = cz + bd * 0.5
	# Tas de bûches contre le pignon latéral.
	var wx: float = -flip * (bw * 0.5 + 0.55)
	for row: int in 3:
		k.box(Vector3(wx, 0.25 + row * 0.42, cz - 0.5), Vector3(0.4, 0.21, 2.0 - row * 0.35), Color(0.55, 0.36, 0.22) * (1.0 - row * 0.06), MeshKit.KIND_PLAIN, true, Color(0.80, 0.62, 0.42))
	k.box(Vector3(wx, 1.36, cz - 0.5), Vector3(0.45, 0.08, 1.4), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	# Chemin damé jusqu'à la porte.
	k.quad(Vector3(-0.8, 0.03, front_z), Vector3(0.8, 0.03, front_z), Vector3(0.9, 0.03, 5.6), Vector3(-0.9, 0.03, 5.6), BuildingKit.TRODDEN * 0.96, MeshKit.KIND_PLAIN, Vector3.UP)
	info["pin"] = BuildingKit.sign_post(k, Vector3(flip * 2.2, 0, 5.0), 1.7, 0.55, BuildingCatalog.color_of(BuildingCatalog.CHALET), "house")
	info["pin"] = Vector3(0, float(b["ridge_top"]) + 0.6, cz)
	if lv >= 2:
		BuildingKit.ski_rack(k, Vector3(-flip * 2.4, 0, front_z + 0.6), 1.4, seed_value)
		BuildingKit.lantern(k, Vector3(-flip * 1.3, 1.3, 5.0))
		k.box(Vector3(-flip * 1.3, 0.55, 5.0), Vector3(0.05, 0.55, 0.05), BuildingKit.METAL_DARK)
	if lv >= 3:
		hot_tub(k, Vector3(flip * 4.4, 0, 3.6), 1.0, info)
		k.box(Vector3(flip * 4.4, 0.06, 3.6), Vector3(1.4, 0.06, 1.4), BuildingKit.WOOD_NEW)
		var o: Vector3 = Vector3(-bw * 0.5 - 0.3, eave - 0.1, front_z + 0.2)
		BuildingKit.string_lights(k, o, o + Vector3(bw + 0.6, 0, 0), 0.25, 9)
		fir(k, Vector3(-flip * 4.6, 0, 4.4), 2.2, 2, seed_value + 11)


# --- Patinoire ------------------------------------------------------------------------------------
static func _skating(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var c: Vector3 = Vector3(0, 0, 1.2)
	var rx: float = 9.2
	var rz: float = 5.6
	var ring: PackedVector3Array = superellipse(c + Vector3(0, 0.14, 0), rx, rz, 28)
	for i: int in ring.size():
		k.tri(c + Vector3(0, 0.14, 0), ring[i], ring[(i + 1) % ring.size()], BuildingKit.ICE, BuildingKit.KIND_SIGN, Vector3.UP)
	# Bandes : crème, lisse rouge alpin.
	ring_wall(k, ring, c, 0.0, 0.95, 0.14, BuildingKit.CREAM, BuildingKit.RED, Color(0.86, 0.88, 0.9))
	# Cabane à patins au fond.
	var hut_w: float = 6.0 if lv < 2 else 8.4
	var b: Dictionary = BuildingModels.body(k, Vector3(-3.0, 0, -8.6), hut_w, 4.2, 0.5, 1, true, foundation, seed_value,
			{"shutter": BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0), "door": "front", "spacing": 3.2})
	BuildingModels._add_smoke(info, b)
	if lv >= 2:
		var saved: Transform3D = k.xform
		k.xform = b["xform"]
		BuildingKit.awning(k, b["front"], 0.4, 2.4, 2.9, 1.2, true)
		k.xform = saved
	info["pin"] = BuildingKit.sign_post(k, Vector3(6.4, 0, -8.6), 3.2, 1.2 + 0.15 * lv, col, glyph)
	bench(k, Vector3(-5.0, 0, 9.4), PI)
	bench(k, Vector3(5.0, 0, 9.4), PI)
	var skaters: int = [4, 7, 10][lv - 1]
	if lv >= 2:
		for p: Vector3 in [Vector3(-10.6, 0, -5.2), Vector3(10.6, 0, -5.2), Vector3(-10.6, 0, 7.6), Vector3(10.6, 0, 7.6)]:
			BuildingKit.lamp(k, p)
		bench(k, Vector3(0.0, 0, 9.4), PI)
	if lv >= 3:
		fir(k, c, 5.0, 3, seed_value + 7)
		BuildingKit.string_lights(k, Vector3(-10.6, 3.7, -5.2), Vector3(0, 5.2, c.z), 0.3, 8)
		BuildingKit.string_lights(k, Vector3(10.6, 3.7, -5.2), Vector3(0, 5.2, c.z), 0.3, 8)
		BuildingKit.string_lights(k, Vector3(-10.6, 3.7, 7.6), Vector3(0, 5.2, c.z), 0.3, 8)
		BuildingKit.string_lights(k, Vector3(10.6, 3.7, 7.6), Vector3(0, 5.2, c.z), 0.3, 8)
		BuildingKit.flag(k, Vector3(-11.0, 0, 10.2), 7.0)
		BuildingKit.flag(k, Vector3(11.0, 0, 10.2), 7.0)
	var inner: float = 0.62 if lv >= 3 else 0.5
	_fx(info, {"type": "skaters", "path": loop_path(c + Vector3(0, 0.15, 0), rx * 0.72, rz * 0.66, 32), "loop": true,
			"count": skaters, "speed": 2.6, "sway": 0.6})
	if lv >= 2:
		_fx(info, {"type": "skaters", "path": loop_path(c + Vector3(0, 0.15, 0), rx * inner, rz * inner * 0.85, 24), "loop": true,
				"count": 2 + lv, "speed": -1.9, "sway": 0.4})


# --- Spa et piscine chauffée ----------------------------------------------------------------------
static func _spa(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var floors: int = 1 if lv < 2 else 2
	var cx: float = -6.6
	var b: Dictionary = BuildingModels.body(k, Vector3(cx, 0, -0.9), 9.0, 8.2, 0.8, floors, true, foundation, seed_value,
			{"shutter": BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0), "front_windows": false, "door": "side", "spacing": 3.0})
	BuildingModels._add_smoke(info, b)
	var saved: Transform3D = k.xform
	k.xform = b["xform"]
	var front: Array = b["front"]
	var length: float = front[3]
	BuildingKit.bay(k, front[0], front[1], front[2], 0.6, length - 0.6, 1.2, 3.1)
	if floors >= 2:
		BuildingKit.bay(k, front[0], front[1], front[2], 1.0, length - 1.0, 4.3, 5.8 if lv >= 3 else 5.4)
		BuildingKit.balcony(k, front, 0.4, length - 0.4, 3.75, 1.1, BuildingKit.WOOD)
	k.xform = saved
	info["pin"] = BuildingModels._roof_sign(k, Vector3(cx, float(b["ridge_top"]) - 0.3, -0.9), 1.5 + 0.2 * lv, col, glyph)
	# Terrasse en bois et bassin chauffé (eau turquoise, margelle de pierre claire).
	var dx0: float = -1.6
	var dx1: float = 11.2
	var dz0: float = -4.6 if lv >= 2 else -3.2
	var dz1: float = 5.0
	var deck_y: float = 0.35
	k.box(Vector3((dx0 + dx1) * 0.5, deck_y * 0.5 - foundation * 0.5, (dz0 + dz1) * 0.5),
			Vector3((dx1 - dx0) * 0.5, (deck_y + foundation) * 0.5, (dz1 - dz0) * 0.5), BuildingKit.WOOD_NEW, MeshKit.KIND_PLAIN, true, BuildingKit.WOOD_DARK)
	var px0: float = -0.4
	var px1: float = 7.6 if lv >= 2 else 8.8
	var pz0: float = -1.8 if lv >= 2 else -1.6
	var pz1: float = 3.8
	if lv >= 2:
		pz0 = -2.2
	var pc: Vector3 = Vector3((px0 + px1) * 0.5, deck_y, (pz0 + pz1) * 0.5)
	var hx: float = (px1 - px0) * 0.5
	var hz: float = (pz1 - pz0) * 0.5
	var rim: Color = Color(0.84, 0.81, 0.77)
	for s: float in [-1.0, 1.0]:
		k.box(pc + Vector3(0, 0.08, s * (hz + 0.25)), Vector3(hx + 0.5, 0.08, 0.25), rim)
		k.box(pc + Vector3(s * (hx + 0.25), 0.08, 0), Vector3(0.25, 0.08, hz), rim)
	k.quad(pc + Vector3(-hx, 0.04, -hz), pc + Vector3(hx, 0.04, -hz), pc + Vector3(hx, 0.04, hz), pc + Vector3(-hx, 0.04, hz),
			BuildingKit.WATER * (1.12 if lv >= 3 else 1.0), BuildingKit.KIND_SIGN, Vector3.UP)
	# Ligne de nage plus claire (reflet).
	k.quad(pc + Vector3(-hx + 0.6, 0.05, -0.15), pc + Vector3(hx - 0.6, 0.05, -0.15), pc + Vector3(hx - 0.6, 0.05, 0.15), pc + Vector3(-hx + 0.6, 0.05, 0.15),
			Color(0.55, 0.88, 0.90), BuildingKit.KIND_SIGN, Vector3.UP)
	_fx(info, {"type": "steam", "at": pc + Vector3(0, 0.3, 0), "extent": Vector3(hx * 0.85, 0.1, hz * 0.85),
			"amount": [16, 22, 28][lv - 1], "size": 4.0})
	# Échelle chromée.
	k.box(pc + Vector3(hx - 0.8, 0.55, hz + 0.1), Vector3(0.05, 0.45, 0.05), BuildingKit.METAL, BuildingKit.KIND_METAL)
	k.box(pc + Vector3(hx - 0.3, 0.55, hz + 0.1), Vector3(0.05, 0.45, 0.05), BuildingKit.METAL, BuildingKit.KIND_METAL)
	if lv >= 2:
		hot_tub(k, Vector3(9.6, deck_y, -2.6), 1.05, info)
		for i: int in 3:
			_lounger(k, Vector3(0.6 + i * 2.4, deck_y, -3.7), 0.0)
	if lv >= 3:
		for p: Vector3 in [Vector3(-1.2, deck_y, 4.6), Vector3(10.8, deck_y, 4.6), Vector3(10.8, deck_y, -4.2)]:
			BuildingKit.lamp(k, p)
		BuildingKit.string_lights(k, Vector3(-1.2, deck_y + 3.6, 4.6), Vector3(10.8, deck_y + 3.6, 4.6), 0.5, 12)
		BuildingKit.string_lights(k, Vector3(10.8, deck_y + 3.6, 4.6), Vector3(10.8, deck_y + 3.6, -4.2), 0.4, 8)
		BuildingKit.flag(k, Vector3(-11.2, 0, 4.8), 7.5)
		for i: int in 2:
			_lounger(k, Vector3(9.4, deck_y, 1.2 + i * 1.6), -PI * 0.5)


## Transat (bois, coussin crème).
static func _lounger(k: MeshKit, at: Vector3, yaw: float) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	k.box(Vector3(0, 0.3, 0.2), Vector3(0.35, 0.05, 0.75), BuildingKit.WOOD_DARK)
	k.box(Vector3(0, 0.38, 0.25), Vector3(0.3, 0.04, 0.65), BuildingKit.CREAM)
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.9), at + Basis(Vector3.UP, yaw) * Vector3(0, 0.55, -0.6))
	k.box(Vector3.ZERO, Vector3(0.32, 0.04, 0.4), BuildingKit.CREAM, MeshKit.KIND_PLAIN, false, BuildingKit.WOOD_DARK)
	k.xform = saved


# --- Boutiques : rue commerçante ------------------------------------------------------------------
static func _shops(k: MeshKit, lv: int, foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var xs: Array[float] = [-7.6, 0.0, 7.6]
	var floors_by_lv: Array[Array] = [[1, 1, 1], [1, 2, 1], [2, 2, 1]]
	var signs: Array[String] = ["bag", "food", "skis"]
	var sign_cols: Array[Color] = [col, BuildingCatalog.color_of(BuildingCatalog.RESTAURANT), BuildingCatalog.color_of(BuildingCatalog.RENTAL)]
	var tones: Array[Color] = [BuildingKit.WOOD, Color(0.60, 0.39, 0.22), Color(0.70, 0.48, 0.28)]
	var shutter: Color = BuildingKit.RED if lv >= 2 else Color(0, 0, 0, 0)
	var cz: float = -1.4
	var bd: float = 7.0
	var front_z: float = cz + bd * 0.5
	var mid_ridge: float = 0.0
	for i: int in 3:
		var floors: int = floors_by_lv[lv - 1][i]
		var opts: Dictionary = {"wood": tones[i], "shutter": shutter, "front_windows": false, "door": "none", "chimney": i == 1}
		if i == 1:
			opts["stucco_floors"] = 1
		var b: Dictionary = BuildingModels.body(k, Vector3(xs[i], 0, cz), 7.2, bd, 0.6 + 0.15 * i, floors, false, foundation, seed_value + i * 7, opts)
		BuildingModels._add_smoke(info, b)
		if i == 1:
			mid_ridge = b["ridge_top"]
		var saved: Transform3D = k.xform
		k.xform = b["xform"]
		var front: Array = b["front"]
		var sf: Array = b["stone_front"]
		var base_h: float = 0.6 + 0.15 * i
		var shop_bay_l: bool = i != 2
		var bu0: float = 0.5 if shop_bay_l else 3.2
		var bu1: float = 4.0 if shop_bay_l else 6.7
		BuildingKit.bay(k, front[0], front[1], front[2], bu0, bu1, base_h + 0.4, base_h + 2.2)
		BuildingKit.door(k, sf[0], sf[1], sf[2], 5.5 if shop_bay_l else 1.7, 0.0, i == 1)
		BuildingKit.awning(k, front, bu0 - 0.2, bu1 + 0.2, base_h + 2.75, 1.3, i != 1)
		if floors >= 2:
			for u: float in [1.8, 5.4]:
				BuildingKit.window(k, front[0], front[1], front[2], u, base_h + BuildingKit.STOREY + 0.85, 1.1, 1.35, shutter)
			if lv >= 3 and i == 0:
				BuildingKit.balcony(k, front, 0.5, 6.7, base_h + BuildingKit.STOREY - 0.05, 0.9, tones[i])
		k.xform = saved
		# Enseigne suspendue (potence) au coin de la vitrine.
		var sx: float = xs[i] + (3.1 if shop_bay_l else -3.1)
		k.box(Vector3(sx, 3.35, front_z + 0.55), Vector3(0.04, 0.04, 0.55), BuildingKit.METAL_DARK, BuildingKit.KIND_METAL)
		BuildingKit.sign_plate(k, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(sx, 2.75, front_z + 0.9)), 0.5, sign_cols[i], signs[i])
	info["pin"] = BuildingModels._roof_sign(k, Vector3(0.0, mid_ridge - 0.3, cz), 1.4 + 0.2 * lv, col, glyph)
	# Trottoir damé devant les vitrines.
	k.quad(Vector3(-11.4, 0.03, front_z + 0.3), Vector3(11.4, 0.03, front_z + 0.3), Vector3(11.4, 0.03, 5.4), Vector3(-11.4, 0.03, 5.4), BuildingKit.TRODDEN * 0.95, MeshKit.KIND_PLAIN, Vector3.UP)
	if lv >= 2:
		BuildingKit.lamp(k, Vector3(-3.8, 0, 5.0))
		BuildingKit.lamp(k, Vector3(3.8, 0, 5.0))
	if lv >= 3:
		for j: int in 2:
			var x0: float = lerpf(-11.0, 11.0, float(j) / 2.0)
			var x1: float = lerpf(-11.0, 11.0, float(j + 1) / 2.0)
			BuildingKit.string_lights(k, Vector3(x0, 4.2, front_z + 0.4), Vector3(x1, 4.2, front_z + 0.4), 0.6, 9)
		fir(k, Vector3(-10.8, 0, 4.4), 2.4, 1, seed_value + 1)
		bench(k, Vector3(0.0, 0, 5.0), PI)


# --- Piste de luge --------------------------------------------------------------------------------
## Butte de neige (haut à l'arrière, -z) et couloirs de luge balisés ; tour de départ.
static func _sledge(k: MeshKit, lv: int, _foundation: float, _seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	var top_h: float = [4.5, 5.5, 6.5][lv - 1]
	var z_top0: float = -11.4
	var z_top1: float = -8.0
	var z_foot: float = 6.5
	var hw_top: float = 4.6
	var hw_foot: float = 5.4
	var prof: Callable = func(z: float) -> float:
		if z <= z_top1:
			return top_h
		var t: float = clampf((z - z_top1) / (z_foot - z_top1), 0.0, 1.0)
		return top_h * pow(1.0 - t, 1.35)
	var zs: Array[float] = [z_top0, z_top1, -4.5, -1.0, 2.5, z_foot]
	var snow: Color = BuildingKit.SNOW
	for i: int in zs.size() - 1:
		var za: float = zs[i]
		var zb: float = zs[i + 1]
		var ya: float = prof.call(za)
		var yb: float = prof.call(zb)
		var wa: float = lerpf(hw_top, hw_foot, clampf((za - z_top1) / (z_foot - z_top1), 0.0, 1.0))
		var wb: float = lerpf(hw_top, hw_foot, clampf((zb - z_top1) / (z_foot - z_top1), 0.0, 1.0))
		k.quad(Vector3(-wa, ya, za), Vector3(wa, ya, za), Vector3(wb, yb, zb), Vector3(-wb, yb, zb), MeshKit.jitter(snow, i, 0.015), MeshKit.KIND_SNOW, Vector3.UP)
		for s: float in [-1.0, 1.0]:
			k.quad(Vector3(s * wa, ya, za), Vector3(s * wb, yb, zb), Vector3(s * (wb + 1.0), 0.0, zb), Vector3(s * (wa + 1.0), 0.0, za), snow * 0.94, MeshKit.KIND_SNOW, Vector3(s, 0.5, 0))
	# Dos de la butte.
	k.quad(Vector3(-hw_top, top_h, z_top0), Vector3(hw_top, top_h, z_top0), Vector3(hw_top + 1.0, 0.0, z_top0 + 0.3), Vector3(-hw_top - 1.0, 0.0, z_top0 + 0.3), snow * 0.9, MeshKit.KIND_SNOW, Vector3(0, 0.4, -1))
	# Couloirs de luge : neige damée et bordures rouges.
	var lanes: Array[float] = [-1.9]
	if lv >= 2:
		lanes = [-2.1, 1.3]
	for lx: float in lanes:
		var path: PackedVector3Array = PackedVector3Array()
		for i: int in range(1, zs.size()):
			var z0: float = zs[i - 1]
			var z1: float = zs[i]
			var y0: float = prof.call(z0) + 0.04
			var y1: float = prof.call(z1) + 0.04
			k.quad(Vector3(lx - 0.8, y0, z0), Vector3(lx + 0.8, y0, z0), Vector3(lx + 0.8, y1, z1), Vector3(lx - 0.8, y1, z1), BuildingKit.TRODDEN, MeshKit.KIND_PLAIN, Vector3.UP)
			if i >= 2:
				for s: float in [-1.0, 1.0]:
					var e: float = lx + s * 0.95
					k.quad(Vector3(e, y0, z0), Vector3(e, y1, z1), Vector3(e, y1 + 0.35, z1), Vector3(e, y0 + 0.35, z0), BuildingKit.RED if i % 2 == 0 else BuildingKit.CREAM, MeshKit.KIND_PLAIN, Vector3(s, 0, 0))
					k.quad(Vector3(e, y0, z0), Vector3(e, y1, z1), Vector3(e, y1 + 0.35, z1), Vector3(e, y0 + 0.35, z0), BuildingKit.CREAM * 0.85, MeshKit.KIND_PLAIN, Vector3(-s, 0, 0))
		for z: float in [-9.5, z_top1, -4.5, -1.0, 2.5, z_foot, 10.5]:
			path.append(Vector3(lx, prof.call(z) + 0.1, z))
		_fx(info, {"type": "sledgers", "path": path, "loop": false, "count": 2 if lv < 3 else 3, "speed": 5.5, "sway": 0.0})
	# Plateforme de départ : garde-corps et portique.
	for sx: float in [-hw_top + 0.2, hw_top - 0.2]:
		k.box(Vector3(sx, top_h + 0.5, z_top0 + 1.6), Vector3(0.06, 0.5, 1.6), BuildingKit.WOOD)
	for sx: float in [-3.4, 2.6]:
		k.box(Vector3(sx, top_h + 1.4, -8.6), Vector3(0.12, 1.4, 0.12), BuildingKit.WOOD_DARK)
	k.box(Vector3(-0.4, top_h + 2.75, -8.6), Vector3(3.2, 0.18, 0.15), BuildingKit.RED)
	k.box(Vector3(-0.4, top_h + 2.98, -8.6), Vector3(3.1, 0.06, 0.18), BuildingKit.SNOW, MeshKit.KIND_SNOW)
	# Accès : escalier de bois (niv 1-2) ou tapis de remontée (niv 3) sur le flanc droit.
	var ax: float = 4.4
	if lv < 3:
		for i: int in 9:
			var z: float = lerpf(5.5, -7.8, float(i) / 8.0)
			k.box(Vector3(ax, prof.call(z) + 0.12, z), Vector3(0.55, 0.12, 0.4), BuildingKit.WOOD)
	else:
		var a: Vector3 = Vector3(ax, 0.1, 6.0)
		var bt: Vector3 = Vector3(ax, top_h + 0.1, -8.0)
		k.quad(a + Vector3(-0.55, 0.08, 0), a + Vector3(0.55, 0.08, 0), bt + Vector3(0.55, 0.08, 0), bt + Vector3(-0.55, 0.08, 0), Color(0.2, 0.22, 0.26), MeshKit.KIND_PLAIN, Vector3.UP)
		for i: int in 5:
			var p: Vector3 = a.lerp(bt, (i + 0.5) / 5.0)
			for sx: float in [-0.65, 0.65]:
				k.box(p + Vector3(sx, 0.85, 0), Vector3(0.05, 0.8, 0.05), BuildingKit.METAL, BuildingKit.KIND_METAL)
			k.box(p + Vector3(0, 1.67, 0), Vector3(0.72, 0.05, 0.05), BuildingKit.CREAM)
	info["pin"] = BuildingKit.sign_post(k, Vector3(-5.2, 0, 10.2), 2.8, 1.1 + 0.15 * lv, col, glyph)
	if lv >= 2:
		BuildingKit.lamp(k, Vector3(5.4, 0, 9.0))
		BuildingKit.lamp(k, Vector3(-5.4, top_h, -10.2))
	if lv >= 3:
		# Arche d'arrivée et drapeaux.
		for sx: float in [-3.6, 2.8]:
			k.box(Vector3(sx, 1.6, 9.0), Vector3(0.14, 1.6, 0.14), BuildingKit.CREAM)
		k.box(Vector3(-0.4, 3.3, 9.0), Vector3(3.4, 0.32, 0.1), BuildingKit.RED)
		BuildingKit.string_lights(k, Vector3(-3.6, 3.0, 9.1), Vector3(2.8, 3.0, 9.1), 0.0, 8)
		BuildingKit.flag(k, Vector3(-4.4, top_h, -11.0), 4.5)
		BuildingKit.flag(k, Vector3(3.6, top_h, -11.0), 4.5)


# --- Place du village -----------------------------------------------------------------------------
static func _plaza(k: MeshKit, lv: int, _foundation: float, seed_value: int, col: Color, glyph: String, info: Dictionary) -> void:
	# Pavés : carreaux de pierre claire, teintes légèrement variées.
	var n: int = 4
	var half: float = 5.4
	for iz: int in n:
		for ix: int in n:
			var x0: float = -half + 2.0 * half * ix / n
			var x1: float = -half + 2.0 * half * (ix + 1) / n
			var z0: float = -half + 2.0 * half * iz / n
			var z1: float = -half + 2.0 * half * (iz + 1) / n
			var pc: Color = MeshKit.jitter(Color(0.72, 0.68, 0.64), ix * 7 + iz * 13 + seed_value, 0.05)
			k.quad(Vector3(x0 + 0.06, 0.03, z0 + 0.06), Vector3(x1 - 0.06, 0.03, z0 + 0.06), Vector3(x1 - 0.06, 0.03, z1 - 0.06), Vector3(x0 + 0.06, 0.03, z1 - 0.06), pc, MeshKit.KIND_PLAIN, Vector3.UP)
	# Fontaine gelée : bassin octogonal, glace, colonne et coupe avec stalactites.
	var fc: Vector3 = Vector3(0, 0, 0.4)
	var basin: PackedVector3Array = superellipse(fc + Vector3(0, 0.7, 0), 2.1, 2.1, 8, 1.0)
	ring_wall(k, basin, fc + Vector3(0, 0.7, 0), 0.0, 0.7, 0.3, BuildingKit.STONE, BuildingKit.SNOW)
	blob(k, fc + Vector3(0, 0.55, 0), 2.1, 2.1, BuildingKit.ICE, BuildingKit.KIND_SIGN, 8)
	k.box(fc + Vector3(0, 1.3, 0), Vector3(0.25, 0.75, 0.25), BuildingKit.STONE, MeshKit.KIND_PLAIN, true, BuildingKit.STONE * 0.9)
	var cup: PackedVector3Array = superellipse(fc + Vector3(0, 2.15, 0), 0.9, 0.9, 8, 1.0)
	ring_wall(k, cup, fc + Vector3(0, 2.15, 0), 2.0, 2.3, 0.12, BuildingKit.STONE_DARK, BuildingKit.SNOW)
	blob(k, fc + Vector3(0, 2.22, 0), 0.9, 0.9, BuildingKit.ICE, BuildingKit.KIND_SIGN, 8)
	for i: int in 8:
		var a: float = TAU * i / 8.0
		var ih: float = 0.25 + 0.2 * float(i % 3)
		k.box(fc + Vector3(cos(a) * 0.95, 2.0 - ih, sin(a) * 0.95), Vector3(0.05, ih, 0.05), BuildingKit.ICE)
	k.box(fc + Vector3(0, 2.75, 0), Vector3(0.12, 0.5, 0.12), BuildingKit.ICE, BuildingKit.KIND_SIGN)
	info["pin"] = BuildingKit.sign_post(k, Vector3(5.0, 0, 5.0), 2.4, 0.75 + 0.1 * lv, col, glyph)
	BuildingKit.lamp(k, Vector3(-5.0, 0, 0.4))
	BuildingKit.lamp(k, Vector3(5.0, 0, 0.4))
	bench(k, Vector3(0.0, 0, 4.4), PI)
	bench(k, Vector3(-3.0, 0, 3.6), PI * 0.8)
	if lv == 1:
		fir(k, Vector3(-4.3, 0, -4.3), 2.6, 0, seed_value + 1)
		fir(k, Vector3(4.3, 0, -4.3), 2.4, 0, seed_value + 2)
	if lv >= 2:
		var top: Vector3 = fir(k, Vector3(-3.6, 0, -3.4), 8.5, 3, seed_value + 3)
		stall(k, Vector3(3.6, 0, -3.8), 0.0, BuildingKit.WOOD, seed_value)
		info["pin"] = top + Vector3(0, 1.4, 0)
	if lv >= 3:
		stall(k, Vector3(-4.0, 0, 2.6), PI * 0.5, Color(0.60, 0.39, 0.22), seed_value + 1)
		stall(k, Vector3(4.0, 0, 2.2), -PI * 0.5, BuildingKit.WOOD, seed_value + 2)
		BuildingKit.string_lights(k, Vector3(-3.6, 6.2, -3.4), Vector3(5.0, 3.8, 0.4), 0.4, 9)
		BuildingKit.string_lights(k, Vector3(-3.6, 6.2, -3.4), Vector3(-5.0, 3.8, 0.4), 0.3, 6)
		BuildingKit.string_lights(k, Vector3(-5.0, 3.8, 0.4), Vector3(5.0, 3.8, 0.4), 0.6, 10)


# --- Petit décor ----------------------------------------------------------------------------------
static func _decor_trees(k: MeshKit, lv: int, seed_value: int, info: Dictionary) -> void:
	var main_at: Vector3 = Vector3.ZERO if lv == 1 else Vector3(-0.7, 0, -0.6)
	var top: Vector3 = fir(k, main_at, 4.6 + 0.4 * lv, 3 if lv >= 3 else lv, seed_value)
	if lv >= 2:
		fir(k, Vector3(1.6, 0, 1.3), 3.0, 2, seed_value + 1)
	if lv >= 3:
		fir(k, Vector3(-1.6, 0, 1.7), 2.4, 2, seed_value + 2)
		# Paquets cadeaux au pied.
		k.box(Vector3(0.4, 0.22, 0.6), Vector3(0.25, 0.22, 0.25), BuildingKit.RED)
		k.box(Vector3(0.4, 0.46, 0.6), Vector3(0.27, 0.03, 0.06), Color(0.95, 0.76, 0.32))
		k.box(Vector3(-0.1, 0.16, 1.0), Vector3(0.2, 0.16, 0.2), BuildingKit.CREAM)
	info["pin"] = top + Vector3(0, 1.0, 0)


static func _decor_lamps(k: MeshKit, lv: int, seed_value: int, info: Dictionary) -> void:
	BuildingKit.lamp(k, Vector3(-1.7, 0, -1.2))
	bench(k, Vector3(0.5, 0, -0.6), 0.0)
	if lv >= 2:
		BuildingKit.lamp(k, Vector3(2.0, 0, -1.2))
		k.box(Vector3(-1.7, 0.35, 1.6), Vector3(0.55, 0.35, 0.55), BuildingKit.WOOD, MeshKit.KIND_PLAIN, true, BuildingKit.WOOD_DARK)
		fir(k, Vector3(-1.7, 0.7, 1.6), 1.5, 1, seed_value)
	if lv >= 3:
		var sm: Vector3 = Vector3(1.7, 0, 1.5)
		k.box(sm + Vector3(0, 0.45, 0), Vector3(0.5, 0.45, 0.5), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		k.box(sm + Vector3(0, 1.15, 0), Vector3(0.36, 0.3, 0.36), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		k.box(sm + Vector3(0, 1.58, 0), Vector3(0.25, 0.18, 0.25), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		k.box(sm + Vector3(0, 1.62, 0.3), Vector3(0.05, 0.05, 0.12), Color(0.9, 0.5, 0.2))
		k.box(sm + Vector3(0, 1.3, 0), Vector3(0.4, 0.07, 0.4), BuildingKit.RED)
		k.box(sm + Vector3(0, 1.86, 0), Vector3(0.2, 0.1, 0.2), BuildingKit.METAL_DARK)
		BuildingKit.string_lights(k, Vector3(-1.7, 3.5, -1.2), Vector3(2.0, 3.5, -1.2), 0.5, 7)
	info["pin"] = Vector3(0, 5.0, 0)


static func _decor_arch(k: MeshKit, lv: int, seed_value: int, info: Dictionary) -> void:
	var hw: float = 2.2
	var post_h: float = 2.6
	var r: float = hw
	for sx: float in [-hw, hw]:
		k.box(Vector3(sx, post_h * 0.5, 0), Vector3(0.16, post_h * 0.5, 0.16), BuildingKit.WOOD_DARK)
		k.box(Vector3(sx, 0.2, 0), Vector3(0.26, 0.2, 0.26), BuildingKit.STONE_DARK)
	var segs: int = 8
	var prev: Vector3 = Vector3(-hw, post_h, 0)
	for i: int in range(1, segs + 1):
		var a: float = PI - PI * float(i) / segs
		var p: Vector3 = Vector3(cos(a) * r, post_h + sin(a) * r * 0.55, 0)
		var mid: Vector3 = (prev + p) * 0.5
		var dir: Vector3 = (p - prev)
		var saved: Transform3D = k.xform
		k.xform = saved * Transform3D(Basis(Vector3.BACK, atan2(dir.y, dir.x)), mid)
		k.box(Vector3.ZERO, Vector3(dir.length() * 0.5 + 0.06, 0.13, 0.14), BuildingKit.WOOD_DARK)
		k.box(Vector3(0, 0.15, 0), Vector3(dir.length() * 0.5 + 0.02, 0.04, 0.12), BuildingKit.SNOW, MeshKit.KIND_SNOW)
		k.xform = saved
		BuildingKit.bulb(k, p + Vector3(0, -0.2, 0.17), 0.1, BuildingKit.GLASS, BuildingKit.KIND_BULB)
		prev = p
	for i: int in 5:
		var y: float = 0.5 + i * 0.45
		for sx: float in [-hw, hw]:
			BuildingKit.bulb(k, Vector3(sx, y, 0.18), 0.09, BuildingKit.GLASS, BuildingKit.KIND_BULB)
	var apex: Vector3 = Vector3(0, post_h + r * 0.55, 0)
	if lv >= 2:
		for sx: float in [-hw, hw]:
			BuildingKit.lantern(k, Vector3(sx, post_h + 0.3, 0.32))
			fir(k, Vector3(sx * 1.25, 0, 1.6), 1.8, 1, seed_value + int(sx))
	if lv >= 3:
		# Couronne de sapin et nœud rouge au sommet.
		var wc: Vector3 = apex + Vector3(0, 0.1, 0.22)
		for i: int in 10:
			var a2: float = TAU * i / 10.0
			k.box(wc + Vector3(cos(a2) * 0.55, sin(a2) * 0.55, 0), Vector3(0.16, 0.16, 0.08), BuildingKit.FIR * (1.0 if i % 2 == 0 else 1.2))
		k.box(wc + Vector3(0, -0.55, 0.06), Vector3(0.22, 0.12, 0.05), BuildingKit.RED)
		for sx: float in [-hw, hw]:
			BuildingKit.bulb(k, Vector3(sx, post_h + 0.45, 0), 0.22, Color(0.95, 0.76, 0.32))
	info["pin"] = apex + Vector3(0, 1.0, 0)
