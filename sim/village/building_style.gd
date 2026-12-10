class_name BuildingStyle
extends RefCounted
## Personnalisation d'un bâtiment (étape 12, simulation pure) : style, façade (matériau et teinte),
## volets, toiture, étages en plus, balcons, terrasse, standing ; et, pour les hôtels, étoiles et
## équipements (voir Hospitality). Les choix vivent dans Building.custom (clés facultatives : une
## sauvegarde ancienne n'en a aucune et garde exactement ses chiffres).
##
## Chaque option a un effet visible (lu par render/buildings) et un effet économique :
## - prix de la nuit et recette par client (« price », en fraction), attrait, satisfaction ;
## - entretien (« upkeep », en fraction de l'entretien du catalogue) ;
## - coût du changement (« cost », en fraction du coût de construction du type).
## Valeur par défaut d'une option = premier choix, sans aucun effet.
## Harmonie : une teinte de façade ou de volets accordée au style donne +1 d'attrait chacune.

const STYLE: String = "style"
const FACADE: String = "facade"
const FACADE_COLOR: String = "fcolor"
const SHUTTER: String = "shutter"
const ROOF: String = "roof"
const FLOORS: String = "floors"
const BALCONY: String = "balcony"
const TERRACE: String = "terrace"
const STANDING: String = "standing"
## Hôtels : étoiles (1 à 5, 6 = palace) et équipements (Hospitality.AMENITIES).
const STARS: String = "stars"
const AMENITIES: String = "amen"
## Somme déjà payée en personnalisation (remboursements, Building.invested).
const PAID: String = "paid"

## Options à choix : clé → liste de {id, name, price, attract, sat, upkeep, cost}.
const CHOICES: Dictionary = {
	STYLE: [
		{"id": "traditional", "name": "Traditionnel"},
		{"id": "savoyard", "name": "Savoyard", "price": 0.08, "attract": 1, "upkeep": 0.05, "cost": 0.15},
		{"id": "contemporary", "name": "Contemporain alpin", "price": 0.12, "attract": 2, "sat": 1, "upkeep": 0.10, "cost": 0.22},
	],
	FACADE: [
		{"id": "wood", "name": "Bois"},
		{"id": "stone", "name": "Pierre", "price": 0.04, "attract": 1, "upkeep": -0.05, "cost": 0.12},
		{"id": "render", "name": "Crépi", "upkeep": -0.08, "cost": 0.05},
	],
	ROOF: [
		{"id": "shingle", "name": "Tavaillons"},
		{"id": "slate", "name": "Lauzes", "attract": 2, "upkeep": -0.04, "cost": 0.12},
		{"id": "metal", "name": "Bac acier", "attract": -1, "upkeep": -0.10, "cost": 0.05},
	],
	STANDING: [
		{"id": "comfort", "name": "Confort"},
		{"id": "budget", "name": "Économique", "price": -0.15, "attract": -1, "sat": -1, "upkeep": -0.20},
		{"id": "prestige", "name": "Prestige", "price": 0.25, "attract": 3, "sat": 2, "upkeep": 0.40, "cost": 0.40},
	],
}

## Teintes par matériau de façade : nom, couleur (rendu), famille (« classic » ou « modern »).
const FACADE_TONES: Dictionary = {
	"wood": [["Miel", Color(0.66, 0.44, 0.25), "classic"], ["Brun", Color(0.50, 0.32, 0.19), "classic"],
		["Mélèze grisé", Color(0.58, 0.55, 0.50), "modern"], ["Noyer", Color(0.34, 0.23, 0.16), "modern"]],
	"stone": [["Gris clair", Color(0.62, 0.60, 0.58), "classic"], ["Beige", Color(0.70, 0.62, 0.52), "classic"],
		["Ardoise", Color(0.40, 0.41, 0.45), "modern"], ["Granit", Color(0.52, 0.50, 0.52), "modern"]],
	"render": [["Crème", Color(0.91, 0.87, 0.79), "classic"], ["Ocre", Color(0.86, 0.72, 0.50), "classic"],
		["Blanc", Color(0.94, 0.94, 0.92), "modern"], ["Gris perle", Color(0.74, 0.75, 0.76), "modern"]],
}
## Volets : nom, couleur, famille. Indice 0 = teinte d'origine du modèle (aucun effet).
const SHUTTER_TONES: Array = [
	["D'origine", Color(0, 0, 0, 0), ""], ["Rouge", Color(0.784, 0.196, 0.235), "classic"],
	["Vert sapin", Color(0.20, 0.38, 0.28), "classic"], ["Bleu ardoise", Color(0.27, 0.36, 0.48), "modern"],
	["Bois naturel", Color(0.60, 0.40, 0.22), "classic"], ["Anthracite", Color(0.20, 0.21, 0.24), "modern"],
]
const COLOR_COST: float = 0.03      ## repeindre : 3 % du coût de construction
const FLOOR_COST: float = 0.35      ## un étage de plus : 35 % du coût de construction
const FLOOR_BEDS: float = 0.30      ## +30 % de lits par étage
const FLOOR_UPKEEP: float = 0.20
const BALCONY_FX: Dictionary = {"price": 0.05, "attract": 1, "upkeep": 0.02, "cost": 0.08}
const TERRACE_FX: Dictionary = {"price": 0.03, "sat": 1, "capacity": 0.20, "upkeep": 0.03, "cost": 0.06}

## Familles de bâtiments personnalisables (selon le modèle 3D, voir BuildingCatalog.custom_kind).
const KIND_NONE: String = ""
const KIND_BASIC: String = "basic"       ## style, façade, volets, toit, standing
const KIND_TERRACE: String = "terrace"   ## + terrasse (restaurants, bars)
const KIND_HOME: String = "home"         ## + étages, balcons, terrasse (hébergements)


## Options proposées pour un type (ordre d'affichage de la fiche).
static func options_for(type_id: String) -> Array[String]:
	var kind: String = BuildingCatalog.custom_kind(type_id)
	var out: Array[String] = []
	if kind == KIND_NONE:
		return out
	out.append_array([STYLE, FACADE, FACADE_COLOR, SHUTTER, ROOF])
	if kind == KIND_HOME:
		out.append_array([FLOORS, BALCONY, TERRACE])
	elif kind == KIND_TERRACE:
		out.append(TERRACE)
	if not BuildingCatalog.is_hotel(type_id):
		out.append(STANDING)
	return out


static func max_floors(type_id: String) -> int:
	var dflt: int = 0
	if BuildingCatalog.custom_kind(type_id) == KIND_HOME:
		dflt = 2 if BuildingCatalog.is_hotel(type_id) else 1
	return int(BuildingCatalog.spec(type_id).get("max_floors", dflt))


## Indice de l'option à choix (0 = défaut).
static func choice_index(custom: Dictionary, key: String) -> int:
	var list: Array = CHOICES.get(key, [])
	var id: String = str(custom.get(key, ""))
	for i: int in list.size():
		if str((list[i] as Dictionary)["id"]) == id:
			return i
	return 0


static func choice(custom: Dictionary, key: String) -> Dictionary:
	var list: Array = CHOICES.get(key, [])
	return list[choice_index(custom, key)] if not list.is_empty() else {}


static func facade_id(custom: Dictionary) -> String:
	return str(choice(custom, FACADE).get("id", "wood"))


static func tones_for(custom: Dictionary) -> Array:
	return FACADE_TONES.get(facade_id(custom), FACADE_TONES["wood"])


## Couleur de façade choisie, alpha 0 si aucune (teinte d'origine du modèle).
static func facade_color(custom: Dictionary) -> Color:
	if not custom.has(FACADE_COLOR) and facade_id(custom) == "wood":
		return Color(0, 0, 0, 0)
	var tones: Array = tones_for(custom)
	return (tones[clampi(int(custom.get(FACADE_COLOR, 0)), 0, tones.size() - 1)] as Array)[1]


static func shutter_color(custom: Dictionary) -> Color:
	return (SHUTTER_TONES[clampi(int(custom.get(SHUTTER, 0)), 0, SHUTTER_TONES.size() - 1)] as Array)[1]


static func floors(custom: Dictionary) -> int:
	return maxi(0, int(custom.get(FLOORS, 0)))


static func has_flag(custom: Dictionary, key: String) -> bool:
	return bool(custom.get(key, false))


## Points d'harmonie (0 à 2) : teinte de façade et volets de la famille du style.
static func harmony(custom: Dictionary) -> int:
	var style: String = str(choice(custom, STYLE).get("id", "traditional"))
	var fam: String = "modern" if style == "contemporary" else "classic"
	var pts: int = 0
	if custom.has(FACADE_COLOR):
		var tones: Array = tones_for(custom)
		if str((tones[clampi(int(custom[FACADE_COLOR]), 0, tones.size() - 1)] as Array)[2]) == fam:
			pts += 1
	var si: int = clampi(int(custom.get(SHUTTER, 0)), 0, SHUTTER_TONES.size() - 1)
	if si > 0 and str((SHUTTER_TONES[si] as Array)[2]) == fam:
		pts += 1
	return pts


## Somme des modificateurs : {price, attract, sat, upkeep, beds, capacity}.
static func modifiers(type_id: String, custom: Dictionary) -> Dictionary:
	var m: Dictionary = {"price": 0.0, "attract": 0, "sat": 0, "upkeep": 0.0, "beds": 0.0, "capacity": 0.0}
	if custom.is_empty():
		return m
	var opts: Array[String] = options_for(type_id)
	for key: String in [STYLE, FACADE, ROOF, STANDING]:
		if key in opts:
			var c: Dictionary = choice(custom, key)
			m["price"] = float(m["price"]) + float(c.get("price", 0.0))
			m["attract"] = int(m["attract"]) + int(c.get("attract", 0))
			m["sat"] = int(m["sat"]) + int(c.get("sat", 0))
			m["upkeep"] = float(m["upkeep"]) + float(c.get("upkeep", 0.0))
	if SHUTTER in opts:
		m["attract"] = int(m["attract"]) + harmony(custom)
	if FLOORS in opts:
		var f: int = mini(floors(custom), max_floors(type_id))
		m["beds"] = float(m["beds"]) + FLOOR_BEDS * f
		m["upkeep"] = float(m["upkeep"]) + FLOOR_UPKEEP * f
	if BALCONY in opts and has_flag(custom, BALCONY):
		m["price"] = float(m["price"]) + float(BALCONY_FX["price"])
		m["attract"] = int(m["attract"]) + int(BALCONY_FX["attract"])
		m["upkeep"] = float(m["upkeep"]) + float(BALCONY_FX["upkeep"])
	if TERRACE in opts and has_flag(custom, TERRACE):
		m["price"] = float(m["price"]) + float(TERRACE_FX["price"])
		m["sat"] = int(m["sat"]) + int(TERRACE_FX["sat"])
		m["capacity"] = float(m["capacity"]) + float(TERRACE_FX["capacity"])
		m["upkeep"] = float(m["upkeep"]) + float(TERRACE_FX["upkeep"])
	return m


## Effets du catalogue corrigés par la personnalisation (et, pour un hôtel, par ses étoiles et équipements).
static func apply(type_id: String, level: int, custom: Dictionary, base: Dictionary) -> Dictionary:
	if custom.is_empty():
		return base
	var m: Dictionary = modifiers(type_id, custom)
	var e: Dictionary = base.duplicate()
	var price_f: float = 1.0 + float(m["price"])
	var attract: int = int(m["attract"])
	var sat: int = int(m["sat"])
	if BuildingCatalog.is_hotel(type_id):
		var h: Dictionary = Hospitality.standing_modifiers(type_id, level, custom)
		price_f *= float(h["price"])
		attract += int(h["attract"])
		sat += int(h["sat"])
	if int(e["beds"]) > 0:
		e["beds"] = int(round(float(e["beds"]) * (1.0 + float(m["beds"]))))
		e["night_price"] = int(round(float(e["night_price"]) * price_f))
	if int(e["revenue_per_visitor"]) > 0:
		e["revenue_per_visitor"] = int(round(float(e["revenue_per_visitor"]) * (1.0 + float(m["price"]))))
	for k: String in ["food_capacity", "leisure_capacity"]:
		if int(e[k]) > 0:
			e[k] = int(round(float(e[k]) * (1.0 + float(m["capacity"]))))
	e["attractiveness"] = maxi(0, int(e["attractiveness"]) + attract)
	e["satisfaction"] = maxi(0, int(e["satisfaction"]) + sat)
	return e


static func upkeep(type_id: String, level: int, custom: Dictionary, base: int) -> int:
	if custom.is_empty():
		return base
	var f: float = 1.0 + float(modifiers(type_id, custom)["upkeep"])
	return maxi(0, int(round(float(base) * maxf(0.3, f))))


## Coût d'un changement (0 = gratuit) ; -1 si l'option n'existe pas pour ce type ou la valeur est invalide.
static func change_cost(type_id: String, custom: Dictionary, key: String, value: Variant) -> int:
	var opts: Array[String] = options_for(type_id)
	if not key in opts:
		return -1
	var build: float = float(BuildingCatalog.build_cost(type_id))
	match key:
		STYLE, FACADE, ROOF, STANDING:
			var list: Array = CHOICES[key]
			var idx: int = -1
			for i: int in list.size():
				if str((list[i] as Dictionary)["id"]) == str(value):
					idx = i
			if idx < 0:
				return -1
			return int(round(build * float((list[idx] as Dictionary).get("cost", COLOR_COST))))
		FACADE_COLOR:
			var n: int = tones_for(custom).size()
			return int(round(build * COLOR_COST)) if int(value) >= 0 and int(value) < n else -1
		SHUTTER:
			return int(round(build * COLOR_COST)) if int(value) >= 0 and int(value) < SHUTTER_TONES.size() else -1
		FLOORS:
			var f: int = int(value)
			if f < 0 or f > max_floors(type_id):
				return -1
			var cur: int = floors(custom)
			return int(round(build * FLOOR_COST * float(maxi(0, f - cur))))
		BALCONY:
			return int(round(build * float(BALCONY_FX["cost"]))) if bool(value) else 0
		TERRACE:
			return int(round(build * float(TERRACE_FX["cost"]))) if bool(value) else 0
	return -1


## Applique un choix (sans débiter : l'appelant paie change_cost avant). Faux si refusé.
static func set_option(b: Building, key: String, value: Variant) -> bool:
	var cost: int = change_cost(b.type_id, b.custom, key, value)
	if cost < 0:
		return false
	match key:
		STYLE, FACADE, ROOF, STANDING:
			if choice_index({key: str(value)}, key) == 0:
				b.custom.erase(key)
			else:
				b.custom[key] = str(value)
			if key == FACADE:
				b.custom.erase(FACADE_COLOR)
		FACADE_COLOR, SHUTTER, FLOORS:
			b.custom[key] = int(value)
		BALCONY, TERRACE:
			if bool(value):
				b.custom[key] = true
			else:
				b.custom.erase(key)
	add_paid(b, cost)
	return true


static func add_paid(b: Building, amount: int) -> void:
	if amount > 0:
		b.custom[PAID] = int(b.custom.get(PAID, 0)) + amount


## Phrase courte de l'effet d'une option (fiche).
static func effect_hint(fx: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var p: int = int(round(float(fx.get("price", 0.0)) * 100.0))
	if p != 0:
		parts.append("prix %+d %%" % p)
	if int(fx.get("attract", 0)) != 0:
		parts.append("attrait %+d" % int(fx["attract"]))
	if int(fx.get("sat", 0)) != 0:
		parts.append("satisfaction %+d" % int(fx["sat"]))
	var u: int = int(round(float(fx.get("upkeep", 0.0)) * 100.0))
	if u != 0:
		parts.append("entretien %+d %%" % u)
	return " · ".join(parts)


## Nettoie un dictionnaire lu dans une sauvegarde (clés connues, types sûrs).
static func sanitize(d: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not d is Dictionary:
		return out
	var src: Dictionary = d
	for key: String in [STYLE, FACADE, ROOF, STANDING]:
		if src.has(key) and choice_index({key: str(src[key])}, key) > 0:
			out[key] = str(src[key])
	for key: String in [FACADE_COLOR, SHUTTER, FLOORS, STARS, PAID]:
		if src.has(key) and (src[key] is int or src[key] is float):
			out[key] = maxi(0, int(src[key]))
	for key: String in [BALCONY, TERRACE]:
		if bool(src.get(key, false)):
			out[key] = true
	if src.get(AMENITIES, null) is Array:
		var list: Array = []
		for a: Variant in src[AMENITIES]:
			if Hospitality.AMENITIES.has(str(a)) and not list.has(str(a)):
				list.append(str(a))
		if not list.is_empty():
			out[AMENITIES] = list
	# Étape 14 : établissement d'enseigne (voir BuildingCatalog.TYPES_CHAIN).
	if src.get("chain_outlet", null) is int or src.get("chain_outlet", null) is float:
		out["chain_outlet"] = int(src["chain_outlet"])
		out["chain_color"] = str(src.get("chain_color", "b52a2b")).left(8)
		out["chain_standing"] = clampi(int(src.get("chain_standing", 0)), 0, 2)
	return out
