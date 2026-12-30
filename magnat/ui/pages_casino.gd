class_name PagesCasino
extends RefCounted
## Le casino (sim/casino.gd) : autorisation, chantier, exploitation. Une seule action principale à l'écran, toujours la suivante.
## Aucun jeu de mise : le joueur dirige l'établissement.

const COLORS: Dictionary = {"levy": Color("A65A3C"), "wages": Color("C99A3B"), "food": Color("1F3A63"), "energy": Color("8FA9C7"), "fixed": Color("9A8F80"), "ebitda": Color("3D8F6A")}


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _signed(v: int) -> String:
	return ("+" if v >= 0 else "") + Catalog.money(v)


static func _of(month: String) -> String:
	return ("d'" if month.left(1) in ["a", "o"] else "de ") + month


## Où en est le projet, en une phrase.
static func status(g: Game) -> String:
	var k: Casino = g.casino
	if k.is_open(g):
		return "Dernier mois : %s" % _signed(int(k.last["net"])) if not k.last.is_empty() else "Premier mois d'exploitation en cours"
	if k.exists():
		return "Ouverture dans %s" % Catalog.days(int(g.city.civic_at(k.p).get("left", 0)))
	if k.file > 0:
		return "Réponse de la mairie dans %s" % Catalog.days(k.file)
	if k.file == 0:
		return "Autorisé : choisissez son emplacement"
	var ok: int = 0
	for c: Array in k.conditions(g):
		ok += 1 if bool(c[1]) else 0
	return "Autorisation de la mairie : %d condition%s sur 3" % [ok, "s" if ok > 1 else ""]


## Carte de la page Entreprises.
static func card(hud: Hud, g: Game) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(PagesFirms.picture(Casino.ID, 132.0))
	v.add_child(Kit.kv("Casino", "à vous" if g.casino.exists() else Kit.short_money(int(Casino.ITEM["cost"])), Kit.INK, true))
	v.add_child(_note(status(g) + "."))
	var b: Button = Kit.button("Gérer le casino" if g.casino.exists() else "Voir le projet", "", func() -> void: hud.open_page("casino", -1, {}))
	b.set_meta("casino", "open")
	v.add_child(b)
	return c


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var k: Casino = g.casino
	body.add_child(PagesFirms.picture(Casino.ID, 168.0))
	if not k.exists():
		_project(hud, g, body)
		return {"title": "Casino", "sub": "Un seul par village", "live": true}
	if not k.is_open(g):
		var left: int = int(g.city.civic_at(k.p)["left"])
		body.add_child(Kit.progress(g.city.civic_progress(k.p), Kit.BRASS))
		body.add_child(_note("Les travaux avancent : ouverture dans %s." % Catalog.days(left)))
		if k.loan > 0:
			body.add_child(_note("Prêt de %s : seuls les intérêts sont dus avant l'ouverture." % Catalog.money(k.loan)))
		return {"title": "Casino", "sub": "En chantier", "live": true}
	_open(hud, g, state, body)
	return {"title": "Casino", "sub": String(Casino.policy_of(k.policy)["title"]), "live": true}


# ---- Avant l'ouverture --------------------------------------------------------------------------------

static func _project(hud: Hud, g: Game, body: VBoxContainer) -> void:
	var k: Casino = g.casino
	body.add_child(_note("Un établissement Belle Époque à construire et à diriger. Il attire du monde, emploie treize personnes et paie un lourd prélèvement public."))
	var y: Dictionary = k.year(g)
	var net: int = int(y["net"])
	var cost: int = int(Casino.ITEM["cost"])
	body.add_child(Kit.stats_row([["À investir", Kit.short_money(cost)], ["Résultat / an", ("+" if net >= 0 else "") + Kit.short_money(net), Kit.GREEN if net >= 0 else Kit.RED], ["Visiteurs / jour", str(_avg(g))]]))
	if net <= 0:
		body.add_child(_note("Pas encore rentable : la station n'attire pas assez de monde.", Kit.BRASS_DARK))
	if k.file < 0:
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(8)
		c.add_child(v)
		v.add_child(Kit.label("Autorisation de la mairie", "H2"))
		for cond: Array in k.conditions(g):
			var h: HBoxContainer = Kit.hbox(8)
			h.add_child(PagesWealth.dot(Kit.GREEN if bool(cond[1]) else Kit.LINE))
			var l: Label = Kit.label(String(cond[0]), "Small", true)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.add_theme_color_override("font_color", Kit.INK if bool(cond[1]) else Kit.SLATE_SOFT)
			h.add_child(l)
			v.add_child(h)
		body.add_child(c)
		var err: String = k.ask_error(g)
		var ask: Button = Kit.button("Demander l'autorisation · %s" % Kit.short_money(Casino.FILE_COST), "Primary", func() -> void: _do(hud, k.ask(g), "Dossier déposé."))
		ask.disabled = err != ""
		ask.set_meta("casino", "ask")
		body.add_child(ask)
		if err != "":
			body.add_child(_note(err, Kit.BRASS_DARK))
		if g.mairie < float(Casino.NEED_MAIRIE):
			_gift(hud, g, body)
	elif k.file > 0:
		body.add_child(Kit.progress(1.0 - float(k.file) / float(Casino.FILE_DAYS), Kit.BRASS))
		body.add_child(_note("La mairie étudie votre dossier : réponse dans %s." % Catalog.days(k.file)))
	else:
		body.add_child(_note("La mairie a dit oui.", Kit.GREEN))
		var go: Button = Kit.button("Choisir l'emplacement", "Primary", func() -> void: place(hud, g))
		go.set_meta("casino", "place")
		body.add_child(go)


static func place(hud: Hud, g: Game) -> void:
	var p: int = g.casino.spot(g)
	if p >= 0:
		hud.site_asked.emit(Casino.ID, p)
	else:
		hud.toast("Aucune parcelle libre au bord d'une route : tracez une rue.", "info")


static func _gift(hud: Hud, g: Game, body: VBoxContainer) -> void:
	var err: String = g.casino.gift_error(g)
	var b: Button = Kit.button("Offrir la fête du village · %s" % Kit.short_money(Casino.GIFT_COST), "", func() -> void: _do(hud, g.casino.give(g), "La mairie vous remercie."))
	b.disabled = err != ""
	b.set_meta("casino", "gift")
	body.add_child(b)
	body.add_child(_note(err if err != "" else "Relation avec la mairie : %d, et %d de plus après la fête." % [int(g.mairie), int(Casino.GIFT_GAIN)]))


static func _avg(g: Game) -> int:
	var t: int = 0
	for mi: int in 12:
		t += int(g.casino.month(g, mi)["visitors"])
	return int(float(t) / 12.0)


static func _do(hud: Hud, err: String, ok: String) -> void:
	hud.toast(err if err != "" else ok, "bad" if err != "" else "good")
	hud.rerender()


# ---- Exploitation -----------------------------------------------------------------------------------------

static func _open(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var k: Casino = g.casino
	var est: bool = k.last.is_empty()
	var r: Dictionary = k.month(g, g.month_index()) if est else k.last
	var net: int = int(r["ebitda"]) if est else int(r["net"])
	body.add_child(Kit.stats_row([["Ce mois (estimé)" if est else "Dernier mois", ("+" if net >= 0 else "") + Kit.short_money(net), Kit.GREEN if net >= 0 else Kit.RED],
		["Visiteurs / jour", "%d / %d" % [int(r["visitors"]), int(r["cap"])]], ["Calme voisin", "%d %%" % k.calm(), Kit.GREEN if k.calm() >= 80 else Kit.GOLD]]))
	_next(hud, g, state, body)
	# Politique de la maison.
	body.add_child(Kit.section("Votre clientèle"))
	var pc: PanelContainer = Kit.card()
	var pv: VBoxContainer = Kit.vbox(7)
	pc.add_child(pv)
	var opts: Array = []
	for q: Dictionary in Casino.POLICIES:
		opts.append([String(q["id"]), String(q["name"])])
	pv.add_child(hud.pages._seg(opts, k.policy, func(key: Variant) -> void:
		var err: String = k.set_policy(g, String(key))
		if err != "":
			hud.toast(err, "bad")
		hud.rerender()))
	pv.add_child(_note(String(Casino.policy_of(k.policy)["text"]), Kit.SLATE))
	var now: int = int(k.year(g)["net"])
	var best: String = k.policy
	var top: int = now
	for q2: Dictionary in Casino.POLICIES:
		var n: int = int(k.year(g, "", String(q2["id"]))["net"])
		if n > top + 5000 and k.policy_error(g, String(q2["id"])) == "":
			top = n
			best = String(q2["id"])
	pv.add_child(Kit.kv("Résultat estimé", _signed(now) + " / an", Kit.GREEN if now >= 0 else Kit.RED, true))
	if best != k.policy:
		pv.add_child(_note("« %s » rapporterait %s de plus par an." % [String(Casino.policy_of(best)["name"]), Catalog.money(top - now)], Kit.BRASS_DARK))
	body.add_child(pc)
	# Comptes.
	body.add_child(Kit.section("Compte du mois (estimation)" if est else "Compte %s" % _of(String(Catalog.MONTH_NAMES[int(r["mi"])]).to_lower())))
	var ac: PanelContainer = Kit.card()
	var av: VBoxContainer = Kit.vbox(5)
	ac.add_child(av)
	av.add_child(Kit.kv("Recettes", _signed(int(r["sales"])), Kit.INK, true))
	av.add_child(PagesWealth.share_bar([[int(r["levy"]), COLORS["levy"]], [int(r["wages"]), COLORS["wages"]], [int(r["food"]), COLORS["food"]], [int(r["energy"]), COLORS["energy"]], [int(r["fixed"]), COLORS["fixed"]], [maxi(0, int(r["ebitda"])), COLORS["ebitda"]]]))
	for row: Array in [["levy", "Prélèvement public"], ["wages", "Salaires (%d emplois)" % k.jobs(g)], ["food", "Bar, table et chambres"], ["energy", "Énergie"], ["fixed", "Entretien, sécurité, licences"]]:
		if int(r[row[0]]) > 0:
			av.add_child(PagesFirms._dot_line(String(row[1]), Catalog.neg(int(r[row[0]])), COLORS[row[0]] as Color, Kit.SLATE))
	if not est:
		if int(r["interest"]) > 0:
			av.add_child(PagesFirms._dot_line("Intérêts du prêt", Catalog.neg(int(r["interest"])), Kit.LINE, Kit.SLATE))
		if int(r["tax"]) > 0:
			av.add_child(PagesFirms._dot_line("Impôt sur les bénéfices", Catalog.neg(int(r["tax"])), Kit.LINE, Kit.SLATE))
	av.add_child(Kit.separator())
	av.add_child(Kit.kv("Résultat", _signed(net), Kit.GREEN if net >= 0 else Kit.RED, true))
	body.add_child(ac)
	if k.hist.size() >= 3:
		var ch: Chart = Chart.new()
		ch.values = k.hist.duplicate()
		ch.custom_minimum_size = Vector2(0, 120)
		ch.left_label = "Résultat mensuel, %d mois" % k.hist.size()
		body.add_child(ch)
	if k.loan > 0:
		body.add_child(Kit.kv("Prêt restant", "%s · %s / mois" % [Kit.short_money(k.loan), Catalog.money(k.monthly)]))
		if g.cash >= k.loan:
			body.add_child(Kit.button("Rembourser le prêt", "", func() -> void: _do(hud, k.repay(g), "Prêt soldé.")))
	if g.mairie < float(Casino.NEED_MAIRIE):
		_gift(hud, g, body)


## La prochaine chose à faire : l'agrandissement suivant, ou rien quand tout est ouvert.
static func _next(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var k: Casino = g.casino
	for id: Variant in k.ext:
		if int(k.ext[id]) > 0:
			var w: Dictionary = Casino.ext_of(String(id))
			body.add_child(Kit.label("%s : ouverture dans %s." % [String(w["name"]), Catalog.days(int(k.ext[id]))], "Body", true))
			body.add_child(Kit.progress(1.0 - float(int(k.ext[id])) / float(int(w["days"])), Kit.BRASS))
			return
	var e: Dictionary = k.next_ext()
	if e.is_empty():
		body.add_child(_note("Grande salle, spectacle et hôtel : votre casino est complet.", Kit.GREEN))
		return
	var eid: String = String(e["id"])
	var credit: bool = bool(state.get("credit", false))
	var plan: Dictionary = k.funding(g, int(e["cost"]), credit, eid)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	v.add_child(Kit.kv("Agrandir : %s" % String(e["name"]).to_lower(), Kit.short_money(int(e["cost"])), Kit.INK, true))
	v.add_child(_note(String(e["blurb"])))
	var gain: int = int(k.year(g, eid)["net"]) - int(k.year(g)["net"])
	v.add_child(Kit.kv("Effet estimé" if gain > 0 else "Pas encore rentable", _signed(gain) + " / an", Kit.GREEN if gain > 0 else Kit.BRASS_DARK, true))
	v.add_child(hud.pages._seg([[false, "Comptant"], [true, "À crédit"]], credit, func(key: Variant) -> void:
		state["credit"] = bool(key)
		hud.rerender()))
	if credit:
		v.add_child(_note("Apport %s, puis %s par mois sur %d ans." % [Catalog.money(int(plan["down"])), Catalog.money(int(plan["monthly"])), Casino.LOAN_YEARS] if int(plan["loan"]) > 0 else "La banque ne suit pas encore : résultat attendu trop faible."))
	var err: String = k.ext_error(g, eid, credit)
	var b: Button = Kit.button("Lancer les travaux · %s" % Catalog.days(int(e["days"])), "Primary" if gain > 0 else "", func() -> void: _do(hud, k.extend(g, eid, credit), "Travaux lancés."))
	b.disabled = err != ""
	b.set_meta("casino", "extend")
	v.add_child(b)
	if err != "":
		v.add_child(_note(err, Kit.BRASS_DARK))
	body.add_child(c)
