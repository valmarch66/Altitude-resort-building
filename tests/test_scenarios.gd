extends RefCounted
## Lot J : scénarios (simulation pure), emplacements de sauvegarde séparés, carrière jamais écrasée.

var runner: Object

const DIR: String = "user://test_modes"


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _use_test_dir() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameSession.base_dir = DIR
	GameSession.medals_file = DIR.path_join("medals.cfg")


func _restore() -> void:
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	GameSession.base_dir = "user://"
	GameSession.medals_file = "user://scenario_medals.cfg"
	GameSession.mode = GameSession.CAREER
	GameSession.scenario_id = ""


func test_save_paths_are_separate() -> void:
	check(GameSession.save_path_for(GameSession.CAREER) == SaveGame.PATH, "la carrière reste dans user://save.json")
	var seen: Dictionary = {SaveGame.PATH: true}
	var web_keys: Dictionary = {SaveGame.web_key(SaveGame.PATH): true}
	var others: Array[String] = [GameSession.save_path_for(GameSession.SANDBOX)]
	for sid: String in ScenarioRun.ORDER:
		others.append(GameSession.save_path_for(GameSession.SCENARIO, sid))
	for p: String in others:
		check(not seen.has(p), "emplacement distinct : " + p)
		check(not web_keys.has(SaveGame.web_key(p)), "clé web distincte : " + p)
		seen[p] = true
		web_keys[SaveGame.web_key(p)] = true
	check(SaveGame.web_key(SaveGame.PATH).ends_with("/save.json"), "clé web de la carrière inchangée")
	check(not GameSession.erase_mode_save(GameSession.CAREER), "effacer la carrière par un mode : refusé")


func test_career_never_overwritten() -> void:
	_use_test_dir()
	var career: String = GameSession.career_path()
	check(SaveGame.write({"money": 123456, "marker": "carriere"}, career), "carrière écrite")
	var before: String = FileAccess.get_file_as_string(career)
	# Jouer chaque scénario et le bac à sable, les rejouer (effacement), enregistrer des médailles.
	for sid: String in ScenarioRun.ORDER:
		GameSession.mode = GameSession.SCENARIO
		GameSession.scenario_id = sid
		var p: String = GameSession.current_save_path()
		check(p != career, "le scénario n'écrit pas dans la carrière")
		SaveGame.write({"money": 1, "mode": {"run": ScenarioRun.create(sid).to_dict()}}, p)
		check(bool(GameSession.scenario_card(sid)["saved"]), "partie de scénario en cours visible")
		check(GameSession.erase_mode_save(GameSession.SCENARIO, sid), "rejouer efface le scénario")
		GameSession.record_medals(sid, 2)
	GameSession.mode = GameSession.SANDBOX
	SaveGame.write({"money": GameSession.SANDBOX_MONEY}, GameSession.current_save_path())
	GameSession.erase_mode_save(GameSession.SANDBOX)
	check(not GameSession.erase_mode_save(GameSession.CAREER), "la carrière ne s'efface pas par un mode")
	check(FileAccess.file_exists(career), "carrière toujours là")
	check(FileAccess.get_file_as_string(career) == before, "carrière identique octet pour octet")
	check(int(SaveGame.read(career).get("money", 0)) == 123456, "argent de la carrière intact")
	check(GameSession.best_medals("family") == 2, "médailles mémorisées hors de la carrière")
	_restore()


func test_family_scenario_medals_and_deadline() -> void:
	var r: ScenarioRun = ScenarioRun.create("family")
	check(r.deadline_label() == "6 févr.", "date limite avant les vacances de février : " + r.deadline_label())
	check(not r.record_day({"day": 44, "visitors": 400, "satisfaction": 60, "profit": 100}, {}), "journée pas finale")
	check(r.score == 0, "satisfaction < 70 % : la journée ne compte pas")
	r.record_day({"day": 45, "visitors": 290, "satisfaction": 72, "profit": 100}, {})
	check(r.objective_met and r.medals_for(r.score) == 2, "290 skieurs contents : 2 médailles")
	check(r.can_finish_now(), "fin anticipée permise")
	var r2: ScenarioRun = ScenarioRun.from_dict(r.to_dict())
	check(r2.score == 290 and r2.days_played == 2, "aller-retour de sauvegarde")
	check(r.finish_now() and r.status == "won" and r.medals == 2, "réussi, 2 médailles")
	var lost: ScenarioRun = ScenarioRun.create("family")
	check(lost.record_day({"day": 54, "visitors": 50, "satisfaction": 90}, {}), "date limite : fin")
	check(lost.status == "lost" and lost.medals == 0, "objectif manqué : raté")


func test_no_snow_and_world_cup() -> void:
	var r: ScenarioRun = ScenarioRun.create("no_snow")
	r.record_day({"day": 120, "profit": -5000}, {})
	r.record_day({"day": 121, "profit": 22000}, {})
	check(r.record_day({"day": 122, "profit": 1000}, {}), "fin de saison = fin du scénario")
	check(r.status == "won" and r.medals == 2, "bénéfice 18 000 € : 2 médailles (%d)" % r.medals)
	var w: ScenarioRun = ScenarioRun.create("world_cup")
	w.record_day({"day": 50, "lodging": {"beds": 400, "rate": 99}}, {"stadiums": 1})
	check(w.score == 0, "seul le jour J compte")
	w.record_day({"day": 51, "lodging": {"beds": 400, "rate": 91}}, {"stadiums": 0})
	check(w.status == "lost", "sans stade : raté")
	var w2: ScenarioRun = ScenarioRun.create("world_cup")
	w2.record_day({"day": 51, "lodging": {"beds": 400, "rate": 91}}, {"stadiums": 1})
	check(w2.status == "won" and w2.medals == 2, "stade + 91 % des lits : 2 médailles")
	var w3: ScenarioRun = ScenarioRun.create("world_cup")
	w3.record_day({"day": 51, "lodging": {"beds": 100, "rate": 100}}, {"stadiums": 1})
	check(w3.status == "lost", "trop peu de lits : raté")


func test_snow_factors_saved_only_when_changed() -> void:
	var s: SnowCover = SnowCover.new()
	check(not s.to_dict().has("fall_factor"), "carrière : format de neige inchangé")
	s.fall_factor = 0.25
	var t: SnowCover = SnowCover.new()
	t.load_dict(s.to_dict())
	check(is_equal_approx(t.fall_factor, 0.25), "climat du scénario sauvegardé")
	var p: Progression = Progression.new()
	p.unlock_all()
	check(p.is_unlocked("lift_cable_car") and p.is_unlocked("building_level_5"), "bac à sable : tout débloqué")
