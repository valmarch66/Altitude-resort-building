extends RefCounted
## Parcours guidé du Hameau (cycle D) : étapes dans l'ordre, primes, suggestions, sauvegarde et anciennes parties.

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _hameau() -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	return g


func _id(g: Game) -> String:
	return String(g.guide_goal().get("id", ""))


func test_guide_full_path() -> void:
	var g: Game = _hameau()
	check(g.guide == 0 and _id(g) == "studio", "le parcours commence par le studio")
	# 1. Studio : l'annonce la moins chère, achat au prix à crédit.
	var l: Lot = g.listings()[0]
	check(l.ask <= 120000, "studio abordable (%s)" % Catalog.money(l.ask))
	var cash0: int = g.cash
	check(g.buy(l, l.ask, 0.2, 20) == "", "studio acheté")
	check(_id(g) == "rent", "étape suivante : louer")
	check(g.cash < cash0, "apport payé")
	# 2. Location.
	var modes: Array[String] = g.rent_modes(l)
	check(g.set_rent(l, modes[0], g.fair_week(l) if modes[0] != "annee" else g.fair_month(l)) == "", "studio loué")
	check(_id(g) == "month", "étape suivante : un mois de loyers")
	# 3. Laisser filer le temps jusqu'au premier loyer (au plus 3 mois).
	for d: int in 90:
		g.step_day()
		if _id(g) != "month":
			break
	check(_id(g) == "parcel", "premier loyer encaissé (étape %d)" % g.guide)
	# 4. Parcelle suggérée.
	g.cash += 400000
	var pp: int = g.guide_parcel("buy")
	check(pp >= 0 and g.city.road_access(pp), "parcelle suggérée, desservie")
	check(g.city.buy_parcel(g, pp) == "", "parcelle achetée")
	check(_id(g) == "chalet", "étape suivante : chalet (sans attendre un jour)")
	# 5. Chalet sur sa parcelle.
	check(g.guide_parcel("build") == pp, "la parcelle du joueur est proposée pour bâtir")
	check(g.city.start_build(g, "chalet", pp, 0.0) == "", "chalet lancé")
	check(_id(g) == "zone", "étape suivante : zoner")
	# 6. Zonage.
	var zp: int = g.guide_parcel("zone")
	check(zp >= 0, "parcelle à zoner suggérée")
	check(g.city.set_zone(g, zp, City.Z_RES) == "", "parcelle zonée")
	check(_id(g) == "mairie", "étape suivante : mairie")
	# 7. Mairie.
	var mp: int = g.guide_parcel("mairie")
	check(mp >= 0 and g.city.start_build(g, "mairie", mp, 0.0) == "", "mairie lancée")
	check(_id(g) == "piste", "étape suivante : piste")
	# 8. Piste depuis le vieux téléski.
	var pi: Array[int] = g.guide_piste()
	check(pi.size() == 2, "piste traçable suggérée")
	if pi.size() == 2:
		check(g.city.domain.build_piste(g, g.city, pi[0], pi[1]) == "", "piste lancée")
	check(_id(g) == "village", "étape suivante : rang Village")
	check(g.guide_progress().contains("habitants"), "avancement chiffré : %s" % g.guide_progress())
	check(g.guide == Game.GUIDE_STEPS - 1, "8 étapes du tutoriel faites")


func test_guide_rewards_and_order() -> void:
	var g: Game = _hameau()
	g.cash += 400000
	# Une action faite en avance compte quand son tour vient, sans sauter les étapes précédentes.
	var pp: int = g.guide_parcel("buy")
	g.city.buy_parcel(g, pp)
	check(g.guide == 0, "acheter une parcelle ne saute pas l'étape du studio")
	var l: Lot = g.listings()[0]
	var before: int = g.cash
	var need: int = int(g.quote(l, l.ask, 0.2, 20)["need"])
	g.buy(l, l.ask, 0.2, 20)
	check(g.cash == before - need + int(Game.HAMEAU_GOALS[0]["reward"]), "prime de l'étape 1 versée une fois")
	check(g.guide == 1, "étape 2 en cours")


func test_guide_save_and_old_saves() -> void:
	var g: Game = _hameau()
	var l: Lot = g.listings()[0]
	g.buy(l, l.ask, 0.2, 20)
	var d: Dictionary = g.to_dict()
	check(int(d.get("guide", -1)) == 1, "clé guide sauvegardée")
	var g2: Game = Game.new()
	check(g2.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary), "partie rechargée")
	check(g2.guide == 1, "étape retrouvée")
	# Ancien Hameau à peine commencé (sans clé) : le tutoriel commence, étapes déjà faites passées sans prime.
	var g3: Game = _hameau()
	var d3: Dictionary = g3.to_dict()
	d3.erase("guide")
	var g4: Game = Game.new()
	g4.from_dict(d3)
	check(g4.guide == 0, "ancien hameau neuf : tutoriel depuis le début")
	# Ancien Hameau avancé (sans clé) : pas de tutoriel imposé, on reprend aux rangs.
	var d5: Dictionary = d.duplicate(true)
	d5.erase("guide")
	d5["day"] = 200
	var g5: Game = Game.new()
	g5.from_dict(d5)
	check(g5.guide >= Game.GUIDE_STEPS - 1, "ancien hameau avancé : tutoriel passé (étape %d)" % g5.guide)
	check(g5.cash == g.cash, "aucune prime rétroactive")
	# Val Sorbier : objectifs habituels, pas de parcours.
	var vs: Game = Game.new()
	vs.new_game()
	check(vs.guide_goal().is_empty() and vs.city == null, "Val Sorbier sans parcours du Hameau")
	var vl: Lot = vs.listings()[0]
	vs.buy(vl, vl.ask, 0.2, 20)
	check(vs.objective == 1, "Val Sorbier : objectifs inchangés")
