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
##   client servi (€), night_price = prix d'une nuit par lit occupé (€), leisure_capacity = clients des
##   loisirs (patinoire, spa, boutiques…) servis par jour, shuttle = visiteurs à la journée amenés en
##   navette (sans voiture : ils ne prennent pas de place de parking).
## "site" (facultatif) : SITE_SUMMIT = posé hors village, près d'une gare d'arrivée (Village.check_building).

const GRID: float = 6.0

const EFFECT_KEYS: Array[String] = [
	"beds", "parking", "ticket_capacity", "food_capacity", "rental_capacity", "school_capacity",
	"attractiveness", "satisfaction", "revenue_per_visitor", "night_price", "leisure_capacity", "shuttle",
]

const TICKETS: String = "tickets"
const RENTAL: String = "rental"
const RESTAURANT: String = "restaurant"
## Hôtel de standing. Identifiant historique « hotel » (l'ancien Chalet-hôtel) conservé : les
## sauvegardes qui en contiennent deviennent des Hôtels, même emprise de 24 × 12 m.
const HOTEL: String = "hotel"
const CHALET: String = "chalet"
const PARKING: String = "parking"
const SCHOOL: String = "school"
const SKATING: String = "skating"
const SPA: String = "spa"
const SHOPS: String = "shops"
const SLEDGE: String = "sledge"
const PLAZA: String = "plaza"
const DECOR_TREES: String = "decor_trees"
const DECOR_LAMPS: String = "decor_lamps"
const DECOR_ARCH: String = "decor_arch"
## Étape 6 (contenu) : nouveaux bâtiments. Identifiants stables (sauvegardes).
const ALTITUDE_RESTAURANT: String = "altitude_restaurant"
const SPORT_SHOP: String = "sport_shop"
const APRES_SKI: String = "apres_ski"
const RESIDENCE: String = "residence"
const LUXURY_HOTEL: String = "luxury_hotel"
const AQUATIC: String = "aquatic"
const SHUTTLE: String = "shuttle"
const FIRST_AID: String = "first_aid"
## Étape 9 (vie de station) : base de motoneiges, hors village au pied du domaine (site « foot »).
const SNOWMOBILE: String = "snowmobile"
## Emplacement particulier : "summit" = hors village, près d'une gare d'arrivée de remontée.
const SITE_SUMMIT: String = "summit"
## "foot" = hors de la zone du village mais tout près (≤ Village.FOOT_RADIUS du bord), au pied du domaine.
const SITE_FOOT: String = "foot"

## Catégories du sélecteur (ordre des onglets) : id, nom affiché.
const CAT_SERVICES: String = "services"
const CAT_LODGING: String = "lodging"
const CAT_LEISURE: String = "leisure"
const CAT_DECOR: String = "decor"
## Étape 12 : services municipaux, transports et logistique.
const CAT_CIVIC: String = "civic"
const CATEGORIES: Array[Array] = [
	[CAT_SERVICES, "Services"], [CAT_LODGING, "Hébergement"], [CAT_LEISURE, "Loisirs"], [CAT_CIVIC, "Ville"],
	[CAT_DECOR, "Décor"],
]

## Étape 12 (catalogue architectural) : nouveaux types. Identifiants stables (sauvegardes, table de
## sim/city). Données dans TYPES_E12 (même format que TYPES, plus "zone" et "role" : quartier conseillé
## et rôle en une ligne, lus par VillageZones quand il ne connaît pas le type).
const CHALET_FAMILY: String = "chalet_family"
const CHALET_LUXURY: String = "chalet_luxury"
const SECOND_HOME: String = "second_home"
const APARTMENTS: String = "apartments"
const STAFF_HOUSING: String = "staff_housing"
const RESIDENCE_CLUB: String = "residence_club"
const HOTEL_BOUTIQUE: String = "hotel_boutique"
const HOTEL_LODGE: String = "hotel_lodge"
const HOTEL_GRAND: String = "hotel_grand"
const BISTRO: String = "bistro"
const GOURMET: String = "gourmet"
const BAR_LOUNGE: String = "bar_lounge"
const BAKERY: String = "bakery"
const BOUTIQUE: String = "boutique"
const GROCERY: String = "grocery"
const KIDS_CLUB: String = "kids_club"
const GUIDES_OFFICE: String = "guides_office"
const SPORTS_CENTER: String = "sports_center"
const POOL: String = "pool"
const ICE_RINK: String = "ice_rink"
const BUS_STATION: String = "bus_station"
const PARKING_COVERED: String = "parking_covered"
const TOWN_HALL: String = "town_hall"
const POLICE: String = "police"
const MEDICAL: String = "medical"
const SNOW_CLEARING: String = "snow_clearing"
const WAREHOUSE: String = "warehouse"
## Hôtels gérés par Hospitality (étoiles, équipements, personnel).
const HOTEL_TYPES: Array[String] = [HOTEL, LUXURY_HOTEL, HOTEL_BOUTIQUE, HOTEL_LODGE, HOTEL_GRAND]

## Ordre d'affichage dans le catalogue de construction (groupé par catégorie).
const ORDER: Array[String] = [TICKETS, PARKING, SHUTTLE, RESTAURANT, BISTRO, GOURMET, ALTITUDE_RESTAURANT, RENTAL,
	SCHOOL, KIDS_CLUB, GUIDES_OFFICE, FIRST_AID,
	HOTEL, HOTEL_BOUTIQUE, HOTEL_LODGE, HOTEL_GRAND, LUXURY_HOTEL, RESIDENCE, RESIDENCE_CLUB, APARTMENTS, CHALET,
	CHALET_FAMILY, CHALET_LUXURY, SECOND_HOME, STAFF_HOUSING,
	SKATING, ICE_RINK, SHOPS, BAKERY, GROCERY, BOUTIQUE, SPORT_SHOP, APRES_SKI, BAR_LOUNGE, SLEDGE, SNOWMOBILE, PLAZA, SPA,
	POOL, AQUATIC, SPORTS_CENTER,
	TOWN_HALL, POLICE, MEDICAL, BUS_STATION, PARKING_COVERED, SNOW_CLEARING, WAREHOUSE,
	DECOR_TREES, DECOR_LAMPS, DECOR_ARCH]

## Clés supplémentaires d'un type : "cat" (catégorie), "article" (« la », « le », « l' », « les »),
## "feature" (fonctionnalité de progression qui le déverrouille, voir ObjectiveCatalog.LOCKABLE ; absent = libre),
## "pin" (false : pas de repère lointain, pour le petit décor).
const TYPES: Dictionary = {
	TICKETS: {
		"name": "Billetterie", "short": "Forfaits", "cat": CAT_SERVICES, "article": "la",
		"size": Vector2(12.0, 12.0),
		"cost": [6000, 9000, 16000, 26000, 40000],
		"upkeep": [60, 110, 180, 260, 360],
		"effects": [
			{"ticket_capacity": 600, "revenue_per_visitor": 32, "attractiveness": 2},
			{"ticket_capacity": 1500, "revenue_per_visitor": 34, "attractiveness": 4, "satisfaction": 2},
			{"ticket_capacity": 3000, "revenue_per_visitor": 36, "attractiveness": 6, "satisfaction": 4},
			{"ticket_capacity": 5000, "revenue_per_visitor": 38, "attractiveness": 8, "satisfaction": 6},
			{"ticket_capacity": 8000, "revenue_per_visitor": 40, "attractiveness": 11, "satisfaction": 8},
		],
		"explain": "Indispensable : vend les forfaits. Sans guichet assez grand, les skieurs font la queue et repartent.",
		"card": "Vend les forfaits : plus de skieurs chaque jour.",
		"levels": ["Deux guichets sous un auvent.", "Étage et portiques d'accès : file plus fluide.", "Grand hall vitré, drapeaux : la porte d'entrée de la station.",
			"Bornes automatiques, lanternes de laiton et tapis d'accueil.", "Pavillon d'honneur à couronne dorée : la billetterie des grandes stations."],
		"color": Color(0.78, 0.20, 0.24), "glyph": "ticket",
	},
	RENTAL: {
		"name": "Location de skis", "short": "Location", "cat": CAT_SERVICES, "article": "la",
		"size": Vector2(12.0, 12.0),
		"cost": [5000, 8000, 14000, 22000, 34000],
		"upkeep": [40, 80, 140, 200, 280],
		"effects": [
			{"rental_capacity": 150, "revenue_per_visitor": 18, "satisfaction": 2},
			{"rental_capacity": 350, "revenue_per_visitor": 20, "satisfaction": 4, "attractiveness": 1},
			{"rental_capacity": 700, "revenue_per_visitor": 22, "satisfaction": 6, "attractiveness": 3},
			{"rental_capacity": 1200, "revenue_per_visitor": 24, "satisfaction": 8, "attractiveness": 4},
			{"rental_capacity": 2000, "revenue_per_visitor": 26, "satisfaction": 10, "attractiveness": 6},
		],
		"explain": "Loue skis et chaussures : les visiteurs sans matériel peuvent skier, et ça rapporte.",
		"card": "Loue les skis : plus de clients, et ça rapporte.",
		"levels": ["Petite boutique et râtelier.", "Vitrine agrandie et annexe d'entretien.", "Grand magasin, atelier vitré, râteliers garnis.",
			"Casiers chauffés, lanternes de laiton et vitrine de prestige.", "Enseigne dorée et service ski-room : matériel haut de gamme."],
		"color": Color(0.12, 0.56, 0.64), "glyph": "skis",
	},
	RESTAURANT: {
		"name": "Restaurant", "short": "Restaurant", "cat": CAT_SERVICES, "article": "le",
		"size": Vector2(24.0, 12.0),
		"cost": [7000, 11000, 18000, 28000, 42000],
		"upkeep": [70, 130, 210, 300, 420],
		"effects": [
			{"food_capacity": 200, "revenue_per_visitor": 16, "satisfaction": 4, "attractiveness": 1},
			{"food_capacity": 450, "revenue_per_visitor": 19, "satisfaction": 7, "attractiveness": 3},
			{"food_capacity": 800, "revenue_per_visitor": 23, "satisfaction": 11, "attractiveness": 5},
			{"food_capacity": 1300, "revenue_per_visitor": 27, "satisfaction": 14, "attractiveness": 7},
			{"food_capacity": 2000, "revenue_per_visitor": 31, "satisfaction": 18, "attractiveness": 10},
		],
		"explain": "Nourrit les skieurs affamés : ils restent plus longtemps, plus contents, et dépensent.",
		"card": "Des repas : skieurs contents, recettes en plus.",
		"levels": ["Buvette et quelques tables au soleil.", "Salle à l'étage et grande terrasse à parasols.", "Terrasse chauffée, guirlandes et baies vitrées.",
			"Brasero, lanternes de laiton et carte de chef.", "Table étoilée : couronne dorée et tapis rouge."],
		"color": Color(0.90, 0.47, 0.13), "glyph": "food",
	},
	HOTEL: {
		"name": "Hôtel", "short": "Hôtel", "cat": CAT_LODGING, "article": "l'",
		"size": Vector2(24.0, 12.0),
		"cost": [14000, 20000, 32000, 48000, 70000],
		"upkeep": [120, 200, 320, 450, 620],
		"effects": [
			{"beds": 80, "night_price": 45, "attractiveness": 4, "satisfaction": 1},
			{"beds": 150, "night_price": 60, "attractiveness": 8, "satisfaction": 2},
			{"beds": 240, "night_price": 80, "attractiveness": 14, "satisfaction": 4},
			{"beds": 340, "night_price": 100, "attractiveness": 20, "satisfaction": 6},
			{"beds": 460, "night_price": 125, "attractiveness": 28, "satisfaction": 8},
		],
		"explain": "Grand hôtel de standing : beaucoup de lits et des nuits bien payées. Les vacanciers restent la semaine.",
		"card": "Beaucoup de lits, nuits chères : gros revenu.",
		"levels": ["Trois étages, rez-de-chaussée crépi.", "Quatrième étage, balcons, marquise rouge.", "Cinq étages, lucarnes, salon vitré et drapeaux.",
			"Voiturier, lanternes de laiton et tapis rouge.", "Palace : couronne dorée, illuminations et réception d'honneur."],
		"color": Color(0.46, 0.31, 0.66), "glyph": "bed",
	},
	CHALET: {
		"name": "Chalet", "short": "Chalet", "cat": CAT_LODGING, "article": "le",
		"size": Vector2(12.0, 12.0),
		"cost": [3000, 4500, 7000, 11000, 16000],
		"upkeep": [20, 35, 60, 90, 130],
		"effects": [
			{"beds": 10, "night_price": 30, "attractiveness": 2, "satisfaction": 1},
			{"beds": 16, "night_price": 38, "attractiveness": 3, "satisfaction": 2},
			{"beds": 24, "night_price": 50, "attractiveness": 5, "satisfaction": 3},
			{"beds": 32, "night_price": 65, "attractiveness": 7, "satisfaction": 4},
			{"beds": 40, "night_price": 85, "attractiveness": 9, "satisfaction": 5},
		],
		"explain": "Petit chalet de vacances en bois, pas cher : pose-les en hameau, ils donnent du charme au village.",
		"card": "Petit chalet en bois, pas cher : fais un hameau.",
		"levels": ["Chalet de bois et tas de bûches.", "Balcon, volets rouges et lanternes.", "Étage, bain nordique fumant et guirlandes.",
			"Lanternes de laiton et brasero devant la porte.", "Chalet de prestige : enseigne dorée et illuminations."],
		"color": Color(0.71, 0.42, 0.60), "glyph": "house",
	},
	PARKING: {
		"name": "Parking", "short": "Parking", "cat": CAT_SERVICES, "article": "le",
		"size": Vector2(24.0, 24.0),
		"cost": [3000, 5000, 9000],
		"upkeep": [20, 40, 70],
		"effects": [
			{"parking": 60},
			{"parking": 140, "satisfaction": 1},
			{"parking": 260, "satisfaction": 2, "attractiveness": 1},
		],
		"explain": "Accueille les visiteurs à la journée : chaque place, c'est une voiture de skieurs en plus.",
		"card": "Des places pour les visiteurs à la journée.",
		"levels": ["Neige damée et cabane du gardien.", "Places tracées, éclairage.", "Abri à navettes et grand éclairage."],
		"color": Color(0.17, 0.40, 0.78), "glyph": "parking",
	},
	SCHOOL: {
		"name": "École de ski", "short": "École", "cat": CAT_SERVICES, "article": "l'", "feature": "building_school",
		"size": Vector2(24.0, 12.0),
		"cost": [5000, 8000, 13000],
		"upkeep": [50, 90, 150],
		"effects": [
			{"school_capacity": 40, "revenue_per_visitor": 30, "attractiveness": 3, "satisfaction": 2},
			{"school_capacity": 100, "revenue_per_visitor": 32, "attractiveness": 5, "satisfaction": 3},
			{"school_capacity": 200, "revenue_per_visitor": 35, "attractiveness": 8, "satisfaction": 5},
		],
		"explain": "Attire les débutants et les familles : les élèves deviennent des skieurs fidèles.",
		"card": "Attire les débutants et les familles.",
		"levels": ["Chalet des moniteurs et jardin des neiges.", "Tapis roulant pour les petits.", "Grand chalet, deux tapis et arche d'arrivée."],
		"color": Color(0.20, 0.55, 0.40), "glyph": "star",
	},
	SKATING: {
		"name": "Patinoire", "short": "Patinoire", "cat": CAT_LEISURE, "article": "la",
		"size": Vector2(24.0, 24.0),
		"cost": [8000, 12000, 18000],
		"upkeep": [70, 120, 190],
		"effects": [
			{"leisure_capacity": 120, "revenue_per_visitor": 8, "attractiveness": 10, "satisfaction": 3},
			{"leisure_capacity": 250, "revenue_per_visitor": 9, "attractiveness": 16, "satisfaction": 5},
			{"leisure_capacity": 450, "revenue_per_visitor": 10, "attractiveness": 24, "satisfaction": 7},
		],
		"explain": "Un anneau de glace en plein air : les familles patinent après le ski et paient l'entrée.",
		"card": "Anneau de glace : attire les familles.",
		"levels": ["Anneau de glace, bandes et cabane à patins.", "Éclairage, bancs et cabane agrandie.", "Guirlandes, sapin au centre, plus de patineurs."],
		"color": Color(0.30, 0.60, 0.88), "glyph": "skate",
	},
	SPA: {
		"name": "Spa et piscine", "short": "Spa", "cat": CAT_LEISURE, "article": "le", "feature": "building_level_2",
		"size": Vector2(24.0, 12.0),
		"cost": [12000, 18000, 28000],
		"upkeep": [110, 180, 280],
		"effects": [
			{"leisure_capacity": 60, "revenue_per_visitor": 25, "attractiveness": 10, "satisfaction": 4},
			{"leisure_capacity": 130, "revenue_per_visitor": 30, "attractiveness": 16, "satisfaction": 6},
			{"leisure_capacity": 240, "revenue_per_visitor": 38, "attractiveness": 26, "satisfaction": 9},
		],
		"explain": "Piscine chauffée qui fume dans le froid : les skieurs fourbus s'y détendent, et c'est cher.",
		"card": "Piscine chauffée : détente haut de gamme.",
		"levels": ["Pavillon de bois et bassin chauffé.", "Étage de soins, grand bassin et bain à remous.", "Verrière, transats, lumières sous l'eau."],
		"color": Color(0.90, 0.50, 0.58), "glyph": "spa",
	},
	SHOPS: {
		"name": "Boutiques", "short": "Boutiques", "cat": CAT_LEISURE, "article": "les",
		"size": Vector2(24.0, 12.0),
		"cost": [6000, 9000, 14000],
		"upkeep": [50, 90, 140],
		"effects": [
			{"leisure_capacity": 150, "revenue_per_visitor": 10, "attractiveness": 6, "satisfaction": 2},
			{"leisure_capacity": 320, "revenue_per_visitor": 12, "attractiveness": 10, "satisfaction": 3},
			{"leisure_capacity": 600, "revenue_per_visitor": 14, "attractiveness": 16, "satisfaction": 5},
		],
		"explain": "Une petite rue commerçante : souvenirs, fromages, pulls. Chaque client laisse quelques euros.",
		"card": "Rue commerçante : les visiteurs dépensent.",
		"levels": ["Trois échoppes sous auvents.", "Un étage, balcons et enseignes.", "Guirlandes, sapins et vitrines éclairées."],
		"color": Color(0.85, 0.64, 0.16), "glyph": "bag",
	},
	SLEDGE: {
		"name": "Piste de luge", "short": "Luge", "cat": CAT_LEISURE, "article": "la",
		"size": Vector2(12.0, 24.0),
		"cost": [4000, 6500, 10000],
		"upkeep": [30, 55, 90],
		"effects": [
			{"leisure_capacity": 100, "revenue_per_visitor": 6, "attractiveness": 8, "satisfaction": 3},
			{"leisure_capacity": 220, "revenue_per_visitor": 7, "attractiveness": 13, "satisfaction": 4},
			{"leisure_capacity": 400, "revenue_per_visitor": 8, "attractiveness": 20, "satisfaction": 6},
		],
		"explain": "Une butte de neige et des luges : les enfants adorent, les parents aussi.",
		"card": "Butte et luges : les enfants adorent.",
		"levels": ["Butte, tour de départ et une piste.", "Deuxième piste et éclairage.", "Tapis de remontée, arche d'arrivée, drapeaux."],
		"color": Color(0.64, 0.22, 0.38), "glyph": "sled",
	},
	SNOWMOBILE: {
		"name": "Base motoneige", "short": "Motoneige", "cat": CAT_LEISURE, "article": "la",
		"feature": "building_snowmobile", "site": SITE_FOOT,
		"size": Vector2(24.0, 24.0),
		"cost": [12000, 16000, 24000],
		"upkeep": [90, 150, 230],
		"effects": [
			{"leisure_capacity": 40, "revenue_per_visitor": 55, "attractiveness": 10, "satisfaction": 3},
			{"leisure_capacity": 80, "revenue_per_visitor": 60, "attractiveness": 16, "satisfaction": 4},
			{"leisure_capacity": 140, "revenue_per_visitor": 65, "attractiveness": 24, "satisfaction": 6},
		],
		"explain": "Balades guidées en motoneige sur un circuit balisé, et sortie aux phares après la fermeture des pistes.",
		"card": "Circuit balisé, sorties aux phares le soir.",
		"levels": ["Hangar, six machines et un circuit balisé.", "Dix machines et un second circuit plus long.", "Flotte de quatorze machines et randonnée nocturne en convoi."],
		"color": Color(0.80, 0.20, 0.16), "glyph": "sled",
	},
	PLAZA: {
		"name": "Place du village", "short": "Place", "cat": CAT_LEISURE, "article": "la",
		"size": Vector2(12.0, 12.0),
		"cost": [5000, 8000, 12000],
		"upkeep": [30, 50, 80],
		"effects": [
			{"attractiveness": 10, "satisfaction": 3},
			{"leisure_capacity": 100, "revenue_per_visitor": 6, "attractiveness": 18, "satisfaction": 5},
			{"leisure_capacity": 250, "revenue_per_visitor": 8, "attractiveness": 28, "satisfaction": 8},
		],
		"explain": "Le cœur du village : fontaine gelée, grand sapin illuminé, marché de Noël. Tout le monde s'y retrouve.",
		"card": "Fontaine gelée, sapin illuminé, marché.",
		"levels": ["Pavés, fontaine gelée et bancs.", "Grand sapin illuminé et un chalet du marché.", "Marché de Noël complet et guirlandes."],
		"color": Color(0.32, 0.50, 0.24), "glyph": "tree",
	},
	ALTITUDE_RESTAURANT: {
		"name": "Restaurant d'altitude", "short": "Resto altitude", "cat": CAT_SERVICES, "article": "le",
		"feature": "building_altitude_restaurant", "site": SITE_SUMMIT,
		"size": Vector2(24.0, 12.0),
		"cost": [16000, 24000, 36000],
		"upkeep": [140, 220, 330],
		"effects": [
			{"food_capacity": 250, "revenue_per_visitor": 22, "satisfaction": 6, "attractiveness": 5},
			{"food_capacity": 500, "revenue_per_visitor": 26, "satisfaction": 9, "attractiveness": 8},
			{"food_capacity": 900, "revenue_per_visitor": 30, "satisfaction": 13, "attractiveness": 12},
		],
		"explain": "Une table au sommet, face aux glaciers : à poser près d'une gare d'arrivée, hors du village. Les skieurs y déjeunent sans redescendre.",
		"card": "Déjeuner au sommet : pose-le près d'une gare du haut.",
		"levels": ["Refuge de pierre et terrasse panoramique.", "Grande salle vitrée et transats.", "Terrasse chauffée, longue-vue et drapeaux."],
		"color": Color(0.62, 0.36, 0.20), "glyph": "peak",
	},
	SPORT_SHOP: {
		"name": "Magasin de sport", "short": "Sport", "cat": CAT_LEISURE, "article": "le", "feature": "building_sport_shop",
		"size": Vector2(12.0, 12.0),
		"cost": [7000, 11000, 17000],
		"upkeep": [50, 90, 140],
		"effects": [
			{"rental_capacity": 100, "leisure_capacity": 80, "revenue_per_visitor": 16, "attractiveness": 3, "satisfaction": 2},
			{"rental_capacity": 220, "leisure_capacity": 180, "revenue_per_visitor": 19, "attractiveness": 5, "satisfaction": 3},
			{"rental_capacity": 400, "leisure_capacity": 340, "revenue_per_visitor": 22, "attractiveness": 10, "satisfaction": 4},
		],
		"explain": "Vestes, masques, skis neufs : on y loue aussi du matériel, et les visiteurs y font leurs achats.",
		"card": "Matériel et vêtements : location et ventes.",
		"levels": ["Vitrine et râtelier de skis neufs.", "Étage, enseigne lumineuse et atelier.", "Grande vitrine vitrée, drapeaux de marques."],
		"color": Color(0.14, 0.45, 0.80), "glyph": "boot",
	},
	APRES_SKI: {
		"name": "Bar après-ski", "short": "Après-ski", "cat": CAT_LEISURE, "article": "le", "feature": "building_apres_ski",
		"size": Vector2(12.0, 12.0),
		"cost": [6000, 9500, 15000],
		"upkeep": [50, 85, 130],
		"effects": [
			{"leisure_capacity": 140, "revenue_per_visitor": 11, "attractiveness": 6, "satisfaction": 3},
			{"leisure_capacity": 300, "revenue_per_visitor": 13, "attractiveness": 10, "satisfaction": 5},
			{"leisure_capacity": 560, "revenue_per_visitor": 15, "attractiveness": 15, "satisfaction": 7},
		],
		"explain": "Chocolat chaud, vin chaud et musique en fin de journée : l'ambiance qui fait revenir les skieurs.",
		"card": "Ambiance de fin de journée : on y dépense.",
		"levels": ["Chalet-bar et tonneaux en terrasse.", "Terrasse à braseros et guirlandes.", "Scène, enceintes et grande terrasse illuminée."],
		"color": Color(0.80, 0.30, 0.18), "glyph": "mug",
	},
	RESIDENCE: {
		"name": "Résidence de tourisme", "short": "Résidence", "cat": CAT_LODGING, "article": "la", "feature": "building_residence",
		"size": Vector2(24.0, 12.0),
		"cost": [12000, 17000, 26000],
		"upkeep": [90, 150, 230],
		"effects": [
			{"beds": 60, "night_price": 32, "attractiveness": 2, "satisfaction": 1},
			{"beds": 110, "night_price": 38, "attractiveness": 4, "satisfaction": 1},
			{"beds": 170, "night_price": 46, "attractiveness": 6, "satisfaction": 2},
		],
		"explain": "Appartements à la semaine pour les familles : beaucoup de lits à prix doux.",
		"card": "Beaucoup de lits à prix doux.",
		"levels": ["Deux étages d'appartements et balcons.", "Troisième étage et local à skis.", "Quatre étages, ascenseur vitré, jardinières."],
		"color": Color(0.55, 0.45, 0.72), "glyph": "bed",
	},
	LUXURY_HOTEL: {
		"name": "Hôtel de luxe", "short": "Luxe", "cat": CAT_LODGING, "article": "l'", "feature": "building_luxury_hotel", "max_floors": 1,
		"size": Vector2(24.0, 24.0),
		"cost": [40000, 56000, 80000],
		"upkeep": [320, 460, 640],
		"effects": [
			{"beds": 60, "night_price": 150, "attractiveness": 14, "satisfaction": 3},
			{"beds": 100, "night_price": 190, "attractiveness": 20, "satisfaction": 5},
			{"beds": 150, "night_price": 240, "attractiveness": 28, "satisfaction": 7},
		],
		"explain": "Un palace de montagne : peu de chambres mais des nuits hors de prix, et une réputation qui attire le monde entier.",
		"card": "Nuits hors de prix, prestige mondial.",
		"levels": ["Deux ailes de pierre et bois, cour d'honneur.", "Tourelle, spa privé fumant.", "Couronne dorée, illuminations et voituriers."],
		"color": Color(0.72, 0.56, 0.20), "glyph": "crown",
	},
	AQUATIC: {
		"name": "Centre aquatique", "short": "Aquatique", "cat": CAT_LEISURE, "article": "le", "feature": "building_aquatic",
		"size": Vector2(24.0, 24.0),
		"cost": [30000, 42000, 60000],
		"upkeep": [240, 340, 480],
		"effects": [
			{"leisure_capacity": 220, "revenue_per_visitor": 14, "attractiveness": 14, "satisfaction": 5},
			{"leisure_capacity": 450, "revenue_per_visitor": 16, "attractiveness": 22, "satisfaction": 7},
			{"leisure_capacity": 800, "revenue_per_visitor": 18, "attractiveness": 32, "satisfaction": 10},
		],
		"explain": "Grande halle vitrée, bassins chauffés et toboggan : le refuge des familles les jours de tempête.",
		"card": "Bassins et toboggan sous verrière.",
		"levels": ["Halle vitrée et bassin chauffé.", "Toboggan et bassin extérieur fumant.", "Deuxième toboggan, lumières et transats."],
		"color": Color(0.16, 0.62, 0.78), "glyph": "wave",
	},
	SHUTTLE: {
		"name": "Gare des navettes", "short": "Navettes", "cat": CAT_SERVICES, "article": "la", "feature": "building_shuttle",
		"size": Vector2(24.0, 12.0),
		"cost": [9000, 14000, 22000],
		"upkeep": [80, 130, 200],
		"effects": [
			{"shuttle": 150, "satisfaction": 1, "attractiveness": 2},
			{"shuttle": 350, "satisfaction": 2, "attractiveness": 3},
			{"shuttle": 700, "satisfaction": 3, "attractiveness": 5},
		],
		"explain": "Des cars amènent les skieurs de la vallée : des visiteurs en plus, sans voiture ni place de parking.",
		"card": "Des visiteurs en car, sans voiture.",
		"levels": ["Abri et deux quais.", "Quatre quais et horloge.", "Grande halle, panneau d'affichage et cars plus fréquents."],
		"color": Color(0.20, 0.52, 0.36), "glyph": "bus",
	},
	FIRST_AID: {
		"name": "Poste de secours", "short": "Secours", "cat": CAT_SERVICES, "article": "le", "feature": "building_first_aid",
		"size": Vector2(12.0, 12.0),
		"cost": [5000, 8000, 12000],
		"upkeep": [60, 100, 150],
		"effects": [
			{"satisfaction": 4, "attractiveness": 2},
			{"satisfaction": 6, "attractiveness": 3},
			{"satisfaction": 8, "attractiveness": 5},
		],
		"explain": "Pisteurs-secouristes et infirmerie au pied des pistes : les familles se sentent en sécurité.",
		"card": "Secouristes : les skieurs se sentent en sécurité.",
		"levels": ["Chalet à croix rouge et traîneau de secours.", "Infirmerie et motoneige.", "Hélisurface et manche à air."],
		"color": Color(0.86, 0.16, 0.18), "glyph": "cross",
	},
	DECOR_TREES: {
		"name": "Sapins décorés", "short": "Sapins", "cat": CAT_DECOR, "article": "les", "pin": false,
		"size": Vector2(6.0, 6.0),
		"cost": [400, 600, 900],
		"upkeep": [5, 8, 12],
		"effects": [
			{"attractiveness": 2},
			{"attractiveness": 3, "satisfaction": 1},
			{"attractiveness": 5, "satisfaction": 1},
		],
		"explain": "Des sapins garnis de boules rouges : un petit coin de fête pour quelques pièces.",
		"card": "Boules rouges et lumières : un air de fête.",
		"levels": ["Un sapin garni de boules.", "Deux sapins et une guirlande.", "Trois sapins, étoile lumineuse."],
		"color": Color(0.36, 0.46, 0.56), "glyph": "bauble",
	},
	DECOR_LAMPS: {
		"name": "Lampadaires et bancs", "short": "Lampadaires", "cat": CAT_DECOR, "article": "les", "pin": false,
		"size": Vector2(6.0, 6.0),
		"cost": [300, 500, 800],
		"upkeep": [4, 6, 10],
		"effects": [
			{"attractiveness": 1, "satisfaction": 1},
			{"attractiveness": 2, "satisfaction": 1},
			{"attractiveness": 3, "satisfaction": 2},
		],
		"explain": "Un banc et des lanternes chaudes le soir : on flâne plus volontiers.",
		"card": "Lanternes et banc : on flâne le soir.",
		"levels": ["Un lampadaire et un banc.", "Deux lampadaires, jardinière.", "Bonhomme de neige et lanternes."],
		"color": Color(0.36, 0.46, 0.56), "glyph": "lamp",
	},
	DECOR_ARCH: {
		"name": "Arche lumineuse", "short": "Arche", "cat": CAT_DECOR, "article": "l'", "pin": false,
		"size": Vector2(6.0, 6.0),
		"cost": [500, 800, 1200],
		"upkeep": [6, 10, 15],
		"effects": [
			{"attractiveness": 2},
			{"attractiveness": 3, "satisfaction": 1},
			{"attractiveness": 5, "satisfaction": 1},
		],
		"explain": "Une arche de bois couverte de guirlandes : l'entrée du village brille la nuit.",
		"card": "Arche de guirlandes : l'entrée brille la nuit.",
		"levels": ["Arche de bois et guirlande.", "Lanternes et sapins de part et d'autre.", "Grande couronne et drapeaux."],
		"color": Color(0.36, 0.46, 0.56), "glyph": "arch",
	},
}



## Types de l'étape 12 (catalogue architectural) ; même format que TYPES.
const TYPES_E12: Dictionary = {
	CHALET_FAMILY: {
		"name": "Chalet familial", "short": "Ch. familial", "cat": CAT_LODGING, "article": "le", "zone": "housing", "custom": "home", "max_floors": 1,
		"size": Vector2(12.0, 12.0),
		"cost": [4500, 7000, 11000],
		"upkeep": [30, 50, 80],
		"effects": [
			{"beds": 14, "night_price": 34, "attractiveness": 2, "satisfaction": 1},
			{"beds": 22, "night_price": 42, "attractiveness": 4, "satisfaction": 2},
			{"beds": 32, "night_price": 55, "attractiveness": 6, "satisfaction": 3},
		],
		"explain": "Grand chalet à deux étages pour les familles : plus de lits qu'un petit chalet, nuits abordables.",
		"card": "Chalet de famille : lits à prix doux.", "role": "loge les familles au calme",
		"levels": ["Deux étages de madriers et balcon.", "Volets peints et grande terrasse.", "Combles aménagés et bain nordique."],
		"color": Color(0.66, 0.46, 0.58), "glyph": "house",
	},
	CHALET_LUXURY: {
		"name": "Chalet de luxe", "short": "Ch. de luxe", "cat": CAT_LODGING, "article": "le", "zone": "housing", "custom": "home", "max_floors": 1,
		"size": Vector2(24.0, 12.0),
		"cost": [16000, 24000, 36000],
		"upkeep": [110, 170, 250],
		"effects": [
			{"beds": 16, "night_price": 140, "attractiveness": 6, "satisfaction": 2},
			{"beds": 24, "night_price": 180, "attractiveness": 10, "satisfaction": 3},
			{"beds": 34, "night_price": 230, "attractiveness": 15, "satisfaction": 5},
		],
		"explain": "Chalet de prestige en pierre et vieux bois, grande baie sur les sommets : peu de lits, des nuits très chères.",
		"card": "Peu de lits, nuits très chères.", "role": "accueille une clientèle aisée au calme",
		"levels": ["Soubassement de pierre et pignon vitré.", "Bain nordique et terrasse chauffée.", "Aile en pierre, illuminations et voiturier."],
		"color": Color(0.74, 0.58, 0.30), "glyph": "crown",
	},
	SECOND_HOME: {
		"name": "Résidence secondaire", "short": "Rés. secondaire", "cat": CAT_LODGING, "article": "la", "zone": "housing", "custom": "home", "max_floors": 1,
		"size": Vector2(12.0, 12.0),
		"cost": [3500, 5500, 8500],
		"upkeep": [15, 25, 40],
		"effects": [
			{"beds": 8, "night_price": 36, "attractiveness": 1},
			{"beds": 12, "night_price": 44, "attractiveness": 2},
			{"beds": 18, "night_price": 56, "attractiveness": 3},
		],
		"explain": "Maison de propriétaires qui la louent quand ils n'y sont pas : peu de lits, mais un village habité toute l'année.",
		"card": "Louée quand les propriétaires sont absents.", "role": "fait vivre le village toute l'année",
		"levels": ["Petite maison jumelée, volets clos.", "Balcon et ski-room.", "Agrandissement et cheminée double."],
		"color": Color(0.62, 0.52, 0.66), "glyph": "house",
	},
	APARTMENTS: {
		"name": "Immeuble", "short": "Immeuble", "cat": CAT_LODGING, "article": "l'", "zone": "housing", "custom": "home", "max_floors": 1,
		"size": Vector2(24.0, 12.0),
		"cost": [10000, 15000, 23000],
		"upkeep": [70, 120, 190],
		"effects": [
			{"beds": 70, "night_price": 26, "attractiveness": 1},
			{"beds": 120, "night_price": 30, "attractiveness": 2, "satisfaction": 1},
			{"beds": 180, "night_price": 36, "attractiveness": 3, "satisfaction": 1},
		],
		"explain": "Immeuble d'appartements à la semaine : beaucoup de lits à petit prix, pour remplir la station.",
		"card": "Beaucoup de lits à petit prix.", "role": "loge beaucoup de vacanciers à petit prix",
		"levels": ["Trois étages crépis et balcons.", "Quatrième étage et parking souterrain.", "Rénovation : bardage bois et ascenseur."],
		"color": Color(0.52, 0.48, 0.70), "glyph": "bed",
	},
	STAFF_HOUSING: {
		"name": "Logements saisonniers", "short": "Saisonniers", "cat": CAT_LODGING, "article": "les", "zone": "housing", "custom": "home", "max_floors": 1,
		"size": Vector2(24.0, 12.0),
		"cost": [6000, 9000, 14000],
		"upkeep": [40, 70, 110],
		"effects": [
			{"satisfaction": 3},
			{"satisfaction": 5, "attractiveness": 1},
			{"satisfaction": 7, "attractiveness": 1},
		],
		"explain": "Loge les saisonniers de la station : un personnel logé sur place est plus disponible, les clients sont mieux servis.",
		"card": "Loge le personnel : meilleur service.", "role": "loge les saisonniers de la station",
		"levels": ["Deux étages de studios.", "Laverie et salle commune.", "Troisième étage et local à vélos."],
		"color": Color(0.48, 0.50, 0.58), "glyph": "bed",
	},
	RESIDENCE_CLUB: {
		"name": "Résidence-club", "short": "Rés.-club", "cat": CAT_LODGING, "article": "la", "zone": "housing", "custom": "home", "max_floors": 1,
		"size": Vector2(24.0, 24.0),
		"cost": [22000, 32000, 46000],
		"upkeep": [160, 240, 340],
		"effects": [
			{"beds": 120, "night_price": 40, "attractiveness": 5, "satisfaction": 2},
			{"beds": 190, "night_price": 48, "attractiveness": 8, "satisfaction": 3},
			{"beds": 270, "night_price": 58, "attractiveness": 12, "satisfaction": 5},
		],
		"explain": "Grande résidence autour d'un patio, avec club enfants et piscine : les familles réservent la semaine.",
		"card": "Familles à la semaine, piscine.", "role": "accueille les familles à la semaine",
		"levels": ["Deux ailes autour d'un patio.", "Piscine chauffée dans le patio.", "Troisième aile et salle de jeux."],
		"color": Color(0.58, 0.46, 0.76), "glyph": "bed",
	},
	HOTEL_BOUTIQUE: {
		"name": "Hôtel de charme", "short": "Charme", "cat": CAT_LODGING, "article": "l'", "zone": "housing", "custom": "home", "max_floors": 2, "stars": [3, 3, 4],
		"size": Vector2(24.0, 12.0),
		"cost": [18000, 26000, 38000],
		"upkeep": [140, 210, 300],
		"effects": [
			{"beds": 40, "night_price": 85, "attractiveness": 6, "satisfaction": 2},
			{"beds": 64, "night_price": 105, "attractiveness": 9, "satisfaction": 3},
			{"beds": 90, "night_price": 130, "attractiveness": 13, "satisfaction": 5},
		],
		"explain": "Petit hôtel savoyard de pierre et de bois : peu de chambres, beaucoup de caractère et une clientèle fidèle.",
		"card": "Petit hôtel de caractère.", "role": "accueille les couples en quête de charme",
		"levels": ["Maison de pierre et balcons sculptés.", "Salon au coin du feu et terrasse.", "Aile de chambres et jardin d'hiver."],
		"color": Color(0.60, 0.36, 0.58), "glyph": "bed",
	},
	HOTEL_LODGE: {
		"name": "Lodge de montagne", "short": "Lodge", "cat": CAT_LODGING, "article": "le", "zone": "housing", "custom": "home", "max_floors": 2, "stars": [3, 4, 4],
		"size": Vector2(24.0, 12.0),
		"cost": [24000, 34000, 50000],
		"upkeep": [180, 260, 370],
		"effects": [
			{"beds": 60, "night_price": 95, "attractiveness": 8, "satisfaction": 2},
			{"beds": 96, "night_price": 120, "attractiveness": 12, "satisfaction": 4},
			{"beds": 140, "night_price": 150, "attractiveness": 17, "satisfaction": 6},
		],
		"explain": "Hôtel contemporain en mélèze et grandes baies, au pied des pistes : skieurs sportifs et nuits bien payées.",
		"card": "Mélèze et grandes baies.", "role": "accueille les skieurs sportifs",
		"levels": ["Volume de mélèze et baies sur les pistes.", "Terrasse panoramique et bar.", "Aile de suites et bassin extérieur."],
		"color": Color(0.40, 0.38, 0.62), "glyph": "bed",
	},
	HOTEL_GRAND: {
		"name": "Grand hôtel", "short": "Grand hôtel", "cat": CAT_LODGING, "article": "le", "zone": "housing", "custom": "home", "max_floors": 1, "stars": [4, 4, 5],
		"size": Vector2(24.0, 24.0),
		"cost": [60000, 85000, 120000],
		"upkeep": [450, 640, 880],
		"effects": [
			{"beds": 200, "night_price": 110, "attractiveness": 18, "satisfaction": 4},
			{"beds": 300, "night_price": 140, "attractiveness": 26, "satisfaction": 6},
			{"beds": 420, "night_price": 175, "attractiveness": 36, "satisfaction": 8},
		],
		"explain": "Le monument de la station : grand corps à tourelles, salons et galeries. Beaucoup de chambres et une renommée qui fait venir le monde.",
		"card": "Le monument de la station.", "role": "fait la renommée de la station",
		"levels": ["Grand corps à deux tourelles.", "Galerie vitrée et salons d'apparat.", "Lucarnes, illuminations et cour d'honneur."],
		"color": Color(0.50, 0.30, 0.70), "glyph": "crown",
	},
	BISTRO: {
		"name": "Bistrot", "short": "Bistrot", "cat": CAT_SERVICES, "article": "le", "zone": "shops", "custom": "terrace",
		"size": Vector2(12.0, 12.0),
		"cost": [4000, 6500, 10000],
		"upkeep": [40, 70, 110],
		"effects": [
			{"food_capacity": 120, "revenue_per_visitor": 14, "satisfaction": 3, "attractiveness": 1},
			{"food_capacity": 260, "revenue_per_visitor": 16, "satisfaction": 5, "attractiveness": 2},
			{"food_capacity": 450, "revenue_per_visitor": 18, "satisfaction": 7, "attractiveness": 3},
		],
		"explain": "Petite salle chaleureuse et plat du jour : nourrit vite les skieurs à prix doux.",
		"card": "Plat du jour à prix doux.", "role": "nourrit vite les skieurs à prix doux",
		"levels": ["Salle au rez-de-chaussée et ardoise.", "Terrasse et étage.", "Véranda et four à bois."],
		"color": Color(0.88, 0.54, 0.20), "glyph": "food",
	},
	GOURMET: {
		"name": "Restaurant gastronomique", "short": "Gastronomique", "cat": CAT_SERVICES, "article": "le", "zone": "shops", "custom": "terrace",
		"size": Vector2(24.0, 12.0),
		"cost": [20000, 30000, 44000],
		"upkeep": [200, 290, 400],
		"effects": [
			{"food_capacity": 80, "revenue_per_visitor": 48, "satisfaction": 4, "attractiveness": 6},
			{"food_capacity": 140, "revenue_per_visitor": 60, "satisfaction": 6, "attractiveness": 10},
			{"food_capacity": 220, "revenue_per_visitor": 75, "satisfaction": 9, "attractiveness": 15},
		],
		"explain": "Une grande table de montagne : peu de couverts, des additions élevées et une réputation qui attire la clientèle aisée.",
		"card": "Grande table : additions élevées.", "role": "régale la clientèle aisée le soir",
		"levels": ["Salle de pierre et cave vitrée.", "Salon privé et terrasse.", "Chef renommé : la table de la vallée."],
		"color": Color(0.80, 0.36, 0.16), "glyph": "food",
	},
	BAR_LOUNGE: {
		"name": "Bar lounge", "short": "Lounge", "cat": CAT_LEISURE, "article": "le", "zone": "shops", "custom": "terrace",
		"size": Vector2(12.0, 12.0),
		"cost": [7000, 11000, 16000],
		"upkeep": [60, 100, 150],
		"effects": [
			{"leisure_capacity": 120, "revenue_per_visitor": 12, "satisfaction": 3, "attractiveness": 4},
			{"leisure_capacity": 240, "revenue_per_visitor": 14, "satisfaction": 4, "attractiveness": 7},
			{"leisure_capacity": 400, "revenue_per_visitor": 16, "satisfaction": 6, "attractiveness": 10},
		],
		"explain": "Bar feutré au coin du feu, ouvert tard : la station vit aussi le soir.",
		"card": "La station vit le soir.", "role": "anime les soirées de la station",
		"levels": ["Salle au coin du feu.", "Terrasse chauffée et musique.", "Toit-terrasse et lumières."],
		"color": Color(0.62, 0.24, 0.38), "glyph": "mug",
	},
	BAKERY: {
		"name": "Boulangerie", "short": "Boulangerie", "cat": CAT_LEISURE, "article": "la", "zone": "shops", "custom": "basic",
		"size": Vector2(12.0, 12.0),
		"cost": [3500, 5500, 8500],
		"upkeep": [30, 50, 80],
		"effects": [
			{"leisure_capacity": 150, "revenue_per_visitor": 6, "satisfaction": 3, "attractiveness": 3},
			{"leisure_capacity": 300, "revenue_per_visitor": 7, "satisfaction": 4, "attractiveness": 6},
			{"leisure_capacity": 500, "revenue_per_visitor": 8, "satisfaction": 5, "attractiveness": 10},
		],
		"explain": "Pain chaud et viennoiseries du matin : les vacanciers adorent, la rue s'anime.",
		"card": "Pain chaud : la rue s'anime.", "role": "anime la rue dès le matin",
		"levels": ["Fournil et vitrine.", "Salon de thé.", "Pâtisserie et terrasse."],
		"color": Color(0.86, 0.66, 0.34), "glyph": "bread",
	},
	BOUTIQUE: {
		"name": "Boutique de luxe", "short": "Luxe", "cat": CAT_LEISURE, "article": "la", "zone": "shops", "custom": "basic",
		"size": Vector2(12.0, 12.0),
		"cost": [12000, 18000, 26000],
		"upkeep": [90, 140, 200],
		"effects": [
			{"leisure_capacity": 60, "revenue_per_visitor": 45, "satisfaction": 1, "attractiveness": 5},
			{"leisure_capacity": 120, "revenue_per_visitor": 55, "satisfaction": 2, "attractiveness": 8},
			{"leisure_capacity": 200, "revenue_per_visitor": 70, "satisfaction": 3, "attractiveness": 12},
		],
		"explain": "Mode et joaillerie de montagne : peu de clients, mais de gros paniers.",
		"card": "Peu de clients, gros paniers.", "role": "fait dépenser la clientèle aisée",
		"levels": ["Vitrine éclairée.", "Deux vitrines et enseigne dorée.", "Salon privé et voiturier."],
		"color": Color(0.74, 0.56, 0.24), "glyph": "bag",
	},
	GROCERY: {
		"name": "Supérette", "short": "Supérette", "cat": CAT_LEISURE, "article": "la", "zone": "shops", "custom": "basic",
		"size": Vector2(12.0, 12.0),
		"cost": [5000, 8000, 12000],
		"upkeep": [40, 70, 100],
		"effects": [
			{"leisure_capacity": 200, "revenue_per_visitor": 9, "satisfaction": 4, "attractiveness": 3},
			{"leisure_capacity": 400, "revenue_per_visitor": 10, "satisfaction": 6, "attractiveness": 6},
			{"leisure_capacity": 700, "revenue_per_visitor": 11, "satisfaction": 8, "attractiveness": 10},
		],
		"explain": "Courses du séjour à deux pas des appartements : indispensable aux familles en location.",
		"card": "Les courses du séjour.", "role": "dépanne les familles en location",
		"levels": ["Petite épicerie.", "Rayon frais et livraison.", "Grand magasin et produits du pays."],
		"color": Color(0.40, 0.62, 0.36), "glyph": "bag",
	},
	KIDS_CLUB: {
		"name": "Club enfants", "short": "Club enfants", "cat": CAT_SERVICES, "article": "le", "zone": "shops", "custom": "basic",
		"size": Vector2(24.0, 12.0),
		"cost": [6000, 9500, 15000],
		"upkeep": [60, 100, 160],
		"effects": [
			{"school_capacity": 50, "revenue_per_visitor": 28, "attractiveness": 4, "satisfaction": 3},
			{"school_capacity": 120, "revenue_per_visitor": 30, "attractiveness": 7, "satisfaction": 5},
			{"school_capacity": 220, "revenue_per_visitor": 33, "attractiveness": 10, "satisfaction": 7},
		],
		"explain": "Jardin des neiges et garderie : les parents skient tranquilles, les enfants apprennent en jouant.",
		"card": "Garderie et jardin des neiges.", "role": "garde et forme les enfants",
		"levels": ["Salle colorée et jardin clôturé.", "Tapis roulant et mascotte.", "Deuxième jardin et salle de sieste."],
		"color": Color(0.96, 0.62, 0.18), "glyph": "star",
	},
	GUIDES_OFFICE: {
		"name": "Bureau des guides", "short": "Guides", "cat": CAT_SERVICES, "article": "le", "zone": "shops", "custom": "basic",
		"size": Vector2(12.0, 12.0),
		"cost": [5000, 8000, 12000],
		"upkeep": [50, 80, 120],
		"effects": [
			{"school_capacity": 15, "revenue_per_visitor": 80, "attractiveness": 3, "satisfaction": 1},
			{"school_capacity": 35, "revenue_per_visitor": 90, "attractiveness": 5, "satisfaction": 2},
			{"school_capacity": 60, "revenue_per_visitor": 100, "attractiveness": 8, "satisfaction": 3},
		],
		"explain": "Guides de haute montagne : hors-piste encadré et randonnée, peu de clients mais bien payés.",
		"card": "Hors-piste encadré, bien payé.", "role": "emmène les skieurs hors des pistes",
		"levels": ["Petit bureau et tableau des sorties.", "Salle de matériel et cartes.", "Mur d'escalade et héliski."],
		"color": Color(0.30, 0.50, 0.62), "glyph": "peak",
	},
	SPORTS_CENTER: {
		"name": "Centre sportif", "short": "Sport", "cat": CAT_LEISURE, "article": "le", "zone": "activities", "custom": "basic",
		"size": Vector2(24.0, 24.0),
		"cost": [20000, 30000, 44000],
		"upkeep": [160, 240, 340],
		"effects": [
			{"leisure_capacity": 200, "revenue_per_visitor": 10, "attractiveness": 8, "satisfaction": 4},
			{"leisure_capacity": 400, "revenue_per_visitor": 12, "attractiveness": 13, "satisfaction": 6},
			{"leisure_capacity": 700, "revenue_per_visitor": 14, "attractiveness": 19, "satisfaction": 8},
		],
		"explain": "Grande halle : escalade, salle de sport, courts couverts. Les jours de mauvais temps, tout le monde y va.",
		"card": "Halle de sport par mauvais temps.", "role": "occupe les sportifs par mauvais temps",
		"levels": ["Halle en bois lamellé.", "Mur d'escalade et courts.", "Salle de fitness vitrée."],
		"color": Color(0.24, 0.56, 0.46), "glyph": "dumbbell",
	},
	POOL: {
		"name": "Piscine", "short": "Piscine", "cat": CAT_LEISURE, "article": "la", "zone": "activities", "custom": "basic",
		"size": Vector2(24.0, 12.0),
		"cost": [14000, 21000, 30000],
		"upkeep": [130, 190, 270],
		"effects": [
			{"leisure_capacity": 150, "revenue_per_visitor": 9, "attractiveness": 6, "satisfaction": 3},
			{"leisure_capacity": 300, "revenue_per_visitor": 10, "attractiveness": 10, "satisfaction": 5},
			{"leisure_capacity": 500, "revenue_per_visitor": 12, "attractiveness": 14, "satisfaction": 7},
		],
		"explain": "Bassin extérieur chauffé face aux pistes : on y nage dans la vapeur, sous la neige.",
		"card": "Bassin chauffé sous la neige.", "role": "détend les skieurs dans l'eau chaude",
		"levels": ["Bassin chauffé et vestiaires.", "Plages en bois et transats.", "Bassin de nage et lumières."],
		"color": Color(0.14, 0.58, 0.74), "glyph": "wave",
	},
	ICE_RINK: {
		"name": "Patinoire couverte", "short": "Pat. couverte", "cat": CAT_LEISURE, "article": "la", "zone": "activities", "custom": "basic",
		"size": Vector2(24.0, 24.0),
		"cost": [24000, 34000, 48000],
		"upkeep": [200, 280, 380],
		"effects": [
			{"leisure_capacity": 250, "revenue_per_visitor": 9, "attractiveness": 9, "satisfaction": 3},
			{"leisure_capacity": 450, "revenue_per_visitor": 10, "attractiveness": 14, "satisfaction": 5},
			{"leisure_capacity": 750, "revenue_per_visitor": 12, "attractiveness": 20, "satisfaction": 7},
		],
		"explain": "Grande halle de glace : patin libre, hockey et galas, par tous les temps.",
		"card": "Patin et hockey par tous les temps.", "role": "occupe les familles par tous les temps",
		"levels": ["Halle en bois et gradins.", "Club de hockey et buvette.", "Galas et grand éclairage."],
		"color": Color(0.44, 0.70, 0.86), "glyph": "skate",
	},
	BUS_STATION: {
		"name": "Gare routière", "short": "Gare routière", "cat": CAT_CIVIC, "article": "la", "zone": "parking", "custom": "basic",
		"size": Vector2(24.0, 12.0),
		"cost": [12000, 18000, 27000],
		"upkeep": [100, 160, 240],
		"effects": [
			{"shuttle": 250, "attractiveness": 2, "satisfaction": 1},
			{"shuttle": 500, "attractiveness": 4, "satisfaction": 2},
			{"shuttle": 900, "attractiveness": 6, "satisfaction": 4},
		],
		"explain": "Les cars de la vallée et des aéroports arrivent ici : beaucoup de visiteurs, sans voiture.",
		"card": "Cars de la vallée et des aéroports.", "role": "amène les visiteurs en car",
		"levels": ["Halle et trois quais.", "Salle d'attente chauffée.", "Grands quais et liaisons aéroport."],
		"color": Color(0.18, 0.48, 0.40), "glyph": "bus",
	},
	PARKING_COVERED: {
		"name": "Parking couvert", "short": "Parking couvert", "cat": CAT_CIVIC, "article": "le", "zone": "parking",
		"size": Vector2(24.0, 24.0),
		"cost": [15000, 24000, 36000],
		"upkeep": [90, 150, 230],
		"effects": [
			{"parking": 180, "satisfaction": 2},
			{"parking": 320, "satisfaction": 3, "attractiveness": 1},
			{"parking": 480, "satisfaction": 4, "attractiveness": 2},
		],
		"explain": "Parking à étages, à l'abri de la neige : beaucoup de places sur une petite surface.",
		"card": "Beaucoup de places à l'abri.", "role": "gare beaucoup de voitures à l'abri",
		"levels": ["Deux niveaux couverts.", "Troisième niveau et ascenseur.", "Toit végétalisé et bornes de recharge."],
		"color": Color(0.20, 0.38, 0.74), "glyph": "parking",
	},
	TOWN_HALL: {
		"name": "Mairie", "short": "Mairie", "cat": CAT_CIVIC, "article": "la", "zone": "shops", "custom": "basic",
		"size": Vector2(24.0, 12.0),
		"cost": [15000, 22000, 32000],
		"upkeep": [120, 180, 260],
		"effects": [
			{"attractiveness": 5, "satisfaction": 4},
			{"attractiveness": 8, "satisfaction": 6},
			{"attractiveness": 12, "satisfaction": 8},
		],
		"explain": "La maison commune : état civil, office du tourisme, fêtes du village. Le cœur de la vie locale.",
		"card": "Le cœur de la vie locale.", "role": "administre la commune et accueille les visiteurs",
		"levels": ["Bâtisse de pierre et horloge.", "Office du tourisme et drapeaux.", "Clocheton et grande place."],
		"color": Color(0.30, 0.36, 0.58), "glyph": "hall",
	},
	POLICE: {
		"name": "Gendarmerie", "short": "Gendarmerie", "cat": CAT_CIVIC, "article": "la", "zone": "shops", "custom": "basic",
		"size": Vector2(12.0, 12.0),
		"cost": [8000, 12000, 18000],
		"upkeep": [80, 120, 180],
		"effects": [
			{"satisfaction": 3, "attractiveness": 1},
			{"satisfaction": 5, "attractiveness": 2},
			{"satisfaction": 7, "attractiveness": 3},
		],
		"explain": "Gendarmes de montagne : sécurité au village et secours en haute montagne.",
		"card": "Sécurité au village.", "role": "veille sur la sécurité du village",
		"levels": ["Brigade et véhicule.", "Peloton de montagne.", "Hélisurface et chiens d'avalanche."],
		"color": Color(0.18, 0.26, 0.50), "glyph": "shield",
	},
	MEDICAL: {
		"name": "Centre médical", "short": "Médical", "cat": CAT_CIVIC, "article": "le", "zone": "shops", "custom": "basic",
		"size": Vector2(12.0, 12.0),
		"cost": [9000, 14000, 20000],
		"upkeep": [90, 140, 200],
		"effects": [
			{"satisfaction": 4, "attractiveness": 2},
			{"satisfaction": 6, "attractiveness": 3},
			{"satisfaction": 9, "attractiveness": 5},
		],
		"explain": "Médecins et radiologie au village : les blessés sont soignés sur place, les familles rassurées.",
		"card": "Médecins et radiologie.", "role": "soigne les blessés sur place",
		"levels": ["Cabinet de médecins.", "Radiologie et kinés.", "Petite clinique et ambulance."],
		"color": Color(0.20, 0.60, 0.56), "glyph": "cross",
	},
	SNOW_CLEARING: {
		"name": "Centre de déneigement", "short": "Déneigement", "cat": CAT_CIVIC, "article": "le", "zone": "parking", "custom": "basic",
		"size": Vector2(24.0, 12.0),
		"cost": [9000, 14000, 21000],
		"upkeep": [80, 130, 200],
		"effects": [
			{"satisfaction": 3, "attractiveness": 1},
			{"satisfaction": 5, "attractiveness": 2},
			{"satisfaction": 7, "attractiveness": 3},
		],
		"explain": "Chasse-neige et saleuses : routes et parkings dégagés chaque matin, même après une grosse chute.",
		"card": "Routes dégagées chaque matin.", "role": "dégage routes et parkings",
		"levels": ["Hangar et chasse-neige.", "Saleuse et dépôt de sel.", "Fraiseuse et deuxième équipe."],
		"color": Color(0.90, 0.56, 0.12), "glyph": "plough",
	},
	WAREHOUSE: {
		"name": "Plateforme logistique", "short": "Logistique", "cat": CAT_CIVIC, "article": "la", "zone": "parking", "custom": "basic",
		"size": Vector2(24.0, 12.0),
		"cost": [7000, 11000, 16000],
		"upkeep": [50, 80, 120],
		"effects": [
			{"satisfaction": 2},
			{"satisfaction": 3, "attractiveness": 1},
			{"satisfaction": 5, "attractiveness": 2},
		],
		"explain": "Entrepôt et quais de livraison : restaurants et boutiques sont livrés sans encombrer les rues.",
		"card": "Livraisons sans encombrer les rues.", "role": "livre commerces et restaurants",
		"levels": ["Hangar et deux quais.", "Chambre froide et camions.", "Quatre quais et navettes électriques."],
		"color": Color(0.52, 0.46, 0.40), "glyph": "crate",
	},
}

## Étape 14 (lot W) : établissements d'enseigne (ChainNetwork), posés par le panneau « Enseignes », jamais par
## le sélecteur (absents de ORDER). Building.custom : "chain_outlet" (id de l'établissement), "chain_color"
## (couleur de l'enseigne, html), "chain_standing" (0..2 : modèle plus riche). Les recettes sont celles de
## l'enseigne (ChainNetwork.simulate_day) : aucun revenu de station ici, pour ne pas compter deux fois.
const CHAIN_TEAROOM: String = "chain_tearoom"
const CHAIN_RESTAURANT: String = "chain_restaurant"
const TYPES_CHAIN: Dictionary = {
	CHAIN_TEAROOM: {
		"name": "Salon de thé", "short": "Salon de thé", "cat": "chain", "article": "le",
		"size": Vector2(12.0, 12.0), "cost": [0], "upkeep": [0],
		"effects": [{"attractiveness": 3, "satisfaction": 2}],
		"explain": "Salon de thé de ton enseigne : chocolat chaud et pâtisseries après le ski.",
		"card": "Établissement de ton enseigne.", "levels": ["Salon de thé d'enseigne."],
		"color": Color(0.80, 0.30, 0.18), "glyph": "mug",
	},
	CHAIN_RESTAURANT: {
		"name": "Restaurant d'enseigne", "short": "Restaurant", "cat": "chain", "article": "le",
		"size": Vector2(24.0, 12.0), "cost": [0], "upkeep": [0],
		"effects": [{"attractiveness": 4, "satisfaction": 3}],
		"explain": "Restaurant de ton enseigne : déjeuner au pied des pistes et dîner le soir.",
		"card": "Établissement de ton enseigne.", "levels": ["Restaurant d'enseigne."],
		"color": Color(0.90, 0.47, 0.13), "glyph": "food",
	},
}


static func has_type(type_id: String) -> bool:
	return TYPES.has(type_id) or TYPES_E12.has(type_id) or TYPES_CHAIN.has(type_id)


static func spec(type_id: String) -> Dictionary:
	return TYPES.get(type_id, TYPES_E12.get(type_id, TYPES_CHAIN.get(type_id, {})))


static func is_chain(type_id: String) -> bool:
	return TYPES_CHAIN.has(type_id)


## Hôtel géré (étoiles, équipements, personnel : Hospitality).
static func is_hotel(type_id: String) -> bool:
	return type_id in HOTEL_TYPES


## Famille de personnalisation (BuildingStyle.KIND_*) : selon le modèle 3D du type.
static func custom_kind(type_id: String) -> String:
	var sp: Dictionary = spec(type_id)
	if sp.has("custom"):
		return str(sp["custom"])
	return str(CUSTOM_KINDS.get(type_id, BuildingStyle.KIND_NONE))


const CUSTOM_KINDS: Dictionary = {
	TICKETS: "basic", RENTAL: "basic", RESTAURANT: "terrace", SCHOOL: "basic", HOTEL: "home", CHALET: "home",
	ALTITUDE_RESTAURANT: "terrace", SPORT_SHOP: "basic", APRES_SKI: "terrace", RESIDENCE: "home",
	LUXURY_HOTEL: "home", SHUTTLE: "basic", FIRST_AID: "basic", SHOPS: "basic", SPA: "basic",
}


## Quartier conseillé d'un type de l'étape 12 ("" si inconnu) : VillageZones s'en sert par défaut.
static func zone_hint(type_id: String) -> String:
	return str(spec(type_id).get("zone", ""))


## Rôle en une ligne d'un type de l'étape 12 (VillageZones.role_line par défaut).
static func role_hint(type_id: String) -> String:
	return str(spec(type_id).get("role", "embellit le village"))


## Étoiles par défaut d'un hôtel à un niveau (sans choix du joueur).
static func default_stars(type_id: String, level: int) -> int:
	var st: Array = spec(type_id).get("stars", [])
	if not st.is_empty():
		return int(st[clampi(level, 1, st.size()) - 1])
	if type_id == LUXURY_HOTEL:
		return clampi(level + 2, 1, 5)
	if type_id == HOTEL:
		return clampi(level, 1, 5)
	return 0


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


## Catégorie du type (voir CATEGORIES).
static func category_of(type_id: String) -> String:
	return str(spec(type_id).get("cat", CAT_SERVICES))


## Types d'une catégorie, dans l'ordre ORDER.
static func types_in(cat: String) -> Array[String]:
	var out: Array[String] = []
	for t: String in ORDER:
		if category_of(t) == cat:
			out.append(t)
	return out


## Nom de la catégorie affiché à l'écran.
static func category_name(cat: String) -> String:
	for c: Array in CATEGORIES:
		if str(c[0]) == cat:
			return str(c[1])
	return cat


## Fonctionnalité de progression qui déverrouille le type ("" = libre).
static func lock_feature(type_id: String) -> String:
	return str(spec(type_id).get("feature", ""))


## Emplacement particulier du type ("" = village, SITE_SUMMIT = près d'une gare d'arrivée).
static func site_of(type_id: String) -> String:
	return str(spec(type_id).get("site", ""))


## Repère lointain affiché (faux pour le petit décor).
static func has_pin(type_id: String) -> bool:
	return bool(spec(type_id).get("pin", true))


## « la Patinoire », « l'Hôtel », « les Boutiques »…
static func with_article(type_id: String) -> String:
	var a: String = str(spec(type_id).get("article", "le"))
	var n: String = display_name(type_id)
	return a + n if a.ends_with("'") else a + " " + n


## Phrase courte de carte (sélecteur), sinon l'explication.
static func card_text(type_id: String) -> String:
	return str(spec(type_id).get("card", explain(type_id)))


static func explain(type_id: String) -> String:
	return str(spec(type_id).get("explain", ""))


## Ce que le niveau `level` apporte à l'écran (phrase courte).
static func level_text(type_id: String, level: int) -> String:
	var l: Array = spec(type_id).get("levels", [])
	if l.is_empty():
		return ""
	return str(l[clampi(level, 1, l.size()) - 1])
