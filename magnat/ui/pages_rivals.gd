class_name PagesRivals
extends RefCounted
## Concurrence : niveau de difficulté, propositions reçues, copromotions, fiche de chaque concurrent (sim/rivals.gd).


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _mood_col(v: int) -> Color:
	return Kit.GREEN if v >= 58 else (Kit.GOLD if v >= 40 else Kit.RED)


static func _state(g: Game, i: int) -> String:
	if g.rivals.gone[i]:
		return "Racheté par vous"
	if g.rivals.assets(g, i) == 0:
		return "Prospecte dans la vallée"
	return "En difficulté" if g.rivals.trouble[i] > 0 else Rivals.mood_name(g.rivals.mood[i])


## Entrée de la page Station.
static func entry(hud: Hud, g: Game) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label("LA CONCURRENCE", "Brass"))
	var h: HBoxContainer = Kit.hbox(6)
	for i: int in Rivals.total(g):
		var p: Control = PagesButler.portrait(String(Catalog.RIVALS[i]["id"]), 48.0)
		p.modulate = Color(0.6, 0.65, 0.7, 0.5) if g.rivals.gone[i] else Color.WHITE
		h.add_child(p)
	v.add_child(h)
	var n: int = g.rivals.offers.size()
	v.add_child(Kit.button("Concurrents et partenaires" if n == 0 else "%d proposition%s à étudier" % [n, "s" if n > 1 else ""], "Primary" if n > 0 else "", func() -> void: hud.open_page("rivals", -1, {})))
	return c


static func page(hud: Hud, g: Game, _s: Dictionary, body: VBoxContainer) -> Dictionary:
	var o: Rivals = g.rivals
	for k: int in o.offers.size():
		body.add_child(_offer(hud, g, k))
	if not o.deals.is_empty():
		body.add_child(Kit.section("Copromotions en cours"))
		var dc: PanelContainer = Kit.card()
		var dv: VBoxContainer = Kit.vbox(6)
		dc.add_child(dv)
		for d: Dictionary in o.deals:
			dv.add_child(Kit.kv("%s · %s" % [String(Rivals.who(int(d["who"]) - 1)["name"]), Kit.short_money(int(d["put"]))], "encore %d mois" % int(d["left"])))
			dv.add_child(Kit.progress(1.0 - float(int(d["left"])) / float(maxi(1, int(d["months"]))), Kit.BRASS))
		body.add_child(dc)
	body.add_child(Kit.section("Qui pèse dans la vallée"))
	var order: Array[int] = []
	for i: int in Rivals.total(g):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return (-1 if o.gone[a] else o.assets(g, a)) > (-1 if o.gone[b] else o.assets(g, b)))
	for i2: int in order:
		body.add_child(_row(hud, g, i2))
	body.add_child(Kit.section("Niveau de concurrence"))
	body.add_child(hud.pages._seg([[0, "Paisible"], [1, "Normal"], [2, "Compétitif"]], o.level, func(key: Variant) -> void:
		o.level = int(key)
		hud.rerender()))
	body.add_child(_note(String(Rivals.LEVELS[o.level][1]) + " Réglable à tout moment."))
	return {"title": "Concurrence", "sub": "Votre patrimoine : %s" % Kit.short_money(g.net_worth()), "live": true}


static func _row(hud: Hud, g: Game, i: int) -> Button:
	var o: Rivals = g.rivals
	var r: Dictionary = Rivals.who(i)
	var b: Button = Button.new()
	b.theme_type_variation = "Row"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 82)
	var h: HBoxContainer = Kit.hbox(11)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 9
	h.offset_right = -12
	h.offset_top = 9
	h.offset_bottom = -9
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p: Control = PagesButler.portrait(String(r["id"]), 64.0)
	h.add_child(p)
	var v: VBoxContainer = Kit.vbox(1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n: Label = Kit.label(String(r["name"]), "H2")
	n.clip_text = true
	v.add_child(n)
	v.add_child(Kit.label(String(r["who"]), "Caption"))
	var st: Label = Kit.label(_state(g, i), "Small")
	st.add_theme_color_override("font_color", Kit.SLATE_SOFT if o.gone[i] else (Kit.RED if o.trouble[i] > 0 else _mood_col(o.mood[i])))
	v.add_child(st)
	h.add_child(v)
	if not o.gone[i] and o.assets(g, i) > 0:
		var w: VBoxContainer = Kit.vbox(0)
		w.alignment = BoxContainer.ALIGNMENT_CENTER
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var a: Label = Kit.label(Kit.short_money(o.assets(g, i)), "H2")
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		w.add_child(a)
		var q: int = g.rival_count(i)
		var t: Label = Kit.label("%d bien%s" % [q, "s" if q > 1 else ""], "Caption")
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		w.add_child(t)
		h.add_child(w)
	elif o.gone[i]:
		p.modulate = Color(0.6, 0.65, 0.7, 0.5)
	b.add_child(h)
	b.set_meta("rival", String(r["id"]))
	b.pressed.connect(func() -> void: hud.open_page("rival", i, {}))
	return b


static func _offer(hud: Hud, g: Game, k: int) -> PanelContainer:
	var o: Rivals = g.rivals
	var f: Dictionary = o.offers[k]
	var r: Dictionary = Rivals.who(int(f["who"]) - 1)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(11)
	h.add_child(PagesButler.portrait(String(r["id"]), 72.0))
	var t: VBoxContainer = Kit.vbox(2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(Kit.label(String(r["lead"]), "H2"))
	h.add_child(t)
	v.add_child(h)
	var yes: String = "Accepter"
	if String(f["kind"]) == "lot":
		var l: Lot = g.lot(int(f["lot"]))
		t.add_child(Kit.label("« Votre bien m'intéresse. Je paie tout de suite. »", "Small", true))
		var s: Dictionary = g.sale_breakdown(l, int(f["price"]))
		v.add_child(Kit.kv("%s, %s" % [l.title(), g.building_of(l).name], Catalog.money(int(f["price"])), Kit.INK, true))
		var over: int = int(f["price"]) - g.value_of(l)
		v.add_child(Kit.kv("Par rapport à sa valeur", ("+" if over >= 0 else "") + Catalog.money(over), Kit.GREEN if over >= 0 else Kit.RED))
		v.add_child(Kit.kv("Net pour vous", Catalog.money(int(s["net"]))))
		yes = "Vendre"
	else:
		var q: Dictionary = o.odds(g, f)
		t.add_child(Kit.label("« Bâtissons ensemble. Vous mettez une part, on partage le résultat. »", "Small", true))
		v.add_child(Kit.kv("Votre mise", Catalog.money(int(f["put"])), Kit.INK, true))
		v.add_child(Kit.kv("Si les ventes marchent", "+%s dans %d mois" % [Kit.short_money(int(float(int(f["put"])) * float(q["gain"]))), int(f["months"])], Kit.GREEN))
		v.add_child(Kit.kv("Si elles déçoivent", "-%s" % Kit.short_money(int(float(int(f["put"])) * float(q["loss"]))), Kit.RED))
		v.add_child(Kit.kv("Chances de réussite", Catalog.pct(float(q["chance"]))))
		v.add_child(Kit.progress(float(q["chance"]), Kit.GREEN if float(q["chance"]) > 0.8 else Kit.GOLD))
		yes = "Signer"
	var row: HBoxContainer = Kit.hbox(8)
	var no: Button = Kit.button("Décliner", "", func() -> void:
		o.refuse(g, k)
		hud.rerender())
	var ok: Button = Kit.button(yes, "Accent", func() -> void:
		var err: String = o.accept(g, k)
		if err != "":
			hud.toast(err, "bad")
		hud.rerender())
	for b: Button in [no, ok]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	v.add_child(row)
	v.add_child(_note("Valable encore %s." % Catalog.days(maxi(1, int(f["until"]) - g.day))))
	return c


static func rival(hud: Hud, g: Game, i: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var o: Rivals = g.rivals
	var r: Dictionary = Rivals.who(i)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(12)
	h.add_child(PagesButler.portrait(String(r["id"]), 116.0))
	var t: VBoxContainer = Kit.vbox(3)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(Kit.label(String(r["lead"]), "H2", true))
	t.add_child(Kit.label(String(r["temper"]), "Small", true))
	h.add_child(t)
	v.add_child(h)
	if not o.gone[i]:
		v.add_child(Kit.kv("Relations", _state(g, i), Kit.RED if o.trouble[i] > 0 else _mood_col(o.mood[i])))
		v.add_child(Kit.progress(float(o.mood[i]) / 100.0, _mood_col(o.mood[i])))
		v.add_child(_note("Signer ensemble rapproche. L'intimider en salle ou refuser ses offres éloigne, et un rival fâché monte plus haut contre vous."))
	body.add_child(c)
	var out: Dictionary = {"title": String(r["name"]), "sub": String(r["who"]), "live": true}
	if o.gone[i]:
		body.add_child(_note("Ce groupe est à vous : ses biens et ses entreprises sont dans « Mes biens »."))
		return out
	if not g.empire.at_peace(i):
		var pacte: Button = Kit.button("Proposer une alliance", "", func() -> void: hud.open_page("empire", -1, {"tab": "allies"}))
		pacte.set_meta("empire", "from_rival")
		body.add_child(pacte)
	else:
		body.add_child(_note("Allié : pacte de non-agression en cours.", Kit.GREEN))
	body.add_child(Kit.stats_row([["Biens", str(g.rival_count(i))], ["Chantiers", str(o.sites_of(g, i))], ["Vaut ici", Kit.short_money(o.assets(g, i))]]))
	var sid: String = Markets.rival_id(i)
	body.add_child(Kit.section("Son action en bourse"))
	body.add_child(hud.pages._asset_row(Catalog.asset(sid)))
	if g.markets.stake(i) > 0.0:
		body.add_child(_note("Vous détenez %s de son capital." % Catalog.pct(g.markets.stake(i), 1), Kit.GREEN))
	var lands: Array[Dictionary] = o.lands_of(i)
	if not lands.is_empty():
		body.add_child(Kit.section("Terrains réservés"))
		for d: Dictionary in lands:
			var lc: PanelContainer = Kit.card()
			var lv: VBoxContainer = Kit.vbox(6)
			lc.add_child(lv)
			var p: int = int(d["p"])
			lv.add_child(Kit.kv(String(Catalog.district(City.district_at(City.center(p)))["name"]), "chantier dans %d mois" % maxi(1, int(d["left"]))))
			var b: Button = Kit.button("Lui racheter · %s" % Kit.short_money(o.land_price(g, d)), "", func() -> void:
				var err: String = o.buy_land(g, d)
				if err != "":
					hud.toast(err, "bad")
				hud.rerender())
			b.set_meta("land", p)
			lv.add_child(b)
			lv.add_child(_note("Le prix de la commune était %s." % Catalog.money(g.city.parcel_price(g, p))))
			body.add_child(lc)
	var fs: Array[Dictionary] = o.firms_of(g, i)
	if not fs.is_empty():
		body.add_child(Kit.section("Ses entreprises"))
		for f: Dictionary in fs:
			body.add_child(PagesFirms._row(hud, g, f))
	var shown: int = 0
	for l: Lot in g.lots:
		if l.owner == i + 1 and l.listed and shown < 4:
			if shown == 0:
				body.add_child(Kit.section("Ce qu'il vend"))
			body.add_child(hud.pages._lot_row(l))
			shown += 1
	body.add_child(Kit.section("Racheter le groupe"))
	var tc: PanelContainer = Kit.card()
	var tv: VBoxContainer = Kit.vbox(6)
	tc.add_child(tv)
	var err2: String = o.takeover_error(g, i)
	if o.assets(g, i) >= 50000:
		tv.add_child(Kit.kv("Prix demandé", Catalog.money(o.takeover_price(g, i)), Kit.INK, true))
		tv.add_child(_note("14 % sous la valeur : le groupe traverse une crise." if o.trouble[i] > 0 else "35 % au-dessus de la valeur : il ne cherche pas à vendre.", Kit.GREEN if o.trouble[i] > 0 else Kit.SLATE_SOFT))
	if err2 != "":
		tv.add_child(_note(err2, Kit.BRASS_DARK))
	else:
		var armed: bool = bool(state.get("armed", false))
		tv.add_child(Kit.button("Confirmer le rachat" if armed else "Racheter le groupe", "Accent" if armed else "Primary", func() -> void:
			if not armed:
				state["armed"] = true
				hud.rerender()
				return
			state["armed"] = false
			var e: String = o.takeover(g, i)
			if e != "":
				hud.toast(e, "bad")
			hud.rerender()))
	body.add_child(tc)
	return out
