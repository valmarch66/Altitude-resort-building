class_name PagesButler
extends RefCounted
## Le majordome (sim/butler.gd) : carte en tête de « Mes biens » et fiche de ses consignes.


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _is_on(g: Game) -> bool:
	return bool(g.butler["on"])


static func todo_text(g: Game) -> String:
	var t: Dictionary = Butler.todo(g)
	var parts: Array[String] = []
	if int(t["free"]) > 0:
		parts.append("%d à louer" % int(t["free"]))
	if int(t["price"]) > 0:
		parts.append("%d loyer%s à revoir" % [int(t["price"]), "s" if int(t["price"]) > 1 else ""])
	if int(t["care"]) > 0:
		parts.append("%d à rénover" % int(t["care"]))
	return ", ".join(PackedStringArray(parts))


static func _switch(hud: Hud, g: Game) -> Button:
	var on: bool = _is_on(g)
	return Kit.button("Reprendre la main" if on else "Confier mes locations", "Ghost" if on else "Primary", func() -> void:
		Butler.hire(g, not on)
		hud.toast("Le majordome gère vos locations." if not on else "Vous gérez à nouveau vos locations.", "good")
		hud.rerender())


static func card(hud: Hud, g: Game) -> PanelContainer:
	var on: bool = _is_on(g)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(8)
	var n: Label = Kit.label("Majordome", "H2")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	h.add_child(Kit.chip("En service" if on else "Disponible", Kit.GREEN if on else Kit.SLATE_SOFT))
	v.add_child(h)
	var todo: String = todo_text(g)
	if on:
		var log: Array = g.butler["log"]
		v.add_child(_note(String((log[0] as Dictionary)["text"]) if not log.is_empty() else "Tout est à jour."))
		v.add_child(Kit.button("Ses consignes et son journal", "", func() -> void: hud.open_page("butler", -1)))
	else:
		v.add_child(_note("Il loue vos biens libres, met les loyers à jour, entretient et renégocie vos prêts. %s par mois et %d %% des loyers." % [Catalog.money(Butler.WAGE), int(round(Butler.FEE * 100.0))]))
		if todo != "":
			v.add_child(_note("À faire en ce moment : %s." % todo, Kit.BRASS_DARK))
		v.add_child(_switch(hud, g))
		v.add_child(Kit.button("Voir ses consignes", "Ghost", func() -> void: hud.open_page("butler", -1)))
	return c


static func page(hud: Hud, g: Game, body: VBoxContainer) -> Dictionary:
	var on: bool = _is_on(g)
	var todo: String = todo_text(g)
	body.add_child(_note("Il passe chaque jour pour les biens libres, et fait le tour complet au début du mois."))
	body.add_child(_switch(hud, g))
	body.add_child(Kit.section("Ses consignes"))
	for o: Dictionary in Butler.ORDERS:
		var id: String = String(o["id"])
		var act: bool = bool(g.butler[id])
		var c: PanelContainer = Kit.card()
		var h: HBoxContainer = Kit.hbox(8)
		c.add_child(h)
		var tv: VBoxContainer = Kit.vbox(1)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(Kit.label(String(o["name"]), "H2"))
		tv.add_child(_note(String(o["blurb"])))
		h.add_child(tv)
		var b: Button = Kit.button("Oui" if act else "Non", "Seg", func() -> void:
			g.butler[id] = not act
			if on and not act:
				Butler.round_trip(g)
			hud.rerender())
		b.toggle_mode = true
		b.set_pressed_no_signal(act)
		b.custom_minimum_size = Vector2(64, 44)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		body.add_child(c)
	body.add_child(Kit.section("Trésorerie à ne pas entamer"))
	var row: HBoxContainer = Kit.hbox(6)
	for amount: int in [0, 50000, 100000, 250000]:
		var val: int = amount
		var rb: Button = Kit.button(Kit.short_money(amount) if amount > 0 else "Aucune", "Seg", func() -> void:
			g.butler["reserve"] = val
			hud.rerender())
		rb.toggle_mode = true
		rb.set_pressed_no_signal(int(g.butler["reserve"]) == amount)
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rb)
	body.add_child(row)
	body.add_child(_note("Il ne lance ni travaux ni renégociation si votre trésorerie devait passer sous ce montant."))
	if todo != "":
		body.add_child(_note(("Encore à traiter : %s." if on else "À faire en ce moment : %s.") % todo, Kit.BRASS_DARK))
	body.add_child(Kit.section("Son journal"))
	var log: Array = g.butler["log"]
	if log.is_empty():
		body.add_child(_note("Rien pour l'instant."))
	else:
		var jc: PanelContainer = Kit.card()
		var jv: VBoxContainer = Kit.vbox(7)
		jc.add_child(jv)
		for i: int in mini(12, log.size()):
			var e: Dictionary = log[i]
			var ago: int = g.day - int(e["day"])
			jv.add_child(Kit.label(String(e["text"]), "Small", true))
			jv.add_child(_note("aujourd'hui" if ago <= 0 else "il y a %d jour%s" % [ago, "s" if ago > 1 else ""]))
		body.add_child(jc)
	return {"title": "Majordome", "sub": "%d bien%s confié%s" % [_count(g), "s" if _count(g) > 1 else "", "s" if _count(g) > 1 else ""] if on else "Pas encore en service", "live": true}


static func _count(g: Game) -> int:
	var n: int = 0
	for l: Lot in g.my_lots():
		if Butler.handles(g, l):
			n += 1
	return n
