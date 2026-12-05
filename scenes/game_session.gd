class_name GameSession
extends RefCounted
## Mode de jeu choisi à l'écran d'accueil (lot J) et emplacements de sauvegarde de chaque mode.
##
## RÈGLE ABSOLUE : la partie Carrière vit dans SaveGame.PATH (user://save.json), inchangé depuis la
## version 1 ; les scénarios et le bac à sable ont chacun leur fichier (user://scenario_<id>.json,
## user://sandbox.json). Sur le web, la copie localStorage et la clé IndexedDB dérivent du chemin
## (SaveGame.web_key / _mirror_key) : elles sont donc distinctes aussi, celle de la carrière inchangée.
## Rien ici n'efface la carrière : erase_mode_save() refuse le mode Carrière (seul main.new_game, après
## confirmation du joueur, efface la carrière).
##
## L'état est statique : il survit au rechargement de la scène principale (changement de mode).

const CAREER: String = "career"
const SCENARIO: String = "scenario"
const SANDBOX: String = "sandbox"
const SANDBOX_MONEY: int = 50000000

## Mode de la scène principale en cours ou à venir.
static var mode: String = CAREER
## Scénario joué (mode SCENARIO).
static var scenario_id: String = ""
## Afficher l'écran d'accueil au prochain démarrage de la scène (vrai au lancement du jeu).
static var show_title: bool = true
## Page de l'écran d'accueil à ouvrir ("home" ou "scenarios", après la fin d'un scénario).
static var title_page: String = "home"
## Dossier des emplacements (tests : un dossier temporaire).
static var base_dir: String = "user://"
## Fichier des médailles obtenues (meilleur résultat par scénario).
static var medals_file: String = "user://scenario_medals.cfg"
## Étape 10 (lot N) : site joué en mode Carrière ("origin" = la carrière d'origine, user://save.json).
static var site_id: String = ResortGroup.ORIGIN


static func career_path() -> String:
	return SaveGame.PATH if base_dir == "user://" else base_dir.path_join("save.json")


## Emplacement de sauvegarde d'un mode (et d'un scénario).
static func save_path_for(m: String, sid: String = "") -> String:
	match m:
		SCENARIO:
			return base_dir.path_join("scenario_%s.json" % sid.validate_filename())
		SANDBOX:
			return base_dir.path_join("sandbox.json")
		_:
			return career_path()


static func current_save_path() -> String:
	if mode == CAREER:
		return site_path(site_id)
	return save_path_for(mode, scenario_id)


# --- Groupe de stations (étape 10, lot N) -------------------------------------------------------------
# La station d'origine reste user://save.json (career_path) ; chaque autre site a son fichier
# (user://site_<id>.json, clé web distincte) ; le groupe vit dans user://group.json (facultatif).

## Emplacement de la station d'un site (l'origine = la carrière, inchangée).
static func site_path(sid: String) -> String:
	if sid == "" or sid == ResortGroup.ORIGIN:
		return career_path()
	return base_dir.path_join("site_%s.json" % sid.validate_filename())


static func group_path() -> String:
	return base_dir.path_join("group.json")


## Groupe enregistré ; absent ou illisible = un groupe avec la seule station d'origine.
static func load_group() -> ResortGroup:
	var d: Dictionary = SaveGame.read(group_path())
	var g: ResortGroup = ResortGroup.from_dict(d.get("group", {}) as Dictionary if d.get("group", {}) is Dictionary else {})
	# Un site dont le fichier existe compte comme ouvert (groupe perdu : jamais de station orpheline).
	for sid: String in ResortGroup.ORDER:
		if sid != ResortGroup.ORIGIN and not g.is_open(sid) and SaveGame.exists(site_path(sid)):
			g.open.append(sid)
	return g


static func save_group(g: ResortGroup) -> bool:
	return SaveGame.write({"group": g.to_dict()}, group_path())


## Relief du site joué : Heightfield.for_site (lot O) s'il existe, sinon le relief d'origine.
static func make_heightfield(world_seed: int) -> Heightfield:
	var sid: String = site_id if mode == CAREER else ResortGroup.ORIGIN
	var hs: Script = Heightfield as Script
	if hs.has_method("for_site"):
		var v: Variant = hs.call("for_site", sid)
		if v is Heightfield:
			return v as Heightfield
	# TODO(étape 10, lot O) : repli tant que Heightfield.for_site n'est pas fusionné (tous les sites = origine).
	return Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, world_seed)


## Efface l'emplacement d'un scénario ou du bac à sable (rejouer). Refuse la carrière : renvoie false.
static func erase_mode_save(m: String, sid: String = "") -> bool:
	var p: String = save_path_for(m, sid)
	if m == CAREER or p == career_path() or p == SaveGame.PATH:
		return false
	SaveGame.erase(p)
	return true


static func is_career() -> bool:
	return mode == CAREER


# --- Médailles --------------------------------------------------------------------------------------

static func best_medals(sid: String) -> int:
	var cf: ConfigFile = ConfigFile.new()
	if cf.load(medals_file) != OK:
		return 0
	return clampi(int(cf.get_value("medals", sid, 0)), 0, 3)


## Garde le meilleur résultat. Renvoie true si c'est un nouveau record.
static func record_medals(sid: String, medals: int) -> bool:
	var cf: ConfigFile = ConfigFile.new()
	cf.load(medals_file)
	var best: int = int(cf.get_value("medals", sid, 0))
	if medals <= best:
		return false
	cf.set_value("medals", sid, medals)
	cf.save(medals_file)
	SaveGame.web_idb_put(medals_file, FileAccess.get_file_as_string(medals_file))
	return true


## État d'un scénario pour l'écran de choix : {"saved": bool (partie en cours), "medals": int}.
static func scenario_card(sid: String) -> Dictionary:
	var d: Dictionary = SaveGame.read(save_path_for(SCENARIO, sid))
	var run: Dictionary = d.get("mode", {}) as Dictionary if d.get("mode", {}) is Dictionary else {}
	var saved: bool = not d.is_empty() and String((run.get("run", {}) as Dictionary).get("status", "running")) == "running"
	return {"saved": saved, "medals": best_medals(sid)}
