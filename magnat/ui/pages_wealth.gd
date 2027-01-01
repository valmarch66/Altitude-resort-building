class_name PagesWealth
extends RefCounted
## « Mon patrimoine » : tout ce que vous possédez sur une seule fiche, ouverte en touchant le bandeau du haut.
## Valeur nette et courbe, répartition, revenus et dépenses d'un mois ordinaire, points à traiter, rendement de chaque bien.

const COLORS: Dictionary = {"immo": Color("1F3B63"), "terrain": Color("8FA9C4"), "placement": Color("C99A3B"), "cash": Color("3E8E6B"), "firms": Color("A65A3C")}


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _signed(v: int) -> String:
	return ("+" if v > 0 else "") + Catalog.money(v)


static func _tone(v: int) -> Color:
	return Kit.GREEN if v >= 0 else Kit.RED


## Ce que vous possédez et devez, poste par poste. La somme (dettes déduites) est exactement Game.net_worth().
static func assets(g: Game) -> Dictionary:
	var d: Dictionary = {"immo": 0, "terrain": 0, "placement": g.markets.value(), "cash": g.cash, "debt": 0, "firms": 0}
	for l: Lot in g.lots:
		if l.owner == 0:
			d["immo"] = int(d["immo"]) + g.value_of(l)
			d["debt"] = int(d["debt"]) + l.loan_left
	for b: Building in g.buildings:
		if b.is_plot() and b.plot_owner == 0:
			d["terrain"] = int(d["terrain"]) + g.plot_value(b) + b.cost_paid
	if g.city != null:
		d["terrain"] = int(d["terrain"]) + int(g.city.pending(g)["paid"]) + g.city.land_value(g) + Sectors.worth(g.city)
		d["debt"] = int(d["debt"]) + g.city.credit_debt() + g.firms.loan_debt() + g.casino.loan_left()
		d["firms"] = g.firms.value(g) + g.casino.worth(g)
		d["placement"] = int(d["placement"]) + g.firms.deposit + g.rivals.deals_value()
	return d


## Un mois ordinaire, en moyenne sur l'année : [[libellé, montant signé]].
static func month_flow(g: Game) -> Array[Array]:
	var rent: int = 0
	var shops: int = 0
	var fees: int = 0
	var charges: int = 0
	var interest: int = 0
	for l: Lot in g.my_lots():
		charges += Game.lot_charges(l)
		interest += int(float(l.loan_left) * l.loan_rate / 1200.0)
		if l.rent_mode == "exploit":
			shops += g.est_month_rent(l)
		elif l.rent_mode != "":
			var r: int = g.est_month_rent(l)
			rent += r
			fees += int(float(r) * g._manager_fee(l))
	var out: Array[Array] = [["Activité", Catalog.SALARY], ["Loyers", rent]]
	if shops != 0:
		out.append(["Commerces", shops])
	if g.city != null:
		out.append(["Domaine skiable", int(float(Resort.year_net(g.city.domain, g.city)) / 12.0)])
		var sect: int = 0
		for so: Dictionary in Sectors.active(g.city):
			sect += int(float(Sectors.year(g, so)) / 12.0)
		if sect != 0:
			out.append(["Secteurs", sect])
		var part: int = 0
		for f: Dictionary in g.firms.mine():
			if Firms.is_open(g, f):
				part += int(float(g.firms.year_net(g, f)) / 12.0 * float(f["share"]))
		if part != 0:
			out.append(["Entreprises", part])
		if g.firms.structure > 0:
			out.append(["Comptable du groupe", -int(Firms.STRUCTURES[g.firms.structure][2])])
	var inv: int = int(float(g.markets.yearly_income(g)) / 12.0 * (1.0 - Catalog.FLAT_TAX))
	if inv > 0:
		out.append(["Placements", inv])
	var dom: int = int(float(g.markets.holdings.year_income(g)) / 12.0)
	if dom != 0:
		out.append(["Grands domaines", dom])
	if g.casino.is_open(g):
		out.append(["Casino", int(float(int(g.casino.year(g)["net"])) / 12.0) + int(float(g.casino.loan) * g.casino.rate / 1200.0)])
	charges = g.team.after_charges(g, charges, false)
	var rebate: int = g.team.loan_rebate(g, false)
	interest -= rebate
	out.append(["Charges des biens", -charges])
	out.append(["Votre équipe", -g.team.wages(g)])
	if rebate > 0:
		out.append(["Intérêts rendus par votre courtier", rebate])
	out.append(["Gestion des locations", -(fees + Butler.month_wage(g))])
	out.append(["Mensualités des prêts", -g.monthly_debt()])
	out.append(["Impôt sur les loyers", -g.firms.property_tax(g, rent + shops - fees - Butler.month_wage(g) - charges - interest, 0, false)])
	return out


## Rendement net annuel d'un bien, sur sa valeur du jour.
static func net_yield(g: Game, l: Lot) -> float:
	if l.rent_mode == "" or l.in_works():
		return 0.0
	var m: float = float(g.est_month_rent(l)) * (1.0 - (0.0 if l.rent_mode == "exploit" else g._manager_fee(l)))
	m -= float(l.surface) * float(Catalog.CHARGES_M2_YEAR) / 12.0
	return m * 12.0 / maxf(1.0, float(g.value_of(l)))


static func todo(g: Game) -> Array[Array]:
	var out: Array[Array] = []
	var free: int = 0
	var worn: int = 0
	var bad: int = 0
	for l: Lot in g.my_lots():
		if l.in_works() or l.selling:
			continue
		if l.dpe >= 6:
			bad += 1
		elif l.rent_mode == "":
			free += 1
		if l.condition < 45.0:
			worn += 1
	if g.cash < 0:
		out.append(["Trésorerie à découvert : %s" % Catalog.money(g.cash), "bank", true])
	if bad > 0:
		out.append(["%d bien%s interdit%s à la location, à isoler" % [bad, "s" if bad > 1 else "", "s" if bad > 1 else ""], "mine", true])
	if Auctions.won(g):
		out.append(["Un lot adjugé à payer", "auction", true])
	if not g.rivals.offers.is_empty():
		out.append(["%d proposition%s d'un concurrent" % [g.rivals.offers.size(), "s" if g.rivals.offers.size() > 1 else ""], "rivals", false])
	if free > 0:
		out.append(["%d bien%s sans locataire" % [free, "s" if free > 1 else ""], "mine", true])
	if worn > 0:
		out.append(["%d bien%s en mauvais état" % [worn, "s" if worn > 1 else ""], "mine", false])
	var idle: int = g.cash - 250000
	if idle > 100000:
		out.append(["%s dorment sur votre compte" % Kit.short_money(idle), "invest", false])
	return out


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	body.add_child(PagesTeam.faces(hud, g))
	var d: Dictionary = assets(g)
	var net: int = g.net_worth()
	var hist: Array[int] = g.worth_history
	var c: PanelContainer = Kit.card("Ink")
	var v: VBoxContainer = Kit.vbox(4)
	c.add_child(v)
	var k: Label = Kit.label("PATRIMOINE NET", "Caption")
	k.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	v.add_child(k)
	var big: Label = Kit.label(Catalog.money(net), "Big")
	big.add_theme_color_override("font_color", Kit.CREAM)
	v.add_child(big)
	var deltas: Array = []
	for w: Array in [["Ce mois-ci", 0], ["Sur 3 mois", 2], ["Sur un an", 11]]:
		var i: int = hist.size() - 1 - int(w[1])
		if i >= 0:
			var dv: int = net - hist[i]
			deltas.append([String(w[0]), ("+" if dv >= 0 else "") + Kit.short_money(dv), Color("8FD6A8") if dv >= 0 else Color("F0A36B")])
	if not deltas.is_empty():
		v.add_child(Kit.stats_row(deltas, true))
	body.add_child(c)
	if g.region != null and not g.region.away.is_empty():
		body.add_child(Kit.button("Votre groupe : %s, %d villages" % [Kit.short_money(g.group_worth()), g.region.opened(g).size()], "Primary", func() -> void: hud.open_page("group", -1, {})))
	# Courbe, avec la période au choix.
	var span: int = int(state.get("span", 12))
	var vals: Array[int] = hist.slice(maxi(0, hist.size() - span)) if span > 0 else hist.duplicate()
	vals.append(net)
	var ch: Chart = Chart.new()
	ch.values = vals
	ch.custom_minimum_size = Vector2(0, 140)
	body.add_child(ch)
	body.add_child(hud.pages._seg([[6, "6 mois"], [12, "1 an"], [36, "3 ans"], [0, "Tout"]], span, func(key: Variant) -> void:
		state["span"] = int(key)
		hud.rerender()))
	# Répartition.
	body.add_child(Kit.section("Ce que vous possédez"))
	var gross: int = int(d["immo"]) + int(d["terrain"]) + int(d["placement"]) + maxi(0, int(d["cash"])) + maxi(0, int(d["firms"]))
	var card: PanelContainer = Kit.card()
	var cv: VBoxContainer = Kit.vbox(7)
	card.add_child(cv)
	cv.add_child(share_bar([[int(d["immo"]), COLORS["immo"]], [int(d["terrain"]), COLORS["terrain"]], [maxi(0, int(d["firms"])), COLORS["firms"]], [int(d["placement"]), COLORS["placement"]], [maxi(0, int(d["cash"])), COLORS["cash"]]]))
	for row: Array in [["immo", "Biens immobiliers", "mine"], ["terrain", "Terrains et chantiers", "works"], ["firms", "Entreprises", "firms"], ["placement", "Placements", "invest"], ["cash", "Trésorerie", "bank"]]:
		var key2: String = String(row[0])
		if key2 == "firms" and g.city == null:
			continue
		cv.add_child(_line(hud, String(row[1]), Catalog.money(int(d[key2])), Catalog.pct(float(maxi(0, int(d[key2]))) / float(maxi(1, gross))), COLORS[key2] as Color, String(row[2])))
	cv.add_child(Kit.separator())
	cv.add_child(Kit.kv("Dettes restantes", Catalog.neg(int(d["debt"])), Kit.RED if int(d["debt"]) > 0 else Kit.SLATE))
	cv.add_child(Kit.kv("Part financée par la banque", Catalog.pct(float(int(d["debt"])) / float(maxi(1, gross)))))
	body.add_child(card)
	# À traiter.
	var items: Array[Array] = todo(g)
	if not items.is_empty():
		body.add_child(Kit.section("À traiter"))
		for it: Array in items:
			var to: String = String(it[1])
			var b: Button = Kit.button(String(it[0]) + "  ›", "Accent" if bool(it[2]) else "", func() -> void: hud.open_page(to, -1, {}))
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(b)
	# Un mois ordinaire.
	body.add_child(Kit.section("Un mois ordinaire"))
	var fc: PanelContainer = Kit.card()
	var fv: VBoxContainer = Kit.vbox(5)
	fc.add_child(fv)
	var sum: int = 0
	for f: Array in month_flow(g):
		var amount: int = int(f[1])
		sum += amount
		if amount != 0:
			fv.add_child(Kit.kv(String(f[0]), _signed(amount), Kit.SLATE if amount >= 0 else Kit.SLATE_SOFT))
	fv.add_child(Kit.separator())
	fv.add_child(Kit.kv("Il vous reste", _signed(sum), _tone(sum), true))
	fv.add_child(_note("Moyenne sur l'année, hors achats, ventes et travaux. L'hiver rapporte plus, l'intersaison moins."))
	body.add_child(fc)
	# Classement des biens.
	var mine: Array[Lot] = g.my_lots()
	if not mine.is_empty():
		body.add_child(Kit.section("Vos biens, du plus au moins rentable"))
		var sort: String = String(state.get("sort", "yield"))
		body.add_child(hud.pages._seg([["yield", "Rendement"], ["gain", "Plus-value"], ["value", "Valeur"]], sort, func(key3: Variant) -> void:
			state["sort"] = String(key3)
			hud.rerender()))
		var score: Callable = func(l: Lot) -> float:
			match sort:
				"gain":
					return float(g.value_of(l) - l.buy_price - l.invested)
				"value":
					return float(g.value_of(l))
			return net_yield(g, l)
		mine.sort_custom(func(a: Lot, b2: Lot) -> bool: return float(score.call(a)) > float(score.call(b2)))
		var all: bool = bool(state.get("all", false))
		for n: int in (mine.size() if all else mini(6, mine.size())):
			body.add_child(_lot(hud, g, mine[n]))
		if mine.size() > 6 and not all:
			body.add_child(Kit.button("Voir les %d biens" % mine.size(), "", func() -> void:
				state["all"] = true
				hud.rerender()))
	return {"title": "Mon patrimoine", "sub": g.rank_name() if g.region == null or g.region.away.is_empty() else "À %s" % g.city_name(), "live": true}


## Barre de répartition : segments arrondis proportionnels.
static func share_bar(parts: Array) -> Control:
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(0, 18)
	c.draw.connect(func() -> void:
		var total: float = 0.0
		for p: Variant in parts:
			total += float((p as Array)[0])
		if total <= 0.0:
			return
		var shown: Array = parts.filter(func(p2: Variant) -> bool: return float((p2 as Array)[0]) / total > 0.004)
		var free: float = c.size.x - 3.0 * float(maxi(0, shown.size() - 1))
		var x: float = 0.0
		for p3: Variant in shown:
			var w: float = maxf(4.0, free * float((p3 as Array)[0]) / total)
			c.draw_style_box(Kit.flat((p3 as Array)[1] as Color, 5, Color(0, 0, 0, 0), 0, 0.0), Rect2(x, 0.0, minf(w, c.size.x - x), c.size.y))
			x += w + 3.0)
	return c


static func dot(col: Color) -> Control:
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(12, 12)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: c.draw_circle(Vector2(6, 6), 5.0, col, true, -1.0, true))
	return c


static func _line(hud: Hud, title: String, value: String, part: String, col: Color, to: String) -> Button:
	var b: Button = Button.new()
	b.theme_type_variation = "Row"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 46)
	var h: HBoxContainer = Kit.hbox(9)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -10
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(dot(col))
	var t: Label = Kit.label(title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(Kit.label(part, "Caption"))
	h.add_child(Kit.label(value + "  ›", "H2"))
	b.add_child(h)
	b.pressed.connect(func() -> void: hud.open_page(to, -1, {}))
	return b


static func _lot(hud: Hud, g: Game, l: Lot) -> Button:
	var b: Button = Button.new()
	b.theme_type_variation = "Row"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 62)
	var h: HBoxContainer = Kit.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -12
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tv: VBoxContainer = Kit.vbox(1)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Label = Kit.label("%s, %s" % [l.title(), g.building_of(l).name], "H2")
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(t)
	var gain: int = g.value_of(l) - l.buy_price - l.invested
	tv.add_child(Kit.label("%s · %s depuis l'achat" % [Kit.short_money(g.value_of(l)), ("+" if gain >= 0 else "") + Kit.short_money(gain)], "Caption"))
	h.add_child(tv)
	var y: float = net_yield(g, l)
	var state: String = "Travaux" if l.in_works() else ("À vendre" if l.selling else ("Vide" if l.rent_mode == "" else Catalog.pct(y, 1) + " / an"))
	var yl: Label = Kit.label(state, "H2")
	yl.add_theme_color_override("font_color", Kit.SLATE_SOFT if l.in_works() or l.selling else (Kit.RED if l.rent_mode == "" or y < 0.0 else Kit.GREEN))
	h.add_child(yl)
	b.add_child(h)
	b.pressed.connect(func() -> void: hud.open_page("lot", l.id, {}))
	return b
