extends RefCounted
## Progression guidée : chaîne d'objectifs avancée par des états simulés, récompenses versées une seule
## fois, déblocages, paliers, sauvegarde ; panneaux (objectifs, bilan, bandeau, tutoriel) instanciés
## sans erreur et lisibles à 390×844 pt.

var runner: Object


## État de départ : village de départ (billetterie), rien d'autre.
func _base() -> Dictionary:
	return {
		"lifts_by_kind": {"tbar": 0, "chair": 0},
		"pistes_by_color": {"green": 0, "blue": 0, "red": 0, "black": 0},
		"linked_by_color": {"green": 0, "blue": 0, "red": 0, "black": 0},
		"buildings_by_type": {"tickets": 1, "parking": 1, "hotel": 2},
		"max_building_level": 1, "visitors_today": 0, "money": 12500, "satisfaction": 20,
		"day": 1, "days_completed": 0, "ticket_price_changed": false, "lifts_open": false,
	}


## Collecte des signaux.
class Log:
	var completed: Array[String] = []
	var rewards: int = 0
	var started: Array[String] = []
	var unlocks: Array[String] = []
	var tiers: Array[int] = []

	func attach(p: Progression) -> void:
		p.objective_completed.connect(func(o: Dictionary, r: int) -> void:
			completed.append(String(o["id"]))
			rewards += r)
		p.objective_started.connect(func(o: Dictionary) -> void: started.append(String(o["id"])))
		p.unlocked.connect(func(f: String) -> void: unlocks.append(f))
		p.tier_completed.connect(func(t: int) -> void: tiers.append(t))


func test_catalog_is_consistent() -> void:
	var ids: Dictionary = {}
	var last_tier: int = 1
	runner.check(ObjectiveCatalog.CHAIN.size() >= 15, "une quinzaine d'objectifs au moins")
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		var id: String = String(o["id"])
		runner.check(not ids.has(id), "id unique : " + id)
		ids[id] = true
		runner.check(int(o["tier"]) >= last_tier, "%s : paliers dans l'ordre" % id)
		last_tier = int(o["tier"])
		runner.check(String(o["title"]).length() <= 24, "%s : titre court" % id)
		runner.check(String(o["desc"]).length() > 20, "%s : consigne" % id)
		runner.check(int(o["reward"]) > 0, "%s : récompense" % id)
		for f: Variant in o["unlocks"]:
			runner.check(ObjectiveCatalog.LOCKABLE.has(String(f)), "%s : déblocage connu %s" % [id, f])
	# Plus aucun objectif « N étoiles » (les étoiles SONT les paliers) ; à partir du palier 2, chaque
	# palier se termine par « Skieurs contents » : seuils de satisfaction et de fréquentation croissants.
	var last_sat: int = 0
	var last_min: int = 0
	for o2: Dictionary in ObjectiveCatalog.CHAIN:
		runner.check(String(o2["metric"]) != "stars", "%s : pas d'objectif d'étoiles" % o2["id"])
	for t: int in range(2, ObjectiveCatalog.tier_count() + 1):
		var last: Dictionary = {}
		for o: Dictionary in ObjectiveCatalog.CHAIN:
			if int(o["tier"]) == t and not ObjectiveCatalog.is_optional(o):
				last = o
		var m: String = String(last["metric"])
		runner.check(m.begins_with("happy_day."), "palier %d : finit par une journée de skieurs contents (%s)" % [t, m])
		var mins: int = int(m.get_slice(".", 1))
		runner.check(int(last["target"]) > last_sat and mins > last_min, "palier %d : seuils croissants" % t)
		runner.check(String(last["desc"]).contains("%d %%" % int(last["target"])), "palier %d : seuil lisible dans la consigne" % t)
		last_sat = int(last["target"])
		last_min = mins


func test_first_steps_chain() -> void:
	var p: Progression = Progression.new()
	var log: Log = Log.new()
	log.attach(p)
	runner.check(String(p.current()["id"]) == "tickets_ready", "premier objectif : billetterie")
	runner.check(not p.is_unlocked("lift_chair"), "télésiège verrouillé au départ")
	runner.check(p.is_unlocked("lift_tbar") and p.is_unlocked("n_importe_quoi"), "le reste est libre")
	var s: Dictionary = _base()
	# Étape 14 : pendant l'accueil du tutoriel, la billetterie n'est pas encore « prête ».
	s["welcomed"] = false
	p.evaluate(s)
	runner.check(log.completed.is_empty(), "08:00, accueil en cours : rien de validé (%s)" % [log.completed])
	s["welcomed"] = true
	p.evaluate(s)
	runner.check(log.completed == ["tickets_ready"], "billetterie déjà là : validée tout de suite (%s)" % [log.completed])
	runner.check(String(p.current()["id"]) == "first_tbar", "puis le téléski")
	runner.check(p.active_objectives().size() == 3, "1 principal + 2 secondaires")
	runner.check(log.started.has("first_tbar") and log.started.has("first_piste"), "objectifs annoncés")
	runner.check(p.hint_text().contains("téléski"), "indice HUD : " + p.hint_text())
	# Le dernier objectif d'un palier n'est pas proposé en secondaire.
	for o: Dictionary in p.active_objectives():
		runner.check(String(o["id"]) != "first_day", "fin de palier : pas en secondaire")
	# Téléski construit.
	s["lifts_by_kind"] = {"tbar": 1, "chair": 0}
	p.evaluate(s)
	runner.check(p.is_done("first_tbar"), "téléski validé")
	runner.check(p.is_unlocked("lift_chair") and log.unlocks.has("lift_chair"), "télésiège débloqué")
	# Une piste verte reliée + remontées ouvertes.
	s["linked_by_color"] = {"green": 1}
	s["pistes_by_color"] = {"green": 1}
	s["lifts_open"] = true
	s["visitors_today"] = 20
	p.evaluate(s)
	runner.check(p.is_done("first_piste") and p.is_done("first_green") and p.is_done("open_day"), "piste verte (et bonus) et ouverture validées")
	runner.check(not p.is_done("visitors_50"), "50 skieurs pas encore")
	runner.check(p.progress_of("visitors_50") == Vector2i(20, 50), "progression 20/50 : %s" % p.progress_of("visitors_50"))
	# La fréquentation retombe la nuit mais le record reste.
	s["visitors_today"] = 55
	s["lifts_open"] = false
	p.evaluate(s)
	s["visitors_today"] = 0
	p.evaluate(s)
	runner.check(p.is_done("visitors_50"), "record de fréquentation retenu")
	runner.check(String(p.current()["id"]) == "first_day", "reste la première journée")
	runner.check(p.tier() == 0, "palier 1 pas encore fini : 0 étoile")
	s["days_completed"] = 1
	s["last_day_visitors"] = 55
	s["last_day_satisfaction"] = 52
	p.evaluate(s)
	runner.check(p.tier() == 1 and log.tiers == [1], "palier 1 franchi (%s)" % [log.tiers])
	runner.check(String(p.current()["id"]) == "restaurant", "palier 2 : restaurant")


func test_rewards_paid_once() -> void:
	var p: Progression = Progression.new()
	var log: Log = Log.new()
	log.attach(p)
	var s: Dictionary = _base()
	s["lifts_by_kind"] = {"tbar": 1}
	for i: int in 5:
		p.evaluate(s)
	var expected: int = int(ObjectiveCatalog.find("tickets_ready")["reward"]) + int(ObjectiveCatalog.find("first_tbar")["reward"])
	runner.check(log.rewards == expected, "récompenses une seule fois : %d attendu %d" % [log.rewards, expected])
	runner.check(log.completed.size() == 2, "deux objectifs")
	runner.check(p.total_rewards() == expected, "total des récompenses")
	# Démolir le téléski ne reprend rien et ne revalide rien.
	s["lifts_by_kind"] = {"tbar": 0}
	p.evaluate(s)
	s["lifts_by_kind"] = {"tbar": 1}
	p.evaluate(s)
	runner.check(log.completed.size() == 2, "pas de double validation")


func test_objectives_in_order_and_cascade() -> void:
	var p: Progression = Progression.new()
	var log: Log = Log.new()
	log.attach(p)
	# Un joueur avancé : tout est déjà construit → cascade dans l'ordre jusqu'au bout.
	var s: Dictionary = {
		"lifts_by_kind": {"tbar": 2, "chair": 1}, "linked_by_color": {"green": 2, "blue": 2, "red": 2, "black": 1},
		"buildings_by_type": {"tickets": 1, "restaurant": 1, "rental": 1, "school": 1}, "max_building_level": 3,
		"visitors_today": 2600, "days_completed": 3, "profit_last_day": 21000,
		"last_day_visitors": 2600, "last_day_satisfaction": 92,
		"ticket_price_changed": true, "lifts_open": true, "money": 200000,
		"lifts_total": 8, "sectors_owned": 3, "pistes_length_m": 31000, "linked_pistes": 25,
		"zones_by_kind": {"snowpark": 1, "stadium": 1},
	}
	s["lifts_by_kind"] = {"tbar": 4, "chair": 4}
	s["linked_by_color"] = {"green": 6, "blue": 8, "red": 8, "black": 3}
	var got: Array[Dictionary] = p.evaluate(s)
	runner.check(got.size() == ObjectiveCatalog.CHAIN.size(), "cascade complète : %d / %d" % [got.size(), ObjectiveCatalog.CHAIN.size()])
	for i: int in log.completed.size():
		runner.check(log.completed[i] == String(ObjectiveCatalog.CHAIN[i]["id"]), "ordre de la chaîne (%d)" % i)
	runner.check(p.is_finished() and p.current().is_empty() and p.hint_text() == "", "chaîne terminée")
	runner.check(p.tier() == 10 and log.tiers == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "10 paliers : %s" % [log.tiers])
	for f: String in ObjectiveCatalog.LOCKABLE:
		runner.check(p.is_unlocked(f), "débloqué : " + f)


func test_unlocks_follow_tiers() -> void:
	var p: Progression = Progression.new()
	var s: Dictionary = _base()
	s["lifts_by_kind"] = {"tbar": 1}
	s["linked_by_color"] = {"green": 1}
	s["lifts_open"] = true
	s["visitors_today"] = 60
	s["days_completed"] = 1
	s["last_day_visitors"] = 60
	s["last_day_satisfaction"] = 50
	p.evaluate(s)
	runner.check(p.tier() == 1, "palier 1")
	runner.check(p.is_unlocked("ticket_price"), "prix du forfait après la première journée")
	runner.check(not p.is_unlocked("building_level_2"), "niveau 2 pas encore")
	runner.check(not p.is_unlocked("building_level_3"), "niveau 3 verrouillé avant les skieurs contents")
	s["buildings_by_type"] = {"tickets": 1, "restaurant": 1}
	p.evaluate(s)
	runner.check(p.is_unlocked("building_level_2"), "niveau 2 avec le restaurant")
	s["linked_by_color"] = {"green": 1, "blue": 1}
	s["ticket_price_changed"] = true
	s["visitors_today"] = 150
	p.evaluate(s)
	runner.check(p.tier() == 1, "palier 2 : il manque une journée de skieurs contents")
	# Journée bien fréquentée mais satisfaction trop basse : ne compte pas.
	s["days_completed"] = 2
	s["last_day_visitors"] = 150
	s["last_day_satisfaction"] = 55
	p.evaluate(s)
	runner.check(not p.is_done("happy_60") and p.progress_of("happy_60") == Vector2i(55, 60), "55 %% : pas encore (%s)" % p.progress_of("happy_60"))
	runner.check(p.hint_text().contains("55 %"), "indice : record de satisfaction (%s)" % p.hint_text())
	# Même journée rejouée par l'évaluation suivante : pas de double enregistrement ; nouvelle journée contente.
	s["days_completed"] = 3
	s["last_day_visitors"] = 90
	s["last_day_satisfaction"] = 64
	p.evaluate(s)
	runner.check(p.tier() == 2, "palier 2 (%d)" % p.tier())
	runner.check(p.is_unlocked("building_level_3") and p.is_unlocked("building_school"), "niveau 3 et école avec les skieurs contents")


## Une journée à 0 visiteur (ou trop peu) ne valide jamais un objectif de satisfaction.
func test_happy_day_needs_visitors() -> void:
	var p: Progression = Progression.new()
	runner.check(p.metric_value("happy_day.80", {}) == -1, "aucune journée : -1")
	p.add_happy_day(0, 100)
	p.add_happy_day(79, 95)
	runner.check(p.best_happy_day(80) == -1, "journées trop peu fréquentées ignorées")
	p.add_happy_day(120, 61)
	p.add_happy_day(100, 58)   # dominée : oubliée
	runner.check(p.best_happy_day(80) == 61 and p.best_happy_day(150) == -1, "meilleure journée par seuil")
	runner.check(p.happy_days_array().size() == 3, "paires non dominées seulement (%s)" % [p.happy_days_array()])


## I7 : un objectif dont la condition est déjà vraie se valide même s'il n'est pas encore affiché,
## une seule fois, et lève son déblocage ; les objectifs affichés restent dans l'ordre.
func test_objective_done_before_active() -> void:
	var p: Progression = Progression.new()
	var log: Log = Log.new()
	log.attach(p)
	var s: Dictionary = _base()
	s["buildings_by_type"] = {"tickets": 1, "restaurant": 1}
	p.evaluate(s)
	runner.check(p.is_done("restaurant") and p.is_unlocked("building_level_2"), "restaurant construit en avance : validé et niveau 2 débloqué")
	runner.check(log.completed == ["tickets_ready", "restaurant"], "ordre de la chaîne (%s)" % [log.completed])
	runner.check(String(p.current()["id"]) == "first_tbar", "l'objectif principal reste le téléski")
	for o: Dictionary in p.active_objectives():
		runner.check(String(o["id"]) != "restaurant", "objectif rempli : plus affiché")
	p.evaluate(s)
	runner.check(log.completed.size() == 2 and log.rewards == 500 + 3000, "payé une seule fois (%d)" % log.rewards)
	runner.check(p.tier() == 0, "palier 1 pas fini : 0 étoile")


func test_profit_needs_a_report() -> void:
	var p: Progression = Progression.new()
	runner.check(p.metric_value("profit_last_day", {}) < 0, "sans bilan, pas de bénéfice")
	runner.check(p.metric_value("profit_last_day", {"profit_last_day": 6000}) == 6000, "bénéfice lu")
	runner.check(p.metric_value("linked.total", {"linked_by_color": {"green": 2, "red": 1}}) == 3, "total des pistes reliées")
	runner.check(p.metric_value("linked.total", {"linked_pistes": 4}) == 4, "linked_pistes prioritaire")
	runner.check(p.metric_value("lifts.total", {"lifts_by_kind": {"tbar": 2, "chair": 1}}) == 3, "total des remontées")
	runner.check(p.metric_value("stars", {"stars": 3.0}) == 3, "nombre flottant accepté")


func test_save_and_reload() -> void:
	var p: Progression = Progression.new()
	var s: Dictionary = _base()
	s["lifts_by_kind"] = {"tbar": 1}
	s["visitors_today"] = 30
	s["lifts_open"] = true
	p.evaluate(s)
	var d: Dictionary = p.to_dict()
	var json: String = JSON.stringify(d)
	var q: Progression = Progression.new()
	var log: Log = Log.new()
	log.attach(q)
	q.load_dict(JSON.parse_string(json) as Dictionary)
	runner.check(log.completed.is_empty() and log.unlocks.is_empty(), "recharger n'émet rien (pas de double récompense)")
	runner.check(q.is_done("tickets_ready") and q.is_done("first_tbar") and q.is_done("open_day"), "objectifs remplis rechargés")
	runner.check(q.is_unlocked("lift_chair"), "déblocage rechargé")
	runner.check(String(q.current()["id"]) == String(p.current()["id"]), "même objectif en cours")
	runner.check(int(q.records()["best_visitors"]) == 30, "record rechargé")
	var hp: Progression = Progression.new()
	hp.add_happy_day(120, 66)
	var hq: Progression = Progression.new()
	hq.load_dict(JSON.parse_string(JSON.stringify(hp.to_dict())) as Dictionary)
	runner.check(hq.best_happy_day(80) == 66, "journées contentes rechargées")
	# Après rechargement, les objectifs déjà annoncés ne sont pas ré-annoncés et rien n'est re-payé.
	var s2: Dictionary = _base()
	s2["lifts_by_kind"] = {"tbar": 1}
	q.evaluate(s2)
	runner.check(log.completed.is_empty(), "pas de re-validation après rechargement")
	runner.check(log.started.is_empty(), "pas de ré-annonce : %s" % [log.started])
	# Un id inconnu (ancienne version) est ignoré.
	var r: Progression = Progression.new()
	r.load_dict({"done": ["objectif_disparu", "tickets_ready"], "unlocked": ["truc"]})
	runner.check(r.done_count() == 1 and not r.is_unlocked("lift_chair"), "sauvegarde ancienne tolérée")


func test_advice_and_headline() -> void:
	runner.check(DayReport.advice_for("Pas de restaurant").contains("restaurant"), "conseil restaurant")
	runner.check(DayReport.advice_for("Files d'attente trop longues au Téléski 1 (14 min)").contains("remontée"), "conseil files")
	runner.check(DayReport.advice_for("Forfait trop cher (prix conseillé : 35 €)").contains("prix"), "conseil prix")
	runner.check(DayReport.advice_for("Quelque chose d'inconnu") != "", "conseil par défaut")
	var tips: Array[Dictionary] = DayReport.advice_list(["Pas de restaurant", "Aucune piste verte pour les débutants", "Parking plein : des visiteurs ont fait demi-tour", "x"], 3)
	runner.check(tips.size() == 3, "3 conseils au plus")
	runner.check(DayReport.headline({"visitors": 100, "profit": 500, "satisfaction": 70}) == "Belle journée", "titre positif")
	runner.check(DayReport.headline({"visitors": 100, "profit": -500, "satisfaction": 30}) == "Journée difficile", "titre négatif")


## Les panneaux se construisent hors de l'arbre, à 390×844 pt, sans erreur ni débordement horizontal.
func test_panels_instantiate() -> void:
	var size: Vector2 = Vector2(390, 844)
	var p: Progression = Progression.new()
	p.evaluate(_base())

	var obj: ObjectivesPanel = ObjectivesPanel.new()
	obj.layout_size_override = size
	obj.simulated_safe_insets = Vector4(0, 47, 0, 34)
	_attach(obj)
	obj.bind(p)
	obj.open()
	runner.check(obj.is_open(), "objectifs : ouvert")
	runner.check(obj.find_child("MainCard", true, false) != null, "objectifs : carte principale")
	_check_fits(obj, size, "objectifs")
	obj.close()
	runner.check(not obj.is_open(), "objectifs : fermé")
	obj.free()

	var rep: DayReport = DayReport.new()
	rep.layout_size_override = size
	rep.simulated_safe_insets = Vector4(0, 47, 0, 34)
	_attach(rep)
	var prices: Array[int] = []
	var nexts: Array[int] = [0]
	rep.ticket_price_requested.connect(func(v: int) -> void: prices.append(v))
	rep.next_day_pressed.connect(func() -> void: nexts[0] += 1)
	rep.show_report(_report(), {"suggested_price": 35})
	runner.check(rep.is_open(), "bilan : ouvert")
	_check_fits(rep, size, "bilan")
	rep._change_price(5)
	rep._change_price(5)
	runner.check(prices == [40, 45], "bilan : prix +5 (%s)" % [prices])
	rep.price = Economy.MIN_TICKET_PRICE
	rep._change_price(-5)
	runner.check(prices.size() == 2, "bilan : prix borné")
	(rep.find_child("NextButton", true, false) as Button).pressed.emit()
	runner.check(nexts[0] == 1 and not rep.is_open(), "bilan : journée suivante")
	var neg: Dictionary = _report()
	neg["profit"] = -1200
	rep.show_report(neg, {"price_enabled": false})
	var pl: Label = rep.find_child("ProfitValue", true, false) as Label
	runner.check(pl != null and pl.text.contains("1 200") and pl.get_theme_color("font_color") == ProgressionSheet.NEGATIVE, "bilan : perte en rouge")
	# Étoiles = paliers (options.stars) ; sans visiteur, satisfaction neutre « – ».
	var empty: Dictionary = _report()
	empty["visitors"] = 0
	empty["satisfaction"] = 60
	rep.show_report(empty, {"stars": 2})
	var sv: Label = rep.find_child("SatisfactionValue", true, false) as Label
	runner.check(sv != null and sv.text == "–", "bilan : satisfaction neutre sans visiteur (%s)" % (sv.text if sv != null else "?"))
	var filled: int = 0
	for n: Node in rep.find_children("*", "HudIcon", true, false):
		if (n as HudIcon).kind == HudIcon.Kind.STAR and (n as HudIcon).filled:
			filled += 1
	runner.check(filled == 2, "bilan : étoiles de la station (%d)" % filled)
	runner.check(rep.find_child("NewGameButton", true, false) != null, "bilan : lien « Nouvelle partie »")
	var asked: Array[int] = [0]
	rep.new_game_requested.connect(func() -> void: asked[0] += 1)
	(rep.find_child("NewGameButton", true, false) as Button).pressed.emit()
	runner.check(asked[0] == 0, "nouvelle partie : un toucher ne suffit pas")
	(rep.find_child("NewGameButton", true, false) as Button).pressed.emit()
	runner.check(asked[0] == 1, "nouvelle partie : confirmée au second toucher")
	rep.free()

	var toast: RewardToast = RewardToast.new()
	toast.layout_size_override = size
	_attach(toast)
	toast.show_objective(ObjectiveCatalog.find("first_tbar"), 3000)
	toast.show_unlock("lift_chair")
	runner.check(toast.queued() == 2, "bandeau : file d'attente (%d)" % toast.queued())
	if not toast.is_showing():
		toast._next()   # ce que fait la fin d'image dans l'arbre
	runner.check(toast.is_showing() and toast.queued() == 2, "bandeau : un à la fois (%d)" % toast.queued())
	toast._dismiss()
	if not toast.is_showing():
		toast._next()
	runner.check(toast.queued() == 1, "bandeau : suivant")
	toast.free()
	# Regroupement : plusieurs objectifs arrivés ensemble = un seul bandeau, montants additionnés.
	var many: Array[Dictionary] = [
		{"over": "OBJECTIF ATTEINT", "text": "A", "reward": 3000, "kind": "objective"},
		{"over": "NOUVEAU", "text": "Débloqué : X", "names": ["X"], "reward": 0, "kind": "unlock"},
		{"over": "OBJECTIF ATTEINT", "text": "B", "reward": 2500, "kind": "objective"},
		{"over": "OBJECTIF ATTEINT", "text": "C", "reward": 1000, "kind": "objective"},
		{"over": "NOUVEAU", "text": "Débloqué : Y", "names": ["Y"], "reward": 0, "kind": "unlock"},
	]
	var merged: Array[Dictionary] = RewardToast.merge(many)
	runner.check(merged.size() == 2 and int(merged[0]["reward"]) == 6500 and String(merged[0]["over"]) == "3 OBJECTIFS ATTEINTS",
			"bandeau : 3 objectifs regroupés +6 500 (%s)" % [merged])
	runner.check(String(merged[1]["text"]) == "Débloqué : X, Y", "bandeau : déblocages regroupés")
	var again: Array[Dictionary] = merged.duplicate()
	again.append(many[0])
	runner.check(RewardToast.merge(again)[0]["over"] == "4 OBJECTIFS ATTEINTS", "bandeau : regroupement cumulable")
	# Bilan du soir : la file attend.
	var t3: RewardToast = RewardToast.new()
	t3.layout_size_override = size
	_attach(t3)
	t3.set_held(true)
	t3.show_objective(ObjectiveCatalog.find("first_tbar"), 3000)
	runner.check(not t3.is_showing() and t3.queued() == 1, "bandeau retenu pendant le bilan")
	t3.set_held(false)
	if not t3.is_showing():
		t3._next()
	runner.check(t3.is_showing(), "bandeau affiché après le bilan")
	t3.free()

	var tuto: Tutorial = Tutorial.new()
	tuto.save_path = ""
	tuto.layout_size_override = size
	_attach(tuto)
	tuto.set_target_provider(func(id: String) -> Variant:
		return Rect2(100, 760, 70, 56) if id.begins_with("tool:") else null)
	tuto.start()
	runner.check(tuto.is_running() and tuto.current_id() == "welcome", "tutoriel : bienvenue")
	runner.check(not tuto.notify("built:piste") and tuto.current_id() == "welcome", "événement d'une étape ultérieure : pas de saut")
	tuto.free()


func test_tutorial_flow() -> void:
	var tuto: Tutorial = Tutorial.new()
	tuto.save_path = ""
	tuto.layout_size_override = Vector2(390, 844)
	_attach(tuto)
	var ends: Array[bool] = []
	tuto.finished.connect(func(skipped: bool) -> void: ends.append(skipped))
	tuto.start()
	# Mauvais outil pendant l'accueil : on passe à « Remontées », reformulé, sans sauter plus loin.
	runner.check(tuto.notify("tool_selected:pistes") and tuto.current_id() == "open_lifts", "pas de saut en avant (%s)" % tuto.current_id())
	runner.check(tuto.is_off_track() and tuto.bubble_text().begins_with("Ce n'est pas le bon outil"), "reformulé : mauvais outil")
	tuto.notify("tool_selected:")
	runner.check(tuto.current_id() == "open_lifts" and not tuto.is_off_track(), "texte normal outil refermé")
	tuto.notify("tool_selected:lifts")
	runner.check(tuto.current_id() == "place_lift", "étape 3 atteinte")
	# Pistes pendant la pose du téléski : on reste à l'étape 3, bulle reformulée vers « Remontées ».
	runner.check(not tuto.notify("tool_selected:pistes") and tuto.current_id() == "place_lift", "pas de saut à la piste")
	runner.check(tuto.is_off_track() and tuto.bubble_text().contains("Remontées"), "reformulé : rouvre Remontées")
	runner.check(not tuto.notify("built:piste") and tuto.current_id() == "place_lift", "piste avant téléski : on reste")
	runner.check(not tuto.notify("speed:3") and tuto.current_id() == "place_lift", "vitesse en avance : on reste")
	tuto.notify("tool_selected:lifts")
	runner.check(not tuto.is_off_track(), "texte normal de retour")
	# Téléski construit : la piste (déjà faite) et la vitesse (déjà ×3) sont enchaînées.
	runner.check(tuto.notify("built:lift") and tuto.current_id() == "objectives", "étapes déjà faites enchaînées (%s)" % tuto.current_id())
	tuto.start(true)
	tuto._has_lift = false
	tuto._has_piste = false
	tuto._speed = 1
	tuto._tool = ""
	runner.check(tuto.notify("next") and tuto.current_id() == "open_lifts", "étape 2")
	runner.check(not tuto.notify("speed:1"), "événement sans effet ignoré")
	tuto.notify("tool_selected:lifts")
	runner.check(tuto.current_id() == "place_lift", "étape 3")
	tuto.notify("built:lift")
	tuto.notify("tool_selected:pistes")
	tuto.notify("built:piste")
	runner.check(tuto.current_id() == "speed", "étape vitesse")
	tuto.notify("speed:2")
	runner.check(tuto.current_id() == "objectives", "dernière étape")
	tuto.notify("next")
	runner.check(tuto.is_done() and ends == [false], "fini sans passer (%s)" % [ends])
	runner.check(not tuto.notify("next"), "plus rien après la fin")
	runner.check(tuto.to_dict()["done"] == true, "état sauvegardable")
	tuto.free()
	# « Passer » termine tout de suite et l'état « fini » est enregistré.
	var path: String = "user://test_tutorial.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var t2: Tutorial = Tutorial.new()
	t2.save_path = path
	t2.layout_size_override = Vector2(390, 844)
	_attach(t2)
	t2.start()
	t2.skip()
	runner.check(t2.is_done(), "passé")
	runner.check(Tutorial.was_completed(path), "« tutoriel fini » enregistré")
	t2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _report() -> Dictionary:
	return {
		"day": 3, "visitors": 312,
		"revenue": {"tickets": 9360, "rental": 1215, "food": 2400, "lodging": 1500}, "revenue_total": 14475,
		"expenses": {"lifts": 700, "pistes": 300, "village": 420}, "expenses_total": 1420,
		"profit": 13055, "satisfaction": 64,
		"complaints": ["Files d'attente trop longues au Téléski des Marmottes (14 min)", "Pas de magasin de location de skis", "Aucune piste verte pour les débutants"],
		"money": 41200, "ticket_price": 35,
	}


## La feuille tient dans l'écran et chaque ligne de texte tient dans la largeur intérieure de la feuille.
## (Les tailles minimales des Label ne se recalculent pas pendant le lanceur de tests : on mesure les lignes.)
func _check_fits(sheet: ProgressionSheet, size: Vector2, what: String) -> void:
	if sheet._sheet_tween != null:
		sheet._sheet_tween.kill()
	sheet._place_sheet()
	var panel: PanelContainer = sheet._sheet
	var sb: StyleBox = panel.get_theme_stylebox("panel")
	var want_w: float = sheet.sheet_inner_width() + sb.content_margin_left + sb.content_margin_right
	runner.check(panel.position.x >= 0.0 and panel.position.x + want_w <= size.x + 0.5, "%s : feuille dans l'écran en largeur" % what)
	runner.check(panel.position.y + panel.size.y <= size.y - 34.0 + 0.5, "%s : feuille au-dessus de la barre d'accueil (%s)" % [what, panel.get_rect()])
	var inner: float = sheet.sheet_inner_width()
	var widest: float = 0.0
	var worst: String = ""
	for n: Node in sheet._content.find_children("*", "Label", true, false):
		var l: Label = n
		var f: Font = l.get_theme_font("font")
		var fs: int = l.get_theme_font_size("font_size")
		for line: String in l.text.split("\n"):
			var w: float = f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
			if w > widest:
				widest = w
				worst = line
	runner.check(widest <= inner, "%s : ligne trop large (%.0f > %.0f) « %s »" % [what, widest, inner, worst])


## Ajoute le panneau à l'arbre (thème hérité comme en jeu) et le construit tout de suite
## (_ready n'est pas appelé pendant _initialize du lanceur).
func _attach(n: ProgressionSheet) -> void:
	(runner as SceneTree).root.add_child(n)
	if n._built_key < 0:
		n._relayout()


func test_objectives_new_game_button() -> void:
	var obj: ObjectivesPanel = ObjectivesPanel.new()
	obj.layout_size_override = Vector2(390, 844)
	_attach(obj)
	obj.bind(Progression.new())
	obj.open()
	var hits: Array[int] = [0]
	obj.new_game_requested.connect(func() -> void: hits[0] += 1)
	var b: Button = obj.find_child("NewGameButton", true, false) as Button
	runner.check(b != null and b.text == "Nouvelle partie…", "objectifs : bouton « Nouvelle partie… »")
	if b != null:
		b.pressed.emit()
		runner.check(hits[0] == 0 and b.text.begins_with("Toucher encore"), "objectifs : premier toucher arme seulement")
		b.pressed.emit()
		runner.check(hits[0] == 1, "objectifs : second toucher confirme")
	obj.free()


## Bulle du tutoriel, cible « monde » : jamais sur le point à toucher, touchers traversants.
func test_tutorial_world_bubble_placement() -> void:
	var tuto: Tutorial = Tutorial.new()
	tuto.save_path = ""
	tuto.layout_size_override = Vector2(390, 844)
	_attach(tuto)
	var pt: Array[Vector2] = [Vector2(195, 600)]
	tuto.set_target_provider(func(id: String) -> Variant:
		return pt[0] if id.begins_with("world:") else Rect2(100, 760, 70, 56))
	tuto.set_zone_provider(func() -> Dictionary: return {"top": 130.0, "bottom": 640.0})
	tuto.start()
	tuto.notify("next")
	tuto.notify("tool_selected:lifts")
	runner.check(tuto.current_id() == "place_lift", "placement : étape 3")
	tuto._update_target()
	tuto._place()
	var br: Rect2 = tuto.bubble_rect_px()
	runner.check(br.position.y >= 130.0 - 0.5 and br.end.y <= 640.0 + 0.5, "bulle dans la zone libre (%s)" % br)
	runner.check(not br.grow(30.0).has_point(pt[0]), "bulle hors du point bas (en haut)")
	runner.check(tuto._bubble.mouse_filter == Control.MOUSE_FILTER_IGNORE, "touchers traversants hors boutons")
	pt[0] = Vector2(195, 200)   # cible tout en haut : bulle en bas
	tuto._update_target()
	tuto._place()
	br = tuto.bubble_rect_px()
	runner.check(not br.grow(30.0).has_point(pt[0]) and br.end.y <= 640.5, "bulle hors du point haut (en bas)")
	# Étape piste (un toucher sur un départ numéroté) : texte complet, bulle hors de la cible.
	tuto.notify("built:lift")
	tuto.notify("tool_selected:pistes")
	runner.check(tuto.current_id() == "draw_piste", "placement : étape 5")
	tuto._update_target()
	tuto._place()
	br = tuto.bubble_rect_px()
	runner.check(tuto._text.visible and not br.grow(30.0).has_point(pt[0]) and br.end.y <= 640.5,
			"piste : consigne lisible, bulle hors du départ (%s)" % br)
	pt[0] = Vector2(195, 500)
	tuto._update_target()
	tuto._place()
	br = tuto.bubble_rect_px()
	runner.check(br.end.y < 500.0 and tuto._text.visible, "piste : bulle complète au-dessus")
	tuto.free()


## Retour de Valentin (jour 3, 0 étoile) : une noire et une rouge le long du téléski, pas de verte.
## La progression ne doit pas rester bloquée : la première descente accepte toutes les couleurs, la
## verte devient un bonus, et « Pistes variées » se remplit avec rouge + noire.
func test_black_before_green_does_not_block() -> void:
	var p: Progression = Progression.new()
	var log: Log = Log.new()
	log.attach(p)
	var s: Dictionary = _base()
	s["lifts_by_kind"] = {"tbar": 1, "chair": 0}
	s["linked_by_color"] = {"green": 0, "blue": 0, "red": 0, "black": 1}
	p.evaluate(s)
	runner.check(p.is_done("first_piste"), "une noire reliée remplit la première descente")
	runner.check(not p.is_done("first_green"), "la verte reste à faire (bonus)")
	runner.check(String(p.current()["id"]) == "open_day", "objectif suivant : ouverture (%s)" % p.current().get("id", ""))
	var ids: Array[String] = []
	for o: Dictionary in p.active_objectives():
		ids.append(String(o["id"]))
	runner.check(ids.has("first_green"), "bonus verte affiché en secondaire (%s)" % [ids])
	s["lifts_open"] = true
	s["visitors_today"] = 60
	s["days_completed"] = 1
	s["last_day_visitors"] = 60
	s["last_day_satisfaction"] = 40
	p.evaluate(s)
	runner.check(p.tier() == 1 and log.tiers == [1], "1 étoile sans piste verte (%d)" % p.tier())
	s["linked_by_color"] = {"green": 0, "blue": 0, "red": 1, "black": 1}
	p.evaluate(s)
	runner.check(p.is_done("two_colors"), "rouge + noire : pistes variées")
	runner.check(p.tier_progress() == Vector2i(1, 5), "le bonus ne compte pas dans le palier (%s)" % p.tier_progress())
	# Plus tard, le bonus se remplit en parallèle, sans changer l'objectif principal.
	var main_before: String = String(p.current()["id"])
	s["linked_by_color"] = {"green": 1, "blue": 0, "red": 1, "black": 1}
	p.evaluate(s)
	runner.check(p.is_done("first_green") and String(p.current()["id"]) == main_before, "bonus verte rempli en parallèle")
	runner.check(p.metric_value("linked.red|linked.black", {"linked_by_color": {"black": 1}}) == 1, "plusieurs façons de réussir")
	runner.check(p.metric_value("linked.colors", {"linked_by_color": {"green": 2, "red": 1, "blue": 0}}) == 2, "couleurs différentes")


## Barre de tracé : ce que la piste prévue apporte aux objectifs actifs.
func test_piste_feedback_for_objectives() -> void:
	var p: Progression = Progression.new()
	var s: Dictionary = _base()
	s["lifts_by_kind"] = {"tbar": 1, "chair": 0}
	p.evaluate(s)
	var f: Dictionary = p.piste_feedback(Piste.Difficulty.BLACK, true)
	runner.check(bool(f.get("ok", false)) and String(f["text"]).contains("Première descente"), "noire reliée : remplit la première descente (%s)" % f)
	f = p.piste_feedback(Piste.Difficulty.GREEN, false)
	runner.check(not bool(f.get("ok", true)) and String(f["text"]).contains("sommet"), "non reliée : explique (%s)" % f)
	# Après la première descente (noire), le bonus verte : une rouge est trop raide, et la barre le dit.
	s["linked_by_color"] = {"black": 1}
	s["lifts_open"] = true
	p.evaluate(s)
	f = p.piste_feedback(Piste.Difficulty.GREEN, true)
	runner.check(bool(f.get("ok", false)) and String(f["text"]).begins_with("Remplit"), "verte reliée : remplit (%s)" % f)
	f = p.piste_feedback(Piste.Difficulty.BLACK, true)
	runner.check(not bool(f.get("ok", true)) and String(f["text"]).contains("Trop raide pour une verte"), "noire : trop raide pour une verte (%s)" % f)


## Pastille d'objectif : une ligne repliée (titre court), dépliée d'un toucher (consigne), au plus 44 pt
## repliée ; un nouvel objectif se déplie seul.
func test_objective_pill_is_compact_and_collapsible() -> void:
	var hud: Hud = Hud.new()
	hud.layout_size_override = Vector2(390, 844)
	hud._ready()   # hors arbre : les tailles des conteneurs ne se recalculent pas, on vérifie le contenu
	var desc: String = String(ObjectiveCatalog.find("first_piste")["desc"])
	hud.set_objective("Première descente", desc, "first_piste")
	hud._place()
	runner.check(hud.is_hint_expanded() and hud._hint_desc.visible and hud._hint_desc.text.contains("cercle doré"),
			"nouvel objectif : pastille dépliée, consigne lisible")
	hud._set_hint_expanded(false, false)
	hud._place()
	runner.check(not hud.is_hint_expanded() and not hud._hint_desc.visible and not hud._hint_label.text.contains("\n"),
			"repliée : une seule ligne, consigne masquée")
	runner.check(hud._hint_label.text == "Première descente", "repliée : titre court (%s)" % hud._hint_label.text)
	# Même objectif, avancement différent : ne se redéplie pas.
	hud.set_objective("Première descente · 0/1", desc, "first_piste")
	runner.check(not hud.is_hint_expanded(), "même objectif : reste repliée")
	hud.free()


## Écran tactile : pas d'état « survol » qui reste allumé après le toucher.
func test_touch_theme_has_no_sticky_hover() -> void:
	AltitudeTheme.touch_override = 1
	var t: Theme = ProgressionSheet.build_theme(true)
	runner.check(t.get_stylebox("hover", "RoundButton") == t.get_stylebox("normal", "RoundButton"), "« + » : survol = normal")
	runner.check(t.get_stylebox("hover", "HudButton") == t.get_stylebox("normal", "HudButton"), "outil : survol = normal")
	AltitudeTheme.touch_override = 0
	var t2: Theme = AltitudeTheme.build(true)
	runner.check(t2.get_stylebox("hover", "HudButton") != t2.get_stylebox("normal", "HudButton"), "souris : survol conservé")
	AltitudeTheme.touch_override = -1


## Après 5/5 étoiles : paliers 6 à 10 (rangs), liés au domaine ; une partie à 5 étoiles garde ses 5 étoiles.
func test_ranks_after_five_stars() -> void:
	var p: Progression = Progression.new()
	var done: Array[String] = []
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		if int(o["tier"]) <= 5:
			done.append(String(o["id"]))
	p.load_dict({"done": done})
	runner.check(p.tier() == 5 and ObjectiveCatalog.stars_of(p.tier()) == 5 and ObjectiveCatalog.rank_of(p.tier()) == 0,
		"partie finie en version précédente : 5 étoiles, rang 0")
	runner.check(String(p.current().get("id", "")) == "buy_sector_1" and p.current_tier() == 6, "objectif suivant : acheter un secteur")
	var st: Dictionary = {"sectors_owned": 1, "pistes_length_m": 5200, "visitors_today": 1000}
	p.evaluate(st)
	runner.check(p.is_done("buy_sector_1") and p.is_done("km_5") and p.is_done("visitors_1000"), "objectifs du domaine validés")
	p.add_happy_day(820, 86)
	p.evaluate(st)
	runner.check(p.tier() == 6 and ObjectiveCatalog.rank_of(6) == 1, "palier 6 : rang 1")
	runner.check(ObjectiveCatalog.standing_text(6) == "5 étoiles · Rang 1 · Station réputée", ObjectiveCatalog.standing_text(6))
	runner.check(ObjectiveCatalog.standing_text(3) == "3 étoiles", "sous 5 : étoiles seules")
