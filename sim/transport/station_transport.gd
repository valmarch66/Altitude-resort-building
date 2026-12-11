class_name StationTransport
extends RefCounted
## Accès à la station par le train (étape 15, lot Y) : données pures, une instance par station (ResortSim.transport).
## - gare de vallée en bas de la route d'accès : halte → gare → « Grande Ligne » (niveau 0 = pas de gare) ;
## - liaison gare → station : à pied, navette (fréquence achetable) ou télécabine (option chère) ; temps de trajet ;
## - horaires du jour : arrivées le matin, départs l'après-midi, trains en plus le week-end et en vacances ;
## - part modale voiture / train selon la desserte, la liaison, la neige sur la route et les bouchons ;
## - effets : moins de voitures (bouchons), plafond d'accès relevé, demande en plus (séjours, clientèle urbaine),
##   recette (part sur les billets) et coûts d'entretien.
## Les liaisons du massif (`rail_links`) et l'aéroport (`air`) sont au niveau du groupe : la scène les recopie ici
## (non sauvegardés dans la station). Sauvegarde facultative (ADR-005) : clé « transport » absente = aucune gare.

const LEVEL_NAMES: Array[String] = ["Pas de gare", "Halte", "Gare", "Gare Grande Ligne"]
const LEVEL_TEXT: Array[String] = [
	"",
	"Un quai, un abri et une horloge : quelques trains régionaux le matin.",
	"Bâtiment voyageurs, marquise et deux quais : trains plus fréquents.",
	"Grandes lignes directes depuis les métropoles : clientèle urbaine et séjours.",
]
const BUILD_COST: Array[int] = [0, 60000, 110000, 240000]     ## coût pour atteindre le niveau i
const UPKEEP: Array[int] = [0, 220, 520, 1200]                ## € par jour
const SEATS: Array[int] = [0, 260, 600, 1300]                 ## voyageurs par jour au plus (semaine)
const BASE_SHARE: Array[float] = [0.0, 0.12, 0.22, 0.34]      ## part du train à desserte parfaite
const DEMAND_BONUS: Array[float] = [0.0, 0.03, 0.06, 0.11]    ## clientèle en plus à liaison parfaite
const MORNING_TRAINS: Array[int] = [0, 2, 3, 5]               ## arrivées du matin en semaine
const FARE_SHARE: int = 6                                     ## € reversés à la station par voyageur

const SHUTTLE_PER_HOUR: Array[int] = [0, 2, 4, 6]
const SHUTTLE_COST: Array[int] = [0, 4000, 6000, 9000]        ## achat pour atteindre la fréquence i
const SHUTTLE_UPKEEP: Array[int] = [0, 110, 200, 330]
const GONDOLA_COST: int = 160000
const GONDOLA_UPKEEP: int = 800
const WALK_MIN: int = 35
const GONDOLA_MIN: int = 9
const SNOW_BOOST: float = 1.35   ## neige sur la route : on prend le train
const LINK_BONUS: float = 0.03   ## chaque ligne du massif reliée : part du train et demande en plus
const MAX_SHARE: float = 0.6

## Accès aux remontées éloignées (demande du 11 déc.) : route + petit parking jusqu'au bas d'une remontée, skibus.
const ROAD_COST_BASE: int = 6000
const ROAD_COST_PER_M: int = 16
const ROAD_UPKEEP: int = 40
const PARKING_CARS: int = 60           ## places du parking au bout de la route
const ROAD_ARRIVALS: float = 0.22      ## poids des arrivées directes par parking (front de neige = 1)
const SKIBUS_PER_HOUR: Array[int] = [0, 3, 5, 8]
const SKIBUS_COST: Array[int] = [0, 5000, 8000, 12000]
const SKIBUS_UPKEEP: Array[int] = [0, 90, 160, 260]
const SKIBUS_WAIT_S: Array[float] = [0.0, 40.0, 25.0, 15.0]   ## attente moyenne (s de simulation)
const SKIBUS_SPEED: float = 15.0       ## m/s de simulation (marche : 5)
const SKIBUS_MIN_M: float = 220.0      ## arrêts aux remontées à plus de 220 m du front de neige

## Villes de départ (inventées) : les grandes lignes viennent de loin.
const ORIGINS: Array[String] = ["Valbourg", "Lémance", "Port-Ardent", "Saint-Aurèle", "Montclair", "Bérange"]
const GRANDE_ORIGINS: Array[String] = ["Aurélia-Capitale", "Nordhaven", "Castelmare"]

## Mouvement des rames (minutes de jeu) : approche, arrêt à quai, départ.
const RUN_MIN: float = 7.0
const DWELL_ARR: float = 9.0
const DWELL_DEP: float = 14.0

var level: int = 0
var shuttle: int = 0        ## 0 : pas de navette ; 1..3 : 2, 4 ou 6 navettes par heure
var gondola: bool = false
var last: Dictionary = {}   ## accès de la veille (bilan) : {train_share, rail, cars, revenue, costs, air…}
var total_rail: int = 0     ## voyageurs arrivés en train depuis l'ouverture de la gare

## Recopiés par la scène depuis le groupe (non sauvegardés ici).
var rail_links: int = 0     ## stations du massif reliées à celle-ci par une ligne
var roads: Array[int] = []  ## remontées reliées au réseau du village par une route + parking (ids)
var skibus: int = 0         ## 0 : pas de skibus ; 1..3 : fréquence
var link_upkeep: int = 0    ## part de l'entretien des lignes du massif payée par cette station
var air: Dictionary = {}    ## aéroport du groupe vu de cette station (GroupTransport.air_for) ; vide = aucun


# --- Achats -----------------------------------------------------------------------------------------------

func next_cost() -> int:
	return BUILD_COST[level + 1] if level < BUILD_COST.size() - 1 else 0


func build_block_reason(money: int) -> String:
	if level >= BUILD_COST.size() - 1:
		return "Gare déjà au plus haut niveau"
	if money < next_cost():
		return "Il manque %d €" % (next_cost() - money)
	return ""


func upgrade(economy: Economy) -> bool:
	if build_block_reason(economy.money) != "" or not economy.spend(next_cost()):
		return false
	level += 1
	return true


func shuttle_cost(target: int) -> int:
	var c: int = 0
	for i: int in range(shuttle + 1, clampi(target, 0, 3) + 1):
		c += SHUTTLE_COST[i]
	return c


## Change la fréquence des navettes (baisser est gratuit). Faux si pas de gare ou pas assez d'argent.
func set_shuttle(target: int, economy: Economy) -> bool:
	target = clampi(target, 0, SHUTTLE_PER_HOUR.size() - 1)
	if level <= 0 or target == shuttle:
		return false
	var c: int = shuttle_cost(target)
	if c > 0 and not economy.spend(c):
		return false
	shuttle = target
	return true


func buy_gondola(economy: Economy) -> bool:
	if level <= 0 or gondola or not economy.spend(GONDOLA_COST):
		return false
	gondola = true
	return true


# --- Accès aux remontées -----------------------------------------------------------------------------------

static func road_cost(length_m: float) -> int:
	return ROAD_COST_BASE + int(round(length_m)) * ROAD_COST_PER_M


func has_road(lift_id: int) -> bool:
	return roads.has(lift_id)


func add_road(lift_id: int, length_m: float, economy: Economy) -> bool:
	if roads.has(lift_id) or not economy.spend(road_cost(length_m)):
		return false
	roads.append(lift_id)
	return true


func skibus_cost(target: int) -> int:
	var c: int = 0
	for i: int in range(skibus + 1, clampi(target, 0, 3) + 1):
		c += SKIBUS_COST[i]
	return c


func set_skibus(target: int, economy: Economy) -> bool:
	target = clampi(target, 0, SKIBUS_PER_HOUR.size() - 1)
	if target == skibus:
		return false
	var c: int = skibus_cost(target)
	if c > 0 and not economy.spend(c):
		return false
	skibus = target
	return true


## Retire les routes des remontées démolies.
func prune_roads(lift_ids: Array[int]) -> void:
	var keep: Array[int] = []
	for id: int in roads:
		if lift_ids.has(id):
			keep.append(id)
	roads = keep


# --- Desserte ---------------------------------------------------------------------------------------------

## Minutes de la gare à la station (télécabine, navette avec l'attente moyenne, sinon à pied).
func travel_minutes() -> int:
	if gondola:
		return GONDOLA_MIN
	if shuttle > 0:
		return 12 + int(round(30.0 / float(SHUTTLE_PER_HOUR[shuttle])))
	return WALK_MIN


## Qualité de la liaison gare → station (0..1) : un long trajet décourage les voyageurs.
func connection() -> float:
	if level <= 0:
		return 0.0
	return clampf(1.15 - float(travel_minutes()) / 60.0 * 1.2, 0.35, 1.0)


func link_label() -> String:
	if gondola:
		return "Télécabine"
	if shuttle > 0:
		return "Navette, %d par heure" % SHUTTLE_PER_HOUR[shuttle]
	return "À pied"


## Part des visiteurs venus en train (0..MAX_SHARE). `snowy` : neige sur la route ; `congestion` : bouchons (>1).
func train_share(snowy: bool, congestion: float = 0.0) -> float:
	if level <= 0:
		return 0.0
	var s: float = BASE_SHARE[level] * connection()
	if snowy:
		s *= SNOW_BOOST
	s += 0.05 * clampf(congestion - 1.0, 0.0, 2.0)
	s += LINK_BONUS * float(rail_links)
	return clampf(s, 0.0, MAX_SHARE)


static func is_busy_day(day: int) -> bool:
	var wd: int = (day - 1) % 7
	return wd >= 5 or SeasonCalendar.holiday_of(day) >= 0


## Voyageurs par jour au plus (rames plus longues le week-end et en vacances).
func seats(day: int) -> int:
	return int(round(float(SEATS[level]) * (1.4 if is_busy_day(day) else 1.0)))


## Facteur de demande : la gare attire séjours et clientèle urbaine, l'aéroport la clientèle internationale.
func demand_factor() -> float:
	var f: float = 1.0 + DEMAND_BONUS[level] * connection() + 0.01 * float(rail_links) * (1.0 if level > 0 else 0.0)
	return f + float(air.get("demand", 0.0))


## Visiteurs en plus que l'accès peut absorber (plafond de ResortSim._access_cap).
func access_bonus(day: int) -> float:
	return float(seats(day)) * connection() + float(air.get("seats", 0))


func daily_costs() -> int:
	var lift_access: int = ROAD_UPKEEP * roads.size() + SKIBUS_UPKEEP[skibus]
	if level <= 0:
		return link_upkeep + lift_access
	return lift_access + link_upkeep + UPKEEP[level] + SHUTTLE_UPKEEP[shuttle] + (GONDOLA_UPKEEP if gondola else 0)


# --- Horaires ---------------------------------------------------------------------------------------------

## Trains du jour, dans l'ordre : {"minute", "kind" ("arr" / "dep"), "from", "grand" (bool)}.
func schedule(day: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if level <= 0:
		return out
	var n: int = MORNING_TRAINS[level] + (2 if is_busy_day(day) else 0)
	var step: float = clampf(150.0 / float(n), 25.0, 60.0)
	for i: int in n:
		var grand: bool = level >= 3 and i % 2 == 0
		var names: Array[String] = GRANDE_ORIGINS if grand else ORIGINS
		out.append({"minute": 488.0 + step * float(i), "kind": "arr", "grand": grand,
			"from": names[(day * 3 + i) % names.size()]})
	var nd: int = maxi(1, n - 1)
	var dstep: float = clampf(80.0 / float(nd), 18.0, 40.0)
	for j: int in nd:
		var grand2: bool = level >= 3 and j % 2 == 1
		var names2: Array[String] = GRANDE_ORIGINS if grand2 else ORIGINS
		out.append({"minute": 945.0 + dstep * float(j), "kind": "dep", "grand": grand2,
			"from": names2[(day * 5 + j) % names2.size()]})
	return out


## Rame visible à la minute `m` : {"offset" (m depuis le quai, 0 = à quai, > 0 = vers la vallée), "doors" (0..1 :
## voyageurs qui descendent), "grand"}. Vide si aucune rame. `approach` : longueur de voie avant le quai.
func train_at(day: int, m: float, approach: float) -> Dictionary:
	for t: Dictionary in schedule(day):
		var t0: float = float(t["minute"])
		var arrive: float = t0 if String(t["kind"]) == "arr" else t0 - DWELL_DEP
		var leave: float = arrive + (DWELL_ARR if String(t["kind"]) == "arr" else DWELL_DEP)
		if m < arrive - RUN_MIN or m > leave + RUN_MIN:
			continue
		var off: float = 0.0
		if m < arrive:
			off = approach * _ease((arrive - m) / RUN_MIN)
		elif m > leave:
			off = approach * _ease((m - leave) / RUN_MIN)
		var doors: float = 0.0
		if String(t["kind"]) == "arr" and m >= arrive and m <= leave:
			doors = (m - arrive) / DWELL_ARR
		return {"offset": off, "doors": doors, "grand": bool(t["grand"])}
	return {}


static func _ease(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	return t * t


# --- Journée ----------------------------------------------------------------------------------------------

## Accès de la journée : répartit `visitors` entre voiture, train (et avion), calcule recette et coûts.
## Renvoie {train_share, rail, air, cars_share, revenue, costs, travel_min, level, link}.
func close_day(day: int, visitors: int, snowy: bool, congestion: float) -> Dictionary:
	var share: float = train_share(snowy, congestion)
	var rail: int = mini(seats(day), int(round(float(visitors) * share)))
	var air_n: int = mini(int(air.get("seats", 0)), int(round(float(visitors) * float(air.get("share", 0.0)))))
	total_rail += rail
	last = {
		"level": level, "train_share": float(rail) / maxf(1.0, float(visitors)), "rail": rail, "air": air_n,
		"car_share": clampf(1.0 - float(rail + air_n) / maxf(1.0, float(visitors)), 0.0, 1.0),
		"revenue": rail * FARE_SHARE, "costs": daily_costs(), "travel_min": travel_minutes(), "link": link_label(),
		"trains": schedule(day).size(), "flights": int(air.get("flights", 0)), "snowy": snowy,
	}
	return last.duplicate()


func is_empty() -> bool:
	return level <= 0 and shuttle == 0 and not gondola and total_rail == 0 and roads.is_empty() and skibus == 0


func to_dict() -> Dictionary:
	return {"level": level, "shuttle": shuttle, "gondola": gondola, "last": last.duplicate(), "total_rail": total_rail,
		"roads": roads.duplicate(), "skibus": skibus}


func load_dict(d: Dictionary) -> void:
	level = clampi(int(d.get("level", 0)), 0, BUILD_COST.size() - 1)
	shuttle = clampi(int(d.get("shuttle", 0)), 0, SHUTTLE_PER_HOUR.size() - 1)
	gondola = bool(d.get("gondola", false))
	var l: Variant = d.get("last", {})
	last = (l as Dictionary).duplicate() if l is Dictionary else {}
	total_rail = maxi(0, int(d.get("total_rail", 0)))
	roads = []
	var r: Variant = d.get("roads", [])
	if r is Array:
		for v: Variant in (r as Array):
			if (v is int or v is float) and not roads.has(int(v)):
				roads.append(int(v))
	skibus = clampi(int(d.get("skibus", 0)), 0, SKIBUS_PER_HOUR.size() - 1)
