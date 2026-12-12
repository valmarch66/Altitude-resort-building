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


static func path_for(hameau: bool) -> String:
	return HAMEAU_PATH if hameau else PATH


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
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if _web():
		JavaScriptBridge.eval("try{localStorage.setItem(%s,%s)}catch(e){}" % [JSON.stringify(key_for(hameau)), JSON.stringify(text)], true)
		JavaScriptBridge.force_fs_sync()


static func _web() -> bool:
	return OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge")


static func read(hameau: bool = false) -> Dictionary:
	if not enabled():
		return {}
	var path: String = path_for(hameau)
	var best: Dictionary = {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			best = parsed
	if _web():
		var raw: Variant = JavaScriptBridge.eval("(function(){try{return localStorage.getItem(%s)||''}catch(e){return ''}})()" % JSON.stringify(key_for(hameau)), true)
		if raw is String and String(raw) != "":
			var p2: Variant = JSON.parse_string(String(raw))
			if p2 is Dictionary and float((p2 as Dictionary).get("saved_at", 0)) >= float(best.get("saved_at", 0)):
				best = p2
	return best


static func exists(hameau: bool = false) -> bool:
	return not read(hameau).is_empty()


static func erase(hameau: bool = false) -> void:
	var path: String = path_for(hameau)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if _web():
		JavaScriptBridge.eval("try{localStorage.removeItem(%s)}catch(e){}" % JSON.stringify(key_for(hameau)), true)
