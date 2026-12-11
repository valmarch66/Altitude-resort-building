class_name GameplayState
extends RefCounted
## État des activités de l'étape 13 (lot U) : hélicoptère, courses, dameuse pilotée, missions et succès,
## dernière visite (gains hors ligne). Simulation pure, sauvegardée sous la clé facultative « gameplay »
## de la partie (ADR-005 : absente = valeurs par défaut, les anciennes sauvegardes se rechargent telles quelles).

var heli: HelicopterOps = HelicopterOps.new()
var race: Competition = Competition.new()
var missions: DailyMissions = DailyMissions.new()
var hand_grooms: int = 0
var best_groom_score: int = 0
var best_groom_stars: int = 0
var best_visitors: int = 0
var last_seen_unix: int = 0             ## horodatage réel de la dernière sauvegarde (0 = inconnu)
## Compteurs du jour (remis à zéro quand le jour change).
var counters_day: int = -1
var today: Dictionary = {}


func _reset_today(d: int) -> void:
	counters_day = d
	today = {"hand_grooms_today": 0, "groom_stars_today": 0, "races_today": 0, "built_today": 0,
		"rescues_start": heli.total_rescues, "heliski_start": heli.total_heliski}


## À appeler au début de chaque jour (et au chargement) : compteurs du jour.
func ensure_day(d: int) -> void:
	if d != counters_day:
		_reset_today(d)


func note(key: String, value: int = 1) -> void:
	today[key] = int(today.get(key, 0)) + value


func note_groom(result: Dictionary) -> void:
	hand_grooms += 1
	note("hand_grooms_today")
	today["groom_stars_today"] = maxi(int(today.get("groom_stars_today", 0)), int(result.get("stars", 0)))
	best_groom_score = maxi(best_groom_score, int(result.get("score", 0)))
	best_groom_stars = maxi(best_groom_stars, int(result.get("stars", 0)))


## Faits lus par les missions et succès. `extra` : faits fournis par la scène (visiteurs, recettes…).
func facts(extra: Dictionary) -> Dictionary:
	var f: Dictionary = extra.duplicate()
	for k: String in ["hand_grooms_today", "groom_stars_today", "races_today", "built_today", "chain_opened_today", "chain_upgraded_today"]:
		f[k] = int(today.get(k, 0))
	f["rescues_today"] = heli.total_rescues - int(today.get("rescues_start", heli.total_rescues))
	f["heliski_today"] = heli.total_heliski - int(today.get("heliski_start", heli.total_heliski))
	f["rescues"] = heli.total_rescues
	f["heliski"] = heli.total_heliski
	f["races"] = race.total_races
	f["hand_grooms"] = hand_grooms
	f["best_groom_stars"] = best_groom_stars
	f["has_pad"] = heli.has_pad
	best_visitors = maxi(best_visitors, int(extra.get("visitors_today", 0)))
	f["best_visitors"] = best_visitors
	return f


func to_dict() -> Dictionary:
	return {"heli": heli.to_dict(), "race": race.to_dict(), "missions": missions.to_dict(),
		"hand_grooms": hand_grooms, "best_groom_score": best_groom_score, "best_groom_stars": best_groom_stars,
		"best_visitors": best_visitors, "last_seen": last_seen_unix, "counters_day": counters_day,
		"today": today.duplicate()}


func load_dict(d: Dictionary) -> void:
	heli.load_dict(_dict(d.get("heli", {})))
	race.load_dict(_dict(d.get("race", {})))
	missions.load_dict(_dict(d.get("missions", {})))
	hand_grooms = maxi(0, int(d.get("hand_grooms", 0)))
	best_groom_score = maxi(0, int(d.get("best_groom_score", 0)))
	best_groom_stars = clampi(int(d.get("best_groom_stars", 0)), 0, 3)
	best_visitors = maxi(0, int(d.get("best_visitors", 0)))
	last_seen_unix = maxi(0, int(d.get("last_seen", 0)))
	counters_day = int(d.get("counters_day", -1))
	today = _dict(d.get("today", {})).duplicate()


static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}
