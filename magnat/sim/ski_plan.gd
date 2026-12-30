class_name SkiPlan
extends RefCounted
## La station en dix niveaux : à chaque niveau, le jeu propose un chantier complet (remontées et pistes déjà tracées).
## Le joueur n'a qu'à le lancer ; commerces, guichets, parkings et offres restent de son ressort (sim/resort.gd).
## Les coordonnées sont relatives à la remontée d'origine du territoire ; un tracé gêné par une remontée du joueur se décale.

const MAX_LEVEL: int = 10
## lifts : [type, gare aval, gare amont, nom, [couleurs des pistes]].
const LEVELS: Array[Dictionary] = [
	{"name": "La petite station", "cost": 0, "days": 0, "lifts": [], "text": "Un télésiège et une piste verte."},
	{"name": "Jardin des neiges", "cost": 120000, "days": 25, "text": "Un téléski facile pour les familles et les débutants.",
		"lifts": [["tire", Vector2(112, -236), Vector2(126, -400), "Téléski des Marmottons", [0]]]},
	{"name": "Le premier versant", "cost": 420000, "days": 40, "text": "Un vrai télésiège vers la forêt de l'ouest.",
		"lifts": [["telesiege", Vector2(-138, -236), Vector2(-176, -600), "Télésiège des Épicéas", [1, 0]]]},
	{"name": "Le versant est", "cost": 640000, "days": 45, "text": "Des pentes plus vives et la première rouge.",
		"lifts": [["telesiege", Vector2(250, -238), Vector2(296, -650), "Télésiège du Soleil", [1, 2]]]},
	{"name": "La grande télécabine", "cost": 1350000, "days": 60, "text": "Des cabines chauffées jusqu'au plateau : la station change de taille.",
		"lifts": [["telecabine", Vector2(-310, -240), Vector2(-344, -820), "Télécabine du Plateau", [1, 2]]]},
	{"name": "Le haut domaine", "cost": 1150000, "days": 50, "text": "Une seconde section au-dessus du village, pour les bons skieurs.",
		"lifts": [["telesiege", Vector2(24, -500), Vector2(60, -880), "Télésiège des Crêtes", [2, 3]]]},
	{"name": "Le secteur des mélèzes", "cost": 1900000, "days": 60, "text": "Un débrayable rapide et un téléski d'entraînement à l'est.",
		"lifts": [["tsd", Vector2(420, -244), Vector2(470, -760), "Débrayable des Mélèzes", [1, 2]], ["tire", Vector2(354, -244), Vector2(366, -420), "Téléski du Stade", [1]]]},
	{"name": "Les cols", "cost": 1700000, "days": 55, "text": "La liaison d'altitude entre l'est et le centre.",
		"lifts": [["tsd", Vector2(200, -690), Vector2(210, -990), "Débrayable du Col", [2, 3]]]},
	{"name": "Le grand ouest", "cost": 2900000, "days": 75, "text": "Un second versant complet, desservi par télécabine.",
		"lifts": [["telecabine", Vector2(-486, -248), Vector2(-530, -900), "Télécabine du Grand Ouest", [1, 2, 3]]]},
	{"name": "Le glacier", "cost": 3600000, "days": 90, "text": "Le sommet de la vallée, trois pistes en altitude et la vue sur tout le massif.",
		"lifts": [["telecabine", Vector2(-150, -650), Vector2(-120, -1030), "Télécabine du Glacier", [3, 2, 1]]]},
]
const SHIFTS: Array[float] = [0.0, 26.0, -26.0, 52.0, -52.0, 80.0, -80.0, 110.0, -110.0]


static func def(level: int) -> Dictionary:
	return LEVELS[clampi(level, 1, MAX_LEVEL) - 1]


## Travaux en cours : jours restants, 0 si aucun.
static func days_left(d: SkiDomain) -> int:
	return d.level_left


static func error(g: Game, d: SkiDomain) -> String:
	if d.level >= MAX_LEVEL:
		return "Votre station est au sommet."
	if d.level_left > 0:
		return "Les travaux du niveau %d sont en cours." % (d.level + 1)
	var cost: int = int(def(d.level + 1)["cost"])
	if g.cash < cost:
		return "Il vous manque %s." % Catalog.money(cost - g.cash)
	return ""


## Une remontée peut-elle passer là ? (écart avec les autres remontées et avec l'alpage)
static func _free(d: SkiDomain, a: Vector2, b: Vector2) -> bool:
	if absf(a.x) > 690.0 or absf(b.x) > 690.0:
		return false
	if City.relief.is_valid() and City.height(b.x, b.y) - City.height(a.x, a.y) < a.distance_to(b) * 0.10:
		return false
	for l: Dictionary in d.lifts:
		var la: Vector2 = l["a"]
		var lb: Vector2 = l["b"]
		if Geometry2D.segment_intersects_segment(a, b, la, lb) != null:
			return false
		for q: Array in [[a, la, lb], [b, la, lb], [la, a, b], [lb, a, b]]:
			if Geometry2D.get_closest_point_to_segment(q[0] as Vector2, q[1] as Vector2, q[2] as Vector2).distance_to(q[0] as Vector2) < 34.0:
				return false
	var pad: Vector2 = Sectors.at(City.place, "alpage")
	return Geometry2D.get_closest_point_to_segment(pad, a, b).distance_to(pad) > 40.0


## Tracés du niveau : [{kind, a, b, name, colors}], décalés si une remontée du joueur occupe la place.
static func layout(d: SkiDomain, level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var o: float = City.lift_a().x - City.LIFT_BOTTOM.x
	for e: Array in (def(level)["lifts"] as Array):
		for s: float in SHIFTS:
			var a: Vector2 = (e[1] as Vector2) + Vector2(o + s, 0.0)
			var b: Vector2 = (e[2] as Vector2) + Vector2(o + s, 0.0)
			if _free(d, a, b):
				out.append({"kind": e[0], "a": a, "b": b, "name": e[3], "colors": e[4]})
				break
	return out


## Remontées et pistes du niveau suivant, pour l'aperçu sur la montagne : [remontées, pistes].
static func preview(d: SkiDomain) -> Array[Array]:
	if d.level >= MAX_LEVEL:
		return [[], []]
	var t: SkiDomain = SkiDomain.from_dict(d.to_dict())
	var nl: int = t.lifts.size()
	var np: int = t.pistes.size()
	_lay(t, d.level + 1, 0)
	return [t.lifts.slice(nl), t.pistes.slice(np)]


static func start(g: Game, city: City, d: SkiDomain) -> String:
	var err: String = error(g, d)
	if err != "":
		return err
	var lv: int = d.level + 1
	var df: Dictionary = def(lv)
	g.cash -= int(df["cost"])
	g.acc["build"] = int(g.acc["build"]) + int(df["cost"])
	_lay(d, lv, int(df["days"]))
	d.level_left = int(df["days"])
	d.apply(city)
	d.version += 1
	g.flags["ski_lift"] = true
	g.flags["ski_piste"] = true
	g.push_news("Niveau %d lancé pour votre station : « %s », ouverture dans %s." % [lv, String(df["name"]), Catalog.days(int(df["days"]))], "good")
	g.changed.emit()
	return ""


static func _lay(d: SkiDomain, lv: int, days: int) -> void:
	for p: Dictionary in layout(d, lv):
		var li: int = d.lifts.size()
		d.lifts.append({"kind": p["kind"], "a": p["a"], "b": p["b"], "left": days, "days": maxi(1, days), "name": p["name"], "orig": false, "lvl": lv})
		for c: int in (p["colors"] as Array):
			var pts: PackedVector2Array = d.piste_path(li, c)
			d.pistes.append({"lift": li, "color": c, "pts": pts, "w": SkiDomain.COLOR_WIDTH[c], "left": days, "days": maxi(1, days),
				"name": SkiDomain.PISTE_NAMES[d.pistes.size() % SkiDomain.PISTE_NAMES.size()], "orig": false, "lvl": lv})


## Un jour de travaux ; vrai le jour de l'ouverture.
static func step_day(g: Game, city: City, d: SkiDomain) -> bool:
	if d.level_left <= 0:
		return false
	d.level_left -= 1
	if d.level_left > 0:
		return false
	# Terrains autour des nouvelles gares : ce que l'ouverture vous rapporte sur le papier.
	d.level += 1
	var gain: int = 0
	if city != null:
		city._apply_services(g)
		var after: int = city.holdings(g)
		var back: Array[int] = []
		for i: int in d.lifts.size():
			if int(d.lifts[i].get("lvl", 0)) == d.level:
				back.append(i)
				d.lifts[i]["left"] = 1
		city._apply_services(g)
		gain = after - city.holdings(g)
		for i2: int in back:
			d.lifts[i2]["left"] = 0
		city._apply_services(g)
	d.version += 1
	g.flags["ski_lift_open"] = true
	g.push_news("Votre station passe au niveau %d : « %s » ouvre !%s" % [d.level, String(def(d.level)["name"]),
		" Vos biens et terrains autour prennent %s." % Catalog.money(gain) if gain > 0 else ""], "goal")
	return true


## Effet du niveau suivant sur le résultat annuel, avec la clientèle d'aujourd'hui (estimation avant de se lancer).
static func year_gain(d: SkiDomain, city: City) -> int:
	if d.level >= MAX_LEVEL or d.level_left > 0:
		return 0
	var before: int = Resort.year_net(d, city)
	var fair: int = Resort.fair_price(d)
	var t: SkiDomain = SkiDomain.from_dict(d.to_dict())
	t.power = d.power
	t.saver = d.saver
	t.reach = d.reach
	t.coach = d.coach
	_lay(t, d.level + 1, 0)
	t.level = d.level + 1
	var p: int = clampi(d.pass_price + Resort.fair_price(t) - fair, Resort.PRICE_MIN, Resort.PRICE_MAX)
	return Resort.year_net(t, city, p) - before
