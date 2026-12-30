class_name PagesLife
extends RefCounted
## « Vie du village » (sim/life.gd) : agenda des fêtes et des courses, avis et demandes des habitants, champion local.
## Une seule chose à décider à la fois ; un imprévu passe toujours en premier.

const TABS: Array = [["agenda", "Agenda"], ["avis", "Avis"], ["champion", "Champion"]]


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func mark(v: float) -> String:
	return ("%.1f" % v).replace(".", ",") + " / 5"


static func date_of(d: int) -> String:
	return "%d %s" % [d % Catalog.DAYS_PER_MONTH + 1, Catalog.MONTH_NAMES[(10 + d / Catalog.DAYS_PER_MONTH) % 12].to_lower()]


## Une phrase sur ce qui se passe.
static func status(g: Game) -> String:
	var l: Life = g.life
	if not l.pending(g).is_empty():
		return "Un imprévu attend votre décision."
	var e: Dictionary = l.running(g)
	if not e.is_empty():
		return "%s : en ce moment." % String(Life.event(String(e["id"]))["name"])
	if not l.plan.is_empty():
		return "%s, le %s." % [String(Life.event(String(l.plan[0]["id"]))["name"]), date_of(int(l.plan[0]["start"]))]
	if not l.request.is_empty() and not l.request.has("closed"):
		return "%s a une demande pour vous." % String(Life.folk(String(l.request["from"]))["name"])
	return "Rien au programme : organisez une fête."


static func entry(hud: Hud, g: Game) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.label("VIE DU VILLAGE", "Brass"))
	v.add_child(Kit.kv("Note des visiteurs", mark(g.life.note), Kit.INK, true))
	v.add_child(_note(status(g), Kit.RED if not g.life.pending(g).is_empty() else Kit.SLATE_SOFT))
	var b: Button = Kit.button("Fêtes, courses et habitants", "Primary", func() -> void: hud.open_page("life", -1, {}))
	b.set_meta("life", "open")
	v.add_child(b)
	return c


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var l: Life = g.life
	if state.has("ev"):
		return _plan(hud, g, state, body)
	if not l.pending(g).is_empty():
		_trouble(hud, g, body)
	body.add_child(Kit.stats_row([["Note", mark(l.note)], ["Renommée", "%d / 100" % int(l.fame)], ["Attractivité", "+%d" % roundi(l.charm())]]))
	var tab: String = String(state.get("tab", "agenda"))
	body.add_child(hud.pages._seg(TABS, tab, func(k: Variant) -> void:
		state["tab"] = String(k)
		hud.rerender()))
	match tab:
		"avis":
			_voices(g, body)
		"champion":
			_champion(hud, g, state, body)
		_:
			_agenda(hud, g, state, body)
	return {"title": "Vie du village", "sub": status(g), "live": true}


# ---- Imprévu -------------------------------------------------------------------------------------------

static func _trouble(hud: Hud, g: Game, body: VBoxContainer) -> void:
	var e: Dictionary = g.life.pending(g)
	var t: Dictionary = Life.trouble_of(String(e["trouble"]))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label("IMPRÉVU · %s" % String(Life.event(String(e["id"]))["name"]).to_upper(), "Brass", true))
	v.add_child(Kit.label(String(t["text"]), "H2", true))
	for i: int in 2:
		var o: Array = t["a" if i == 0 else "b"] as Array
		var cost: int = Life.answer_cost(e, i)
		var b: Button = Kit.button(String(o[0]) + (" · %s" % Catalog.money(cost) if cost > 0 else ""), "Primary" if i == 0 else "", func() -> void:
			var err: String = g.life.answer(g, i)
			hud.toast(err if err != "" else "C'est décidé.", "bad" if err != "" else "good")
			hud.rerender())
		b.set_meta("life", "answer%d" % i)
		v.add_child(b)
	body.add_child(c)


# ---- Agenda --------------------------------------------------------------------------------------------

static func _agenda(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var l: Life = g.life
	for e: Dictionary in l.plan:
		var id: String = String(e["id"])
		var on: bool = int(e["start"]) <= g.day
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(6)
		c.add_child(v)
		v.add_child(Kit.kv(String(Life.event(id)["name"]), "En cours" if on else "dans " + Catalog.days(int(e["start"]) - g.day), Kit.GREEN if on else Kit.BRASS_DARK, true))
		if on:
			v.add_child(Kit.progress(float(g.day - int(e["start"])) / float(Life.days_of(id)), Kit.GREEN))
			var see: Button = Kit.button("Voir sur place", "Primary", func() -> void: hud.show_party())
			see.set_meta("life", "see")
			v.add_child(see)
		else:
			v.add_child(_note("Du %s, budget %s, %s." % [date_of(int(e["start"])), String(Life.BUDGETS[int(e["budget"])]["name"]).to_lower(), Catalog.days(Life.days_of(id))]))
			v.add_child(Kit.button("Annuler (moitié du budget rendue)", "", func() -> void:
				var err: String = l.cancel(g, id)
				hud.toast(err if err != "" else "Événement annulé.", "bad" if err != "" else "info")
				hud.rerender()))
		body.add_child(c)
	var open_: Array[Array] = []
	var later: Array[Dictionary] = []
	for ev: Dictionary in Life.EVENTS:
		var id2: String = String(ev["id"])
		if not l.planned(id2).is_empty():
			continue
		if l.locked(g, id2) != "":
			later.append(ev)
		else:
			open_.append([l.next_date(g, id2), ev])
	open_.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var all: bool = bool(state.get("all", false))
	if l.plan.size() < Life.MAX_PLAN:
		body.add_child(Kit.section("À organiser"))
		for o: Array in open_.slice(0, 99 if all else 4):
			body.add_child(_row(hud, g, o[1] as Dictionary, int(o[0]), state))
		if all:
			for ev2: Dictionary in later:
				body.add_child(Kit.kv(String(ev2["name"]), "", Kit.SLATE_SOFT))
				body.add_child(_note("Il faut : %s." % l.locked(g, String(ev2["id"]))))
		else:
			body.add_child(Kit.button("Tout voir (%d)" % (open_.size() + later.size()), "", func() -> void:
				state["all"] = true
				hud.rerender()))
	else:
		body.add_child(_note("Trois événements sont en préparation : c'est le maximum."))
	if not l.log.is_empty():
		body.add_child(Kit.section("Souvenirs"))
		for m: Dictionary in l.log.slice(0, 3):
			var net: int = int(m["income"]) - int(m["cost"])
			body.add_child(Kit.kv("%s  %s" % [String(Life.event(String(m["id"]))["name"]), Kit.stars(int(m["stars"]))], ("+" if net >= 0 else "") + Kit.short_money(net), Kit.GREEN if net >= 0 else Kit.RED))
			body.add_child(_note(String(m["line"])))


static func _row(hud: Hud, g: Game, ev: Dictionary, date: int, state: Dictionary) -> PanelContainer:
	var id: String = String(ev["id"])
	var c: PanelContainer = Kit.card()
	var h: HBoxContainer = Kit.hbox(10)
	c.add_child(h)
	var v: VBoxContainer = Kit.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Kit.label(String(ev["name"]), "H2", true))
	v.add_child(_note("Dès le %s · %s" % [date_of(date), Kit.short_money(Life.cost_of(g, id, 1))]))
	var b: Button = Kit.button("Organiser", "", func() -> void:
		state["ev"] = id
		state["budget"] = 1
		hud.rerender())
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_meta("life", "ev_" + id)
	h.add_child(b)
	return c


static func _plan(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var l: Life = g.life
	var id: String = String(state["ev"])
	var ev: Dictionary = Life.event(id)
	var bi: int = int(state.get("budget", 1))
	body.add_child(Kit.label(String(ev["text"]), "Body", true))
	body.add_child(Kit.section("Budget"))
	var seg: Array = []
	for i: int in Life.BUDGETS.size():
		seg.append([i, String(Life.BUDGETS[i]["name"])])
	body.add_child(hud.pages._seg(seg, bi, func(k: Variant) -> void:
		state["budget"] = int(k)
		hud.rerender()))
	var cost: int = Life.cost_of(g, id, bi)
	var q: float = float(Life.BUDGETS[bi]["q"])
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.kv("Ouverture", "%s, %s" % [date_of(l.next_date(g, id)), Catalog.days(int(ev["days"]))]))
	v.add_child(Kit.kv("Public attendu", "%d par jour" % l.crowd(g, id, bi)))
	v.add_child(Kit.kv("Coût", Catalog.money(cost)))
	v.add_child(Kit.kv("Recettes attendues", "%s à %s" % [Kit.short_money(l.income(g, id, bi, maxf(0.05, q - 0.12))), Kit.short_money(l.income(g, id, bi, minf(1.0, q + 0.10)))], Kit.INK, true))
	body.add_child(c)
	body.add_child(_note("Une belle édition monte votre renommée : plus de visiteurs, logements plus demandés."))
	var err: String = l.error(g, id, bi)
	var go: Button = Kit.button("Lancer les préparatifs · %s" % Kit.short_money(cost), "Primary", func() -> void:
		var e: String = l.add(g, id, bi)
		hud.toast(e if e != "" else "C'est annoncé !", "bad" if e != "" else "good")
		if e == "":
			state.erase("ev")
		hud.rerender())
	go.disabled = err != ""
	go.set_meta("life", "go")
	body.add_child(go)
	if err != "":
		body.add_child(_note(err, Kit.BRASS_DARK))
	body.add_child(Kit.button("Retour à l'agenda", "", func() -> void:
		state.erase("ev")
		hud.rerender()))
	return {"title": String(ev["name"]), "sub": "Vie du village", "live": true}


# ---- Avis ----------------------------------------------------------------------------------------------

static func _voices(g: Game, body: VBoxContainer) -> void:
	var l: Life = g.life
	if not l.request.is_empty() and not l.request.has("closed"):
		var f: Dictionary = Life.folk(String(l.request["from"]))
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(8)
		c.add_child(v)
		var h: HBoxContainer = Kit.hbox(12)
		v.add_child(h)
		h.add_child(PagesButler.portrait(String(f["id"]), 88.0))
		var t: VBoxContainer = Kit.vbox(2)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		t.add_child(Kit.label(String(f["name"]), "H2"))
		t.add_child(_note(String(f["job"]).left(1).to_upper() + String(f["job"]).substr(1)))
		v.add_child(Kit.label("« %s »" % String((Life.ASKS[String(l.request["kind"])] as Array)[1]), "Body", true))
		v.add_child(Kit.progress(l.request_progress(g), Kit.BRASS))
		v.add_child(_note("Encore %s. Récompense : %s et une mairie contente." % [Catalog.days(int(l.request["until"]) - g.day), Catalog.money(Life.gift(g))]))
		body.add_child(c)
	else:
		body.add_child(_note("Aucune demande des habitants en ce moment." + (" Déjà %d satisfaite%s." % [l.granted, "s" if l.granted > 1 else ""] if l.granted > 0 else "")))
	body.add_child(Kit.section("Derniers avis des visiteurs"))
	if l.reviews.is_empty():
		body.add_child(_note("Pas encore d'avis : ils arrivent avec les premiers séjours."))
	for r: Dictionary in l.reviews.slice(0, 5):
		body.add_child(Kit.kv(String(r["who"]), Kit.stars(int(r["stars"])), Kit.BRASS_DARK))
		body.add_child(_note(String(r["text"])))


# ---- Champion ------------------------------------------------------------------------------------------

static func _champion(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var l: Life = g.life
	if l.champion.is_empty():
		body.add_child(_note("Soutenez un jeune du village. Ses podiums font connaître la station."))
		if g.city.domain.level < 2:
			body.add_child(_note("Il faut une station de niveau 2.", Kit.BRASS_DARK))
		for a: Dictionary in Life.CHAMPIONS:
			var id: String = String(a["id"])
			var c: PanelContainer = Kit.card()
			var h: HBoxContainer = Kit.hbox(12)
			c.add_child(h)
			h.add_child(PagesButler.portrait(id, 88.0))
			var t: VBoxContainer = Kit.vbox(3)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(t)
			t.add_child(Kit.label(String(a["name"]), "H2"))
			t.add_child(_note("%d ans · %s" % [int(a["age"]), String(a["event"])]))
			t.add_child(_note(String(a["text"])))
			var b: Button = Kit.button("Soutenir · %s / mois" % Catalog.money(int(a["wage"])), "", func() -> void:
				var err: String = l.support(g, id)
				hud.toast(err if err != "" else "%s porte vos couleurs." % String(a["name"]), "bad" if err != "" else "good")
				hud.rerender())
			b.disabled = g.city.domain.level < 2
			b.set_meta("life", "support_" + id)
			t.add_child(b)
			body.add_child(c)
		return
	var me: Dictionary = Life.athlete(String(l.champion["id"]))
	var c2: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c2.add_child(v)
	var h2: HBoxContainer = Kit.hbox(12)
	v.add_child(h2)
	h2.add_child(PagesButler.portrait(String(me["id"]), 116.0))
	var t2: VBoxContainer = Kit.vbox(3)
	t2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(t2)
	t2.add_child(Kit.label(String(me["name"]), "H2"))
	t2.add_child(_note("%d ans · %s" % [Life.age(l.champion, g), String(me["event"])]))
	t2.add_child(_note("%d victoire%s, %d podium%s" % [int(l.champion["wins"]), "s" if int(l.champion["wins"]) > 1 else "", int(l.champion["podiums"]), "s" if int(l.champion["podiums"]) > 1 else ""]))
	v.add_child(Kit.kv("Niveau", "%d / 100" % int(l.champion["form"])))
	v.add_child(Kit.progress(float(l.champion["form"]) / 100.0, Kit.SKY))
	body.add_child(c2)
	body.add_child(Kit.section("Entraînement"))
	var seg: Array = []
	for i: int in Life.TRAIN.size():
		seg.append([i, String(Life.TRAIN[i]["name"])])
	body.add_child(hud.pages._seg(seg, int(l.champion["train"]), func(k: Variant) -> void:
		l.champion["train"] = int(k)
		hud.rerender()))
	body.add_child(Kit.kv("Soutien", Catalog.money(l.champion_cost()) + " / mois"))
	body.add_child(Kit.section("Dernières courses"))
	if (l.champion["last"] as Array).is_empty():
		body.add_child(_note("La saison des courses va de décembre à mars."))
	for r: Array in (l.champion["last"] as Array):
		body.add_child(Kit.kv(String(r[0]), Life.ordinal(int(r[1])), Kit.GREEN if int(r[1]) <= 3 else Kit.INK))
	if bool(state.get("stop", false)):
		body.add_child(Kit.button("Confirmer la fin du soutien", "", func() -> void:
			l.drop_champion(g)
			state.erase("stop")
			hud.rerender()))
	else:
		body.add_child(Kit.button("Arrêter le soutien", "", func() -> void:
			state["stop"] = true
			hud.rerender()))
