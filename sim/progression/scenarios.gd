class_name ScenarioRun
extends RefCounted
## Scénarios (lot J, simulation pure) : catalogue des scénarios et partie de scénario en cours.
##
## Un scénario se joue sur la carte actuelle, dans son propre emplacement de sauvegarde (GameSession) :
## situation de départ (argent, date du calendrier, secteurs ouverts, neige), contraintes, objectifs avec
## date limite, et une note de 1 à 3 médailles selon un score (seuils MEDALS).
##
## Utilisation : run = ScenarioRun.create("family") ; chaque soir run.record_day(report, facts) ;
## run.lines(facts) pour l'affichage ; run.status passe à "won" ou "lost" à la date limite (ou plus tôt :
## finish_now() quand l'objectif est rempli et que le scénario le permet).
## facts (état vivant de la station, fourni par la scène) : {"day": int, "stadiums": int, "beds": int,
## "visitors": int, "satisfaction": int}.

## Scénarios : id → définition.
##   start_day / deadline_day : jours de jeu (1 = 15 déc., voir SeasonCalendar) ; deadline = dernier soir.
##   money, sectors (secteurs ouverts, Domain), snow ([bas, haut] cm, facultatif), fall / melt (climat).
##   metric : score mesuré ; MEDALS : seuils de 1, 2 et 3 médailles (le premier = objectif à atteindre).
const CATALOG: Dictionary = {
	"family": {
		"title": "Petite station familiale",
		"pitch": "Un budget serré et le seul Front de neige : faites venir les familles avant les vacances de février.",
		"start_day": 44, "deadline_day": 54, "money": 30000, "sectors": [0], "early_finish": true,
		"metric": "happy_visitors", "min_satisfaction": 70, "medals": [200, 280, 360],
		"goal": "Une journée à %d skieurs et 70 %% de satisfaction",
		"constraints": ["Budget de départ : 30 000 €", "Front de neige uniquement"],
	},
	"no_snow": {
		"title": "Saison sans neige",
		"pitch": "Le ciel reste sec et le printemps arrive : les canons à neige sont indispensables.",
		"start_day": 108, "deadline_day": 122, "money": 60000, "sectors": [0, 1, 2, 3],
		"snow": [12.0, 55.0], "fall": 0.25, "melt": 1.3, "early_finish": false,
		"metric": "profit", "medals": [1, 15000, 40000],
		"goal": "Finir la saison bénéficiaire (bénéfice cumulé > 0 €)",
		"constraints": ["Enneigement très faible", "Peu de chutes de neige"],
	},
	"world_cup": {
		"title": "Coupe du monde",
		"pitch": "La station accueille une épreuve de Coupe du monde : stade et lits doivent être prêts le jour J.",
		"start_day": 37, "deadline_day": 51, "money": 250000, "sectors": [0, 1, 2, 3], "early_finish": false,
		"metric": "lodging_rate", "min_beds": 300, "medals": [80, 90, 97],
		"goal": "Stade de slalom construit et %d %% des lits occupés le jour J",
		"constraints": ["Au moins 300 lits", "Tout le domaine ouvert"],
	},
}
const ORDER: Array[String] = ["family", "no_snow", "world_cup"]

var id: String = ""
var status: String = "running"     ## "running" | "won" | "lost"
var medals: int = 0
var score: int = 0                 ## meilleur score mesuré (voir metric)
var profit: int = 0                ## bénéfice cumulé des journées du scénario
var days_played: int = 0
var objective_met: bool = false    ## l'objectif (1 médaille) est déjà atteint


static func exists(scenario_id: String) -> bool:
	return CATALOG.has(scenario_id)


static func spec_of(scenario_id: String) -> Dictionary:
	return CATALOG.get(scenario_id, {}) as Dictionary


static func create(scenario_id: String) -> ScenarioRun:
	var r: ScenarioRun = ScenarioRun.new()
	r.id = scenario_id
	return r


func spec() -> Dictionary:
	return spec_of(id)


func title() -> String:
	return String(spec().get("title", id))


func deadline_day() -> int:
	return int(spec().get("deadline_day", 1))


func deadline_label() -> String:
	return SeasonCalendar.date_label(deadline_day())


func days_left(today: int) -> int:
	return maxi(0, deadline_day() - today)


func is_over() -> bool:
	return status != "running"


## Texte de l'objectif principal (seuil d'une médaille).
func goal_text() -> String:
	var s: Dictionary = spec()
	var g: String = String(s.get("goal", ""))
	return g % int((s["medals"] as Array)[0]) if g.contains("%d") else g


## Médailles (0..3) obtenues pour un score donné.
func medals_for(value: int) -> int:
	var m: int = 0
	for t: Variant in spec().get("medals", []):
		if value >= int(t):
			m += 1
	return m


## Soir d'une journée : enregistre le rapport (ResortSim.day_ended) et l'état de la station.
## Renvoie true si le scénario vient de se terminer (gagné ou perdu).
func record_day(report: Dictionary, facts: Dictionary) -> bool:
	if is_over():
		return false
	var s: Dictionary = spec()
	var day: int = int(report.get("day", facts.get("day", 0)))
	days_played += 1
	profit += int(report.get("profit", 0))
	match String(s.get("metric", "")):
		"happy_visitors":
			if int(report.get("satisfaction", 0)) >= int(s.get("min_satisfaction", 0)):
				score = maxi(score, int(report.get("visitors", 0)))
		"profit":
			score = profit
		"lodging_rate":
			if day == deadline_day():
				var lodging: Dictionary = report.get("lodging", {}) as Dictionary if report.get("lodging", {}) is Dictionary else {}
				var beds: int = int(lodging.get("beds", facts.get("beds", 0)))
				var ok: bool = int(facts.get("stadiums", 0)) > 0 and beds >= int(s.get("min_beds", 0))
				score = int(lodging.get("rate", 0)) if ok else 0
	objective_met = medals_for(score) > 0
	if day >= deadline_day():
		_finish()
		return true
	return false


## Fin anticipée (objectif atteint, scénario qui le permet). Renvoie true si le scénario se termine.
func finish_now() -> bool:
	if is_over() or not objective_met or not bool(spec().get("early_finish", false)):
		return false
	_finish()
	return true


func can_finish_now() -> bool:
	return not is_over() and objective_met and bool(spec().get("early_finish", false))


func _finish() -> void:
	medals = medals_for(score)
	status = "won" if medals > 0 else "lost"


## Lignes d'objectifs pour l'affichage : [{text, value, done}].
func lines(facts: Dictionary) -> Array[Dictionary]:
	var s: Dictionary = spec()
	var out: Array[Dictionary] = []
	var th: Array = s.get("medals", [])
	match String(s.get("metric", "")):
		"happy_visitors":
			out.append({"text": "Journée à %d skieurs contents (≥ %d %%)" % [int(th[0]), int(s["min_satisfaction"])],
				"value": "record : %d" % score, "done": score >= int(th[0])})
		"profit":
			out.append({"text": "Bénéfice cumulé positif au %s" % deadline_label(),
				"value": "%s €" % _signed(profit), "done": profit >= int(th[0])})
		"lodging_rate":
			var st: int = int(facts.get("stadiums", 0))
			var beds: int = int(facts.get("beds", 0))
			out.append({"text": "Stade de slalom géant construit", "value": "%d" % st, "done": st > 0})
			out.append({"text": "Au moins %d lits" % int(s["min_beds"]), "value": "%d lits" % beds,
				"done": beds >= int(s["min_beds"])})
			out.append({"text": "%d %% des lits occupés le %s" % [int(th[0]), deadline_label()],
				"value": ("%d %%" % score) if days_played > 0 and score > 0 else "jour J", "done": score >= int(th[0])})
	return out


## Seuils des médailles, en texte (« 200 · 280 · 360 skieurs »).
func medal_text() -> String:
	var parts: Array[String] = []
	for t: Variant in spec().get("medals", []):
		parts.append(_format_value(int(t)))
	return " · ".join(parts)


func _format_value(v: int) -> String:
	match String(spec().get("metric", "")):
		"happy_visitors":
			return "%d skieurs" % v
		"profit":
			return "%s €" % _signed(v)
		_:
			return "%d %%" % v


static func _signed(n: int) -> String:
	var a: int = absi(n)
	var s: String = str(a)
	var out: String = ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func to_dict() -> Dictionary:
	return {"id": id, "status": status, "medals": medals, "score": score, "profit": profit,
		"days_played": days_played, "objective_met": objective_met}


static func from_dict(d: Dictionary) -> ScenarioRun:
	var r: ScenarioRun = create(String(d.get("id", "")))
	r.status = String(d.get("status", "running"))
	if not ["running", "won", "lost"].has(r.status):
		r.status = "running"
	r.medals = clampi(int(d.get("medals", 0)), 0, 3)
	r.score = int(d.get("score", 0))
	r.profit = int(d.get("profit", 0))
	r.days_played = int(d.get("days_played", 0))
	r.objective_met = bool(d.get("objective_met", false))
	return r
