class_name Catalog
extends RefCounted
## Données de jeu figées : quartiers, types de lots, travaux, artisans, programmes neufs, rivaux, rangs.
## Tous les montants sont en euros (entiers), les surfaces en m². Chiffres inspirés des stations
## haut de gamme des Alpes françaises, simplifiés pour rester lisibles.

# --- Quartiers -----------------------------------------------------------------------------------
const DISTRICTS: Array[Dictionary] = [
	{"id": "front", "name": "Front de neige", "price": 13800, "ski": 1.0, "view": 0.7, "blurb": "Skis aux pieds, au pied des pistes."},
	{"id": "centre", "name": "Centre-village", "price": 11200, "ski": 0.7, "view": 0.5, "blurb": "Commerces, chapelle et vie du village."},
	{"id": "adret", "name": "L'Adret", "price": 12400, "ski": 0.45, "view": 1.0, "blurb": "Versant ensoleillé, vue sur tout le massif."},
	{"id": "granges", "name": "Hameau des Granges", "price": 7600, "ski": 0.3, "view": 0.6, "blurb": "Vieilles fermes à rénover, calme absolu."},
	{"id": "bois", "name": "Les Bois", "price": 9000, "ski": 0.4, "view": 0.55, "blurb": "Clairières constructibles sous les mélèzes."},
]

# --- Types de lots -------------------------------------------------------------------------------
## mult : coefficient de prix au m² ; rentable : peut être loué en meublé de tourisme.
const LOT_KINDS: Dictionary = {
	"studio": {"name": "Studio", "mult": 1.0, "s_min": 18, "s_max": 28},
	"t2": {"name": "Deux-pièces", "mult": 1.0, "s_min": 30, "s_max": 45},
	"t3": {"name": "Trois-pièces", "mult": 1.0, "s_min": 50, "s_max": 70},
	"duplex": {"name": "Duplex", "mult": 1.06, "s_min": 75, "s_max": 110},
	"penthouse": {"name": "Penthouse", "mult": 1.18, "s_min": 110, "s_max": 170},
	"commerce": {"name": "Local commercial", "mult": 0.82, "s_min": 60, "s_max": 140},
	"chalet": {"name": "Chalet", "mult": 1.08, "s_min": 110, "s_max": 190},
	"chalet_luxe": {"name": "Chalet de prestige", "mult": 1.15, "s_min": 240, "s_max": 380},
	"ferme": {"name": "Ancienne ferme", "mult": 0.9, "s_min": 160, "s_max": 260},
	"hotel": {"name": "Hôtel", "mult": 0.82, "s_min": 1400, "s_max": 2200},
	"garage": {"name": "Garage", "mult": 0.34, "s_min": 14, "s_max": 18},
	"parking": {"name": "Place de parking", "mult": 0.21, "s_min": 12, "s_max": 13},
	"venue": {"name": "Établissement", "mult": 0.5, "s_min": 80, "s_max": 400},
}

## Coefficient de valeur selon le standing (1 à 5).
const STANDING_MULT: Array[float] = [0.0, 0.76, 0.88, 1.0, 1.2, 1.46]
const STANDING_NAMES: Array[String] = ["", "Modeste", "Correct", "Confort", "Haut de gamme", "Prestige"]
const DPE_LETTERS: Array[String] = ["A", "B", "C", "D", "E", "F", "G"]
## Coefficient de valeur selon le DPE (index 0 = A).
const DPE_MULT: Array[float] = [1.05, 1.03, 1.0, 0.98, 0.95, 0.9, 0.84]

# --- Travaux -------------------------------------------------------------------------------------
## cost : €/m² ; days : durée de base ; effets appliqués à la livraison.
const WORKS: Array[Dictionary] = [
	{"id": "refresh", "name": "Rafraîchissement", "cost": 260, "days": 12, "cond": 30, "standing": 0, "dpe": 0,
		"blurb": "Peintures, sols, déco. Remet un bien fatigué en état."},
	{"id": "energy", "name": "Isolation et chauffage", "cost": 420, "days": 24, "cond": 10, "standing": 0, "dpe": -3,
		"blurb": "Gagne trois lettres de DPE. Obligatoire pour louer un G."},
	{"id": "full", "name": "Rénovation complète", "cost": 1350, "days": 50, "cond": 100, "standing": 1, "dpe": -2,
		"blurb": "Tout refaire : état neuf et un cran de standing."},
	{"id": "luxe", "name": "Montée en gamme", "cost": 2600, "days": 70, "cond": 100, "standing": 2, "dpe": -1,
		"blurb": "Matériaux nobles, domotique, sauna. Deux crans de standing."},
	{"id": "spa", "name": "Spa et piscine", "cost": 0, "flat": 240000, "days": 45, "cond": 0, "standing": 1, "dpe": 0,
		"blurb": "Réservé aux chalets. Les clientèles aisées en raffolent.", "only": ["chalet", "chalet_luxe", "ferme"]},
	{"id": "extend", "name": "Extension et surélévation", "cost": 1100, "days": 90, "cond": 100, "standing": 0, "dpe": -1,
		"blurb": "+25 % de surface habitable. Permis nécessaire : la mairie doit vous apprécier.", "only": ["chalet", "chalet_luxe", "ferme"]},
	{"id": "split", "name": "Division en deux lots", "cost": 900, "days": 60, "cond": 100, "standing": 0, "dpe": -1,
		"blurb": "Deux logements plus petits, plus faciles à louer et à revendre, au plan optimisé.", "only": ["t3", "duplex", "penthouse", "ferme"]},
	{"id": "convert", "name": "Transformer en logement", "cost": 950, "days": 45, "cond": 100, "standing": 0, "dpe": -1,
		"blurb": "Un local qui ne se loue pas devient un appartement de plain-pied. Un commerce de moins pour la ville.", "only": ["commerce"]},
]

## Artisans : coût, délai, risque d'aléa de chantier (retard + surcoût).
const ARTISANS: Array[Dictionary] = [
	{"id": "eco", "name": "Entreprise économique", "cost": 0.8, "time": 1.15, "risk": 0.45},
	{"id": "local", "name": "Artisans du village", "cost": 1.0, "time": 1.0, "risk": 0.18},
	{"id": "prestige", "name": "Maison Bréval & Fils", "cost": 1.3, "time": 0.8, "risk": 0.05},
]

# --- Programmes neufs ----------------------------------------------------------------------------
## sdp : surface de plancher ; lots : nombre de lots livrés ; kind : type de lot livré.
const PROGRAMS: Array[Dictionary] = [
	{"id": "chalet", "name": "Chalet individuel", "sdp": 170, "lots": 1, "kind": "chalet", "floors": 2, "days": 150, "rank": 0,
		"mairie": 0, "blurb": "Un chalet familial bois et pierre."},
	{"id": "chalet_luxe", "name": "Chalet de prestige", "sdp": 320, "lots": 1, "kind": "chalet_luxe", "floors": 3, "days": 210, "rank": 1,
		"mairie": -4, "blurb": "Spa, cinéma, ascenseur. Pour la clientèle internationale."},
	{"id": "saisonniers", "name": "Logements saisonniers", "sdp": 360, "lots": 12, "kind": "studio", "floors": 3, "days": 170, "rank": 0,
		"mairie": 14, "max_standing": 3, "blurb": "Petite marge, mais la mairie vous adore."},
	{"id": "collectif", "name": "Petit collectif", "sdp": 520, "lots": 8, "kind": "t3", "floors": 3, "days": 220, "rank": 2,
		"mairie": 2, "blurb": "Huit appartements autour d'une cage d'escalier en mélèze."},
	{"id": "residence", "name": "Résidence de standing", "sdp": 1100, "lots": 14, "kind": "duplex", "floors": 4, "days": 300, "rank": 3,
		"mairie": -2, "blurb": "Piscine intérieure, conciergerie, parkings couverts."},
	{"id": "social", "name": "Résidence sociale", "sdp": 600, "lots": 16, "kind": "studio", "floors": 4, "days": 200, "rank": 1,
		"mairie": 22, "max_standing": 2, "subsidy": 0.3, "social": true,
		"blurb": "Studios à loyer plafonné pour saisonniers et jeunes. La mairie paie 30 % du chantier."},
	{"id": "parking", "name": "Parking souterrain", "sdp": 640, "lots": 32, "kind": "parking", "floors": 1, "days": 160, "rank": 1,
		"mairie": 8, "max_standing": 3, "cost_mult": 0.3, "blurb": "Trente-deux places couvertes, louées à l'année. Très demandé."},
	{"id": "patinoire", "name": "Patinoire couverte", "sdp": 1200, "lots": 1, "kind": "venue", "venture": "patinoire", "floors": 2,
		"days": 180, "rank": 2, "mairie": 10, "max_standing": 3, "cost_mult": 0.35, "blurb": "Glace, guirlandes et vin chaud : la station gagne en attrait."},
	{"id": "spa", "name": "Spa et bien-être", "sdp": 420, "lots": 1, "kind": "venue", "venture": "spa", "floors": 2, "days": 170,
		"rank": 2, "mairie": 0, "cost_mult": 0.9, "blurb": "Bassins chauds, saunas, soins. Ouvert hiver comme été."},
	{"id": "palace", "name": "Résidence palace", "sdp": 1600, "lots": 8, "kind": "penthouse", "floors": 5, "days": 360, "rank": 3,
		"mairie": -8, "min_standing": 5, "pool": true,
		"blurb": "Huit appartements de 180 m² avec piscine, majordome et voiturier. Le sommet du marché."},
]
## Coût de construction au m² selon le standing visé (1 à 5).
const BUILD_COST: Dictionary = {1: 2300, 2: 2700, 3: 3300, 4: 4300, 5: 5900}

# --- Activités commerciales ----------------------------------------------------------------------
## open : coût de création (aménagement, matériel) ; staff : salariés à effectif normal ; peak : chiffre d'affaires
## d'un mois de pleine saison (gamme soignée, bonne note) ; cogs : achats (part du CA) ; fixed : charges fixes
## par mois ; attract : apport à l'attractivité de la station ; loc : ce qui fait un bon emplacement ;
## season : profil de fréquentation par mois (0 = janvier) ; wall : coefficient de prix des murs.
const VENTURES: Array[Dictionary] = [
	{"id": "boulangerie", "name": "Boulangerie", "open": 90000, "staff": 7, "peak": 60000, "cogs": 0.34, "fixed": 2600,
		"attract": 0.6, "loc": "village", "wall": 0.8, "s_min": 70, "s_max": 110,
		"season": [0.85, 1.0, 0.85, 0.6, 0.35, 0.45, 0.7, 0.75, 0.4, 0.35, 0.4, 0.9],
		"blurb": "Pain, viennoiseries et sandwichs : ouverte toute l'année."},
	{"id": "bar", "name": "Bar après-ski", "open": 160000, "staff": 15, "peak": 170000, "cogs": 0.28, "fixed": 6000,
		"attract": 1.2, "loc": "ski", "wall": 0.8, "s_min": 100, "s_max": 160,
		"season": [0.85, 1.0, 0.85, 0.45, 0.05, 0.15, 0.35, 0.4, 0.1, 0.05, 0.12, 0.8],
		"blurb": "Terrasse au soleil, musique et vin chaud au retour des pistes."},
	{"id": "skishop", "name": "Location de skis", "open": 260000, "staff": 16, "peak": 220000, "cogs": 0.3, "fixed": 7000,
		"attract": 0.8, "loc": "ski", "wall": 0.85, "s_min": 90, "s_max": 150,
		"season": [0.9, 1.0, 0.85, 0.4, 0.0, 0.05, 0.15, 0.18, 0.02, 0.0, 0.1, 0.85],
		"blurb": "Skis, chaussures, casques. Tout se joue de décembre à avril."},
	{"id": "resto", "name": "Restaurant d'altitude", "open": 380000, "staff": 19, "peak": 200000, "cogs": 0.3, "fixed": 10000,
		"attract": 1.6, "loc": "view", "wall": 0.75, "s_min": 200, "s_max": 300,
		"season": [0.85, 1.0, 0.85, 0.45, 0.05, 0.3, 0.6, 0.65, 0.2, 0.05, 0.1, 0.8],
		"blurb": "Grande terrasse face au massif, cuisine de montagne."},
	{"id": "spa", "name": "Spa et bien-être", "open": 650000, "staff": 22, "peak": 160000, "cogs": 0.12, "fixed": 15000,
		"attract": 1.8, "loc": "view", "wall": 0.6, "s_min": 350, "s_max": 500,
		"season": [0.85, 1.0, 0.85, 0.5, 0.25, 0.45, 0.75, 0.8, 0.4, 0.25, 0.3, 0.85],
		"blurb": "Bassins, hammam et soins : les clients aisés adorent."},
	{"id": "patinoire", "name": "Patinoire", "open": 900000, "staff": 10, "peak": 95000, "cogs": 0.06, "fixed": 15000,
		"attract": 3.0, "loc": "village", "wall": 0.1, "s_min": 1000, "s_max": 1400,
		"season": [0.9, 1.0, 0.8, 0.35, 0.0, 0.1, 0.45, 0.5, 0.05, 0.0, 0.2, 0.9],
		"blurb": "Peu rentable seule, mais elle rend la station plus désirable."},
]
const VENTURE_WAGE: int = 3400                         ## coût mensuel d'un salarié (charges comprises)
const GAMME_NAMES: Array[String] = ["", "Simple", "Soignée", "Haut de gamme"]
const STAFF_NAMES: Array[String] = ["", "Réduit", "Normal", "Renforcé"]

# --- Placements financiers -----------------------------------------------------------------------
## mu : rendement annuel moyen ; sigma : volatilité annuelle ; crash : probabilité annuelle d'un krach ;
## snow : sensibilité à la saison et à l'attractivité de la station.
const ASSETS: Array[Dictionary] = [
	{"id": "index", "name": "Indice Europe 50", "short": "Indice", "start": 250.0, "mu": 0.06, "sigma": 0.16, "crash": 0.08, "snow": 0.0,
		"blurb": "Un fonds qui suit les 50 plus grandes sociétés européennes. Le placement de long terme par excellence."},
	{"id": "crs", "name": "Remontées du Sorbier", "short": "Remontées", "start": 184.0, "mu": 0.05, "sigma": 0.26, "crash": 0.04, "snow": 1.0,
		"blurb": "La Compagnie des Remontées exploite les pistes de Val Sorbier. Monte avec la neige et l'attrait de la station."},
	{"id": "har", "name": "Hôtels Alpins Réunis", "short": "Hôtels", "start": 146.0, "mu": 0.05, "sigma": 0.22, "crash": 0.04, "snow": 0.6,
		"blurb": "Trente hôtels dans les Alpes. Suit la fréquentation touristique."},
	{"id": "glisse", "name": "Glisse et Compagnie", "short": "Glisse", "start": 112.0, "mu": 0.07, "sigma": 0.34, "crash": 0.05, "snow": 0.8,
		"blurb": "Fabricant de skis et de chaussures. Nerveux : de beaux gains comme de vraies chutes."},
	{"id": "monde", "name": "Fonds Monde", "short": "Monde", "start": 96.0, "mu": 0.055, "sigma": 0.13, "crash": 0.0, "snow": 0.0,
		"blurb": "Mille cinq cents entreprises de tous les continents dans une seule part. Le plus diversifié, donc le plus calme des fonds d'actions."},
	{"id": "fonciere", "name": "Foncière des Alpes", "short": "Foncière", "start": 78.0, "mu": 0.02, "sigma": 0.15, "crash": 0.02, "snow": 0.2,
		"blurb": "De l'immobilier sans les travaux : bureaux, commerces et résidences louées. Verse l'essentiel de ses loyers, souffre quand les taux montent."},
	{"id": "hydro", "name": "Énergie des Vallées", "short": "Énergie", "start": 63.0, "mu": 0.02, "sigma": 0.14, "crash": 0.02, "snow": 0.1,
		"blurb": "Barrages et petites centrales de montagne. Un cours tranquille et un dividende régulier."},
	{"id": "banque", "name": "Banque des Cimes", "short": "Banque", "start": 41.0, "mu": 0.03, "sigma": 0.24, "crash": 0.05, "snow": 0.0,
		"blurb": "Votre propre banquier, coté en bourse. Gagne plus quand les taux montent, chute fort pendant les krachs."},
	{"id": "or", "name": "Or", "short": "Or", "start": 172.0, "mu": 0.03, "sigma": 0.14, "crash": 0.0, "snow": 0.0,
		"blurb": "Ne verse rien, mais monte souvent quand tout le reste tombe. Une petite part calme un portefeuille."},
	{"id": "neo", "name": "Altitude Tech", "short": "Tech", "start": 34.0, "mu": 0.09, "sigma": 0.48, "crash": 0.18, "snow": 0.2,
		"blurb": "Jeune pousse de drones et de capteurs de neige. Peut doubler comme perdre la moitié : seulement ce que vous acceptez de perdre."},
]
## Famille, dividende annuel, réaction aux taux (pour un point de hausse), réaction à un krach (1 = comme l'indice).
const ASSET_MORE: Dictionary = {
	"index": ["Fonds", 0.018, -0.04, 1.0], "monde": ["Fonds", 0.016, -0.03, 0.9],
	"crs": ["Montagne", 0.025, -0.03, 0.8], "har": ["Montagne", 0.022, -0.04, 0.9], "glisse": ["Montagne", 0.0, -0.03, 0.9],
	"fonciere": ["Rendement", 0.052, -0.09, 0.6], "hydro": ["Rendement", 0.044, -0.03, 0.4], "banque": ["Rendement", 0.048, 0.05, 1.3],
	"or": ["Refuge", 0.0, -0.02, -0.35], "neo": ["Audacieux", 0.0, -0.08, 1.4],
}
const ASSET_FAMILIES: Array[String] = ["Fonds", "Rendement", "Montagne", "Refuge", "Audacieux"]
## Obligations : durée en jours, nom, écart avec le taux directeur (points).
const BOND_KINDS: Array[Array] = [[360, "1 an", -0.9], [1080, "3 ans", -0.4], [1800, "5 ans", 0.0]]
const BROKER_FEE: float = 0.005       ## frais de courtage
const BROKER_MIN: int = 5
const FLAT_TAX: float = 0.3           ## prélèvement forfaitaire sur les plus-values et intérêts
const LIVRET_RATE: float = 0.02       ## livret d'épargne, net d'impôt
const LIVRET_CAP: int = 22950
const BOND_DAYS: int = 360

# --- Rivaux --------------------------------------------------------------------------------------
const RIVALS: Array[Dictionary] = [
	{"id": "valbrune", "name": "Groupe Valbrune", "who": "Foncière de luxe", "cash": 9000000, "taste": "luxe", "cap": 1.02,
		"lead": "Armand Valbrune", "nerve": 0.85, "temper": "Hôtelier de père en fils, il ne lâche jamais un bien de prestige.", "zones": [3], "builds": ["hotel", "residence", "chalet_luxe"], "deal": [0.13, 0.86]},
	{"id": "orsat", "name": "Hélène Orsat", "who": "Marchande de biens", "cash": 2600000, "taste": "deal", "cap": 0.9,
		"lead": "Hélène Orsat", "nerve": 0.35, "temper": "Elle achète vite, revend vite, et sait partir quand le prix monte.", "zones": [1, 2], "builds": ["immeuble", "commerce"], "deal": [0.18, 0.76]},
	{"id": "lac", "name": "Foncière du Lac", "who": "Investisseur de rendement", "cash": 5200000, "taste": "yield", "cap": 0.97,
		"lead": "Agathe Lenoir", "nerve": 0.55, "temper": "Prudente et patiente : des loyers sûrs, jamais un euro de trop.", "zones": [1], "builds": ["immeuble", "residence"], "deal": [0.08, 0.96]},
	{"id": "morel", "name": "Morel Promotion", "who": "Promoteur agressif", "cash": 4800000, "taste": "land", "cap": 1.0,
		"lead": "Bastien Morel", "nerve": 0.65, "temper": "Il rafle les terrains, construit partout et s'endette sans trembler.", "zones": [1, 3], "builds": ["immeuble", "residence", "chalet"], "deal": [0.26, 0.68]},
	{"id": "ravel", "name": "Industries Ravel", "who": "Groupe industriel", "cash": 5600000, "taste": "firm", "cap": 0.95,
		"lead": "Sofia Ravel", "nerve": 0.75, "temper": "Elle rachète les ateliers de la vallée, un par un.", "zones": [4], "builds": ["commerce", "immeuble"], "deal": [0.15, 0.84]},
	{"id": "carrel", "name": "Maison Carrel", "who": "Vieille famille du pays", "cash": 2200000, "taste": "local", "cap": 0.98,
		"lead": "Gaston Carrel", "nerve": 0.5, "temper": "Chez lui depuis cinq générations. Il se vexe vite, mais il tient parole.", "zones": [1, 2], "builds": ["chalet", "commerce"], "deal": [0.11, 0.92]},
]

# --- Rangs ---------------------------------------------------------------------------------------
const RANKS: Array[Dictionary] = [
	{"name": "Petit propriétaire", "worth": 0},
	{"name": "Investisseur", "worth": 300000},
	{"name": "Marchand de biens", "worth": 1000000},
	{"name": "Promoteur", "worth": 3000000},
	{"name": "Magnat des cimes", "worth": 10000000},
]

# --- Saison --------------------------------------------------------------------------------------
## Demande de location saisonnière par mois (0 = janvier).
const SEASON_DEMAND: Array[float] = [0.78, 1.0, 0.8, 0.42, 0.04, 0.16, 0.5, 0.58, 0.12, 0.06, 0.14, 0.86]
const MONTH_NAMES: Array[String] = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août",
	"septembre", "octobre", "novembre", "décembre"]
const MONTH_SHORT: Array[String] = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
const DAYS_PER_MONTH: int = 30

# --- Règles financières --------------------------------------------------------------------------
const NOTARY_OLD: float = 0.075
const NOTARY_NEW: float = 0.025
const AGENCY_SALE: float = 0.04
const DOWN_MIN: float = 0.1
const DEBT_RATIO: float = 0.4
const SALARY: int = 5200
const START_CASH: int = 110000
const START_RATE: float = 3.4
const RENT_TAX: float = 0.3
const GAIN_TAX: float = 0.362
const GAIN_ABATE_PER_YEAR: float = 0.15
const OVERDRAFT_RATE: float = 0.09
const OVERDRAFT_LIMIT: int = -60000
const CHARGES_M2_YEAR: int = 48       ## copropriété + taxe foncière, €/m²/an
const SEASON_COSTS: float = 0.22       ## ménage, linge, plateformes (saisonnier direct)
const CONCIERGE_FEE: float = 0.3       ## conciergerie de luxe (tout compris)


static func district(id: String) -> Dictionary:
	for d: Dictionary in DISTRICTS:
		if d["id"] == id:
			return d
	return DISTRICTS[1]


static func district_index(id: String) -> int:
	for i: int in DISTRICTS.size():
		if DISTRICTS[i]["id"] == id:
			return i
	return 1


static func work(id: String) -> Dictionary:
	for w: Dictionary in WORKS:
		if w["id"] == id:
			return w
	return WORKS[0]


static func program(id: String) -> Dictionary:
	for p: Dictionary in PROGRAMS:
		if p["id"] == id:
			return p
	return PROGRAMS[0]


static func venture(id: String) -> Dictionary:
	for v: Dictionary in VENTURES:
		if v["id"] == id:
			return v
	return VENTURES[0]


static func asset(id: String) -> Dictionary:
	for a: Dictionary in ASSETS:
		if a["id"] == id:
			return a
	return ASSETS[0]


static func kind_name(kind: String) -> String:
	return String((LOT_KINDS.get(kind, {"name": kind}) as Dictionary)["name"])


static func rank_for(worth: int) -> int:
	var r: int = 0
	for i: int in RANKS.size():
		if worth >= int(RANKS[i]["worth"]):
			r = i
	return r


## Mensualité d'un prêt amortissable (taux annuel en %, durée en années).
static func monthly_payment(principal: int, rate_pct: float, years: int) -> int:
	if principal <= 0:
		return 0
	var n: int = years * 12
	var r: float = rate_pct / 100.0 / 12.0
	if r <= 0.0:
		return ceili(float(principal) / float(n))
	return ceili(float(principal) * r / (1.0 - pow(1.0 + r, -float(n))))


## Montant lisible : « 1,25 M€ », « 245 000 € ».
## « 1 jour », « 3 jours ».
static func days(n: int) -> String:
	return "%d jour" % n if n <= 1 else "%d jours" % n


## « depuis aujourd'hui », « depuis 3 jours ».
static func days_ago(n: int) -> String:
	return "depuis aujourd'hui" if n <= 0 else "depuis " + days(n)


## Montant en sortie : « −1 200 € », ou « 0 € » si nul.
static func neg(v: int) -> String:
	return "0 €" if v == 0 else "−" + money(v)


static func money(v: int) -> String:
	var neg: bool = v < 0
	var a: int = absi(v)
	var s: String
	if a >= 1000000:
		var m: float = float(a) / 1000000.0
		s = (("%.2f" % m) if m < 10.0 else ("%.1f" % m)).replace(".", ",") + " M€"
	else:
		s = group(a) + " €"
	return ("−" if neg else "") + s


## 1234567 -> « 1 234 567 » (espaces fines insécables).
static func group(v: int) -> String:
	var s: String = str(absi(v))
	var out: String = ""
	var n: int = s.length()
	for i: int in n:
		out += s[i]
		var left: int = n - 1 - i
		if left > 0 and left % 3 == 0:
			out += " "
	return ("−" if v < 0 else "") + out


static func pct(v: float, digits: int = 0) -> String:
	var fmt: String = "%." + str(digits) + "f"
	return (fmt % (v * 100.0)).replace(".", ",") + " %"
