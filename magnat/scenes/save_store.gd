class_name SaveStore
extends RefCounted
## Sauvegarde de la partie (jamais celle d'Altitude : nom de fichier et clé web propres à ce jeu).
## Bureau / téléphone : user://pierre_poudreuse.json (écrit à côté puis renommé).
## Web : en plus, copie dans localStorage (synchrone, survit à la fermeture de l'onglet) ; on lit la plus récente.

const PATH: String = "user://pierre_poudreuse.json"
const WEB_KEY: String = "pierre_poudreuse_save_v1"


static func enabled() -> bool:
	return OS.get_environment("MAGNAT_SAVE") != "off"


static func write(g: Game) -> void:
	if not enabled():
		return
	var d: Dictionary = g.to_dict()
	d["saved_at"] = Time.get_unix_time_from_system()
	var text: String = JSON.stringify(d)
	var tmp: String = PATH + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PATH))
	if _web():
		JavaScriptBridge.eval("try{localStorage.setItem(%s,%s)}catch(e){}" % [JSON.stringify(WEB_KEY), JSON.stringify(text)], true)
		JavaScriptBridge.force_fs_sync()


static func _web() -> bool:
	return OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge")


static func read() -> Dictionary:
	if not enabled():
		return {}
	var best: Dictionary = {}
	if FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			best = parsed
	if _web():
		var raw: Variant = JavaScriptBridge.eval("(function(){try{return localStorage.getItem(%s)||''}catch(e){return ''}})()" % JSON.stringify(WEB_KEY), true)
		if raw is String and String(raw) != "":
			var p2: Variant = JSON.parse_string(String(raw))
			if p2 is Dictionary and float((p2 as Dictionary).get("saved_at", 0)) >= float(best.get("saved_at", 0)):
				best = p2
	return best


static func exists() -> bool:
	return not read().is_empty()


static func erase() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	if _web():
		JavaScriptBridge.eval("try{localStorage.removeItem(%s)}catch(e){}" % JSON.stringify(WEB_KEY), true)
