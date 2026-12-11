class_name GroupTransport
extends RefCounted
## Transports au niveau du groupe (étape 15) : lignes de train entre stations du massif (lot Y) et aéroport
## régional (lot Z). Données pures, sauvegardées dans user://group.json sous les clés facultatives
## « rail_links » et « airport » (ADR-005 : absentes = aucune ligne, pas d'aéroport).
##
## Une ligne relie deux stations ouvertes du massif dont l'une au moins a une gare : les visiteurs circulent
## d'une station à l'autre (part du train et demande en plus de chaque côté) et les enseignes présentes des
## deux côtés gagnent en notoriété (clientèle en plus).

const LINK_BASE: int = 70000
const LINK_PER_KM: int = 2500
const LINK_UPKEEP: int = 300          ## € par jour, partagés entre les deux stations
const CHAIN_LINK_BONUS: float = 0.06  ## clientèle en plus par enseigne présente des deux côtés d'une ligne
const CHAIN_BONUS_MAX: float = 0.18

## Lignes : paires [a, b] triées (ids de sites du massif).
var links: Array[Array] = []

## Aéroport régional (lot Z) : 0 = aucun ; 1 piste courte, 2 aérogare régionale, 3 terminal international.
const AIRPORT_NAMES: Array[String] = ["Pas d'aéroport", "Piste courte", "Aérogare régionale", "Terminal international"]
const AIRPORT_TEXT: Array[String] = ["",
	"Avions d'affaires et petits courriers : une clientèle aisée qui arrive vite.",
	"Vols réguliers vers les grandes villes du continent.",
	"Long-courriers : la clientèle internationale découvre tes stations."]
const AIRPORT_COST: Array[int] = [0, 180000, 260000, 520000]
const AIRPORT_UPKEEP: Array[int] = [0, 300, 700, 1500]   ## € par jour, partagés entre les stations reliées
const AIRPORT_DEMAND: Array[float] = [0.0, 0.03, 0.06, 0.12]
const AIRPORT_MAP: Vector2 = Vector2(0.80, 0.62)        ## sur l'affiche du massif, en fond de vallée
## Destinations inventées : [ville, niveau d'aéroport requis, vols par jour].
const DESTINATIONS: Array[Array] = [
	["Aurélia-Capitale", 1, 1], ["Castelmare", 1, 1], ["Nordhaven", 2, 1], ["Port-Lumen", 2, 2], ["Valmeris", 2, 1],
	["Sorvanne", 3, 1], ["Kestrel Bay", 3, 1], ["Ishiyama", 3, 1], ["Nouvelle-Arles", 3, 1],
]
const SEATS_PER_FLIGHT: int = 90
## Liaison station ↔ aéroport : coût, entretien par jour, minutes de transfert.
const AIR_LINKS: Dictionary = {
	"shuttle": {"name": "Navette routière", "cost": 8000, "upkeep": 120, "minutes": 75},
	"train": {"name": "Train (gare de vallée)", "cost": 25000, "upkeep": 160, "minutes": 45},
	"heli": {"name": "Hélicoptère VIP", "cost": 60000, "upkeep": 450, "minutes": 15},
}
const AIR_LINK_ORDER: Array[String] = ["shuttle", "train", "heli"]

var airport: int = 0
var air_links: Dictionary = {}   ## site → mode ("shuttle", "train", "heli")


# --- Lignes du massif -------------------------------------------------------------------------------------

static func _pair(a: String, b: String) -> Array:
	return [a, b] if a < b else [b, a]


static func map_km(a: String, b: String) -> float:
	var pa: Vector2 = (ResortGroup.SITES.get(a, {}) as Dictionary).get("map", Vector2(0.5, 0.5))
	var pb: Vector2 = (ResortGroup.SITES.get(b, {}) as Dictionary).get("map", Vector2(0.5, 0.5))
	return pa.distance_to(pb) * 60.0   ## l'affiche du massif couvre une soixantaine de kilomètres


static func link_cost(a: String, b: String) -> int:
	return LINK_BASE + int(round(map_km(a, b))) * LINK_PER_KM


## Minutes de train entre deux stations (vitesse de ligne de montagne, arrêt compris).
static func link_minutes(a: String, b: String) -> int:
	return 8 + int(round(map_km(a, b) / 55.0 * 60.0))


func is_linked(a: String, b: String) -> bool:
	return links.has(_pair(a, b))


func links_of(id: String) -> Array[String]:
	var out: Array[String] = []
	for p: Array in links:
		if String(p[0]) == id:
			out.append(String(p[1]))
		elif String(p[1]) == id:
			out.append(String(p[0]))
	return out


## Raison du refus ("" si possible). `has_station` : la station `a` a une gare.
func link_block_reason(group: ResortGroup, a: String, b: String, has_station: bool, money: int) -> String:
	if a == b or not ResortGroup.ORDER.has(a) or not ResortGroup.ORDER.has(b):
		return "Lignes entre stations du massif seulement"
	if not group.is_open(a) or not group.is_open(b):
		return "Station pas encore dans le groupe"
	if is_linked(a, b):
		return "Déjà reliées"
	if not has_station:
		return "Construis d'abord la gare de vallée"
	if money < link_cost(a, b):
		return "Il manque %d €" % (link_cost(a, b) - money)
	return ""


func add_link(group: ResortGroup, a: String, b: String, has_station: bool, economy: Economy) -> bool:
	if link_block_reason(group, a, b, has_station, economy.money) != "" or not economy.spend(link_cost(a, b)):
		return false
	links.append(_pair(a, b))
	return true


## Part des coûts de lignes payée chaque jour par la station `id`.
func link_upkeep(id: String) -> int:
	return links_of(id).size() * LINK_UPKEEP / 2


## Multiplicateur de clientèle des enseignes d'une station : bonus de notoriété pour chaque enseigne présente
## aussi dans une station reliée par le train.
func chain_bonus(chains: ChainNetwork, site: String) -> float:
	var linked: Array[String] = links_of(site)
	if linked.is_empty() or chains == null:
		return 1.0
	var n: int = 0
	for b: ChainBrand in chains.brands:
		var here: bool = false
		var there: bool = false
		for o: Dictionary in chains.outlets_of(b.id):
			here = here or String(o["site"]) == site
			there = there or linked.has(String(o["site"]))
		if here and there:
			n += 1
	return 1.0 + minf(CHAIN_BONUS_MAX, CHAIN_LINK_BONUS * float(n))


# --- Aéroport --------------------------------------------------------------------------------------------

func airport_next_cost() -> int:
	return AIRPORT_COST[airport + 1] if airport < AIRPORT_COST.size() - 1 else 0


func upgrade_airport(economy: Economy) -> bool:
	if airport >= AIRPORT_COST.size() - 1 or not economy.spend(airport_next_cost()):
		return false
	airport += 1
	return true


## Raison du refus d'une liaison vers l'aéroport ("" si possible). `has_station` : la station a une gare.
func air_link_block_reason(site: String, mode: String, has_station: bool, money: int) -> String:
	if airport <= 0:
		return "Construis d'abord l'aéroport"
	if not AIR_LINKS.has(mode):
		return "Liaison inconnue"
	if String(air_links.get(site, "")) == mode:
		return "Déjà en service"
	if mode == "train" and not has_station:
		return "Il faut une gare de vallée"
	if money < int((AIR_LINKS[mode] as Dictionary)["cost"]):
		return "Il manque %d €" % (int((AIR_LINKS[mode] as Dictionary)["cost"]) - money)
	return ""


func set_air_link(site: String, mode: String, has_station: bool, economy: Economy) -> bool:
	if air_link_block_reason(site, mode, has_station, economy.money) != "" or not economy.spend(int((AIR_LINKS[mode] as Dictionary)["cost"])):
		return false
	air_links[site] = mode
	return true


## Vols du jour (destinations ouvertes au niveau de l'aéroport), plus nombreux le week-end et en vacances.
func flights(day: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if airport <= 0:
		return out
	var busy: bool = StationTransport.is_busy_day(day)
	var i: int = 0
	for d: Array in DESTINATIONS:
		if int(d[1]) > airport:
			continue
		var n: int = int(d[2]) + (1 if busy and int(d[1]) <= 2 else 0)
		for k: int in n:
			out.append({"city": String(d[0]), "minute": 500.0 + fmod(float(i * 47 + k * 131 + day * 13), 420.0), "long": int(d[1]) >= 3})
			i += 1
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["minute"]) < float(b["minute"]))
	return out


## L'aéroport vu d'une station (recopié dans StationTransport.air) : vide si la station n'est pas reliée.
## {demand, seats, share, flights, costs, minutes, mode, name, level}
func air_for(site: String, day: int) -> Dictionary:
	if airport <= 0 or not air_links.has(site):
		return {}
	var mode: String = String(air_links[site])
	var link: Dictionary = AIR_LINKS[mode]
	var minutes: int = int(link["minutes"])
	var reach: float = clampf(1.25 - float(minutes) / 100.0, 0.3, 1.0)
	var n: int = flights(day).size()
	var stations: int = maxi(1, air_links.size())
	var demand: float = AIRPORT_DEMAND[airport] * reach + (0.02 if mode == "heli" else 0.0)
	return {"demand": demand, "seats": int(float(n * SEATS_PER_FLIGHT) * 0.5 / float(stations)),
		"share": clampf(0.03 * float(airport) * reach, 0.0, 0.12), "flights": n,
		"costs": AIRPORT_UPKEEP[airport] / stations + int(link["upkeep"]), "minutes": minutes, "mode": mode,
		"name": String(link["name"]), "level": airport}


# --- Sauvegarde -------------------------------------------------------------------------------------------

func is_empty() -> bool:
	return links.is_empty() and airport <= 0


func airport_to_dict() -> Dictionary:
	return {"level": airport, "links": air_links.duplicate()}


func load_airport(v: Variant, group: ResortGroup) -> void:
	airport = 0
	air_links = {}
	if not v is Dictionary:
		return
	var d: Dictionary = v
	airport = clampi(int(d.get("level", 0)), 0, AIRPORT_COST.size() - 1)
	var l: Variant = d.get("links", {})
	if l is Dictionary:
		for k: Variant in (l as Dictionary):
			var mode: String = String((l as Dictionary)[k])
			if group.is_open(String(k)) and AIR_LINKS.has(mode):
				air_links[String(k)] = mode


func links_to_array() -> Array:
	var out: Array = []
	for p: Array in links:
		out.append(p.duplicate())
	return out


func load_links(v: Variant, group: ResortGroup) -> void:
	links.clear()
	if not v is Array:
		return
	for p: Variant in (v as Array):
		if p is Array and (p as Array).size() == 2:
			var a: String = String((p as Array)[0])
			var b: String = String((p as Array)[1])
			if a != b and group.is_open(a) and group.is_open(b) and not is_linked(a, b):
				links.append(_pair(a, b))
