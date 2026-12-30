extends RefCounted
## Étape 11 : quartiers (sim/quarters.gd), supermarché, projets de prestige (sim/prestige.gd), alliances, fusions et ventes de terrains
## (sim/empire.gd), et sauvegarde de tout cela.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _game() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash = 60000000
	return g


func _open(g: Game, id: String, p: int) -> void:
	g.city.feature[p] = City.F_CIVIC
	g.city.civic[str(p)] = {"id": id, "left": 0, "days": 1, "rot": 0.0}


func _free(g: Game, q: String = "") -> int:
	for p: int in City.parcel_count():
		if Empire._free(g.city, p) and (q == "" or Quarters.at(p) == q):
			return p
	return -1


func test_quarters_price() -> void:
	var g: Game = _game()
	for q: String in Quarters.IDS:
		check(is_equal_approx(g.quarters.lift(q), 1.0), "un quartier part sans avantage")
	var before: int = Quarters.land_price(g, "centre")
	var other: int = Quarters.land_price(g, "front")
	check(g.quarters.work_error(g, "centre", "eco") != "", "l'écoquartier ne va pas à la vieille ville")
	check(g.quarters.start_work(g, "centre", "patrimoine") == "", "façades restaurées : travaux lancés")
	check(g.quarters.start_work(g, "centre", "rues") != "", "un chantier à la fois")
	for d: int in 71:
		g.quarters.step_day(g)
	var up: float = float(Quarters.land_price(g, "centre")) / float(before)
	check(up > 1.06 and up < 1.10, "le foncier du quartier gagne 8 %% (%.3f)" % up)
	check(Quarters.land_price(g, "front") == other, "les autres quartiers ne bougent pas")


func test_quarters_note_follows_services() -> void:
	var g: Game = _game()
	var p0: Dictionary = g.quarters.parts(g, "centre")
	_open(g, "parc", _free(g, "centre"))
	_open(g, "ecole", _free(g, "centre"))
	_open(g, "medical", _free(g, "centre"))
	var p1: Dictionary = g.quarters.parts(g, "centre")
	check(Quarters.score(p1) > Quarters.score(p0) + 0.4, "école, médecin et parc font monter la cote visée (%.2f contre %.2f)" % [Quarters.score(p1), Quarters.score(p0)])
	var a: Quarters = Quarters.new()
	g.quarters = a
	g.quarters.focus = "centre"
	g.quarters.close_month(g)
	var fast: float = g.quarters.stars("centre")
	g.quarters = Quarters.new()
	g.quarters.close_month(g)
	check(fast > g.quarters.stars("centre") and g.quarters.stars("centre") > 0.0, "un quartier favorisé monte plus vite")
	for m: int in 60:
		g.quarters.close_month(g)
	check(absf(g.quarters.stars("centre") - Quarters.score(p1)) < 0.05, "la cote rejoint ce que le quartier offre")


func test_focus() -> void:
	var g: Game = _game()
	check(g.quarters.focus_error(g, "bois") != "", "sans mairie, pas d'urbanisme")
	_open(g, "mairie", _free(g))
	check(g.quarters.set_focus(g, "bois") == "", "Les Bois favorisés")
	check(g.quarters.set_focus(g, "adret") != "", "on ne change pas tous les jours")
	var b: int = _free(g, "bois")
	check(b < 0 or g.quarters.pull(b) > 1.5, "les promoteurs y sont attirés")
	g.day += Quarters.FOCUS_WAIT
	check(g.quarters.set_focus(g, "adret") == "", "le plan se révise ensuite")


func test_market() -> void:
	var g: Game = _game()
	var p: int = _free(g, "centre")
	var v0: int = g.city.parcel_price(g, g.city._neighbors(p)[0])
	check(g.city.start_build(g, "sherpa", p, 0.0, {}) == "", "supermarché lancé")
	for d: int in 51:
		g.step_day()
	check(g.firms.runs(g, "sherpa"), "supermarché ouvert et à vous")
	check(g.city.service_bonus(g.city._neighbors(p)[0]) >= 0.05, "le voisinage en profite")
	check(g.city.parcel_price(g, g.city._neighbors(p)[0]) > v0, "le terrain voisin prend de la valeur")
	g.city.pop = 300
	g.city.tourists = 250
	var net: int = g.firms.year_net(g, g.firms.find("sherpa"))
	print("    supermarché, village de 300 : %d € / an" % net)
	check(net > 20000 and net < 260000, "rentable sans excès")
	check(Firms.size_name(g.firms.find("sherpa")) == "Supérette", "première taille")


func test_prestige_phases() -> void:
	var g: Game = _game()
	var p: int = Prestige.spot(g)
	check(g.city.can_build(g, "belvedere", p) != "", "pas de tour dans un hameau")
	g.city.tier = 1
	g.city.domain.level = 4
	var cash: int = g.cash
	check(g.city.start_build(g, "belvedere", p, 0.0, {}) == "", "tour panoramique lancée")
	var c: int = Prestige.cost(g, "belvedere")
	check(cash - g.cash == Prestige.slice(c, 0), "un tiers payé au départ")
	check(g.city.can_build(g, "belvedere", _free(g)) != "", "une seule par village")
	g.cash = 1000
	var left0: int = 0
	for d: int in 90:
		g.cash = mini(g.cash, 1000)
		g.prestige.step_day(g)
		var e: Dictionary = g.city.civic_at(p)
		e["left"] = int(e["left"]) - 1
		left0 = int(e["left"])
	check(bool((g.prestige.built["belvedere"] as Dictionary)["wait"]) and left0 >= 98, "sans argent, le chantier attend (%d)" % left0)
	g.cash = 20000000
	for d2: int in 110:
		g.prestige.step_day(g)
		var e2: Dictionary = g.city.civic_at(p)
		e2["left"] = maxi(0, int(e2["left"]) - 1)
	check(g.prestige.is_open(g, "belvedere") and int((g.prestige.built["belvedere"] as Dictionary)["paid"]) == 3, "ouverte, tout est payé")
	var y: int = Prestige.year(g, "belvedere")
	print("    tour : %d € / an pour %d €" % [y, c])
	check(y > int(float(c) * 0.03) and y < int(float(c) * 0.16), "rendement raisonnable")
	check(g.prestige.worth(g) > c, "au patrimoine")
	g.city.demolish(g, p, -1)
	check(not g.prestige.exists("belvedere"), "démolie : oubliée")


func test_pacts() -> void:
	var g: Game = _game()
	g.rivals.mood[1] = 40
	check(g.empire.sign_pact(g, 1, "paix") != "", "pas d'accord avec un voisin froid")
	check(g.empire.invite(g, 1) == "" and g.rivals.mood[1] == 47 and g.empire.invite(g, 1) != "", "un dîner réchauffe, pas tous les jours")
	g.rivals.mood[1] = 80
	check(g.empire.sign_pact(g, 1, "achats") != "", "la paix d'abord")
	var price: int = int(g.city.project("immeuble", {})["cost"])
	check(g.empire.sign_pact(g, 1, "paix") == "" and g.empire.sign_pact(g, 1, "achats") == "" and g.empire.sign_pact(g, 1, "reseau") == "", "trois accords")
	check(int(g.city.project("immeuble", {})["cost"]) < price, "les chantiers coûtent moins")
	check(g.empire.tour() > 0.0, "clients partagés")
	g.empire.break_pacts(g, 1)
	check(g.empire.pacts.is_empty() and int(g.city.project("immeuble", {})["cost"]) == price and g.rivals.mood[1] < 70, "rompu : plus d'avantage, et il se vexe")


func test_merge() -> void:
	var g: Game = _game()
	g.rivals.mood[3] = 90
	for l: Lot in g.lots.slice(0, 3):
		if l.owner != 0:
			l.owner = 4
	var v: int = g.rivals.assets(g, 3)
	check(g.empire.merge_error(g, 3) != "", "un pacte d'abord")
	g.empire.sign_pact(g, 3, "paix")
	var t: Dictionary = g.empire.merge_terms(g, 3)
	var cash: int = g.cash
	var worth: int = g.net_worth()
	check(v >= 50000 and g.empire.merge(g, 3) == "", "fusion signée")
	check(cash - g.cash == int(t["cash"]) and int(t["cash"]) < v, "une partie seulement est payée comptant")
	check(bool(g.rivals.gone[3]) and g.rival_count(3) == 0, "ses biens sont à vous")
	check(absi(g.net_worth() - worth) < int(float(v) * 0.35), "le patrimoine ne saute pas")
	check(g.empire.minor_debt() == int(t["part"]) and g.empire.buy_out(g, 0) == "" and g.empire.minors.is_empty(), "l'associé peut être racheté")


func test_unite() -> void:
	var g: Game = _game()
	check(g.empire.unite(g, "bois") != "", "il faut les deux entreprises")
	for id: String in ["scierie", "menuiserie"]:
		var p: int = _free(g)
		_open(g, id, p)
		g.firms.list.append(Firms._fresh(id, p, 1.0))
	var f: Dictionary = g.firms.find("scierie")
	var a: int = g.firms.year_ebitda(g, f)
	var gain: int = g.empire.group_gain(g, "bois")
	check(g.empire.unite(g, "bois") == "", "réunies")
	check(g.firms.year_ebitda(g, f) > a and gain > 10000, "elles coûtent moins cher ensemble (%d € / an)" % gain)
	check(g.empire.unite(g, "bois") != "", "une seule fois")


func test_land_sale() -> void:
	var g: Game = _game()
	g.city.tier = 1
	check(g.empire.announce(g), "vente annoncée")
	var ps: Array = (g.empire.sale["ps"] as Array).duplicate()
	check(ps.size() >= 2 and g.city.can_buy(int(ps[0])) != "", "plus de vente à l'amiable")
	var v: int = Empire.lots_value(g, ps)
	check(int(g.empire.sale["start"]) < v, "mise à prix sous la valeur")
	var n: int = 0
	while int(g.empire.sale["lead"]) != 0 and n < 60:
		check(g.empire.bid(g) == "", "enchère acceptée")
		n += 1
	var price: int = int(g.empire.sale["price"])
	var cash: int = g.cash
	g.empire.close_sale(g)
	check(cash - g.cash == price and price < int(float(v) * 1.25), "payé au prix final (%d pour %d)" % [price, v])
	for p: Variant in ps:
		check(g.city.owner[int(p)] == City.PLAYER, "parcelle à vous")
	check(g.empire.sale.is_empty() and g.city.reserved.is_empty(), "vente close")
	g.empire.announce(g)
	var ps2: Array = (g.empire.sale["ps"] as Array).duplicate()
	g.day = int(g.empire.sale["day"])
	g.empire.step_day(g)
	check(g.empire.sale.is_empty() and g.city.owner[int(ps2[0])] != City.PLAYER, "sans vous, la vente se fait quand même")


func test_save() -> void:
	var g: Game = _game()
	g.city.tier = 1
	g.city.domain.level = 4
	g.rivals.mood[0] = 80
	g.quarters.start_work(g, "bois", "eco")
	g.quarters.note["bois"] = 2.4
	g.city.start_build(g, "belvedere", Prestige.spot(g), 0.0, {})
	g.empire.sign_pact(g, 0, "paix")
	g.empire.sign_pact(g, 0, "achats")
	g.empire.announce(g)
	var h: Game = Game.new()
	check(h.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary), "partie relue")
	check(is_equal_approx(h.quarters.stars("bois"), 2.4) and h.quarters.works.has("bois"), "quartiers relus")
	check(h.prestige.exists("belvedere") and h.empire.pacts.size() == 2 and h.city.pact_rebate > 0.0, "prestige et pactes relus")
	check(h.city.reserved.size() == g.city.reserved.size() and h.empire.bid(h) == "", "vente relue et jouable")
	check(h.net_worth() + 5 > 0, "patrimoine calculé")
	var old: Dictionary = g.to_dict()
	for k: String in ["quarters", "prestige", "empire"]:
		old.erase(k)
	var o: Game = Game.new()
	check(o.from_dict(JSON.parse_string(JSON.stringify(old)) as Dictionary) and o.empire.sale.is_empty() and o.quarters.stars("bois") == 0.0, "une ancienne partie s'ouvre")
	for d: int in 400:
		o.step_day()
	check(o.day >= 400, "et continue un an sans erreur")
