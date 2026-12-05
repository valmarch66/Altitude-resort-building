extends RefCounted
## Sauvegarde de partie (SaveGame) : écrire → relire → même état (argent, objets, objectifs, jour),
## enveloppe versionnée, fichier illisible ou plus récent ignoré.

var runner: Object
var _hf: Heightfield = null

const PATH: String = "user://test_save.json"


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


## Repères de la station de test, calculés sur le relief : d = mètres au-dessus du pied du versant le long
## de l'axe d'un secteur (Heightfield.fall_line), side = décalage en x. Tablier débutant (vert) au centre,
## rouge en haut du secteur central (d ≈ 1 300–1 500), noire dans le mur du secteur droit (d ≈ 1 120–1 370).
func _up(d: float, side: float = 0.0, lane: int = Heightfield.Lane.CENTER) -> Vector2:
	return _h().fall_line(d, lane) + Vector2(side, 0.0)


func _tbar() -> Lift:
	return Lift.create(_h(), Lift.Kind.TBAR, _up(20, -120.0), _up(290, -120.0))


## Verte du sommet du téléski jusqu'à côté de sa gare aval.
func _green() -> Array[Vector2]:
	return [_up(289, -139.0), _up(215, -66.0), _up(95, -76.0), _up(20, -170.0)]


## Partie neuve : domaine vide, village de départ, station (comme Main).
func _game() -> Dictionary:
	var area: SkiArea = SkiArea.new(_h())
	var village: Village = Village.new(_h())
	village.add_starter_layout()
	var sim: ResortSim = ResortSim.new()
	sim.setup(area, village.totals, 7)
	sim.economy.set_money(40000)
	return {"area": area, "village": village, "sim": sim, "prog": Progression.new()}


func _state(g: Dictionary, days: int, last: Dictionary) -> Dictionary:
	var area: SkiArea = g["area"]
	var sim: ResortSim = g["sim"]
	var types: Dictionary = {}
	for b: Building in (g["village"] as Village).buildings:
		types[b.type_id] = int(types.get(b.type_id, 0)) + 1
	var st: Dictionary = {"lifts_by_kind": {"tbar": area.lifts.size()}, "linked_by_color": {"green": sim.linked_pistes().size()},
		"buildings_by_type": types, "visitors_today": sim.visitors_today(), "days_completed": days,
		"lifts_open": sim.clock.phase == GameClock.Phase.OPEN}
	if not last.is_empty():
		st["last_day_visitors"] = int(last["visitors"])
		st["last_day_satisfaction"] = int(last["satisfaction"])
	return st


func test_save_reload_same_state() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var g: Dictionary = _game()
	var area: SkiArea = g["area"]
	var village: Village = g["village"]
	var sim: ResortSim = g["sim"]
	var prog: Progression = g["prog"]
	runner.check(area.add_lift(_tbar()) > 0, "téléski posé")
	runner.check(area.add_piste(Piste.create(_h(), PackedVector2Array(_green()))) > 0, "piste verte posée")
	var spot: Building = village.find_spot(BuildingCatalog.RESTAURANT, village.buildings[0].xz + Vector2(0.0, 40.0), 0)
	runner.check(spot != null and village.add_building(spot) > 0, "restaurant posé")
	sim.set_ticket_price(35)
	# Une journée complète, puis le matin du jour 2 jusqu'à 10 h.
	var reports: Array[Dictionary] = []
	sim.day_ended.connect(func(r: Dictionary) -> void: reports.append(r))
	var guard: int = 0
	while reports.is_empty() and guard < 4000:
		sim.step(0.5)
		prog.evaluate(_state(g, 0, {}))
		guard += 1
	runner.check(reports.size() == 1, "journée terminée")
	prog.evaluate(_state(g, 1, reports[0]))
	guard = 0
	while (sim.clock.day < 2 or sim.clock.hour() < 10.0) and guard < 4000:
		sim.step(0.5)
		guard += 1
	prog.evaluate(_state(g, 1, reports[0]))
	var extra: Dictionary = {"days_completed": 1, "ticket_price_changed": true, "last_report": reports[0]}
	runner.check(SaveGame.write(SaveGame.capture(area, village, sim, prog, extra), PATH), "sauvegarde écrite")
	runner.check(not FileAccess.file_exists(PATH + ".tmp"), "pas de fichier temporaire laissé")

	# Rechargement dans une partie neuve (comme au démarrage de Main).
	var h: Dictionary = _game()
	var area2: SkiArea = h["area"]
	var village2: Village = h["village"]
	var sim2: ResortSim = h["sim"]
	var prog2: Progression = h["prog"]
	var added: Array[int] = [0]
	area2.piste_added.connect(func(_p: Piste) -> void: added[0] += 1)
	area2.lift_added.connect(func(_l: Lift) -> void: added[0] += 1)
	var paid: Array[int] = [0]
	prog2.objective_completed.connect(func(_o: Dictionary, r: int) -> void: paid[0] += r)
	var d: Dictionary = SaveGame.read(PATH)
	runner.check(int(d.get("version", 0)) == SaveGame.VERSION and String(d.get("format", "")) == SaveGame.FORMAT, "enveloppe versionnée")
	SaveGame.restore_world(d, area2, village2, sim2)
	prog2.load_dict(d["progression"])
	runner.check(added[0] == 2, "vues recréées par les signaux (%d)" % added[0])
	runner.check(sim2.economy.money == sim.economy.money, "argent identique (%d / %d)" % [sim2.economy.money, sim.economy.money])
	runner.check(sim2.economy.ticket_price == 35, "prix du forfait rechargé")
	runner.check(sim2.clock.day == 2 and absf(sim2.clock.minutes - sim.clock.minutes) < 0.001, "même jour et même heure")
	runner.check(area2.lifts.size() == 1 and area2.pistes.size() == 1 and sim2.linked_pistes().size() == 1, "domaine identique")
	runner.check(area2.lifts[0].top.distance_to(area.lifts[0].top) < 0.01, "téléski au même endroit")
	runner.check(village2.buildings.size() == village.buildings.size() and village2.count_type(BuildingCatalog.RESTAURANT) == 1, "village identique")
	runner.check(prog2.done_count() == prog.done_count() and prog2.tier() == prog.tier(), "objectifs identiques (%d, palier %d)" % [prog2.done_count(), prog2.tier()])
	runner.check(prog2.is_done("first_day") and prog2.tier() >= 1, "première journée retenue : 1 étoile")
	runner.check(sim2.visitors_today() == sim.visitors_today() and sim2.present() == sim.present(), "skieurs du jour rechargés")
	prog2.evaluate(_state(h, 1, reports[0]))
	runner.check(paid[0] == 0, "rien n'est re-payé après rechargement (%d)" % paid[0])
	# Même avance après rechargement : la simulation reste déterministe.
	for i: int in 40:
		sim.step(0.5)
		sim2.step(0.5)
	runner.check(sim2.economy.money == sim.economy.money and sim2.visitors_today() == sim.visitors_today(), "même suite après rechargement")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_bad_or_newer_save_ignored() -> void:
	var f: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{pas du json")
	f.close()
	runner.check(SaveGame.read(PATH).is_empty(), "fichier illisible ignoré")
	f = FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": SaveGame.FORMAT, "version": SaveGame.VERSION + 1}))
	f.close()
	runner.check(SaveGame.read(PATH).is_empty(), "version plus récente ignorée")
	SaveGame.erase(PATH)
	runner.check(not SaveGame.exists(PATH) and SaveGame.read(PATH).is_empty(), "effacée")


## Sauvegarde périodique : une écriture par heure de jeu, au plus toutes les ~20 s réelles, et seulement
## si l'état a changé.
func test_periodic_autosave_cadence() -> void:
	var a: SaveGame.Autosave = SaveGame.Autosave.new()
	runner.check(not a.tick(0.1, 33), "premier appel : on note l'heure, pas d'écriture")
	runner.check(not a.tick(30.0, 33), "même heure de jeu : rien")
	runner.check(a.tick(0.1, 34), "heure suivante et > 20 s : écriture")
	runner.check(not a.tick(5.0, 35), "heure suivante mais 5 s seulement : rien")
	runner.check(not a.tick(10.0, 35), "15 s : toujours rien")
	runner.check(a.tick(6.0, 35), "21 s : écriture")
	# État inchangé : pas de réécriture.
	var g: Dictionary = _game()
	var text: String = JSON.stringify(SaveGame.capture(g["area"], g["village"], g["sim"], g["prog"]))
	runner.check(a.changed(text), "état jamais écrit : changé")
	a.mark(text)
	runner.check(not a.changed(text), "même état : pas d'écriture")
	(g["sim"] as ResortSim).step(30.0)
	var text2: String = JSON.stringify(SaveGame.capture(g["area"], g["village"], g["sim"], g["prog"]))
	runner.check(a.changed(text2), "la partie a avancé : changé")


## Sauvegarde v1 réelle (tests/fixtures/save_v1.json, écrite par le code de la version 1 sur la carte de
## 1 920 m) : chargée sur la nouvelle carte sans perte d'argent, d'objectifs ni de bâtiments.
func test_v1_save_migrates_without_loss() -> void:
	var d: Dictionary = SaveGame.read("res://tests/fixtures/save_v1.json")
	runner.check(int(d.get("version", 0)) == 1, "fixture v1 lue (version %d)" % int(d.get("version", 0)))
	var raw: Dictionary = d.duplicate(true)
	var money_before: int = int(((raw["resort"] as Dictionary)["economy"] as Dictionary)["money"])
	var g: Dictionary = _game()
	var area: SkiArea = g["area"]
	var village: Village = g["village"]
	var sim: ResortSim = g["sim"]
	SaveGame.restore_world(d, area, village, sim)
	var prog: Progression = g["prog"]
	prog.load_dict(d.get("progression", {}))
	runner.check(int(d["version"]) == SaveGame.VERSION, "migrée jusqu'à la version %d" % SaveGame.VERSION)
	var refund: int = int(d.get("migration_refund", -1))
	runner.check(refund >= 0 and sim.economy.money == money_before + refund,
		"argent conservé + remboursements (%d = %d + %d)" % [sim.economy.money, money_before, refund])
	# Bâtiments : tous là, mêmes types et niveaux, tous valides dans la nouvelle zone constructible.
	var old_b: Array = (raw["village"] as Dictionary)["buildings"]
	runner.check(village.buildings.size() == old_b.size(), "bâtiments conservés (%d / %d)" % [village.buildings.size(), old_b.size()])
	var levels_ok: bool = true
	for bd: Dictionary in old_b:
		var b: Building = village.get_building(int(bd["id"]))
		if b == null or b.type_id != String(bd["type"]) or b.level != int(bd["level"]):
			levels_ok = false
		elif not village.buildable_rect().encloses(b.rect()):
			levels_ok = false
	runner.check(levels_ok, "mêmes ids, types et niveaux, dans la zone constructible")
	# Progression et compteurs.
	for id: String in ["first_tbar", "first_green", "first_day", "restaurant"]:
		runner.check(prog.is_done(id), "objectif « %s » conservé" % id)
	runner.check(prog.is_unlocked("lift_chair"), "déblocage du télésiège conservé")
	runner.check(int(d.get("days_completed", 0)) == 3 and bool(d.get("ticket_price_changed", false)), "compteurs conservés")
	runner.check(sim.clock.day == int(((raw["resort"] as Dictionary)["clock"] as Dictionary).get("day", -1)), "jour conservé")
	# Domaine : ce qui reste est valide sur le nouveau relief, le reste est remboursé et annoncé.
	var old_n: int = ((raw["ski_area"] as Dictionary)["pistes"] as Array).size() + ((raw["ski_area"] as Dictionary)["lifts"] as Array).size()
	var kept: int = area.pistes.size() + area.lifts.size()
	runner.check(kept >= 2, "le téléski et la verte du village passent sur la nouvelle carte (%d gardés sur %d)" % [kept, old_n])
	var all_valid: bool = true
	for p: Piste in area.pistes:
		all_valid = all_valid and p.is_valid()
	for l: Lift in area.lifts:
		all_valid = all_valid and l.is_valid()
	runner.check(all_valid, "pistes et remontées gardées valides")
	runner.check((kept == old_n) == (refund == 0), "remboursement seulement si quelque chose est retiré (%d)" % refund)
	var notice: String = String(d.get("migration_notice", ""))
	runner.check(notice.begins_with("Ta montagne s'est agrandie"), "message clair : %s" % notice)
	runner.check(sim.skiers.is_empty(), "skieurs de l'ancienne carte renvoyés")
	# Une partie déjà à jour n'est pas re-migrée.
	var again: Dictionary = {"version": SaveGame.VERSION}
	runner.check(SaveGame.upgrade(again, _h()) == 0, "partie à jour : aucune migration")


## Sauvegarde v2 réelle (tests/fixtures/save_v2.json, écrite par le code d'avant le réseau routier) :
## billetterie, restaurant, parking… posés là où passent désormais la Grande Rue, l'Avenue et le
## rond-point. Rechargée sans perte : mêmes ids, types, niveaux ; déplacés au plus près hors des routes.
func test_v2_save_keeps_buildings_off_roads() -> void:
	var d: Dictionary = SaveGame.read("res://tests/fixtures/save_v2.json")
	runner.check(int(d.get("version", 0)) == 2, "fixture v2 lue")
	var raw: Dictionary = d.duplicate(true)
	var g: Dictionary = _game()
	var village: Village = g["village"]
	var sim: ResortSim = g["sim"]
	SaveGame.restore_world(d, g["area"], village, sim)
	var old_b: Array = (raw["village"] as Dictionary)["buildings"]
	runner.check(village.buildings.size() == old_b.size(), "aucun bâtiment perdu (%d / %d)" % [village.buildings.size(), old_b.size()])
	runner.check(village.relocated_on_load >= 3, "bâtiments sur les routes déplacés (%d)" % village.relocated_on_load)
	var same: bool = true
	var off_road: bool = true
	var far: float = 0.0
	for bd: Dictionary in old_b:
		var b: Building = village.get_building(int(bd["id"]))
		if b == null or b.type_id != String(bd["type"]) or b.level != int(bd["level"]):
			same = false
			continue
		if village.roads.rect_hits_road(b.rect()):
			off_road = false
		far = maxf(far, b.xz.distance_to(Vector2(float(bd["x"]), float(bd["z"]))))
	runner.check(same, "mêmes ids, types et niveaux")
	runner.check(off_road, "plus aucun bâtiment sur une route")
	runner.check(far <= 60.0, "déplacés au plus près (au plus %.0f m)" % far)
	runner.check(sim.economy.money == 31337, "argent conservé")
	runner.check(int(d.get("days_completed", 0)) == 4, "compteurs conservés")
	# Rechargé une seconde fois (partie réécrite) : plus rien ne bouge.
	var again: Village = Village.new(_h())
	again.load_dict(JSON.parse_string(JSON.stringify(village.to_dict())))
	runner.check(again.relocated_on_load == 0 and JSON.stringify(again.to_dict()) == JSON.stringify(village.to_dict()), "stable au rechargement suivant")


## Partie avancée réelle de la v7 publiée (tests/fixtures/save_v1_advanced.json, écrite par le code du
## commit e1b48fc : jour 12, 3 étoiles, 5 remontées, 23 pistes dont plusieurs vers le pied d'une autre
## remontée, 21 bâtiments niveaux 1–2). Rien n'est perdu : ce qui ne tient plus est remboursé et annoncé.
func test_v7_advanced_save_migrates_without_loss() -> void:
	var d: Dictionary = SaveGame.read("res://tests/fixtures/save_v1_advanced.json")
	runner.check(int(d.get("version", 0)) == 1, "fixture v7 avancée lue (format v1)")
	var raw: Dictionary = d.duplicate(true)
	var money_before: int = int(((raw["resort"] as Dictionary)["economy"] as Dictionary)["money"])
	var g: Dictionary = _game()
	var area: SkiArea = g["area"]
	var village: Village = g["village"]
	var sim: ResortSim = g["sim"]
	SaveGame.restore_world(d, area, village, sim)
	var prog: Progression = g["prog"]
	prog.load_dict(d.get("progression", {}))
	var refund: int = int(d.get("migration_refund", -1))
	runner.check(refund > 0 and sim.economy.money == money_before + refund,
		"argent conservé + remboursements (%d = %d + %d)" % [sim.economy.money, money_before, refund])
	runner.check(prog.tier() == 3, "3 étoiles conservées (%d)" % prog.tier())
	runner.check(sim.clock.day == 12 and int(d.get("days_completed", 0)) >= 10, "jour 12 et compteurs conservés")
	var old_b: Array = (raw["village"] as Dictionary)["buildings"]
	var same: bool = village.buildings.size() == old_b.size()
	for bd: Dictionary in old_b:
		var b: Building = village.get_building(int(bd["id"]))
		same = same and b != null and b.type_id == String(bd["type"]) and b.level == int(bd["level"])
	runner.check(same, "21 bâtiments : mêmes ids, types et niveaux")
	var old_l: int = ((raw["ski_area"] as Dictionary)["lifts"] as Array).size()
	var old_p: int = ((raw["ski_area"] as Dictionary)["pistes"] as Array).size()
	runner.check(area.lifts.size() == old_l, "remontées toutes gardées (%d / %d)" % [area.lifts.size(), old_l])
	runner.check(area.pistes.size() >= old_p - 6 and area.pistes.size() < old_p, "pistes gardées (%d / %d), les autres remboursées" % [area.pistes.size(), old_p])
	var all_valid: bool = true
	for p: Piste in area.pistes:
		all_valid = all_valid and p.is_valid()
	runner.check(all_valid, "pistes gardées valides sur le nouveau relief")
	var notice: String = String(d.get("migration_notice", ""))
	runner.check(notice.contains("pistes ont été remboursées"), "message accordé : %s" % notice)
	# Secteurs : tout secteur qui porte une construction gardée est ouvert.
	var dom: Domain = Domain.new(_h())
	dom.load_dict({}, area)
	var open_ok: bool = true
	for p2: Piste in area.pistes:
		for q: Vector3 in p2.path:
			open_ok = open_ok and dom.is_open(Vector2(q.x, q.z))
	# Étape 9 : le front de neige élargi couvre désormais ces pistes ; seul compte qu'elles restent ouvertes.
	runner.check(open_ok, "secteurs des pistes gardées ouverts (%d achetés)" % dom.owned_count())
