class_name WorldGen
extends RefCounted
## Station de départ « Val Sorbier 1850 » : bâtiments, terrains et lots, posés à la main par quartier
## (positions en mètres, village centré sur l'origine, montagne vers -Z). Détails tirés au sort (SimRng).

const STATION_NAME: String = "Val Sorbier 1850"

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
