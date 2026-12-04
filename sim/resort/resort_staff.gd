class_name ResortStaff
extends RefCounted
## Personnel et damage de nuit (simulation pure, étape 6).
##
## - Pisteurs-secouristes : sécurité. Il en faut ~1 pour 4 pistes vertes ou bleues et 1 pour 2 rouges ou
##   noires (`patrollers_needed`). En dessous, les skieurs s'en plaignent et, certains matins, un
##   accident survient sur une rouge ou une noire (grosse perte de satisfaction ce jour-là).
## - Moniteurs : avec une école de ski, chaque moniteur rend les débutants plus contents et attire
##   quelques visiteurs de plus (jusqu'à INSTRUCTOR_USEFUL moniteurs).
## - Damage de nuit : léger (coût habituel) ou complet (double coût, pistes parfaites le matin). En
##   léger, après une chute de neige, les pistes sont bosselées.
## Salaires et damage sont prélevés au bilan du soir.
##
## Sauvegarde : to_dict / load_dict, champs facultatifs (ADR-005).

enum Grooming { LIGHT, FULL }

const PATROLLER_WAGE: int = 150
const INSTRUCTOR_WAGE: int = 120
const MAX_STAFF: int = 20
const GROOMING_COST: Array[int] = [100, 200]       ## par piste et par nuit (léger = Economy.PISTE_GROOMING)
const GROOMING_NAMES: Array[String] = ["Léger", "Complet"]
const INSTRUCTOR_USEFUL: int = 4
const INSTRUCTOR_SAT: int = 2                      ## points de satisfaction par moniteur utile
const INSTRUCTOR_DEMAND: float = 4.0               ## visiteurs attirés par moniteur utile
const ACCIDENT_CHANCE: float = 0.2                 ## par pisteur manquant, chaque matin
const ACCIDENT_POINTS: int = -10
const FULL_GROOMING_POINTS: int = 5
const BUMPY_POINTS: int = -4

var patrollers: int = 1
var instructors: int = 0
var grooming: int = Grooming.LIGHT
var accident: String = ""            ## piste de l'accident du jour ("" : aucun)
var rng: SimRng


func _init(seed_value: int = 1) -> void:
	rng = SimRng.new(seed_value * 4243 + 5)


## Pisteurs conseillés pour ces pistes.
static func patrollers_needed(pistes: Array[Piste]) -> int:
	var easy: int = 0
	var steep: int = 0
	for p: Piste in pistes:
		if p.difficulty >= Piste.Difficulty.RED:
			steep += 1
		else:
			easy += 1
	if easy + steep == 0:
		return 0
	return maxi(1, ceili(float(easy) / 4.0 + float(steep) / 2.0))


func set_patrollers(n: int) -> void:
	patrollers = clampi(n, 0, MAX_STAFF)


func set_instructors(n: int) -> void:
	instructors = clampi(n, 0, MAX_STAFF)


func set_grooming(g: int) -> void:
	grooming = clampi(g, Grooming.LIGHT, Grooming.FULL)


func wages() -> int:
	return patrollers * PATROLLER_WAGE + instructors * INSTRUCTOR_WAGE


## Surcoût du damage par rapport au forfait habituel (déjà compté dans Economy.daily_costs).
func grooming_extra(piste_count: int) -> int:
	return maxi(0, GROOMING_COST[grooming] - Economy.PISTE_GROOMING) * piste_count


func useful_instructors(has_school: bool) -> int:
	return mini(instructors, INSTRUCTOR_USEFUL) if has_school else 0


## Matin : tirage d'un accident si les pisteurs manquent (`steep` : noms des rouges et noires ouvertes).
func roll_accident(needed: int, steep: Array[String]) -> void:
	accident = ""
	var missing: int = needed - patrollers
	if missing <= 0 or steep.is_empty():
		return
	if rng.next_float() < minf(0.8, ACCIDENT_CHANCE * float(missing)):
		accident = steep[rng.range_int(0, steep.size() - 1)]


## Raisons de satisfaction (même format que ResortSim.satisfaction_reasons).
## `fresh_snow` : il a neigé cette nuit (météo du jour neige fraîche ou mauvais temps).
func satisfaction_reasons(needed: int, has_school: bool, fresh_snow: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if patrollers < needed:
		out.append({"text": "Pas assez de pisteurs-secouristes (%d sur %d conseillés)" % [patrollers, needed],
			"points": -mini(10, 3 * (needed - patrollers))})
	if accident != "":
		out.append({"text": "Accident sur la piste %s : secours trop lents" % accident, "points": ACCIDENT_POINTS})
	var useful: int = useful_instructors(has_school)
	if useful > 0:
		out.append({"text": "Moniteurs de ski pour les débutants", "points": INSTRUCTOR_SAT * useful})
	if grooming == Grooming.FULL:
		out.append({"text": "Pistes parfaitement damées ce matin", "points": FULL_GROOMING_POINTS})
	elif fresh_snow:
		out.append({"text": "Pistes bosselées après la neige (damage léger)", "points": BUMPY_POINTS})
	return out


func to_dict() -> Dictionary:
	return {"patrollers": patrollers, "instructors": instructors, "grooming": grooming,
		"accident": accident, "rng": rng.state}


func load_dict(d: Dictionary) -> void:
	set_patrollers(int(d.get("patrollers", patrollers)))
	set_instructors(int(d.get("instructors", 0)))
	set_grooming(int(d.get("grooming", Grooming.LIGHT)))
	accident = String(d.get("accident", ""))
	if d.has("rng"):
		rng.state = int(d["rng"])
