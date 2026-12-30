extends RefCounted
## Le casino (sim/casino.gd) : autorisation, un seul par village, comptes, agrandissements, voisinage, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash = 40000000
	return g


func _ready_game() -> Game:
	var g: Game = _game()
	g.city.tier = 2
	g.city.domain.level = 5
	g.mairie = 70.0
	return g


func _built() -> Game:
	var g: Game = _ready_game()
	g.casino.file = 0
	check(g.city.start_build(g, Casino.ID, g.casino.spot(g), 0.0, {}) == "", "chantier lancé")
	g.city.civic_at(g.casino.p)["left"] = 0
	g.firms.refresh(g)
	return g


func test_authorisation() -> void:
	var g: Game = _game()
	var p: int = g.casino.spot(g)
	check(p >= 0, "une parcelle convient")
	check(g.city.can_build(g, Casino.ID, p).contains("autorisation"), "pas de casino sans autorisation")
	check(g.casino.ask(g) != "", "refusé : le hameau est trop petit")
	g.city.tier = 2
	g.city.domain.level = 5
	g.mairie = 50.0
	check(g.casino.ask(g).contains("mairie"), "refusé : relation trop faible")
	check(g.casino.give(g) == "" and g.mairie >= 57.0 and g.casino.give(g) != "", "mécénat : la relation remonte, une fois par mois")
	var cash: int = g.cash
	check(g.casino.ask(g) == "" and cash - g.cash == Casino.FILE_COST, "dossier déposé et payé")
	for d: int in Casino.FILE_DAYS:
		g.step_day()
	check(g.casino.file == 0 and g.city.can_build(g, Casino.ID, g.casino.spot(g)) == "", "autorisé après l'étude")


func test_only_one() -> void:
	var g: Game = _built()
	check(g.casino.exists() and g.casino.is_open(g), "ouvert")
	check(g.city.can_build(g, Casino.ID, g.casino.spot(g)) != "", "un seul par village")
	check(g.casino.ask(g) != "", "pas de second dossier")


func test_accounts() -> void:
	var g: Game = _built()
	var r: Dictionary = g.casino.month(g, 1)
	check(int(r["ebitda"]) == int(r["sales"]) - int(r["costs"]), "compte équilibré")
	check(int(r["visitors"]) > int(g.casino.month(g, 4)["visitors"]), "plus de monde en février qu'en mai")
	check(Casino.levy(30000.0) == 6000.0 and Casino.levy(300000.0) / 300000.0 > 0.5, "prélèvement lourd et progressif")
	var low: int = int(g.casino.month(g, 1)["want"])
	g.city.people.tour_supply = [400, 200, 100]
	g.city.people.ski_cap = 700.0
	check(int(g.casino.month(g, 1)["want"]) > low * 2, "la clientèle suit les lits de la station")
	for d: int in 30:
		g.step_day()
	check(not g.casino.last.is_empty() and int(g.last_report["casino"]) == int(g.casino.last["got"]), "le bilan du mois montre le casino")
	check(g.casino.jobs(g) == Casino.BASE_HEADS and g.city.firm_jobs >= float(Casino.BASE_HEADS), "emplois comptés")


func test_net_worth_matches_page() -> void:
	var g: Game = _ready_game()
	g.casino.file = 0
	g.casino.loan = 0
	g.city.start_build(g, Casino.ID, g.casino.spot(g), 0.0, {"credit": true})
	var a: Dictionary = PagesWealth.assets(g)
	check(int(a["immo"]) + int(a["terrain"]) + int(a["placement"]) + int(a["cash"]) + int(a["firms"]) - int(a["debt"]) == g.net_worth(), "la fiche patrimoine tombe juste")


func test_credit() -> void:
	var g: Game = _built()
	g.city.people.tour_supply = [400, 200, 100]
	g.city.people.ski_cap = 700.0
	var plan: Dictionary = g.casino.funding(g, 1600000, true, "spectacle")
	check(int(plan["loan"]) <= 960000 and int(plan["loan"]) + int(plan["down"]) == 1600000, "au plus 60 % à crédit")
	g.casino.ext["salle"] = 0
	check(g.casino.extend(g, "spectacle", true) == "", "agrandissement à crédit")
	var before: int = g.casino.loan
	for d: int in 30:
		g.step_day()
	check(before == 0 or g.casino.loan < before, "le prêt se rembourse")
	if g.casino.loan > 0:
		check(g.casino.repay(g) == "" and g.casino.loan_left() == 0, "prêt soldé")


func test_extensions_in_order() -> void:
	var g: Game = _built()
	check(g.casino.extend(g, "hotel", false) != "", "l'hôtel attend la salle et le spectacle")
	var cap: int = int(g.casino.month(g, 1)["cap"])
	for id: String in ["salle", "spectacle", "hotel"]:
		check(g.casino.extend(g, id, false) == "", "%s lancé" % id)
		check(g.casino.extend(g, id, false) != "", "un agrandissement à la fois")
		for d: int in int(Casino.ext_of(id)["days"]):
			g.casino.step_day(g)
		check(g.casino.has(id), "%s ouvert" % id)
	check(int(g.casino.month(g, 1)["cap"]) > cap and int(g.casino.month(g, 1)["rooms"]) > 0, "plus de places, des chambres louées")
	check(g.casino.next_ext().is_empty() and g.casino.charm(g) > 5.0, "casino complet, station plus attirante")


func test_policy_and_neighbours() -> void:
	var g: Game = _built()
	var near: int = -1
	for q: int in City.parcel_count():
		if q != g.casino.p and City.center(q).distance_to(City.center(g.casino.p)) < Casino.NOISE_M:
			near = q
			break
	var calm: float = g.city.service_bonus(near)
	check(g.casino.set_policy(g, "soirees") == "", "grandes soirées")
	check(g.city.service_bonus(near) < calm - 0.03, "le voisinage perd de la valeur")
	check(g.casino.calm() < 60, "calme en baisse")
	g.mairie = 20.0
	check(g.casino.set_policy(g, "village") == "" and g.casino.set_policy(g, "soirees") != "", "le maire refuse les soirées quand la relation est mauvaise")
	check(is_equal_approx(g.city.service_bonus(near), calm), "le calme revient")
	g.attract = 20.0
	var poor: int = int(g.casino.month(g, 1, "", "prestige")["want"])
	g.attract = 95.0
	check(int(g.casino.month(g, 1, "", "prestige")["want"]) > poor * 2, "le prestige demande une station renommée")


func test_demolish_and_save() -> void:
	var g: Game = _built()
	g.casino.ext["salle"] = 12
	g.casino.policy = "prestige"
	var t: Game = Game.new()
	check(t.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary), "partie relue")
	check(t.casino.p == g.casino.p and int(t.casino.ext["salle"]) == 12 and t.casino.policy == "prestige" and t.casino.paid == g.casino.paid, "casino sauvegardé")
	check(t.net_worth() == g.net_worth(), "même patrimoine après chargement")
	var old: Dictionary = g.to_dict()
	(old["casino"] as Dictionary)["p"] = 0
	check(t.from_dict(old) and not t.casino.exists(), "une parcelle sans casino est ignorée")
	var p: int = g.casino.p
	check(g.city.demolish(g, p, -1) == "", "démolition possible")
	check(not g.casino.exists() and g.casino.file == -1 and g.city.night_noise == 0.0, "l'autorisation est à redemander")


func test_no_long_dash() -> void:
	for d: Dictionary in Casino.EXTS + Casino.POLICIES + [Casino.ITEM]:
		for k: Variant in d:
			check(not str(d[k]).contains("—"), "%s : pas de tiret long" % String(d["name"]))
