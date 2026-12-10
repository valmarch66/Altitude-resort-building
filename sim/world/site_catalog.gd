class_name SiteCatalog
extends RefCounted
## Sites de station (étape 10, lot O). Simulation pure : données seulement.
## Chaque site décrit son relief (lu par Heightfield), ses secteurs (lus par Domain), sa forêt, sa neige
## (SnowCover.apply_site) et sa clientèle. Le site « origin » est la station historique : il ne
## surcharge AUCUNE valeur du relief (Heightfield garde ses constantes) ; test de non-régression
## (tests/test_sites.gd) sur des hauteurs échantillonnées avant le paramétrage.
##
## Relief (clé "relief", toutes facultatives, en mètres de conception sur 2 880 m, d = distance au-dessus
## du pied du versant) :
##   lane_x, lane_grades, lane_bands, suggest_lane : couloirs (voir Heightfield.LANE_*) ;
##   spur_x, spur_peak_x, spur_k : épaulements entre couloirs (spur_k = 0 : aucun) ;
##   summit_h, summit_grade, side_peaks (Vector3 x, z, altitude) : sommets ;
##   crest_h, crest_z, back_grade : mur sommital ; domain_top_d : haut du domaine skiable ;
##   divide : arête centrale entre deux vallées, avec un col {x, low, high, col_d, col_w, col_depth, width} ;
##   open_rects : zones sans forêt [x0, z0, x1, z1] ;
##   glacier_d : à partir de cette distance au pied, glacier (rendu : glace bleutée, séracs).

const ORIGIN: String = "origin"

const SITES: Dictionary = {
	"origin": {
		"name": "Station des Trois Combes",
		"tagline": "Trois combes au-dessus d'un village de vallée : la station historique.",
		"seed": 7,
		"village_alt": 1450,
		"top_alt": 2858,
		"relief": {},
		"forest": {"density": 1.0, "treeline": 540.0},
		"snow": {"start_low": 70.0, "start_high": 140.0, "fall": 1.0, "melt": 1.0, "high_alt": 2850.0},
		"clientele": {"beginner": 0.40, "intermediate": 0.40, "expert": 0.20, "families": 0.35},
		"backdrop": {"height": 1.0, "back": 1.0},
		"sectors": [],
	},
	"haute_altitude": {
		"name": "Val d'Argentière",
		"tagline": "Village à 1 850 m, glacier sous un sommet à 3 300 m : pentes raides, neige sûre.",
		"seed": 41,
		"village_alt": 1850,
		"top_alt": 3300,
		"relief": {
			"lane_grades": [
				# Centre : verte courte, bleue soutenue, rouge, noire, plateau glaciaire.
				[Vector2(0, 2), Vector2(60, 12), Vector2(110, 16), Vector2(300, 16), Vector2(400, 32), Vector2(780, 32),
					Vector2(840, 13), Vector2(940, 13), Vector2(1010, 50), Vector2(1330, 50), Vector2(1410, 72),
					Vector2(1660, 72), Vector2(1740, 24), Vector2(2250, 26), Vector2(2350, 70), Vector2(3000, 45)],
				# Gauche : longue rouge, couloir noir, glacier.
				[Vector2(0, 2), Vector2(60, 12), Vector2(110, 16), Vector2(280, 16), Vector2(380, 48), Vector2(1450, 50),
					Vector2(1530, 72), Vector2(1800, 72), Vector2(1880, 24), Vector2(2250, 26), Vector2(2350, 70),
					Vector2(3000, 45)],
				# Droite : bleue, mur noir, replat, rouge, glacier.
				[Vector2(0, 2), Vector2(60, 12), Vector2(110, 16), Vector2(260, 16), Vector2(350, 30), Vector2(700, 32),
					Vector2(780, 70), Vector2(1150, 70), Vector2(1220, 14), Vector2(1320, 14), Vector2(1390, 51),
					Vector2(1700, 51), Vector2(1780, 24), Vector2(2250, 26), Vector2(2350, 70), Vector2(3000, 45)],
			],
			"lane_bands": [
				[Vector2(30, 280), Vector2(420, 760), Vector2(1030, 1310), Vector2(1430, 1640)],
				[Vector2(30, 260), Vector2.ZERO, Vector2(400, 1430), Vector2(1550, 1780)],
				[Vector2(30, 240), Vector2(370, 680), Vector2(1410, 1680), Vector2(800, 1130)],
			],
			"suggest_lane": [0, 0, 0, 0],
			"spur_k": 1.25,
			"summit_h": 1460.0,
			"summit_grade": 1.5,
			"side_peaks": [Vector3(720, 120, 1330), Vector3(2190, 140, 1380)],
			"side_peak_grade": 1.3,
			"crest_h": 1080.0,
			"crest_z": 70.0,
			"back_grade": 1.05,
			"domain_top_d": 2200.0,
			"glacier_d": 1720.0,
			"open_rects": [[1150.0, 250.0, 1740.0, 2490.0], [1000.0, 2000.0, 1880.0, 2490.0],
				[620.0, 300.0, 1020.0, 900.0], [1880.0, 300.0, 2280.0, 900.0]],
		},
		"forest": {"density": 0.45, "treeline": 300.0},
		"snow": {"start_low": 100.0, "start_high": 210.0, "fall": 1.3, "melt": 0.7},
		"clientele": {"beginner": 0.20, "intermediate": 0.40, "expert": 0.40, "families": 0.20},
		"backdrop": {"height": 1.35, "back": 1.5},
		"sectors": [
			{"id": "front", "name": "Front de neige", "price": 0, "stars": 0,
				"pitch": "Verte courte au pied du village et bleue de la combe centrale."},
			{"id": "aiguille", "name": "Couloir de l'Aiguille", "price": 30000, "stars": 2,
				"pitch": "Une longue rouge de 1 000 m et un couloir noir sous l'aiguille."},
			{"id": "grandes_pentes", "name": "Les Grandes Pentes", "price": 42000, "stars": 3,
				"pitch": "Mur noir près du village, rouge au-dessus du replat."},
			{"id": "glacier", "name": "Le Glacier", "price": 70000, "stars": 4,
				"pitch": "Le plateau glaciaire et la noire sous le sommet : neige toute la saison."},
		],
		"anchors": [Vector2(0, 450), Vector2(1, 1000), Vector2(2, 950), Vector2(0, 1850)],
		"domain": {"apron_d": 360.0, "mid_d": 1380.0},
	},
	"alpage": {
		"name": "Les Granges du Plan",
		"tagline": "Village d'alpage à 1 100 m, versants doux et boisés : la station des familles.",
		"seed": 23,
		"village_alt": 1100,
		"top_alt": 2330,
		"relief": {
			"lane_grades": [
				# Centre : très longue verte, bleue, rouge sous les crêtes.
				[Vector2(0, 2), Vector2(60, 10), Vector2(110, 12), Vector2(700, 12), Vector2(800, 30), Vector2(1450, 30),
					Vector2(1530, 46), Vector2(1950, 46), Vector2(2050, 58), Vector2(3000, 40)],
				# Gauche : verte de forêt, longue bleue.
				[Vector2(0, 2), Vector2(60, 10), Vector2(110, 12), Vector2(900, 13), Vector2(1000, 29), Vector2(1900, 29),
					Vector2(2000, 45), Vector2(3000, 40)],
				# Droite : bleue, replat, rouge, petite noire.
				[Vector2(0, 2), Vector2(60, 10), Vector2(110, 12), Vector2(420, 13), Vector2(500, 31), Vector2(900, 31),
					Vector2(960, 12), Vector2(1060, 12), Vector2(1120, 46), Vector2(1500, 46), Vector2(1560, 58),
					Vector2(1800, 58), Vector2(1900, 55), Vector2(3000, 40)],
			],
			"lane_bands": [
				[Vector2(30, 680), Vector2(820, 1430), Vector2(1550, 1860), Vector2.ZERO],
				[Vector2(30, 880), Vector2(1020, 1880), Vector2.ZERO, Vector2.ZERO],
				[Vector2(30, 400), Vector2(520, 880), Vector2(1140, 1480), Vector2(1580, 1780)],
			],
			"suggest_lane": [0, 0, 0, 2],
			"spur_k": 0.8,
			"summit_h": 1080.0,
			"side_peaks": [Vector3(720, 140, 930), Vector3(2190, 170, 980)],
			"crest_h": 760.0,
			"crest_z": 230.0,
			"open_rects": [[1250.0, 390.0, 1630.0, 2490.0], [980.0, 1770.0, 1900.0, 2490.0]],
		},
		"forest": {"density": 1.3, "treeline": 860.0},
		"snow": {"start_low": 45.0, "start_high": 115.0, "fall": 0.85, "melt": 1.35},
		"clientele": {"beginner": 0.55, "intermediate": 0.35, "expert": 0.10, "families": 0.60},
		"backdrop": {"height": 0.7, "back": 0.8},
		"sectors": [
			{"id": "front", "name": "Front de neige", "price": 0, "stars": 0,
				"pitch": "Grand tablier et longue verte du centre."},
			{"id": "sapins", "name": "Les Sapins", "price": 22000, "stars": 2,
				"pitch": "Verte en forêt et longue bleue de balade."},
			{"id": "plan", "name": "Le Plan du Lac", "price": 34000, "stars": 3,
				"pitch": "Bleue, rouge et la seule noire de la station."},
			{"id": "alpages", "name": "Les Alpages", "price": 50000, "stars": 4,
				"pitch": "Bleue et rouge sous les crêtes, vue sur le lac."},
		],
		"anchors": [Vector2(0, 500), Vector2(1, 1200), Vector2(2, 1100), Vector2(0, 1650)],
		"domain": {"apron_d": 560.0, "mid_d": 1480.0},
	},
	"grand_domaine": {
		"name": "Les Deux Vallées",
		"tagline": "Deux vallées séparées par un col : reliez les deux tabliers pour un grand domaine.",
		"seed": 31,
		"village_alt": 1300,
		"top_alt": 2800,
		"relief": {
			"lane_grades": [
				# Centre (sous l'arête) : progression douce, recouverte par l'arête et le col.
				[Vector2(0, 2), Vector2(60, 12), Vector2(110, 14.5), Vector2(470, 15), Vector2(600, 28), Vector2(1600, 30),
					Vector2(1720, 60), Vector2(3000, 50)],
				# Vallée ouest.
				[Vector2(0, 2), Vector2(60, 12), Vector2(110, 14.5), Vector2(440, 15), Vector2(560, 30), Vector2(1100, 31),
					Vector2(1160, 12), Vector2(1260, 12), Vector2(1320, 46), Vector2(1700, 47), Vector2(1780, 72),
					Vector2(2080, 72), Vector2(2200, 60), Vector2(3000, 40)],
				# Vallée est.
				[Vector2(0, 2), Vector2(60, 12), Vector2(110, 14.5), Vector2(420, 15), Vector2(520, 29), Vector2(900, 30),
					Vector2(960, 12), Vector2(1040, 12), Vector2(1100, 70), Vector2(1400, 70), Vector2(1470, 46),
					Vector2(1900, 47), Vector2(2000, 60), Vector2(3000, 40)],
			],
			"lane_x": [1440.0, 820.0, 2060.0],
			"lane_bands": [
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO],
				[Vector2(30, 420), Vector2(580, 1080), Vector2(1340, 1680), Vector2(1800, 2040)],
				[Vector2(30, 400), Vector2(540, 880), Vector2(1500, 1880), Vector2(1120, 1380)],
			],
			"suggest_lane": [1, 1, 2, 2],
			"spur_x": [1300.0, 1580.0],
			"spur_peak_x": [1300.0, 1580.0],
			"spur_k": 0.0,
			"divide": {"x": 1440.0, "low": 170.0, "high": 260.0, "col_d": 1150.0, "col_w": 230.0,
				"col_depth": 0.82, "width": 150.0},
			"summit_h": 1500.0,
			"side_peaks": [Vector3(720, 120, 1300), Vector3(2190, 100, 1330)],
			"crest_h": 880.0,
			"crest_z": 180.0,
			"open_rects": [[560.0, 390.0, 980.0, 2490.0], [1900.0, 390.0, 2320.0, 2490.0],
				[560.0, 2000.0, 2320.0, 2490.0], [1330.0, 1000.0, 1550.0, 1300.0]],
		},
		"forest": {"density": 1.0, "treeline": 620.0},
		"snow": {"start_low": 70.0, "start_high": 160.0, "fall": 1.05, "melt": 1.0},
		"clientele": {"beginner": 0.35, "intermediate": 0.40, "expert": 0.25, "families": 0.35},
		"backdrop": {"height": 1.1, "back": 1.15},
		"sectors": [
			{"id": "front", "name": "Front de neige", "price": 0, "stars": 0,
				"pitch": "Les deux tabliers débutants, de part et d'autre de l'arête."},
			{"id": "ouest", "name": "Vallée de l'Ouest", "price": 28000, "stars": 2,
				"pitch": "Bleue, rouge et noire de la vallée ouest."},
			{"id": "est", "name": "Vallée de l'Est", "price": 36000, "stars": 3,
				"pitch": "Bleue, rouge et mur noir de la vallée est."},
			{"id": "col", "name": "Le Col", "price": 45000, "stars": 3,
				"pitch": "Le passage entre les deux vallées : une remontée au col relie tout le domaine."},
		],
		"anchors": [Vector2(1, 300), Vector2(1, 1100), Vector2(2, 1000), Vector2(0, 1150)],
		"domain": {"apron_d": 560.0, "mid_d": 560.0},
	},
}


## Étape 13 (lot U) : stations des autres massifs (carte du monde). Chacune reprend le relief d'un site
## existant (« base ») avec une autre graine de bruit, ses altitudes, sa neige et sa clientèle propres.
## Noms inventés et génériques (aucune marque, aucune station réelle).
const WORLD: Dictionary = {
	"arolles": {"base": "grand_domaine", "seed": 131, "region": "Alpes du Nord", "name": "Les Arolles",
		"tagline": "Deux vallées d'alpage sous les glaciers savoyards : le grand ski relié.",
		"village_alt": 1550, "top_alt": 3050,
		"snow": {"start_low": 85.0, "start_high": 180.0, "fall": 1.15, "melt": 0.9},
		"clientele": {"beginner": 0.25, "intermediate": 0.45, "expert": 0.30, "families": 0.30}},
	"neste": {"base": "alpage", "seed": 59, "region": "Pyrénées", "name": "Port de Neste",
		"tagline": "Station de col ensoleillée, pentes douces et vue sur deux versants.",
		"village_alt": 1700, "top_alt": 2600,
		"snow": {"start_low": 60.0, "start_high": 130.0, "fall": 0.9, "melt": 1.25},
		"clientele": {"beginner": 0.45, "intermediate": 0.40, "expert": 0.15, "families": 0.45}},
	"elk_basin": {"base": "haute_altitude", "seed": 73, "region": "Rocheuses", "name": "Elk Basin",
		"tagline": "Grand bassin d'altitude, poudreuse sèche et couloirs raides.",
		"village_alt": 2500, "top_alt": 3750,
		"snow": {"start_low": 110.0, "start_high": 230.0, "fall": 1.35, "melt": 0.6},
		"clientele": {"beginner": 0.20, "intermediate": 0.40, "expert": 0.40, "families": 0.25}},
	"shirayuki": {"base": "alpage", "seed": 97, "region": "Japon", "name": "Shirayuki Kōgen",
		"tagline": "Forêts de bouleaux et poudreuse quotidienne venue de la mer.",
		"village_alt": 800, "top_alt": 1900,
		"snow": {"start_low": 140.0, "start_high": 260.0, "fall": 1.8, "melt": 0.8},
		"clientele": {"beginner": 0.30, "intermediate": 0.45, "expert": 0.25, "families": 0.35}},
	"fjellby": {"base": "origin", "seed": 113, "region": "Scandinavie", "name": "Fjellby",
		"tagline": "Village de bois au bord du fjord, pistes éclairées et longues soirées.",
		"village_alt": 600, "top_alt": 1500,
		"snow": {"start_low": 90.0, "start_high": 150.0, "fall": 1.1, "melt": 0.7},
		"clientele": {"beginner": 0.45, "intermediate": 0.40, "expert": 0.15, "families": 0.50}},
}
const WORLD_ORDER: Array[String] = ["arolles", "neste", "elk_basin", "shirayuki", "fjellby"]
static var _world_cache: Dictionary = {}


## Ids du massif d'origine seulement (sites détaillés) ; `all_ids()` ajoute ceux du monde.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in SITES.keys():
		out.append(String(k))
	return out


static func all_ids() -> Array[String]:
	var out: Array[String] = ids()
	out.append_array(WORLD_ORDER)
	return out


static func has(id: String) -> bool:
	return SITES.has(id) or WORLD.has(id)


static func is_world(id: String) -> bool:
	return WORLD.has(id)


## Données complètes d'un site (site d'origine si l'id est inconnu).
static func get_site(id: String) -> Dictionary:
	if WORLD.has(id):
		if not _world_cache.has(id):
			var w: Dictionary = WORLD[id]
			var s: Dictionary = (SITES[String(w["base"])] as Dictionary).duplicate()
			for k: Variant in w:
				if String(k) == "snow":
					var sn: Dictionary = (s["snow"] as Dictionary).duplicate()
					sn.merge(w["snow"] as Dictionary, true)
					s["snow"] = sn
				elif String(k) != "base":
					s[k] = w[k]
			_world_cache[id] = s
		return _world_cache[id]
	return SITES.get(id, SITES[ORIGIN]) as Dictionary


## Résumé pour l'interface (carte du massif) : id, nom, accroche, altitudes, clientèle.
static func info(id: String) -> Dictionary:
	var s: Dictionary = get_site(id)
	return {"id": id if has(id) else ORIGIN, "name": s["name"], "tagline": s["tagline"],
		"village_alt": s["village_alt"], "top_alt": s["top_alt"], "clientele": s["clientele"],
		"region": s.get("region", "Alpes du Nord")}


static func relief(id: String) -> Dictionary:
	return get_site(id)["relief"] as Dictionary


static func seed_of(id: String) -> int:
	return int(get_site(id)["seed"])


static func forest(id: String) -> Dictionary:
	return get_site(id)["forest"] as Dictionary


static func snow(id: String) -> Dictionary:
	return get_site(id)["snow"] as Dictionary


static func backdrop(id: String) -> Dictionary:
	return get_site(id)["backdrop"] as Dictionary
