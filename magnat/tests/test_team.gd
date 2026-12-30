extends RefCounted
## Mon équipe (sim/team.gd) : chaque effet se voit vraiment dans les comptes, et l'économie affichée est celle qui a été faite.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game(lots: int = 3) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash = 6000000
	for i: int in lots:
		g.buy(g.listings()[0], g.listings()[0].ask, 0.3, 20)
	for l: Lot in g.my_lots():
		l.condition = 90.0
		l.dpe = 3
		g.set_rent(l, "annee", g.fair_month(l))
		l.tenant = true
	return g


## La même partie relue : même jour, même hasard.
func _twin(g: Game) -> Game:
	var t: Game = Game.new()
	t.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary)
	return t


func _veteran(g: Game, who: String) -> void:
	check(g.team.hire(g, who) == "", "%s engagé" % who)
	(g.team.staff[String(Team.person(who)["post"])] as Dictionary)["since"] = g.day - Team.RAMP
	g.team.refresh(g)


func test_posts_and_people() -> void:
	for p: Dictionary in Team.POSTS:
		var id: String = String(p["id"])
		var n: int = Team.candidates(id).size()
		check(id == Team.RENTAL or n >= (1 if id in ["energie", "travaux"] else 2), "%s : %d candidat(s)" % [id, n])
	for q: Dictionary in Team.PEOPLE:
		check(int(q["wage"]) > 0 and String(q["plus"]) != "" and String(q["minus"]) != "", "%s : salaire, qualité, limite" % String(q["id"]))
		for k: String in ["plus", "minus", "bio"]:
			check(not String(q[k]).contains("—"), "%s : pas de tiret long" % String(q["id"]))


func test_architect_cuts_real_costs() -> void:
	var g: Game = _game()
	var t: Game = _twin(g)
	_veteran(g, "bruno")
	var l: Lot = g.my_lots()[0]
	var lt: Lot = t.lot(l.id)
	var w: Dictionary = Catalog.work("full")
	var full: int = t.works_cost(lt, w, 1)
	var cut: int = g.works_cost(l, w, 1)
	check(cut < full and absf(1.0 - float(cut) / float(full) - 0.09) < 0.01, "rénovation 9 %% moins chère (%d au lieu de %d)" % [cut, full])
	g.set_rent(l, "", 0)
	check(g.start_works(l, "full", 1) == "", "chantier lancé")
	check(absi(int(g.team.ledger(g, "architecte")["month"]) - (full - cut)) <= 1, "l'économie comptée est l'écart de prix")
	check(l.work_paid == int(float(cut) * 0.4), "acompte noté")
	# Renvoyer l'architecte en cours de chantier ne change pas ce qui a été versé.
	g.team.dismiss(g, "architecte")
	var due: int = l.work_cost - l.work_paid
	var cash: int = g.cash
	l.work_days_left = 1
	g._finish_works(l)
	check(cash - g.cash == due, "le solde tient compte de l'acompte réel")
	var a: Dictionary = g.city.project("immeuble", {})
	_veteran(g, "bruno")
	var b: Dictionary = g.city.project("immeuble", {})
	check(int(b["cost"]) < int(a["cost"]) and int(b["team_saved"]) == int(a["cost"]) - int(b["cost"]), "immeuble neuf moins cher, écart noté")
	_veteran(g, "alix")
	check(int(g.city.project("immeuble", {})["days"]) < int(a["days"]), "Alix raccourcit les chantiers")


func test_tax_loans_charges_measured() -> void:
	for who: String in ["denis", "gaspard", "lison"]:
		var g: Game = _game(5)
		for l: Lot in g.my_lots():
			l.rent_price *= 12       # de quoi payer de l'impôt
		var t: Game = _twin(g)
		_veteran(g, who)
		var post: String = String(Team.person(who)["post"])
		for d: int in 30:
			g.step_day()
			t.step_day()
		var last: int = int(g.team.ledger(g, post)["last"])
		var gap: int = g.cash - t.cash + int(Team.person(who)["wage"])
		check(last > 0, "%s : économie du mois %d" % [who, last])
		check(absi(gap - last) <= maxi(60, last / 5), "%s : écart réel de trésorerie %d pour %d affichés" % [who, gap, last])
		check(int(g.last_report["team"]) == int(Team.person(who)["wage"]) and int(g.last_report["team_saved"]) == last, "%s : salaire et économie au bilan" % who)


func test_site_manager_avoids_overruns() -> void:
	var worse: Array[int] = [0, 0]
	var saved: int = 0
	for k: int in 2:
		var g: Game = _game(1)
		if k == 1:
			_veteran(g, "marc")
		var l: Lot = g.my_lots()[0]
		for i: int in 60:
			l.work_id = ""
			l.work_days_left = 0
			g.cash = 5000000
			var cost: int = g.works_cost(l, Catalog.work("refresh"), 0)
			g.start_works(l, "refresh", 0)
			worse[k] += 1 if l.work_cost > cost else 0
		if k == 1:
			saved = int(g.team.ledger(g, "travaux")["total"])
	check(worse[0] > 5 and worse[1] < worse[0] / 2, "dérapages : %d sans, %d avec" % [worse[0], worse[1]])
	check(saved > 0, "surcoûts évités comptés (%d)" % saved)


func test_estimate_is_honest() -> void:
	var g: Game = _game(1)
	for p: Dictionary in Team.PEOPLE:
		var f: Dictionary = g.team.forecast(g, p)
		check(int(f["net"]) == int(f["saved"]) - int(p["wage"]), "%s : estimation cohérente" % String(p["id"]))
		check(int(f["net"]) < 0, "%s : pas encore rentable avec un seul bien" % String(p["id"]))
	for l: Lot in g.my_lots():
		l.loan_left = 6000000
	check(int(g.team.forecast(g, Team.person("gaspard"))["net"]) > 0 and String(g.team.best(g, "courtier")["id"]) == "gaspard", "le bon courtier se rentabilise sur une grosse dette")


func test_hire_change_leave() -> void:
	var g: Game = _game(1)
	g.team.hire(g, "clara")
	check(g.team.effect(g, "fiscaliste", "tax") < 0.08, "moitié d'efficacité le premier jour")
	check(g.team.hire(g, "clara") != "", "pas deux fois la même personne")
	for d: int in 10:
		g.step_day()
	var cash: int = g.cash
	var cost: int = g.team.leave_cost(g, "fiscaliste")
	g.team.hire(g, "denis")
	check(cost >= 900 and cash - g.cash == cost, "préavis payé au changement")
	check(String(g.team.holder(g, "fiscaliste")["id"]) == "denis" and g.team.count(g) == 1, "un seul fiscaliste")
	g.team.dismiss(g, "fiscaliste")
	check(g.team.count(g) == 0 and g.city.team_rebate == 0.0, "poste libéré")


func test_rental_manager_account() -> void:
	var g: Game = _game(3)
	for l: Lot in g.my_lots():
		if g.rent_modes(l).has("saison"):
			g.set_rent(l, "saison", g.fair_week(l))
	Butler.hire(g, true, "emile")
	check(String(g.team.holder(g, Team.RENTAL)["id"]) == "emile", "le gestionnaire fait partie de l'équipe")
	for d: int in 40:
		g.step_day()
	var a: Dictionary = g.team.ledger(g, Team.RENTAL)
	check(int(a["paid"]) >= 4200 and int(a["total"]) > 0, "gestionnaire : payé %d, rapporté %d" % [int(a["paid"]), int(a["total"])])


func test_save_and_old_games() -> void:
	var g: Game = _game(2)
	Butler.hire(g, true, "jeanne")
	g.team.hire(g, "alix")
	g.team.hire(g, "gaspard")
	for d: int in 35:
		g.step_day()
	var t: Game = _twin(g)
	check(JSON.stringify(t.team.to_dict()) == JSON.stringify(g.team.to_dict()), "équipe et comptes sauvegardés")
	check(is_equal_approx(t.city.team_rebate, g.city.team_rebate) and t.city.team_rebate > 0.0, "remise rétablie au chargement")
	var old: Dictionary = g.to_dict()
	old.erase("team")
	old.erase("casino")
	for ld: Variant in (old["lots"] as Array):
		(ld as Dictionary).erase("work_paid")
	var o: Game = Game.new()
	check(o.from_dict(JSON.parse_string(JSON.stringify(old)) as Dictionary), "une ancienne partie s'ouvre")
	check(bool(o.butler["on"]) and String(o.team.holder(o, Team.RENTAL)["id"]) == "jeanne", "le gestionnaire déjà engagé reste en poste")
	check(o.team.staff.is_empty() and o.city.team_rebate == 0.0 and not o.casino.exists(), "ni équipe ni casino imposés")
	for d2: int in 31:
		o.step_day()
	check(int(o.team.ledger(o, Team.RENTAL)["paid"]) > 0, "son compte s'ouvre tout seul")


func test_one_tip_only() -> void:
	var g: Game = _game(1)
	g.flags["rent_month"] = true
	var n: int = 0
	for d: int in 90:
		g.step_day()
		for w: Dictionary in g.news.slice(0, 6):
			if String(w["text"]).begins_with("Conseil : ") and int(w.get("day", -1)) == g.day:
				n += 1
	check(n == 1, "un seul conseil (%d)" % n)


func test_val_sorbier() -> void:
	var g: Game = Game.new()
	g.new_game(11)
	g.team.hire(g, "clara")
	g.team.hire(g, "alix")
	for d: int in 35:
		g.step_day()
	check(g.team.count(g) == 2 and int(g.last_report["team"]) > 0, "l'équipe travaille aussi à Val Sorbier")
	var t: Game = _twin(g)
	check(t.team.count(t) == 2, "et se sauvegarde")
