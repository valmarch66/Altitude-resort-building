extends RefCounted
## La vie du village (sim/life.gd) : agenda, conditions, imprévus, bilan, avis, demandes, champion, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game(level: int = 4) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash = 5000000
	g.city.domain.level = level
	return g


func _until(g: Game, stop: Callable, limit: int = 800) -> int:
	for d: int in limit:
		if bool(stop.call()):
			return d
		g.step_day()
	return -1


func test_agenda() -> void:
	var g: Game = _game()
	var d: int = g.life.next_date(g, "noel")
	check((10 + d / 30) % 12 == 11 and (10 + (d + 13) / 30) % 12 == 11, "le marché de Noël tient tout entier en décembre")
	check(g.life.error(g, "r_monde", 1) != "" and g.life.locked(g, "r_region") != "", "les grandes courses se méritent")
	var cash: int = g.cash
	var cost: int = Life.cost_of(g, "bal", 1)
	check(g.life.add(g, "bal", 1) == "" and cash - g.cash == cost, "bal annoncé et payé")
	check(g.life.add(g, "bal", 1) != "", "pas deux fois le même")
	check(g.life.add(g, "feu", 1) == "" and g.life.add(g, "noel", 0) == "" and g.life.add(g, "flambeaux", 0) != "", "trois au plus")
	var last: int = -100
	for e: Dictionary in g.life.plan:
		check(int(e["start"]) >= last + Life.GAP, "jamais deux à la fois")
		last = int(e["start"]) + Life.days_of(String(e["id"]))
	check(g.life.cancel(g, "noel") == "" and g.life.planned("noel").is_empty(), "annulation avant l'ouverture")
	g.cash = 10
	check(g.life.add(g, "flambeaux", 0).contains("manque"), "sans argent, pas de fête")


func test_running_and_result() -> void:
	var g: Game = _game()
	var base: float = g.life.tour(g)
	g.life.add(g, "concert", 2)
	check(_until(g, func() -> bool: return not g.life.running(g).is_empty()) > 0, "le concert ouvre")
	check(g.life.tour(g) > base + 0.1, "plus de visiteurs pendant la fête")
	check(g.life.cancel(g, "concert") != "", "trop tard pour annuler")
	var e: Dictionary = g.life.running(g)
	e["trouble"] = "vedette"
	var c0: int = g.cash
	check(not g.life.pending(g).is_empty() and g.life.answer(g, 0) == "" and g.cash < c0 and g.life.pending(g).is_empty(), "l'imprévu se règle une fois")
	check(_until(g, func() -> bool: return g.life.plan.is_empty()) >= 0 and g.life.log.size() == 1, "le bilan est écrit")
	check(int(g.life.log[0]["stars"]) >= 4 and g.life.fame > 2.0 and g.life.fun > 0.05, "une grande fête rend célèbre")
	check(g.life.next_date(g, "concert") > g.day, "on peut la refaire")


func test_budget_matters() -> void:
	var g: Game = _game()
	for id: String in ["bal", "noel", "feu", "concert", "terroir", "trail", "cinema", "alpage", "r_club"]:
		check(g.life.crowd(g, id, 2) > g.life.crowd(g, id, 0), "le grandiose attire plus : " + id)
		var worst: int = g.life.income(g, id, 0, 0.1) - Life.cost_of(g, id, 0)
		check(worst < 0, "une fête ratée coûte : " + id)


func test_reviews_and_requests() -> void:
	var g: Game = _game()
	for d: int in 200:
		g.step_day()
	check(g.life.reviews.size() >= 5 and g.life.note >= 1.0 and g.life.note <= 5.0, "des avis arrivent : %.2f" % g.life.note)
	check(not g.life.request.is_empty(), "un habitant demande quelque chose")
	g.life.request = {"kind": "fete", "from": "rose", "goal": 0.7, "until": g.day + 100, "day": g.day}
	var m: float = g.mairie
	g.life.add(g, "bal", 1)
	_until(g, func() -> bool: return g.life.granted > 0, 80)
	check(g.life.granted == 1 and g.mairie > m, "la fête exauce la demande")
	g.life.request = {"kind": "commerces", "from": "rose", "goal": 9.0, "until": g.day + 2, "day": g.day}
	for d2: int in 4:
		g.step_day()
	check(g.life.request.has("closed"), "une demande oubliée s'éteint")


func test_champion() -> void:
	var g: Game = _game()
	check(g.life.support(g, "maya") == "" and g.life.support(g, "noe") != "", "une seule recrue")
	g.life.champion["train"] = 2
	var f: float = float(g.life.champion["form"])
	for d: int in 720:
		g.step_day()
	check(float(g.life.champion["form"]) > f + 25.0 and int(g.life.champion["races"]) == 8, "deux hivers : %d courses, forme %.0f" % [int(g.life.champion["races"]), float(g.life.champion["form"])])
	for q: Array in g.life.champion["last"] as Array:
		check(int(q[1]) >= 1 and int(q[1]) <= Life.FIELD, "place possible")


func test_save() -> void:
	var g: Game = _game()
	g.life.add(g, "bal", 1)
	g.life.add(g, "feu", 2)
	g.life.support(g, "lea")
	for d: int in 90:
		g.step_day()
	var t: String = JSON.stringify(g.to_dict())
	var h: Game = Game.new()
	check(h.from_dict(JSON.parse_string(t) as Dictionary), "relecture")
	check(JSON.stringify(h.life.to_dict()) == JSON.stringify(g.life.to_dict()), "vie du village retrouvée")
	for d2: int in 40:
		g.step_day()
		h.step_day()
	check(h.life.log.size() == g.life.log.size() and h.life.reviews.size() == g.life.reviews.size(), "la suite est la même")
	var old: Dictionary = JSON.parse_string(t) as Dictionary
	old.erase("life")
	var o: Game = Game.new()
	check(o.from_dict(old) and o.life.plan.is_empty() and o.life.note == 3.4, "une ancienne partie s'ouvre")
