class_name SaveGame
extends RefCounted
## Lecture / écriture de la sauvegarde de partie (user://save.json), indépendante de la scène.
##
## Format : {"format": "altitude-save", "version": VERSION, "saved_at": secondes Unix, ...données}
## (le contenu est assemblé par Main.save_data() : ski_area, village, resort, progression, journées…).
## Écriture atomique : fichier temporaire puis renommage, pour ne jamais laisser une sauvegarde à moitié
## écrite. Sur le web, user:// vit dans IndexedDB : on force la synchronisation après chaque écriture
## (JavaScriptBridge.force_fs_sync), sans attendre la boucle du moteur (onglet masqué = boucle gelée).
## Une sauvegarde d'une version plus récente que le jeu n'est pas chargée (et pas écrasée par read()).

const PATH: String = "user://save.json"
const FORMAT: String = "altitude-save"
const VERSION: int = 1


## Assemble l'état complet d'une partie (compatible JSON). `extra` : compteurs de la scène
## (days_completed, ticket_price_changed, last_report…), recopiés tels quels.
static func capture(area: SkiArea, village: Village, sim: ResortSim, prog: Progression, extra: Dictionary = {}) -> Dictionary:
	var d: Dictionary = extra.duplicate(true)
	d["ski_area"] = area.to_dict()
	d["village"] = village.to_dict()
	d["resort"] = sim.to_dict()
	d["progression"] = prog.to_dict() if prog != null else {}
	return d


## Recharge le monde (village, domaine, puis station : la station lit le domaine) ; prog peut être null
## (chargé plus tard). Les vues se recréent par les signaux building_added / piste_added / lift_added.
static func restore_world(d: Dictionary, area: SkiArea, village: Village, sim: ResortSim) -> void:
	village.load_dict(_dict(d, "village"))
	area.load_dict(_dict(d, "ski_area"))
	sim.load_dict(_dict(d, "resort"))


static func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	return v if v is Dictionary else {}


## Écrit `data` (Dictionary compatible JSON). Renvoie true si le fichier est en place.
static func write(data: Dictionary, path: String = PATH) -> bool:
	var doc: Dictionary = data.duplicate()
	doc["format"] = FORMAT
	doc["version"] = VERSION
	doc["saved_at"] = int(Time.get_unix_time_from_system())
	var text: String = JSON.stringify(doc, "", false, true)
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Sauvegarde impossible (%s) : %s" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(text)
	f.flush()
	f.close()
	var err: Error = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		# Certains systèmes de fichiers refusent d'écraser par renommage : on retente après suppression.
		DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		push_warning("Sauvegarde : renommage impossible (%s)" % error_string(err))
		return false
	_sync_web()
	return true


## Sauvegarde lue ({} si absente, illisible, d'un autre format ou d'une version plus récente).
static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var json: JSON = JSON.new()
	var parsed: Variant = json.data if json.parse(text) == OK else null
	if not parsed is Dictionary:
		print("Sauvegarde illisible : ignorée (%s)" % path)
		return {}
	var d: Dictionary = parsed
	if String(d.get("format", "")) != FORMAT:
		return {}
	if int(d.get("version", 0)) > VERSION:
		print("Sauvegarde d'une version plus récente (%d) : ignorée" % int(d.get("version", 0)))
		return {}
	return d


static func exists(path: String = PATH) -> bool:
	return FileAccess.file_exists(path)


static func erase(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	_sync_web()


## Le stockage user:// survit-il à la fermeture ? (faux sur le web si IndexedDB est indisponible,
## ex. navigation privée de certains navigateurs).
static func is_persistent() -> bool:
	return OS.is_userfs_persistent()


static func _sync_web() -> void:
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		JavaScriptBridge.force_fs_sync()
