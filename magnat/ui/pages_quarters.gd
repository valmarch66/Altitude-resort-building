class_name PagesQuarters
extends RefCounted
## « Les quartiers » (sim/quarters.gd) : la cote de chacun, ce qui lui manque, le quartier favorisé et ses embellissements.


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


## Étoiles pleines, la dernière en transparence selon la fraction.
static func stars(v: float, size: float = 16.0) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(2)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i: int in 5:
		var full: bool = v >= float(i) + 0.75
		var ic: Control = Icon.make("star" if v > float(i) + 0.25 else "star_empty", Kit.GOLD if full else (Color(Kit.GOLD, 0.55) if v > float(i) + 0.25 else Kit.LINE), size)
		h.add_child(ic)
	return h


static func entry(hud: Hud, g: Game) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	v.add_child(Kit.label("LES QUARTIERS", "Brass"))
	var best: String = "centre"
	for q: String in Quarters.IDS:
		if g.quarters.stars(q) > g.quarters.stars(best):
			best = q
	v.add_child(Kit.kv("Favorisé", String(Quarters.NAMES[g.quarters.focus]) if g.quarters.focus != "" else "aucun", Kit.INK, true))
	v.add_child(_note("Plus un quartier est équipé, plus le terrain y vaut cher." if g.quarters.stars(best) < 1.0 else "Le mieux coté : %s." % String(Quarters.NAMES[best])))
	var b: Button = Kit.button("Développer un quartier", "Primary", func() -> void: hud.open_page("quarters", -1, {}))
	b.set_meta("quarters", "open")
	v.add_child(b)
	return c


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	if state.has("q"):
		return _one(hud, g, String(state["q"]), body)
	var list: Array[String] = Quarters.IDS.duplicate()
	list.sort_custom(func(a: String, b: String) -> bool: return g.quarters.stars(a) > g.quarters.stars(b))
	for q: String in list:
		body.add_child(_row(hud, g, q, state))
	body.add_child(_note("La cote suit les services, les parcs, les commerces, les transports et la vie du quartier. Chaque étoile ajoute 3 % au prix du terrain."))
	return {"title": "Les quartiers", "sub": "Favorisé : %s" % (String(Quarters.NAMES[g.quarters.focus]) if g.quarters.focus != "" else "aucun"), "live": true}


## Prix moyen d'un terrain, ou « à ouvrir » tant qu'aucune rue ne dessert le quartier.
static func _price(g: Game, q: String) -> String:
	var v: int = Quarters.land_price(g, q)
	return Kit.short_money(v) if v > 0 else "sans rue"


static func _row(hud: Hud, g: Game, q: String, state: Dictionary) -> Button:
	var b: Button = Button.new()
	b.theme_type_variation = "Row"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 84)
	var h: HBoxContainer = Kit.hbox(11)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -12
	h.offset_top = 9
	h.offset_bottom = -9
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar: ColorRect = ColorRect.new()
	bar.color = Kit.DISTRICT_COLORS[Catalog.district_index(q)]
	bar.custom_minimum_size = Vector2(5, 48)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(bar)
	var v: VBoxContainer = Kit.vbox(4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Label = Kit.label(String(Quarters.NAMES[q]), "H2")
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(t)
	v.add_child(stars(g.quarters.stars(q)))
	if q == g.quarters.focus:
		var f: Label = Kit.label("Favorisé par la commune", "Caption")
		f.add_theme_color_override("font_color", Kit.GREEN)
		v.add_child(f)
	h.add_child(v)
	var w: VBoxContainer = Kit.vbox(0)
	w.alignment = BoxContainer.ALIGNMENT_CENTER
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pr: Label = Kit.label(_price(g, q), "H2")
	pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	w.add_child(pr)
	var s: Label = Kit.label("le terrain" if Quarters.land_price(g, q) > 0 else "à desservir", "Caption")
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	w.add_child(s)
	h.add_child(w)
	b.add_child(h)
	b.set_meta("quarter", q)
	b.pressed.connect(func() -> void:
		state.erase("q")
		hud.open_page("quarters", -1, {"q": q}))
	return b


static func _one(hud: Hud, g: Game, q: String, body: VBoxContainer) -> Dictionary:
	var o: Quarters = g.quarters
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label(String(Quarters.TEXTS[q]), "Small", true))
	v.add_child(stars(o.stars(q), 26.0))
	v.add_child(Kit.stats_row([["Un terrain", _price(g, q)], ["Avantage", "+" + Catalog.pct(o.lift(q) - 1.0)], ["À vendre", str(Quarters.free_land(g, q))]]))
	body.add_child(c)
	# Le favoriser
	var err: String = o.focus_error(g, q)
	if q == o.focus:
		body.add_child(_note("La commune favorise ce quartier : les promoteurs y bâtissent d'abord et sa cote monte plus vite.", Kit.GREEN))
	else:
		var fb: Button = Kit.button("Favoriser ce quartier", "Primary", func() -> void: _do(hud, o.set_focus(g, q), "Les promoteurs regardent par ici."))
		fb.disabled = err != ""
		fb.set_meta("quarters", "focus")
		body.add_child(fb)
		body.add_child(_note(err if err != "" else "Les promoteurs y bâtiront d'abord et sa cote montera plus vite.", Kit.BRASS_DARK if err != "" else Kit.SLATE_SOFT))
	# Ce qui fait la cote
	var p: Dictionary = o.parts(g, q)
	body.add_child(Kit.section("Ce qui fait sa valeur"))
	var pc: PanelContainer = Kit.card()
	var pv: VBoxContainer = Kit.vbox(5)
	pc.add_child(pv)
	for k: Array in Quarters.PARTS:
		var x: float = float(p[k[0]])
		pv.add_child(Kit.kv(String(k[1]), Catalog.pct(x), Kit.GREEN if x >= 0.6 else (Kit.INK if x >= 0.25 else Kit.RED)))
		pv.add_child(Kit.progress(x, Kit.GREEN if x >= 0.6 else Kit.GOLD))
	pv.add_child(_note(Quarters.advice(p)))
	body.add_child(pc)
	# Embellir
	body.add_child(Kit.section("Embellir"))
	var mine: int = Quarters.holdings(g, q)
	for w: Dictionary in Quarters.options(q):
		body.add_child(_work(hud, g, q, w, mine))
	return {"title": String(Quarters.NAMES[q]), "sub": "Vos biens ici : %s" % Kit.short_money(mine), "live": true}


static func _work(hud: Hud, g: Game, q: String, w: Dictionary, mine: int) -> PanelContainer:
	var o: Quarters = g.quarters
	var id: String = String(w["id"])
	var d: Dictionary = o.works.get(q, {}) as Dictionary
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.kv(String(w["name"]), "+" + Catalog.pct(float(w["lift"])), Kit.GREEN, true))
	v.add_child(_note(String(w["text"])))
	if d.has(id) and int(d[id]) <= 0:
		v.add_child(_note("Fait.", Kit.GREEN))
	elif d.has(id):
		v.add_child(Kit.progress(1.0 - float(int(d[id])) / float(int(w["days"])), Kit.BRASS))
		v.add_child(_note("Encore %s de travaux." % Catalog.days(int(d[id]))))
	else:
		var err: String = o.work_error(g, q, id)
		if mine > 0:
			v.add_child(_note("Vos biens ici y gagneraient environ %s." % Kit.short_money(int(float(mine) * float(w["lift"]) * 0.75))))
		var b: Button = Kit.button("Lancer · %s" % Kit.short_money(int(w["cost"])), "", func() -> void: _do(hud, o.start_work(g, q, id), "Travaux lancés."))
		b.disabled = err != ""
		b.set_meta("quarter_work", id)
		v.add_child(b)
		if err != "":
			v.add_child(_note(err, Kit.BRASS_DARK))
	return c


static func _do(hud: Hud, err: String, ok: String) -> void:
	hud.toast(err if err != "" else ok, "bad" if err != "" else "good")
	hud.rerender()
