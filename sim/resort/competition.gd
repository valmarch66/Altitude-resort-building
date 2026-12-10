class_name Competition
extends RefCounted
## Courses sur le stade de slalom géant (étape 13, lot U) : simulation pure.
##
## Une course part du haut du stade : les coureurs descendent un par un (animés par RaceView), puis le
## classement s'affiche avec la recette. Deux formats :
##  - la « Coupe régionale de géant » (événement ResortEvents.Kind.GS_CUP accepté au bilan) : course
##    gratuite le jour de l'événement, primes de sponsors, renommée ;
##  - la « Course du club » : le joueur l'organise lui-même un jour ordinaire (frais, petite recette).
## Une seule course par jour. Temps tirés au SimRng (déterministe), affichés au centième.

const RACERS: int = 6
const CLUB_COST: int = 1500
const CLUB_BASE: int = 2200             ## inscriptions et buvette
const CUP_BASE: int = 4000              ## primes et droits télé de la coupe (en plus de l'événement)
const PER_SPECTATOR: int = 4            ## par visiteur présent
const CUP_REPUTATION: int = 2
const FIRST: Array[String] = ["Léa", "Hugo", "Inès", "Tom", "Chloé", "Nils", "Manon", "Enzo", "Zoé", "Lucas",
	"Jade", "Mathis", "Ambre", "Noah", "Elsa", "Sacha", "Lina", "Théo", "Romane", "Axel"]
const CLUBS: Array[String] = ["SC des Combes", "Ski-club du Val", "Club des Neiges", "Team Glacier",
	"SC Haute-Vallée", "Club du Col", "Les Chamois", "SC des Crêtes"]
const BIBS: Array[Color] = [Color("C8323C"), Color("2A5FA8"), Color("E0A030"), Color("2E7D57"), Color("6B3FA0"),
	Color("1D3447"), Color("D8662A"), Color("3C8DA0")]

var race: Dictionary = {}               ## course en cours ou terminée aujourd'hui ; vide = aucune
var day: int = -1                       ## jour de la dernière course
var total_races: int = 0
var best_time: float = 0.0              ## record du stade (s)


## Raison du refus ("" si une course est possible aujourd'hui).
func block_reason(today: int, has_stadium: bool, money: int, cup: bool) -> String:
	if not has_stadium:
		return "Il faut un stade de slalom géant (outil Pistes)."
	if day == today:
		return "Une course par jour : revenez demain."
	if not cup and money < CLUB_COST:
		return "Il faut %d € pour organiser la course." % CLUB_COST
	return ""


## Tire une course (coureurs, temps, classement). `cup` : coupe de l'événement du jour.
static func make_race(seed_value: int, cup: bool, stadium_length: float, racers: int = RACERS) -> Dictionary:
	var r: SimRng = SimRng.new(seed_value)
	var base: float = clampf(stadium_length / 4.6, 45.0, 75.0)   # un géant dure environ une minute
	var names: Array[String] = []
	var list: Array[Dictionary] = []
	for i: int in racers:
		var n: String = FIRST[r.range_int(0, FIRST.size() - 1)]
		var guard: int = 0
		while names.has(n) and guard < 20:
			n = FIRST[r.range_int(0, FIRST.size() - 1)]
			guard += 1
		names.append(n)
		var initial: String = String.chr(65 + r.range_int(0, 25))
		var t: float = snappedf(base + r.range_float(0.0, 4.5) + (1.5 if r.next_float() < 0.15 else 0.0), 0.01)
		list.append({"bib": i + 1, "name": "%s %s." % [n, initial], "club": CLUBS[r.range_int(0, CLUBS.size() - 1)],
			"color": BIBS[i % BIBS.size()].to_html(false), "time": t, "lane": r.range_float(-0.35, 0.35)})
	var ranking: Array[int] = []
	for i: int in list.size():
		ranking.append(i)
	ranking.sort_custom(func(a: int, b: int) -> bool: return float(list[a]["time"]) < float(list[b]["time"]))
	return {"title": "Coupe régionale de géant" if cup else "Course du club", "cup": cup, "racers": list,
		"ranking": ranking, "paid": false}


## Démarre la course du jour (frais payés pour la course du club). Renvoie la course, ou {} si refusée.
func start(today: int, seed_value: int, cup: bool, has_stadium: bool, stadium_length: float, economy: Economy) -> Dictionary:
	if block_reason(today, has_stadium, economy.money if economy != null else 0, cup) != "":
		return {}
	if not cup and economy != null and not economy.spend(CLUB_COST):
		return {}
	race = make_race(seed_value + today * 7919, cup, stadium_length)
	day = today
	return race


static func income_for(cup: bool, spectators: int) -> int:
	return (CUP_BASE if cup else CLUB_BASE) + PER_SPECTATOR * maxi(0, spectators)


## Fin de course (tous les coureurs arrivés) : recette encaissée une fois, record, compteur.
func finish(spectators: int, economy: Economy, events: ResortEvents, pos: Vector3) -> int:
	if race.is_empty() or bool(race.get("paid", false)):
		return 0
	race["paid"] = true
	var cup: bool = bool(race["cup"])
	var income: int = income_for(cup, spectators)
	race["income"] = income
	total_races += 1
	var rank: Array = race["ranking"]
	var win: float = float((race["racers"] as Array)[int(rank[0])]["time"])
	if best_time <= 0.0 or win < best_time:
		best_time = win
		race["record"] = true
	if economy != null:
		economy.earn("events", income, pos)
	if cup and events != null:
		events.reputation = mini(ResortEvents.REPUTATION_MAX, events.reputation + CUP_REPUTATION)
	return income


static func time_text(t: float) -> String:
	var m: int = int(t) / 60
	var s: float = t - float(m * 60)
	return ("%d:%05.2f" % [m, s]).replace(".", ",")


func to_dict() -> Dictionary:
	return {"day": day, "total": total_races, "best": best_time}


func load_dict(d: Dictionary) -> void:
	day = int(d.get("day", -1))
	total_races = maxi(0, int(d.get("total", 0)))
	best_time = maxf(0.0, float(d.get("best", 0.0)))
