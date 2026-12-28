class_name PagesInvest
extends RefCounted
## Marchés financiers (sim/markets.gd) : portefeuille, familles de titres, fiche d'un titre avec courbe par période,
## versement mensuel, seuils de vente automatiques, livret et obligations de 1 à 5 ans.

const FAMILY_COLORS: Dictionary = {"Fonds": Color("1F3B63"), "Rendement": Color("3E8E6B"), "Montagne": Color("4F8FC0"), "Refuge": Color("C99A3B"), "Audacieux": Color("C2543A"),
	"Livret": Color("A9B7C6"), "Obligations": Color("7A6BA8")}
const FAMILY_NOTE: Dictionary = {"Fonds": "Des centaines d'entreprises en une part : le socle d'un portefeuille.", "Rendement": "Des dividendes versés tous les trois mois.",
	"Montagne": "Votre vallée en bourse : la neige et la fréquentation font les cours.", "Refuge": "Pour amortir les krachs.", "Audacieux": "Fort potentiel, fort risque : à petite dose."}


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _plus(v: int) -> String:
	return ("+" if v >= 0 else "") + Catalog.money(v)


static func latent(m: Markets) -> int:
	var s: int = 0
	for a: Dictionary in Catalog.ASSETS:
		s += m.position_value(String(a["id"])) - m.position_basis(String(a["id"]))
	return s


## Répartition par famille : [[nom, montant]].
static func split(m: Markets) -> Array[Array]:
	var by: Dictionary = {}
	for a: Dictionary in Catalog.ASSETS:
		var f: String = Markets.family(String(a["id"]))
		by[f] = int(by.get(f, 0)) + m.position_value(String(a["id"]))
	by["Livret"] = m.livret
	by["Obligations"] = m.bonds_value()
	var out: Array[Array] = []
	for k: Variant in by:
		if int(by[k]) > 0:
			out.append([String(k), int(by[k])])
	out.sort_custom(func(x: Array, y: Array) -> bool: return int(x[1]) > int(y[1]))
	return out


static func risk_name(r: float) -> String:
	return "Prudent" if r < 0.22 else ("Équilibré" if r < 0.42 else ("Dynamique" if r < 0.62 else "Très risqué"))


static func advice(g: Game) -> String:
	var m: Markets = g.markets
	var v: int = m.value()
	if v == 0:
		return "Pour commencer : le livret pour les imprévus, puis un versement mensuel sur le Fonds Monde."
	var parts: Array[Array] = split(m)
	if m.risk() > 0.62:
		return "Votre portefeuille bougera beaucoup. Un peu de Fonds Monde, d'or ou d'obligations le calmerait."
	if not parts.is_empty() and float(int(parts[0][1])) / float(v) > 0.7 and String(parts[0][0]) in ["Montagne", "Rendement"]:
		return "Presque tout est dans la famille %s. Votre immobilier dépend déjà de la vallée : diversifiez ailleurs." % String(parts[0][0])
	if m.stocks_value() == 0:
		return "Tout est garanti mais rapporte peu. Sur plusieurs années, une part en bourse fait souvent mieux."
	return "Portefeuille équilibré. Laissez le temps travailler : vendre à chaque baisse coûte cher en frais."


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var m: Markets = g.markets
	var pages: Pages = hud.pages
	var cash: int = maxi(0, g.cash)
	var c: PanelContainer = Kit.card("Ink")
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var k: Label = Kit.label("VOS PLACEMENTS", "Caption")
	k.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	v.add_child(k)
	var big: Label = Kit.label(Catalog.money(m.value()), "Big")
	big.add_theme_color_override("font_color", Kit.CREAM)
	v.add_child(big)
	var lat: int = latent(m)
	v.add_child(Kit.stats_row([["Gain en cours", ("+" if lat >= 0 else "") + Kit.short_money(lat), Color("8FD6A8") if lat >= 0 else Color("F0A36B")], ["Par an", Kit.short_money(m.yearly_income(g))],
		["Déjà encaissé", Kit.short_money(m.income + m.realized)]], true))
	body.add_child(c)
	# Portefeuille.
	var parts: Array[Array] = split(m)
	if not parts.is_empty():
		var pc: PanelContainer = Kit.card()
		var pv: VBoxContainer = Kit.vbox(7)
		pc.add_child(pv)
		var segs: Array = []
		for p: Array in parts:
			segs.append([p[1], FAMILY_COLORS[p[0]]])
		pv.add_child(PagesWealth.share_bar(segs))
		for p2: Array in parts:
			var h: HBoxContainer = Kit.hbox(8)
			h.add_child(PagesWealth.dot(FAMILY_COLORS[p2[0]] as Color))
			var n: Label = Kit.label(String(p2[0]))
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(n)
			h.add_child(Kit.label(Catalog.pct(float(int(p2[1])) / float(maxi(1, m.value()))), "Caption"))
			h.add_child(Kit.label(Catalog.money(int(p2[1])), "H2"))
			pv.add_child(h)
		pv.add_child(Kit.kv("Profil de risque", risk_name(m.risk()), Kit.INK, true))
		pv.add_child(Kit.progress(m.risk(), Kit.GREEN if m.risk() < 0.42 else (Kit.BRASS if m.risk() < 0.62 else Kit.RED)))
		if m.worth.size() > 1:
			var ch: Chart = Chart.new()
			ch.values = m.worth
			ch.custom_minimum_size = Vector2(0, 110)
			pv.add_child(ch)
		body.add_child(pc)
	body.add_child(_note("Conseil : " + advice(g), Kit.BRASS_DARK))
	if m.plan_total() > 0:
		body.add_child(_note("Versements programmés : %s par mois." % Catalog.money(m.plan_total())))
	# Rubriques.
	var tab: String = String(state.get("tab", "bourse"))
	body.add_child(pages._seg([["bourse", "Bourse"], ["surs", "Sans risque"], ["mouv", "Actualité"]], tab, func(key: Variant) -> void:
		state["tab"] = String(key)
		hud.rerender()))
	match tab:
		"surs":
			_safe(hud, g, state, body, cash)
		"mouv":
			_news(hud, g, body)
		_:
			for f: String in Catalog.ASSET_FAMILIES:
				body.add_child(Kit.section(f))
				body.add_child(_note(String(FAMILY_NOTE[f])))
				for a: Dictionary in Catalog.ASSETS:
					if Markets.family(String(a["id"])) == f:
						body.add_child(pages._asset_row(a))
			body.add_child(_note("Courtage %s par ordre (minimum %s). Flat tax de 30 %% sur les gains et les dividendes ; les pertes s'imputent sur les gains suivants." % [
				Catalog.pct(Catalog.BROKER_FEE, 1), Catalog.money(Catalog.BROKER_MIN)]))
			if m.loss_carry > 0:
				body.add_child(_note("Pertes à imputer : %s." % Catalog.money(m.loss_carry)))
	return {"title": "Marchés et placements", "sub": "%s disponibles" % Catalog.money(cash), "live": true}


static func _safe(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer, cash: int) -> void:
	var m: Markets = g.markets
	var pages: Pages = hud.pages
	var lc: PanelContainer = Kit.card()
	var lv: VBoxContainer = Kit.vbox(6)
	lc.add_child(lv)
	var lh: HBoxContainer = Kit.hbox(6)
	var lt: Label = Kit.label("Livret d'épargne", "H2")
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lh.add_child(lt)
	lh.add_child(Kit.chip(Catalog.pct(Catalog.LIVRET_RATE, 1) + " net", Kit.GREEN))
	lv.add_child(lh)
	lv.add_child(Kit.kv("Solde", "%s / %s" % [Catalog.money(m.livret), Catalog.money(Catalog.LIVRET_CAP)]))
	lv.add_child(_note("Sans risque, sans impôt, retrait à tout moment. Intérêts versés chaque mois."))
	var row: HBoxContainer = Kit.hbox(8)
	var room: int = mini(cash, maxi(0, Catalog.LIVRET_CAP - m.livret))
	var dep: Button = Kit.button("Verser %s" % Kit.short_money(room), "", func() -> void:
		pages._err(m.livret_deposit(g, room))
		hud.rerender())
	dep.disabled = room <= 0
	dep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(dep)
	var wd: Button = Kit.button("Tout retirer", "", func() -> void:
		pages._err(m.livret_withdraw(g, m.livret))
		hud.rerender())
	wd.disabled = m.livret <= 0
	wd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(wd)
	lv.add_child(row)
	body.add_child(lc)
	var bc: PanelContainer = Kit.card()
	var bv: VBoxContainer = Kit.vbox(6)
	bc.add_child(bv)
	var days: int = int(state.get("days", 360))
	var bh: HBoxContainer = Kit.hbox(6)
	var bt: Label = Kit.label("Obligations d'État", "H2")
	bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(bt)
	bh.add_child(Kit.chip(Catalog.pct(m.bond_rate(g, days) / 100.0, 2) + " / an", Kit.SKY))
	bv.add_child(bh)
	bv.add_child(_note("Plus vous bloquez longtemps, plus le taux est élevé. Capital garanti, intérêts versés à la fin."))
	var kinds: Array = []
	for kd: Array in Catalog.BOND_KINDS:
		kinds.append([int(kd[0]), String(kd[1])])
	bv.add_child(pages._seg(kinds, days, func(key: Variant) -> void:
		state["days"] = int(key)
		hud.rerender()))
	var amt: int = int(state.get("bond", 50000))
	bv.add_child(pages._seg([[10000, "10 k€"], [50000, "50 k€"], [200000, "200 k€"], [1000000, "1 M€"]], amt, func(key2: Variant) -> void:
		state["bond"] = int(key2)
		hud.rerender()))
	var gain: int = int(float(amt) * m.bond_rate(g, days) / 100.0 * float(days) / 360.0 * (1.0 - Catalog.FLAT_TAX))
	bv.add_child(Kit.kv("Vous récupérez", "%s, dont %s nets" % [Catalog.money(amt + gain), Catalog.money(gain)]))
	var bb: Button = Kit.button("Souscrire %s" % Catalog.money(amt), "Primary", func() -> void:
		pages._err(m.buy_bond(g, amt, days))
		hud.rerender())
	bb.disabled = amt > cash
	bv.add_child(bb)
	for b: Dictionary in m.bonds:
		bv.add_child(Kit.kv("%s à %s" % [Catalog.money(int(b["amount"])), Catalog.pct(float(b["rate"]) / 100.0, 2)], "dans " + Catalog.days(int(b["end"]) - g.day)))
	body.add_child(bc)


static func _news(hud: Hud, g: Game, body: VBoxContainer) -> void:
	var m: Markets = g.markets
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(5)
	c.add_child(v)
	v.add_child(Kit.kv("Taux directeur", Catalog.pct(g.rate / 100.0, 2), Kit.INK, true))
	v.add_child(_note("Quand il monte, la foncière et la tech souffrent, la banque et les obligations rapportent plus."))
	v.add_child(Kit.kv("Attrait de la station", "%d / 100" % int(g.station_attract())))
	v.add_child(_note("Il porte les titres de la famille Montagne."))
	body.add_child(c)
	body.add_child(Kit.section("Les mouvements du mois"))
	var list: Array = Catalog.ASSETS.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return m.change(String(a["id"]), 30) > m.change(String(b["id"]), 30))
	for a2: Variant in list:
		var id: String = String((a2 as Dictionary)["id"])
		var ch: float = m.change(id, 30)
		var b2: Button = Kit.button("", "Row", func() -> void: hud.open_page("asset", -1, {"asset": id, "amount": 20000}))
		b2.custom_minimum_size = Vector2(0, 48)
		var h: HBoxContainer = Kit.hbox(8)
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 12
		h.offset_right = -12
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(PagesWealth.dot(FAMILY_COLORS[Markets.family(id)] as Color))
		var n: Label = Kit.label(String((a2 as Dictionary)["name"]))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		h.add_child(Kit.label(m.trend(id), "Caption"))
		var l: Label = Kit.label(("+" if ch >= 0.0 else "") + Catalog.pct(ch, 1), "H2")
		l.add_theme_color_override("font_color", Kit.GREEN if ch >= 0.0 else Kit.RED)
		h.add_child(l)
		b2.add_child(h)
		body.add_child(b2)


## Fiche d'un titre.
static func asset(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var id: String = String(state.get("asset", "index"))
	var a: Dictionary = Catalog.asset(id)
	var m: Markets = g.markets
	var pages: Pages = hud.pages
	var span: int = int(state.get("span", 360))
	var hist: Array = m.history.get(id, []) as Array
	var chg: float = m.change(id, span)
	var names: Dictionary = {30: "Sur un mois", 90: "Sur trois mois", 360: "Sur un an", 720: "Sur deux ans"}
	body.add_child(Kit.stats_row([["Cours", Pages._price_text(m.price(id))], [String(names[span]), ("+" if chg >= 0.0 else "") + Catalog.pct(chg, 1), Kit.GREEN if chg >= 0.0 else Kit.RED],
		["Dividende", Catalog.pct(Markets.yield_of(id), 1) if Markets.yield_of(id) > 0.0 else "Aucun"]]))
	var chart: Control = pages._price_chart(hist.slice(maxi(0, hist.size() - span - 1)), true)
	chart.custom_minimum_size = Vector2(0, 170)
	body.add_child(chart)
	body.add_child(pages._seg([[30, "1 mois"], [90, "3 mois"], [360, "1 an"], [720, "2 ans"]], span, func(key: Variant) -> void:
		state["span"] = int(key)
		hud.rerender()))
	body.add_child(_note(String(a["blurb"])))
	body.add_child(_note("%s · risque %s · rendement moyen visé %s par an, dividendes compris." % [m.trend(id), "faible" if float(a["sigma"]) < 0.16 else ("moyen" if float(a["sigma"]) < 0.27 else "élevé"),
		Catalog.pct(float(a["mu"]) + Markets.yield_of(id), 1)]))
	var held: int = m.position_value(id)
	if held > 0:
		var pc: PanelContainer = Kit.card()
		var pv: VBoxContainer = Kit.vbox(5)
		pc.add_child(pv)
		var lat: int = held - m.position_basis(id)
		pv.add_child(Kit.kv("Vous détenez", Catalog.money(held), Kit.INK, true))
		pv.add_child(Kit.kv("Plus-value en cours", "%s (%s)" % [_plus(lat), Catalog.pct(float(lat) / float(maxi(1, m.position_basis(id))), 1)], Kit.GREEN if lat >= 0 else Kit.RED))
		var frac: float = float(state.get("sell", 1.0))
		pv.add_child(pages._seg([[0.25, "Un quart"], [0.5, "La moitié"], [1.0, "Tout"]], frac, func(k: Variant) -> void:
			state["sell"] = float(k)
			hud.rerender()))
		var sp: Dictionary = m.sale_preview(id, frac)
		pv.add_child(Kit.kv("Frais · impôt", "%s · %s" % [Catalog.neg(int(sp["fee"])), Catalog.neg(int(sp["tax"]))]))
		pv.add_child(Kit.button("Vendre · %s nets" % Kit.short_money(int(sp["net"])), "Accent", func() -> void:
			pages._err(m.sell(g, id, frac))
			hud.rerender()))
		# Seuils automatiques.
		pv.add_child(Kit.separator())
		pv.add_child(Kit.label("Vendre tout seul", "H2"))
		var st: Dictionary = m.stops.get(id, {"hi": 0.0, "lo": 0.0}) as Dictionary
		var hi: float = float(st["hi"])
		var lo: float = float(st["lo"])
		pv.add_child(_note("Encaisser le gain à"))
		pv.add_child(pages._seg([[0.0, "Jamais"], [0.15, "+15 %"], [0.3, "+30 %"], [0.6, "+60 %"]], hi, func(k2: Variant) -> void:
			m.set_stop(id, float(k2), lo)
			hud.rerender()))
		pv.add_child(_note("Couper la perte à"))
		pv.add_child(pages._seg([[0.0, "Jamais"], [0.1, "-10 %"], [0.2, "-20 %"], [0.35, "-35 %"]], lo, func(k3: Variant) -> void:
			m.set_stop(id, hi, float(k3))
			hud.rerender()))
		body.add_child(pc)
	# Achat.
	var bc: PanelContainer = Kit.card()
	var bv: VBoxContainer = Kit.vbox(6)
	bc.add_child(bv)
	bv.add_child(Kit.label("Acheter", "H2"))
	var avail: int = maxi(0, g.cash)
	var opts: Array = pages._amounts(avail)
	if opts.is_empty():
		bv.add_child(_note("Pas de trésorerie disponible : on n'achète pas d'actions à découvert."))
	else:
		var amt: int = mini(int(state.get("amount", 20000)), avail)
		bv.add_child(pages._seg(opts, amt, func(k4: Variant) -> void:
			state["amount"] = int(k4)
			hud.rerender()))
		bv.add_child(Kit.kv("Frais de courtage", Catalog.neg(Markets.fee_for(amt))))
		var bb: Button = Kit.button("Acheter · %s" % Catalog.money(amt), "Primary", func() -> void:
			pages._err(m.buy(g, id, amt))
			hud.rerender())
		bb.disabled = amt < 500
		bv.add_child(bb)
	body.add_child(bc)
	# Versement mensuel.
	var mc: PanelContainer = Kit.card()
	var mv: VBoxContainer = Kit.vbox(6)
	mc.add_child(mv)
	mv.add_child(Kit.label("Verser chaque mois", "H2"))
	mv.add_child(pages._seg([[0, "Non"], [1000, "1 k€"], [5000, "5 k€"], [20000, "20 k€"]], int(m.plans.get(id, 0)), func(k5: Variant) -> void:
		m.set_plan(id, int(k5))
		hud.rerender()))
	mv.add_child(_note("Acheter un peu tous les mois lisse les hauts et les bas. Sauté si votre trésorerie est trop basse."))
	body.add_child(mc)
	return {"title": String(a["name"]), "sub": "Bourse · " + Markets.family(id), "live": true}
