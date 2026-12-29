class_name PagesResort
extends RefCounted
## Fiche « Votre domaine » : la station de ski appartient au joueur. Résultat, prix du forfait, équipements.


static func _signed(n: int) -> String:
	return ("+" if n >= 0 else "") + Catalog.money(n)


static func _tone(n: int) -> Color:
	return Kit.GREEN if n >= 0 else Kit.RED


const TINTS: Array[String] = ["2E9A4E", "2C6FD6", "D0302C", "1B1C20"]


## Les dix niveaux : pastilles franchies, en travaux, à venir.
static func ladder(d: SkiDomain) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(4)
	for i: int in SkiPlan.MAX_LEVEL:
		var n: int = i + 1
		var bg: Color = Kit.INK if n <= d.level else (Kit.GOLD if n == d.level + 1 and d.level_left > 0 else Color(Kit.INK, 0.10))
		var p: PanelContainer = PanelContainer.new()
		p.add_theme_stylebox_override("panel", Kit.flat(bg, 7, Kit.BRASS if n == d.level else Color(0, 0, 0, 0), 2 if n == d.level else 0, 2.0))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(0, 28)
		var l: Label = Kit.label(str(n), "Caption")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", Kit.PAPER if n <= d.level else Kit.SLATE_SOFT)
		p.add_child(l)
		h.add_child(p)
	return h


## Niveau suivant : contenu, coût, durée et gain estimé.
static func level_card(g: Game, d: SkiDomain, go: Callable) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(ladder(d))
	if d.level >= SkiPlan.MAX_LEVEL:
		v.add_child(Kit.label("Niveau 10 : %s" % String(SkiPlan.def(10)["name"]), "H2"))
		v.add_child(_note("Le plan est terminé. Le tracé libre reste ouvert pour vos propres remontées.", Kit.GREEN))
		return c
	var df: Dictionary = SkiPlan.def(d.level + 1)
	var h: HBoxContainer = Kit.hbox(8)
	var t: Label = Kit.label("Niveau %d : %s" % [d.level + 1, String(df["name"])], "H2", true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	v.add_child(h)
	v.add_child(_note(String(df["text"])))
	for l: Array in (df["lifts"] as Array):
		var r: HBoxContainer = Kit.hbox(6)
		var n: Label = Kit.label(String(l[3]))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		for q: int in (l[4] as Array):
			r.add_child(Kit.chip(SkiDomain.COLOR_NAMES[q], Color(TINTS[q])))
		v.add_child(r)
	if d.level_left > 0:
		v.add_child(Kit.progress(1.0 - float(d.level_left) / float(maxi(1, int(df["days"]))), Kit.GOLD))
		v.add_child(_note("Travaux en cours : ouverture dans %s." % Catalog.days(d.level_left), Kit.BRASS_DARK))
		return c
	var gain: int = SkiPlan.year_gain(d, g.city)
	v.add_child(Kit.kv("Gain estimé sur un an", _signed(gain), _tone(gain)))
	var err: String = SkiPlan.error(g, d)
	var b: Button = Kit.button("Lancer · %s · %s" % [Catalog.money(int(df["cost"])), Catalog.days(int(df["days"]))], "Primary", go)
	b.disabled = err != ""
	b.set_meta("ski_level", d.level + 1)
	v.add_child(b)
	if err != "":
		v.add_child(_note(err, Kit.RED))
	return c


## Entrée de la fiche, posée en tête de la page Station.
static func entry(hud: Hud, g: Game) -> PanelContainer:
	var d: SkiDomain = g.city.domain
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.label("VOTRE DOMAINE SKIABLE · NIVEAU %d" % d.level, "Brass"))
	v.add_child(Kit.kv("Résultat estimé sur un an", _signed(Resort.year_net(d, g.city)), _tone(Resort.year_net(d, g.city)), true))
	v.add_child(Kit.kv("Skieurs par jour ce mois-ci", str(int(Resort.month_result(d, g.city, g.month_index())["riders"]))))
	v.add_child(Kit.button("Gérer et développer", "Primary", func() -> void: hud.open_page("domain", -1)))
	return c


static func page(hud: Hud, g: Game, body: VBoxContainer) -> Dictionary:
	var d: SkiDomain = g.city.domain
	var c: City = g.city
	var m: int = g.month_index()
	var now: Dictionary = Resort.month_result(d, c, m)
	var year: int = Resort.year_net(d, c)
	body.add_child(Kit.stats_row([["Skieurs / jour", str(int(now["riders"]))], ["Ce mois-ci", Kit.short_money(int(now["net"])), _tone(int(now["net"]))], ["Sur un an", Kit.short_money(year), _tone(year)]]))
	if int(now["demand"]) > int(now["capacity"]) and int(now["capacity"]) > 0:
		body.add_child(_note("Vos remontées débordent : %d skieurs voudraient monter, %d le peuvent. Ajoutez une remontée ou montez le prix." % [int(now["demand"]), int(now["capacity"])], Kit.RED))
	if Resort.season(d, m) <= 0.0:
		body.add_child(_note("Plus de neige : les remontées sont à l'arrêt jusqu'en novembre." + ("" if Resort.has(d, "luge") else " La luge d'été les ferait tourner de juin à septembre."), Kit.BRASS_DARK))
	body.add_child(Kit.section("Votre station, niveau %d sur 10" % d.level))
	body.add_child(level_card(g, d, func() -> void:
		var e: String = SkiPlan.start(g, c, d)
		if e != "":
			hud.toast(e, "bad")
		hud.rerender()))
	# Prix du forfait.
	body.add_child(Kit.section("Prix du forfait"))
	var pc: PanelContainer = Kit.card()
	var pv: VBoxContainer = Kit.vbox(6)
	pc.add_child(pv)
	var best: int = Resort.best_price(d, c)
	var head: Label = Kit.label("", "Big")
	pv.add_child(head)
	var est: VBoxContainer = Kit.vbox(3)
	var refresh: Callable = func() -> void:
		head.text = "%d € la journée" % d.pass_price
		for ch: Node in est.get_children():
			est.remove_child(ch)
			ch.queue_free()
		var feb: Dictionary = Resort.month_result(d, c, 1)
		var yn: int = Resort.year_net(d, c)
		est.add_child(Kit.kv("Skieurs par jour en février", str(int(feb["riders"]))))
		est.add_child(Kit.kv("Résultat sur un an", _signed(yn), _tone(yn), true))
		if d.pass_price > Resort.fair_price(d) * 1.35:
			est.add_child(_note("Trop cher pour ce que le domaine propose : les skieurs vont ailleurs.", Kit.RED))
		elif d.pass_price < Resort.fair_price(d) * 0.65:
			est.add_child(_note("Bradé : beaucoup de monde, peu de recettes.", Kit.GOLD))
	var sl: HSlider = HSlider.new()
	sl.min_value = Resort.PRICE_MIN
	sl.max_value = Resort.PRICE_MAX
	sl.step = 1
	sl.value = d.pass_price
	sl.custom_minimum_size = Vector2(0, 44)
	sl.value_changed.connect(func(x: float) -> void:
		Resort.set_price(g, d, int(x))
		refresh.call())
	pv.add_child(sl)
	pv.add_child(est)
	refresh.call()
	if absi(best - d.pass_price) >= 2:
		pv.add_child(Kit.button("Prendre le prix conseillé : %d €" % best, "", func() -> void:
			Resort.set_price(g, d, best)
			hud.rerender()))
	else:
		pv.add_child(_note("C'est le prix que votre directeur des pistes conseille.", Kit.GREEN))
	body.add_child(pc)
	# Comptes.
	body.add_child(Kit.section("Comptes de %s (estimation)" % String(Catalog.MONTH_SHORT[m])))
	var ac: PanelContainer = Kit.card()
	var av: VBoxContainer = Kit.vbox(4)
	ac.add_child(av)
	av.add_child(Kit.kv("Forfaits, net de taxes", _signed(int(now["passes"])), Kit.GREEN))
	if int(now["extras"]) > 0:
		av.add_child(Kit.kv("Location, école, restaurant", _signed(int(now["extras"])), Kit.GREEN))
	av.add_child(Kit.kv("Personnel et énergie", Catalog.neg(int(now["staff"]))))
	av.add_child(Kit.kv("Damage des pistes", Catalog.neg(int(now["groom"]))))
	av.add_child(Kit.kv("Entretien", Catalog.neg(int(now["upkeep"]))))
	if int(now["promo"]) > 0:
		av.add_child(Kit.kv("Offres et publicité", Catalog.neg(int(now["promo"]))))
	av.add_child(Kit.rule())
	av.add_child(Kit.kv("Pour vous", _signed(int(now["net"])), _tone(int(now["net"])), true))
	if not d.last.is_empty():
		av.add_child(Kit.kv("Versé le mois dernier", _signed(int(d.last["net"])), _tone(int(d.last["net"]))))
	body.add_child(ac)
	body.add_child(_note("L'hiver paie l'année. Plus la station compte de lits et d'habitants, plus vos remontées se remplissent."))
	# Offres pour les journées de ski.
	body.add_child(Kit.section("Offres du moment · %d sur %d" % [d.offers.size(), Resort.MAX_OFFERS]))
	var trips: Dictionary = Resort.day_trips(d, 1, d.pass_price)
	if int(trips["want"]) > 0:
		var tc: PanelContainer = Kit.card()
		var tv: VBoxContainer = Kit.vbox(4)
		tc.add_child(tv)
		tv.add_child(Kit.kv("Skieurs à la journée en février", str(int(trips["want"])), Kit.SLATE, true))
		tv.add_child(Kit.kv("Places de parking", "%d, pour %d skieurs" % [Resort.spots(d), int(trips["room"])], _tone(int(trips["room"]) - int(trips["want"]))))
		if int(trips["want"]) > int(trips["room"]):
			tv.add_child(_note("%d skieurs font demi-tour faute de place : agrandissez le parking." % (int(trips["want"]) - int(trips["room"])), Kit.RED))
		body.add_child(tc)
	for o: Dictionary in Resort.OFFERS:
		body.add_child(_offer(hud, g, d, o))
	# Développer.
	body.add_child(Kit.section("Au pied des pistes"))
	for u: Dictionary in Resort.UPGRADES:
		if u.has("front") or String(u["id"]) in ["rental", "school"]:
			body.add_child(_upgrade(hud, g, d, u))
	body.add_child(Kit.section("Sur la montagne"))
	for u2: Dictionary in Resort.UPGRADES:
		if not (u2.has("front") or String(u2["id"]) in ["rental", "school"]):
			body.add_child(_upgrade(hud, g, d, u2))
	body.add_child(Kit.button("Voir le film du domaine", "", func() -> void: hud.film_asked.emit()))
	body.add_child(Kit.button("Tracer moi-même une remontée", "", func() -> void:
		if hud.guide != null:
			hud.guide.bm.ski_mode.mode = "telesiege"
			hud.guide._tool("ski")))
	return {"title": "Votre domaine", "sub": "Niveau %d · %d remontée%s · %d piste%s" % [d.level, d.lifts.size(), "s" if d.lifts.size() > 1 else "", d.pistes.size(), "s" if d.pistes.size() > 1 else ""], "live": true}


static func _offer(hud: Hud, g: Game, d: SkiDomain, o: Dictionary) -> PanelContainer:
	var id: String = String(o["id"])
	var on: bool = d.offers.has(id)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(4)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(8)
	var n: Label = Kit.label(String(o["name"]), "H2")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	if on:
		h.add_child(Kit.chip("En cours", Kit.GREEN))
	v.add_child(h)
	v.add_child(_note(String(o["text"])))
	var gain: int = Resort.offer_gain(d, g.city, id)
	v.add_child(Kit.kv("Effet sur un an" if not on else "Rapporte sur un an", _signed(gain), _tone(gain)))
	var err: String = Resort.offer_error(d, id)
	var b: Button = Kit.button("Arrêter" if on else "Proposer", "", func() -> void:
		var e: String = Resort.toggle_offer(g, d, id)
		if e != "":
			hud.toast(e, "bad")
		hud.rerender())
	b.disabled = err != ""
	b.set_meta("offer", id)
	v.add_child(b)
	if err != "":
		v.add_child(_note(err, Kit.BRASS_DARK))
	return c


static func _upgrade(hud: Hud, g: Game, d: SkiDomain, u: Dictionary) -> PanelContainer:
	var id: String = String(u["id"])
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(4)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(8)
	var n: Label = Kit.label(String(u["name"]), "H2")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	if d.works.has(id):
		h.add_child(Kit.chip("Ouvert", Kit.GREEN) if Resort.has(d, id) else Kit.chip("Travaux · %d j" % int(d.works[id]), Kit.GOLD))
	v.add_child(h)
	v.add_child(_note(String(u["blurb"])))
	if d.works.has(id):
		return c
	var gain: int = Resort.upgrade_gain(d, g.city, id)
	v.add_child(Kit.kv("Gain estimé sur un an", _signed(gain), _tone(gain)))
	var err: String = Resort.upgrade_error(g, d, id)
	var b: Button = Kit.button("%s · %s" % [Catalog.money(Resort.upgrade_cost(d, id)), Catalog.days(int(u["days"]))], "", func() -> void:
		var e: String = Resort.build_upgrade(g, d, id)
		if e != "":
			hud.toast(e, "bad")
		hud.rerender())
	b.disabled = err != ""
	b.set_meta("upgrade", id)
	v.add_child(b)
	if err != "":
		v.add_child(_note(err, Kit.RED))
	return c


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l
