extends RefCounted
## Sauvegardes : copie de secours et mise à l'abri d'un fichier illisible. Écrit dans un dossier d'essai, jamais dans les vraies parties.

const DIR: String = "user://essai_sauvegarde/"

var runner: Object


func check(cond: bool, msg: String) -> void:
	runner.call("check", cond, msg)


func _begin() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	SaveStore.dir = DIR
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + f))
	SaveStore.new_session()


func _end() -> void:
	SaveStore.dir = "user://"
	SaveStore.new_session()


func _put(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _hameau(cash: int) -> Game:
	City.relief = Terrain.height
	var g: Game = Game.new()
	g.new_hameau(11)
	g.cash = cash
	return g


func test_backup_keeps_previous_session() -> void:
	_begin()
	SaveStore.write(_hameau(111000))
	SaveStore.new_session()
	SaveStore.write(_hameau(222000))
	SaveStore.write(_hameau(333000))
	check(int(SaveStore.load_data(true).get("cash", 0)) == 333000, "la partie courante est la dernière écrite")
	_put(SaveStore.path_for(true), "")
	check(int(SaveStore.load_data(true).get("cash", 0)) == 111000, "fichier vidé : on repart de la session précédente")
	_end()


func test_unreadable_save_is_never_lost() -> void:
	_begin()
	_put(SaveStore.path_for(true), "{\"lots\": [tronqué")
	check(SaveStore.load_data(true).is_empty(), "un fichier abîmé sans copie ne se charge pas")
	SaveStore.write(_hameau(50000))
	var kept: String = SaveStore.path_for(true) + SaveStore.KEPT
	check(FileAccess.file_exists(kept) and FileAccess.get_file_as_string(kept).contains("tronqué"), "le fichier abîmé reste disponible après une nouvelle partie")
	check(int(SaveStore.load_data(true).get("cash", 0)) == 50000, "la nouvelle partie se recharge")
	_end()


func test_two_games_stay_separate() -> void:
	_begin()
	var v: Game = Game.new()
	v.new_game()
	v.cash = 777000
	SaveStore.write(v)
	SaveStore.write(_hameau(88000))
	check(int(SaveStore.load_data(false).get("cash", 0)) == 777000, "Val Sorbier intact")
	check(int(SaveStore.load_data(true).get("cash", 0)) == 88000, "Hameau intact")
	_end()
