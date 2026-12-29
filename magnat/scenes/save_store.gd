class_name SaveStore
extends RefCounted
## Sauvegarde de la partie (jamais celle d'Altitude : nom de fichier et clé web propres à ce jeu).
## Bureau / téléphone : user://pierre_poudreuse.json (écrit à côté puis renommé).
## Web : en plus, copie dans localStorage (synchrone, survit à la fermeture de l'onglet) ; on lit la plus récente.

## Partie « Hameau » : fichier et clé à part (les deux parties ne s'écrasent jamais).
const PATH: String = "user://pierre_poudreuse.json"
const WEB_KEY: String = "pierre_poudreuse_save_v1"
const HAMEAU_PATH: String = "user://pp_hameau.json"
const HAMEAU_KEY: String = "pierre_poudreuse_hameau_v1"
## Copies de secours : « .bak » = la partie telle qu'elle était à la session précédente ;
## « .illisible » = une sauvegarde que le jeu n'a pas su relire, gardée telle quelle pour pouvoir la récupérer.
const BAK: String = ".bak"
const KEPT: String = ".illisible"

## Dossier d'écriture ; seuls les tests le changent.
static var dir: String = "user://"
static var _backed_up: Dictionary = {}


static func new_session() -> void:
	_backed_up.clear()


static func path_for(hameau: bool) -> String:
	return (HAMEAU_PATH if hameau else PATH).replace("user://", dir)


static func key_for(hameau: bool) -> String:
	return HAMEAU_KEY if hameau else WEB_KEY


static func enabled() -> bool:
	return OS.get_environment("MAGNAT_SAVE") != "off"


static func write(g: Game) -> void:
	if not enabled():
		return
	var hameau: bool = g.city != null
	var path: String = path_for(hameau)
	var d: Dictionary = g.to_dict()
	d["saved_at"] = Time.get_unix_time_from_system()
	var text: String = JSON.stringify(d)
	_backup_once(hameau)
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if _web():
		JavaScriptBridge.eval("try{localStorage.setItem(%s,%s)}catch(e){}" % [JSON.stringify(key_for(hameau)), JSON.stringify(_pack(text))], true)
		JavaScriptBridge.force_fs_sync()


static func _web() -> bool:
	return OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge")


## Première écriture de la session : met de côté la partie trouvée en arrivant, avant de la remplacer.
static func _backup_once(hameau: bool) -> void:
	if _backed_up.has(hameau):
		return
	_backed_up[hameau] = true
	var d: Dictionary = read(hameau)
	if not d.is_empty():
		_store(path_for(hameau) + BAK, key_for(hameau) + BAK, JSON.stringify(d))


static func _store(path: String, key: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
	if _web():
		JavaScriptBridge.eval("try{localStorage.setItem(%s,%s)}catch(e){}" % [JSON.stringify(key), JSON.stringify(_pack(text))], true)


static func _raw_web(key: String) -> String:
	if not _web():
		return ""
	var raw: Variant = JavaScriptBridge.eval("(function(){try{return localStorage.getItem(%s)||''}catch(e){return ''}})()" % JSON.stringify(key), true)
	return _unpack(String(raw)) if raw is String else ""


## Un groupe de plusieurs villages dépasse vite ce que le navigateur accepte de garder : au-delà de 300 000 signes, on compresse.
static func _pack(text: String) -> String:
	return text if text.length() < 300000 else "gz1:" + Marshalls.raw_to_base64(text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))


static func _unpack(text: String) -> String:
	if not text.begins_with("gz1:"):
		return text
	return Marshalls.base64_to_raw(text.substr(4)).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()


static func _parse(text: String) -> Dictionary:
	var js: JSON = JSON.new()
	if text == "" or js.parse(text) != OK or not js.data is Dictionary:
		return {}
	return js.data


## Partie prête à charger : la sauvegarde, sinon la copie de secours. Vide si rien n'est lisible.
## Une sauvegarde présente mais illisible est mise de côté : une nouvelle partie ne peut plus la détruire.
static func load_data(hameau: bool = false) -> Dictionary:
	if not enabled():
		return {}
	var main: Dictionary = read(hameau)
	if _playable(main, hameau):
		return main
	var path: String = path_for(hameau)
	var text: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	if text == "":
		text = _raw_web(key_for(hameau))
	if text != "":
		_store(path + KEPT, key_for(hameau) + KEPT, text)
	var file: String = path + BAK
	var bak: Dictionary = _parse(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else {}
	var web: Dictionary = _parse(_raw_web(key_for(hameau) + BAK))
	if float(web.get("saved_at", 0)) > float(bak.get("saved_at", 0)):
		bak = web
	if _playable(bak, hameau):
		return bak
	return {}


static func _playable(d: Dictionary, hameau: bool) -> bool:
	if d.is_empty():
		return false
	var g: Game = Game.new()
	return g.from_dict(d) and (g.city != null) == hameau


static func read(hameau: bool = false) -> Dictionary:
	if not enabled():
		return {}
	var path: String = path_for(hameau)
	var best: Dictionary = {}
	if FileAccess.file_exists(path):
		best = _parse(FileAccess.get_file_as_string(path))
	var web: Dictionary = _parse(_raw_web(key_for(hameau)))
	if not web.is_empty() and float(web.get("saved_at", 0)) >= float(best.get("saved_at", 0)):
		best = web
	return best


static func exists(hameau: bool = false) -> bool:
	return not read(hameau).is_empty()


static func erase(hameau: bool = false) -> void:
	for suffix: String in ["", BAK]:
		var path: String = path_for(hameau) + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if _web():
			JavaScriptBridge.eval("try{localStorage.removeItem(%s)}catch(e){}" % JSON.stringify(key_for(hameau) + suffix), true)


# ---- Points de sauvegarde choisis par le joueur -------------------------------------------------------

const SLOTS: int = 3


static func _slot(hameau: bool, i: int) -> Array[String]:
	return [path_for(hameau) + ".moment%d" % (i + 1), key_for(hameau) + ".moment%d" % (i + 1)]


static func _slot_data(hameau: bool, i: int) -> Dictionary:
	if not enabled():
		return {}
	var at: Array[String] = _slot(hameau, i)
	var d: Dictionary = _parse(FileAccess.get_file_as_string(at[0])) if FileAccess.file_exists(at[0]) else {}
	return d if not d.is_empty() else _parse(_raw_web(at[1]))


## Vide si l'emplacement est libre, sinon {label, worth}.
static func slot_info(hameau: bool, i: int) -> Dictionary:
	var d: Dictionary = _slot_data(hameau, i)
	return {} if d.is_empty() else {"label": String(d.get("slot_label", "Moment gardé")), "worth": int(d.get("slot_worth", 0))}


static func write_slot(g: Game, i: int) -> bool:
	if not enabled():
		return false
	var d: Dictionary = g.to_dict()
	d["slot_label"] = "%s · %s" % [g.city_name(), g.date_label()]
	d["slot_worth"] = g.group_worth() if g.city != null else g.net_worth()
	var at: Array[String] = _slot(g.city != null, i)
	_store(at[0], at[1], JSON.stringify(d))
	if _web():
		JavaScriptBridge.force_fs_sync()
	return not slot_info(g.city != null, i).is_empty()


## Remet un moment gardé à la place de la partie en cours, qui devient la copie de secours.
static func restore_slot(g: Game, i: int) -> bool:
	var hameau: bool = g.city != null
	var d: Dictionary = _slot_data(hameau, i)
	if not _playable(d, hameau):
		return false
	var now: Dictionary = g.to_dict()
	now["saved_at"] = Time.get_unix_time_from_system()
	_backed_up[hameau] = true
	_store(path_for(hameau) + BAK, key_for(hameau) + BAK, JSON.stringify(now))
	d["saved_at"] = Time.get_unix_time_from_system()
	_store(path_for(hameau), key_for(hameau), JSON.stringify(d))
	if _web():
		JavaScriptBridge.force_fs_sync()
	return true
