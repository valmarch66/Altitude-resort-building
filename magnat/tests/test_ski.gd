extends RefCounted
## Domaine skiable du Hameau (sim/ski.gd) : construction de remontées et de pistes, effets, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _hameau() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash += 3000000
	return g


## Premier tracé de télésiège libre parmi quelques candidats (mêmes que tools/ski_capture.gd).
func _free_lift(g: Game) -> Array[Vector2]:
	for cand: Array in [[Vector2(-110, -208), Vector2(-150, -640)], [Vector2(-160, -208), Vector2(-200, -640)],
			[Vector2(150, -215), Vector2(190, -640)], [Vector2(-60, -230), Vector2(-90, -640)]]:
		if g.city.domain.lift_error(g, g.city, "telesiege", cand[0] as Vector2, cand[1] as Vector2) == "":
			return [cand[0] as Vector2, cand[1] as Vector2]
	return []


func test_ski_start_domain() -> void:
	var g: Game = _hameau()
	var dom: SkiDomain = g.city.domain
	check(dom.lifts.size() == 1 and dom.pistes.size() == 1, "vieux téléski et sa verte au départ")
	check(dom.is_open(0) and dom.piste_open(0), "domaine de départ ouvert")
	check(dom.attract_bonus() == 0.0 and dom.upkeep() == 0, "le domaine d'origine ne compte pas comme celui du joueur")
	check(dom.pistes[0]["pts"].size() >= 3, "piste verte tracée")


func test_ski_lift_errors() -> void:
	var g: Game = _hameau()
	var dom: SkiDomain = g.city.domain
	check(dom.lift_error(g, g.city, "telesiege", Vector2(0, -300), Vector2(0, -320)) != "", "trop court refusé")
	check(dom.lift_error(g, g.city, "telesiege", Vector2(-150, -640), Vector2(-110, -208)) != "", "gare amont plus basse refusée")
	check(dom.lift_error(g, g.city, "telesiege", Vector2(0, -300), Vector2(900, -600)) != "", "hors domaine refusé")
	var ab: Array[Vector2] = _free_lift(g)
	check(ab.size() == 2, "un tracé libre existe")
	g.cash = 1000
	check(dom.lift_error(g, g.city, "telesiege", ab[0], ab[1]).begins_with("Il vous manque"), "trésorerie insuffisante")


func test_ski_build_lift_and_piste() -> void:
	var g: Game = _hameau()
	var dom: SkiDomain = g.city.domain
	var ab: Array[Vector2] = _free_lift(g)
	var cash0: int = g.cash
	check(dom.build_lift(g, g.city, "telesiege", ab[0], ab[1]) == "", "télésiège lancé")
	check(g.cash < cash0, "télésiège payé")
	var li: int = dom.lifts.size() - 1
	check(not dom.is_open(li), "chantier en cours")
	check(dom.lift_top_near(ab[1]) == li, "gare amont retrouvée au toucher")
	var days: int = int(dom.lifts[li]["days"])
	check(days >= 30 and days <= 60, "chantier de 1 à 2 mois (%d j)" % days)
	for d: int in days + 1:
		g.step_day()
	check(dom.is_open(li), "télésiège ouvert")
	check(dom.attract_bonus() > 0.0, "attractivité en plus")
	check(dom.value_bonus(ab[0]) > 0.0 and dom.value_bonus(ab[0] + Vector2(600, 0)) == 0.0, "valeur au pied de la gare seulement")
	check(dom.ski_demand() > 0.0, "clientèle de ski en plus")
	var pts: PackedVector2Array = dom.piste_path(li, 2)
	check(pts.size() >= 3, "piste rouge tracée automatiquement")
	check(pts[0].distance_to(ab[1]) < 60.0, "départ près de la gare amont")
	check(SkiDomain.slopes(pts).x > 0.0, "la piste descend")
	var green: PackedVector2Array = dom.piste_path(li, 0)
	check(SkiDomain.path_length(green) >= SkiDomain.path_length(pts) * 0.95, "une verte serpente plus qu'une rouge")
	var err: String = dom.build_piste(g, g.city, li, 2)
	check(err == "", "piste rouge lancée (%s)" % err)
	var pi: int = dom.pistes.size() - 1
	for d2: int in SkiDomain.PISTE_DAYS + 1:
		g.step_day()
	check(dom.piste_open(pi) and dom.open_pistes_of(li) == 1, "piste ouverte")
	check(dom.lift_capacity(li) > 0.0, "débit de la remontée")


func test_ski_save_roundtrip_and_old_save() -> void:
	var g: Game = _hameau()
	var dom: SkiDomain = g.city.domain
	var ab: Array[Vector2] = _free_lift(g)
	dom.build_lift(g, g.city, "telecabine" if dom.lift_error(g, g.city, "telecabine", ab[0], ab[1]) == "" else "telesiege", ab[0], ab[1])
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	var g2: Game = Game.new()
	check(g2.from_dict(d), "partie rechargée")
	check(g2.city.domain.lifts.size() == 2 and g2.city.domain.pistes.size() == 1, "remontées et pistes conservées")
	var l2: Dictionary = g2.city.domain.lifts[1]
	check((l2["a"] as Vector2).distance_to(ab[0]) < 0.01 and int(l2["left"]) == int(dom.lifts[1]["left"]), "chantier conservé")
	(d["city"] as Dictionary).erase("ski")
	var g3: Game = Game.new()
	check(g3.from_dict(d), "ancienne sauvegarde sans clé ski chargée")
	check(g3.city.domain.lifts.size() == 1 and g3.city.domain.pistes.size() == 1, "domaine de départ par défaut")
	for i: int in 40:
		g3.step_day()
	check(g3.city.domain.is_open(0), "la partie continue")
