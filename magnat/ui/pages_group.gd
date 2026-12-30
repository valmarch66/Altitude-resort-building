class_name PagesGroup
extends RefCounted
## Le groupe : villages, répartition des fonds, liaisons, services communs (sim/region.gd) et secteurs du village (sim/sectors.gd).


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _signed(v: int) -> String:
	return ("+" if v >= 0 else "") + Catalog.money(v)


static func _tone(v: int) -> Color:
	return Kit.GREEN if v >= 0 else Kit.RED


static func _tell(hud: Hud, err: String) -> void:
	if err != "":
		hud.toast(err, "bad")


## Entrée de la page Station : la carte, et les secteurs autour du village.
static func entry(hud: Hud, g: Game) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label("LA RÉGION", "Brass"))
	v.add_child(PagesFirms.framed("res://assets/region/carte.webp", 116.0))
	var n: int = g.region.opened(g).size()
	var h: HBoxContainer = Kit.hbox(8)
	var a: Button = Kit.button("Carte · %d village%s" % [n, "s" if n > 1 else ""], "", func() -> void: hud.open_map())
	var b: Button = Kit.button("Secteurs · %d / %d" % [g.city.sectors.size(), Sectors.LIST.size()], "", func() -> void: hud.open_page("sectors", -1, {}))
	for x: Button in [a, b]:
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(x)
	v.add_child(h)
	return c


# =============================================================================================
# Le groupe
# =============================================================================================

static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var r: Region = g.region
	var open: Array[int] = r.opened(g)
	var c: PanelContainer = Kit.card("Ink")
	var v: VBoxContainer = Kit.vbox(4)
	c.add_child(v)
	var k: Label = Kit.label("PATRIMOINE DU GROUPE", "Caption")
	k.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	v.add_child(k)
	var big: Label = Kit.label(Catalog.money(g.group_worth()), "Big")
	big.add_theme_color_override("font_color", Kit.CREAM)
	v.add_child(big)
	var cash: int = 0
	var pop: int = 0
	for p: int in open:
		cash += r.game_of(g, p).cash
		pop += r.game_of(g, p).city.pop
	v.add_child(Kit.stats_row([["Trésorerie", Kit.short_money(cash), Color.WHITE], ["Villages", str(open.size()), Color.WHITE], ["Habitants", str(pop), Color.WHITE]], true))
	body.add_child(c)
	body.add_child(Kit.button("Ouvrir la carte de la région", "Primary", func() -> void: hud.open_map()))
	body.add_child(Kit.section("Vos villages"))
	for p2: int in open:
		body.add_child(_village(hud, g, p2))
	if open.size() < 2:
		body.add_child(_note("Un deuxième village ouvre les transferts, les lignes entre vallées et les services communs."))
	else:
		body.add_child(Kit.section("Répartir le capital"))
		var tc: PanelContainer = Kit.card()
		var tv: VBoxContainer = Kit.vbox(8)
		tc.add_child(tv)
		var to: int = int(state.get("to", open[1] if open[0] == g.place else open[0]))
		if to == g.place or not r.is_open(g, to):
			to = open[1] if open[0] == g.place else open[0]
		if open.size() > 2:
			var opts: Array = []
			for p3: int in open:
				if p3 != g.place:
					opts.append([p3, Region.pname(p3)])
			tv.add_child(hud.pages._seg(opts, to, func(key: Variant) -> void:
				state["to"] = int(key)
				hud.rerender()))
		tv.add_child(funds(hud, g, to, hud.rerender))
		tv.add_child(Kit.separator())
		tv.add_child(Kit.label("Trésorerie centralisée", "H2"))
		tv.add_child(hud.pages._seg([[0, "Non"], [100000, "Laisser 100 k€"], [300000, "Laisser 300 k€"]], r.keep if r.pool else 0, func(key: Variant) -> void:
			r.pool = int(key) > 0
			if r.pool:
				r.keep = int(key)
			hud.rerender()))
		tv.add_child(_note("Chaque fin de mois, l'excédent des autres villages vous rejoint, et vos fonds couvrent leurs découverts."))
		body.add_child(tc)
	body.add_child(Kit.section("Services communs"))
	for s: Dictionary in Region.SERVICES:
		body.add_child(_service(hud, g, s))
	if not r.last.is_empty():
		body.add_child(Kit.section("Le mois dernier"))
		var lc: PanelContainer = Kit.card()
		var lv: VBoxContainer = Kit.vbox(5)
		lc.add_child(lv)
		lv.add_child(Kit.kv("Liaisons, exploitation payée", _signed(int(r.last.get("links", 0))), _tone(int(r.last.get("links", 0)))))
		lv.add_child(Kit.kv("Services communs", Catalog.neg(int(r.last.get("services", 0)))))
		if int(r.last.get("moved", 0)) != 0:
			lv.add_child(Kit.kv("Fonds remontés des villages", _signed(int(r.last["moved"]))))
		body.add_child(lc)
	var talk: Array[Array] = []
	for p4: int in r.away:
		for n: Dictionary in (r.away[p4] as Game).news.slice(0, 3):
			talk.append([int(n["day"]), p4, String(n["text"])])
	if not talk.is_empty():
		talk.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
		body.add_child(Kit.section("Nouvelles des autres villages"))
		for t: Array in talk.slice(0, 6):
			body.add_child(_note("%s · %s" % [Region.pname(int(t[1])), String(t[2])], Kit.SLATE))
	return {"title": "Votre groupe", "sub": g.rank_name(), "live": true}


static func _village(hud: Hud, g: Game, p: int) -> Button:
	var v: Game = g.region.game_of(g, p)
	var b: Button = Button.new()
	b.theme_type_variation = "Row"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 76)
	var h: HBoxContainer = Kit.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14
	h.offset_right = -14
	h.offset_top = 8
	h.offset_bottom = -8
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: VBoxContainer = Kit.vbox(0)
	l.alignment = BoxContainer.ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(Kit.label(Region.pname(p) + (" · vous y êtes" if p == g.place else ""), "H2"))
	l.add_child(Kit.label("%s · %d hab. · caisse %s" % [v.city.tier_name(), v.city.pop, Kit.short_money(v.cash)], "Caption"))
	var dc: int = int(v.last_report.get("cash_delta", 0))
	if not v.last_report.is_empty():
		var m: Label = Kit.label("%s%s le mois dernier" % ["+" if dc >= 0 else "", Kit.short_money(dc)], "Small")
		m.add_theme_color_override("font_color", _tone(dc))
		l.add_child(m)
	h.add_child(l)
	var w: Label = Kit.label(Kit.short_money(v.net_worth()), "H2")
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(w)
	b.add_child(h)
	b.pressed.connect(func() -> void: hud.open_map(p))
	return b


## Envoyer ou rappeler des fonds, entre ici et `to`.
static func funds(hud: Hud, g: Game, to: int, done: Callable) -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox(6)
	var o: Game = g.region.game_of(g, to)
	v.add_child(Kit.kv("Caisse ici", Catalog.money(g.cash)))
	v.add_child(Kit.kv("Caisse %s" % Region.of_name(to), Catalog.money(o.cash)))
	for way: int in 2:
		var src: Game = g if way == 0 else o
		var h: HBoxContainer = Kit.hbox(6)
		var t: Label = Kit.label("Envoyer" if way == 0 else "Rappeler", "Small")
		t.custom_minimum_size.x = 66.0
		h.add_child(t)
		for a: int in [50000, 200000, 1000000]:
			var b: Button = Kit.button(Kit.short_money(a), "", func() -> void:
				_tell(hud, g.region.transfer(g, g.place if way == 0 else to, to if way == 0 else g.place, a))
				done.call())
			b.custom_minimum_size.y = 44.0
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = src.cash < a
			b.set_meta("fund", [way, a])
			h.add_child(b)
		v.add_child(h)
	return v


## Une ligne possible entre deux villages ouverts, vue depuis `from`.
static func route(hud: Hud, g: Game, r: Array, from: int, done: Callable) -> PanelContainer:
	var a: int = int(r[0])
	var b: int = int(r[1])
	var other: int = b if a == from else a
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.label("%s – %s" % [Region.pname(from), Region.pname(other)], "H2"))
	var l: Dictionary = g.region.link(a, b)
	if not l.is_empty() and (a == g.place or b == g.place):
		var see: Button = Kit.button("Voir sur la carte", "Ghost", func() -> void:
			if hud.map != null:
				hud.map.leave()
			hud.close_modal()
			hud.link_seen.emit(String(l["kind"])))
		see.custom_minimum_size.y = 42.0
		v.add_child(see)
	if not l.is_empty():
		var nm: String = String((Region.LINKS[String(l["kind"])] as Dictionary)["name"])
		if int(l["left"]) > 0:
			v.add_child(Kit.kv(nm, "encore %s" % Catalog.days(int(l["left"]))))
			v.add_child(Kit.progress(1.0 - float(int(l["left"])) / float(int(l["days"])), Kit.BRASS))
			return c
		var net: int = g.region.link_month(g, a, b, String(l["kind"]))
		v.add_child(Kit.kv(nm, "%s par mois" % _signed(net), _tone(net)))
	for kind: String in ["bus", String(r[2])]:
		if not l.is_empty() and (String(l["kind"]) == kind or kind == "bus"):
			continue
		var d: Dictionary = Region.LINKS[kind]
		var err: String = g.region.link_error(g, a, b, kind)
		var bt: Button = Kit.button("%s · %s" % [String(d["name"]), Kit.short_money(int(d["cost"]))], "", func() -> void:
			_tell(hud, g.region.build_link(g, a, b, kind))
			done.call())
		bt.disabled = err != ""
		bt.custom_minimum_size.y = 46.0
		v.add_child(bt)
		var est: int = g.region.link_month(g, a, b, kind)
		v.add_child(_note("Attractivité +%s · visiteurs +%d %% · %s par mois aujourd'hui" % [("%.1f" % float(d["charm"])).replace(".", ","), int(float(d["tour"]) * 100.0), _signed(est)]))
	return c


static func _service(hud: Hud, g: Game, s: Dictionary) -> PanelContainer:
	var id: String = String(s["id"])
	var on: bool = g.region.services.has(id)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(5)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(8)
	var t: Label = Kit.label(String(s["name"]), "H2")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(Kit.chip("En place", Kit.GREEN) if on else Kit.label("%s / mois" % Kit.short_money(int(s["month"])), "Caption"))
	v.add_child(h)
	v.add_child(_note(String(s["text"]), Kit.SLATE))
	if on:
		v.add_child(Kit.button("Arrêter · économise %s par mois" % Catalog.money(int(s["month"])), "Ghost", func() -> void:
			g.region.stop_service(g, id)
			hud.rerender()))
		return c
	var err: String = g.region.service_error(g, id)
	var b: Button = Kit.button("Mettre en place · %s" % Kit.short_money(int(s["cost"])), "", func() -> void:
		_tell(hud, g.region.start_service(g, id))
		hud.rerender())
	b.disabled = err != ""
	v.add_child(b)
	if err != "":
		v.add_child(_note(err))
	return c


# =============================================================================================
# Les secteurs
# =============================================================================================

static func sectors(hud: Hud, g: Game, id: int, body: VBoxContainer) -> Dictionary:
	if id < 0:
		body.add_child(_note("Autour du village, quatre lieux s'achètent d'un bloc. Un seul aménagement par secteur : choisissez.", Kit.SLATE))
	for i: int in Sectors.LIST.size():
		if id < 0 or id == i:
			body.add_child(_sector(hud, g, Sectors.LIST[i], i))
	if id >= 0:
		body.add_child(Kit.button("Voir les quatre secteurs", "Ghost", func() -> void: hud.open_page("sectors", -1, {})))
	return {"title": "Les secteurs" if id < 0 else String(Sectors.LIST[id]["name"]), "sub": "Autour %s" % Region.of_name(g.place), "live": true}


static func _sector(hud: Hud, g: Game, s: Dictionary, i: int) -> PanelContainer:
	var id: String = String(s["id"])
	var e: Dictionary = g.city.sectors.get(id, {}) as Dictionary
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(8)
	var t: Label = Kit.label(String(s["name"]), "H2")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	if not e.is_empty():
		h.add_child(Kit.chip("À vous", Kit.GREEN))
	v.add_child(h)
	v.add_child(_note(String(s["text"]), Kit.SLATE))
	if hud.site_seen.get_connections().size() > 0:
		v.add_child(Kit.button("Voir sur place", "Ghost", func() -> void: hud.site_seen.emit(i)))
	if e.is_empty():
		var err: String = Sectors.buy_error(g, id)
		var b: Button = Kit.button("Acheter · %s" % Catalog.money(Sectors.land_cost(g, id)), "Accent", func() -> void:
			_tell(hud, Sectors.buy(g, id))
			hud.rerender())
		b.disabled = err != ""
		v.add_child(b)
		if err != "":
			v.add_child(_note(err))
	var opt: String = String(e.get("opt", ""))
	if opt != "":
		var o: Dictionary = Sectors.option(id, opt)
		v.add_child(Kit.label(String(o["name"]), "H2"))
		if int(e["left"]) > 0:
			v.add_child(Kit.kv("Chantier", "encore %s" % Catalog.days(int(e["left"]))))
			v.add_child(Kit.progress(1.0 - float(int(e["left"])) / float(int(e["days"])), Kit.BRASS))
		else:
			var y: int = Sectors.year(g, o)
			v.add_child(Kit.kv("Résultat sur un an", _signed(y), _tone(y), true))
			v.add_child(Kit.kv("Ce mois-ci", _signed(Sectors.month(g, o, g.month_index()))))
			v.add_child(_note(String(o["text"])))
		return c
	v.add_child(Kit.label("Deux avenirs possibles", "Caption"))
	for o2: Variant in (s["options"] as Array):
		var od: Dictionary = o2 as Dictionary
		var bx: PanelContainer = Kit.card("Tile")
		var bv: VBoxContainer = Kit.vbox(4)
		bx.add_child(bv)
		bv.add_child(Kit.label(String(od["name"]), "H2"))
		bv.add_child(_note(String(od["text"]), Kit.SLATE))
		var charm: float = float(od["charm"])
		bv.add_child(Kit.kv("Par an", _signed(Sectors.year(g, od)), _tone(Sectors.year(g, od))))
		bv.add_child(Kit.kv("Attractivité", "%s%s" % ["+" if charm >= 0.0 else "−", ("%.1f" % absf(charm)).replace(".", ",")], Kit.GREEN if charm >= 0.0 else Kit.RED))
		if not e.is_empty():
			var cost: int = Sectors.work_cost(g, od)
			var ob: Button = Kit.button("Aménager · %s · %s" % [Kit.short_money(cost), Catalog.days(int(od["days"]))], "Primary", func() -> void:
				_tell(hud, Sectors.build(g, id, String(od["id"])))
				hud.rerender())
			ob.disabled = g.cash < cost
			bv.add_child(ob)
		else:
			bv.add_child(Kit.kv("Aménagement", Kit.short_money(Sectors.work_cost(g, od))))
		v.add_child(bx)
	return c
