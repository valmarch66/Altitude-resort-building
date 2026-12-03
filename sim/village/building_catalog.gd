class_name BuildingCatalog
extends RefCounted
## Catalogue des bâtiments du village (données pures, aucune dépendance au rendu).
##
## Chaque type :
## - "name" : nom affiché (français) ; "short" : nom court pour un bouton ;
## - "size" : emprise au sol en mètres (x = largeur de façade, y = profondeur), multiple de la grille
##   de 6 m ET du module de 4 m de la bible (12 / 24 m), identique aux 3 niveaux (l'amélioration se fait
##   sur la même parcelle : étage, annexe, terrasse) ;
## - "cost" : [construction niv. 1, passage au niv. 2, passage au niv. 3] ;
## - "upkeep" : entretien journalier par niveau ;
## - "effects" : par niveau, effets chiffrés (clés de EFFECT_KEYS, absentes = 0) ;
## - "explain" : une phrase pour le joueur ; "levels" : ce que chaque niveau ajoute (une ligne) ;
## - "color" : couleur d'identification (pastille, pictogramme) ; "glyph" : pictogramme.
##
## Effets (unités, toutes par jour sauf mention) :
##   beds = lits (touristes qui dorment sur place), parking = places de voiture (visiteurs à la journée),
##   ticket_capacity = forfaits vendus au maximum, food_capacity = repas servis, rental_capacity = paires
##   de skis louées, school_capacity = élèves (débutants), attractiveness = points d'attrait de la station,
##   satisfaction = points de satisfaction (bonus moyen des visiteurs), revenue_per_visitor = recette par
##   client servi (€).

const GRID: float = 6.0

const EFFECT_KEYS: Array[String] = [
	"beds", "parking", "ticket_capacity", "food_capacity", "rental_capacity", "school_capacity",
	"attractiveness", "satisfaction", "revenue_per_visitor",
]

const TICKETS: String = "tickets"
const RENTAL: String = "rental"
const RESTAURANT: String = "restaurant"
const HOTEL: String = "hotel"
const PARKING: String = "parking"
const SCHOOL: String = "school"

## Ordre d'affichage dans le catalogue de construction.
const ORDER: Array[String] = [TICKETS, PARKING, HOTEL, RESTAURANT, RENTAL, SCHOOL]

const TYPES: Dictionary = {
	TICKETS: {
		"name": "Billetterie", "short": "Forfaits",
		"size": Vector2(12.0, 12.0),
		"cost": [6000, 9000, 16000],
		"upkeep": [60, 110, 180],
		"effects": [
			{"ticket_capacity": 600, "revenue_per_visitor": 32, "attractiveness": 2},
			{"ticket_capacity": 1500, "revenue_per_visitor": 34, "attractiveness": 4, "satisfaction": 2},
			{"ticket_capacity": 3000, "revenue_per_visitor": 36, "attractiveness": 6, "satisfaction": 4},
		],
		"explain": "Indispensable : vend les forfaits. Sans guichet assez grand, les skieurs font la queue et repartent.",
		"levels": ["Deux guichets sous un auvent.", "Étage et portiques d'accès : file plus fluide.", "Grand hall vitré, drapeaux : la porte d'entrée de la station."],
		"color": Color(0.78, 0.20, 0.24), "glyph": "ticket",
	},
	RENTAL: {
		"name": "Location de skis", "short": "Location",
		"size": Vector2(12.0, 12.0),
		"cost": [5000, 8000, 14000],
		"upkeep": [40, 80, 140],
		"effects": [
			{"rental_capacity": 150, "revenue_per_visitor": 18, "satisfaction": 2},
			{"rental_capacity": 350, "revenue_per_visitor": 20, "satisfaction": 4, "attractiveness": 1},
			{"rental_capacity": 700, "revenue_per_visitor": 22, "satisfaction": 6, "attractiveness": 3},
		],
		"explain": "Loue skis et chaussures : les visiteurs sans matériel peuvent skier, et ça rapporte.",
		"levels": ["Petite boutique et râtelier.", "Vitrine agrandie et annexe d'entretien.", "Grand magasin, atelier vitré, râteliers garnis."],
		"color": Color(0.12, 0.56, 0.64), "glyph": "skis",
	},
	RESTAURANT: {
		"name": "Restaurant", "short": "Restaurant",
		"size": Vector2(24.0, 12.0),
		"cost": [7000, 11000, 18000],
		"upkeep": [70, 130, 210],
		"effects": [
			{"food_capacity": 200, "revenue_per_visitor": 16, "satisfaction": 4, "attractiveness": 1},
			{"food_capacity": 450, "revenue_per_visitor": 19, "satisfaction": 7, "attractiveness": 3},
			{"food_capacity": 800, "revenue_per_visitor": 23, "satisfaction": 11, "attractiveness": 5},
		],
		"explain": "Nourrit les skieurs affamés : ils restent plus longtemps, plus contents, et dépensent.",
		"levels": ["Buvette et quelques tables au soleil.", "Salle à l'étage et grande terrasse à parasols.", "Terrasse chauffée, guirlandes et baies vitrées."],
		"color": Color(0.90, 0.47, 0.13), "glyph": "food",
	},
	HOTEL: {
		"name": "Chalet-hôtel", "short": "Hôtel",
		"size": Vector2(24.0, 12.0),
		"cost": [9000, 14000, 24000],
		"upkeep": [80, 150, 260],
		"effects": [
			{"beds": 40, "revenue_per_visitor": 45, "attractiveness": 2},
			{"beds": 90, "revenue_per_visitor": 55, "attractiveness": 4, "satisfaction": 2},
			{"beds": 160, "revenue_per_visitor": 70, "attractiveness": 7, "satisfaction": 4},
		],
		"explain": "Des lits pour les vacanciers : ils restent toute la semaine et skient chaque jour.",
		"levels": ["Chalet de deux étages.", "Un étage de plus, balcons et volets rouges.", "Quatre étages, lucarnes, drapeaux et guirlandes."],
		"color": Color(0.46, 0.31, 0.66), "glyph": "bed",
	},
	PARKING: {
		"name": "Parking", "short": "Parking",
		"size": Vector2(24.0, 24.0),
		"cost": [3000, 5000, 9000],
		"upkeep": [20, 40, 70],
		"effects": [
			{"parking": 60},
			{"parking": 140, "satisfaction": 1},
			{"parking": 260, "satisfaction": 2, "attractiveness": 1},
		],
		"explain": "Accueille les visiteurs à la journée : chaque place, c'est une voiture de skieurs en plus.",
		"levels": ["Neige damée et cabane du gardien.", "Places tracées, éclairage.", "Abri à navettes et grand éclairage."],
		"color": Color(0.17, 0.40, 0.78), "glyph": "parking",
	},
	SCHOOL: {
		"name": "École de ski", "short": "École",
		"size": Vector2(24.0, 12.0),
		"cost": [5000, 8000, 13000],
		"upkeep": [50, 90, 150],
		"effects": [
			{"school_capacity": 40, "revenue_per_visitor": 30, "attractiveness": 3, "satisfaction": 2},
			{"school_capacity": 100, "revenue_per_visitor": 32, "attractiveness": 5, "satisfaction": 3},
			{"school_capacity": 200, "revenue_per_visitor": 35, "attractiveness": 8, "satisfaction": 5},
		],
		"explain": "Attire les débutants et les familles : les élèves deviennent des skieurs fidèles.",
		"levels": ["Chalet des moniteurs et jardin des neiges.", "Tapis roulant pour les petits.", "Grand chalet, deux tapis et arche d'arrivée."],
		"color": Color(0.20, 0.55, 0.40), "glyph": "star",
	},
}


static func has_type(type_id: String) -> bool:
	return TYPES.has(type_id)


static func spec(type_id: String) -> Dictionary:
	return TYPES.get(type_id, {})


static func display_name(type_id: String) -> String:
	return str(spec(type_id).get("name", type_id))


static func size_of(type_id: String) -> Vector2:
	return spec(type_id).get("size", Vector2(12.0, 12.0))


static func color_of(type_id: String) -> Color:
	return spec(type_id).get("color", Color(0.5, 0.5, 0.5))


static func glyph_of(type_id: String) -> String:
	return str(spec(type_id).get("glyph", ""))


## Coût de construction (niveau 1).
static func build_cost(type_id: String) -> int:
	var c: Array = spec(type_id).get("cost", [0])
	return int(c[0])


## Coût pour passer du niveau `from_level` au suivant ; -1 si déjà au maximum.
static func upgrade_cost(type_id: String, from_level: int) -> int:
	var c: Array = spec(type_id).get("cost", [])
	if from_level < 1 or from_level >= c.size():
		return -1
	return int(c[from_level])


static func max_level(type_id: String) -> int:
	return (spec(type_id).get("cost", [0]) as Array).size()


static func upkeep(type_id: String, level: int) -> int:
	var u: Array = spec(type_id).get("upkeep", [0])
	return int(u[clampi(level, 1, u.size()) - 1])


## Effets du type au niveau donné (toutes les clés EFFECT_KEYS présentes, 0 par défaut).
static func effects(type_id: String, level: int) -> Dictionary:
	var out: Dictionary = {}
	for k: String in EFFECT_KEYS:
		out[k] = 0
	var e: Array = spec(type_id).get("effects", [])
	if e.is_empty():
		return out
	var lv: Dictionary = e[clampi(level, 1, e.size()) - 1]
	for k: String in lv:
		out[k] = int(lv[k])
	return out


static func explain(type_id: String) -> String:
	return str(spec(type_id).get("explain", ""))


## Ce que le niveau `level` apporte à l'écran (phrase courte).
static func level_text(type_id: String, level: int) -> String:
	var l: Array = spec(type_id).get("levels", [])
	if l.is_empty():
		return ""
	return str(l[clampi(level, 1, l.size()) - 1])
