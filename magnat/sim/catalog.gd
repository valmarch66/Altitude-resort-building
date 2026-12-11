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
]
## Coût de construction au m² selon le standing visé (3, 4, 5).
const BUILD_COST: Dictionary = {3: 3300, 4: 4300, 5: 5900}

# --- Rivaux --------------------------------------------------------------------------------------
const RIVALS: Array[Dictionary] = [
	{"id": "valbrune", "name": "Groupe Valbrune", "who": "Foncière de luxe", "cash": 9000000, "taste": "luxe", "cap": 1.02},
	{"id": "orsat", "name": "Hélène Orsat", "who": "Marchande de biens", "cash": 2600000, "taste": "deal", "cap": 0.9},
	{"id": "lac", "name": "Foncière du Lac", "who": "Investisseur de rendement", "cash": 5200000, "taste": "yield", "cap": 0.97},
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
