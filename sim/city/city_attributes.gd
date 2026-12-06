class_name CityAttributes
extends RefCounted
## Attributs urbains des bâtiments (données pures), indexés par type : emplois créés, logements, capacité
## de service, quartier d'affinité, bruit et ambiance. Lu par CitySim. Le catalogue (BuildingCatalog) reste
## la source des lits, coûts et effets touristiques : on ne le duplique pas ici.
## Un type absent de la table reçoit DEFAULT (petit commerce) : un bâtiment ajouté plus tard au catalogue
## crée toujours quelques emplois et ne casse rien.
##
## Clés (toutes facultatives, valeurs au niveau 1, multipliées par LEVEL_FACTOR) :
## - "jobs" : {métier: nombre}, métiers de JOB_KINDS ;
## - "homes" : habitants permanents logés ; "staff" : saisonniers logés (logements du personnel) ;
## - "serve" : {besoin: personnes servies}, besoins de NEEDS (hors transport, calculé par le trafic) ;
## - "road" : voitures par jour en plus sur les routes (déneigement, gare routière) ;
## - "valley" : salariés de la vallée amenés chaque jour (navettes, cars) ;
## - "district" : quartier d'affinité (CityDistricts) ; "noise" 0..3 ; "ambience" -2..3 ;
## - "mix" : [familles, couples, clientèle aisée] des touristes logés (hébergements).

const JOB_KINDS: Array[String] = ["shop", "hotel", "instructor", "technician", "municipal", "rescue"]
const JOB_NAMES: Dictionary = {
	"shop": "Commerçants", "hotel": "Employés d'hôtel", "instructor": "Moniteurs",
	"technician": "Techniciens", "municipal": "Services municipaux", "rescue": "Secours",
}
const NEEDS: Array[String] = ["admin", "commerce", "health", "safety", "leisure", "transport"]
const NEED_NAMES: Dictionary = {
	"admin": "Services publics", "commerce": "Commerces", "health": "Santé", "safety": "Sécurité",
	"leisure": "Loisirs", "transport": "Transport",
}
const LEVEL_FACTOR: Array[float] = [1.0, 1.0, 1.5, 2.0, 2.4, 2.8]

## Identifiants des bâtiments municipaux (ajoutés au catalogue par l'agent « archi »).
const TOWN_HALL: String = "town_hall"
const POLICE: String = "police"
const SNOW_CLEARING: String = "snow_clearing"
const STAFF_HOUSING: String = "staff_housing"
const APARTMENTS: String = "apartments"
const MEDICAL: String = "medical"
const BUS_STATION: String = "bus_station"

const DEFAULT: Dictionary = {"jobs": {"shop": 2}, "district": ""}

const TABLE: Dictionary = {
	# Services du front de neige.
	"tickets": {"jobs": {"technician": 2, "shop": 2}, "district": "snow_front"},
	"rental": {"jobs": {"shop": 4}, "serve": {"commerce": 150}, "district": "snow_front", "noise": 1},
	"restaurant": {"jobs": {"shop": 6}, "serve": {"commerce": 120}, "district": "snow_front", "noise": 1, "ambience": 1},
	"school": {"jobs": {"instructor": 6}, "district": "snow_front"},
	"first_aid": {"jobs": {"rescue": 4}, "serve": {"health": 250, "safety": 120}, "district": "snow_front"},
	"altitude_restaurant": {"jobs": {"shop": 6}},
	"snowmobile": {"jobs": {"technician": 2}, "serve": {"leisure": 30}, "district": "periphery", "noise": 3},
	"guides_office": {"jobs": {"instructor": 4}, "serve": {"safety": 60}, "district": "snow_front"},
	# Commerces.
	"shops": {"jobs": {"shop": 5}, "serve": {"commerce": 250}, "district": "commercial", "noise": 1, "ambience": 1},
	"sport_shop": {"jobs": {"shop": 4}, "serve": {"commerce": 200}, "district": "commercial", "noise": 1},
	"bistro": {"jobs": {"shop": 5}, "serve": {"commerce": 100}, "district": "commercial", "noise": 1, "ambience": 1},
	"gourmet": {"jobs": {"shop": 8}, "serve": {"commerce": 60}, "district": "premium", "ambience": 2},
	"bakery": {"jobs": {"shop": 3}, "serve": {"commerce": 300}, "district": "traditional", "ambience": 2},
	"boutique": {"jobs": {"shop": 3}, "serve": {"commerce": 200}, "district": "commercial", "ambience": 1},
	"grocery": {"jobs": {"shop": 5}, "serve": {"commerce": 500}, "district": "residential"},
	"apres_ski": {"jobs": {"shop": 6}, "serve": {"leisure": 120}, "district": "apres_ski", "noise": 3, "ambience": 2},
	"bar_lounge": {"jobs": {"shop": 4}, "serve": {"leisure": 100}, "district": "apres_ski", "noise": 3, "ambience": 1},
	# Hébergement.
	"hotel": {"jobs": {"hotel": 10}, "district": "tourist", "ambience": 1, "mix": [0.3, 0.55, 0.15]},
	"luxury_hotel": {"jobs": {"hotel": 24}, "serve": {"leisure": 40}, "district": "premium", "ambience": 2, "mix": [0.1, 0.3, 0.6]},
	"hotel_boutique": {"jobs": {"hotel": 8}, "district": "premium", "ambience": 2, "mix": [0.1, 0.5, 0.4]},
	"hotel_lodge": {"jobs": {"hotel": 8}, "district": "tourist", "ambience": 1, "mix": [0.35, 0.5, 0.15]},
	"hotel_grand": {"jobs": {"hotel": 30}, "serve": {"leisure": 60}, "district": "premium", "ambience": 2, "mix": [0.15, 0.3, 0.55]},
	"residence": {"jobs": {"hotel": 4}, "homes": 6, "district": "tourist", "mix": [0.7, 0.25, 0.05]},
	"residence_club": {"jobs": {"hotel": 6}, "district": "tourist", "mix": [0.65, 0.3, 0.05]},
	"chalet": {"jobs": {"hotel": 1}, "homes": 4, "district": "traditional", "ambience": 1, "mix": [0.7, 0.25, 0.05]},
	"chalet_family": {"jobs": {"hotel": 1}, "homes": 4, "district": "traditional", "ambience": 1, "mix": [0.8, 0.15, 0.05]},
	"chalet_luxury": {"jobs": {"hotel": 2}, "district": "premium", "ambience": 2, "mix": [0.2, 0.3, 0.5]},
	"second_home": {"homes": 3, "district": "residential", "mix": [0.6, 0.3, 0.1]},
	"apartments": {"homes": 30, "district": "residential"},
	"staff_housing": {"jobs": {"municipal": 1}, "staff": 40, "district": "residential"},
	# Loisirs.
	"skating": {"jobs": {"municipal": 3}, "serve": {"leisure": 150}, "district": "tourist", "noise": 1, "ambience": 1},
	"ice_rink": {"jobs": {"municipal": 3}, "serve": {"leisure": 150}, "district": "tourist", "noise": 1, "ambience": 1},
	"spa": {"jobs": {"hotel": 5}, "serve": {"leisure": 80, "health": 30}, "district": "premium", "ambience": 2},
	"sledge": {"jobs": {"municipal": 1}, "serve": {"leisure": 100}, "district": "tourist", "noise": 1},
	"aquatic": {"jobs": {"municipal": 6}, "serve": {"leisure": 250, "health": 20}, "district": "tourist", "noise": 1},
	"pool": {"jobs": {"municipal": 5}, "serve": {"leisure": 200}, "district": "tourist", "noise": 1},
	"sports_center": {"jobs": {"municipal": 5}, "serve": {"leisure": 250, "health": 30}, "district": "tourist", "noise": 1},
	"kids_club": {"jobs": {"instructor": 4}, "serve": {"leisure": 80}, "district": "tourist", "noise": 1},
	"plaza": {"serve": {"leisure": 60}, "district": "historic", "ambience": 3},
	"decor_trees": {"jobs": {}, "ambience": 1},
	"decor_lamps": {"jobs": {}, "ambience": 1},
	"decor_arch": {"jobs": {}, "ambience": 2},
	# Transport et logistique.
	"parking": {"jobs": {"municipal": 1}, "district": "logistics", "noise": 1, "ambience": -1},
	"parking_covered": {"jobs": {"technician": 1}, "district": "logistics", "noise": 1},
	"shuttle": {"jobs": {"municipal": 3}, "valley": 40, "road": 60, "district": "logistics", "noise": 1},
	"bus_station": {"jobs": {"municipal": 4}, "valley": 90, "road": 120, "district": "logistics", "noise": 2},
	"warehouse": {"jobs": {"technician": 4}, "district": "logistics", "noise": 2, "ambience": -1},
	"snow_clearing": {"jobs": {"municipal": 6}, "road": 150, "snow_clearing": 1, "district": "logistics", "noise": 2, "ambience": -1},
	# Services municipaux.
	"town_hall": {"jobs": {"municipal": 8}, "serve": {"admin": 1500, "safety": 80}, "district": "historic", "ambience": 2},
	"police": {"jobs": {"municipal": 6}, "serve": {"safety": 1200}, "police": 1, "district": "residential"},
	"medical": {"jobs": {"rescue": 3}, "serve": {"health": 800}, "district": "residential"},
}


static func of(type_id: String) -> Dictionary:
	return TABLE.get(type_id, DEFAULT)


static func level_factor(level: int) -> float:
	return LEVEL_FACTOR[clampi(level, 0, LEVEL_FACTOR.size() - 1)]


## Emplois du bâtiment, par métier (niveau compris, arrondis).
static func jobs(type_id: String, level: int) -> Dictionary:
	var out: Dictionary = {}
	var j: Dictionary = of(type_id).get("jobs", {})
	for k: String in j:
		out[k] = int(round(float(j[k]) * level_factor(level)))
	return out


## Valeur numérique d'une clé simple (homes, staff, road, valley…), niveau compris.
static func value(type_id: String, key: String, level: int) -> float:
	return float(of(type_id).get(key, 0)) * level_factor(level)


static func serve(type_id: String, need: String, level: int) -> float:
	return float((of(type_id).get("serve", {}) as Dictionary).get(need, 0)) * level_factor(level)


static func district_of(type_id: String) -> String:
	return str(of(type_id).get("district", ""))


static func noise_of(type_id: String) -> int:
	return int(of(type_id).get("noise", 0))


static func ambience_of(type_id: String) -> int:
	return int(of(type_id).get("ambience", 0))


## Répartition des touristes logés : [familles, couples, clientèle aisée].
static func mix_of(type_id: String) -> Array:
	return of(type_id).get("mix", [0.5, 0.4, 0.1])
