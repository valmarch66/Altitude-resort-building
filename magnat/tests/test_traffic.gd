extends RefCounted
## Circulation (render/traffic.gd) : deux véhicules ne se chevauchent jamais, personne ne reste bloqué,
## ronds-points et chemin de fer (sim/city.gd) se construisent, se démontent et se sauvegardent.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _town() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash += 5000000
	for r: Array in [[Vector2i(8, 6), Vector2i(18, 6)], [Vector2i(8, 11), Vector2i(18, 11)], [Vector2i(8, 6), Vector2i(8, 11)], [Vector2i(18, 6), Vector2i(18, 11)],
			[Vector2i(15, 6), Vector2i(15, 11)]]:
		g.city.build_road(g, r[0] as Vector2i, r[1] as Vector2i)
	return g


## Deux rectangles orientés se touchent-ils ? (axes séparateurs)
static func overlap(a: Traffic.Car, b: Traffic.Car, w: float) -> bool:
	var d: Vector2 = b.pos - a.pos
	for ax: Vector2 in [a.dir, a.dir.orthogonal(), b.dir, b.dir.orthogonal()]:
		var ra: float = a.half * absf(a.dir.dot(ax)) + w * absf(a.dir.orthogonal().dot(ax))
		var rb: float = b.half * absf(b.dir.dot(ax)) + w * absf(b.dir.orthogonal().dot(ax))
		if absf(d.dot(ax)) > ra + rb:
			return false
	return true


func _drive(t: Traffic, count: int, seconds: float, label: String) -> void:
	for i: int in count:
		var c: Traffic.Car = Traffic.Car.new()
		c.half = 3.8 if i % 7 == 0 else 2.4
		c.top = 7.0 + float(i % 4)
		t.spawn(c)
	var hits: int = 0
	var first: String = ""
	var run: PackedFloat32Array = PackedFloat32Array()
	run.resize(t.cars.size())
	var worst: float = 0.0
	for s: int in int(seconds / 0.1):
		t.step(0.1)
		for i: int in t.cars.size():
			run[i] += t.cars[i].v * 0.1
			worst = maxf(worst, t.cars[i].stuck)
			for j: int in range(i + 1, t.cars.size()):
				if t.cars[i].pos.distance_squared_to(t.cars[j].pos) < 80.0 and overlap(t.cars[i], t.cars[j], 0.9):
					hits += 1
					if first == "":
						first = "%.1f s, %s / %s, voie %d-%d, liaison %s-%s" % [float(s) * 0.1, t.cars[i].pos, t.cars[j].pos, t.cars[i].lane, t.cars[j].lane, t.cars[i].on_link, t.cars[j].on_link]
	var slow: int = 0
	for d: float in run:
		if d < seconds * 0.6:
			slow += 1
	check(hits == 0, "%s : %d chevauchements (%s)" % [label, hits, first])
	check(slow <= 1, "%s : %d véhicules sur %d presque immobiles, attente la plus longue %.0f s" % [label, slow, t.cars.size(), worst])


func test_traffic_town() -> void:
	var g: Game = _town()
	_drive(Traffic.from_city(g.city), 26, 240.0, "Hameau")
	for n: Vector2i in [Vector2i(15, 8), Vector2i(13, 6), Vector2i(15, 6), Vector2i(13, 11)]:
		check(g.city.build_round(g, n) == "", "rond-point posé")
	_drive(Traffic.from_city(g.city), 26, 240.0, "Hameau, cinq ronds-points")


func test_traffic_start() -> void:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.city.rounds.clear()
	check(g.city.build_round(g, Vector2i(13, 8)) == "", "le carrefour central peut devenir un rond-point")
	_drive(Traffic.from_city(g.city), 12, 200.0, "départ")


func test_rounds_and_rail() -> void:
	var g: Game = _town()
	var c: City = g.city
	check(c.build_round(g, Vector2i(2, 2)) != "", "pas de rond-point en plein champ")
	check(c.build_round(g, Vector2i(18, 6)) != "", "pas de rond-point dans un virage")
	var p: int = City.pidx(9, 7)
	check(c.rail_error(g, p) != "", "gare refusée sans rue")
	p = City.pidx(9, 6)
	var cash: int = g.cash
	check(c.build_rail(g, p) == "", "ligne de train lancée")
	check(cash - g.cash < City.rail_cost(p) * 0.6, "l'État et la commune paient leur part")
	check(c.build_rail(g, City.pidx(10, 6)) != "", "une seule gare")
	check(not c.is_empty(City.pidx(9, 20)), "la voie occupe ses parcelles")
	var before: float = c.service_bonus(City.pidx(10, 6))
	for i: int in City.RAIL_DAYS:
		c.step_day(g)
	c.rounds[City.round_key(Vector2i(13, 8))] = true
	check(c.rail_open(), "premier train au bout de deux mois")
	check(c.service_bonus(City.pidx(10, 6)) > before, "le quartier de la gare prend de la valeur")
	check(int(c.month_budget(g)["lines"]) >= City.RAIL_MONTH, "exploitation comptée")
	var c2: City = City.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())) as Dictionary)
	check(c2.rail_open() and c2.is_round(Vector2i(13, 8)), "gare et rond-point sauvegardés")
	check(c.demolish(g, City.pidx(9, 15), -1) == "" and c.rail.is_empty() and c.is_empty(p), "ligne démontée")
	check(not City.from_dict({"roads": []}).rail_open(), "ancienne sauvegarde sans gare")
