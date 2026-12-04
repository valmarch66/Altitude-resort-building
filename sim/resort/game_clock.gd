class_name GameClock
extends RefCounted
## Horloge de jeu (simulation pure, aucune horloge réelle).
##
## Unités : `step(dt)` reçoit des « secondes de simulation » = secondes réelles × vitesse du jeu (0..3).
## Une seconde de simulation fait avancer l'horloge affichée de CLOCK_SCALE secondes (85) :
## la journée de ski (8 h 30 → 17 h, 510 min) dure donc 510 × 60 / 85 = 360 s, soit 6 min réelles à ×1.
## Les skieurs, eux, se déplacent en secondes de simulation à des vitesses « visuelles » (voir ResortSim).
##
## Déroulé d'une journée : 8 h 00 arrivées (avant-ouverture) → 8 h 30 ouverture → 17 h 00 fermeture
## (plus d'embarquement) → 17 h 30 fin de journée (bilan) → nuit accélérée ×NIGHT_SPEEDUP (~8 s réelles)
## → 8 h 00 le lendemain.

signal day_started(day: int)
signal lifts_opened(day: int)
signal lifts_closed(day: int)
signal day_ended(day: int)

const CLOCK_SCALE: float = 85.0      ## secondes d'horloge par seconde de simulation
const DAY_START: float = 480.0       ## 8 h 00 : premières arrivées
const OPEN: float = 510.0            ## 8 h 30 : ouverture des remontées
const CLOSE: float = 1020.0          ## 17 h 00 : fermeture des remontées
const DAY_END: float = 1050.0        ## 17 h 30 : derniers départs, bilan de la journée
const NIGHT_SPEEDUP: float = 75.0    ## la nuit (14 h 30) passe en ~8 s réelles à ×1

enum Phase { PRE_OPEN, OPEN, CLOSING, NIGHT }

var day: int = 1
var minutes: float = DAY_START       ## minutes depuis minuit (0..1440)
var phase: int = Phase.PRE_OPEN


## Avance l'horloge de `dt` secondes de simulation et émet les événements franchis.
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	var rate: float = CLOCK_SCALE / 60.0 * (NIGHT_SPEEDUP if phase == Phase.NIGHT else 1.0)
	minutes += dt * rate
	match phase:
		Phase.PRE_OPEN:
			if minutes >= OPEN:
				phase = Phase.OPEN
				lifts_opened.emit(day)
		Phase.OPEN:
			if minutes >= CLOSE:
				phase = Phase.CLOSING
				lifts_closed.emit(day)
		Phase.CLOSING:
			if minutes >= DAY_END:
				phase = Phase.NIGHT
				day_ended.emit(day)
		Phase.NIGHT:
			if minutes >= 1440.0 + DAY_START:
				day += 1
				minutes = DAY_START
				phase = Phase.PRE_OPEN
				day_started.emit(day)


## Minutes d'horloge écoulées pour `dt` secondes de simulation (hors nuit).
static func clock_minutes(dt: float) -> float:
	return dt * CLOCK_SCALE / 60.0


## Secondes de simulation correspondant à `m` minutes d'horloge (hors nuit).
static func sim_seconds(m: float) -> float:
	return m * 60.0 / CLOCK_SCALE


func is_open() -> bool:
	return phase == Phase.OPEN


func is_night() -> bool:
	return phase == Phase.NIGHT


## Heure décimale 0..24 pour l'ambiance (Atmosphere.set_hour).
func hour() -> float:
	return fmod(minutes, 1440.0) / 60.0


## Minutes de la journée affichées (0..1439), pour Hud.set_clock.
func minute_of_day() -> int:
	return int(fmod(minutes, 1440.0))


## Jour affiché : après minuit (nuit), c'est déjà le jour suivant.
func display_day() -> int:
	return day + 1 if minutes >= 1440.0 else day


## Texte « 9 h 05 ».
func label() -> String:
	var m: int = minute_of_day()
	return "%d h %02d" % [m / 60, m % 60]


func to_dict() -> Dictionary:
	return {"day": day, "minutes": minutes, "phase": phase}


func load_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	minutes = float(d.get("minutes", DAY_START))
	phase = int(d.get("phase", Phase.PRE_OPEN))
