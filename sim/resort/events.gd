class_name ResortEvents
extends RefCounted
## Événements et météo de la station (simulation pure, étape 5).
##
## Déroulé, lisible en un coup d'œil au bilan du soir :
##   1. Au soir du jour J-1, `end_day` tire la météo du lendemain et, de temps en temps, propose UN
##      événement pour demain (« Demain : Coupe régionale de géant, +30 % de visiteurs, coût 8 000 »).
##      Seuls les événements dont les conditions sont remplies sont proposés (stade, snowpark, restaurant).
##   2. Le joueur accepte (coût payé tout de suite) ou refuse, en un geste.
##   3. Au matin, `start_day` active la météo et l'événement accepté : la demande et la satisfaction
##      changent toute la journée (facteurs lus par ResortSim), un bandeau l'annonce.
##   4. Au soir du jour J, l'événement rapporte (sponsors, inscriptions, consommations) et donne de la
##      renommée ; son résultat s'affiche dans le bilan.
## La renommée (0..REPUTATION_MAX) attire un peu plus de visiteurs chaque jour et s'érode lentement.
##
## Sauvegarde : to_dict / load_dict, chaque champ facultatif avec un défaut neutre (ADR-005) : une
## partie d'avant les événements se recharge sans « météo du jour » ni événement, comme avant.

enum Kind { GS_CUP, FREESTYLE, FAMILY, NIGHT }
enum Weather { SUNNY, FRESH_SNOW, BAD }

const NONE: int = -1
## Conditions : "stadium" (stade de géant posé), "snowpark", "restaurant" (au moins un restaurant).
## demand : multiplicateur de la demande du jour ; satisfaction : points le jour J ;
## sponsor : recette fixe ; per_visitor : recette par visiteur du jour ; reputation : renommée gagnée.
const SPECS: Dictionary = {
	Kind.GS_CUP: {"name": "Coupe régionale de géant", "short": "Coupe de géant", "requires": "stadium",
		"cost": 8000, "demand": 1.30, "satisfaction": 6, "sponsor": 6000, "per_visitor": 6, "reputation": 8},
	Kind.FREESTYLE: {"name": "Contest freestyle", "short": "Contest freestyle", "requires": "snowpark",
		"cost": 5000, "demand": 1.25, "satisfaction": 5, "sponsor": 3500, "per_visitor": 5, "reputation": 6},
	Kind.FAMILY: {"name": "Week-end famille", "short": "Week-end famille", "requires": "",
		"cost": 2000, "demand": 1.15, "satisfaction": 5, "sponsor": 0, "per_visitor": 6, "reputation": 3},
	Kind.NIGHT: {"name": "Nocturne au village", "short": "Nocturne au village", "requires": "restaurant",
		"cost": 3000, "demand": 1.10, "satisfaction": 4, "sponsor": 0, "per_visitor": 10, "reputation": 4},
}
const REQUIRE_TEXT: Dictionary = {"stadium": "un stade de slalom géant", "snowpark": "un snowpark",
	"restaurant": "un restaurant"}
## Météo : demande × facteur, points de satisfaction, chute de neige (0..1) pour le rendu.
const WEATHER: Dictionary = {
	Weather.SUNNY: {"name": "Grand beau", "demand": 1.10, "satisfaction": 4, "snowfall": 0.0,
		"reason": "Grand beau temps"},
	Weather.FRESH_SNOW: {"name": "Neige fraîche", "demand": 1.15, "satisfaction": 6, "snowfall": 0.45,
		"reason": "Neige fraîche, poudreuse au matin"},
	Weather.BAD: {"name": "Mauvais temps", "demand": 0.75, "satisfaction": -6, "snowfall": 1.0,
		"reason": "Mauvais temps (vent, visibilité)"},
}
const WEATHER_ODDS: Array[float] = [0.5, 0.3, 0.2]    ## grand beau, neige fraîche, mauvais temps
const OFFER_CHANCE: float = 0.6                     ## chance d'une proposition un soir sans événement
const OFFER_FIRST_DAY: int = 2                      ## pas de proposition avant le soir du jour 2
const REPUTATION_MAX: int = 40
const REPUTATION_DEMAND: float = 1.0                ## visiteurs attirés par point de renommée
const BAD_WEATHER_RESULT: float = 0.5               ## sous le mauvais temps, renommée gagnée × 0,5

var weather_today: int = NONE       ## NONE : météo neutre (premier jour, ancienne partie)
var weather_next: int = NONE        ## prévision annoncée au bilan du soir
var active: int = NONE              ## événement du jour
var scheduled: int = NONE           ## événement accepté pour demain
var offer: int = NONE               ## événement proposé pour demain (en attente de réponse)
var reputation: int = 0
var last_result: Dictionary = {}    ## résultat du dernier événement (pour le bilan)
var rng: SimRng


func _init(seed_value: int = 1) -> void:
	rng = SimRng.new(seed_value * 7919 + 17)


static func spec(kind: int) -> Dictionary:
	return SPECS.get(kind, {})


static func weather_spec(w: int) -> Dictionary:
	return WEATHER.get(w, {})


## Événements possibles avec ce contexte ({"stadium": bool, "snowpark": bool, "restaurant": bool}).
static func eligible(context: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for k: int in SPECS:
		var req: String = String(SPECS[k]["requires"])
		if req == "" or bool(context.get(req, false)):
			out.append(k)
	return out


## Condition manquante, en clair (« Demande un snowpark »), ou "" si l'événement est possible.
static func missing_text(kind: int, context: Dictionary) -> String:
	var req: String = String(spec(kind).get("requires", ""))
	if req == "" or bool(context.get(req, false)):
		return ""
	return "Demande %s" % String(REQUIRE_TEXT.get(req, req))


# --- Effets du jour (lus par ResortSim) -------------------------------------------------------------

func demand_factor() -> float:
	var f: float = 1.0
	if active != NONE:
		f *= float(spec(active)["demand"])
	if weather_today != NONE:
		f *= float(weather_spec(weather_today)["demand"])
	return f


func reputation_demand() -> float:
	return float(reputation) * REPUTATION_DEMAND


## Raisons de satisfaction du jour {"text", "points"} (même format que ResortSim.satisfaction_reasons).
func satisfaction_reasons() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if weather_today != NONE:
		var ws: Dictionary = weather_spec(weather_today)
		out.append({"text": String(ws["reason"]), "points": int(ws["satisfaction"])})
	if active != NONE:
		out.append({"text": "%s aujourd'hui" % String(spec(active)["name"]), "points": int(spec(active)["satisfaction"])})
	return out


## Chute de neige du jour pour le rendu (0..1) ; -1 : rien de prévu (garder le réglage par défaut).
func snowfall() -> float:
	if weather_today == NONE:
		return -1.0
	return float(weather_spec(weather_today)["snowfall"])


## Bandeau du jour : « Coupe de géant aujourd'hui · Grand beau », ou "" si rien à annoncer.
func banner_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if active != NONE:
		parts.append("%s aujourd'hui" % String(spec(active)["short"]))
	if weather_today != NONE and (active != NONE or weather_today != Weather.SUNNY):
		parts.append(String(weather_spec(weather_today)["name"]))
	return " · ".join(parts)


## Recette de l'événement du jour pour `visitors` visiteurs (0 sans événement).
func event_income(visitors: int) -> int:
	if active == NONE:
		return 0
	var s: Dictionary = spec(active)
	return int(s["sponsor"]) + int(s["per_visitor"]) * maxi(0, visitors)


# --- Calendrier ---------------------------------------------------------------------------------------

## Matin : la prévision devient la météo du jour, l'événement accepté devient l'événement du jour.
func start_day() -> void:
	weather_today = weather_next
	active = scheduled
	scheduled = NONE
	offer = NONE


## Soir du jour `day` : clôt l'événement du jour (résultat), érode la renommée, tire la météo de demain
## et éventuellement une proposition. `income` : recette de l'événement déjà encaissée.
## Renvoie le résultat de l'événement du jour ({} sans événement).
func end_day(day: int, visitors: int, income: int, context: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if active != NONE:
		var s: Dictionary = spec(active)
		# Visiteurs dus à l'événement : la part de la journée au-delà de la demande sans lui.
		var extra: int = visitors - int(round(float(visitors) / float(s["demand"])))
		var rep: int = int(s["reputation"])
		if weather_today == Weather.BAD:
			rep = int(round(float(rep) * BAD_WEATHER_RESULT))
		reputation = mini(REPUTATION_MAX, reputation + rep)
		result = {"kind": active, "name": String(s["name"]), "day": day, "visitors": visitors,
			"extra_visitors": maxi(0, extra), "income": income, "cost": int(s["cost"]),
			"profit": income - int(s["cost"]), "reputation": rep, "bad_weather": weather_today == Weather.BAD}
		last_result = result
	elif reputation > 0 and day % 2 == 0:
		reputation -= 1   # la renommée s'érode doucement sans événement
	active = NONE
	weather_next = roll_weather()
	offer = NONE
	if scheduled == NONE and day >= OFFER_FIRST_DAY and result.is_empty() and rng.next_float() < OFFER_CHANCE:
		var pool: Array[int] = eligible(context)
		if not pool.is_empty():
			# Les grands événements (stade, snowpark) passent devant quand ils sont possibles.
			var big: Array[int] = []
			for k: int in pool:
				if String(SPECS[k]["requires"]) in ["stadium", "snowpark"]:
					big.append(k)
			var from: Array[int] = big if (not big.is_empty() and rng.next_float() < 0.6) else pool
			offer = from[rng.range_int(0, from.size() - 1)]
	return result


func roll_weather() -> int:
	var r: float = rng.next_float()
	var acc: float = 0.0
	for i: int in WEATHER_ODDS.size():
		acc += WEATHER_ODDS[i]
		if r < acc:
			return i
	return Weather.SUNNY


## Le joueur accepte la proposition : renvoie le coût à payer (0 si rien à accepter). L'appelant paie.
func accept() -> int:
	if offer == NONE:
		return 0
	scheduled = offer
	offer = NONE
	return int(spec(scheduled)["cost"])


func decline() -> void:
	offer = NONE


## Proposition lisible pour le bilan : {kind, name, cost, demand_pct, text} ou {} sans proposition.
func offer_info() -> Dictionary:
	if offer == NONE:
		return {}
	var s: Dictionary = spec(offer)
	var pct: int = int(round((float(s["demand"]) - 1.0) * 100.0))
	return {"kind": offer, "name": String(s["name"]), "cost": int(s["cost"]), "demand_pct": pct,
		"reputation": int(s["reputation"]),
		"text": "+%d %% de visiteurs, renommée +%d" % [pct, int(s["reputation"])]}


func to_dict() -> Dictionary:
	return {"weather_today": weather_today, "weather_next": weather_next, "active": active,
		"scheduled": scheduled, "offer": offer, "reputation": reputation,
		"last_result": last_result.duplicate(true), "rng": rng.state}


## Recharge ; toute clé absente garde son défaut neutre (ancienne sauvegarde).
func load_dict(d: Dictionary) -> void:
	weather_today = _kind_or_none(d.get("weather_today", NONE), WEATHER)
	weather_next = _kind_or_none(d.get("weather_next", NONE), WEATHER)
	active = _kind_or_none(d.get("active", NONE), SPECS)
	scheduled = _kind_or_none(d.get("scheduled", NONE), SPECS)
	offer = _kind_or_none(d.get("offer", NONE), SPECS)
	reputation = clampi(int(d.get("reputation", 0)), 0, REPUTATION_MAX)
	var lr: Variant = d.get("last_result", {})
	last_result = (lr as Dictionary).duplicate(true) if lr is Dictionary else {}
	if d.has("rng"):
		rng.state = int(d["rng"])


static func _kind_or_none(v: Variant, table: Dictionary) -> int:
	if not (v is int or v is float):
		return NONE
	var k: int = int(v)
	return k if table.has(k) else NONE
