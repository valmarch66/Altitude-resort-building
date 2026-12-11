class_name Progression
extends RefCounted
## Fil conducteur du joueur (simulation pure, aucun Node) : chaîne d'objectifs guidés (ObjectiveCatalog),
## récompenses versées une seule fois, déblocages et paliers. Les étoiles de la station sont le nombre de
## paliers terminés (tier(), 0 à 10) : 5 étoiles au plus, puis rangs 1 à 5 (ObjectiveCatalog.rank_of) ;
## c'est ce qu'affichent le HUD, la fiche Objectifs et le bilan.
## Clés d'état du domaine (paliers 6 à 10) : sectors_owned (secteurs achetés, Domain.owned_count),
## pistes_length_m (longueur cumulée des pistes desservies, m),
## zones_by_kind ({"snowpark": int, "stadium": int}, zones spéciales posées : SkiArea.special_zones).
##
## Utilisation : l'intégrateur construit un Dictionary d'état (voir ci-dessous) et appelle
## `evaluate(state)` régulièrement (ex. 2 fois par seconde, et après chaque construction / fin de journée).
## Tout objectif dont la condition est vraie se valide (une seule fois, dans l'ordre de la chaîne), même
## s'il n'est pas encore affiché parmi les actifs : un restaurant construit en avance compte tout de suite
## et débloque ce qu'il doit débloquer. Les objectifs actifs (affichés) restent dans l'ordre de la chaîne.
## La récompense n'est PAS versée ici : l'intégrateur l'ajoute à la trésorerie sur objective_completed.
##
## Dictionary d'état attendu (toutes les clés sont facultatives ; absente = 0 / vide / false) :
##   lifts_by_kind        : Dictionary  {"tbar": int, "chair": int}      remontées construites, par type
##   pistes_by_color      : Dictionary  {"green","blue","red","black": int}  pistes construites (reliées ou non)
##   linked_by_color      : Dictionary  {"green","blue","red","black": int}  pistes desservies par une remontée
##   linked_pistes        : int         nombre total de pistes reliées (sinon somme de linked_by_color)
##   buildings_by_type    : Dictionary  {type_id BuildingCatalog: int}   ex. {"tickets": 1, "hotel": 2}
##   max_building_level   : int         niveau le plus haut parmi les bâtiments (1..3)
##   visitors_today       : int         visiteurs de la journée en cours (ResortSim.visitors_today())
##   money                : int         trésorerie
##   satisfaction         : int         0..100 (satisfaction en cours ; information)
##   last_day_visitors    : int         visiteurs de la dernière journée terminée (bilan)
##   last_day_satisfaction: int         satisfaction de la dernière journée terminée (bilan)
##   day                  : int         jour en cours
##   days_completed       : int         journées terminées (bilans reçus)
##   profit_last_day      : int         bénéfice du dernier bilan (daily_report()["profit"])
##   ticket_price_changed : bool        le joueur a déjà modifié le prix du forfait
##   lifts_open           : bool        remontées ouvertes en ce moment (phase OPEN) avec au moins une remontée
## Records mémorisés par Progression (conservés en sauvegarde) : meilleure fréquentation d'une journée
## (best_visitors), remontées déjà ouvertes une fois (lifts_opened), prix déjà modifié, journées terminées,
## journées « contentes » (happy_days : paires [visiteurs, satisfaction] non dominées des journées terminées).

signal objective_started(obj: Dictionary)
signal objective_completed(obj: Dictionary, reward: int)
signal unlocked(feature: String)
## Un palier vient d'être franchi (tous ses objectifs remplis) : tier = 1..5.
signal tier_completed(tier: int)

const MAX_SECONDARY: int = 2
const SAVE_VERSION: int = 1

var _done: Dictionary = {}        ## id -> true
var _started: Dictionary = {}     ## id -> true (objective_started déjà émis)
var _unlocked: Dictionary = {}    ## feature -> true
var _records: Dictionary = {"best_visitors": 0, "lifts_opened": 0, "ticket_price_changed": 0, "days_completed": 0}
var _happy_days: Array[Vector2i] = []   ## (visiteurs, satisfaction) des journées terminées, non dominées
var _last_day_recorded: int = 0
var _state: Dictionary = {}       ## dernier état reçu (pour les barres de progression)
var _total_rewards: int = 0


# --- Évaluation ---------------------------------------------------------------------------------

## Met à jour les records, valide (dans l'ordre de la chaîne) tout objectif rempli, actif ou non,
## puis annonce les nouveaux objectifs actifs. Renvoie les objectifs validés pendant cet appel.
func evaluate(state: Dictionary) -> Array[Dictionary]:
	_state = state.duplicate(true)
	_update_records(state)
	var completed: Array[Dictionary] = []
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		if _done.has(String(o["id"])):
			continue
		if metric_value(String(o["metric"]), state) >= int(o["target"]):
			_complete(o)
			completed.append(o)
	_emit_started()
	return completed


func _update_records(state: Dictionary) -> void:
	_records["best_visitors"] = maxi(int(_records["best_visitors"]), int(state.get("visitors_today", 0)))
	if bool(state.get("lifts_open", false)):
		_records["lifts_opened"] = 1
	if bool(state.get("ticket_price_changed", false)):
		_records["ticket_price_changed"] = 1
	_records["days_completed"] = maxi(int(_records["days_completed"]), int(state.get("days_completed", 0)))
	var dc: int = int(state.get("days_completed", 0))
	if dc > _last_day_recorded and state.has("last_day_visitors"):
		_last_day_recorded = dc
		add_happy_day(int(state["last_day_visitors"]), int(state.get("last_day_satisfaction", 0)))


## Mémorise une journée terminée (visiteurs, satisfaction) ; seules les journées non dominées restent.
func add_happy_day(visitors: int, satisfaction: int) -> void:
	var d: Vector2i = Vector2i(maxi(visitors, 0), clampi(satisfaction, 0, 100))
	for h: Vector2i in _happy_days:
		if h.x >= d.x and h.y >= d.y:
			return
	var kept: Array[Vector2i] = [d]
	for h: Vector2i in _happy_days:
		if not (d.x >= h.x and d.y >= h.y):
			kept.append(h)
	_happy_days = kept


## Meilleure satisfaction d'une journée terminée avec au moins min_visitors visiteurs (-1 : aucune).
func best_happy_day(min_visitors: int) -> int:
	var best: int = -1
	for h: Vector2i in _happy_days:
		if h.x >= min_visitors:
			best = maxi(best, h.y)
	return best


func _complete(o: Dictionary) -> void:
	var id: String = String(o["id"])
	if _done.has(id):
		return
	var tier_before: int = tier()
	_done[id] = true
	_started[id] = true
	var reward: int = int(o["reward"])
	_total_rewards += reward
	objective_completed.emit(o.duplicate(true), reward)
	for f: Variant in o["unlocks"]:
		var feature: String = String(f)
		if not _unlocked.has(feature):
			_unlocked[feature] = true
			unlocked.emit(feature)
	var t: int = tier()
	if t > tier_before:
		tier_completed.emit(t)


func _emit_started() -> void:
	for o: Dictionary in active_objectives():
		var id: String = String(o["id"])
		if not _started.has(id):
			_started[id] = true
			objective_started.emit(o.duplicate(true))


## Valeur d'une grandeur pour un état donné (records compris). Grandeurs :
##   lifts.tbar | lifts.chair | lifts.total, linked.<couleur> | linked.total | linked.colors (couleurs
##   différentes reliées), pistes.<couleur> | pistes.total, « a|b » (plusieurs façons de réussir : la meilleure),
##   buildings.<type>, max_building_level, best_visitors, visitors_today, money, satisfaction,
##   day, days_completed, profit_last_day, ticket_price_changed (0/1), lifts_opened (0/1),
##   happy_day.<N> (meilleure satisfaction d'une journée terminée d'au moins N visiteurs ; -1 sinon).
func metric_value(metric: String, state: Dictionary) -> int:
	if metric.contains("|"):
		# Plusieurs façons de réussir : la meilleure compte.
		var best: int = -2147483648
		for alt: String in metric.split("|", false):
			best = maxi(best, metric_value(alt, state))
		return best
	var parts: PackedStringArray = metric.split(".", true, 1)
	var head: String = parts[0]
	var sub: String = parts[1] if parts.size() > 1 else ""
	match head:
		"lifts":
			return _sub_count(state.get("lifts_by_kind", {}), sub)
		"pistes":
			return _sub_count(state.get("pistes_by_color", {}), sub)
		"linked":
			if sub == "total" and state.has("linked_pistes"):
				return int(state["linked_pistes"])
			if sub == "colors":
				return _colors_count(state.get("linked_by_color", {}))
			return _sub_count(state.get("linked_by_color", {}), sub)
		"buildings":
			return _sub_count(state.get("buildings_by_type", {}), sub)
		"tickets_ready":
			# Étape 14 : billetterie comptée seulement après l'accueil du tutoriel (« welcomed », vrai si absent),
			# pour que l'objectif ne tombe pas dès 08:00 d'une nouvelle carrière.
			return _sub_count(state.get("buildings_by_type", {}), "tickets") if bool(state.get("welcomed", true)) else 0
		"zones":
			return _sub_count(state.get("zones_by_kind", {}), sub)
		"best_visitors":
			return maxi(int(_records["best_visitors"]), int(state.get("visitors_today", 0)))
		"lifts_opened":
			return 1 if int(_records["lifts_opened"]) > 0 or bool(state.get("lifts_open", false)) else 0
		"ticket_price_changed":
			return 1 if int(_records["ticket_price_changed"]) > 0 or bool(state.get("ticket_price_changed", false)) else 0
		"days_completed":
			return maxi(int(_records["days_completed"]), int(state.get("days_completed", 0)))
		"happy_day":
			return best_happy_day(int(sub))
		"profit_last_day":
			# Pas de bilan encore : aucune journée rentable (évite qu'un 0 valide un seuil ≤ 0).
			return int(state["profit_last_day"]) if state.has("profit_last_day") else -2147483648
	var v: Variant = state.get(head, 0)
	if v is bool:
		return 1 if v else 0
	return int(v) if (v is int or v is float) else 0


## Nombre de couleurs différentes présentes (au moins une piste).
static func _colors_count(v: Variant) -> int:
	if not v is Dictionary:
		return 0
	var n: int = 0
	for k: Variant in (v as Dictionary):
		if int((v as Dictionary)[k]) > 0:
			n += 1
	return n


static func _sub_count(v: Variant, sub: String) -> int:
	if not v is Dictionary:
		return 0
	var d: Dictionary = v
	if sub == "total" or sub == "":
		var n: int = 0
		for k: Variant in d:
			n += int(d[k])
		return n
	return int(d.get(sub, 0))


# --- Lecture ------------------------------------------------------------------------------------

## Objectif principal en cours ({} quand toute la chaîne est terminée).
func current() -> Dictionary:
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		if not _done.has(String(o["id"])) and not ObjectiveCatalog.is_optional(o):
			return o.duplicate(true)
	return {}


## Objectifs actifs : le principal puis au plus 2 secondaires, qui avancent en parallèle : le suivant du
## palier en cours, puis les bonus (« optional ») des paliers atteints pas encore remplis, puis les autres
## objectifs du palier. Le dernier objectif obligatoire d'un palier n'est proposé qu'en principal.
func active_objectives() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var main: Dictionary = current()
	if main.is_empty():
		return out
	out.append(main)
	var t: int = int(main["tier"])
	var start: int = ObjectiveCatalog.index_of(String(main["id"])) + 1
	var required: Array[Dictionary] = []
	var bonus: Array[Dictionary] = []
	for i: int in ObjectiveCatalog.CHAIN.size():
		var o: Dictionary = ObjectiveCatalog.CHAIN[i]
		if _done.has(String(o["id"])) or int(o["tier"]) > t:
			continue
		if ObjectiveCatalog.is_optional(o):
			bonus.append(o)
		elif i >= start and int(o["tier"]) == t and not _is_tier_finale(i):
			required.append(o)
	var order: Array[Dictionary] = []
	if not required.is_empty():
		order.append(required.pop_front())
	order.append_array(bonus)
	order.append_array(required)
	for o2: Dictionary in order:
		if out.size() > MAX_SECONDARY:
			break
		out.append(o2.duplicate(true))
	return out


## Dernier objectif obligatoire de son palier.
func _is_tier_finale(index: int) -> bool:
	var t: int = int(ObjectiveCatalog.CHAIN[index]["tier"])
	if ObjectiveCatalog.is_optional(ObjectiveCatalog.CHAIN[index]):
		return false
	for j: int in range(index + 1, ObjectiveCatalog.CHAIN.size()):
		var o: Dictionary = ObjectiveCatalog.CHAIN[j]
		if int(o["tier"]) != t:
			break
		if not ObjectiveCatalog.is_optional(o):
			return false
	return true


func is_done(id: String) -> bool:
	return _done.has(id)


func done_count() -> int:
	return _done.size()


func total_count() -> int:
	return ObjectiveCatalog.CHAIN.size()


func is_finished() -> bool:
	return current().is_empty()


## Faux seulement pour une fonctionnalité verrouillable (ObjectiveCatalog.LOCKABLE) pas encore débloquée.
func is_unlocked(feature: String) -> bool:
	return not ObjectiveCatalog.LOCKABLE.has(feature) or _unlocked.has(feature)


## Scénarios et bac à sable (lot J) : toutes les fonctionnalités ouvertes d'emblée, sans signal ni récompense.
func unlock_all() -> void:
	for f: Variant in ObjectiveCatalog.LOCKABLE:
		_unlocked[String(f)] = true


func unlocked_features() -> Array[String]:
	var out: Array[String] = []
	for f: Variant in _unlocked:
		out.append(String(f))
	return out


## Paliers terminés (0..5) : c'est le nombre d'étoiles « de progression » affiché au joueur.
func tier() -> int:
	var t: int = 0
	for n: int in range(1, ObjectiveCatalog.tier_count() + 1):
		if tier_done(n):
			t = n
		else:
			break
	return t


func tier_done(n: int) -> bool:
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		if int(o["tier"]) == n and not ObjectiveCatalog.is_optional(o) and not _done.has(String(o["id"])):
			return false
	return true


## Palier en cours (1..5 ; 5 quand tout est fini).
func current_tier() -> int:
	return mini(tier() + 1, ObjectiveCatalog.tier_count())


## Avancement du palier en cours : Vector2i(objectifs remplis, objectifs du palier).
func tier_progress(n: int = -1) -> Vector2i:
	var t: int = current_tier() if n < 0 else n
	var done: int = 0
	var total: int = 0
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		if int(o["tier"]) == t and not ObjectiveCatalog.is_optional(o):
			total += 1
			if _done.has(String(o["id"])):
				done += 1
	return Vector2i(done, total)


## Avancement d'un objectif d'après le dernier état reçu : Vector2i(valeur bornée, cible).
func progress_of(id: String) -> Vector2i:
	var o: Dictionary = ObjectiveCatalog.find(id)
	if o.is_empty():
		return Vector2i.ZERO
	var target: int = int(o["target"])
	if _done.has(id):
		return Vector2i(target, target)
	var v: int = metric_value(String(o["metric"]), _state)
	return Vector2i(clampi(v, 0, target), target)


## 0..1
func progress_ratio(id: String) -> float:
	var p: Vector2i = progress_of(id)
	return 0.0 if p.y <= 0 else float(p.x) / float(p.y)


## Texte court de l'objectif principal, pour Hud.set_objective_hint ("" quand tout est fini).
func hint_text() -> String:
	var o: Dictionary = current()
	if o.is_empty():
		return ""
	var p: Vector2i = progress_of(String(o["id"]))
	var txt: String = String(o["desc"])
	var metric: String = String(o["metric"])
	if metric.begins_with("happy_day."):
		var best: int = metric_value(metric, _state)
		if best >= 0:
			txt += " (record : %d %%)" % best
	elif p.y > 1 and metric != "profit_last_day":
		txt += " (%d/%d)" % [p.x, p.y]
	return txt


## Ce qu'une piste en cours de tracé apporterait aux objectifs actifs (barre de construction).
## difficulty : Piste.Difficulty prévue ; linked : la piste part du sommet d'une remontée.
## Renvoie {} si aucun objectif actif ne porte sur les pistes, sinon {"ok": bool, "text": String, "id": String}.
func piste_feedback(difficulty: int, linked: bool) -> Dictionary:
	var names: Array[String] = ["green", "blue", "red", "black"]
	var color: String = names[clampi(difficulty, 0, 3)]
	var have: Dictionary = _state.get("linked_by_color", {}) if _state.get("linked_by_color", {}) is Dictionary else {}
	var miss: Dictionary = {}   # premier objectif de couleur non rempli par cette piste
	for o: Dictionary in active_objectives():
		var metric: String = String(o["metric"])
		if not metric.contains("linked."):
			continue
		var wanted: Array[int] = []
		var fits: bool = false
		for alt: String in metric.split("|", false):
			var sub: String = alt.trim_prefix("linked.")
			if sub == "total":
				fits = true
			elif sub == "colors":
				fits = int(have.get(color, 0)) <= 0
				if not fits and miss.is_empty():
					miss = {"id": String(o["id"]), "text": "Tu as déjà une %s : essaie une autre couleur pour « %s »." % [Piste.difficulty_name(difficulty).to_lower(), String(o["title"])]}
			elif names.has(sub):
				wanted.append(names.find(sub))
				if sub == color:
					fits = true
		if fits:
			if not linked:
				return {"ok": false, "id": String(o["id"]),
					"text": "Pars du sommet d'une remontée pour que la piste compte pour « %s »." % String(o["title"])}
			return {"ok": true, "id": String(o["id"]), "text": "Remplit l'objectif « %s »" % String(o["title"])}
		if not wanted.is_empty() and miss.is_empty():
			miss = {"id": String(o["id"]), "text": _color_advice(difficulty, wanted)}
	if miss.is_empty():
		return {}
	miss["ok"] = false
	return miss


static func _color_advice(difficulty: int, wanted: Array[int]) -> String:
	var lo: int = int(wanted.min())
	var hi: int = int(wanted.max())
	var target: String = Piste.difficulty_name(lo if difficulty > hi else hi).to_lower()
	if difficulty > hi:
		return "Trop raide pour une %s : passe par une pente plus douce, en lacets." % target
	return "Trop douce pour une %s : descends plus droit dans la pente." % target


## Titre court de l'objectif principal avec son avancement, pour la pastille repliée du HUD.
func hint_title() -> String:
	var o: Dictionary = current()
	if o.is_empty():
		return ""
	var txt: String = String(o["title"])
	var metric: String = String(o["metric"])
	var p: Vector2i = progress_of(String(o["id"]))
	if metric.begins_with("happy_day."):
		var best: int = metric_value(metric, _state)
		if best >= 0:
			txt += " · record %d %%" % best
	elif p.y > 1 and metric != "profit_last_day":
		txt += " · %d/%d" % [p.x, p.y]
	return txt


func total_rewards() -> int:
	return _total_rewards


func records() -> Dictionary:
	return _records.duplicate()


# --- Sauvegarde ---------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var done: Array[String] = []
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		if _done.has(String(o["id"])):
			done.append(String(o["id"]))
	return {"version": SAVE_VERSION, "done": done, "unlocked": unlocked_features(),
		"records": _records.duplicate(), "total_rewards": _total_rewards,
		"happy_days": happy_days_array(), "last_day_recorded": _last_day_recorded}


func happy_days_array() -> Array:
	var out: Array = []
	for h: Vector2i in _happy_days:
		out.append([h.x, h.y])
	return out


## Recharge sans émettre de signal (ni récompense). Les déblocages sont recalculés à partir des
## objectifs remplis, pour rester cohérents même si la chaîne a changé entre deux versions.
func load_dict(d: Dictionary) -> void:
	_done.clear()
	_started.clear()
	_unlocked.clear()
	for id: Variant in d.get("done", []):
		var o: Dictionary = ObjectiveCatalog.find(String(id))
		if o.is_empty():
			continue
		_done[String(id)] = true
		_started[String(id)] = true
		for f: Variant in o["unlocks"]:
			_unlocked[String(f)] = true
	for f: Variant in d.get("unlocked", []):
		if ObjectiveCatalog.LOCKABLE.has(String(f)):
			_unlocked[String(f)] = true
	var r: Dictionary = d.get("records", {})
	for k: String in _records:
		_records[k] = int(r.get(k, 0))
	_total_rewards = int(d.get("total_rewards", 0))
	_happy_days.clear()
	for h: Variant in d.get("happy_days", []):
		if h is Array and (h as Array).size() >= 2:
			add_happy_day(int(h[0]), int(h[1]))
	_last_day_recorded = int(d.get("last_day_recorded", _records["days_completed"]))
	# Les objectifs actifs au moment de la sauvegarde ont déjà été annoncés.
	for o: Dictionary in active_objectives():
		_started[String(o["id"])] = true
