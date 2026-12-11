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


# --- Sauvegarde -------------------------------------------------------------------------------------------

func is_empty() -> bool:
	return links.is_empty()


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
