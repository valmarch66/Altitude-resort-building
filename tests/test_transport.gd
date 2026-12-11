extends RefCounted
## Étape 15 : accès et transports. Lot Y : gare de vallée, navettes, télécabine, horaires, part modale, effets
## sur la ville et la station, lignes du massif, sauvegardes facultatives. Lot Z : aéroport régional.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


var _hf: Heightfield


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


func _eco(money: int) -> Economy:
	var e: Economy = Economy.new()
	e.set_money(money)
	return e


func _old_sim() -> ResortSim:
	var raw: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.set_village(village)
	SaveGame.restore_world(raw, area, village, sim)
	return sim


func test_station_levels_and_link() -> void:
	var t: StationTransport = StationTransport.new()
	var e: Economy = _eco(900000)
	check(t.level == 0 and t.train_share(true) == 0.0 and t.schedule(3).is_empty(), "sans gare : tout en voiture, aucun train")
	check(not t.set_shuttle(2, e) and not t.buy_gondola(e), "pas de navette ni de télécabine sans gare")
	check(t.upgrade(e) and t.level == 1 and e.money == 900000 - StationTransport.BUILD_COST[1], "halte construite et payée")
	check(t.travel_minutes() == StationTransport.WALK_MIN, "à pied : %d min" % t.travel_minutes())
	var walk_share: float = t.train_share(false)
	check(t.set_shuttle(3, e) and t.travel_minutes() < StationTransport.WALK_MIN, "navettes : trajet raccourci (%d min)" % t.travel_minutes())
	check(t.train_share(false) > walk_share, "navettes : plus de voyageurs en train")
	var m: int = e.money
	check(t.set_shuttle(1, e) and e.money == m, "baisser la fréquence est gratuit")
	check(t.buy_gondola(e) and t.travel_minutes() == StationTransport.GONDOLA_MIN, "télécabine : %d min" % t.travel_minutes())
	check(t.upgrade(e) and t.upgrade(e) and t.level == 3 and not t.upgrade(e), "gare puis Grande Ligne, pas au-delà")
	var poor: Economy = _eco(10)
	var t2: StationTransport = StationTransport.new()
	check(not t2.upgrade(poor) and t2.build_block_reason(10).begins_with("Il manque"), "argent insuffisant : refus expliqué")


func test_schedule_and_trains() -> void:
	var t: StationTransport = StationTransport.new()
	t.level = 2
	var weekday: int = 2
	var weekend: int = 6
	while StationTransport.is_busy_day(weekday):
		weekday += 7
	check(StationTransport.is_busy_day(weekend), "le 6e jour est un week-end")
	var a: Array[Dictionary] = t.schedule(weekday)
	var b: Array[Dictionary] = t.schedule(weekend)
	check(b.size() > a.size() and t.seats(weekend) > t.seats(weekday), "plus de trains et de places le week-end (%d / %d)" % [a.size(), b.size()])
	var arr: int = 0
	for s: Dictionary in a:
		if String(s["kind"]) == "arr":
			arr += 1
			check(float(s["minute"]) < 720.0, "arrivées le matin")
		else:
			check(float(s["minute"]) > 900.0 and float(s["minute"]) < GameClock.DAY_END, "départs l'après-midi, avant la nuit")
		check(not String(s["from"]).is_empty(), "ville de départ inventée")
	check(arr > 0, "au moins une arrivée")
	var first: float = float(a[0]["minute"])
	check(not t.train_at(weekday, first + 2.0, 300.0).is_empty() and float(t.train_at(weekday, first + 2.0, 300.0)["offset"]) == 0.0,
		"rame à quai à l'heure d'arrivée")
	check(float(t.train_at(weekday, first + 4.0, 300.0)["doors"]) > 0.0, "voyageurs qui descendent")
	check(float(t.train_at(weekday, first - 3.0, 300.0)["offset"]) > 0.0, "rame en approche avant l'heure")
	check(t.train_at(weekday, 300.0, 300.0).is_empty(), "aucune rame la nuit")
	t.level = 3
	var grand: bool = false
	for s2: Dictionary in t.schedule(weekday):
		grand = grand or bool(s2["grand"])
	check(grand, "Grande Ligne : trains directs des métropoles (inventées)")


func test_modal_split_snow_and_effects() -> void:
	var t: StationTransport = StationTransport.new()
	t.level = 2
	t.shuttle = 2
	var dry: float = t.train_share(false)
	check(dry > 0.0 and t.train_share(true) > dry, "neige sur la route : plus de train (%.2f → %.2f)" % [dry, t.train_share(true)])
	check(t.train_share(false, 1.8) > dry, "bouchons : plus de train")
	check(t.demand_factor() > 1.0 and t.access_bonus(2) > 0.0, "la gare amène de la clientèle et relève le plafond d'accès")
	t.rail_links = 2
	check(t.train_share(false) > dry, "lignes du massif : plus de voyageurs")
	var r: Dictionary = t.close_day(2, 1000, false, 0.0)
	check(int(r["rail"]) > 0 and int(r["revenue"]) == int(r["rail"]) * StationTransport.FARE_SHARE, "voyageurs du jour et recette des billets")
	check(float(r["car_share"]) < 1.0 and int(r["costs"]) == t.daily_costs(), "part voiture et coûts au bilan")
	check(int(t.close_day(2, 100000, true, 0.0)["rail"]) <= t.seats(2), "pas plus de voyageurs que de places")


func test_resort_integration_and_old_save() -> void:
	var sim: ResortSim = _old_sim()
	check(sim.transport.level == 0 and not sim.to_dict().has("transport"), "ancienne partie : pas de gare, clé absente")
	var before: Dictionary = sim.city_info()
	var cars0: float = float(before.get("cars", 0.0))
	var demand0: int = sim.expected_visitors()
	sim.economy.set_money(900000)
	check(sim.transport_action("build") and sim.transport_action("build") and sim.transport_action("shuttle:3"), "gare et navettes achetées")
	var after: Dictionary = sim.city_info()
	check(float(after["cars"]) < cars0, "moins de voitures sur la route (%d → %d)" % [int(cars0), int(after["cars"])])
	check(sim.expected_visitors() >= demand0, "fréquentation attendue pas en baisse (%d → %d)" % [demand0, sim.expected_visitors()])
	var info: Dictionary = sim.access_info()
	check(float(info["train_share"]) > 0.0 and (info["schedule"] as Array).size() > 0, "panneau : part du train et horaires")
	# Journée complète : ligne « Accès » au bilan, recette et coûts dans les postes « transport ».
	var got: Array = []
	sim.day_ended.connect(func(r: Dictionary) -> void: got.append(r))
	var guard: int = 0
	while got.is_empty() and guard < 20000:
		sim.step(1.0)
		guard += 1
	check(not got.is_empty(), "une journée passe")
	if got.is_empty():
		return
	var rep: Dictionary = got[0]
	check(rep.has("access"), "bilan du soir : ligne Accès")
	var acc: Dictionary = rep.get("access", {})
	check(int((rep["expenses"] as Dictionary).get("transport", 0)) == sim.transport.daily_costs(), "coûts des transports au bilan")
	check(int((rep["revenue"] as Dictionary).get("transport", 0)) == int(acc.get("revenue", -1)), "billets encaissés le jour même")
	var d: Dictionary = sim.to_dict()
	var sim2: ResortSim = _old_sim()
	sim2.load_dict(d)
	check(sim2.transport.level == 2 and sim2.transport.shuttle == 3 and int(sim2.transport.last.get("rail", -1)) == int(acc.get("rail", -2)),
		"gare, navettes et dernier bilan relus")


func test_massif_lines_and_chain_bonus() -> void:
	var g: ResortGroup = ResortGroup.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/group_v13.json")))
	check(g.transport.is_empty() and not g.to_dict().has("rail_links"), "ancien group.json : aucune ligne, clé absente")
	var e: Economy = _eco(800000)
	var other: String = ""
	for id: String in ResortGroup.ORDER:
		if id != ResortGroup.ORIGIN and g.is_open(id):
			other = id
	if other == "":
		g.open.append("alpage")
		other = "alpage"
	check(g.transport.link_block_reason(g, ResortGroup.ORIGIN, other, false, e.money).contains("gare"), "il faut une gare pour relier")
	check(not g.transport.add_link(g, ResortGroup.ORIGIN, "neste", true, e), "pas de ligne vers une station du monde")
	var cost: int = GroupTransport.link_cost(ResortGroup.ORIGIN, other)
	check(g.transport.add_link(g, ResortGroup.ORIGIN, other, true, e) and e.money == 800000 - cost, "ligne construite (%d €)" % cost)
	check(not g.transport.add_link(g, other, ResortGroup.ORIGIN, true, e), "pas deux fois la même ligne")
	check(g.transport.links_of(other) == [ResortGroup.ORIGIN] and g.transport.link_upkeep(other) > 0, "chaque côté voit la ligne et paie sa part")
	check(GroupTransport.link_minutes(ResortGroup.ORIGIN, other) > 8, "temps de trajet affiché")
	# Notoriété : une enseigne présente des deux côtés.
	var b: ChainBrand = g.chains.create_brand(ChainBrand.TEA, "Le Flocon d'Or", 0, 1, e, 1)
	g.chains.open_outlet(b.id, ResortGroup.ORIGIN, e, 1)
	check(g.transport.chain_bonus(g.chains, ResortGroup.ORIGIN) == 1.0, "une seule station : pas de bonus")
	g.chains.open_outlet(b.id, other, e, 1)
	check(g.transport.chain_bonus(g.chains, ResortGroup.ORIGIN) > 1.0, "enseigne des deux côtés : bonus de notoriété")
	var g2: ResortGroup = ResortGroup.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	check(g2.transport.is_linked(ResortGroup.ORIGIN, other), "ligne relue")
	var bad: ResortGroup = ResortGroup.from_dict({"rail_links": [["origin", "origin"], ["origin", "nulle_part"], 5]})
	check(bad.transport.is_empty(), "clé invalide : ignorée")


func test_render_station_view() -> void:
	var village: Village = Village.new(_h())
	var sim: ResortSim = ResortSim.new()
	sim.setup(SkiArea.new(_h()), village.totals, 3)
	var tv: TransportView = TransportView.new()
	tv.setup(_h(), village, sim)
	check(not tv.visible, "sans gare : rien n'est dessiné")
	sim.transport.level = 2
	sim.clock.minutes = float(sim.transport.schedule(sim.clock.day)[0]["minute"]) + 3.0
	tv.refresh()
	check(tv.visible and tv.train_visible(), "gare et rame à quai dessinées")
	check(tv.rail.size() > 2 and tv.rail[0].distance_to(tv.rail[tv.rail.size() - 1]) > 200.0, "voie jusqu'au tunnel")
	tv.free()


# --- Accès aux remontées éloignées (demande du 11 déc.) -----------------------------------------------------

func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d, Heightfield.Lane.CENTER) + Vector2(side, 0.0)


## Station de test : téléski + verte près du front de neige, et un second téléski + verte loin sur le côté.
func _far_station(side: float) -> SkiArea:
	var area: SkiArea = SkiArea.new(_h())
	area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0)))
	area.add_piste(Piste.create(_h(), PackedVector2Array([_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)])))
	area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, _up(20, side), _up(290, side)))
	area.add_piste(Piste.create(_h(), PackedVector2Array([_up(289, side - 19.0), _up(215, side + 54.0), _up(95, side + 44.0), _up(20, side - 50.0)])))
	return area


func _far_sim(area: SkiArea) -> ResortSim:
	var sim: ResortSim = ResortSim.new()
	var t: Dictionary = {"ticket_capacity": 600, "parking": 300, "beds": 0, "attractiveness": 200}
	sim.setup(area, func() -> Dictionary: return t, 4)
	return sim


func _rides_by_noon(sim: ResortSim, lift_id: int) -> float:
	var guard: int = 0
	while sim.clock.minutes < 720.0 and guard < 20000:
		sim.step(1.0)
		guard += 1
	return float(sim.lift_access_info(lift_id).get("share", 0.0))


func test_distant_lift_gets_skiers_once_connected() -> void:
	var area: SkiArea = _far_station(520.0)
	check(area.lifts.size() == 2 and area.pistes.size() == 2, "station de test : deux secteurs (%d pistes)" % area.pistes.size())
	if area.lifts.size() < 2:
		return
	var far: Lift = area.lifts[1]
	var base: ResortSim = _far_sim(area)
	var info: Dictionary = base.lift_access_info(far.id)
	check(bool(info.get("far", false)), "remontée éloignée (%d m)" % int(info.get("dist", 0)))
	var share0: float = _rides_by_noon(base, far.id)
	var linked: ResortSim = _far_sim(area)
	linked.economy.set_money(500000)
	check(linked.transport_action("road:%d" % far.id) and linked.transport_action("skibus:2"), "route, parking et skibus achetés")
	check(String(linked.lift_access_info(far.id)["mode"]) == "bus", "accès par le skibus")
	var share1: float = _rides_by_noon(linked, far.id)
	print("  partage remontée éloignée : %.2f -> %.2f" % [share0, share1])
	check(share1 > share0 + 0.05, "la remontée éloignée attire plus de skieurs une fois reliée (%d %% → %d %%)" % [int(share0 * 100.0), int(share1 * 100.0)])
	var d: Dictionary = linked.to_dict()
	var again: ResortSim = _far_sim(area)
	again.load_dict(d)
	check(again.transport.has_road(far.id) and again.transport.skibus == 2, "route et skibus relus")
	check(not _far_sim(area).to_dict().has("transport"), "sans accès : clé absente")


# --- Lot Z : aéroport régional ------------------------------------------------------------------------------

func test_airport_build_links_and_effects() -> void:
	var g: ResortGroup = ResortGroup.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/group_v13.json")))
	check(g.transport.airport == 0 and not g.to_dict().has("airport"), "ancien group.json : pas d'aéroport, clé absente")
	var e: Economy = _eco(2000000)
	check(g.transport.air_link_block_reason(ResortGroup.ORIGIN, "shuttle", false, e.money).contains("aéroport"), "liaison impossible sans aéroport")
	check(g.transport.flights(3).is_empty() and g.transport.air_for(ResortGroup.ORIGIN, 3).is_empty(), "sans aéroport : aucun vol")
	check(g.transport.upgrade_airport(e) and g.transport.airport == 1, "piste courte construite")
	var short_n: int = g.transport.flights(2).size()
	check(not g.transport.set_air_link(ResortGroup.ORIGIN, "train", false, e), "train vers l'aéroport : il faut une gare")
	check(g.transport.set_air_link(ResortGroup.ORIGIN, "shuttle", false, e), "navette vers l'aéroport")
	var a1: Dictionary = g.transport.air_for(ResortGroup.ORIGIN, 2)
	check(float(a1["demand"]) > 0.0 and int(a1["seats"]) > 0 and int(a1["costs"]) > 0, "station reliée : clientèle, places, coûts")
	check(g.transport.set_air_link(ResortGroup.ORIGIN, "heli", false, e), "transfert VIP en hélicoptère")
	var a2: Dictionary = g.transport.air_for(ResortGroup.ORIGIN, 2)
	check(int(a2["minutes"]) < int(a1["minutes"]) and float(a2["demand"]) > float(a1["demand"]), "transfert plus court : plus attractif")
	g.transport.upgrade_airport(e)
	g.transport.upgrade_airport(e)
	check(g.transport.airport == 3 and not g.transport.upgrade_airport(e), "terminal international, pas au-delà")
	var fl: Array[Dictionary] = g.transport.flights(2)
	var long: bool = false
	for f: Dictionary in fl:
		long = long or bool(f["long"])
		check(not String(f["city"]).is_empty() and float(f["minute"]) >= 500.0, "vol vers une ville inventée, en journée")
	check(fl.size() > short_n and long, "terminal international : plus de vols et des long-courriers (%d)" % fl.size())
	var g2: ResortGroup = ResortGroup.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	check(g2.transport.airport == 3 and String(g2.transport.air_links.get(ResortGroup.ORIGIN, "")) == "heli", "aéroport et liaison relus")
	var bad: ResortGroup = ResortGroup.from_dict({"airport": {"level": 9, "links": {"nulle_part": "heli", "origin": "fusée"}}})
	check(bad.transport.airport == 3 and bad.transport.air_links.is_empty(), "clé invalide : bornée, liaisons inconnues ignorées")
	# Dans la station : demande en plus, moins de voitures, arrivées en avion au bilan.
	var sim: ResortSim = _old_sim()
	var cars0: float = float(sim.city_info().get("cars", 0.0))
	var d0: int = sim.expected_visitors()
	sim.transport.air = g.transport.air_for(ResortGroup.ORIGIN, sim.clock.day)
	sim.set("_city_key", "")
	check(float(sim.city_info()["cars"]) < cars0, "les voyageurs de l'avion ne prennent pas la route")
	check(sim.expected_visitors() >= d0, "clientèle internationale en plus (%d → %d)" % [d0, sim.expected_visitors()])
	var got: Array = []
	sim.day_ended.connect(func(r: Dictionary) -> void: got.append(r))
	var guard: int = 0
	while got.is_empty() and guard < 20000:
		sim.step(1.0)
		guard += 1
	var acc: Dictionary = (got[0] as Dictionary).get("access", {}) if not got.is_empty() else {}
	check(int(acc.get("air", 0)) > 0 and int(acc.get("flights", 0)) > 0, "bilan : arrivées en avion (%d)" % int(acc.get("air", 0)))
	check(not sim.to_dict().has("transport") or not (sim.to_dict()["transport"] as Dictionary).has("air"), "l'aéroport reste au niveau du groupe")


func test_plane_in_sky() -> void:
	check(TransportView.plane_pass(0, 600.0).is_empty(), "sans vol : ciel vide")
	var n: int = 4
	var seen: int = 0
	for m: int in range(480, 1050):
		if not TransportView.plane_pass(n, float(m)).is_empty():
			seen += 1
	check(seen >= n * 4, "avions visibles à chaque vol (%d minutes)" % seen)
	var village: Village = Village.new(_h())
	var sim: ResortSim = ResortSim.new()
	sim.setup(SkiArea.new(_h()), village.totals, 3)
	var tv: TransportView = TransportView.new()
	tv.setup(_h(), village, sim)
	sim.transport.air = {"flights": n, "demand": 0.05}
	sim.clock.minutes = 521.0
	tv.refresh()
	check(tv.visible and tv.plane_visible(), "avion dans le ciel de la station reliée")
	tv.free()
