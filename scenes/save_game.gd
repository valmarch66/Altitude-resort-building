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
## Sauvegarde périodique : au plus une fois par heure de jeu et toutes les AUTOSAVE_MIN_REAL s réelles.
const AUTOSAVE_MIN_REAL: float = 20.0
## Base IndexedDB d'Emscripten (IDBFS) qui porte user:// sur le web, et sa version de schéma.
const WEB_IDB_NAME: String = "/userfs"
const WEB_IDB_VERSION: int = 21


## Cadence de la sauvegarde périodique (sans horloge réelle : on lui passe delta et l'heure de jeu).
## tick() dit quand tenter une écriture ; changed() évite de réécrire un état identique.
class Autosave:
	extends RefCounted
	var min_real: float = AUTOSAVE_MIN_REAL
	var _elapsed: float = 0.0
	var _hour: int = -1
	var _last_hash: int = 0

	## `game_hour` : heure de jeu absolue (jour × 24 + heure). Vrai = c'est le moment d'écrire.
	func tick(delta: float, game_hour: int) -> bool:
		_elapsed += delta
		if _hour < 0:
			_hour = game_hour
			return false
		if game_hour == _hour or _elapsed < min_real:
			return false
		_hour = game_hour
		_elapsed = 0.0
		return true

	## Vrai si `text` (état sérialisé) diffère de la dernière écriture notée par mark().
	func changed(text: String) -> bool:
		return text.hash() != _last_hash

	func mark(text: String) -> void:
		_last_hash = text.hash()
		_elapsed = 0.0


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
	return write_text(envelope(data), path)


## Texte JSON de la sauvegarde (enveloppe format / version / date).
static func envelope(data: Dictionary) -> String:
	var doc: Dictionary = data.duplicate()
	doc["format"] = FORMAT
	doc["version"] = VERSION
	doc["saved_at"] = int(Time.get_unix_time_from_system())
	return JSON.stringify(doc, "", false, true)


## Écrit le texte JSON déjà enveloppé (voir envelope()).
static func write_text(text: String, path: String = PATH) -> bool:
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
	web_idb_put(path, text)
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
	web_idb_delete(path)


## Le stockage user:// survit-il à la fermeture ? (faux sur le web si IndexedDB est indisponible,
## ex. navigation privée de certains navigateurs).
static func is_persistent() -> bool:
	return OS.is_userfs_persistent()


static func _sync_web() -> void:
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		JavaScriptBridge.force_fs_sync()


# --- Web : écriture directe dans IndexedDB -------------------------------------------------------
# force_fs_sync() ne fait que demander une synchronisation, exécutée par la boucle du moteur à l'image
# suivante : onglet masqué ou page qui se ferme = boucle gelée = rien n'arrive dans IndexedDB. On écrit
# donc aussi l'entrée nous-mêmes dans la base IDBFS (même clé, même forme que la synchro d'Emscripten :
# {timestamp: Date, mode, contents}), dans une transaction lancée tout de suite. La synchro suivante du
# moteur, qui reconcilie par date, retombe sur le même contenu.

const _WEB_JS: String = """
(function () {
	if (window.altitudeIdb) return;
	function open() {
		return new Promise(function (resolve, reject) {
			var req = indexedDB.open('%s', %d);
			req.onupgradeneeded = function (e) {
				var db = e.target.result;
				var st = db.objectStoreNames.contains('FILE_DATA') ? e.target.transaction.objectStore('FILE_DATA')
					: db.createObjectStore('FILE_DATA');
				if (!st.indexNames.contains('timestamp')) st.createIndex('timestamp', 'timestamp', {unique: false});
			};
			req.onsuccess = function () { resolve(req.result); };
			req.onerror = function () { reject(req.error); };
		});
	}
	function run(key, value) {
		window.altitudeIdb.pending += 1;
		return open().then(function (db) {
			return new Promise(function (resolve, reject) {
				var tx = db.transaction(['FILE_DATA'], 'readwrite');
				var st = tx.objectStore('FILE_DATA');
				if (value === null) st.delete(key); else st.put(value, key);
				tx.oncomplete = function () { db.close(); resolve(true); };
				tx.onerror = tx.onabort = function () { db.close(); reject(tx.error); };
			});
		}).catch(function (e) { console.warn('altitudeIdb', e); }).then(function () {
			window.altitudeIdb.pending -= 1;
		});
	}
	window.altitudeIdb = {
		pending: 0,
		put: function (key, text) {
			return run(key, {timestamp: new Date(), mode: 33206, contents: new TextEncoder().encode(text)});
		},
		del: function (key) { return run(key, null); }
	};
})();
"""


static func _web_ready() -> bool:
	if not OS.has_feature("web") or not ClassDB.class_exists("JavaScriptBridge") or not is_persistent():
		return false
	JavaScriptBridge.eval(_WEB_JS % [WEB_IDB_NAME, WEB_IDB_VERSION], true)
	return true


## Clé IDBFS d'un chemin user:// (ex. "/userfs/save.json").
static func web_key(path: String) -> String:
	return ProjectSettings.globalize_path(path)


static func web_idb_put(path: String, text: String) -> void:
	if _web_ready():
		JavaScriptBridge.eval("window.altitudeIdb.put(%s, %s)" % [JSON.stringify(web_key(path)), JSON.stringify(text)], true)


static func web_idb_delete(path: String) -> void:
	if _web_ready():
		JavaScriptBridge.eval("window.altitudeIdb.del(%s)" % JSON.stringify(web_key(path)), true)


## Écritures IndexedDB directes encore en cours (0 hors web).
static func web_idb_pending() -> int:
	if not OS.has_feature("web") or not ClassDB.class_exists("JavaScriptBridge"):
		return 0
	var v: Variant = JavaScriptBridge.eval("window.altitudeIdb ? window.altitudeIdb.pending : 0", true)
	return int(v) if v != null else 0
