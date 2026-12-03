class_name ResortSkier
extends RefCounted
## Un skieur simulé (simulation pure). Lu par le rendu (SkierView), écrit seulement par ResortSim.
## Un skieur simulé peut représenter plusieurs visiteurs (`weight`) quand la foule dépasse le plafond mobile.

enum State { OFFSITE, WALK, QUEUE, RIDE, SKI, LUNCH, GONE }
enum Level { BEGINNER, INTERMEDIATE, EXPERT }
## Que faire en arrivant au bout d'une marche.
enum Goal { NONE, QUEUE, LUNCH, LEAVE }

const JACKET_COUNT: int = 8

var slot: int = 0                 ## indice stable dans ResortSim.skiers
var state: int = State.OFFSITE
var level: int = Level.INTERMEDIATE
var jacket: int = 0               ## indice de teinte de veste (0..JACKET_COUNT-1), palette côté rendu
var helmet: float = 0.0           ## 0 = casque/bonnet clair … 1 = sombre
var weight: float = 1.0           ## visiteurs réels représentés

## Cinématique (lue par le rendu). `prev_pos` = position au pas précédent, pour l'interpolation.
var pos: Vector3 = Vector3.ZERO
var prev_pos: Vector3 = Vector3.ZERO
var dir: Vector3 = Vector3.FORWARD   ## direction de déplacement (unitaire, pente comprise)
var lean: float = 0.0                ## inclinaison dans les virages, -1..1 (signe = côté du virage)
var anim: float = 0.0                ## phase d'animation (pas de marche, virages), cycles

## Machine à états.
var goal: int = Goal.NONE
var target: Vector3 = Vector3.ZERO   ## but de la marche
var lift_id: int = 0                 ## remontée visée / empruntée
var piste_id: int = 0                ## piste en cours
var timer: float = 0.0               ## secondes de simulation restantes (montée, repas)
var ride_down: bool = false          ## redescend en remontée (aucune piste à son niveau en haut)
var s: float = 0.0                   ## distance parcourue le long de la piste (m, plan xz)
var speed: float = 0.0               ## m/s de simulation
var lane: float = 0.0                ## décalage latéral moyen sur la piste (m)
var swing_amp: float = 0.0           ## amplitude des virages (m)
var swing_len: float = 24.0          ## longueur d'onde des virages (m)
var swing_phase: float = 0.0         ## déphasage des virages (cycles), propre à chaque descente
var queue_since: float = 0.0         ## minute d'horloge d'entrée en file

## Programme de la journée (minutes d'horloge).
var leave_minute: float = 960.0
var lunch_minute: float = 720.0
var wants_lunch: bool = false
var ate: bool = false
var runs: int = 0


func is_visible() -> bool:
	return state == State.WALK or state == State.QUEUE or state == State.SKI


func is_on_site() -> bool:
	return state != State.OFFSITE and state != State.GONE


func to_dict() -> Dictionary:
	return {
		"st": state, "lv": level, "j": jacket, "h": helmet, "w": weight,
		"p": [pos.x, pos.y, pos.z], "pp": [prev_pos.x, prev_pos.y, prev_pos.z],
		"d": [dir.x, dir.y, dir.z], "ln": lean, "an": anim,
		"g": goal, "t": [target.x, target.y, target.z], "lf": lift_id, "ps": piste_id,
		"tm": timer, "rd": ride_down, "s": s, "sp": speed, "la": lane, "sa": swing_amp, "sl": swing_len, "sph": swing_phase,
		"qs": queue_since, "lm": leave_minute, "lu": lunch_minute, "wl": wants_lunch, "ate": ate, "r": runs,
	}


func load_dict(d: Dictionary) -> void:
	state = int(d.get("st", State.OFFSITE))
	level = int(d.get("lv", Level.INTERMEDIATE))
	jacket = int(d.get("j", 0))
	helmet = float(d.get("h", 0.0))
	weight = float(d.get("w", 1.0))
	pos = _v3(d.get("p", []))
	prev_pos = _v3(d.get("pp", []))
	dir = _v3(d.get("d", []), Vector3.FORWARD)
	lean = float(d.get("ln", 0.0))
	anim = float(d.get("an", 0.0))
	goal = int(d.get("g", Goal.NONE))
	target = _v3(d.get("t", []))
	lift_id = int(d.get("lf", 0))
	piste_id = int(d.get("ps", 0))
	timer = float(d.get("tm", 0.0))
	ride_down = bool(d.get("rd", false))
	s = float(d.get("s", 0.0))
	speed = float(d.get("sp", 0.0))
	lane = float(d.get("la", 0.0))
	swing_amp = float(d.get("sa", 0.0))
	swing_len = float(d.get("sl", 24.0))
	swing_phase = float(d.get("sph", 0.0))
	queue_since = float(d.get("qs", 0.0))
	leave_minute = float(d.get("lm", 960.0))
	lunch_minute = float(d.get("lu", 720.0))
	wants_lunch = bool(d.get("wl", false))
	ate = bool(d.get("ate", false))
	runs = int(d.get("r", 0))


static func _v3(a: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		var arr: Array = a
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback


static func level_name(lv: int) -> String:
	return ["Débutant", "Intermédiaire", "Expert"][clampi(lv, 0, 2)]
