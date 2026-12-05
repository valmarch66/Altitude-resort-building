class_name LiftOps
extends RefCounted
## Exploitation des remontées (étape 11, lot Q) : vent du jour tiré par la météo, consigne de vent
## « Lent » ou « Normal » choisie par remontée (Lift.wind_slow), arrêts d'urgence et fermetures.
## Simulation pure : aucun Node, aléatoire via SimRng, temps = minutes d'horloge passées par l'appelant.
##   - vent < seuil « fort » du type : marche normale ;
##   - vent fort, consigne « Lent » : débit divisé par deux ;
##   - vent fort, consigne « Normal » : plein débit, mais risque d'arrêt (STOP_PER_HOUR, STOP_MINUTES) ;
##   - vent ≥ seuil de fermeture : remontée fermée, quelle que soit la consigne.
## Sauvegarde : clé facultative "lift_ops" de ResortSim (absente = vent calme jusqu'au lendemain).

enum Status { CALM, SLOWED, RISKY, STOPPED, CLOSED }

## Seuils de vent (km/h) par type de remontée : « slow » = vent fort (consigne appliquée), « close » = fermeture.
## Le tapis, au sol, ne craint presque rien ; le télésiège (sièges ouverts, suspendus) est le plus sensible.
const WIND_LIMITS: Dictionary = {
	Lift.Kind.TBAR: {"slow": 50.0, "close": 80.0},
	Lift.Kind.CHAIR: {"slow": 40.0, "close": 65.0},
	Lift.Kind.CARPET: {"slow": 65.0, "close": 100.0},
	Lift.Kind.GONDOLA: {"slow": 45.0, "close": 72.0},
	Lift.Kind.CABLE_CAR: {"slow": 55.0, "close": 90.0},
}
## Vent moyen du jour (km/h, min..max) selon la météo (ResortEvents.Weather ; NONE = journée neutre).
const WEATHER_WIND: Dictionary = {
	ResortEvents.NONE: [6.0, 18.0],
	ResortEvents.Weather.SUNNY: [6.0, 24.0],
	ResortEvents.Weather.FRESH_SNOW: [16.0, 40.0],
	ResortEvents.Weather.BAD: [30.0, 58.0],
}
const CALM_KMH: float = 12.0            ## vent d'une partie chargée sans état (ancienne sauvegarde)
const HOUR_FIRST: float = 480.0         ## 8 h : premier relevé horaire
const HOURS: int = 11                   ## relevés de 8 h à 18 h
const GUST_MIN: float = 0.7             ## rafales : × 0,7 à × 1,35 du vent moyen selon l'heure
const GUST_MAX: float = 1.35
const STOP_PER_HOUR: float = 0.6        ## arrêts par heure en vent fort avec la consigne « Normal »
const STOP_MINUTES: float = 25.0        ## durée d'un arrêt d'urgence (minutes d'horloge)
const SLOW_FACTOR: float = 0.5

var rng: SimRng
var base_kmh: float = CALM_KMH
var hourly: Array[float] = []          ## facteur de rafale par heure (vide = vent constant)
var stopped_until: Dictionary = {}     ## lift_id -> minute d'horloge de remise en marche
var stops_today: Dictionary = {}       ## lift_id -> nombre d'arrêts du jour
var closed_today: Dictionary = {}      ## lift_id -> true : fermée par le vent au moins une fois aujourd'hui


func _init(seed_value: int = 1) -> void:
	rng = SimRng.new(seed_value * 4513 + 29)


static func limits(kind: int) -> Dictionary:
	return WIND_LIMITS.get(kind, WIND_LIMITS[Lift.Kind.TBAR])


## Nouveau jour : vent moyen tiré selon la météo du jour, rafales heure par heure.
func start_day(weather: int) -> void:
	var r: Array = WEATHER_WIND.get(weather, WEATHER_WIND[ResortEvents.NONE])
	base_kmh = rng.range_float(float(r[0]), float(r[1]))
	hourly.clear()
	for i: int in HOURS:
		hourly.append(rng.range_float(GUST_MIN, GUST_MAX))
	stopped_until.clear()
	stops_today.clear()
	closed_today.clear()


## Vent (km/h) à la minute d'horloge `minute`, interpolé entre deux relevés horaires.
func wind_at(minute: float) -> float:
	if hourly.is_empty():
		return base_kmh
	var h: float = clampf((minute - HOUR_FIRST) / 60.0, 0.0, float(HOURS - 1))
	var i: int = mini(int(h), HOURS - 2)
	return base_kmh * lerpf(hourly[i], hourly[i + 1], h - float(i))


func status(l: Lift, minute: float) -> int:
	var w: float = wind_at(minute)
	var lim: Dictionary = limits(l.kind)
	if w >= float(lim["close"]):
		return Status.CLOSED
	if float(stopped_until.get(l.id, -1.0)) > minute:
		return Status.STOPPED
	if w >= float(lim["slow"]):
		return Status.SLOWED if l.wind_slow else Status.RISKY
	return Status.CALM


## Part du débit nominal disponible (0 = à l'arrêt ou fermée).
func throughput_factor(l: Lift, minute: float) -> float:
	match status(l, minute):
		Status.CLOSED, Status.STOPPED:
			return 0.0
		Status.SLOWED:
			return SLOW_FACTOR
	return 1.0


func is_closed(l: Lift, minute: float) -> bool:
	return status(l, minute) == Status.CLOSED


## Avance de `dt_min` minutes d'horloge : tire les arrêts des remontées en vent fort sans ralentissement.
func tick(lifts: Array[Lift], minute: float, dt_min: float) -> void:
	var p: float = 1.0 - exp(-STOP_PER_HOUR * dt_min / 60.0)
	for l: Lift in lifts:
		match status(l, minute):
			Status.CLOSED:
				closed_today[l.id] = true
			Status.RISKY:
				if rng.next_float() < p:
					stopped_until[l.id] = minute + STOP_MINUTES
					stops_today[l.id] = int(stops_today.get(l.id, 0)) + 1


## Raisons de satisfaction liées au vent (fermetures, arrêts du jour).
func satisfaction_reasons(lifts: Array[Lift]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Lift in lifts:
		if closed_today.has(l.id):
			out.append({"text": "%s fermé à cause du vent" % l.name, "points": -3})
		var n: int = int(stops_today.get(l.id, 0))
		if n > 0:
			out.append({"text": "Arrêts du %s à cause du vent" % l.name, "points": -mini(6, 2 * n)})
	return out


static func status_text(st: int) -> String:
	match st:
		Status.SLOWED:
			return "marche lente"
		Status.RISKY:
			return "risque d'arrêt"
		Status.STOPPED:
			return "à l'arrêt (rafales)"
		Status.CLOSED:
			return "fermé (vent)"
	return "calme"


func to_dict() -> Dictionary:
	var su: Dictionary = {}
	for k: Variant in stopped_until:
		su[str(k)] = float(stopped_until[k])
	var st: Dictionary = {}
	for k: Variant in stops_today:
		st[str(k)] = int(stops_today[k])
	var cl: Array[int] = []
	for k: Variant in closed_today:
		cl.append(int(k))
	return {"base": base_kmh, "hourly": hourly.duplicate(), "rng": rng.state, "stopped": su, "stops": st, "closed": cl}


func load_dict(d: Dictionary) -> void:
	base_kmh = float(d.get("base", CALM_KMH))
	hourly.clear()
	var hv: Variant = d.get("hourly", [])
	if hv is Array and (hv as Array).size() == HOURS:
		for v: Variant in hv:
			hourly.append(float(v))
	if d.has("rng"):
		rng.state = int(d["rng"])
	stopped_until.clear()
	var sv: Variant = d.get("stopped", {})
	if sv is Dictionary:
		for k: Variant in sv:
			stopped_until[int(k)] = float((sv as Dictionary)[k])
	stops_today.clear()
	var tv: Variant = d.get("stops", {})
	if tv is Dictionary:
		for k: Variant in tv:
			stops_today[int(k)] = int((tv as Dictionary)[k])
	closed_today.clear()
	var cv: Variant = d.get("closed", [])
	if cv is Array:
		for v: Variant in cv:
			closed_today[int(v)] = true


# ---------------------------------------------------------------------------------------------
# Confort autour d'une remontée (fiche) : distance aux toilettes et à la restauration
# ---------------------------------------------------------------------------------------------
## Bâtiments qui offrent des toilettes au public, et ceux qui servent à manger.
const TOILET_TYPES: Array[String] = [BuildingCatalog.TICKETS, BuildingCatalog.RENTAL, BuildingCatalog.RESTAURANT,
	BuildingCatalog.ALTITUDE_RESTAURANT, BuildingCatalog.SCHOOL, BuildingCatalog.APRES_SKI, BuildingCatalog.SHOPS,
	BuildingCatalog.SPORT_SHOP, BuildingCatalog.HOTEL, BuildingCatalog.LUXURY_HOTEL]
const FOOD_TYPES: Array[String] = [BuildingCatalog.RESTAURANT, BuildingCatalog.ALTITUDE_RESTAURANT, BuildingCatalog.APRES_SKI]
## Bornes (m, plan xz) des niveaux de confort : Proche, Assez proche, Éloigné ; au-delà : Loin.
const COMFORT_BANDS: Array[float] = [150.0, 350.0, 700.0]
const COMFORT_WORDS: Array[String] = ["Proche", "Assez proche", "Éloigné", "Loin"]


## Distance (m) de la gare la plus proche (aval ou amont) au bâtiment le plus proche parmi `types` (INF : aucun).
static func nearest_distance(l: Lift, buildings: Array[Building], types: Array[String]) -> float:
	var best: float = INF
	for b: Building in buildings:
		if not types.has(b.type_id):
			continue
		var c: Vector2 = b.rect().get_center()
		best = minf(best, minf(c.distance_to(Vector2(l.bottom.x, l.bottom.z)), c.distance_to(Vector2(l.top.x, l.top.z))))
	return best


## Niveau 0 (Proche) à 3 (Loin) pour une distance ; INF = 3.
static func comfort_level(dist: float) -> int:
	for i: int in COMFORT_BANDS.size():
		if dist <= COMFORT_BANDS[i]:
			return i
	return COMFORT_BANDS.size()


## {"toilets": {dist, level, word}, "food": {…}} pour la fiche d'une remontée.
static func comfort(l: Lift, buildings: Array[Building]) -> Dictionary:
	var out: Dictionary = {}
	for key: String in ["toilets", "food"]:
		var d: float = nearest_distance(l, buildings, TOILET_TYPES if key == "toilets" else FOOD_TYPES)
		var lv: int = comfort_level(d)
		out[key] = {"dist": d, "level": lv, "word": COMFORT_WORDS[lv] if d < INF else "Aucune"}
	return out
