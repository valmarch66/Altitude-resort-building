extends RefCounted
## Sauvegarde de partie (SaveGame) : écrire → relire → même état (argent, objets, objectifs, jour),
## enveloppe versionnée, fichier illisible ou plus récent ignoré.

var runner: Object
var _hf: Heightfield = null

const PATH: String = "user://test_save.json"
const GREEN: Array[Vector2] = [Vector2(807, 1266), Vector2(880, 1340), Vector2(870, 1460), Vector2(823, 1535)]


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(161, 12.0, 7)
	return _hf


func _axis(v: float, du: float) -> Vector2:
	var s: float = _h().world_size()
	return Vector2((Heightfield.combe_axis_u(v) + du) * s, v * s)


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
	runner.check(area.add_lift(Lift.create(_h(), Lift.Kind.TBAR, _axis(0.80, -0.07), _axis(0.66, -0.07))) > 0, "téléski posé")
	runner.check(area.add_piste(Piste.create(_h(), PackedVector2Array(GREEN))) > 0, "piste verte posée")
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
