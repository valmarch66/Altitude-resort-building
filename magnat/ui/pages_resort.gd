class_name PagesResort
extends RefCounted
## Fiche « Votre domaine » : la station de ski appartient au joueur. Résultat, prix du forfait, équipements.


static func _signed(n: int) -> String:
	return ("+" if n >= 0 else "") + Catalog.money(n)


static func _tone(n: int) -> Color:
	return Kit.GREEN if n >= 0 else Kit.RED


## Entrée de la fiche, posée en tête de la page Station.
static func entry(hud: Hud, g: Game) -> PanelContainer:
	var d: SkiDomain = g.city.domain
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.label("VOTRE DOMAINE SKIABLE", "Brass"))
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
	av.add_child(Kit.rule())
	av.add_child(Kit.kv("Pour vous", _signed(int(now["net"])), _tone(int(now["net"])), true))
	if not d.last.is_empty():
		av.add_child(Kit.kv("Versé le mois dernier", _signed(int(d.last["net"])), _tone(int(d.last["net"]))))
	body.add_child(ac)
	body.add_child(_note("L'hiver paie l'année. Plus la station compte de lits et d'habitants, plus vos remontées se remplissent."))
	# Développer.
	body.add_child(Kit.button("Voir le film du domaine", "", func() -> void: hud.film_asked.emit()))
	body.add_child(Kit.section("Développer le domaine"))
	body.add_child(Kit.button("Ouvrir une remontée ou une piste", "Primary", func() -> void:
		if hud.guide != null:
			hud.guide._tool("ski")))
	for u: Dictionary in Resort.UPGRADES:
		body.add_child(_upgrade(hud, g, d, u))
	return {"title": "Votre domaine", "sub": "%d remontée%s · %d piste%s" % [d.lifts.size(), "s" if d.lifts.size() > 1 else "", d.pistes.size(), "s" if d.pistes.size() > 1 else ""], "live": true}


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
	var b: Button = Kit.button("%s · %s" % [Catalog.money(int(u["cost"])), Catalog.days(int(u["days"]))], "", func() -> void:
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
