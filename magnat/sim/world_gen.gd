class_name WorldGen
extends RefCounted
## Station de départ « Val Sorbier 1850 » : bâtiments, terrains et lots, posés à la main par quartier
## (positions en mètres, village centré sur l'origine, montagne vers -Z). Détails tirés au sort (SimRng).

const STATION_NAME: String = "Val Sorbier 1850"
## Mode « Hameau » : nom du lieu et trésorerie de départ.
const HAMEAU_NAME: String = "Arcelles"
const HAMEAU_CASH: int = 1000000

## [nom, quartier, type, x, z, rot (°), largeur, profondeur, étages]
const LAYOUT: Array[Array] = [
	["Les Gentianes", "front", "residence", -118.0, -158.0, 0.0, 34.0, 15.0, 5],
	["Le Grand Tétras", "front", "residence", -44.0, -172.0, 0.0, 30.0, 15.0, 5],
	["Hôtel du Sorbier", "front", "hotel", 38.0, -170.0, 0.0, 40.0, 17.0, 5],
	["Le Belvédère", "front", "residence", 112.0, -156.0, -8.0, 30.0, 14.0, 4],
	["Les Lupins", "centre", "immeuble", -98.0, -84.0, 0.0, 22.0, 13.0, 3],
	["Le Vieux Four", "centre", "immeuble", -34.0, -88.0, 0.0, 19.0, 12.0, 3],
	["Les Sorbiers", "centre", "immeuble", 36.0, -86.0, 0.0, 23.0, 13.0, 4],
	["Les Myrtilles", "centre", "immeuble", -92.0, -12.0, 90.0, 20.0, 12.0, 3],
	["Le Torrent", "centre", "immeuble", 82.0, -18.0, -90.0, 22.0, 12.0, 3],
	["Chalet le Chamois", "centre", "chalet", -30.0, 52.0, 180.0, 0.0, 0.0, 1],
	["L'Arolle", "centre", "immeuble", 42.0, 58.0, 180.0, 19.0, 12.0, 3],
	["Chalet les Clarines", "adret", "chalet", 178.0, -112.0, -70.0, 0.0, 0.0, 1],
	["Chalet Beausoleil", "adret", "chalet", 214.0, -48.0, -90.0, 0.0, 0.0, 2],
	["Chalet la Marmotte", "adret", "chalet", 190.0, 22.0, -100.0, 0.0, 0.0, 1],
	["Chalet le Grand Pré", "adret", "chalet", 250.0, -128.0, -80.0, 0.0, 0.0, 2],
	["Chalet l'Edelweiss", "adret", "chalet", 246.0, 62.0, -110.0, 0.0, 0.0, 1],
	["Villa Sorbière", "adret", "chalet_luxe", 296.0, -62.0, -90.0, 0.0, 0.0, 3],
	["Chalet Altaïr", "adret", "chalet_luxe", 306.0, 34.0, -100.0, 0.0, 0.0, 3],
	["Ferme du Pré Long", "granges", "ferme", -232.0, 58.0, 20.0, 0.0, 0.0, 1],
	["Ferme des Ruches", "granges", "ferme", -286.0, 122.0, 40.0, 0.0, 0.0, 1],
	["Ferme Bellegarde", "granges", "ferme", -204.0, 156.0, 10.0, 0.0, 0.0, 1],
	["Ferme du Four à Pain", "granges", "ferme", -262.0, 206.0, 30.0, 0.0, 0.0, 1],
	["Chalet la Bergerie", "granges", "chalet", -168.0, 98.0, 60.0, 0.0, 0.0, 1],
	["Chalet le Fenil", "granges", "chalet", -322.0, 46.0, 30.0, 0.0, 0.0, 1],
	["Chalet la Clairière", "bois", "chalet", 142.0, 118.0, -150.0, 0.0, 0.0, 1],
]

## Terrains : [nom, quartier, x, z, surface du terrain, SDP max]
const PLOTS: Array[Array] = [
	["Terrain des Mélèzes", "bois", 152.0, 196.0, 1400, 560],
	["Terrain de la Combe", "bois", 222.0, 236.0, 2600, 1150],
	["Terrain du Torrent", "bois", 278.0, 168.0, 900, 360],
	["Terrain du Vieux Moulin", "granges", -196.0, 246.0, 1100, 420],
	["Terrain de la Chapelle", "centre", -96.0, 56.0, 700, 380],
]


static func populate(g: Game) -> void:
	var rng: SimRng = g.rng
	g.buildings.clear()
	g.lots.clear()
	for row: Array in LAYOUT:
		var b: Building = Building.new()
		b.id = g.buildings.size()
		b.name = String(row[0])
		b.district = String(row[1])
		b.kind = String(row[2])
		b.x = float(row[3])
		b.z = float(row[4])
		b.rot = float(row[5])
		b.w = float(row[6])
		b.d = float(row[7])
		b.floors = int(row[8])
		b.style_seed = int(rng.next_u32() & 0xFFFF)
		b.facade = rng.range_int(0, 3)
		g.buildings.append(b)
		_make_lots(g, b, rng)
	for row2: Array in PLOTS:
		var p: Building = Building.new()
		p.id = g.buildings.size()
		p.name = String(row2[0])
		p.district = String(row2[1])
		p.kind = "plot"
		p.x = float(row2[2])
		p.z = float(row2[3])
		p.plot_area = int(row2[4])
		p.sdp_max = int(row2[5])
		p.w = sqrt(float(p.plot_area)) * 0.9
		p.d = p.w
		p.style_seed = int(rng.next_u32() & 0xFFFF)
		p.plot_price = g.plot_value(p)
		g.buildings.append(p)
	_initial_owners(g, rng)


static func _add_lot(g: Game, b: Building, kind: String, label: String, rng: SimRng, standing: int, cond_lo: float, cond_hi: float, dpe_lo: int, dpe_hi: int, quality: float) -> Lot:
	var l: Lot = Lot.new()
	l.id = g.lots.size()
	l.building = b.id
	l.kind = kind
	l.label = label
	var k: Dictionary = Catalog.LOT_KINDS[kind]
	l.surface = rng.range_int(int(k["s_min"]), int(k["s_max"]))
	l.standing = clampi(standing, 1, 5)
	l.condition = rng.range_float(cond_lo, cond_hi)
	l.dpe = rng.range_int(dpe_lo, dpe_hi)
	l.quality = quality * rng.range_float(0.95, 1.05)
	g.lots.append(l)
	b.lots.append(l.id)
	return l


static func _make_lots(g: Game, b: Building, rng: SimRng) -> void:
	var base_std: int = 3
	var cond: Vector2 = Vector2(55, 90)
	var dpe: Vector2i = Vector2i(2, 4)
	match b.district:
		"front":
			base_std = 3 + (1 if rng.next_float() < 0.4 else 0)
			cond = Vector2(60, 95)
			dpe = Vector2i(1, 4)
		"centre":
			base_std = 2 + (1 if rng.next_float() < 0.5 else 0)
			cond = Vector2(40, 85)
			dpe = Vector2i(3, 5)
		"adret":
			base_std = 3
		"granges":
			base_std = 2
			cond = Vector2(45, 80)
			dpe = Vector2i(3, 5)
	match b.kind:
		"chalet":
			_add_lot(g, b, "chalet", "Chalet entier", rng, base_std + (1 if b.floors >= 2 else 0), cond.x, cond.y, dpe.x, dpe.y, 1.0)
		"chalet_luxe":
			_add_lot(g, b, "chalet_luxe", "Chalet entier", rng, 5, 80.0, 100.0, 0, 2, 1.05)
		"ferme":
			_add_lot(g, b, "ferme", "Ferme entière", rng, 1, 18.0, 45.0, 5, 6, 1.0)
		"hotel":
			_add_lot(g, b, "hotel", "Hôtel entier (42 chambres)", rng, 4, 70.0, 90.0, 2, 3, 1.0)
		_:
			# Immeuble ou résidence : commerces au rez-de-chaussée, appartements aux étages, le haut en penthouse.
			var shops: int = 1 if b.kind == "immeuble" else (2 if b.w > 32.0 else 1)
			for i: int in shops:
				_add_lot(g, b, "commerce", "Rez-de-chaussée · local " + str(i + 1), rng, base_std, cond.x, cond.y, dpe.x, dpe.y, 1.0)
			for f: int in range(1, b.floors):
				var top: bool = f == b.floors - 1
				var per: int = 2 if b.w < 26.0 else 3
				if top and b.floors >= 4:
					_add_lot(g, b, "penthouse" if b.kind == "residence" else "duplex", _floor_name(f) + " · sous les toits", rng,
						base_std + 1, cond.x, cond.y, dpe.x, dpe.y, 1.12)
					continue
				for j: int in per:
					var r: float = rng.next_float()
					var kind: String = "studio" if r < 0.38 else ("t2" if r < 0.72 else "t3")
					_add_lot(g, b, kind, _floor_name(f) + " · porte " + str(j + 1), rng, base_std, cond.x, cond.y, dpe.x, dpe.y,
						0.94 + 0.04 * float(f))


static func _floor_name(f: int) -> String:
	return "1er étage" if f == 1 else str(f) + "e étage"


static func _initial_owners(g: Game, rng: SimRng) -> void:
	# Le Groupe Valbrune possède l'hôtel ; quelques lots appartiennent aux rivaux.
	for l: Lot in g.lots:
		if l.kind == "hotel":
			l.owner = 1
		elif rng.next_float() < 0.16:
			l.owner = rng.range_int(1, 3)
	# Biens à vendre au départ : un studio abordable au centre, un deux-pièces, une ferme, un chalet,
	# un penthouse pour faire rêver, puis quelques tirages.
	var wanted: Array[Array] = [["studio", "centre"], ["t2", "centre"], ["studio", "front"], ["ferme", "granges"],
		["chalet", "adret"], ["penthouse", "front"], ["t3", "front"], ["commerce", "centre"]]
	for w: Array in wanted:
		for l2: Lot in g.lots:
			if l2.owner == -1 and not l2.listed and l2.kind == String(w[0]) and g.building_of(l2).district == String(w[1]):
				g.list_private(l2, "pressé" if String(w[0]) == "studio" and String(w[1]) == "centre" else "")
				break
	# Le studio d'entrée : en bon état pour une première location sans souci.
	for l3: Lot in g.lots:
		if l3.listed and l3.kind == "studio" and g.building_of(l3).district == "centre":
			l3.condition = 72.0
			l3.dpe = 3
			break
	for p: Building in g.buildings:
		if p.kind == "plot" and (p.district == "bois" or p.name.contains("Moulin")):
			p.plot_listed = true


# =============================================================================================
# Étape 2 : garages, commerces et activités, immeubles modestes et de prestige, grand terrain.
# Ajoutés aussi aux anciennes parties au chargement (une seule fois, drapeau « content2 »).
# =============================================================================================

## [nom, quartier, type de bâtiment, x, z, rot (°), largeur, profondeur, étages]
const EXTRA: Array[Array] = [
	["Boxes du Front de neige", "front", "garages", -196.0, -168.0, 0.0, 26.0, 7.0, 1],
	["Garages des Lupins", "centre", "garages", 118.0, 52.0, 90.0, 20.0, 7.0, 1],
	["Le Tétras-Lyre", "front", "venue_bar", -184.0, -214.0, 0.0, 16.0, 11.0, 1],
	["Sorbier Glisse", "front", "venue_skishop", -54.0, -201.0, 0.0, 15.0, 9.0, 1],
	["La Bergerie des Cimes", "front", "venue_resto", -176.0, -560.0, 10.0, 20.0, 13.0, 1],
	["Patinoire du Village", "centre", "venue_patinoire", -48.0, -2.0, 0.0, 30.0, 18.0, 1],
	["Les Bains du Torrent", "centre", "venue_spa", 108.0, -82.0, 0.0, 22.0, 15.0, 2],
	["Boulangerie du Vieux Four", "centre", "venue_boulangerie", -62.0, 92.0, 180.0, 12.0, 10.0, 2],
	["Les Chardons", "granges", "immeuble", -196.0, 6.0, 45.0, 22.0, 12.0, 4],
	["Le Palais des Neiges", "adret", "residence", 204.0, -188.0, -10.0, 28.0, 15.0, 5],
]
## [nom, quartier, x, z, surface du terrain, SDP max]
const EXTRA_PLOTS: Array[Array] = [
	["Terrain des Crêtes", "front", -262.0, -150.0, 4200, 1750],
]


static func extend(g: Game) -> void:
	if g.flags.has("content2"):
		return
	g.flags["content2"] = true
	for b0: Building in g.buildings:
		if b0.name == String(EXTRA[0][0]):
			return  # déjà présents (drapeau perdu) : jamais de doublon
	var rng: SimRng = SimRng.new(77031)
	for row: Array in EXTRA:
		var b: Building = Building.new()
		b.id = g.buildings.size()
		b.name = String(row[0])
		b.district = String(row[1])
		b.kind = String(row[2])
		b.x = float(row[3])
		b.z = float(row[4])
		b.rot = float(row[5])
		b.w = float(row[6])
		b.d = float(row[7])
		b.floors = int(row[8])
		b.style_seed = int(rng.next_u32() & 0xFFFF)
		b.facade = rng.range_int(0, 3)
		g.buildings.append(b)
		if b.kind == "garages":
			var n: int = 6 if b.district == "front" else 4
			for i: int in n:
				var l: Lot = _add_lot(g, b, "garage", "Box %d" % (i + 1), rng, 3, 60.0, 90.0, 3, 3, 1.0)
				l.owner = 1 + i % 3 if i % 4 == 3 else -1
			if b.district == "centre":
				for j: int in 4:
					_add_lot(g, b, "parking", "Place couverte %d" % (j + 1), rng, 3, 60.0, 90.0, 3, 3, 1.0)
		elif b.kind.begins_with("venue_"):
			var vid: String = b.kind.substr(6)
			var v: Dictionary = Catalog.venture(vid)
			var lv: Lot = _add_lot(g, b, "venue", "Murs et fonds", rng, 3, 55.0, 85.0, 2, 4, 1.0)
			lv.surface = rng.range_int(int(v["s_min"]), int(v["s_max"]))
			lv.venture = vid
			lv.v_gamme = Ventures.ideal_gamme(b.district)
			lv.rating = rng.range_float(3.2, 4.1)
		elif b.name == "Les Chardons":
			# Immeuble modeste des années 70 : petits logements, gros travaux à prévoir.
			_add_lot(g, b, "commerce", "Rez-de-chaussée · local 1", rng, 1, 30.0, 55.0, 4, 6, 0.95)
			for f: int in range(1, b.floors):
				for j2: int in 3:
					_add_lot(g, b, "studio" if j2 < 2 else "t2", _floor_name(f) + " · porte " + str(j2 + 1), rng, 1, 25.0, 60.0, 4, 6, 0.92)
		else:
			# Résidence de prestige : grands appartements, penthouse sous les toits, piscine commune.
			for f2: int in range(1, b.floors):
				var top: bool = f2 == b.floors - 1
				for j3: int in (1 if top else 2):
					var lp: Lot = _add_lot(g, b, "penthouse" if top else ("duplex" if j3 == 0 else "t3"),
						_floor_name(f2) + (" · sous les toits" if top else " · porte " + str(j3 + 1)), rng, 5, 88.0, 100.0, 0, 1, 1.08)
					lp.has_spa = true
	for row2: Array in EXTRA_PLOTS:
		var p: Building = Building.new()
		p.id = g.buildings.size()
		p.name = String(row2[0])
		p.district = String(row2[1])
		p.kind = "plot"
		p.x = float(row2[2])
		p.z = float(row2[3])
		p.plot_area = int(row2[4])
		p.sdp_max = int(row2[5])
		p.w = sqrt(float(p.plot_area)) * 0.9
		p.d = p.w
		p.style_seed = int(rng.next_u32() & 0xFFFF)
		p.plot_price = g.plot_value(p)
		p.plot_listed = true
		g.buildings.append(p)
	# Quelques annonces pour découvrir les nouveautés : un garage, un studio modeste, un commerce en activité.
	var wanted: Array[String] = ["garage", "studio_modeste", "venue"]
	for w: String in wanted:
		for l2: Lot in g.lots:
			if l2.owner != -1 or l2.listed:
				continue
			var ok: bool = l2.kind == w
			if w == "studio_modeste":
				ok = l2.kind == "studio" and l2.standing == 1
			if w == "venue":
				ok = l2.venture == "bar"
			if ok:
				g.list_private(l2, "")
				break


# =============================================================================================
# Mode « Hameau » : vieilles fermes et chalets le long d'une route, chapelle, petit téléski.
# =============================================================================================

## Route de départ : [nœud de début, nœud de fin] sur la grille de City (tracés en L).
const HAMEAU_ROADS: Array[Array] = [
	[Vector2i(13, 25), Vector2i(13, 1)],
	[Vector2i(13, 8), Vector2i(15, 8)],
]
## [nom, type, parcelle i, parcelle j, étages]
const HAMEAU_HOUSES: Array[Array] = [
	["Ferme du Pré", "ferme", 12, 6, 1],
	["Ferme des Clarines", "ferme", 12, 13, 1],
	["Chalet le Vieux Mélèze", "chalet", 14, 7, 1],
	["Chalet des Sources", "chalet", 12, 10, 1],
	["Ferme Bellevue", "ferme", 13, 12, 1],
	["Chalet du Torrent", "chalet", 14, 8, 2],
	["Maison de village les Gentianes", "immeuble", 13, 7, 3],
	["Immeuble de la Poste", "immeuble", 13, 5, 4],
]


## Mise à niveau des parties du Hameau commencées avant la v12.1 (une seule fois) : aide à l'installation
## (trésorerie de départ relevée de 80 000 à 200 000 €) et un immeuble de petits appartements à vendre.
static func hameau_upgrade(g: Game) -> void:
	var c: City = g.city
	if c != null and not g.flags.has("resort_owned"):
		# Parties d'avant : la commune cède au joueur la remontée et la piste d'origine.
		g.flags["resort_owned"] = true
		g.push_news("La commune vous cède le domaine skiable : toutes les remontées et toutes les pistes sont désormais à vous.", "good")
	if c != null and not g.flags.has("hameau_round"):
		g.flags["hameau_round"] = true
		_main_round(c)   # cadeau de la commune : le carrefour central devient un rond-point
	if c == null or g.flags.has("hameau_v121"):
		return
	g.flags["hameau_v121"] = true
	g.cash += 120000
	g.push_news("La commune vous accorde une aide à l'installation de %s." % Catalog.money(120000), "good")
	var has_flats: bool = false
	for l: Lot in g.lots:
		if l.kind in ["studio", "t2", "t3"]:
			has_flats = true
			break
	if has_flats:
		return
	var rng: SimRng = g.rng
	for p: int in City.parcel_count():
		if c.owner[p] != City.COMMUNE or not c.is_empty(p) or (p < c.buildable.size() and not c.buildable[p]) or not c.road_access(p):
			continue
		if City.center(p).distance_to(City.CENTER) > 90.0:
			continue
		var at: Vector2 = City.center(p)
		var b: Building = Building.new()
		b.id = g.buildings.size()
		b.name = "Immeuble de la Poste"
		b.kind = "immeuble"
		b.district = City.district_at(at)
		b.x = at.x
		b.z = at.y
		b.rot = c.facing(p)
		b.floors = 4
		b.style_seed = int(rng.next_u32() & 0xFFFF)
		g.buildings.append(b)
		_make_lots(g, b, rng)
		c.bld[p] = b.id
		c.owner[p] = City.PRIVATE
		var n: int = 0
		for id: int in b.lots:
			var l2: Lot = g.lots[id]
			if l2.kind in ["studio", "t2"] and n < 3:
				g.list_private(l2, "")
				n += 1
		c.version += 1
		break


## Rond-point du carrefour de la chapelle, si le carrefour existe encore.
static func _main_round(c: City) -> void:
	var n: Vector2i = Vector2i(13, 8)
	if c.node_edges(n).size() >= 3:
		c.rounds[City.round_key(n)] = true


## Les autres territoires de la région : rues, maisons, équipements déjà là, biens à vendre à l'arrivée.
const VILLAGES: Array[Dictionary] = [{},
	{"roads": [[Vector2i(13, 25), Vector2i(13, 1)], [Vector2i(13, 8), Vector2i(20, 8)], [Vector2i(18, 3), Vector2i(18, 12)]],
		"houses": [["Ferme du Cadran", "ferme", 15, 7, 1], ["Chalet Plein Sud", "chalet", 16, 8, 2], ["Chalet du Cerisier", "chalet", 17, 5, 1],
			["Résidence des Terrasses", "residence", 18, 6, 4], ["Maison des Abeilles", "immeuble", 12, 6, 3], ["Chalet du Verger", "chalet", 18, 10, 1],
			["Ferme Haute", "ferme", 12, 11, 1], ["Immeuble du Marché", "immeuble", 13, 6, 4], ["Chalet des Tournesols", "chalet", 17, 11, 1]],
		"civic": [["ecole", 12, 9]], "sale": ["studio", "studio", "t2", "t3", "chalet", "ferme"]},
	{"roads": [[Vector2i(23, 25), Vector2i(23, 12)], [Vector2i(3, 12), Vector2i(23, 12)], [Vector2i(13, 12), Vector2i(13, 1)]],
		"houses": [["Hôtel du Lac", "hotel", 10, 12, 4], ["Résidence de la Plage", "residence", 15, 12, 4], ["Les Quais", "immeuble", 12, 11, 4],
			["Maison du Passeur", "immeuble", 14, 11, 3], ["Chalet des Roseaux", "chalet", 8, 11, 1], ["Chalet du Ponton", "chalet", 17, 11, 2],
			["Ferme des Joncs", "ferme", 20, 11, 1], ["Immeuble du Port", "immeuble", 12, 6, 3], ["Villa Belle Rive", "chalet_luxe", 6, 12, 2]],
		"civic": [["parc", 13, 12]], "sale": ["studio", "studio", "t2", "t2", "chalet", "commerce"]},
	{"roads": [[Vector2i(13, 25), Vector2i(13, 3)], [Vector2i(9, 5), Vector2i(9, 14)], [Vector2i(9, 10), Vector2i(17, 10)], [Vector2i(9, 14), Vector2i(13, 14)]],
		"houses": [["Cité des Forges", "immeuble", 10, 9, 4], ["Le Laminoir", "immeuble", 11, 10, 4], ["Les Fondeurs", "immeuble", 14, 9, 3],
			["Maison du Contremaître", "immeuble", 15, 10, 3], ["Ferme du Marteau", "ferme", 8, 7, 1], ["Cité du Pont", "immeuble", 9, 12, 4],
			["Les Trois Fours", "immeuble", 12, 12, 3], ["Chalet de la Mine", "chalet", 12, 5, 1]],
		"civic": [["dechets", 8, 12]], "firms": ["scierie", "btp"], "sale": ["studio", "studio", "studio", "t2", "t2", "t3", "commerce"]},
	{"roads": [[Vector2i(13, 25), Vector2i(13, 4)], [Vector2i(10, 11), Vector2i(13, 11)]],
		"houses": [["Ferme de la Combe", "ferme", 12, 9, 1], ["Ferme du Garde", "ferme", 13, 11, 1], ["Chalet des Aulnes", "chalet", 13, 6, 1],
			["Chalet du Naturaliste", "chalet", 11, 11, 2], ["Maison forestière", "immeuble", 12, 7, 3]],
		"civic": [["parc", 12, 8]], "sale": ["studio", "t2", "ferme", "chalet"]},
	{"roads": [[Vector2i(13, 25), Vector2i(13, 1)], [Vector2i(8, 4), Vector2i(18, 4)]],
		"houses": [["Grand Hôtel des Cimes", "hotel", 11, 4, 4], ["Résidence Altitude", "residence", 14, 4, 4], ["Les Balcons du Glacier", "residence", 11, 3, 4],
			["Chalet Polaris", "chalet_luxe", 9, 3, 3], ["Chalet Sirius", "chalet_luxe", 16, 3, 3], ["Chalet Vega", "chalet_luxe", 13, 10, 2],
			["Immeuble des Guides", "immeuble", 12, 7, 4], ["La Cordée", "immeuble", 13, 6, 3]],
		"civic": [["tourisme", 12, 5]], "sale": ["studio", "studio", "t2", "duplex", "penthouse", "chalet_luxe"]},
]


static func populate_hameau(g: Game) -> void:
	var v: Dictionary = VILLAGES[g.place]
	var rng: SimRng = g.rng
	g.buildings.clear()
	g.lots.clear()
	var c: City = City.new()
	g.city = c
	for r: Variant in (v.get("roads", HAMEAU_ROADS) as Array):
		for k: int in City.road_path((r as Array)[0] as Vector2i, (r as Array)[1] as Vector2i):
			c.roads[k] = true
	g.flags["hameau_round"] = true   # pas de rond-point au départ : le joueur le bâtit s'il le veut
	g.flags["resort_owned"] = true
	var chapel: int = City.parcel_at(City.CENTER.x, City.CENTER.y)
	c.feature[chapel] = City.F_CHAPEL
	c.owner[chapel] = City.COMMUNE
	for p: int in City.parcel_count():
		if c.feature[p] == City.F_NONE and City.center(p).distance_to(City.lift_a()) < 20.0:
			c.feature[p] = City.F_LIFT
	for rowv: Variant in (v.get("houses", HAMEAU_HOUSES) as Array):
		var row: Array = rowv as Array
		var p2: int = City.pidx(int(row[2]), int(row[3]))
		var at: Vector2 = City.center(p2)
		var b: Building = Building.new()
		b.id = g.buildings.size()
		b.name = String(row[0])
		b.kind = String(row[1])
		b.district = City.district_at(at)
		b.x = at.x
		b.z = at.y
		b.rot = c.facing(p2)
		b.floors = int(row[4])
		if b.kind in ["residence", "hotel"]:
			b.w = 21.0
			b.d = 14.0
		b.style_seed = int(rng.next_u32() & 0xFFFF)
		b.facade = rng.range_int(0, 3)
		g.buildings.append(b)
		_make_lots(g, b, rng)
		c.bld[p2] = b.id
		c.owner[p2] = City.PRIVATE
	# Biens à vendre pour démarrer : des petits appartements abordables, une ferme à rénover et un chalet.
	for cv: Variant in (v.get("civic", []) as Array):
		var cp: int = City.pidx(int((cv as Array)[1]), int((cv as Array)[2]))
		c.feature[cp] = City.F_CIVIC
		c.civic[str(cp)] = {"id": String((cv as Array)[0]), "left": 0, "days": 1, "rot": c.facing(cp)}
	for w: Variant in (v.get("sale", ["studio", "studio", "t2", "ferme", "chalet"]) as Array):
		for l: Lot in g.lots:
			if l.owner == -1 and not l.listed and l.kind == String(w):
				g.list_private(l, "")
				break
	g.flags["hameau_v121"] = true
	# Les parcelles autour du hameau sont zonées par la commune pour donner l'exemple.
	for zp: Array in [[12, 5, City.Z_RES], [12, 9, City.Z_RES], [13, 9, City.Z_COM]]:
		if not c.is_empty(City.pidx(int(zp[0]), int(zp[1]))):
			continue
		c.zone[City.pidx(int(zp[0]), int(zp[1]))] = int(zp[2])
	for fid: Variant in (v.get("firms", []) as Array):
		var fp: int = g.firms.spot(g, String(fid))
		if fp >= 0:
			g.firms.settle(g, String(fid), fp)
	c._update_demand(g)
