class_name SeasonCalendar
extends RefCounted
## Calendrier de saison (simulation pure, étape 6).
##
## Le jour de jeu (GameClock.day, 1, 2, 3…) devient une date : une saison va du 15 décembre au
## 15 avril (SEASON_DAYS jours), puis la suivante recommence le 15 décembre ; la station et l'argent
## sont conservés. Les vacances scolaires amènent plus de visiteurs (HOLIDAY_DEMAND).
## Le soir du dernier jour, `record_day` renvoie le bilan de la saison (meilleur jour, total, note).
##
## Sauvegarde : to_dict / load_dict, champs facultatifs (une ancienne partie commence ses statistiques
## de saison au chargement).

const SEASON_DAYS: int = 122
const START_DAY_OF_MONTH: int = 15
## Mois de la saison : nom abrégé, nombre de jours.
const MONTHS: Array[Array] = [["déc.", 31], ["janv.", 31], ["févr.", 28], ["mars", 31], ["avr.", 30]]
## Vacances scolaires (index de jour dans la saison, 0 = 15 décembre).
const HOLIDAYS: Array[Dictionary] = [
	{"name": "Vacances de Noël", "from": 5, "to": 19},        # 20 déc. → 3 janv.
	{"name": "Vacances d'hiver", "from": 54, "to": 83},       # 7 févr. → 8 mars
	{"name": "Vacances de printemps", "from": 110, "to": 121},  # 4 → 15 avr.
]
const HOLIDAY_DEMAND: float = 1.35

var season: int = 1          ## saison des statistiques en cours
var days: int = 0
var visitors: int = 0
var profit: int = 0
var sat_sum: int = 0
var best_day: int = 0        ## jour de jeu du meilleur jour (le plus de visiteurs)
var best_visitors: int = 0
var last_season: Dictionary = {}


static func index_in_season(day: int) -> int:
	return posmod(day - 1, SEASON_DAYS)


static func season_of(day: int) -> int:
	return (maxi(day, 1) - 1) / SEASON_DAYS + 1


## Mois de la saison (0 = décembre … 4 = avril) et jour du mois.
static func month_and_day(day: int) -> Vector2i:
	var i: int = index_in_season(day) + START_DAY_OF_MONTH - 1
	var m: int = 0
	while m < MONTHS.size() - 1 and i >= int(MONTHS[m][1]):
		i -= int(MONTHS[m][1])
		m += 1
	return Vector2i(m, i + 1)


static func month_index(day: int) -> int:
	return month_and_day(day).x


## « 15 déc. », « 1er janv. ».
static func date_label(day: int) -> String:
	var md: Vector2i = month_and_day(day)
	return "%s %s" % ["1er" if md.y == 1 else str(md.y), String(MONTHS[md.x][0])]


static func is_last_day(day: int) -> bool:
	return index_in_season(day) == SEASON_DAYS - 1


## Index des vacances en cours ce jour-là (dans HOLIDAYS), -1 hors vacances.
static func holiday_of(day: int) -> int:
	var i: int = index_in_season(day)
	for h: int in HOLIDAYS.size():
		if i >= int(HOLIDAYS[h]["from"]) and i <= int(HOLIDAYS[h]["to"]):
			return h
	return -1


static func demand_factor(day: int) -> float:
	return HOLIDAY_DEMAND if holiday_of(day) >= 0 else 1.0


## Annonce pour le bilan du soir `day` (vacances de demain) : "" si rien à dire.
static func holiday_notice(day: int) -> String:
	var h: int = holiday_of(day + 1)
	var pct: int = int(round((HOLIDAY_DEMAND - 1.0) * 100.0))
	if h < 0:
		return ("Fin des %s : retour au calme demain" % String(HOLIDAYS[holiday_of(day)]["name"]).to_lower()) if holiday_of(day) >= 0 else ""
	var last: int = day + 1 + int(HOLIDAYS[h]["to"]) - index_in_season(day + 1)
	if holiday_of(day) != h:
		return "Demain : début des %s, +%d %% de visiteurs jusqu'au %s" % [String(HOLIDAYS[h]["name"]).to_lower(), pct, date_label(last)]
	return "%s : +%d %% de visiteurs jusqu'au %s" % [String(HOLIDAYS[h]["name"]), pct, date_label(last)]


## Note de saison (1 à 5 étoiles) selon la satisfaction moyenne.
static func grade(avg_satisfaction: float) -> int:
	if avg_satisfaction >= 85.0:
		return 5
	if avg_satisfaction >= 70.0:
		return 4
	if avg_satisfaction >= 55.0:
		return 3
	if avg_satisfaction >= 40.0:
		return 2
	return 1


## Soir du jour `day` : cumule la journée. Le dernier jour de la saison, renvoie le bilan de saison
## ({season, days, visitors, profit, best_day, best_date, best_visitors, satisfaction, stars}) et remet
## les compteurs à zéro pour la saison suivante ; sinon {}.
func record_day(day: int, day_visitors: int, day_profit: int, satisfaction: int) -> Dictionary:
	var s: int = season_of(day)
	if s != season:
		_reset(s)   # partie reprise en cours de route : les compteurs repartent de cette saison
	days += 1
	visitors += maxi(0, day_visitors)
	profit += day_profit
	sat_sum += satisfaction
	if day_visitors > best_visitors or best_day == 0:
		best_visitors = maxi(0, day_visitors)
		best_day = day
	if not is_last_day(day):
		return {}
	var avg: float = float(sat_sum) / float(maxi(1, days))
	var out: Dictionary = {"season": season, "days": days, "visitors": visitors, "profit": profit,
		"best_day": best_day, "best_date": date_label(best_day), "best_visitors": best_visitors,
		"satisfaction": int(round(avg)), "stars": grade(avg)}
	last_season = out.duplicate()
	_reset(season + 1)
	return out


func _reset(s: int) -> void:
	season = s
	days = 0
	visitors = 0
	profit = 0
	sat_sum = 0
	best_day = 0
	best_visitors = 0


func to_dict() -> Dictionary:
	return {"season": season, "days": days, "visitors": visitors, "profit": profit, "sat_sum": sat_sum,
		"best_day": best_day, "best_visitors": best_visitors, "last_season": last_season.duplicate()}


func load_dict(d: Dictionary, day: int) -> void:
	_reset(int(d.get("season", season_of(day))))
	days = int(d.get("days", 0))
	visitors = int(d.get("visitors", 0))
	profit = int(d.get("profit", 0))
	sat_sum = int(d.get("sat_sum", 0))
	best_day = int(d.get("best_day", 0))
	best_visitors = int(d.get("best_visitors", 0))
	var ls: Variant = d.get("last_season", {})
	last_season = (ls as Dictionary).duplicate() if ls is Dictionary else {}
