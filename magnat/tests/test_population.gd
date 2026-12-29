extends RefCounted
## Cycle C, phase 4 : habitants agrégés par profil (logement par standing, emplois, besoins, satisfaction, saisons),
## conseils concrets, effet sur les prix, équilibre de croissance et sauvegardes anciennes.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _hameau(sd: int = 11) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(sd)
	return g


func _play(g: Game, days: int) -> void:
	for d: int in days:
		if d % 30 == 0:
			AutoPlayer.play_hameau(g)
		g.step_day()


func _open(g: Game, id: String, at: Vector2) -> void:
	g.cash += 500000
	var best: int = -1
	var bd: float = INF
	for p: int in City.parcel_count():
		if g.city.owner[p] == City.COMMUNE and g.city.can_build(g, id, p) == "" and City.center(p).distance_to(at) < bd:
			bd = City.center(p).distance_to(at)
			best = p
	check(best >= 0 and g.city.start_build(g, id, best, 0.0) == "", "chantier public lancé : " + id)
	for i: int in int(City.item(id)["days"]) + 1:
		g.step_day()


func test_profiles_at_start() -> void:
	var g: Game = _hameau()
	var pp: Population = g.city.people
	check(pp.count.size() == Population.PROFILES.size(), "sept profils suivis (%d)" % pp.count.size())
	check(pp.residents() == g.city.pop, "habitants = somme des profils résidents (%d / %d)" % [pp.residents(), g.city.pop])
	check(g.city.pop > 5 and g.city.pop < 80, "quelques habitants au départ (%d)" % g.city.pop)
	for p: Dictionary in Population.PROFILES:
		var s: float = float(pp.sat[String(p["id"])])
		check(s >= 0.0 and s <= 1.0, "satisfaction bornée : " + String(p["id"]))
	check(pp.res_supply[0] + pp.res_supply[1] + pp.res_supply[2] > 10.0, "des logements à l'année")
	check(pp.jobs_year > 0.0, "quelques emplois (téléski, fermes)")


func test_jobs_bring_workers() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	c.compute(g)
	var j0: float = c.people.jobs_year
	var w0: float = float(c.people.want["jeunes"])
	_open(g, "mairie", City.CENTER)
	check(c.people.jobs_year > j0, "la mairie crée des emplois (%.0f -> %.0f)" % [j0, c.people.jobs_year])
	check(float(c.people.want["jeunes"]) > w0, "des jeunes actifs veulent venir (%.1f -> %.1f)" % [w0, float(c.people.want["jeunes"])])


func test_school_brings_families() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	c.compute(g)
	var f0: float = float(c.people.want["familles"])
	check(c.people.need_cover("familles", "ecole") == 0.0, "pas d'école : besoin non couvert")
	_open(g, "ecole", City.CENTER)
	check(float(c.people.want["familles"]) > f0 * 1.5, "l'école attire les familles (%.1f -> %.1f)" % [f0, float(c.people.want["familles"])])
	check(c.people.need_cover("familles", "ecole") > 0.0, "école : besoin couvert")


func test_seasonal_workers() -> void:
	var g: Game = _hameau()
	_play(g, 720 + 45)   # mi-février de l'an 3
	var pp: Population = g.city.people
	var winter: float = pp.get_count("saisonniers")
	var winter_t: int = g.city.tourists
	_play(g, 150)        # mi-juillet... puis fin mai
	while g.month_index() != 4:
		g.step_day()
	for i: int in 20:
		g.step_day()
	var spring: float = pp.get_count("saisonniers")
	check(winter > 5.0, "des saisonniers l'hiver (%.0f)" % winter)
	check(spring < winter * 0.6, "ils repartent au printemps (%.0f -> %.0f)" % [winter, spring])
	check(g.city.tourists < winter_t, "moins de touristes en intersaison (%d -> %d)" % [winter_t, g.city.tourists])


func test_concrete_advice() -> void:
	var g: Game = _hameau()
	var c: City = g.city
	var pp: Population = c.people
	pp.want["saisonniers"] = 52.0
	pp.target["saisonniers"] = 12.0
	var adv: Array[Dictionary] = pp.advice(c)
	check(not adv.is_empty() and String(adv[0]["text"]).begins_with("40 saisonniers sans logement"), "conseil saisonniers en tête : " + (String(adv[0]["text"]) if not adv.is_empty() else "aucun"))
	check(pp.short_need(c) == "Manque : studios", "bandeau : " + pp.short_need(c))
	# Pas d'école : conseil dès que des familles veulent venir.
	pp.want["familles"] = 30.0
	var found: bool = false
	for a: Dictionary in pp.advice(c):
		if String(a["need"]) == "ecole":
			found = true
	check(found, "conseil école")


func test_tension_moves_prices() -> void:
	var g: Game = _hameau()
	_play(g, 540)
	var c: City = g.city
	for i: int in g.district_boost.size():
		g.district_boost[i] = 0.0
	for k: int in 5:
		c.people.migrate(c, g)
	var ok: int = 0
	var n: int = 0
	for i2: int in 5:
		var t: float = c.people.d_tension[i2]
		if absf(t) > 0.1:
			n += 1
			if signf(g.district_boost[i2]) == signf(t):
				ok += 1
	check(n > 0 and ok == n, "la tension des quartiers pousse les prix (%d / %d)" % [ok, n])


func test_growth_balanced() -> void:
	var g: Game = _hameau(12)
	_play(g, 360 * 5)
	var c: City = g.city
	var s: float = c.people.resident_sat()
	check(c.tier >= 2, "la ville devient une commune en 5 ans (%s, %d hab.)" % [c.tier_name(), c.pop])
	check(c.pop > 200 and c.pop < 900, "croissance sans explosion (%d hab.)" % c.pop)
	check(g.buildings.size() < 220, "bâtiments raisonnables pour le rendu (%d)" % g.buildings.size())
	check(s > 0.35 and s < 0.95, "humeur plausible (%.2f)" % s)
	check(c.people.residents() == c.pop, "habitants cohérents")


func test_people_save() -> void:
	var g: Game = _hameau()
	_play(g, 400)
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	check((d["city"] as Dictionary).has("people"), "clé people sauvegardée")
	var g2: Game = Game.new()
	check(g2.from_dict(d) and g2.city != null, "partie rechargée")
	check(absi(g2.city.pop - g.city.pop) <= 1, "habitants rechargés (%d / %d)" % [g2.city.pop, g.city.pop])
	check(absf(g2.city.people.get_count("saisonniers") - g.city.people.get_count("saisonniers")) < 0.1, "saisonniers rechargés")
	# Ancienne sauvegarde du Hameau (cycles A et B) : sans la clé people, la population repart de l'équilibre.
	var old: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary
	(old["city"] as Dictionary).erase("people")
	var g3: Game = Game.new()
	check(g3.from_dict(old) and g3.city != null, "ancienne sauvegarde du Hameau chargée")
	check(g3.city.people.count.size() == Population.PROFILES.size(), "profils recréés")
	check(g3.city.pop > 0 and absf(float(g3.city.pop - g.city.pop)) < float(g.city.pop) * 0.5 + 10.0, "habitants plausibles (%d, avant %d)" % [g3.city.pop, g.city.pop])
	_play(g3, 60)
	check(g3.city.pop > 0, "la partie continue")
	# Sauvegarde corrompue : profils incomplets.
	(old["city"] as Dictionary)["people"] = {"count": {"familles": "x"}}
	var g4: Game = Game.new()
	check(g4.from_dict(old) and g4.city.people.count.size() == Population.PROFILES.size(), "profils incomplets : équilibre recalculé")
