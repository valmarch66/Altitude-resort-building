class_name PagesEmpire
extends RefCounted
## « Votre empire » (étape 11) : projets de prestige, vente de terrains, alliances et fusions (sim/prestige.gd, sim/empire.gd).

const TABS: Array = [["prestige", "Prestige"], ["terrains", "Terrains"], ["allies", "Alliances"], ["fusions", "Fusions"]]


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _do(hud: Hud, err: String, ok: String) -> void:
	hud.toast(err if err != "" else ok, "bad" if err != "" else "good")
	hud.rerender()


## Une phrase : ce qui attend une décision, sinon où l'on en est.
static func status(g: Game) -> String:
	for k: Variant in g.prestige.built:
		if bool((g.prestige.built[k] as Dictionary)["wait"]):
			return "%s : chantier arrêté, une tranche à payer." % String(Prestige.item(String(k))["name"])
	if not g.empire.sale.is_empty():
		return "Vente de terrains dans %s." % Catalog.days(maxi(1, int(g.empire.sale["day"]) - g.day))
	if not g.prestige.built.is_empty():
		return "%d monument%s, %d alliance%s." % [g.prestige.built.size(), "s" if g.prestige.built.size() > 1 else "", g.empire.count("paix"), "s" if g.empire.count("paix") > 1 else ""]
	return "Monuments, alliances, fusions et ventes de terrains."


static func entry(hud: Hud, g: Game) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	v.add_child(Kit.label("VOTRE EMPIRE", "Brass"))
	var sale: bool = not g.empire.sale.is_empty()
	v.add_child(_note(status(g), Kit.BRASS_DARK if sale else Kit.SLATE_SOFT))
	var b: Button = Kit.button("Participer à la vente de terrains" if sale else "Voir les grands projets", "Primary", func() -> void: hud.open_page("empire", -1, {"tab": "terrains" if sale else "prestige"}))
	b.set_meta("empire", "open")
	v.add_child(b)
	return c


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var tab: String = String(state.get("tab", "prestige"))
	body.add_child(hud.pages._seg(TABS, tab, func(k: Variant) -> void:
		state["tab"] = String(k)
		hud.rerender()))
	match tab:
		"terrains":
			_lands(hud, g, body)
		"allies":
			_allies(hud, g, body)
		"fusions":
			_mergers(hud, g, state, body)
		_:
			_prestige(hud, g, body)
	return {"title": "Votre empire", "sub": status(g), "live": tab != "terrains" or g.empire.sale.is_empty()}


# ---- Prestige --------------------------------------------------------------------------------------------

static func _prestige(hud: Hud, g: Game, body: VBoxContainer) -> void:
	for it: Dictionary in Prestige.ITEMS:
		var id: String = String(it["id"])
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(7)
		c.add_child(v)
		v.add_child(PagesFirms.picture(id, 176.0))
		var there: bool = g.prestige.exists(id)
		v.add_child(Kit.kv(String(it["name"]), "à vous" if there else Kit.short_money(Prestige.cost(g, id)), Kit.GREEN if there else Kit.INK, true))
		if there:
			_monument(g, id, v)
		else:
			v.add_child(_note(String(it["effect"])))
			v.add_child(Kit.kv("Rapporte par an", "+" + Kit.short_money(Prestige.year(g, id)), Kit.GREEN))
			var ok: bool = true
			for cond: Array in g.prestige.conditions(g, id):
				ok = ok and bool(cond[1])
				var h: HBoxContainer = Kit.hbox(8)
				h.add_child(PagesWealth.dot(Kit.GREEN if bool(cond[1]) else Kit.LINE))
				var l: Label = Kit.label(String(cond[0]), "Small", true)
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.add_theme_color_override("font_color", Kit.INK if bool(cond[1]) else Kit.SLATE_SOFT)
				h.add_child(l)
				v.add_child(h)
			var first: int = Prestige.slice(Prestige.cost(g, id), 0)
			var b: Button = Kit.button("Choisir l'emplacement · %s" % Kit.short_money(first), "Primary", func() -> void:
				var p: int = Prestige.spot(g)
				if p < 0:
					hud.toast("Aucune parcelle libre au bord d'une rue.", "info")
				else:
					hud.site_asked.emit(id, p))
			b.disabled = not ok or g.cash < first
			b.set_meta("prestige", id)
			v.add_child(b)
			if ok and g.cash < first:
				v.add_child(_note("Première tranche : il vous manque %s." % Catalog.money(first - g.cash), Kit.BRASS_DARK))
			elif ok:
				v.add_child(_note("Trois tranches de %s : au départ, au tiers et aux deux tiers du chantier." % Kit.short_money(first)))
		body.add_child(c)


static func _monument(g: Game, id: String, v: VBoxContainer) -> void:
	var e: Dictionary = g.prestige.built[id]
	if g.prestige.is_open(g, id):
		v.add_child(Kit.stats_row([["Par an", "+" + Kit.short_money(Prestige.year(g, id))], ["Dernier mois", Kit.short_money(int(e["last"]))], ["Depuis le début", Kit.short_money(int(e["got"]))]]))
		return
	v.add_child(Kit.progress(g.city.civic_progress(int(e["p"])), Kit.RED if bool(e["wait"]) else Kit.BRASS))
	var left: int = int(g.city.civic_at(int(e["p"])).get("left", 0))
	if bool(e["wait"]):
		v.add_child(_note("Chantier arrêté : la tranche de %s attend sur votre compte." % Kit.short_money(Prestige.slice(int(e["cost"]), int(e["paid"]))), Kit.RED))
	else:
		v.add_child(_note("%s · ouverture dans %s · %d tranche%s sur 3 payée%s." % [Prestige.PHASES[g.prestige.phase(g, id)], Catalog.days(left), int(e["paid"]), "s" if int(e["paid"]) > 1 else "", "s" if int(e["paid"]) > 1 else ""]))


# ---- Terrains --------------------------------------------------------------------------------------------

static func _lands(hud: Hud, g: Game, body: VBoxContainer) -> void:
	var o: Empire = g.empire
	if o.sale.is_empty():
		var c0: PanelContainer = Kit.card()
		var v0: VBoxContainer = Kit.vbox(6)
		c0.add_child(v0)
		v0.add_child(Kit.label("Pas de vente en ce moment", "H2"))
		v0.add_child(_note("La commune met régulièrement en vente deux ou trois parcelles voisines, sous leur prix. %s" % (
			"Prochaine vente dans %s environ." % Catalog.days(maxi(1, o.next_sale - g.day)) if g.city.tier >= 1 else "Cela commence au rang Village.")))
		body.add_child(c0)
	else:
		_sale(hud, g, body)
	if not o.history.is_empty():
		body.add_child(Kit.section("Ventes passées"))
		for t: String in o.history:
			body.add_child(_note(t))


static func _sale(hud: Hud, g: Game, body: VBoxContainer) -> void:
	var o: Empire = g.empire
	var ps: Array = o.sale["ps"]
	var v0: int = Empire.lots_value(g, ps)
	var price: int = int(o.sale["price"])
	var lead: int = int(o.sale["lead"])
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label("%d parcelles voisines" % ps.size(), "H2"))
	v.add_child(_note("%s, au bord d'une rue." % String(Quarters.NAMES[Quarters.at(int(ps[0]))])))
	v.add_child(Kit.stats_row([["Valeur", Kit.short_money(v0)], ["Mise à prix", Kit.short_money(int(o.sale["start"]))], ["Enchère", Kit.short_money(price) if lead >= 0 else "aucune"]]))
	body.add_child(c)
	var who: PanelContainer = Kit.card("Ink")
	var wv: VBoxContainer = Kit.vbox(3)
	who.add_child(wv)
	var turn: Label = Kit.label("VOUS MENEZ" if lead == 0 else ("À VOUS D'OUVRIR" if lead < 0 else "%s MÈNE" % o.leader_name().to_upper()), "Brass")
	turn.add_theme_color_override("font_color", Kit.GOLD.lightened(0.25))
	wv.add_child(turn)
	var big: Label = Kit.label(Catalog.money(price if lead >= 0 else int(o.sale["start"])), "Big")
	big.add_theme_color_override("font_color", Color("8FD6A8") if lead == 0 else Kit.CREAM)
	wv.add_child(big)
	var log_: Array = o.sale["log"]
	for i: int in range(maxi(0, log_.size() - 3), log_.size()):
		wv.add_child(Kit.label(String(log_[i]), "Light", true))
	body.add_child(who)
	if lead == 0:
		var win: Button = Kit.button("Signer · %s" % Catalog.money(price), "Accent", func() -> void:
			o.close_sale(g)
			hud.toast("Adjugé, les terrains sont à vous.", "good")
			hud.rerender())
		win.set_meta("land_sale", "sign")
		body.add_child(win)
		body.add_child(_note("Plus personne ne suit. Vous payez moins que la valeur." if price <= v0 else "Plus personne ne suit, mais vous payez plus que la valeur.", Kit.GREEN if price <= v0 else Kit.BRASS_DARK))
		return
	var err: String = o.bid_error(g)
	var nx: int = o.next_price()
	var b: Button = Kit.button("Enchérir à %s" % Catalog.money(nx), "Primary", func() -> void:
		var e: String = o.bid(g)
		if e != "":
			hud.toast(e, "bad")
		hud.rerender())
	b.disabled = err != ""
	b.set_meta("land_sale", "bid")
	body.add_child(b)
	if err != "":
		body.add_child(_note(err, Kit.BRASS_DARK))
	elif nx > v0:
		body.add_child(_note("Vous dépasseriez la valeur du terrain.", Kit.RED))
	else:
		body.add_child(_note("Encore %s sous la valeur." % Catalog.money(v0 - nx), Kit.GREEN))
	if bool(o.sale["live"]):
		body.add_child(Kit.button("Laisser partir", "", func() -> void:
			o.close_sale(g)
			hud.rerender()))
	else:
		body.add_child(_note("La vente se tient dans %s. Sans enchère de votre part, un concurrent peut tout prendre." % Catalog.days(maxi(1, int(o.sale["day"]) - g.day))))


# ---- Alliances -------------------------------------------------------------------------------------------

static func _allies(hud: Hud, g: Game, body: VBoxContainer) -> void:
	var o: Empire = g.empire
	var parts: Array[String] = []
	if o.rebate() > 0.0:
		parts.append("chantiers −%s" % Catalog.pct(o.rebate()))
	if o.tour() > 0.0:
		parts.append("touristes +%s" % Catalog.pct(o.tour()))
	body.add_child(_note("Vos alliances : %s." % ", ".join(parts) if not parts.is_empty() else "Un dîner réchauffe les relations. Un pacte écarte un rival de vos enchères, puis ouvre d'autres accords.", Kit.GREEN if not parts.is_empty() else Kit.SLATE_SOFT))
	for i: int in Rivals.total(g):
		if g.rivals.active(g, i):
			body.add_child(_ally(hud, g, i))


static func _ally(hud: Hud, g: Game, i: int) -> PanelContainer:
	var o: Empire = g.empire
	var r: Dictionary = Rivals.who(i)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(11)
	h.add_child(PagesButler.portrait(String(r["id"]), 64.0))
	var t: VBoxContainer = Kit.vbox(3)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(Kit.label(String(r["lead"]), "H2"))
	t.add_child(Kit.kv(Rivals.mood_name(g.rivals.mood[i]), str(g.rivals.mood[i]), PagesRivals._mood_col(g.rivals.mood[i])))
	t.add_child(Kit.progress(float(g.rivals.mood[i]) / 100.0, PagesRivals._mood_col(g.rivals.mood[i])))
	h.add_child(t)
	v.add_child(h)
	var next: String = ""
	for d: Dictionary in Empire.PACTS:
		var k: String = String(d["id"])
		var p: Dictionary = o.pact(i, k)
		if not p.is_empty():
			v.add_child(Kit.kv(String(d["name"]), "encore %s" % Catalog.days(int(p["until"]) - g.day), Kit.GREEN))
		elif next == "":
			next = k
	if next != "":
		var nd: Dictionary = Empire.pact_def(next)
		var err: String = o.pact_error(g, i, next)
		var b: Button = Kit.button("%s · %s" % [String(nd["name"]), Kit.short_money(Empire.pact_cost(g, next))], "Primary" if err == "" else "", func() -> void: _do(hud, o.sign_pact(g, i, next), "Accord signé."))
		b.disabled = err != ""
		b.set_meta("pact", "%s_%s" % [String(r["id"]), next])
		v.add_child(b)
		v.add_child(_note(err if err != "" else String(nd["text"]), Kit.BRASS_DARK if err != "" else Kit.SLATE_SOFT))
	if g.rivals.mood[i] < 90:
		var ie: String = o.invite_error(g, i)
		var ib: Button = Kit.button("L'inviter à dîner · %s" % Kit.short_money(Empire.INVITE_COST), "", func() -> void: _do(hud, o.invite(g, i), "Belle soirée."))
		ib.disabled = ie != ""
		ib.set_meta("invite", String(r["id"]))
		v.add_child(ib)
	return c


# ---- Fusions ---------------------------------------------------------------------------------------------

static func _mergers(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var o: Empire = g.empire
	if not o.minors.is_empty():
		body.add_child(Kit.section("Vos associés"))
		for k: int in o.minors.size():
			var m: Dictionary = o.minors[k]
			var mc: PanelContainer = Kit.card()
			var mv: VBoxContainer = Kit.vbox(6)
			mc.add_child(mv)
			mv.add_child(Kit.kv(String(m["name"]), "touche %s / an" % Kit.short_money(int(float(int(m["part"])) * Empire.MINOR_YIELD)), Kit.INK, true))
			var mb: Button = Kit.button("Racheter ses parts · %s" % Kit.short_money(int(m["part"])), "", func() -> void: _do(hud, o.buy_out(g, k), "Vous êtes seul aux commandes."))
			mb.disabled = g.cash < int(m["part"])
			mv.add_child(mb)
			body.add_child(mc)
	body.add_child(Kit.section("Réunir vos entreprises"))
	for d: Dictionary in Empire.GROUPS:
		var id: String = String(d["id"])
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(6)
		c.add_child(v)
		var names: Array[String] = []
		for f: Variant in (d["firms"] as Array):
			names.append(String(Firms.item(String(f))["short"]))
		var done: bool = o.groups.has(id)
		v.add_child(Kit.kv(String(d["name"]), "réunies" if done else "+%s / an" % Kit.short_money(o.group_gain(g, id)), Kit.GREEN, true))
		v.add_child(_note("%s. %s" % [" et ".join(names), String(d["text"])]))
		if not done:
			var err: String = o.group_error(g, id)
			var b: Button = Kit.button("Réunir · %s" % Kit.short_money(int(d["cost"])), "", func() -> void: _do(hud, o.unite(g, id), "Une seule maison désormais."))
			b.disabled = err != ""
			b.set_meta("unite", id)
			v.add_child(b)
			if err != "":
				v.add_child(_note(err, Kit.BRASS_DARK))
		body.add_child(c)
	body.add_child(Kit.section("Fusionner avec un concurrent"))
	body.add_child(_note("Vous payez 40 % comptant. Le patron garde le reste en parts et touche un dividende chaque année."))
	for i: int in Rivals.total(g):
		if g.rivals.active(g, i) and g.rivals.assets(g, i) >= 50000:
			body.add_child(_merge(hud, g, i, state))


static func _merge(hud: Hud, g: Game, i: int, state: Dictionary) -> PanelContainer:
	var o: Empire = g.empire
	var r: Dictionary = Rivals.who(i)
	var t: Dictionary = o.merge_terms(g, i)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(11)
	h.add_child(PagesButler.portrait(String(r["id"]), 56.0))
	var tv: VBoxContainer = Kit.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(Kit.label(String(r["name"]), "H2", true))
	tv.add_child(_note("Biens et entreprises : %s" % Kit.short_money(int(t["value"]))))
	h.add_child(tv)
	v.add_child(h)
	var err: String = o.merge_error(g, i)
	var armed: bool = int(state.get("armed", -1)) == i
	if err == "":
		v.add_child(Kit.kv("Dividende à verser", "%s / an" % Kit.short_money(int(t["year"]))))
	var b: Button = Kit.button("Confirmer la fusion" if armed else "Fusionner · %s comptant" % Kit.short_money(int(t["cash"])), "Accent" if armed else "", func() -> void:
		if not armed:
			state["armed"] = i
			hud.rerender()
			return
		state.erase("armed")
		_do(hud, o.merge(g, i), "Fusion signée."))
	b.disabled = err != ""
	b.set_meta("merge", String(r["id"]))
	v.add_child(b)
	if err != "":
		v.add_child(_note(err, Kit.BRASS_DARK))
	return c
