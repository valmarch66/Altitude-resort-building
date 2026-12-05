extends RefCounted
## Étape 10, lot N : groupe de stations (sim pure), emplacements par site, carrière jamais écrasée.

var runner: Object

const DIR: String = "user://test_group"


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _use_test_dir() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameSession.base_dir = DIR


func _restore() -> void:
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	GameSession.base_dir = "user://"
	GameSession.mode = GameSession.CAREER
	GameSession.site_id = ResortGroup.ORIGIN


func test_default_group_is_origin_only() -> void:
	var g: ResortGroup = ResortGroup.from_dict({})
	check(g.open == [ResortGroup.ORIGIN], "groupe neuf : la seule station d'origine")
	check(g.display_name(ResortGroup.ORIGIN) == "Val d'Altitude", "nom par défaut")
	check(g.treasury == 0 and g.last_played == ResortGroup.ORIGIN, "trésorerie vide, dernière station = origine")
	check(ResortGroup.ORDER.size() == 4, "4 sites : origine + 3 nouveaux")


func test_open_conditions_and_treasury() -> void:
	var g: ResortGroup = ResortGroup.new()
	check(not g.can_open("alpage"), "palier insuffisant : refusé")
	g.note_station(ResortGroup.ORIGIN, 2, 200000, 40)
	check(g.open_block_reason("alpage").begins_with("Trésorerie"), "palier atteint, trésorerie vide : " + g.open_block_reason("alpage"))
	check(g.deposit(ResortGroup.ORIGIN, 300000, 200000) == 0, "virement plus grand que le solde : refusé")
	check(g.deposit(ResortGroup.ORIGIN, 100000, 200000) == 100000 and g.treasury == 100000, "virement station → groupe")
	check(g.open_site("alpage") and g.is_open("alpage"), "ouverture")
	check(g.treasury == 100000 - int(ResortGroup.SITES["alpage"]["price"]), "prix prélevé sur le groupe")
	check(not g.open_site("alpage"), "pas deux fois")
	check(not g.can_open("haute_altitude"), "haute altitude : 4 étoiles demandées")
	check(g.withdraw("alpage", 5000) == 5000 and g.treasury == 5000, "virement groupe → station")
	check(g.withdraw("alpage", 999999) == 0, "retrait au-delà de la trésorerie : refusé")
	g.record_day(ResortGroup.ORIGIN, 1200)
	g.record_day("alpage", 3000)
	check(g.ranking() == (["alpage", "origin"] as Array[String]), "classement par revenus cumulés")
	check(g.rename(ResortGroup.ORIGIN, "  Les Arolles  ") and g.display_name(ResortGroup.ORIGIN) == "Les Arolles", "renommage")
	var g2: ResortGroup = ResortGroup.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())) as Dictionary)
	check(g2.open == g.open and g2.treasury == g.treasury and g2.display_name(ResortGroup.ORIGIN) == "Les Arolles",
		"aller-retour JSON")
	check(int(g2.revenue["alpage"]) == 3000 and g2.station_tier(ResortGroup.ORIGIN) == 2, "revenus et notes conservés")


func test_site_paths_are_separate() -> void:
	check(GameSession.site_path(ResortGroup.ORIGIN) == SaveGame.PATH, "l'origine reste user://save.json")
	var keys: Dictionary = {SaveGame.web_key(SaveGame.PATH): true, SaveGame.web_key(GameSession.group_path()): true}
	for sid: String in ResortGroup.ORDER:
		if sid == ResortGroup.ORIGIN:
			continue
		var p: String = GameSession.site_path(sid)
		check(p != SaveGame.PATH and not keys.has(SaveGame.web_key(p)), "emplacement et clé web distincts : " + p)
		keys[SaveGame.web_key(p)] = true
	GameSession.mode = GameSession.CAREER
	GameSession.site_id = "alpage"
	check(GameSession.current_save_path() == GameSession.site_path("alpage"), "carrière sur un autre site : son fichier")
	GameSession.site_id = ResortGroup.ORIGIN
	check(GameSession.current_save_path() == SaveGame.PATH, "origine : la carrière")


func test_career_never_overwritten_by_group() -> void:
	_use_test_dir()
	var career: String = GameSession.career_path()
	check(SaveGame.write({"money": 654321, "marker": "carriere"}, career), "carrière écrite")
	var before: String = FileAccess.get_file_as_string(career)
	check(GameSession.load_group().open == [ResortGroup.ORIGIN], "pas de group.json : la seule origine")
	var g: ResortGroup = GameSession.load_group()
	g.note_station(ResortGroup.ORIGIN, 10, 5000000, 90)
	g.deposit(ResortGroup.ORIGIN, 2000000, 5000000)
	for sid: String in ResortGroup.ORDER:
		if sid != ResortGroup.ORIGIN:
			check(g.open_site(sid), "ouverture " + sid)
			SaveGame.write({"money": 1, "site": sid}, GameSession.site_path(sid))
	g.last_played = "grand_domaine"
	check(GameSession.save_group(g), "groupe écrit")
	var g2: ResortGroup = GameSession.load_group()
	check(g2.open.size() == 4 and g2.last_played == "grand_domaine", "groupe relu")
	# Groupe perdu : une station dont le fichier existe reste dans le groupe.
	SaveGame.erase(GameSession.group_path())
	check(GameSession.load_group().is_open("alpage"), "groupe perdu : stations retrouvées par leur fichier")
	check(FileAccess.get_file_as_string(career) == before, "carrière identique octet pour octet")
	check(int(SaveGame.read(career).get("money", 0)) == 654321, "argent de la carrière intact")
	_restore()
