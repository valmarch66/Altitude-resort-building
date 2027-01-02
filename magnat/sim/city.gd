class_name City
extends RefCounted
## Ville du mode « Hameau » : grille de parcelles de 24 m sur le fond de vallée, routes tracées par le joueur
## (segments entre les coins des parcelles), zonage, propriétaires, chantiers, demande et croissance.
## Simulation pure : aucun nœud, aléatoire via le SimRng de la partie. Tout est sérialisé (to_dict / from_dict).
## Un bâtiment terminé est un Building + des Lot du système existant (location, revente, travaux).

const CELL: float = 24.0
const X0: float = -312.0
const Z0: float = -216.0
const NX: int = 26   ## parcelles en x
const NZ: int = 25   ## parcelles en z
const ROAD_COST: int = 2500          ## par tronçon de 24 m
const DOWN_PCT: float = 0.15         ## apport exigé sur un chantier, le reste financé par la banque à la livraison
const GROWTH_EVERY: int = 6          ## jours entre deux décisions des promoteurs

# Zones
const Z_NONE: int = 0
const Z_RES: int = 1
const Z_COM: int = 2
const Z_TOUR: int = 3
const Z_ART: int = 4
const Z_NATURE: int = 5
const ZONE_NAMES: Array[String] = ["Sans zone", "Résidentiel", "Commerce", "Tourisme", "Artisanat", "Nature"]
const ZONE_PRICE: Array[float] = [1.0, 1.1, 1.25, 1.3, 0.9, 0.75]

# Propriétaires de parcelles (mêmes codes que Lot.owner, plus la commune).
const COMMUNE: int = -2
const PRIVATE: int = -1
const PLAYER: int = 0

# Éléments posés sur une parcelle sans bâtiment
const F_NONE: int = 0
const F_PLACE: int = 1
const F_CHAPEL: int = 2
const F_LIFT: int = 3
const F_CIVIC: int = 4   ## équipement public (le détail est dans `civic`)
const F_RAIL: int = 5    ## voie ferrée ou gare (le détail est dans `rail`)

# Ronds-points et chemin de fer
const ROUND_COST: int = 15000
const ROUND_BONUS: float = 0.04        ## parcelles qui touchent un rond-point : circulation apaisée
const RAIL_BASE: int = 380000          ## gare, signalisation et rame
const RAIL_COST: int = 12000           ## par parcelle traversée
const RAIL_MONTH: int = 5200
const RAIL_DAYS: int = 60
const RAIL_RADIUS: float = 110.0
const RAIL_BONUS: float = 0.10
const RAIL_FARE: float = 6.5

## Remontée du hameau (gare aval, gare amont).
const LIFT_BOTTOM: Vector2 = Vector2(48.0, -200.0)
const LIFT_TOP: Vector2 = Vector2(22.0, -440.0)
## Territoire en cours de lecture (Region.PLACES) : relief, lac et remontée d'origine en dépendent. Posé par la partie qui s'exécute.
static var place: int = 0
const LIFTS: Array[Array] = [[LIFT_BOTTOM, LIFT_TOP], [Vector2(96.0, -200.0), Vector2(128.0, -470.0)], [Vector2(-96.0, -200.0), Vector2(-128.0, -440.0)],
	[Vector2(-24.0, -200.0), Vector2(-52.0, -420.0)], [Vector2(72.0, -200.0), Vector2(98.0, -430.0)], [Vector2(0.0, -200.0), Vector2(-34.0, -480.0)]]
## Lac de chaque territoire : centre x, centre z, demi-largeur, demi-profondeur.
const LAKES: Array[Vector4] = [Vector4(-40.0, 462.0, 96.0, 44.0), Vector4(-120.0, 470.0, 84.0, 46.0), Vector4(-30.0, 236.0, 205.0, 98.0),
	Vector4(60.0, 466.0, 70.0, 42.0), Vector4(-70.0, 458.0, 120.0, 44.0), Vector4(30.0, 460.0, 88.0, 42.0)]
## Centre du hameau (la chapelle).
const CENTER: Vector2 = Vector2(12.0, -12.0)

## Rangs de la ville : population ET équipements exigés.
const TIERS: Array[Dictionary] = [
	{"name": "Hameau", "pop": 0, "need": []},
	{"name": "Village", "pop": 80, "need": ["mairie"]},
	{"name": "Commune", "pop": 220, "need": ["ecole", "medical"]},
	{"name": "Station", "pop": 400, "need": ["tourisme", "gare"]},
]

## Catalogue de construction. cost : coût du chantier (€), la valeur livrée vaut 1,3 à 1,8 fois ce coût, avant terrain, agence et impôt ;
## rent : loyer mensuel prudent retenu par la banque ; days : durée ; prog : gabarit du chantier au rendu.
const ITEMS: Array[Dictionary] = [
	{"id": "chalet", "cat": "logement", "name": "Chalet", "short": "Chalet", "kind": "chalet", "floors": 2, "w": 12.0, "d": 12.0, "cost": 480000, "rent": 4500, "days": 40,
		"prog": "chalet", "zone": Z_RES, "blurb": "Chalet familial bois et pierre, se loue à la semaine l'hiver."},
	{"id": "chalet_luxe", "cat": "logement", "name": "Chalet de prestige", "short": "Prestige", "kind": "chalet_luxe", "floors": 3, "w": 15.0, "d": 15.0, "cost": 1900000, "rent": 14000, "days": 60,
		"prog": "chalet_luxe", "zone": Z_RES, "tier": 1, "blurb": "250 m² de vieux bois et de pierre pour une clientèle aisée."},
	{"id": "immeuble", "cat": "logement", "name": "Petit immeuble", "short": "Immeuble", "kind": "immeuble", "floors": 3, "w": 18.0, "d": 12.0, "cost": 1200000, "rent": 8800, "days": 50,
		"prog": "saisonniers", "zone": Z_RES, "blurb": "Un local au rez-de-chaussée et quatre appartements."},
	{"id": "residence", "cat": "logement", "name": "Résidence", "short": "Résidence", "kind": "residence", "floors": 4, "w": 21.0, "d": 14.0, "cost": 2300000, "rent": 18500, "days": 55,
		"prog": "collectif", "zone": Z_TOUR, "blurb": "Grands appartements et penthouse, clientèle touristique."},
	{"id": "hotel", "cat": "logement", "name": "Hôtel", "short": "Hôtel", "kind": "hotel", "floors": 4, "w": 21.0, "d": 15.0, "cost": 4200000, "rent": 30000, "days": 60,
		"prog": "collectif", "zone": Z_TOUR, "blurb": "Quarante chambres : beaucoup de touristes et d'emplois."},
	{"id": "commerce", "cat": "commerce", "name": "Commerce", "short": "Commerce", "kind": "immeuble", "floors": 1, "w": 15.0, "d": 11.0, "cost": 440000, "rent": 3000, "days": 35,
		"prog": "chalet", "zone": Z_COM, "blurb": "Un local de plain-pied : boulangerie, bar, boutique..."},
	{"id": "garage", "cat": "commerce", "name": "Garages", "short": "Garages", "kind": "garages", "floors": 1, "w": 20.0, "d": 7.0, "cost": 130000, "rent": 860, "days": 30,
		"prog": "chalet", "zone": Z_ART, "blurb": "Cinq boxes fermés, petits loyers réguliers."},
	{"id": "parking", "cat": "transport", "name": "Parking", "short": "Parking", "kind": "parking", "floors": 1, "w": 20.0, "d": 16.0, "cost": 140000, "rent": 780, "days": 35,
		"prog": "chalet", "zone": Z_ART, "blurb": "Dix places couvertes louées à l'année."},
	{"id": "place", "cat": "loisirs", "name": "Place publique", "short": "Place", "kind": "place", "floors": 0, "w": 22.0, "d": 22.0, "cost": 45000, "days": 20,
		"prog": "", "zone": Z_NONE, "blurb": "Fontaine, bancs et sapin décoré : le quartier gagne en attrait."},
]

## Catégories du catalogue « Bâtir » (clé, libellé).
const CATS: Array[Array] = [["logement", "Logement", "Logement"], ["commerce", "Commerce", "Commerce"],
	["public", "Services publics", "Services"], ["transport", "Transports", "Transports"], ["loisirs", "Loisirs", "Loisirs"], ["charme", "Charme et détente", "Charme"], ["entreprise", "Entreprises", "Métiers"]]

## Équipements publics : vous les financez (coût payé au lancement), la commune vous reverse une part de la taxe
## foncière et des subventions, vous payez l'entretien chaque mois. radius : rayon d'effet en mètres (0 = toute la
## ville) ; value : bonus de valeur des biens et du foncier dans le rayon ; res/com/tour : demande ; attract : attractivité.
const CIVIC: Array[Dictionary] = [
	{"id": "mairie", "name": "Mairie", "short": "Mairie", "kind": "civic", "cat": "public", "cost": 180000, "days": 55, "upkeep": 600,
		"radius": 0.0, "value": 0.03, "res": 0.10, "com": 0.0, "tour": 0.0, "attract": 3.0, "w": 20.0, "d": 14.0, "unique": true,
		"blurb": "Horloge, drapeau et salle du conseil.", "effect": "Rang Village, permis des résidences et hôtels, part de la taxe foncière et subventions."},
	{"id": "ecole", "name": "École", "short": "École", "kind": "civic", "cat": "public", "cost": 260000, "days": 50, "upkeep": 800,
		"radius": 110.0, "value": 0.07, "res": 0.25, "com": 0.0, "tour": 0.0, "attract": 1.0, "w": 22.0, "d": 18.0, "unique": false,
		"blurb": "Deux classes et une cour de récréation.", "effect": "Les familles s'installent : forte demande de logements, +7 % de valeur autour."},
	{"id": "poste", "name": "Bureau de poste", "short": "Poste", "kind": "civic", "cat": "public", "cost": 110000, "days": 35, "upkeep": 250,
		"radius": 100.0, "value": 0.03, "res": 0.06, "com": 0.12, "tour": 0.0, "attract": 0.5, "w": 14.0, "d": 11.0, "unique": false,
		"blurb": "Guichet, boîte aux lettres et colis.", "effect": "Habitants et commerces mieux servis, +3 % de valeur autour."},
	{"id": "medical", "name": "Centre médical", "short": "Médical", "kind": "civic", "cat": "public", "cost": 240000, "days": 50, "upkeep": 700,
		"radius": 140.0, "value": 0.05, "res": 0.15, "com": 0.0, "tour": 0.06, "attract": 1.5, "w": 18.0, "d": 13.0, "unique": false,
		"blurb": "Médecins, kiné et pharmacie de garde.", "effect": "Rassure familles et vacanciers, +5 % de valeur autour."},
	{"id": "pompiers", "name": "Caserne de pompiers", "short": "Pompiers", "kind": "civic", "cat": "public", "cost": 230000, "days": 45, "upkeep": 650,
		"radius": 160.0, "value": 0.04, "res": 0.06, "com": 0.0, "tour": 0.04, "attract": 1.0, "w": 20.0, "d": 14.0, "unique": true,
		"blurb": "Trois remises, tour de séchage et camion rouge.", "effect": "Sécurité incendie : autorise les hôtels, +4 % de valeur autour."},
	{"id": "dechets", "name": "Déchetterie", "short": "Déchets", "kind": "civic", "cat": "public", "cost": 100000, "days": 35, "upkeep": 300,
		"radius": 0.0, "value": 0.0, "res": 0.0, "com": 0.0, "tour": 0.0, "attract": 0.0, "w": 20.0, "d": 18.0, "unique": true,
		"blurb": "Bennes de tri et local du gardien.", "effect": "Indispensable au-delà de 120 habitants. Mais -5 % de valeur juste à côté."},
	{"id": "gare", "name": "Gare routière", "short": "Gare", "kind": "civic", "cat": "transport", "cost": 200000, "days": 50, "upkeep": 500,
		"radius": 0.0, "value": 0.0, "res": 0.0, "com": 0.0, "tour": 0.22, "attract": 3.0, "w": 22.0, "d": 16.0, "unique": true,
		"blurb": "Quais abrités et salle d'attente.", "effect": "Cars depuis la vallée : touristes en plus, navettes 50 % plus efficaces."},
	{"id": "tourisme", "name": "Office de tourisme", "short": "Tourisme", "kind": "civic", "cat": "loisirs", "cost": 140000, "days": 40, "upkeep": 350,
		"radius": 0.0, "value": 0.0, "res": 0.0, "com": 0.04, "tour": 0.30, "attract": 4.0, "w": 14.0, "d": 12.0, "unique": true,
		"blurb": "Grande verrière, plans et forfaits.", "effect": "Les touristes affluent : forte demande d'hébergements, attractivité +4."},
	{"id": "parc", "name": "Parc et jardin", "short": "Parc", "kind": "civic", "cat": "loisirs", "cost": 70000, "days": 30, "upkeep": 120,
		"radius": 72.0, "value": 0.08, "res": 0.08, "com": 0.0, "tour": 0.02, "attract": 1.0, "w": 22.0, "d": 22.0, "unique": false,
		"blurb": "Allées, kiosque et étang gelé.", "effect": "+8 % de valeur dans un rayon de 72 m, envie de s'installer."},
	{"id": "fetes", "name": "Salle des fêtes", "short": "Fêtes", "kind": "civic", "cat": "loisirs", "cost": 170000, "days": 45, "upkeep": 400,
		"radius": 110.0, "value": 0.03, "res": 0.0, "com": 0.15, "tour": 0.08, "attract": 2.5, "w": 20.0, "d": 14.0, "unique": true,
		"blurb": "Marchés, bals et soirées raclette.", "effect": "Commerces et touristes en plus, +3 % de valeur autour."},
	{"id": "lavoir", "name": "Placette du lavoir", "short": "Lavoir", "kind": "civic", "cat": "charme", "cost": 55000, "days": 22, "upkeep": 60,
		"radius": 60.0, "value": 0.06, "res": 0.04, "com": 0.00, "tour": 0.02, "attract": 0.8, "w": 22.0, "d": 22.0, "unique": false,
		"blurb": "Vieux lavoir couvert, pavés et traîneau de ferme.", "effect": "+6 % de valeur dans un rayon de 60 m."},
	{"id": "verger", "name": "Verger et ruches", "short": "Verger", "kind": "civic", "cat": "charme", "cost": 60000, "days": 25, "upkeep": 80,
		"radius": 66.0, "value": 0.07, "res": 0.06, "com": 0.00, "tour": 0.00, "attract": 0.8, "w": 22.0, "d": 22.0, "unique": false,
		"blurb": "Pommiers, murets de pierre et ruches colorées.", "effect": "+7 % de valeur dans un rayon de 66 m."},
	{"id": "jeux", "name": "Jardin d'enfants", "short": "Jeux", "kind": "civic", "cat": "charme", "cost": 65000, "days": 22, "upkeep": 90,
		"radius": 72.0, "value": 0.05, "res": 0.12, "com": 0.00, "tour": 0.02, "attract": 0.8, "w": 22.0, "d": 22.0, "unique": false,
		"blurb": "Toboggan, balançoires et butte à luges.", "effect": "Les familles adorent : plus d'habitants, +5 % de valeur à 72 m."},
	{"id": "auguste", "name": "Square des Fondateurs", "short": "Fondateurs", "kind": "civic", "cat": "charme", "cost": 95000, "days": 30, "upkeep": 90,
		"radius": 84.0, "value": 0.07, "res": 0.04, "com": 0.02, "tour": 0.05, "attract": 2.0, "w": 22.0, "d": 22.0, "unique": true,
		"blurb": "Les premiers guides en bronze, skis sur l'épaule.", "effect": "+7 % de valeur à 84 m, et les visiteurs s'y photographient."},
	{"id": "marche", "name": "Place du marché", "short": "Marché", "kind": "civic", "cat": "charme", "cost": 120000, "days": 30, "upkeep": 180,
		"radius": 90.0, "value": 0.06, "res": 0.02, "com": 0.16, "tour": 0.08, "attract": 2.5, "w": 22.0, "d": 22.0, "unique": false,
		"blurb": "Échoppes, grand sapin et guirlandes.", "effect": "Commerces et touristes en plus, +6 % de valeur à 90 m."},
	{"id": "salon", "name": "Salon de plein air", "short": "Salon", "kind": "civic", "cat": "charme", "cost": 130000, "days": 28, "upkeep": 200,
		"radius": 78.0, "value": 0.07, "res": 0.00, "com": 0.06, "tour": 0.12, "attract": 2.0, "w": 22.0, "d": 22.0, "unique": false,
		"blurb": "Foyer, banquettes en laine et parasols au soleil.", "effect": "Les vacanciers restent plus longtemps, +7 % de valeur à 78 m."},
	{"id": "glace", "name": "Patinoire de quartier", "short": "Patinoire", "kind": "civic", "cat": "charme", "cost": 140000, "days": 32, "upkeep": 260,
		"radius": 96.0, "value": 0.06, "res": 0.06, "com": 0.04, "tour": 0.12, "attract": 2.5, "w": 22.0, "d": 22.0, "unique": false,
		"blurb": "Glace naturelle, guirlandes et location de patins.", "effect": "Touristes et familles en plus, +6 % de valeur à 96 m."},
]
## Espaces de charme : ils comptent comme des parcs pour la cote d'un quartier (sim/quarters.gd).
const SPACES: Array[String] = ["lavoir", "verger", "jeux", "auguste", "marche", "salon", "glace"]
const ROAD_STREET: int = 1
const ROAD_AVENUE: int = 2
const AVENUE_COST: int = 6000          ## par tronçon d'avenue (élargir une rue coûte la différence)
const AVENUE_BONUS: float = 0.06       ## valeur des parcelles le long d'une avenue
const STOP_COST: int = 9000            ## abri d'arrêt de navette
const LINE_MONTH: int = 700            ## exploitation d'une ligne par mois (chauffeur, bus)
const STOP_MONTH: int = 150            ## par arrêt et par mois
const FARE: float = 1.8                ## ticket moyen
const STOP_RADIUS: float = 40.0        ## une parcelle à moins de 40 m d'un arrêt est desservie
const STOP_BONUS: float = 0.05
const TAX_RATE: float = 0.0045         ## taxe foncière annuelle (part de la valeur des biens)
const SERVICE_CAP: float = 0.45
## Cofinancement des équipements publics : la commune paie sa part tant que sa caisse le permet, la région subventionne
## selon le type, le reste est à vous (comptant ou emprunt sur 15 ans).
const TREASURY_START: int = 150000
const TREASURY_MAX: int = 600000
const COMMUNE_SHARE: float = 0.30
const REGION_SHARE: Dictionary = {"mairie": 0.25, "ecole": 0.35, "medical": 0.35, "pompiers": 0.35, "dechets": 0.30, "gare": 0.30, "poste": 0.15,
	"tourisme": 0.25, "parc": 0.15, "fetes": 0.20, "rail": 0.40,
	"lavoir": 0.20, "verger": 0.15, "jeux": 0.20, "auguste": 0.20, "marche": 0.15, "salon": 0.10, "glace": 0.15}
const CREDIT_YEARS: int = 15
const CREDIT_DOWN: float = 0.10        ## apport demandé sur votre part quand vous empruntez
const LIVE_BONUS: float = 0.015        ## un quartier habité vaut plus : par bâtiment à moins de 60 m
const LIVE_CAP: float = 0.21

const NAMES: Array[String] = ["les Gentianes", "les Mélèzes", "l'Arolle", "les Clarines", "la Joubarbe", "les Airelles",
	"le Chardon Bleu", "la Gélinotte", "le Lagopède", "les Myosotis", "la Soldanelle", "le Bouquetin", "le Chamois",
	"l'Épilobe", "les Rhododendrons", "la Fontaine", "le Pré Fleuri", "l'Edelweiss", "la Marmotte", "le Vieux Four",
	"les Sorbiers", "le Lys Martagon", "la Grange Haute", "le Torrent", "les Campanules", "le Grand Pré"]
## Personnes par lot habité (capacité d'accueil) et emplois par lot.
const PEOPLE: Dictionary = {"studio": 1.6, "t2": 2.4, "t3": 3.4, "duplex": 4.0, "penthouse": 4.0, "chalet": 4.5,
	"chalet_luxe": 5.0, "ferme": 5.0}
const JOBS: Dictionary = {"commerce": 4.0, "venue": 8.0, "hotel": 22.0, "ferme": 1.5, "garage": 0.3, "parking": 0.2}

## Relief du terrain (fonction hauteur(x, z)), fourni par l'assemblage : la simulation ne dépend pas du rendu.
## Sans relief, la vallée est plate et tout est constructible.
static var relief: Callable = Callable()

var zone: Array[int] = []
var owner: Array[int] = []
var bld: Array[int] = []        ## bâtiment posé sur la parcelle, ou -1
var feature: Array[int] = []    ## place publique, chapelle, téléski
var roads: Dictionary = {}      ## clé de tronçon -> true
var sites: Dictionary = {}      ## id de bâtiment (texte) -> chantier {item, owner, parcel, cost, down}
var buildable: Array[bool] = [] ## recalculé depuis le relief (non sauvegardé)
var pop: int = 0
var tourists: int = 0
var jobs: int = 0
var beds: int = 0
var shops: int = 0
var demand_res: float = 0.0
var demand_com: float = 0.0
var demand_tour: float = 0.0
var tier: int = 0
var cost_index: float = 1.0     ## prix de la construction (1 au hameau, jusqu'à 1,36), suit la population
var growth_cd: int = GROWTH_EVERY
var built_npc: int = 0
var version: int = 0            ## change à chaque modification visible (le rendu se met à jour)
var road_version: int = 0
var civic: Dictionary = {}       ## parcelle (texte) -> équipement {id, left, days, rot} (left > 0 : en chantier)
var raises: Dictionary = {}      ## surélévations en cours : id de bâtiment (texte) -> {left, days, cost}
var rounds: Dictionary = {}      ## ronds-points : nœud (round_key) -> true
var rail: Dictionary = {}        ## ligne de train : {i, j (parcelle de la gare), left, days}, vide sans ligne
var lines: Array[Array] = []     ## lignes de navette : arrêts successifs (nœuds Vector2i)
var applied: Dictionary = {}     ## id bâtiment (texte) -> coefficient de services déjà appliqué à ses lots
var treasury: int = TREASURY_START   ## caisse de la commune : elle cofinance vos équipements publics
var credits: Array[Dictionary] = []  ## emprunts d'infrastructure du joueur : {name, left, rate, monthly}
var land_paid: Dictionary = {}       ## prix payé pour vos terrains : parcelle (texte) -> €
var budget: Dictionary = {}      ## dernier bilan mensuel de la commune (voir month_budget)
var line_version: int = 0
var reserved: Array[int] = []      ## parcelles mises aux enchères par la commune (Empire, non sauvegardé ici)
var build_rebate: float = 0.0      ## remise de vos entreprises sur vos chantiers (Firms.refresh, non sauvegardé)
var pact_rebate: float = 0.0         ## achats groupés avec un concurrent allié (Empire.refresh, non sauvegardé)
var team_rebate: float = 0.0        ## remise de votre architecte (Team.refresh, non sauvegardé)
var team_speed: float = 1.0         ## délai des chantiers avec votre équipe
var night_noise: float = 0.0        ## tapage du casino (Firms.refresh, non sauvegardé)
var group_rebate: float = 0.0       ## remise de la centrale d'achats du groupe (Region.refresh, non sauvegardé)
var site_mult: float = float(Region.PLACES[place]["build"])   ## prix des chantiers sur ce territoire
var sectors: Dictionary = {}        ## secteurs hors grille (sim/sectors.gd), clé optionnelle
var build_speed: float = 1.0       ## délai des chantiers avec votre entreprise de construction
var firm_jobs: float = 0.0         ## emplois des entreprises ouvertes
var domain: SkiDomain = SkiDomain.hameau_start()   ## domaine skiable (sim/ski.gd), clé de sauvegarde `ski`
var people: Population = Population.new()   ## habitants par profil (cycle C, clé optionnelle « people »)


# =============================================================================================
# Grille
# =============================================================================================

static func parcel_count() -> int:
	return NX * NZ


static func pidx(i: int, j: int) -> int:
	return j * NX + i


static func p_i(p: int) -> int:
	return p % NX


static func p_j(p: int) -> int:
	return p / NX


static func center(p: int) -> Vector2:
	return Vector2(X0 + (float(p_i(p)) + 0.5) * CELL, Z0 + (float(p_j(p)) + 0.5) * CELL)


static func node_pos(i: int, j: int) -> Vector2:
	return Vector2(X0 + float(i) * CELL, Z0 + float(j) * CELL)


## Parcelle sous un point du sol, ou -1.
static func parcel_at(x: float, z: float) -> int:
	var i: int = floori((x - X0) / CELL)
	var j: int = floori((z - Z0) / CELL)
	if i < 0 or j < 0 or i >= NX or j >= NZ:
		return -1
	return pidx(i, j)


## Coin de parcelle (nœud de route) le plus proche d'un point, ou (-1, -1) hors de la grille.
static func node_at(x: float, z: float) -> Vector2i:
	var i: int = roundi((x - X0) / CELL)
	var j: int = roundi((z - Z0) / CELL)
	if i < 0 or j < 0 or i > NX or j > NZ:
		return Vector2i(-1, -1)
	return Vector2i(i, j)


## Clé d'un tronçon : depuis le nœud (i, j), vers +x (dir 0) ou vers +z (dir 1).
static func edge_key(i: int, j: int, dir: int) -> int:
	return (j * (NX + 1) + i) * 2 + dir


static func edge_ends(key: int) -> Array[Vector2i]:
	var n: int = key / 2
	var i: int = n % (NX + 1)
	var j: int = n / (NX + 1)
	var a: Vector2i = Vector2i(i, j)
	return [a, a + (Vector2i(1, 0) if key % 2 == 0 else Vector2i(0, 1))]


## Les quatre tronçons qui bordent une parcelle : nord, sud, ouest, est.
static func parcel_edges(p: int) -> Array[int]:
	var i: int = p_i(p)
	var j: int = p_j(p)
	return [edge_key(i, j, 0), edge_key(i, j + 1, 0), edge_key(i, j, 1), edge_key(i + 1, j, 1)]


## Tracé en L d'un nœud à l'autre (d'abord en x, puis en z) : liste des clés de tronçons.
static func road_path(a: Vector2i, b: Vector2i) -> Array[int]:
	var out: Array[int] = []
	var i: int = a.x
	var j: int = a.y
	while i != b.x:
		var s: int = 1 if b.x > i else -1
		out.append(edge_key(mini(i, i + s), j, 0))
		i += s
	while j != b.y:
		var s2: int = 1 if b.y > j else -1
		out.append(edge_key(i, mini(j, j + s2), 1))
		j += s2
	return out


func _init() -> void:
	var n: int = parcel_count()
	zone.resize(n)
	owner.resize(n)
	bld.resize(n)
	feature.resize(n)
	for p: int in n:
		zone[p] = Z_NONE
		owner[p] = COMMUNE
		bld[p] = -1
		feature[p] = F_NONE
	_compute_buildable()


func _compute_buildable() -> void:
	buildable.resize(parcel_count())
	for p: int in parcel_count():
		var c: Vector2 = center(p)
		var ok: bool = true
		var lo: float = INF
		var hi: float = -INF
		for o: Vector2 in [Vector2(-10, -10), Vector2(10, -10), Vector2(-10, 10), Vector2(10, 10)]:
			var h: float = height(c.x + o.x, c.y + o.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		if hi - lo > 6.0:
			ok = false
		if Geometry2D.get_closest_point_to_segment(c, lift_a(), lift_b()).distance_to(c) < 16.0:
			ok = false
		if lake_d(c.x, c.y) < 1.36:
			ok = false
		buildable[p] = ok


static func lift_a() -> Vector2:
	return LIFTS[place][0] as Vector2


static func lift_b() -> Vector2:
	return LIFTS[place][1] as Vector2


## Distance au lac du territoire : moins de 1 dans l'eau, la rive jusqu'à 1,35.
static func lake_d(x: float, z: float) -> float:
	var l: Vector4 = LAKES[place]
	return Vector2((x - l.x) / l.z, (z - l.y) / l.w).length()


static func height(x: float, z: float) -> float:
	return float(relief.call(x, z)) if relief.is_valid() else 0.0


func has_road(key: int) -> bool:
	return roads.has(key)


## Vrai si le point est à moins de `r` mètres de l'axe d'une rue.
func on_road(at: Vector2, r: float) -> bool:
	var fx: float = (at.x - X0) / CELL
	var fz: float = (at.y - Z0) / CELL
	for i: int in [floori(fx), ceili(fx)]:
		if absf(fx - float(i)) * CELL < r and has_road(edge_key(i, floori(fz), 1)):
			return true
	for j: int in [floori(fz), ceili(fz)]:
		if absf(fz - float(j)) * CELL < r and has_road(edge_key(floori(fx), j, 0)):
			return true
	return false


func road_access(p: int) -> bool:
	for k: int in parcel_edges(p):
		if roads.has(k):
			return true
	return false


## Côté de la parcelle tourné vers la route (rotation en degrés pour un bâtiment qui regarde la rue).
func facing(p: int) -> float:
	var e: Array[int] = parcel_edges(p)
	if roads.has(e[1]):
		return 0.0
	if roads.has(e[3]):
		return 90.0
	if roads.has(e[2]):
		return -90.0
	if roads.has(e[0]):
		return 180.0
	return 0.0


## Parcelle voisine utilisable pour un grand programme : sur la même rue, libre, sans route entre les deux.
## Préfère une parcelle déjà au joueur, sinon une parcelle à vendre. {q, rot, owned} ou {}.
func partner(p: int) -> Dictionary:
	if p < 0 or not is_empty(p) or not buildable[p]:
		return {}
	var e: Array[int] = parcel_edges(p)
	var offer: Dictionary = {}
	for side: Array in [[1, 0.0], [3, 90.0], [2, -90.0], [0, 180.0]]:
		if not roads.has(e[int(side[0])]):
			continue
		var along_x: bool = int(side[0]) < 2
		for s: int in [1, -1]:
			var i: int = p_i(p) + (s if along_x else 0)
			var j: int = p_j(p) + (0 if along_x else s)
			if i < 0 or j < 0 or i >= NX or j >= NZ:
				continue
			var q: int = pidx(i, j)
			var shared: int = e[(3 if s > 0 else 2) if along_x else (1 if s > 0 else 0)]
			if roads.has(shared) or not is_empty(q) or not buildable[q] or not roads.has(parcel_edges(q)[int(side[0])]):
				continue
			if owner[q] == PLAYER:
				return {"q": q, "rot": float(side[1]), "owned": true}
			if offer.is_empty() and can_buy(q) == "":
				offer = {"q": q, "rot": float(side[1]), "owned": false}
	return offer


## Milieu du terrain d'un projet : le centre de la parcelle, ou l'entre-deux d'un grand programme.
func site_center(p: int, spec: Dictionary) -> Vector2:
	if bool(spec.get("wide", false)):
		var m: Dictionary = partner(p)
		if not m.is_empty():
			return (center(p) + center(int(m["q"]))) * 0.5
	return center(p)


## Vrai si un même bâtiment occupe les deux côtés de ce tronçon.
func _under_building(k: int) -> bool:
	var n: int = k / 2
	var i: int = n % (NX + 1)
	var j: int = n / (NX + 1)
	var a: Vector2i = Vector2i(i, j - 1) if k % 2 == 0 else Vector2i(i - 1, j)
	if a.x < 0 or a.y < 0 or i >= NX or j >= NZ:
		return false
	var b: int = bld[pidx(a.x, a.y)]
	return b >= 0 and b == bld[pidx(i, j)]


func is_empty(p: int) -> bool:
	return bld[p] < 0 and feature[p] == F_NONE


static func item(id: String) -> Dictionary:
	for it: Dictionary in ITEMS:
		if String(it["id"]) == id:
			return it
	for it2: Dictionary in CIVIC:
		if String(it2["id"]) == id:
			return it2
	if Firms.is_firm(id):
		return Firms.item(id)
	if id == Casino.ID:
		return Casino.ITEM
	if Prestige.is_one(id):
		return Prestige.item(id)
	return ITEMS[0]


## Tout le catalogue d'une catégorie (logements, commerces, services publics, transports, loisirs).
static func items_in(cat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it: Dictionary in ITEMS + CIVIC + Firms.ITEMS + [Casino.ITEM] + Prestige.ITEMS:
		if String(it["cat"]) == cat:
			out.append(it)
	return out


static func is_civic(id: String) -> bool:
	return String(item(id)["kind"]) == "civic"


func tier_name() -> String:
	return String(TIERS[tier]["name"])


func next_tier_pop() -> int:
	return int(TIERS[tier + 1]["pop"]) if tier + 1 < TIERS.size() else 0


## Équipements exigés pour le rang i qui manquent encore (noms lisibles).
func missing_for(i: int) -> Array[String]:
	var out: Array[String] = []
	if i < 0 or i >= TIERS.size():
		return out
	for id: Variant in (TIERS[i]["need"] as Array):
		if not has_civic(String(id)):
			out.append(String(item(String(id))["name"]))
	return out


func tier_reached(i: int) -> bool:
	return pop >= int(TIERS[i]["pop"]) and missing_for(i).is_empty()


static func district_at(c: Vector2) -> String:
	if c.y < -120.0:
		return "front"
	if c.x > 140.0:
		return "adret"
	if c.x < -150.0:
		return "granges"
	if c.y > 150.0:
		return "bois"
	return "centre"


# =============================================================================================
# Foncier
# =============================================================================================

## Prix d'une parcelle (frais compris) : centre, route, remontée, vue, zone, et taille de la ville.
func parcel_price(g: Game, p: int) -> int:
	var c: Vector2 = center(p)
	var d: Dictionary = Catalog.district(district_at(c))
	var v: float = CELL * CELL * 18.0 * float(d["price"]) / 11200.0
	v *= 1.0 + 0.4 * clampf(1.0 - c.distance_to(CENTER) / 380.0, 0.0, 1.0)
	v *= 1.35 if road_access(p) else 0.8
	v *= 1.0 + 0.3 * clampf(1.0 - c.distance_to(lift_a()) / 260.0, 0.0, 1.0)
	v *= 1.0 + clampf(height(c.x, c.y) - height(CENTER.x, CENTER.y), 0.0, 40.0) / 100.0
	v *= ZONE_PRICE[zone[p]]
	# Les places publiques voisines valorisent ; équipements, avenue et navette aussi.
	for q: int in _neighbors(p):
		if feature[q] == F_PLACE:
			v *= 1.08
	v *= uplift(g, p) * g.quarters.lift(district_at(c))
	v *= g.price_factor / 0.45 * float(Region.PLACES[g.place]["land"])
	return int(round(v / 500.0)) * 500


func _neighbors(p: int) -> Array[int]:
	var out: Array[int] = []
	var i: int = p_i(p)
	var j: int = p_j(p)
	for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var a: int = i + o.x
		var b: int = j + o.y
		if a >= 0 and b >= 0 and a < NX and b < NZ:
			out.append(pidx(a, b))
	return out


func can_buy(p: int) -> String:
	if p < 0:
		return "Touchez une parcelle."
	if owner[p] == PLAYER:
		return "Cette parcelle est déjà à vous."
	if owner[p] > 0 and is_empty(p):
		return "Terrain réservé par un concurrent. Station, puis Concurrence, pour le lui racheter."
	if owner[p] != COMMUNE or not is_empty(p):
		return "Cette parcelle n'est pas à vendre."
	if reserved.has(p):
		return "La commune la met aux enchères. Station, puis Empire, pour participer."
	if not buildable[p]:
		return "Terrain trop pentu : la commune ne le vend pas."
	return ""


func buy_parcel(g: Game, p: int) -> String:
	var err: String = can_buy(p)
	if err != "":
		return err
	var price: int = parcel_price(g, p)
	if g.cash < price:
		return "Il vous manque %s." % Catalog.money(price - g.cash)
	g.cash -= price
	g.acc["purchases"] = int(g.acc["purchases"]) + price
	owner[p] = PLAYER
	land_paid[str(p)] = price
	g.flags["city_parcel"] = true
	version += 1
	g.push_news("Parcelle achetée à la commune pour %s." % Catalog.money(price), "good")
	g.changed.emit()
	return ""


## Revente d'un terrain nu à un promoteur, au prix du jour moins 5 % de frais. {price, fee, net, paid}
func land_sale(g: Game, p: int) -> Dictionary:
	var price: int = parcel_price(g, p)
	var fee: int = int(float(price) * 0.05)
	return {"price": price, "fee": fee, "net": price - fee, "paid": int(land_paid.get(str(p), 0))}


func sell_parcel(g: Game, p: int) -> String:
	if p < 0 or owner[p] != PLAYER or not is_empty(p):
		return "Seul un terrain nu à vous peut être revendu."
	var s: Dictionary = land_sale(g, p)
	g.cash += int(s["net"])
	g.acc["sales"] = int(g.acc["sales"]) + int(s["net"])
	owner[p] = COMMUNE
	if zone[p] == Z_NONE:
		zone[p] = Z_RES   # le promoteur qui l'achète y bâtira
	land_paid.erase(str(p))
	version += 1
	var gain: int = int(s["net"]) - int(s["paid"])
	if gain > 0 and int(s["paid"]) > 0:
		g.flags["land_profit"] = true
	g.push_news("Terrain revendu %s%s." % [Catalog.money(int(s["net"])), ", soit %s de plus-value" % Catalog.money(gain) if gain > 0 and int(s["paid"]) > 0 else ""], "good")
	g.changed.emit()
	return ""


# =============================================================================================
# Routes et zonage
# =============================================================================================

## Coût d'un tracé : tronçons neufs, ou élargissement d'une rue existante en avenue (la différence).
func road_cost(path: Array[int], kind: int = ROAD_STREET) -> int:
	var total: int = 0
	for k: int in path:
		var cur: int = road_kind(k)
		if cur >= kind:
			continue
		if kind == ROAD_AVENUE:
			total += AVENUE_COST - (ROAD_COST if cur == ROAD_STREET else 0)
		else:
			total += ROAD_COST
	return total


## 0 : pas de route, 1 : rue, 2 : avenue.
func road_kind(key: int) -> int:
	if not roads.has(key):
		return 0
	return clampi(int(roads[key]), ROAD_STREET, ROAD_AVENUE)


func is_avenue(key: int) -> bool:
	return road_kind(key) == ROAD_AVENUE


func build_road(g: Game, a: Vector2i, b: Vector2i, kind: int = ROAD_STREET) -> String:
	if a.x < 0 or b.x < 0:
		return "Touchez deux points dans la vallée."
	if a == b:
		return "Touchez un second point."
	var path: Array[int] = road_path(a, b)
	var cost: int = road_cost(path, kind)
	if cost == 0:
		return "Cette avenue existe déjà." if kind == ROAD_AVENUE else "Cette route existe déjà."
	for u: int in path:
		if _under_building(u):
			return "Un immeuble occupe ce tracé : contournez-le."
		for wn: Vector2i in edge_ends(u):
			if lake_d(node_pos(wn.x, wn.y).x, node_pos(wn.x, wn.y).y) < 1.18:
				return "Pas de route sur le lac."
	if g.cash < cost:
		return "Il vous manque %s." % Catalog.money(cost - g.cash)
	g.cash -= cost
	g.acc["build"] = int(g.acc["build"]) + cost
	for k: int in path:
		roads[k] = maxi(road_kind(k), kind)
	if kind == ROAD_AVENUE:
		g.flags["city_avenue"] = true
		_apply_services(g)
	road_version += 1
	version += 1
	g.flags["city_road"] = true
	g.changed.emit()
	return ""


static func round_key(n: Vector2i) -> int:
	return n.y * (NX + 1) + n.x


## Rond-point en service : il lui faut encore au moins trois branches.
func is_round(n: Vector2i) -> bool:
	return rounds.has(round_key(n)) and node_edges(n).size() >= 3


func round_error(g: Game, n: Vector2i) -> String:
	if not node_ok(n) or node_edges(n).size() < 3:
		return "Un rond-point se pose sur un carrefour d'au moins trois rues."
	if rounds.has(round_key(n)):
		return "Ce carrefour a déjà son rond-point."
	if g.cash < ROUND_COST:
		return "Il vous manque %s." % Catalog.money(ROUND_COST - g.cash)
	return ""


func build_round(g: Game, n: Vector2i) -> String:
	var err: String = round_error(g, n)
	if err != "":
		return err
	g.cash -= ROUND_COST
	g.acc["build"] = int(g.acc["build"]) + ROUND_COST
	rounds[round_key(n)] = true
	g.flags["city_round"] = true
	_apply_services(g)
	road_version += 1
	version += 1
	g.changed.emit()
	return ""


# ---- Chemin de fer ----------------------------------------------------------------------------

## Parcelles prises par une ligne dont la gare est en p : la voie arrive de la vallée, plein sud.
static func rail_path(p: int) -> Array[int]:
	var out: Array[int] = []
	if p >= 0:
		for j: int in range(p_j(p), NZ):
			out.append(pidx(p_i(p), j))
	return out


static func rail_cost(p: int) -> int:
	return RAIL_BASE + RAIL_COST * rail_path(p).size()


func rail_error(g: Game, p: int, credit: bool = false) -> String:
	if not rail.is_empty():
		return "La ville a déjà sa gare : une seule ligne suffit."
	if p < 0:
		return "Touchez la parcelle où poser la gare."
	if p_j(p) > NZ - 6:
		return "La gare doit être plus près du village."
	if not road_access(p):
		return "La gare doit toucher une rue."
	for q: int in rail_path(p):
		if lake_d(center(q).x, center(q).y) < 1.25:
			return "Le lac barre la voie : posez la gare plus à l'est ou à l'ouest."
		if not is_empty(q):
			return "La voie descend plein sud depuis la gare : une construction la bloque."
		if owner[q] != COMMUNE and owner[q] != PLAYER:
			return "La voie traverserait une parcelle privée."
	var need: int = int(funding(g, "rail", rail_cost(p), credit)["down"])
	if g.cash < need:
		return "Votre part : %s, il vous manque %s." % [Catalog.money(need), Catalog.money(need - g.cash)]
	return ""


func build_rail(g: Game, p: int, credit: bool = false) -> String:
	var err: String = rail_error(g, p, credit)
	if err != "":
		return err
	_pay_public(g, "Chemin de fer", funding(g, "rail", rail_cost(p), credit))
	for q: int in rail_path(p):
		feature[q] = F_RAIL
		zone[q] = Z_NONE
	rail = {"i": p_i(p), "j": p_j(p), "left": RAIL_DAYS, "days": RAIL_DAYS}
	road_version += 1
	version += 1
	g.push_news("Le chantier du chemin de fer commence : premier train dans %s." % Catalog.days(RAIL_DAYS), "good")
	g.changed.emit()
	return ""


func rail_open() -> bool:
	return not rail.is_empty() and int(rail["left"]) <= 0


func station_parcel() -> int:
	return pidx(int(rail["i"]), int(rail["j"])) if not rail.is_empty() else -1


func _remove_rail() -> void:
	for q: int in rail_path(station_parcel()):
		if feature[q] == F_RAIL:
			feature[q] = F_NONE
	rail = {}


func set_zone(g: Game, p: int, z: int) -> String:
	if p < 0:
		return "Touchez une parcelle."
	if not buildable[p]:
		return "Terrain trop pentu."
	if owner[p] != COMMUNE and owner[p] != PLAYER:
		return "Parcelle privée : zonage impossible."
	if bld[p] >= 0:
		return "Déjà construite."
	if zone[p] == z:
		return ""
	zone[p] = z
	version += 1
	g.flags["city_zone"] = true
	g.changed.emit()
	return ""


## Démolition : route, place publique, ou zonage d'une parcelle vide.
func demolish(g: Game, p: int, edge: int) -> String:
	if edge >= 0 and roads.has(edge):
		if edge_in_line(edge):
			return "Une ligne de navette emprunte ce tronçon : fermez-la d'abord."
		roads.erase(edge)
		for n: Vector2i in edge_ends(edge):
			if node_edges(n).size() < 3:
				rounds.erase(round_key(n))
		road_version += 1
		version += 1
		g.changed.emit()
		return ""
	if p < 0:
		return "Rien à démolir ici."
	if feature[p] == F_PLACE:
		feature[p] = F_NONE
		version += 1
		g.changed.emit()
		return ""
	if feature[p] == F_CIVIC:
		var it: Dictionary = item(String((civic[str(p)] as Dictionary)["id"]))
		if it.has("firm") and float(g.firms.at(p).get("share", 0.0)) < 0.99:
			return "Cette entreprise n'est pas entièrement à vous."
		g.firms.removed(g, p)
		g.casino.removed(g, p)
		g.prestige.removed(g, p)
		civic.erase(str(p))
		feature[p] = F_NONE
		_update_demand(g)
		version += 1
		g.push_news("%s démolie : ses effets disparaissent." % String(it["name"]), "bad")
		g.changed.emit()
		return ""
	if feature[p] == F_RAIL:
		_remove_rail()
		_update_demand(g)
		road_version += 1
		version += 1
		g.push_news("La ligne de chemin de fer est démontée.", "bad")
		g.changed.emit()
		return ""
	if bld[p] >= 0:
		return Promo.wreck(g, g.building(bld[p]))
	if zone[p] != Z_NONE and (owner[p] == COMMUNE or owner[p] == PLAYER):
		zone[p] = Z_NONE
		version += 1
		g.changed.emit()
		return ""
	return "Rien à démolir ici."


# =============================================================================================
# Construction
# =============================================================================================

func down_payment(it: Dictionary) -> int:
	if String(it["kind"]) == "place" or String(it["kind"]) == "civic":
		return int(it["cost"])
	return int(ceil(float(it["cost"]) * DOWN_PCT / 1000.0)) * 1000


## Plan de financement d'un chantier : la banque prête au plus 85 %, et seulement ce que les revenus permettent de
## rembourser (même règle que pour un achat) ; le joueur apporte le reste. {down, loan, monthly, capped}
func finance(g: Game, it: Dictionary) -> Dictionary:
	var cost: int = int(it["cost"])
	if bool((it.get("spec", {}) as Dictionary).get("sale", false)):
		# Vente sur plan : ce sont les réservations qui rassurent la banque, pas les loyers.
		var own: int = int(ceil(float(cost) * Promo.SALE_DOWN / 1000.0)) * 1000
		return {"down": own, "loan": cost - own, "monthly": 0, "capped": false}
	# Au-delà de quelques millions de dettes, la banque demande plus d'apport : la croissance se finance de plus en plus soi-même.
	var strict: float = bank_caution(g)
	var down: int = mini(cost, down_payment(it) + int(float(cost) * strict / 1000.0) * 1000)
	var loan: int = cost - down
	var r: float = g.loan_rate(20)
	var monthly: int = Catalog.monthly_payment(loan, r, 20)
	var capped: bool = false
	if loan > 0:
		var room: int = maxi(0, g.borrow_room() + int(float(it.get("rent", 0)) * 0.8 * Catalog.DEBT_RATIO))
		if monthly > room:
			capped = true
			loan = int(float(loan) * float(room) / float(monthly) / 1000.0) * 1000
			down = cost - loan
			monthly = Catalog.monthly_payment(loan, r, 20)
	return {"down": down, "loan": loan, "monthly": monthly, "capped": capped, "strict": strict}


const CAUTION_FROM: float = 4000000.0     ## dettes à partir desquelles la banque se méfie
const CAUTION_FULL: float = 24000000.0
const CAUTION_MAX: float = 0.40


## Part d'apport ajoutée par la banque aux gros emprunteurs, 0 à 0,40.
static func bank_caution(g: Game) -> float:
	return snappedf(CAUTION_MAX * clampf((float(g.total_debt()) - CAUTION_FROM) / (CAUTION_FULL - CAUTION_FROM), 0.0, 1.0), 0.01)


## Engagements des chantiers du joueur, pas encore visibles sur ses lots : {debt, monthly, rent, paid}.
func pending(g: Game) -> Dictionary:
	var out: Dictionary = {"debt": 0, "monthly": 0, "rent": 0, "paid": 0}
	for k: Variant in sites:
		var s: Dictionary = sites[k]
		if int(s["owner"]) != PLAYER:
			continue
		out["paid"] = int(out["paid"]) + int(s["down"])
		if Promo.is_waiting(s):
			continue   # rien n'est encore emprunté
		var debt: int = maxi(0, int(s["cost"]) - int(s["down"]))
		var keep: float = 1.0
		if Promo.is_sale(s):
			debt = maxi(0, debt - int(float(Promo.sold_total(s)) * Promo.SALE_DEPOSIT))
			keep = Promo.unsold_share(s)   # les lots réservés se remboursent tout seuls à la livraison
		out["debt"] = int(out["debt"]) + debt
		out["monthly"] = int(out["monthly"]) + int(float(Catalog.monthly_payment(debt, g.loan_rate(20), 20)) * keep)
		out["rent"] = int(out["rent"]) + int(float(int(Promo.item_for(String(s["item"]), s.get("spec", {}) as Dictionary).get("rent", 0))) * keep)
	return out


## Coût du jour : les entreprises augmentent leurs prix quand la ville grandit (services publics et places exceptés).
func priced(it: Dictionary, with_team: bool = true) -> int:
	var team_cut: float = team_rebate if with_team else 0.0
	var cost: int = int(it["cost"])
	if String(it["kind"]) in ["civic", "place"] or (cost_index <= 1.0 and build_rebate <= 0.0 and team_cut <= 0.0 and group_rebate <= 0.0 and sectors.is_empty() and site_mult == 1.0 and pact_rebate <= 0.0):
		return cost
	return int(round(float(cost) * maxf(1.0, cost_index) * (1.0 - build_rebate) * (1.0 - team_cut) * (1.0 - group_rebate) * (1.0 - pact_rebate) * (1.0 - Sectors.rebate(self)) * site_mult / 5000.0)) * 5000


## Fiche d'un projet, réglages compris (voir Promo) : c'est elle qui donne coût, durée et financement.
func project(id: String, spec: Dictionary) -> Dictionary:
	var sp: Dictionary = Promo.clean(self, id, spec)
	var it: Dictionary = Promo.item_for(id, sp)
	var bare: int = priced(it, false)
	it["cost"] = priced(it)
	it["team_saved"] = bare - int(it["cost"])
	if build_speed * team_speed < 1.0 and not String(it["kind"]) in ["civic", "place"]:
		it["days"] = maxi(1, int(round(float(int(it["days"])) * build_speed * team_speed)))
	it["spec"] = sp
	return it


func can_build(g: Game, id: String, p: int, spec: Dictionary = {}) -> String:
	if p < 0:
		return "Touchez une de vos parcelles."
	var it: Dictionary = project(id, spec)
	if not buildable[p]:
		return "Terrain trop pentu."
	if not is_empty(p):
		return "La parcelle est occupée."
	var kind: String = String(it["kind"])
	if kind == "place" or kind == "civic":
		if owner[p] != PLAYER and owner[p] != COMMUNE:
			return "Parcelle privée."
	elif owner[p] != PLAYER:
		return "Achetez d'abord cette parcelle."
	if not road_access(p):
		return "Il faut une route le long de la parcelle."
	if bool((it["spec"] as Dictionary).get("wide", false)) and not bool(partner(p).get("owned", false)):
		return "Il faut aussi la parcelle voisine, sur la même rue."
	if it.has("firm"):
		var fe: String = g.firms.create_error(g, id)
		if fe != "":
			return fe
	elif it.has("casino"):
		var ce: String = g.casino.build_error(g)
		if ce != "":
			return ce
	elif it.has("prestige"):
		var pe: String = g.prestige.build_error(g, id)
		if pe != "":
			return pe
	elif kind == "civic" and bool(it["unique"]) and has_civic(id, false):
		return "La ville a déjà cet équipement : un seul suffit."
	var permit: String = permit_error(id)
	if permit != "":
		return permit
	if bool((it["spec"] as Dictionary).get("sale", false)) and Promo.running_sales(self) >= Promo.sales_allowed(self):
		return "La banque ne suit que %d programme%s sur plan à la fois à ce rang." % [Promo.sales_allowed(self), "s" if tier > 0 else ""]
	if kind == "civic":
		var f: Dictionary = funding(g, id, int(it["cost"]), bool(spec.get("credit", false)))
		return "" if g.cash >= int(f["down"]) else "Votre part : %s, il vous manque %s." % [Catalog.money(int(f["down"])), Catalog.money(int(f["down"]) - g.cash)]
	var plan: Dictionary = finance(g, it)
	if g.cash < int(plan["down"]):
		if bool(plan["capped"]):
			return "Vos revenus limitent le prêt à %s : il faut %s d'apport." % [Catalog.money(int(plan["loan"])), Catalog.money(int(plan["down"]))]
		return "Apport nécessaire : %s." % Catalog.money(int(plan["down"]))
	return ""


## Permis de construire : les grands programmes exigent une mairie (et une caserne pour les hôtels).
func permit_error(id: String) -> String:
	if (id == "residence" or id == "hotel") and not has_civic("mairie"):
		return "Permis refusé : il faut d'abord une mairie."
	if tier < int(item(id).get("tier", 0)):
		return "La clientèle aisée attend un vrai village : grandissez encore."
	if id == "hotel" and not has_civic("pompiers"):
		return "Sécurité incendie : il faut une caserne de pompiers."
	return ""


## Lance un chantier du joueur (apport payé tout de suite, le reste financé par un prêt à la livraison).
func start_build(g: Game, id: String, p: int, rot: float, spec: Dictionary = {}) -> String:
	var err: String = can_build(g, id, p, spec)
	if err != "":
		return err
	var it: Dictionary = project(id, spec)
	g.flags["city_build"] = true
	if String(it["kind"]) == "civic":
		var plan: Dictionary = funding(g, id, int(it["cost"]), bool(spec.get("credit", false)))
		if it.has("firm"):
			Firms._pay(g, int(plan["down"]))
		elif not it.has("casino") and not it.has("prestige"):
			_pay_public(g, String(it["name"]), plan)
		feature[p] = F_CIVIC
		civic[str(p)] = {"id": id, "left": int(it["days"]), "days": int(it["days"]), "rot": rot}
		version += 1
		if it.has("firm"):
			g.firms.create(g, id, p, plan)
		elif it.has("casino"):
			g.casino.create(g, p, plan)
		elif it.has("prestige"):
			g.prestige.create(g, id, p)
		else:
			g.flags["city_civic"] = true
		g.push_news(("Votre établissement se construit" if it.has("casino") else "Votre entreprise se construit" if it.has("firm") else "Chantier public lancé") + " : %s, ouverture dans %s." % [String(it["name"]).to_lower(), Catalog.days(int(it["days"]))], "info")
		g.changed.emit()
		return ""
	var down: int = int(finance(g, it)["down"])
	g.cash -= down
	g.acc["build"] = int(g.acc["build"]) + down
	g.team.order_build(int(it["cost"]))
	g.team.book("architecte", int(it["team_saved"]))
	if String(it["kind"]) == "place":
		feature[p] = F_PLACE
		version += 1
		g.push_news("Place publique inaugurée : fontaine, bancs et sapin décoré. Le quartier prend de la valeur.", "good")
		_update_demand(g)
		g.changed.emit()
		return ""
	var land: int = parcel_price(g, p)
	var mate: Dictionary = partner(p) if bool((it["spec"] as Dictionary).get("wide", false)) else {}
	var b: Building = _new_site(g, it, p, rot, PLAYER)
	if not mate.is_empty():
		# Grand programme : un seul bâtiment à cheval sur les deux parcelles, face à leur rue commune.
		var q: int = int(mate["q"])
		var mid: Vector2 = (center(p) + center(q)) * 0.5
		land += parcel_price(g, q)
		bld[q] = b.id
		b.x = mid.x
		b.z = mid.y
		b.rot = float(mate["rot"])
	var s: Dictionary = sites[str(b.id)]
	s["down"] = down
	var sp: Dictionary = it["spec"] as Dictionary
	if not sp.is_empty():
		s["spec"] = sp
		s["seed"] = Promo.seed_for(p, id)
		b.facade = posmod(int(sp["facade"]) - b.style_seed, 4)   # la façade affichée est (facade + style_seed) % 4
		if bool(sp["sale"]):
			s["plan"] = Promo.preview(g, id, p, sp)["lots"]
			s["sold"] = {}
			s["wait"] = true
			b.phase = "sale"   # bureau de vente sur le terrain, pas encore de grue
			s["land"] = land
			g.flags["city_house"] = true
			g.push_news("Bureau de vente ouvert : %s. Le chantier démarre à %d réservation%s." % [String(it["name"]).to_lower(), Promo.needed(s),
				"s" if Promo.needed(s) > 1 else ""], "info")
			g.changed.emit()
			return ""
	g.flags["city_house"] = true   # parcours guidé : premier bâtiment privé du joueur
	g.push_news("Chantier lancé : %s, livraison dans %s." % [String(it["name"]).to_lower(), Catalog.days(int(it["days"]))], "info")
	g.changed.emit()
	return ""


func _new_site(g: Game, it: Dictionary, p: int, rot: float, who: int) -> Building:
	var c: Vector2 = center(p)
	var b: Building = Building.new()
	b.id = g.buildings.size()
	b.name = "Chantier"
	b.district = district_at(c)
	b.kind = "site"
	b.program = String(it["prog"])
	b.phase = "build"
	b.x = c.x
	b.z = c.y
	b.rot = rot
	b.w = float(it["w"])
	b.d = float(it["d"])
	b.floors = int(it["floors"])
	b.days_total = int(it["days"])
	b.days_left = b.days_total
	b.cost_total = int(it["cost"])
	b.plot_owner = -1   # hors du système de programmes de Game (il ne voit que ses terrains à lui)
	b.style_seed = int(g.rng.next_u32() & 0xFFFF)
	b.facade = g.rng.range_int(0, 3)
	g.buildings.append(b)
	bld[p] = b.id
	if owner[p] == COMMUNE:
		owner[p] = who if who != PLAYER else PLAYER
	sites[str(b.id)] = {"item": String(it["id"]), "owner": who, "parcel": p, "cost": int(it["cost"]), "down": 0}
	version += 1
	return b


func site_of(bid: int) -> Dictionary:
	return sites.get(str(bid), {}) as Dictionary


func is_player_site(bid: int) -> bool:
	return int(site_of(bid).get("owner", -9)) == PLAYER


func _finish_site(g: Game, b: Building) -> void:
	var s: Dictionary = site_of(b.id)
	var it: Dictionary = Promo.item_for(String(s["item"]), s.get("spec", {}) as Dictionary)
	var who: int = int(s["owner"])
	sites.erase(str(b.id))
	b.kind = String(it["kind"])
	b.floors = int(it["floors"])
	b.w = float(it["w"])
	b.d = float(it["d"])
	b.phase = ""
	b.program = ""
	b.days_left = 0
	b.name = _name_for(b, String(it["id"]))
	var spec: Dictionary = s.get("spec", {}) as Dictionary
	var rng: SimRng = g.rng if spec.is_empty() else SimRng.new(int(s["seed"]))
	Promo.make_lots(g, b, String(it["id"]), rng, spec)
	var n: int = b.lots.size()
	var cost: int = int(s["cost"])
	var financed: int = maxi(0, cost - int(s.get("down", 0)))
	if who == PLAYER:
		g.stats["programs"] = int(g.stats["programs"]) + 1
		g.flags["delivered"] = true
		if Promo.is_sale(s):
			Promo.deliver(g, b, s)
		else:
			for id: int in b.lots:
				var l: Lot = g.lots[id]
				l.owner = 0
				l.buy_price = int(float(cost) / float(n))
				l.buy_day = g.day
				l.loan_left = int(float(financed) / float(n))
				l.loan_rate = g.loan_rate(20)
				l.loan_monthly = Catalog.monthly_payment(l.loan_left, l.loan_rate, 20)
			g.push_news("Livraison : %s est terminé, %d lot%s à vous (prêt de %s sur 20 ans)." % [b.name, n, "s" if n > 1 else "",
				Catalog.money(financed)], "good")
	else:
		built_npc += 1
		# Les promoteurs revendent une partie des lots neufs : de nouvelles annonces au marché.
		for id2: int in b.lots:
			var l2: Lot = g.lots[id2]
			l2.owner = who if rng.next_float() < 0.5 else PRIVATE
			if l2.owner == PRIVATE and rng.next_float() < 0.4:
				g.list_private(l2, "")
	Ventures.refresh_effects(g)
	version += 1


func _name_for(b: Building, id: String) -> String:
	var n: String = NAMES[(b.id * 7 + b.style_seed) % NAMES.size()]
	match id:
		"chalet", "chalet_luxe":
			return "Chalet " + n
		"immeuble":
			return "Immeuble " + n
		"residence":
			return "Résidence " + n
		"hotel":
			return "Hôtel " + n
		"commerce":
			return "Boutiques " + n
		"garage":
			return "Garages " + n
		"parking":
			return "Parking " + n
	return n.capitalize()


# =============================================================================================
# Équipements publics, couverture des services, navettes, budget de la commune
# =============================================================================================

## Vrai si un équipement de ce type est ouvert (ou en chantier si done_only est faux).
func has_civic(id: String, done_only: bool = true) -> bool:
	for k: Variant in civic:
		var e: Dictionary = civic[k]
		if String(e["id"]) == id and (not done_only or int(e["left"]) <= 0):
			return true
	return false


## Types d'équipements ouverts (chacun une fois).
func civic_types() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in civic:
		var e: Dictionary = civic[k]
		if int(e["left"]) <= 0 and not out.has(String(e["id"])):
			out.append(String(e["id"]))
	return out


func civic_at(p: int) -> Dictionary:
	return civic.get(str(p), {}) as Dictionary


func civic_progress(p: int) -> float:
	var e: Dictionary = civic_at(p)
	if e.is_empty():
		return 0.0
	return clampf(1.0 - float(e["left"]) / float(maxi(1, int(e["days"]))), 0.0, 1.0)


## Espaces de charme différents à portée d'une parcelle.
func charm(p: int) -> int:
	var n: int = 0
	for id: String in SPACES:
		n += 1 if covered(id, p) else 0
	return n


## La parcelle est-elle dans le rayon d'un équipement ouvert de ce type ? (rayon 0 : toute la ville)
func covered(id: String, p: int) -> bool:
	var c: Vector2 = center(p)
	for k: Variant in civic:
		var e: Dictionary = civic[k]
		if String(e["id"]) != id or int(e["left"]) > 0:
			continue
		var r: float = float(item(id).get("radius", 0.0))
		if r <= 0.0 or center(int(String(k))).distance_to(c) <= r:
			return true
	return false


func on_avenue(p: int) -> bool:
	for k: int in parcel_edges(p):
		if is_avenue(k):
			return true
	return false


## Bonus de valeur d'une parcelle : équipements (un par type), avenue, arrêt de navette ; nuisance de la déchetterie.
func service_bonus(p: int) -> float:
	var v: float = 0.0
	for id: String in civic_types():
		if covered(id, p):
			v += float(item(id).get("value", 0.0))
	if on_avenue(p):
		v += AVENUE_BONUS
	if served_by_line(p):
		v += STOP_BONUS * (1.5 if has_civic("gare") else 1.0)
	var c: Vector2 = center(p)
	for rn: Vector2i in [Vector2i(p_i(p), p_j(p)), Vector2i(p_i(p) + 1, p_j(p)), Vector2i(p_i(p), p_j(p) + 1), Vector2i(p_i(p) + 1, p_j(p) + 1)]:
		if is_round(rn):
			v += ROUND_BONUS
			break
	if rail_open() and center(station_parcel()).distance_to(c) <= RAIL_RADIUS:
		v += RAIL_BONUS
	for k: Variant in civic:
		var e: Dictionary = civic[k]
		if String(e["id"]) == "dechets" and int(String(k)) != p and center(int(String(k))).distance_to(c) < 40.0:
			v -= 0.05
		elif Firms.is_firm(String(e["id"])) and int(String(k)) != p and int(e["left"]) <= 0:
			var nu: Array = Firms.item(String(e["id"]))["nuis"] as Array   # bruit et poids lourds, moitié moins en zone d'artisanat
			if center(int(String(k))).distance_to(c) < float(nu[0]):
				v -= float(nu[1]) * (0.5 if zone[int(String(k))] == Z_ART else 1.0)
		elif night_noise > 0.0 and String(e["id"]) == Casino.ID and int(String(k)) != p and center(int(String(k))).distance_to(c) < Casino.NOISE_M:
			v -= night_noise                          # soirées du casino
	return clampf(v, -0.1, SERVICE_CAP)


## Apport des équipements et des navettes à la demande (habitants, commerces, touristes).
func civic_demand() -> Vector3:
	var d: Vector3 = Vector3.ZERO
	for id: String in civic_types():
		var it: Dictionary = item(id)
		d += Vector3(float(it.get("res", 0.0)), float(it.get("com", 0.0)), float(it.get("tour", 0.0)))
	var nl: int = lines.size()
	var mult: float = 1.5 if has_civic("gare") else 1.0
	d += Vector3(minf(0.04 * float(nl), 0.12), minf(0.03 * float(nl), 0.09), minf(0.06 * float(nl), 0.18)) * mult
	if rail_open():
		d += Vector3(0.12, 0.10, 0.30)
	if saturated():
		d += Vector3(-0.35, -0.15, -0.1)
	return d


## Sans déchetterie, la ville sature au-delà de 120 habitants.
func saturated() -> bool:
	return pop > 120 and not has_civic("dechets")


## Quartier vivant : chaque bâtiment habité à moins de 60 m rend l'adresse plus recherchée.
func live_bonus(g: Game, p: int) -> float:
	var c: Vector2 = center(p)
	var n: int = -4          # les premières maisons du hameau sont déjà dans les prix
	for b: Building in g.buildings:
		if not b.lots.is_empty() and absf(b.x - c.x) < 60.0 and absf(b.z - c.y) < 60.0 and Vector2(b.x, b.z).distance_to(c) < 60.0:
			n += 1
	return clampf(float(n) * LIVE_BONUS, 0.0, LIVE_CAP)


## Plus-value d'emplacement : équipements, avenue, transports, remontées, quartier vivant (1 = terrain isolé).
func uplift(g: Game, p: int) -> float:
	return (1.0 + service_bonus(p)) * (1.0 + domain.value_bonus(center(p))) * (1.0 + live_bonus(g, p))


## Ce que valent aujourd'hui vos terrains nus ou en chantier (une fois livré, le bien contient son terrain).
func land_value(g: Game) -> int:
	var t: int = 0
	for p: int in parcel_count():
		if owner[p] == PLAYER and feature[p] == F_NONE and (bld[p] < 0 or sites.has(str(bld[p]))):
			t += parcel_price(g, p)
	return t


## Terrains et biens du joueur au prix du jour (pour annoncer ce qu'un équipement leur fait gagner).
func holdings(g: Game) -> int:
	var t: int = land_value(g)
	for l: Lot in g.lots:
		if l.owner == 0:
			t += g.value_of(l)
	return t


## Même calcul, remontée i encore fermée (elle vient d'ouvrir).
func holdings_without_lift(g: Game, i: int) -> int:
	domain.lifts[i]["left"] = 1
	_apply_services(g)
	var t: int = holdings(g)
	domain.lifts[i]["left"] = 0
	_apply_services(g)
	return t


## Ce que l'ouverture d'un équipement en p ferait gagner à vos terrains et à vos biens.
func gain_if_open(g: Game, id: String, p: int) -> int:
	if p < 0 or civic.has(str(p)):
		return 0
	var before: int = holdings(g)
	civic[str(p)] = {"id": id, "left": 0, "days": 1, "rot": 0.0}
	_apply_services(g)
	var after: int = holdings(g)
	civic.erase(str(p))
	_apply_services(g)
	return after - before


# ---- Qui paie quoi ----------------------------------------------------------------------------

## Plan de financement d'un équipement public : {cost, commune, region, you, down, loan, monthly}.
func funding(g: Game, id: String, cost: int, credit: bool) -> Dictionary:
	if Firms.is_firm(id):
		return g.firms.funding(g, id, cost, credit)
	if id == Casino.ID:
		return g.casino.funding(g, cost, credit)
	if Prestige.is_one(id):
		return g.prestige.funding(g, id)
	var region: int = int(float(cost) * float(REGION_SHARE.get(id, 0.0)) / 1000.0) * 1000
	var commune: int = mini(int(float(cost) * COMMUNE_SHARE / 1000.0) * 1000, maxi(0, int(treasury / 1000.0) * 1000))
	var you: int = cost - region - commune
	var down: int = int(ceil(float(you) * CREDIT_DOWN / 1000.0)) * 1000 if credit else you
	var loan: int = you - down
	return {"cost": cost, "commune": commune, "region": region, "you": you, "down": down, "loan": loan,
		"monthly": Catalog.monthly_payment(loan, g.loan_rate(CREDIT_YEARS), CREDIT_YEARS) if loan > 0 else 0}


## Règle la part de chacun au lancement d'un équipement.
func _pay_public(g: Game, label: String, f: Dictionary) -> void:
	treasury -= int(f["commune"])
	g.cash -= int(f["down"])
	g.acc["build"] = int(g.acc["build"]) + int(f["down"])
	if int(f["loan"]) > 0:
		credits.append({"name": label, "left": int(f["loan"]), "rate": g.loan_rate(CREDIT_YEARS), "monthly": int(f["monthly"])})


func credit_debt() -> int:
	var t: int = 0
	for c: Dictionary in credits:
		t += int(c["left"])
	return t


func credit_monthly() -> int:
	var t: int = 0
	for c: Dictionary in credits:
		t += int(c["monthly"])
	return t


## Mensualités des emprunts d'infrastructure ; renvoie le montant payé.
func _pay_credits(g: Game) -> int:
	var paid: int = 0
	var keep: Array[Dictionary] = []
	for c: Dictionary in credits:
		var interest: int = int(float(int(c["left"])) * float(c["rate"]) / 1200.0)
		var due: int = mini(int(c["monthly"]), int(c["left"]) + interest)
		paid += due
		c["left"] = int(c["left"]) - (due - interest)
		if int(c["left"]) > 0:
			keep.append(c)
		else:
			g.push_news("Emprunt remboursé : %s est entièrement payé." % String(c["name"]), "good")
	credits = keep
	return paid


## Recettes propres de la commune ce mois-ci : dotation, taxe foncière gardée, taxe de séjour.
func commune_income(tax_kept: int) -> int:
	return 5000 + pop * 22 + tourists * 20 + tax_kept


## Répercute le bonus de services sur les lots des bâtiments (valeur, donc loyers et revente).
func _apply_services(g: Game) -> void:
	for b: Building in g.buildings:
		if b.lots.is_empty():
			continue
		var p: int = parcel_at(b.x, b.z)
		if p < 0:
			continue
		# Un bien bâti suit son adresse, mais moins fort que le terrain nu.
		var f: float = (1.0 + service_bonus(p)) * (1.0 + 0.4 * domain.value_bonus(center(p))) * (1.0 + 0.35 * live_bonus(g, p)) * (1.0 + 0.6 * (g.quarters.lift(district_at(center(p))) - 1.0))
		var key: String = str(b.id)
		var old: float = float(applied.get(key, 1.0))
		if absf(f - old) < 0.0005:
			continue
		for id: int in b.lots:
			g.lots[id].quality *= f / old
		applied[key] = f


## Part de couverture des habitations par un service (0-1), pour la fiche Commune.
func coverage(g: Game, id: String) -> float:
	var n: int = 0
	var ok: int = 0
	for b: Building in g.buildings:
		if b.lots.is_empty():
			continue
		var p: int = parcel_at(b.x, b.z)
		if p < 0:
			continue
		n += 1
		if covered(id, p):
			ok += 1
	return float(ok) / float(maxi(1, n))


# ---- Navettes ---------------------------------------------------------------------------------

static func node_ok(n: Vector2i) -> bool:
	return n.x >= 0 and n.y >= 0 and n.x <= NX and n.y <= NZ


## Tronçons de route qui touchent un nœud.
func node_edges(n: Vector2i) -> Array[int]:
	var out: Array[int] = []
	for e: Array in [[n.x, n.y, 0], [n.x - 1, n.y, 0], [n.x, n.y, 1], [n.x, n.y - 1, 1]]:
		var k: int = edge_key(int(e[0]), int(e[1]), int(e[2]))
		if k >= 0 and roads.has(k):
			out.append(k)
	return out


func node_on_road(n: Vector2i) -> bool:
	return node_ok(n) and not node_edges(n).is_empty()


## Plus court chemin par les routes entre deux nœuds (liste de nœuds, vide si pas relié).
func road_route(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not node_on_road(a) or not node_on_road(b):
		return out
	var prev: Dictionary = {a: a}
	var queue: Array[Vector2i] = [a]
	var qi: int = 0
	while qi < queue.size():
		var n: Vector2i = queue[qi]
		qi += 1
		if n == b:
			break
		for k: int in node_edges(n):
			var ends: Array[Vector2i] = edge_ends(k)
			var m: Vector2i = ends[1] if ends[0] == n else ends[0]
			if not prev.has(m):
				prev[m] = n
				queue.append(m)
	if not prev.has(b):
		return out
	var cur: Vector2i = b
	while cur != a:
		out.push_front(cur)
		cur = prev[cur]
	out.push_front(a)
	return out


## Parcours complet d'une ligne (nœuds), aller par les arrêts successifs. Vide si un tronçon manque.
func line_route(stops: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in stops.size() - 1:
		var seg: Array[Vector2i] = road_route(stops[i] as Vector2i, stops[i + 1] as Vector2i)
		if seg.is_empty():
			return [] as Array[Vector2i]
		if not out.is_empty():
			seg.pop_front()
		out.append_array(seg)
	return out


func all_stops() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for l: Array in lines:
		for n: Variant in l:
			if not out.has(n as Vector2i):
				out.append(n as Vector2i)
	return out


func stop_count() -> int:
	return all_stops().size()


func served_by_line(p: int) -> bool:
	var c: Vector2 = center(p)
	for n: Vector2i in all_stops():
		if node_pos(n.x, n.y).distance_to(c) <= STOP_RADIUS:
			return true
	return false


func edge_in_line(k: int) -> bool:
	var ends: Array[Vector2i] = edge_ends(k)
	for l: Array in lines:
		var r: Array[Vector2i] = line_route(l)
		for i: int in r.size() - 1:
			if (r[i] == ends[0] and r[i + 1] == ends[1]) or (r[i] == ends[1] and r[i + 1] == ends[0]):
				return true
	return false


## Coût d'ouverture : un abri par arrêt nouveau.
func line_cost(stops: Array) -> int:
	var have: Array[Vector2i] = all_stops()
	var n: int = 0
	var seen: Array[Vector2i] = []
	for s2: Variant in stops:
		var v: Vector2i = s2 as Vector2i
		if not have.has(v) and not seen.has(v):
			n += 1
			seen.append(v)
	return n * STOP_COST


## Raison pour laquelle on ne peut pas ouvrir la ligne (vide si possible).
func line_error(g: Game, stops: Array) -> String:
	if stops.size() < 2:
		return "Touchez au moins deux arrêts sur les routes."
	for s2: Variant in stops:
		if not node_on_road(s2 as Vector2i):
			return "Chaque arrêt doit être posé sur une route."
	if line_route(stops).is_empty():
		return "Les arrêts ne sont pas reliés par la route."
	if g.cash < line_cost(stops):
		return "Il vous manque %s." % Catalog.money(line_cost(stops) - g.cash)
	return ""


func open_line(g: Game, stops: Array) -> String:
	var err: String = line_error(g, stops)
	if err != "":
		return err
	var cost: int = line_cost(stops)
	g.cash -= cost
	g.acc["build"] = int(g.acc["build"]) + cost
	var l: Array = []
	for s2: Variant in stops:
		l.append(s2 as Vector2i)
	lines.append(l)
	line_version += 1
	version += 1
	g.flags["city_line"] = true
	_update_demand(g)
	g.push_news("Ligne de navette n° %d ouverte : %d arrêts. Les parcelles desservies prennent de la valeur." % [lines.size(), l.size()], "good")
	g.changed.emit()
	return ""


func close_line(g: Game, i: int) -> void:
	if i < 0 or i >= lines.size():
		return
	lines.remove_at(i)
	line_version += 1
	version += 1
	_update_demand(g)
	g.changed.emit()


# ---- Budget -----------------------------------------------------------------------------------

## Part de la taxe foncière reversée au joueur : rien sans mairie, puis 10 % + 3 % par autre équipement (35 % au plus).
func tax_share() -> float:
	if not has_civic("mairie"):
		return 0.0
	return minf(0.35, 0.10 + 0.03 * float(civic_types().size() - 1))


func upkeep() -> int:
	var u: int = 0
	for k: Variant in civic:
		var e: Dictionary = civic[k]
		if int(e["left"]) <= 0:
			u += int(item(String(e["id"])).get("upkeep", 0))
	return u


## Bilan d'un mois de la commune vu par le joueur (estimation sur l'état actuel).
func month_budget(g: Game) -> Dictionary:
	var base: float = 0.0
	for l: Lot in g.lots:
		base += float(g.value_of(l))
	var tax_total: int = int(base * TAX_RATE / 12.0)
	var share: float = tax_share()
	var up: int = upkeep()
	var sub: int = int(float(up) * 0.4) if has_civic("mairie") else 0
	var ns: int = stop_count()
	var run: int = LINE_MONTH * lines.size() + STOP_MONTH * ns
	var riders: float = minf(float(ns) * 160.0, float(pop + tourists) * 0.6) * (1.3 if has_civic("gare") else 1.0)
	var fares: int = int(riders * FARE) if not lines.is_empty() else 0
	var train: int = 0
	if rail_open():
		fares += int((60.0 + float(pop) * 0.5 + float(tourists) * 1.6) * RAIL_FARE)
		train = RAIL_MONTH
	run += train
	var tax: int = int(float(tax_total) * share)
	var credit: int = credit_monthly()
	return {"tax_total": tax_total, "share": share, "tax": tax, "sub": sub, "fares": fares, "upkeep": up, "lines": run, "credit": credit,
		"commune": commune_income(tax_total - tax), "net": tax + sub + fares - up - run - credit}


func _close_month(g: Game) -> void:
	var b: Dictionary = month_budget(g)
	treasury = mini(TREASURY_MAX, treasury + int(b["commune"]))
	if civic.is_empty() and lines.is_empty() and not rail_open() and credits.is_empty():
		budget = {}
		return
	budget = b
	budget["credit"] = _pay_credits(g)
	budget["net"] = int(b["tax"]) + int(b["sub"]) + int(b["fares"]) - int(b["upkeep"]) - int(b["lines"]) - int(budget["credit"])
	var net: int = int(budget["net"])
	g.cash += net
	g.push_news("Commune : %s ce mois (taxe foncière reversée %s, subventions %s, transports %s, entretien %s)." % [
		("+" if net >= 0 else "") + Catalog.money(net), Catalog.money(int(budget["tax"])), Catalog.money(int(budget["sub"])),
		Catalog.money(int(budget["fares"]) - int(budget["lines"])), Catalog.money(int(budget["upkeep"]))], "good" if net >= 0 else "info")


# =============================================================================================
# Temps : chantiers, demande, promoteurs
# =============================================================================================

func step_day(g: Game) -> void:
	for ck: Variant in civic.keys():
		var e: Dictionary = civic[ck]
		var left: int = int(e["left"])
		if left <= 0:
			continue
		var before: int = int(4.0 * float(int(e["days"]) - left) / float(maxi(1, int(e["days"]))))
		left -= 1
		e["left"] = left
		if int(4.0 * float(int(e["days"]) - left) / float(maxi(1, int(e["days"])))) != before:
			version += 1   # le chantier monte d'un cran à l'écran
		if left <= 0:
			var it: Dictionary = item(String(e["id"]))
			e["left"] = 1
			var was: int = holdings(g)
			e["left"] = 0
			_apply_services(g)
			var up: int = holdings(g) - was
			g.push_news("%s ouvre ses portes. %s%s" % [String(it["name"]), String(it["effect"]),
				" Vos terrains et vos biens prennent %s." % Catalog.money(up) if up > 0 else ""], "good")
			g.flags["civic_" + String(e["id"])] = true
			g.firms.refresh(g)
			_update_demand(g)
	if not rail.is_empty() and int(rail["left"]) > 0:
		rail["left"] = int(rail["left"]) - 1
		if int(rail["left"]) <= 0:
			g.flags["city_rail"] = true
			g.push_news("Le premier train entre en gare ! Les vacanciers arrivent sans voiture et le quartier prend de la valeur.", "good")
			_update_demand(g)
			road_version += 1
	if g.day % Catalog.DAYS_PER_MONTH == 0:
		_close_month(g)
	domain.step_day(g, self)
	for key: Variant in sites.keys():
		var b: Building = g.building(int(String(key)))
		if b == null:
			sites.erase(key)
			continue
		var s: Dictionary = sites[key]
		if Promo.is_sale(s) and Promo.step_sale(g, b, s):
			continue   # le bureau de vente cherche encore ses premiers acquéreurs
		b.days_left -= 1
		if b.days_left <= 0:
			_finish_site(g, b)
	Promo.step_raises(g)
	growth_cd -= 1
	if growth_cd <= 0:
		growth_cd = GROWTH_EVERY
		people.migrate(self, g)
		_update_demand(g)
		_grow(g)


## Population, touristes, emplois, commerces, puis demande (-1 à 1) et rang de la ville.
func _update_demand(g: Game) -> void:
	compute(g)
	var t: int = tier
	while t + 1 < TIERS.size() and tier_reached(t + 1):
		t += 1
	if t > tier:
		tier = t
		g.push_news("%s devient un %s ! Les prix du foncier et de l'immobilier montent." % [g.city_name(), tier_name().to_lower()], "good")
		g.flags["city_tier_%d" % tier] = true
	# Le foncier suit la taille de la ville ; l'attractivité suit les places et les commerces.
	g.price_factor = clampf(0.45 + float(pop) / 900.0, 0.45, 0.95)
	cost_index = clampf(1.0 + 0.8 * (g.price_factor - 0.5), 1.0, 1.36)
	var civ_attract: float = 0.0
	for id: String in civic_types():
		civ_attract += float(item(id).get("attract", 0.0))
	if rail_open():
		civ_attract += 8.0
	civ_attract += g.life.charm() + g.casino.charm(g) + g.firms.attract(g) + Sectors.charm(self) + float(Region.PLACES[g.place]["charm"])
	g.attract = clampf(lerpf(g.attract, 34.0 + float(_places()) * 3.0 + float(mini(shops, 16)) * 1.5 + float(tier) * 6.0 + civ_attract, 0.15), 0.0, 100.0)
	g.attract = clampf(g.attract + domain.attract_bonus() * 0.15, 0.0, 100.0)   # domaine skiable du joueur
	_apply_services(g)
	version += 1


func _places() -> int:
	var n: int = 0
	for f: int in feature:
		if f == F_PLACE:
			n += 1
	return n


## Chiffres de la ville recalculés depuis les bâtiments (sans rien changer à la partie) : la population par profil
## (sim/population.gd) donne habitants, touristes, emplois et demandes ; les équipements s'y ajoutent.
func compute(g: Game) -> void:
	people.evaluate(self, g)
	pop = people.residents()
	tourists = int(round(people.get_count("touristes") + people.get_count("premium")))
	jobs = int(round(people.jobs_year + people.jobs_season))
	beds = int(people.tour_supply[0] + people.tour_supply[1] + people.tour_supply[2])
	shops = people.shops
	demand_res = people.demand_res
	demand_tour = people.demand_tour
	demand_com = people.demand_com
	# Équipements publics et navettes : ils attirent déjà habitants et skieurs (population.gd) ; ici un petit
	# coup de pouce aux promoteurs, et la saturation (sans déchetterie) qui freine tout.
	var dv: Vector3 = civic_demand()
	demand_res = clampf(demand_res + 0.3 * maxf(dv.x, 0.0) + minf(dv.x, 0.0), -1.0, 1.0)
	demand_com = clampf(demand_com + dv.y, -1.0, 1.0)
	demand_tour = clampf(demand_tour + 0.2 * maxf(dv.z, 0.0) + minf(dv.z, 0.0), -1.0, 1.0)


## Les promoteurs du coin construisent sur les parcelles zonées et desservies, selon la demande.
func _grow(g: Game) -> void:
	var open_sites: int = 0
	for key: Variant in sites:
		if int((sites[key] as Dictionary)["owner"]) != PLAYER:
			open_sites += 1
	if open_sites >= 3 + 2 * tier:   # une ville plus grande attire plus de promoteurs
		return
	var wants: Array[Array] = [[Z_RES, demand_res], [Z_COM, demand_com], [Z_TOUR, demand_tour], [Z_ART, (demand_res + demand_com) * 0.3]]
	wants.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	for w: Array in wants:
		var dem: float = float(w[1])
		if dem < 0.12 or g.rng.next_float() > dem + 0.2:
			continue
		var z: int = int(w[0])
		var best: int = -1
		var best_v: float = -1.0
		for p: int in parcel_count():
			if zone[p] != z or owner[p] != COMMUNE or not is_empty(p) or not buildable[p] or not road_access(p) or g.empire.on_sale(p):
				continue
			var v: float = float(parcel_price(g, p)) * g.rng.range_float(0.8, 1.2)
			v *= g.quarters.pull(p)
			if z == Z_COM and on_avenue(p):
				v *= 1.25   # les commerces cherchent le passage des avenues
			if v > best_v:
				best_v = v
				best = p
		if best < 0:
			continue
		var id: String = _npc_item(g, z)
		if permit_error(id) != "":
			id = "chalet" if z != Z_COM else "commerce"
		var who: int = g.rivals.builder(g, z, id)
		_new_site(g, item(id), best, facing(best), who)
		owner[best] = who
		return


func _npc_item(g: Game, z: int) -> String:
	var r: float = g.rng.next_float()
	match z:
		Z_RES:
			# Le standing le plus demandé oriente les promoteurs (studios bon marché ou chalets cossus).
			if people.tier_tension(Population.T_LOW) > 0.3 and r < 0.6:
				return "immeuble"
			if r < 0.45:
				return "immeuble"   # studios et deux-pièces : le gros du marché, même dans un hameau
			if tier >= 1 and people.tier_tension(Population.T_HIGH) > 0.5 and r < 0.5:
				return "residence"
			if tier >= 2 and r < 0.35:
				return "residence"
			if tier >= 1 and r < 0.5:
				return "immeuble"
			return "chalet"
		Z_COM:
			return "immeuble" if tier >= 1 and r < 0.4 else "commerce"
		Z_TOUR:
			if tier >= 1 and r < 0.3:
				return "hotel"
			if tier >= 1 and r < 0.7:
				return "residence"
			return "immeuble" if r < 0.6 else "chalet"
		Z_ART:
			return "parking" if r < 0.4 else "garage"
	return "chalet"


# =============================================================================================
# Sauvegarde
# =============================================================================================

func to_dict() -> Dictionary:
	var rk: Array = []
	for k: Variant in roads.keys():
		rk.append(int(k))
	rk.sort()
	var av: Array = []
	for k2: int in rk:
		if is_avenue(k2):
			av.append(k2)
	var ls: Array = []
	for l: Array in lines:
		var a: Array = []
		for n: Variant in l:
			a.append([(n as Vector2i).x, (n as Vector2i).y])
		ls.append(a)
	# Clés ajoutées au cycle B (toutes optionnelles au chargement) : avenues, civic, lines, applied, budget.
	return {"zone": zone.duplicate(), "owner": owner.duplicate(), "bld": bld.duplicate(), "feature": feature.duplicate(),
		"roads": rk, "sites": sites.duplicate(true), "tier": tier, "growth_cd": growth_cd, "built_npc": built_npc,
		"avenues": av, "civic": civic.duplicate(true), "lines": ls, "applied": applied.duplicate(), "budget": budget.duplicate(), "cost_index": cost_index,
		"treasury": treasury, "credits": credits.duplicate(true), "land_paid": land_paid.duplicate(), "people": people.to_dict(), "rounds": rounds.keys(), "rail": rail.duplicate(), "raises": raises.duplicate(true),
		"sectors": sectors.duplicate(true)}


static func from_dict(d: Dictionary) -> City:
	var c: City = City.new()
	var n: int = parcel_count()
	for pair: Array in [[c.zone, "zone"], [c.owner, "owner"], [c.bld, "bld"], [c.feature, "feature"]]:
		var dst: Array[int] = pair[0]
		var src: Array = d.get(String(pair[1]), []) as Array
		for p: int in mini(n, src.size()):
			dst[p] = int(src[p])
	for k: Variant in (d.get("roads", []) as Array):
		c.roads[int(k)] = true
	var st: Dictionary = d.get("sites", {}) as Dictionary
	for key: Variant in st:
		var s: Dictionary = (st[key] as Dictionary).duplicate(true)
		for f: String in ["owner", "parcel", "cost", "down"]:
			s[f] = int(s.get(f, 0))
		c.sites[str(key)] = s
	c.tier = int(d.get("tier", 0))
	c.cost_index = float(d.get("cost_index", 1.0))
	c.growth_cd = int(d.get("growth_cd", GROWTH_EVERY))
	c.built_npc = int(d.get("built_npc", 0))
	for k2: Variant in (d.get("avenues", []) as Array):
		if c.roads.has(int(k2)):
			c.roads[int(k2)] = ROAD_AVENUE
	var cv: Dictionary = d.get("civic", {}) as Dictionary
	for key2: Variant in cv:
		var e: Dictionary = cv[key2] as Dictionary
		var p: int = int(String(key2))
		if p < 0 or p >= n:
			continue
		c.civic[str(p)] = {"id": String(e.get("id", "parc")), "left": int(e.get("left", 0)), "days": int(e.get("days", 30)),
			"rot": float(e.get("rot", 0.0))}
		c.feature[p] = F_CIVIC
	for rk: Variant in (d.get("rounds", []) as Array):
		c.rounds[int(rk)] = true
	c.sectors = Sectors.from_dict(d.get("sectors", {}) as Dictionary)
	c.raises = (d.get("raises", {}) as Dictionary).duplicate(true)
	var rl: Dictionary = d.get("rail", {}) as Dictionary
	if rl.has("i") and rl.has("j"):
		c.rail = {"i": clampi(int(rl["i"]), 0, NX - 1), "j": clampi(int(rl["j"]), 0, NZ - 1), "left": int(rl.get("left", 0)), "days": int(rl.get("days", RAIL_DAYS))}
	for l: Variant in (d.get("lines", []) as Array):
		var stops: Array = []
		for q: Variant in (l as Array):
			var qa: Array = q as Array
			stops.append(Vector2i(int(qa[0]), int(qa[1])))
		if stops.size() >= 2:
			c.lines.append(stops)
	var ap: Dictionary = d.get("applied", {}) as Dictionary
	for key3: Variant in ap:
		c.applied[String(key3)] = float(ap[key3])
	c.budget = (d.get("budget", {}) as Dictionary).duplicate()
	c.treasury = int(d.get("treasury", TREASURY_START))
	for cr: Variant in (d.get("credits", []) as Array):
		var ce: Dictionary = cr
		c.credits.append({"name": String(ce.get("name", "Équipement")), "left": int(ce.get("left", 0)), "rate": float(ce.get("rate", 4.0)), "monthly": int(ce.get("monthly", 0))})
	for lp: Variant in (d.get("land_paid", {}) as Dictionary):
		c.land_paid[String(lp)] = int((d["land_paid"] as Dictionary)[lp])
	if d.get("people", null) is Dictionary:
		c.people = Population.from_dict(d["people"] as Dictionary)
	return c


# =============================================================================================
# Joueur automatique (équilibrage, captures) : routes, zonage, achats et chantiers
# =============================================================================================

func autoplay(g: Game) -> void:
	# Prolonge le réseau : une rue perpendiculaire depuis un nœud de route existant.
	if g.cash > 15000:
		var keys: Array = roads.keys()
		var k: int = int(keys[g.rng.range_int(0, keys.size() - 1)])
		var a: Vector2i = edge_ends(k)[0]
		var horizontal: bool = k % 2 == 1
		var len: int = g.rng.range_int(2, 4) * (1 if g.rng.next_float() < 0.5 else -1)
		var b: Vector2i = a + (Vector2i(len, 0) if horizontal else Vector2i(0, len))
		b.x = clampi(b.x, 2, NX - 2)
		b.y = clampi(b.y, 2, NZ - 1)
		build_road(g, a, b)
	# Zone les parcelles desservies selon la demande la plus forte.
	var zs: Array[int] = [Z_RES, Z_RES, Z_COM, Z_TOUR, Z_ART]
	var count: int = 0
	for p: int in parcel_count():
		if count >= 5:
			break
		if zone[p] == Z_NONE and owner[p] == COMMUNE and is_empty(p) and buildable[p] and road_access(p) and g.rng.next_float() < 0.5:
			var z: int = zs[g.rng.range_int(0, zs.size() - 1)]
			if demand_tour > demand_res and g.rng.next_float() < 0.5:
				z = Z_TOUR
			set_zone(g, p, z)
			count += 1
	# Équipements publics dans l'ordre des rangs, puis une ligne de navette.
	_autoplay_civic(g)
	# Achète une parcelle desservie et y construit.
	var mine: int = -1
	for p2: int in parcel_count():
		if owner[p2] == PLAYER and is_empty(p2) and road_access(p2):
			mine = p2
			break
	if mine < 0:
		for p3: int in parcel_count():
			if can_buy(p3) == "" and road_access(p3) and g.cash > parcel_price(g, p3) + 70000:
				buy_parcel(g, p3)
				mine = p3
				break
	if mine >= 0:
		var pick: String = "chalet"
		if g.cash > 400000:
			pick = "immeuble"
		elif g.cash < 70000:
			pick = "garage"
		if can_build(g, pick, mine) == "":
			start_build(g, pick, mine, facing(mine))


const AUTO_CIVIC: Array[String] = ["mairie", "dechets", "ecole", "medical", "parc", "poste", "tourisme", "gare", "pompiers", "fetes"]


## Parcelle communale libre et desservie la plus proche du centre (pour un équipement public).
func civic_spot(g: Game, id: String) -> int:
	var best: int = -1
	var best_d: float = INF
	for p: int in parcel_count():
		if owner[p] != COMMUNE or can_build(g, id, p) != "":
			continue
		var dd: float = center(p).distance_to(CENTER)
		if id == "dechets":
			dd = 600.0 - dd   # la déchetterie à l'écart
		if dd < best_d:
			best_d = dd
			best = p
	return best


func _autoplay_civic(g: Game) -> void:
	for id: String in AUTO_CIVIC:
		if has_civic(id, false):
			continue
		if g.cash < int(item(id)["cost"]) + (5000 if id == "mairie" else 30000):
			return
		var p: int = civic_spot(g, id)
		if p >= 0:
			start_build(g, id, p, facing(p))
		return
	if lines.is_empty() and has_civic("mairie") and g.cash > 80000:
		var start: Vector2i = Vector2i(-1, -1)
		var bd: float = INF
		for k: Variant in roads:
			var e: Vector2i = edge_ends(int(k))[0]
			var dd: float = node_pos(e.x, e.y).distance_to(CENTER)
			if dd < bd:
				bd = dd
				start = e
		if start.x < 0:
			return
		# Arrêts : le centre, puis les nœuds les plus éloignés atteignables à 3 et 6 tronçons.
		var far: Vector2i = start
		var mid: Vector2i = start
		for k2: Variant in roads:
			var n: Vector2i = edge_ends(int(k2))[1]
			var r: Array[Vector2i] = road_route(start, n)
			if r.size() > road_route(start, far).size() and r.size() <= 9:
				far = n
				mid = r[r.size() / 2]
		if far != start:
			open_line(g, [start, mid, far] if mid != start and mid != far else [start, far])


## Clientèle des remontées construites par le joueur (lue par sim/population.gd).
func ski_capacity() -> float:
	return domain.ski_demand()
