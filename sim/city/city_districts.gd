class_name CityDistricts
extends RefCounted
## Quartiers de la ville (données pures) : le village est découpé en îlots de CELL mètres ; chaque îlot bâti
## prend le quartier de ses bâtiments (affinité de CityAttributes, pondérée par l'emprise), corrigé par sa
## place : cœur ancien autour du centre, front de neige côté pistes, périphérie aux franges.
## Chaque quartier a des effets : prix du foncier (loyers), ambiance (attrait de la station) et bruit
## (gêne les logements voisins : plainte et habitants qui partent). Calculé à la volée, rien à sauvegarder.

const CELL: float = 36.0
const HISTORIC_RADIUS: float = 62.0     ## m de conception autour du centre du village
const SNOW_FRONT_Z: float = -92.0       ## en deçà (côté pistes), un îlot de services devient front de neige
const PERIPHERY_RADIUS: float = 235.0

const HISTORIC: String = "historic"
const TRADITIONAL: String = "traditional"
const RESIDENTIAL: String = "residential"
const TOURIST: String = "tourist"
const PREMIUM: String = "premium"
const COMMERCIAL: String = "commercial"
const SNOW_FRONT: String = "snow_front"
const APRES_SKI: String = "apres_ski"
const LOGISTICS: String = "logistics"
const PERIPHERY: String = "periphery"
const ALL: Array[String] = [HISTORIC, TRADITIONAL, RESIDENTIAL, TOURIST, PREMIUM, COMMERCIAL, SNOW_FRONT,
	APRES_SKI, LOGISTICS, PERIPHERY]

## name, couleur (calque du mode construction), foncier (×), ambiance (points par îlot), bruit (0..3),
## sensible (les logements y souffrent du bruit voisin).
const SPECS: Dictionary = {
	HISTORIC: {"name": "Centre historique", "color": Color(0.80, 0.55, 0.38), "land": 1.4, "ambience": 3.0, "noise": 0, "quiet": true},
	TRADITIONAL: {"name": "Village traditionnel", "color": Color(0.62, 0.48, 0.34), "land": 1.2, "ambience": 2.0, "noise": 0, "quiet": true},
	RESIDENTIAL: {"name": "Résidentiel", "color": Color(0.70, 0.58, 0.88), "land": 1.0, "ambience": 0.5, "noise": 0, "quiet": true},
	TOURIST: {"name": "Touristique", "color": Color(0.28, 0.74, 0.66), "land": 1.2, "ambience": 1.0, "noise": 1, "quiet": false},
	PREMIUM: {"name": "Hôtellerie premium", "color": Color(0.86, 0.74, 0.42), "land": 1.8, "ambience": 2.0, "noise": 0, "quiet": true},
	COMMERCIAL: {"name": "Commerçant", "color": Color(0.96, 0.62, 0.30), "land": 1.3, "ambience": 1.0, "noise": 1, "quiet": false},
	SNOW_FRONT: {"name": "Front de neige", "color": Color(0.30, 0.58, 0.95), "land": 1.6, "ambience": 2.0, "noise": 1, "quiet": false},
	APRES_SKI: {"name": "Après-ski", "color": Color(0.86, 0.36, 0.44), "land": 1.1, "ambience": 2.0, "noise": 3, "quiet": false},
	LOGISTICS: {"name": "Logistique", "color": Color(0.52, 0.56, 0.60), "land": 0.6, "ambience": -2.0, "noise": 2, "quiet": false},
	PERIPHERY: {"name": "Périphérie", "color": Color(0.58, 0.70, 0.52), "land": 0.7, "ambience": 0.0, "noise": 0, "quiet": true},
}


static func district_name(d: String) -> String:
	return str((SPECS.get(d, {}) as Dictionary).get("name", "Hors quartier"))


static func color_of(d: String) -> Color:
	return (SPECS.get(d, {}) as Dictionary).get("color", Color(0.8, 0.8, 0.8))


## Îlots bâtis du village : Array de {key: Vector2i, rect: Rect2, district, noise, ambience, land,
## conflict (logements gênés par le bruit voisin), types: Array[String]}.
static func classify(hf: Heightfield, buildings: Array[Building]) -> Array[Dictionary]:
	var k: float = hf.scale() if hf != null else 1.0
	var center: Vector2 = Heightfield.VILLAGE_CENTER * k
	var weights: Dictionary = {}   ## Vector2i -> {district: poids}
	var types: Dictionary = {}     ## Vector2i -> Array[String]
	var own_noise: Dictionary = {}
	var amb: Dictionary = {}
	for b: Building in buildings:
		if BuildingCatalog.site_of(b.type_id) != "":
			continue   # hors village (sommet, pied du domaine)
		var key: Vector2i = Vector2i(floori(b.xz.x / CELL), floori(b.xz.y / CELL))
		if not weights.has(key):
			weights[key] = {}
			types[key] = [] as Array[String]
			own_noise[key] = 0
			amb[key] = 0.0
		var area: float = b.size().x * b.size().y
		var d: String = CityAttributes.district_of(b.type_id)
		var wd: Dictionary = weights[key]
		if d != "":
			wd[d] = float(wd.get(d, 0.0)) + area
		(types[key] as Array[String]).append(b.type_id)
		own_noise[key] = maxi(int(own_noise[key]), CityAttributes.noise_of(b.type_id))
		amb[key] = float(amb[key]) + float(CityAttributes.ambience_of(b.type_id))
	var out: Array[Dictionary] = []
	var by_key: Dictionary = {}
	for key: Vector2i in weights:
		var wd2: Dictionary = weights[key]
		var best: String = ""
		var bw: float = 0.0
		for d2: String in ALL:   # ordre fixe : égalités tranchées de façon stable
			if float(wd2.get(d2, 0.0)) > bw:
				bw = float(wd2[d2])
				best = d2
		var mid: Vector2 = (Vector2(key) + Vector2(0.5, 0.5)) * CELL
		var off: Vector2 = (mid - center) / k
		if best == "":
			best = TRADITIONAL if off.length() < PERIPHERY_RADIUS else PERIPHERY
		if off.length() <= HISTORIC_RADIUS and best in [TRADITIONAL, RESIDENTIAL, COMMERCIAL, TOURIST, HISTORIC]:
			best = HISTORIC
		elif off.y < SNOW_FRONT_Z and best in [COMMERCIAL, TOURIST]:
			best = SNOW_FRONT
		elif off.length() > PERIPHERY_RADIUS and best in [RESIDENTIAL, TRADITIONAL]:
			best = PERIPHERY
		var spec: Dictionary = SPECS[best]
		var cell: Dictionary = {
			"key": key, "rect": Rect2(Vector2(key) * CELL, Vector2(CELL, CELL)), "district": best,
			"noise": maxi(int(own_noise[key]), int(spec["noise"])), "ambience": float(spec["ambience"]) + float(amb[key]) * 0.5,
			"land": float(spec["land"]), "conflict": false, "types": types[key],
		}
		out.append(cell)
		by_key[key] = cell
	# Bruit : un îlot calme dont un voisin (8 directions) fait du bruit ≥ 2 est gêné.
	for cell2: Dictionary in out:
		if not bool((SPECS[cell2["district"]] as Dictionary)["quiet"]):
			continue
		var key2: Vector2i = cell2["key"]
		for dz: int in [-1, 0, 1]:
			for dx: int in [-1, 0, 1]:
				var nb: Variant = by_key.get(key2 + Vector2i(dx, dz), null)
				if nb != null and nb != cell2 and int((nb as Dictionary)["noise"]) >= 2:
					cell2["conflict"] = true
	return out


## Synthèse : {counts: {quartier: îlots}, ambience: somme, land: foncier moyen, conflicts: îlots gênés,
## premium: îlots premium}.
static func summary(cells: Array[Dictionary]) -> Dictionary:
	var counts: Dictionary = {}
	var ambience: float = 0.0
	var land: float = 0.0
	var conflicts: int = 0
	for c: Dictionary in cells:
		var d: String = c["district"]
		counts[d] = int(counts.get(d, 0)) + 1
		ambience += float(c["ambience"])
		land += float(c["land"])
		if bool(c["conflict"]):
			conflicts += 1
	return {"counts": counts, "ambience": ambience, "land": land / float(cells.size()) if not cells.is_empty() else 1.0,
		"conflicts": conflicts, "premium": int(counts.get(PREMIUM, 0)), "cells": cells.size()}
