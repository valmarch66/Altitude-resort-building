class_name ObjectiveCatalog
extends RefCounted
## Chaîne d'objectifs guidés (données pures). Dix paliers : les étoiles de la station sont le nombre
## de paliers terminés (Progression.tier(), 0 à 10) affiché en 5 étoiles au plus, puis en rangs 1 à 5
## (paliers 6 à 10, liés au domaine : secteurs achetés, kilomètres de pistes, noires, fréquentation). À partir du palier 2, chaque palier se termine par
## un objectif « Skieurs contents » : une journée complète assez fréquentée avec une satisfaction
## suffisante (grandeur happy_day.<visiteurs minimum>, cible = satisfaction en %).
## Les objectifs se suivent dans l'ordre de CHAIN. Un objectif « optional » (bonus) rapporte sa récompense
## mais ne compte pas pour finir le palier : il avance en parallèle, jamais bloquant.
## Une grandeur peut accepter plusieurs façons de réussir : « linked.red|linked.black » (la meilleure compte).
##
## Champs d'un objectif :
##   id      : identifiant stable (sauvegarde)
##   tier    : palier (1..5) auquel il appartient
##   title   : titre court (≤ 24 caractères, pour un bouton ou une ligne)
##   desc    : consigne concrète, à l'impératif (« Construis un téléski depuis le village »)
##   metric  : grandeur mesurée (voir Progression.metric_value)
##   target  : seuil à atteindre (≥)
##   reward  : récompense en argent, versée une seule fois
##   unlocks : fonctionnalités débloquées à la réussite (voir LOCKABLE)
##   optional: (facultatif) bonus hors palier : jamais objectif principal, ne bloque rien

## Fonctionnalités verrouillées en début de partie. Toute autre clé passée à is_unlocked() est libre.
const LOCKABLE: Dictionary = {
	"lift_chair": "Télésiège",
	"building_level_2": "Bâtiments niveau 2",
	"ticket_price": "Réglage du prix du forfait",
	"building_level_3": "Bâtiments niveau 3",
	"building_school": "École de ski",
	# Étape 6 (contenu) : nouvelles remontées, nouveaux bâtiments, niveaux 4 et 5.
	"lift_carpet": "Tapis débutant",
	"lift_gondola": "Télécabine",
	"lift_cable_car": "Téléphérique",
	"building_first_aid": "Poste de secours",
	"building_sport_shop": "Magasin de sport",
	"building_apres_ski": "Bar après-ski",
	"building_residence": "Résidence de tourisme",
	"building_shuttle": "Gare des navettes",
	"building_altitude_restaurant": "Restaurant d'altitude",
	"building_luxury_hotel": "Hôtel de luxe",
	"building_aquatic": "Centre aquatique",
	"building_level_4": "Bâtiments niveau 4",
	"building_level_5": "Bâtiments niveau 5",
	"building_snowmobile": "Base motoneige",
}

## Nom et sous-titre des paliers (index = palier, 1..5).
const TIERS: Array[Dictionary] = [
	{},
	{"name": "Premiers pas", "goal": "Ouvre ta station et accueille tes premiers skieurs."},
	{"name": "Le village s'anime", "goal": "Nourris tes skieurs et varie les pistes."},
	{"name": "Vraie station", "goal": "Télésiège, location, école : place aux familles."},
	{"name": "Grand domaine", "goal": "Des pistes pour tous les niveaux et des comptes au vert."},
	{"name": "Station de légende", "goal": "Le domaine dont tout le monde parle."},
	# Paliers 6 à 10 (rangs, après 5/5 étoiles) : agrandir le domaine et le remplir.
	{"name": "Station réputée", "goal": "Agrandis le domaine : un nouveau secteur et des kilomètres de pistes."},
	{"name": "Station internationale", "goal": "Deux secteurs de plus, des noires et du monde."},
	{"name": "Grand domaine relié", "goal": "Tout le domaine ouvert, des pistes partout."},
	{"name": "Station olympique", "goal": "Une station capable d'accueillir le monde entier."},
	{"name": "Station mythique", "goal": "Le sommet de ta carrière de bâtisseur."},
]

## Étoiles affichées : 5 au plus ; au-delà, chaque palier terminé donne un rang (1 à 5).
const MAX_STARS: int = 5

const CHAIN: Array[Dictionary] = [
	# --- Palier 1 : Premiers pas ---
	{"id": "tickets_ready", "tier": 1, "title": "Billetterie prête",
		"desc": "Ta billetterie vend les forfaits au village : elle est déjà ouverte.",
		"metric": "buildings.tickets", "target": 1, "reward": 500, "unlocks": []},
	{"id": "first_tbar", "tier": 1, "title": "Premier téléski",
		"desc": "Touche Remontées et trace un téléski depuis le village vers la pente.",
		"metric": "lifts.tbar", "target": 1, "reward": 3000, "unlocks": ["lift_chair"]},
	{"id": "first_piste", "tier": 1, "title": "Première descente",
		"desc": "Touche Pistes et glisse le doigt du sommet du téléski jusqu'à son pied. Toutes les couleurs comptent.",
		"metric": "linked.total", "target": 1, "reward": 2000, "unlocks": []},
	{"id": "open_day", "tier": 1, "title": "Ouverture !",
		"desc": "Lance le temps : les remontées ouvrent et les skieurs arrivent.",
		"metric": "lifts_opened", "target": 1, "reward": 1000, "unlocks": ["lift_carpet"]},
	{"id": "visitors_50", "tier": 1, "title": "50 skieurs",
		"desc": "Accueille 50 visiteurs dans la même journée.",
		"metric": "best_visitors", "target": 50, "reward": 2500, "unlocks": ["building_first_aid"]},
	{"id": "first_day", "tier": 1, "title": "Première journée",
		"desc": "Va jusqu'à 17 h 30 et lis le bilan de ta journée.",
		"metric": "days_completed", "target": 1, "reward": 1500, "unlocks": ["ticket_price"]},
	{"id": "first_green", "tier": 1, "optional": true, "title": "Bonus : piste verte",
		"desc": "Bonus : une piste verte pour les débutants (pente de 25 % au plus). Descends en lacets, en travers de la pente : la barre affiche la couleur pendant le tracé.",
		"metric": "linked.green", "target": 1, "reward": 2000, "unlocks": []},
	# --- Palier 2 : Le village s'anime ---
	{"id": "restaurant", "tier": 2, "title": "Un bon repas",
		"desc": "Ouvre Village et construis un restaurant près des pistes.",
		"metric": "buildings.restaurant", "target": 1, "reward": 3000, "unlocks": ["building_level_2", "building_sport_shop"]},
	{"id": "two_colors", "tier": 2, "title": "Pistes variées",
		"desc": "Relie des pistes de 2 couleurs différentes à tes remontées : une pente plus douce ou plus raide change la couleur.",
		"metric": "linked.colors", "target": 2, "reward": 3000, "unlocks": []},
	{"id": "ticket_price", "tier": 2, "title": "Le juste prix",
		"desc": "Dans le bilan du soir, ajuste le prix du forfait avec – ou +.",
		"metric": "ticket_price_changed", "target": 1, "reward": 1000, "unlocks": []},
	{"id": "visitors_150", "tier": 2, "title": "150 skieurs",
		"desc": "Accueille 150 visiteurs dans la même journée.",
		"metric": "best_visitors", "target": 150, "reward": 4000, "unlocks": []},
	{"id": "happy_60", "tier": 2, "title": "Skieurs contents",
		"desc": "Termine une journée d'au moins 80 visiteurs avec une satisfaction de 60 % ou plus.",
		"metric": "happy_day.80", "target": 60, "reward": 5000, "unlocks": ["building_level_3", "building_school", "building_apres_ski"]},
	{"id": "first_blue", "tier": 2, "optional": true, "title": "Bonus : piste bleue",
		"desc": "Bonus : monte plus haut dans la combe : pose un télésiège jusqu'à mi-pente, puis descends à son pied. Une bleue demande un passage à plus de 25 % (au-delà de 40 %, elle devient rouge).",
		"metric": "linked.blue", "target": 1, "reward": 3000, "unlocks": []},
	# --- Palier 3 : Vraie station ---
	{"id": "first_chair", "tier": 3, "title": "Télésiège",
		"desc": "Construis un télésiège : il monte plus haut et transporte deux fois plus.",
		"metric": "lifts.chair", "target": 1, "reward": 6000, "unlocks": []},
	{"id": "rental", "tier": 3, "title": "Location de skis",
		"desc": "Construis une location de skis pour équiper les visiteurs.",
		"metric": "buildings.rental", "target": 1, "reward": 3000, "unlocks": []},
	{"id": "upgrade_2", "tier": 3, "title": "Rénovation",
		"desc": "Touche un bâtiment du village et améliore-le au niveau 2.",
		"metric": "max_building_level", "target": 2, "reward": 4000, "unlocks": []},
	{"id": "school", "tier": 3, "title": "École de ski",
		"desc": "Construis une école de ski pour attirer les familles.",
		"metric": "buildings.school", "target": 1, "reward": 4000, "unlocks": ["building_residence"]},
	{"id": "happy_70", "tier": 3, "title": "Skieurs ravis",
		"desc": "Termine une journée d'au moins 150 visiteurs avec une satisfaction de 70 % ou plus.",
		"metric": "happy_day.150", "target": 70, "reward": 8000, "unlocks": ["building_shuttle", "building_snowmobile"]},
	# --- Palier 4 : Grand domaine ---
	{"id": "first_red", "tier": 4, "title": "Piste sportive",
		"desc": "Relie une piste rouge ou noire à une remontée : descends droit dans une pente de plus de 40 %. Les pentes raides sont dans les secteurs à acheter (Combe Noire, Les Crêtes, haut du Versant Soleil).",
		"metric": "linked.red|linked.black", "target": 1, "reward": 6000, "unlocks": []},
	{"id": "pistes_6", "tier": 4, "title": "Six pistes",
		"desc": "Relie 6 pistes à tes remontées.",
		"metric": "linked.total", "target": 6, "reward": 8000, "unlocks": []},
	{"id": "profit_5000", "tier": 4, "title": "Journée rentable",
		"desc": "Termine une journée avec au moins 5 000 de bénéfice.",
		"metric": "profit_last_day", "target": 5000, "reward": 8000, "unlocks": []},
	{"id": "visitors_400", "tier": 4, "title": "400 skieurs",
		"desc": "Accueille 400 visiteurs dans la même journée.",
		"metric": "best_visitors", "target": 400, "reward": 10000, "unlocks": ["lift_gondola"]},
	{"id": "happy_75", "tier": 4, "title": "Réputation solide",
		"desc": "Termine une journée d'au moins 300 visiteurs avec une satisfaction de 75 % ou plus.",
		"metric": "happy_day.300", "target": 75, "reward": 15000, "unlocks": ["building_altitude_restaurant"]},
	# --- Palier 5 : Station de légende ---
	{"id": "first_black", "tier": 5, "title": "Mur noir",
		"desc": "Trace une piste très raide reliée à une remontée : elle sera noire (mur de la Combe Noire ou haut des Crêtes).",
		"metric": "linked.black", "target": 1, "reward": 10000, "unlocks": []},
	{"id": "upgrade_3", "tier": 5, "title": "Prestige",
		"desc": "Améliore un bâtiment au niveau 3.",
		"metric": "max_building_level", "target": 3, "reward": 12000, "unlocks": ["building_level_4"]},
	{"id": "visitors_800", "tier": 5, "title": "800 skieurs",
		"desc": "Accueille 800 visiteurs dans la même journée.",
		"metric": "best_visitors", "target": 800, "reward": 15000, "unlocks": []},
	{"id": "happy_85", "tier": 5, "title": "Station de rêve",
		"desc": "Termine une journée d'au moins 600 visiteurs avec une satisfaction de 85 % ou plus.",
		"metric": "happy_day.600", "target": 85, "reward": 30000, "unlocks": ["building_luxury_hotel"]},
	# --- Palier 6 (rang 1) : Station réputée ---
	{"id": "buy_sector_1", "tier": 6, "title": "Nouveau secteur",
		"desc": "Touche le panneau d'un secteur grisé (Versant Soleil, Combe Noire, Les Crêtes) et achète-le.",
		"metric": "sectors_owned", "target": 1, "reward": 15000, "unlocks": ["lift_cable_car"]},
	{"id": "km_5", "tier": 6, "title": "5 km de pistes",
		"desc": "Relie 5 km de pistes au total à tes remontées.",
		"metric": "pistes_length_m", "target": 5000, "reward": 15000, "unlocks": []},
	{"id": "visitors_1000", "tier": 6, "title": "1 000 skieurs",
		"desc": "Accueille 1 000 visiteurs dans la même journée.",
		"metric": "best_visitors", "target": 1000, "reward": 20000, "unlocks": []},
	{"id": "happy_r1", "tier": 6, "title": "Réputation établie",
		"desc": "Termine une journée d'au moins 800 visiteurs avec une satisfaction de 86 % ou plus.",
		"metric": "happy_day.800", "target": 86, "reward": 30000, "unlocks": ["building_aquatic"]},
	# --- Palier 7 (rang 2) : Station internationale ---
	{"id": "buy_sector_2", "tier": 7, "title": "Deux secteurs",
		"desc": "Achète un deuxième secteur du domaine.",
		"metric": "sectors_owned", "target": 2, "reward": 20000, "unlocks": []},
	{"id": "blacks_3", "tier": 7, "title": "Trois noires",
		"desc": "Relie 3 pistes noires à tes remontées (Combe Noire, Les Crêtes).",
		"metric": "linked.black", "target": 3, "reward": 20000, "unlocks": []},
	{"id": "snowpark", "tier": 7, "title": "Snowpark",
		"desc": "Pose un snowpark (modules et tremplins) sur une piste verte ou bleue.",
		"metric": "zones.snowpark", "target": 1, "reward": 15000, "unlocks": []},
	{"id": "lifts_8", "tier": 7, "title": "Huit remontées",
		"desc": "Construis 8 remontées en tout.",
		"metric": "lifts.total", "target": 8, "reward": 20000, "unlocks": []},
	{"id": "happy_r2", "tier": 7, "title": "Skieurs du monde",
		"desc": "Termine une journée d'au moins 1 100 visiteurs avec une satisfaction de 87 % ou plus.",
		"metric": "happy_day.1100", "target": 87, "reward": 40000, "unlocks": []},
	# --- Palier 8 (rang 3) : Grand domaine relié ---
	{"id": "buy_sector_3", "tier": 8, "title": "Domaine complet",
		"desc": "Achète tous les secteurs : le domaine entier est ouvert.",
		"metric": "sectors_owned", "target": 3, "reward": 30000, "unlocks": []},
	{"id": "km_15", "tier": 8, "title": "15 km de pistes",
		"desc": "Relie 15 km de pistes au total à tes remontées.",
		"metric": "pistes_length_m", "target": 15000, "reward": 30000, "unlocks": []},
	{"id": "stadium", "tier": 8, "title": "Stade de slalom",
		"desc": "Pose un stade de slalom géant (portes) sur une piste rouge ou noire.",
		"metric": "zones.stadium", "target": 1, "reward": 20000, "unlocks": []},
	{"id": "profit_20000", "tier": 8, "title": "Grosse journée",
		"desc": "Termine une journée avec au moins 20 000 de bénéfice.",
		"metric": "profit_last_day", "target": 20000, "reward": 30000, "unlocks": []},
	{"id": "happy_r3", "tier": 8, "title": "Domaine de rêve",
		"desc": "Termine une journée d'au moins 1 400 visiteurs avec une satisfaction de 88 % ou plus.",
		"metric": "happy_day.1400", "target": 88, "reward": 50000, "unlocks": ["building_level_5"]},
	# --- Palier 9 (rang 4) : Station olympique ---
	{"id": "pistes_25", "tier": 9, "title": "25 pistes",
		"desc": "Relie 25 pistes à tes remontées.",
		"metric": "linked.total", "target": 25, "reward": 40000, "unlocks": []},
	{"id": "visitors_1800", "tier": 9, "title": "1 800 skieurs",
		"desc": "Accueille 1 800 visiteurs dans la même journée.",
		"metric": "best_visitors", "target": 1800, "reward": 40000, "unlocks": []},
	{"id": "happy_r4", "tier": 9, "title": "Accueil olympique",
		"desc": "Termine une journée d'au moins 1 700 visiteurs avec une satisfaction de 89 % ou plus.",
		"metric": "happy_day.1700", "target": 89, "reward": 60000, "unlocks": []},
	# --- Palier 10 (rang 5) : Station mythique ---
	{"id": "km_30", "tier": 10, "title": "30 km de pistes",
		"desc": "Relie 30 km de pistes au total à tes remontées.",
		"metric": "pistes_length_m", "target": 30000, "reward": 50000, "unlocks": []},
	{"id": "visitors_2500", "tier": 10, "title": "2 500 skieurs",
		"desc": "Accueille 2 500 visiteurs dans la même journée.",
		"metric": "best_visitors", "target": 2500, "reward": 60000, "unlocks": []},
	{"id": "happy_r5", "tier": 10, "title": "Légende vivante",
		"desc": "Termine une journée d'au moins 2 200 visiteurs avec une satisfaction de 90 % ou plus.",
		"metric": "happy_day.2200", "target": 90, "reward": 100000, "unlocks": []},
]


static func tier_count() -> int:
	return TIERS.size() - 1


## Rang (0 à 5) atteint après les 5 étoiles, pour `tier` paliers terminés.
static func rank_of(tier: int) -> int:
	return clampi(tier - MAX_STARS, 0, tier_count() - MAX_STARS)


static func stars_of(tier: int) -> int:
	return clampi(tier, 0, MAX_STARS)


## Libellé lisible du niveau de la station : « 3 étoiles », « 5 étoiles · Rang 2 · Station internationale ».
static func standing_text(tier: int) -> String:
	if tier <= MAX_STARS:
		return "%d étoile%s" % [tier, "s" if tier > 1 else ""]
	return "5 étoiles · Rang %d · %s" % [rank_of(tier), tier_name(tier)]


static func tier_name(tier: int) -> String:
	if tier < 1 or tier >= TIERS.size():
		return ""
	return String(TIERS[tier]["name"])


static func tier_goal(tier: int) -> String:
	if tier < 1 or tier >= TIERS.size():
		return ""
	return String(TIERS[tier]["goal"])


static func feature_name(feature: String) -> String:
	return String(LOCKABLE.get(feature, feature))


static func find(id: String) -> Dictionary:
	for o: Dictionary in CHAIN:
		if String(o["id"]) == id:
			return o
	return {}


static func index_of(id: String) -> int:
	for i: int in CHAIN.size():
		if String(CHAIN[i]["id"]) == id:
			return i
	return -1


static func is_optional(o: Dictionary) -> bool:
	return bool(o.get("optional", false))
