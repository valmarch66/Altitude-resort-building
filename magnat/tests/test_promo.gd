extends RefCounted
## Promotion immobilière du Hameau : projet composé, vente sur plan, surélévation, démolition, sauvegarde.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _hameau(seed_value: int = 11, cash: int = 3000000) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(seed_value)
	g.cash = cash
	return g


func _parcel(g: Game) -> int:
	for p: int in City.parcel_count():
		if g.city.can_buy(p) == "" and g.city.road_access(p):
			g.city.buy_parcel(g, p)
			return p
	return -1


func _until_delivered(g: Game, bid: int, limit: int) -> void:
	for i: int in limit:
		if g.city.site_of(bid).is_empty():
			return
		g.step_day()


func test_spec_changes_the_project() -> void:
	var g: Game = _hameau()
	var base: Dictionary = g.city.project("immeuble", {"standing": 3})
	check(int(base["cost"]) == int(City.item("immeuble")["cost"]), "projet standard au prix du catalogue")
	check(int(g.city.project("immeuble", {"standing": 5})["cost"]) > int(base["cost"]), "le prestige coûte plus cher")
	check(int(g.city.project("immeuble", {"floors": 9})["floors"]) == 3, "hauteur limitée au hameau")
	g.city.tier = 2
	var tall: Dictionary = g.city.project("immeuble", {"floors": 9})
	check(int(tall["floors"]) == 5 and int(tall["days"]) > int(base["days"]), "cinq étages pour une commune, chantier plus long")
	check(g.city.can_build(g, "chalet_luxe", _parcel(g)) == "", "chalet de prestige ouvert à la commune")
	g.city.tier = 0
	check(g.city.permit_error("chalet_luxe") != "", "pas de chalet de prestige au hameau")


func test_preview_is_what_you_get() -> void:
	var g: Game = _hameau()
	var p: int = _parcel(g)
	var spec: Dictionary = {"standing": 4, "facade": 2}
	var n: int = g.lots.size()
	var pre: Dictionary = Promo.preview(g, "immeuble", p, g.city.project("immeuble", spec)["spec"] as Dictionary)
	check(g.lots.size() == n, "l'aperçu ne laisse rien dans la partie")
	var bid: int = g.buildings.size()
	check(g.city.start_build(g, "immeuble", p, 0.0, spec) == "", "chantier lancé")
	_until_delivered(g, bid, 80)
	var b: Building = g.building(bid)
	var plan: Array = pre["lots"] as Array
	check(b.lots.size() == plan.size(), "nombre de lots annoncé")
	for i: int in b.lots.size():
		check(g.lots[b.lots[i]].surface == int((plan[i] as Dictionary)["surface"]) and g.lots[b.lots[i]].standing == int((plan[i] as Dictionary)["standing"]), "lot %d conforme" % i)
	check((b.facade + b.style_seed) % 4 == 2, "façade choisie")


func test_sale_waits_then_delivers() -> void:
	var g: Game = _hameau()
	g.city.people.evaluate(g.city, g)
	var p: int = _parcel(g)
	var bid: int = g.buildings.size()
	var before: int = g.cash
	check(g.city.start_build(g, "immeuble", p, 0.0, {"sale": true, "price": 0.9}) == "", "programme lancé")
	var s: Dictionary = g.city.site_of(bid)
	check(before - g.cash == int(s["down"]) and int(s["down"]) == 300000, "apport de 25 %")
	check(Promo.is_waiting(s) and int(g.city.pending(g)["debt"]) == 0, "rien n'est emprunté avant les réservations")
	check(g.city.can_build(g, "immeuble", _parcel(g), {"sale": true}).contains("banque"), "un seul programme sur plan au hameau")
	var days0: int = g.building(bid).days_left
	var i: int = 0
	while Promo.is_waiting(s) and i < 700:
		check(g.building(bid).days_left == days0, "le chantier attend")
		g.step_day()
		i += 1
	check(not Promo.is_waiting(s) and Promo.sold_count(s) >= Promo.needed(s), "le chantier démarre après %d jours" % i)
	_until_delivered(g, bid, 80)
	var b: Building = g.building(bid)
	var mine: int = 0
	var loan: int = 0
	for id: int in b.lots:
		if g.lots[id].owner == 0:
			mine += 1
			loan += g.lots[id].loan_left
	check(mine == b.lots.size() - Promo.sold_count(s), "les invendus restent au joueur (%d)" % mine)
	var r: Dictionary = Promo.settle(s)
	check(absi(loan - int(r["loan"])) <= 5 or mine == 0, "le solde du prêt suit les invendus (%d / %d)" % [loan, int(r["loan"])])
	check(int(r["net"]) == 0 or int(r["loan"]) == 0, "les ventes remboursent d'abord le chantier")


func test_settle_balances() -> void:
	var plan: Array = [{"value": 500000}, {"value": 500000}, {"value": 1000000}]
	var s: Dictionary = {"plan": plan, "sold": {"0": 450000, "1": 450000, "2": 900000}, "cost": 1200000, "down": 300000, "land": 100000}
	var r: Dictionary = Promo.settle(s)
	check(int(r["fee"]) == 90000 and int(r["gain"]) == 1800000 - 90000 - 1300000, "marge = ventes - frais - coût - terrain")
	check(int(r["loan"]) == 0 and int(r["net"]) == 1800000 - 90000 - int(r["tax"]) - 900000, "solde versé au joueur")
	s["sold"] = {"0": 450000}
	r = Promo.settle(s)
	check(int(r["net"]) == 0 and int(r["loan"]) > 0, "une seule vente : le prêt couvre le reste")


func test_drop_refunds() -> void:
	var g: Game = _hameau()
	var p: int = _parcel(g)
	var bid: int = g.buildings.size()
	var before: int = g.cash
	g.city.start_build(g, "immeuble", p, 0.0, {"sale": true, "price": 1.1})
	check(Promo.drop(g, bid) == "", "abandon accepté")
	check(before - g.cash == 36000, "seules les études sont perdues (%d)" % (before - g.cash))
	check(g.city.is_empty(p) and g.city.owner[p] == City.PLAYER, "la parcelle est de nouveau libre")
	check(g.city.can_build(g, "chalet", p) == "", "on peut y rebâtir")


func test_raise_and_wreck() -> void:
	var g: Game = _hameau()
	g.city.tier = 1
	var p: int = _parcel(g)
	var bid: int = g.buildings.size()
	g.city.start_build(g, "immeuble", p, 0.0, {"standing": 3})
	_until_delivered(g, bid, 80)
	var b: Building = g.building(bid)
	var n: int = b.lots.size()
	check(Promo.start_raise(g, b) == "", "surélévation lancée")
	check(Promo.wreck_error(g, b) != "", "pas de démolition pendant le chantier")
	for i: int in 46:
		g.step_day()
	check(b.floors == 4 and b.lots.size() == n + 2, "un étage et deux lots de plus")
	check(Promo.raise_error(g, b).contains("maximale"), "hauteur maximale au village")
	var debt: int = g.total_debt()
	check(debt > 0 and g.city.demolish(g, p, -1) == "", "démolition")
	check(g.total_debt() == 0 and g.city.is_empty(p) and b.kind == "gone", "prêts soldés, parcelle libre")
	for i2: int in 70:
		g.step_day()
	check(g.city.start_build(g, "chalet", p, 0.0) == "", "nouveau projet sur la parcelle")


func test_convert_shop() -> void:
	var g: Game = _hameau()
	for l: Lot in g.lots:
		if l.kind == "commerce" and l.venture == "":
			l.owner = 0
			check(g.start_works(l, "convert", 1) == "", "transformation lancée")
			for i: int in 90:
				g.step_day()
			check(l.kind == Game.home_kind(l.surface) and not l.in_works(), "le local est devenu un logement")
			return


func test_save_keeps_the_programme() -> void:
	var g: Game = _hameau()
	var bid: int = g.buildings.size()
	g.city.start_build(g, "immeuble", _parcel(g), 0.0, {"sale": true, "price": 0.9, "standing": 4})
	for i: int in 40:
		g.step_day()
	var h: Game = Game.new()
	check(h.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary), "partie relue")
	var a: Dictionary = g.city.site_of(bid)
	var c: Dictionary = h.city.site_of(bid)
	check(Promo.sold_total(a) == Promo.sold_total(c) and Promo.is_waiting(a) == Promo.is_waiting(c) and Promo.needed(a) == Promo.needed(c), "programme identique")
	_until_delivered(h, bid, 900)
	check(h.city.site_of(bid).is_empty(), "le programme relu va jusqu'à la livraison")


## Deux parcelles voisines à vendre sur la même rue, sans route entre elles : [p, q].
func _pair(g: Game) -> Array[int]:
	for p: int in City.parcel_count():
		if g.city.can_buy(p) != "" or not g.city.road_access(p):
			continue
		var m: Dictionary = g.city.partner(p)
		if not m.is_empty() and not bool(m["owned"]):
			g.city.buy_parcel(g, p)
			return [p, int(m["q"])]
	return []


func test_wide_project() -> void:
	var g: Game = _hameau(11, 20000000)
	var pq: Array[int] = _pair(g)
	check(pq.size() == 2, "une paire de parcelles existe")
	var p: int = pq[0]
	var q: int = pq[1]
	var spec: Dictionary = {"wide": true}
	check(g.city.can_build(g, "immeuble", p, spec).contains("voisine"), "il faut la seconde parcelle")
	check(g.city.buy_parcel(g, q) == "" and bool(g.city.partner(p)["owned"]), "voisine achetée")
	var one: Dictionary = g.city.project("immeuble", {})
	var two: Dictionary = g.city.project("immeuble", spec)
	check(int(two["cost"]) > int(one["cost"]) and int(two["cost"]) < int(one["cost"]) * 2, "moins cher que deux immeubles")
	var pre: Dictionary = Promo.preview(g, "immeuble", p, two["spec"] as Dictionary)
	var single: Dictionary = Promo.preview(g, "immeuble", p, one["spec"] as Dictionary)
	check((pre["lots"] as Array).size() == (single["lots"] as Array).size() * 2, "deux fois plus de lots")
	var bid: int = g.buildings.size()
	check(g.city.start_build(g, "immeuble", p, 45.0, spec) == "", "chantier lancé")
	var b: Building = g.building(bid)
	check(g.city.bld[p] == bid and g.city.bld[q] == bid, "les deux parcelles sont prises")
	check(b.rot == float(g.city.facing(p)) or absf(fmod(b.rot, 90.0)) < 0.01, "face à la rue")
	check(Vector2(b.x, b.z).distance_to((City.center(p) + City.center(q)) * 0.5) < 0.01, "à cheval sur la limite")
	# Aucune rue ne peut traverser le bâtiment ; l'état survit à une sauvegarde.
	for e: int in City.parcel_edges(p):
		if City.parcel_edges(q).has(e):
			var ends: Array[Vector2i] = City.edge_ends(e)
			check(g.city.build_road(g, ends[0], ends[1]).contains("immeuble"), "pas de rue à travers l'immeuble")
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary), "partie relue")
	_until_delivered(g2, bid, 120)
	var b2: Building = g2.building(bid)
	check(b2.kind == "immeuble" and Promo.is_wide(b2), "livré en un seul bâtiment")
	check(b2.lots.size() == (pre["lots"] as Array).size(), "lots annoncés")
	for i: int in b2.lots.size():
		check(g2.lots[b2.lots[i]].surface == int(((pre["lots"] as Array)[i] as Dictionary)["surface"]), "surface %d" % i)
	g2.cash = 20000000
	check(Promo.wreck(g2, b2) == "" and g2.city.is_empty(p) and g2.city.is_empty(q), "démolition : les deux parcelles sont libérées")
