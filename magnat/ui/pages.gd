class_name Pages
extends RefCounted
## Contenu des fiches de la feuille coulissante. Chaque page remplit `body` et renvoie
## {title, sub, live (rafraîchie chaque jour), building (id à mettre en évidence)}.

var hud: Hud
var game: Game


func _init(h: Hud, g: Game) -> void:
	hud = h
	game = g


func build(kind: String, id: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	match kind:
		"market":
			return _market(state, body)
		"mine":
			return _mine(body)
		"bank":
			return _bank(state, body)
		"works":
			return _works(body)
		"station":
			return _station(body)
		"building":
			return _building(id, body)
		"lot":
			return _lot(id, state, body)
		"auction":
			return _auction(state, body)
		"offer":
			return _offer(id, state, body)
		"rent":
			return _rent(id, state, body)
		"renovate":
			return _renovate(id, state, body)
		"sell":
			return _sell(id, state, body)
		"plot":
			return _plot(id, body)
		"program":
			return _program(id, state, body)
		"project":
			return PagesPromo.project(hud, game, id, body)
		"domain":
			return PagesResort.page(hud, game, body)
		"butler":
			return PagesButler.page(hud, game, body)
		"journal":
			return _journal(body)
		"invest":
			return _invest(state, body)
		"asset":
			return _asset(state, body)
		"venture":
			return _venture(id, body)
		"venture_open":
			return _venture_open(id, body)
	return {"title": "?"}


# =============================================================================================
# Lignes réutilisables
# =============================================================================================

func _lot_row(l: Lot, show_building: bool = true) -> Button:
	var b: Building = game.building_of(l)
	var row: Button = Button.new()
	row.theme_type_variation = "ListRow"
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, 74)
	var h: HBoxContainer = Kit.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -10
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar: ColorRect = ColorRect.new()
	bar.color = Kit.DISTRICT_COLORS[Catalog.district_index(b.district)]
	bar.custom_minimum_size = Vector2(4, 40)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(bar)
	h.add_child(Icon.make(Icon.kind_vignette(l.kind), Kit.INK, 42.0))
	var v: VBoxContainer = Kit.vbox(1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Label = Kit.label(l.title(), "H2")
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(t)
	var sub: String = (b.name + " · " + String(Catalog.district(b.district)["name"])) if show_building else l.label
	var s: Label = Kit.label(sub, "Caption")
	s.clip_text = true
	s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(s)
	h.add_child(v)
	var right: VBoxContainer = Kit.vbox(2)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if l.owner == 0:
		var val: Label = Kit.label(Kit.short_money(game.value_of(l)), "H2")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right.add_child(val)
		right.add_child(_status_chip(l))
	elif l.listed:
		var ask: Label = Kit.label(Kit.short_money(l.ask), "H2")
		ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right.add_child(ask)
		right.add_child(_deal_chip(l))
	elif game.auction_lot() == l:
		var bidl: Label = Kit.label(Kit.short_money(int(game.auction["bid"])), "H2")
		bidl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right.add_child(bidl)
		right.add_child(Kit.chip("Enchères", Color("7A1E25")))
	else:
		var own: Label = Kit.label(_owner_name(l.owner), "Caption")
		own.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right.add_child(own)
	h.add_child(right)
	row.add_child(h)
	var lid: int = l.id
	row.pressed.connect(func() -> void: hud.open_page("lot", lid))
	return row


## Liste de lignes collées : chaque ligne (74 px) dessine sa carte en retrait de 5 px,
## si bien qu'un appui entre deux cartes ouvre toujours l'une d'elles.
func _rows(body: VBoxContainer) -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox(0)
	body.add_child(v)
	return v


func _owner_name(o: int) -> String:
	if o == 0:
		return "Vous"
	if o > 0:
		return String(Catalog.RIVALS[o - 1]["name"])
	return "Particulier"


func _deal_chip(l: Lot) -> PanelContainer:
	var r: float = float(l.ask) / maxf(1.0, float(game.value_of(l)))
	if l.motive == "succession":
		return Kit.chip("Succession", Kit.GOLD)
	if r < 0.95:
		return Kit.chip("Bonne affaire", Kit.GREEN)
	if r > 1.07:
		return Kit.chip("Cher", Kit.RED)
	if l.motive == "pressé":
		return Kit.chip("Vendeur pressé", Kit.SKY)
	return Kit.chip("Au prix", Kit.SLATE_SOFT)


func _status_chip(l: Lot) -> PanelContainer:
	if l.in_works():
		return Kit.chip("Travaux · %d j" % l.work_days_left, Color("2B3A44"), Color("F2C46B"))
	if l.selling:
		return Kit.chip("En vente", Kit.GOLD)
	match l.rent_mode:
		"saison":
			return Kit.chip("Saisonnier", Kit.SKY)
		"luxe":
			return Kit.chip("Conciergerie", Kit.INK, Kit.BRASS_LIGHT)
		"hotel":
			return Kit.chip("Hôtel exploité", Kit.INK, Kit.BRASS_LIGHT)
		"exploit":
			return Kit.chip("Ouvert", Kit.INK, Kit.BRASS_LIGHT)
		"annee":
			return Kit.chip("Loué à l'année" if l.tenant else "Cherche locataire", Kit.GREEN if l.tenant else Kit.SLATE_SOFT)
	return Kit.chip("Libre", Kit.SLATE_SOFT)


func _stars(n: int) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(1)
	for i: int in 5:
		h.add_child(Icon.make("star" if i < n else "star_empty", Kit.GOLD, 15.0))
	return h


func _fact(title: String, value: Control) -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Kit.label(title.to_upper(), "Caption"))
	v.add_child(value)
	return v


func _grid() -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 10)
	return g


func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


func _err(text: String) -> void:
	if text != "":
		hud.toast(text, "bad")


func _seg(options: Array, current: Variant, cb: Callable, disabled: Array = []) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(6)
	for o: Variant in options:
		var arr: Array = o as Array
		var b: Button = Button.new()
		b.theme_type_variation = "Seg"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = String(arr[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44.0
		b.button_pressed = arr[0] == current
		b.disabled = disabled.has(arr[0])
		var key: Variant = arr[0]
		b.pressed.connect(func() -> void: cb.call(key))
		h.add_child(b)
	return h


func _slider(min_v: float, max_v: float, step: float, value: float, cb: Callable) -> HSlider:
	var s: HSlider = HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 44)
	s.focus_mode = Control.FOCUS_ALL
	s.value_changed.connect(cb)
	return s


# =============================================================================================
# Marché
# =============================================================================================

func _market(state: Dictionary, body: VBoxContainer) -> Dictionary:
	var tab: String = String(state.get("tab", "lots"))
	var lots: Array[Lot] = game.listings()
	var plots: Array[Building] = game.plot_listings()
	body.add_child(_seg([["lots", "Biens (%d)" % lots.size()], ["plots", "Terrains (%d)" % plots.size()]], tab,
		func(k: Variant) -> void:
			state["tab"] = k
			hud.rerender()))
	if not game.auction.is_empty():
		body.add_child(_auction_card())
	if tab == "lots":
		body.add_child(_note("Prix au m² : Front de neige %s · Centre %s · Adret %s · Granges %s" % [
			Kit.short_money(game.district_price("front")), Kit.short_money(game.district_price("centre")),
			Kit.short_money(game.district_price("adret")), Kit.short_money(game.district_price("granges"))]))
		if game.city != null:
			PagesPromo.demand(game, body)
		if lots.is_empty():
			body.add_child(_note("Aucune annonce pour l'instant. Revenez dans quelques jours."))
		var list: VBoxContainer = _rows(body)
		for l: Lot in lots:
			list.add_child(_lot_row(l))
	else:
		body.add_child(_note("Le foncier nu se paie comptant. Construisez ensuite chalets ou résidences selon le plan d'urbanisme."))
		var plist: VBoxContainer = _rows(body)
		for p: Building in plots:
			plist.add_child(_plot_row(p))
		if plots.is_empty():
			body.add_child(_note("Aucun terrain à vendre."))
	return {"title": "Marché", "sub": "%d annonces · %s" % [lots.size() + plots.size(), WorldGen.STATION_NAME], "live": true}


func _plot_row(p: Building) -> Button:
	var row: Button = Button.new()
	row.theme_type_variation = "ListRow"
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, 74)
	var h: HBoxContainer = Kit.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -10
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar: ColorRect = ColorRect.new()
	bar.color = Kit.DISTRICT_COLORS[Catalog.district_index(p.district)]
	bar.custom_minimum_size = Vector2(4, 40)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	h.add_child(Icon.make("v_plot", Kit.INK, 42.0))
	var v: VBoxContainer = Kit.vbox(1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(Kit.label(p.name, "H2"))
	var sub: String = "%s m² · %s m² constructibles" % [Catalog.group(p.plot_area), Catalog.group(p.sdp_max)]
	if p.plot_owner == 0:
		match p.phase:
			"permit":
				sub = "Permis en instruction · %d j" % p.days_left
			"build":
				sub = "Chantier · %d %%" % int(p.progress() * 100.0)
			_:
				sub = "À vous · prêt à construire"
	v.add_child(Kit.label(sub, "Caption"))
	h.add_child(v)
	if p.plot_owner != 0:
		h.add_child(Kit.label(Kit.short_money(game.plot_value(p)), "H2"))
	row.add_child(h)
	var pid: int = p.id
	row.pressed.connect(func() -> void: hud.open_page("plot", pid))
	return row


# =============================================================================================
# Mes biens
# =============================================================================================

func _mine(body: VBoxContainer) -> Dictionary:
	var mine: Array[Lot] = game.my_lots()
	var value: int = 0
	var rent: int = 0
	for l: Lot in mine:
		value += game.value_of(l)
		rent += l.month_income
	var c: PanelContainer = Kit.card("Ink")
	var g: GridContainer = _grid()
	c.add_child(g)
	for kv: Array in [["Valeur du parc", Catalog.money(value)], ["Dette restante", Catalog.money(game.total_debt())],
			["Loyers ce mois-ci", Catalog.money(rent)], ["Biens", str(mine.size())]]:
		var v: VBoxContainer = Kit.vbox(0)
		var k: Label = Kit.label(String(kv[0]).to_upper(), "Caption")
		k.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
		v.add_child(k)
		v.add_child(Kit.label(String(kv[1]), "LightValue"))
		g.add_child(v)
	body.add_child(c)
	if mine.is_empty() and game.my_plots().is_empty():
		body.add_child(_note("Vous ne possédez encore rien. Ouvrez le Marché : un studio au centre-village est un excellent premier pas."))
		body.add_child(Kit.button("Voir le Marché", "Primary", func() -> void:
			hud._stack.clear()
			hud.open_page("market", -1)))
	if not mine.is_empty():
		body.add_child(PagesButler.card(hud, game))
	var list: VBoxContainer = _rows(body)
	for l2: Lot in mine:
		list.add_child(_lot_row(l2))
	for p: Building in game.my_plots():
		list.add_child(_plot_row(p))
	return {"title": "Mes biens", "sub": "%d lot%s · %d terrain%s" % [mine.size(), "s" if mine.size() > 1 else "", game.my_plots().size(), "s" if game.my_plots().size() > 1 else ""], "live": true}


# =============================================================================================
# Banque
# =============================================================================================

func _bank(state: Dictionary, body: VBoxContainer) -> Dictionary:
	var loans: Array[Lot] = []
	for l: Lot in game.my_lots():
		if l.loan_left > 0:
			loans.append(l)
	var income: int = game.monthly_income()
	var debt_m: int = game.monthly_debt()
	var interest_left: int = 0
	for l0: Lot in loans:
		interest_left += maxi(0, l0.loan_monthly * _months_left(l0) - l0.loan_left)
	# --- Tableau de bord ---
	var c: PanelContainer = Kit.card("Ink")
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var k: Label = Kit.label("DETTE TOTALE", "Caption")
	k.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	v.add_child(k)
	var big: Label = Kit.label(Catalog.money(game.total_debt()), "Big")
	big.add_theme_color_override("font_color", Kit.CREAM)
	v.add_child(big)
	v.add_child(Kit.stats_row([["Mensualités", Catalog.money(debt_m) + " / mois"], ["Intérêts restants", Kit.short_money(interest_left)]], true))
	var pend: Dictionary = game.city.pending(game) if game.city != null else {}
	if int(pend.get("debt", 0)) > 0:
		var pl: Label = Kit.label("Dont chantiers en cours : %s, soit %s / mois à partir des livraisons." % [Catalog.money(int(pend["debt"])),
			Catalog.money(int(pend["monthly"]))], "Light", true)
		pl.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
		v.add_child(pl)
	var ratio: float = float(debt_m) / float(maxi(income, 1))
	var rh: HBoxContainer = Kit.hbox(6)
	var rl: Label = Kit.label("Taux d'endettement", "Light")
	rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rh.add_child(rl)
	var rv: Label = Kit.label("%s  /  limite %s" % [Catalog.pct(ratio), Catalog.pct(Catalog.DEBT_RATIO)], "Light")
	rv.add_theme_color_override("font_color", Kit.BRASS_LIGHT if ratio <= Catalog.DEBT_RATIO * 0.8 else Color("F0A36B"))
	rh.add_child(rv)
	v.add_child(rh)
	var gauge: Chart.Gauge = Chart.Gauge.new()
	gauge.value = ratio / 0.6
	gauge.limit = Catalog.DEBT_RATIO / 0.6
	gauge.dark = true
	v.add_child(gauge)
	var room: int = game.room_monthly()
	var cap: int = _capital_for(room, game.loan_rate(20), 20)
	var capl: Label = Kit.label("Capacité restante : %s / mois, soit environ %s sur 20 ans à %s." % [Kit.short_money(room),
		Kit.short_money(cap), Catalog.pct(game.loan_rate(20) / 100.0, 2)], "Light", true)
	capl.add_theme_color_override("font_color", Kit.CREAM_DEEP)
	v.add_child(capl)
	body.add_child(c)
	# --- Un encart par prêt ---
	if loans.is_empty():
		body.add_child(_note("Aucun prêt en cours. La banque finance jusqu'à 90 % d'un achat et 85 % d'une construction, selon vos revenus."))
	else:
		body.add_child(Kit.section("Vos prêts · %d" % loans.size()))
		for l2: Lot in loans:
			body.add_child(_loan_card(l2))
		body.add_child(_note("Renégocier : possible quand les taux baissent d'au moins 0,4 point (1 % du capital + 1 500 € de frais). Solder coûte 2 % de pénalité."))
		# --- Échéancier ---
		body.add_child(Kit.section("Échéancier de la dette"))
		var proj: Array[int] = _debt_schedule(loans)
		var ch: Chart = Chart.new()
		ch.values = proj
		ch.accent_last = false
		ch.fill_color = Color(Kit.RED, 0.10)
		ch.line_color = Kit.RED
		ch.left_label = "Aujourd'hui · " + Kit.short_money(proj[0])
		ch.right_label = "Dette soldée · %s" % _month_label(proj.size() - 1)
		for yr: int in range(5, int((proj.size() - 1) / 12) + 1, 5):
			ch.marks.append([yr * 12, "%d ans" % yr])
		ch.custom_minimum_size = Vector2(0, 150)
		body.add_child(ch)
		var in5: int = proj[mini(60, proj.size() - 1)]
		body.add_child(_note("Dans 5 ans, il restera %s à rembourser si vous n'empruntez plus." % Catalog.money(in5)))
	# --- Simulateur ---
	body.add_child(Kit.section("Combien puis-je emprunter ?"))
	body.add_child(_borrow_sim(state))
	# --- Revenus retenus ---
	var card: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(5)
	card.add_child(v2)
	v2.add_child(Kit.kv("Revenus retenus par la banque", Catalog.money(income) + " / mois"))
	v2.add_child(_note("Revenus d'activité %s + 80 %% des loyers et des bénéfices de vos commerces." % Catalog.money(Catalog.SALARY)))
	v2.add_child(Kit.kv("Trésorerie", Catalog.money(game.cash), Kit.RED if game.cash < 0 else Kit.SLATE))
	if game.cash < 0:
		v2.add_child(_note("Découvert : agios de %s par an, et au-delà de %s la banque finit par vendre un bien." % [
			Catalog.pct(Catalog.OVERDRAFT_RATE), Catalog.money(-Catalog.OVERDRAFT_LIMIT)], Kit.RED))
	body.add_child(card)
	body.add_child(_invest_card())
	body.add_child(Kit.section("Patrimoine net, mois par mois"))
	var chart: Chart = Chart.new()
	chart.values = game.worth_history
	chart.custom_minimum_size = Vector2(0, 130)
	body.add_child(chart)
	if not game.last_report.is_empty():
		body.add_child(Kit.button("Revoir le dernier bilan", "", func() -> void: hud.show_report(game.last_report)))
	return {"title": "Banque", "sub": "Banque des Cimes · conseiller M. Perrin", "live": true}


## Encart d'un prêt : bien financé, capital restant, mensualité, taux, fin, progression, actions.
func _loan_card(l: Lot) -> PanelContainer:
	var lc: PanelContainer = Kit.card()
	var lv: VBoxContainer = Kit.vbox(6)
	lc.add_child(lv)
	var lh: HBoxContainer = Kit.hbox(6)
	var lt: Label = Kit.label(l.title(), "H2")
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lt.clip_text = true
	lh.add_child(lt)
	lh.add_child(Kit.chip(Catalog.pct(l.loan_rate / 100.0, 2), Kit.INK, Kit.BRASS_LIGHT))
	lv.add_child(lh)
	var b: Building = game.building(l.building)
	var what: String = "Prêt de construction" if l.is_new else "Prêt immobilier"
	lv.add_child(_note("%s · %s" % [what, b.name if b != null else ""]))
	var left: int = _months_left(l)
	var elapsed: int = maxi(0, (game.day - l.buy_day) / Catalog.DAYS_PER_MONTH)
	var total: int = maxi(1, elapsed + left)
	var p0: int = _capital_for(l.loan_monthly, l.loan_rate, 0, total)
	var paid: float = clampf(1.0 - float(l.loan_left) / float(maxi(maxi(p0, l.loan_left), 1)), 0.0, 1.0)
	lv.add_child(Kit.stats_row([["Capital restant", Kit.short_money(l.loan_left)], ["Mensualité", Catalog.money(l.loan_monthly)],
		["Fin", _month_label(left)]]))
	var ph: HBoxContainer = Kit.hbox(6)
	var pl: Label = Kit.label("Remboursé %s" % Catalog.pct(paid), "Caption")
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(pl)
	ph.add_child(Kit.label("encore %s" % _duration(left), "Caption"))
	lv.add_child(ph)
	lv.add_child(Kit.progress(paid, Kit.GREEN))
	var row: HBoxContainer = Kit.hbox(8)
	var lid: int = l.id
	if game.can_renegotiate(l):
		var rb: Button = Kit.button("Renégocier à %s" % Catalog.pct(game.loan_rate(20) / 100.0, 2), "Primary", func() -> void:
			_err(game.renegotiate(game.lot(lid))))
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rb)
	var pb: Button = Kit.button("Solder · %s" % Kit.short_money(l.loan_left + int(float(l.loan_left) * 0.02)), "", func() -> void:
		_err(game.repay_loan(game.lot(lid))))
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(pb)
	lv.add_child(row)
	return lc


## Simulateur d'emprunt : montant et durée → mensualité, taux, coût du crédit, avis de la banque.
func _borrow_sim(state: Dictionary) -> PanelContainer:
	var cardc: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	cardc.add_child(v)
	var years: int = int(state.get("sim_years", 20))
	if not state.has("sim_amount"):
		# Par défaut : ce que la banque accorderait aujourd'hui sur 20 ans (arrondi à 10 000 €).
		state["sim_amount"] = clampi(_capital_for(game.room_monthly(), game.loan_rate(20), 20) / 10000 * 10000, 20000, 2000000)
	var amount: int = int(state["sim_amount"])
	var amt_l: Label = Kit.label("", "Value")
	v.add_child(amt_l)
	var res: HBoxContainer = Kit.hbox(8)
	var verdict: Label = _note("")
	var refresh: Callable = func() -> void:
		var a: int = int(state["sim_amount"])
		var y: int = int(state.get("sim_years", 20))
		var r: float = game.loan_rate(y)
		var m: int = Catalog.monthly_payment(a, r, y)
		amt_l.text = "Emprunter %s sur %d ans" % [Catalog.money(a), y]
		for ch: Node in res.get_children():
			ch.queue_free()
		res.add_child(Kit.stat("Mensualité", Catalog.money(m)))
		res.add_child(Kit.stat("Taux", Catalog.pct(r / 100.0, 2)))
		res.add_child(Kit.stat("Coût du crédit", Kit.short_money(m * y * 12 - a)))
		var room: int = game.room_monthly()
		var max_a: int = _capital_for(room, r, y)
		if m <= room:
			verdict.text = "Accord probable : il reste %s / mois de marge (jusqu'à %s sur %d ans)." % [Kit.short_money(room - m), Kit.short_money(max_a), y]
			verdict.add_theme_color_override("font_color", Kit.GREEN)
		else:
			verdict.text = "Refus probable : mensualité au-delà de %s de vos revenus. Maximum sur %d ans : %s." % [
				Catalog.pct(Catalog.DEBT_RATIO), y, Kit.short_money(max_a)]
			verdict.add_theme_color_override("font_color", Kit.RED)
	var sl: HSlider = _slider(20000.0, 2000000.0, 10000.0, float(amount), func(val: float) -> void:
		state["sim_amount"] = int(val)
		refresh.call())
	v.add_child(sl)
	v.add_child(_seg([[15, "15 ans"], [20, "20 ans"], [25, "25 ans"]], years, func(key: Variant) -> void:
		state["sim_years"] = int(key)
		hud.rerender()))
	v.add_child(res)
	v.add_child(verdict)
	refresh.call()
	return cardc


## Nombre de mensualités restantes (même calcul que le bilan mensuel, donc même date que l'échéancier).
func _months_left(l: Lot) -> int:
	var one: Array[Lot] = [l]
	return _debt_schedule(one).size() - 1


## Dette totale projetée mois par mois (mêmes règles que le bilan mensuel), jusqu'à extinction.
func _debt_schedule(loans: Array[Lot]) -> Array[int]:
	var left: Array[int] = []
	for l: Lot in loans:
		left.append(l.loan_left)
	var out: Array[int] = []
	for _m: int in 481:
		var tot: int = 0
		for i: int in loans.size():
			tot += left[i]
		out.append(tot)
		if tot <= 0:
			break
		for i2: int in loans.size():
			if left[i2] > 0:
				var it: int = int(float(left[i2]) * loans[i2].loan_rate / 1200.0)
				left[i2] -= mini(left[i2], maxi(1, loans[i2].loan_monthly - it))
	return out


## Mois de jeu dans `months` mois : « mars an 14 ».
func _month_label(months: int) -> String:
	var mi: int = 10 + game.day / Catalog.DAYS_PER_MONTH + months
	return "%s an %d" % [Catalog.MONTH_SHORT[mi % 12], 1 + mi / 12]


func _duration(months: int) -> String:
	var y: int = months / 12
	var m: int = months % 12
	if y == 0:
		return "%d mois" % m
	if m == 0:
		return "%d an%s" % [y, "s" if y > 1 else ""]
	return "%d an%s %d mois" % [y, "s" if y > 1 else "", m]


func _capital_for(monthly: int, rate_pct: float, years: int, months: int = 0) -> int:
	if monthly <= 0:
		return 0
	var r: float = rate_pct / 1200.0
	var n: float = float(months if months > 0 else years * 12)
	if r <= 0.0:
		return int(float(monthly) * n)
	return int(float(monthly) * (1.0 - pow(1.0 + r, -n)) / r)


# =============================================================================================
# Chantiers
# =============================================================================================

func _works(body: VBoxContainer) -> Dictionary:
	var any: bool = false
	for l: Lot in game.my_lots():
		if l.in_works():
			any = true
			var c: PanelContainer = Kit.card()
			var v: VBoxContainer = Kit.vbox(4)
			c.add_child(v)
			v.add_child(Kit.label("%s · %s" % [String(Catalog.work(l.work_id)["name"]), l.title()], "H2"))
			v.add_child(Kit.label(game.building_of(l).name + " · " + String(Catalog.ARTISANS[l.work_artisan]["name"]), "Caption"))
			v.add_child(Kit.progress(1.0 - float(l.work_days_left) / float(maxi(1, l.work_days_total)), Kit.GOLD))
			v.add_child(Kit.kv("Fin prévue", "dans " + Catalog.days(l.work_days_left)))
			body.add_child(c)
	if PagesPromo.sites(hud, game, body):
		any = true
	for p: Building in game.my_plots():
		any = true
		body.add_child(_plot_row(p))
	if not any:
		body.add_child(_note("Aucun chantier en cours. Lancez des travaux depuis la fiche d'un de vos biens, ou achetez un terrain pour construire du neuf."))
	body.add_child(Kit.section("Artisans de la vallée"))
	for a: Dictionary in Catalog.ARTISANS:
		body.add_child(Kit.kv(String(a["name"]), "prix ×%s · délai ×%s · aléas %s" % [str(a["cost"]).replace(".", ","), str(a["time"]).replace(".", ","), Catalog.pct(float(a["risk"]))]))
	return {"title": "Chantiers", "sub": "Travaux et programmes neufs", "live": true}


# =============================================================================================
# Station
# =============================================================================================

func _station(body: VBoxContainer) -> Dictionary:
	if game.city != null:
		body.add_child(PagesResort.entry(hud, game))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(5)
	c.add_child(v)
	v.add_child(Kit.kv("Attractivité de la station", "%d / 100" % int(game.station_attract())))
	v.add_child(Kit.progress(game.station_attract() / 100.0, Kit.SKY))
	if absf(game.attract_bonus) >= 0.5:
		v.add_child(_note("Dont vos établissements : %s%d points. Des commerces bien notés font monter les prix autour." % [
			"+" if game.attract_bonus >= 0.0 else "", int(round(game.attract_bonus))]))
	v.add_child(Kit.kv("Relation avec la mairie", "%d / 100" % int(game.mairie)))
	v.add_child(Kit.progress(game.mairie / 100.0, Kit.GREEN))
	v.add_child(_note("La mairie aime les logements pour saisonniers et les fermes restaurées ; elle se méfie des projets de luxe."))
	body.add_child(c)
	body.add_child(Kit.section("Prix au m² par quartier"))
	var card: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(6)
	card.add_child(v2)
	var hist: Array[Array] = game.price_history
	var ref: Array = hist[maxi(0, hist.size() - 13)] if not hist.is_empty() else []
	for i: int in Catalog.DISTRICTS.size():
		var d: Dictionary = Catalog.DISTRICTS[i]
		var now: int = game.district_price(String(d["id"]))
		var h: HBoxContainer = Kit.hbox(8)
		var dot: ColorRect = ColorRect.new()
		dot.color = Kit.DISTRICT_COLORS[i]
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(dot)
		var name_l: Label = Kit.label(String(d["name"]), "Small")
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name_l)
		if not ref.is_empty():
			var was: int = int(ref[i])
			var ch: float = float(now - was) / maxf(1.0, float(was))
			var cl: Label = Kit.label(("+" if ch >= 0.0 else "") + Catalog.pct(ch, 1), "Caption")
			cl.add_theme_color_override("font_color", Kit.GREEN if ch >= 0.0 else Kit.RED)
			h.add_child(cl)
		h.add_child(Kit.label(Catalog.money(now), "H2"))
		v2.add_child(h)
	body.add_child(card)
	var ndone: int = 0
	for m0: Dictionary in Game.MISSIONS:
		if game.mission_done(String(m0["id"])):
			ndone += 1
	body.add_child(Kit.section("Défis · %d / %d" % [ndone, Game.MISSIONS.size()]))
	var mc: PanelContainer = Kit.card()
	var mv: VBoxContainer = Kit.vbox(6)
	mc.add_child(mv)
	for m: Dictionary in Game.MISSIONS:
		var done: bool = game.mission_done(String(m["id"]))
		var mh: HBoxContainer = Kit.hbox(8)
		mh.add_child(Icon.make("star" if done else "star_empty", Kit.GOLD if done else Kit.SLATE_SOFT, 18.0))
		var ml: Label = Kit.label(String(m["text"]), "Small", true)
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if done:
			ml.add_theme_color_override("font_color", Kit.SLATE_SOFT)
		mh.add_child(ml)
		mh.add_child(Kit.label("fait" if done else "+" + Kit.short_money(int(m["reward"])), "Caption"))
		mv.add_child(mh)
	body.add_child(mc)
	if hud.sound != null:
		body.add_child(Kit.section("Réglages"))
		var sh: HBoxContainer = Kit.hbox(8)
		var snd: Sound = hud.sound
		sh.add_child(_toggle("Sons : " + ("oui" if snd.enabled else "non"), snd.enabled, func() -> void:
			snd.set_enabled(not snd.enabled)
			hud.rerender()))
		sh.add_child(_toggle("Musique : " + ("oui" if snd.music_on else "non"), snd.music_on, func() -> void:
			snd.set_music(not snd.music_on)
			hud.rerender()))
		body.add_child(sh)
	if hud.markers.view != null:
		var opts: Array = StationView.LIGHTS
		body.add_child(Kit.label("Lumière du décor (sans effet sur la partie)", "Caption"))
		body.add_child(_seg(opts, StationView.light_mode, func(k: Variant) -> void:
			hud.markers.view.set_light_mode(String(k))
			hud.rerender()))
	body.add_child(Kit.section("Classement des investisseurs"))
	var board: Array[Array] = [["Vous", game.net_worth(), game.my_lots().size()]]
	for i2: int in Catalog.RIVALS.size():
		board.append([String(Catalog.RIVALS[i2]["name"]), game.rival_worth(i2), game.rival_count(i2)])
	board.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var card2: PanelContainer = Kit.card()
	var v3: VBoxContainer = Kit.vbox(6)
	card2.add_child(v3)
	for i3: int in board.size():
		var row: Array = board[i3]
		var you: bool = String(row[0]) == "Vous"
		v3.add_child(Kit.kv("%d. %s · %d lots" % [i3 + 1, String(row[0]), int(row[2])], Catalog.money(int(row[1])), Kit.RED if you else Kit.SLATE, you))
	body.add_child(card2)
	body.add_child(Kit.section("Journal"))
	for n: Dictionary in game.news.slice(0, 8):
		body.add_child(_note("%s · %s" % [_day_label(int(n["day"])), String(n["text"])], Kit.SLATE))
	body.add_child(Kit.button("Tout le journal", "", func() -> void: hud.open_page("journal", -1)))
	return {"title": WorldGen.STATION_NAME, "sub": "%s · altitude 1 850 m" % game.season_label(), "live": true}


func _day_label(d: int) -> String:
	var mi: int = (10 + d / Catalog.DAYS_PER_MONTH) % 12
	return "%d %s" % [d % Catalog.DAYS_PER_MONTH + 1, Catalog.MONTH_SHORT[mi]]


func _journal(body: VBoxContainer) -> Dictionary:
	for n: Dictionary in game.news:
		body.add_child(_note("%s · %s" % [_day_label(int(n["day"])), String(n["text"])], Kit.SLATE))
	return {"title": "Journal", "sub": "Les dernières nouvelles de la station"}


# =============================================================================================
# Bâtiment
# =============================================================================================

func _building(id: int, body: VBoxContainer) -> Dictionary:
	var b: Building = game.building(id)
	var d: Dictionary = Catalog.district(b.district)
	body.add_child(_note(String(d["blurb"]) + " Prix moyen : %s / m²." % Catalog.money(game.district_price(b.district))))
	var kind_name: String = {"immeuble": "Immeuble", "residence": "Résidence", "hotel": "Hôtel", "garages": "Garages",
		"parking": "Parking"}.get(b.kind, "Établissement" if b.kind.begins_with("venue_") else "Bâtiment")
	# Action principale (cycle D) : aller droit à l'annonce la moins chère de l'immeuble.
	var cheap: Lot = null
	for cl: int in b.lots:
		var cand: Lot = game.lots[cl]
		if cand.listed and cand.owner != 0 and (cheap == null or cand.ask < cheap.ask):
			cheap = cand
	if cheap != null:
		var cid: int = cheap.id
		body.add_child(Kit.button("Voir le moins cher · %s · %s" % [cheap.title(), Kit.short_money(cheap.ask)], "Accent", func() -> void: hud.open_page("lot", cid)))
	body.add_child(Kit.section("%s · %d lots" % [kind_name, b.lots.size()]))
	for lid: int in b.lots:
		body.add_child(_lot_row(game.lots[lid], false))
	if b.lots.size() >= 2:
		var share: float = game.owner_share(b)
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(6)
		c.add_child(v)
		v.add_child(Kit.section("Copropriété"))
		v.add_child(Kit.kv("Vos lots", "%s de l'immeuble" % Catalog.pct(share)))
		if b.restored:
			v.add_child(_note("Ravalement réalisé : façades, toiture et parties communes à neuf."))
		elif share >= 0.5:
			v.add_child(_note("Majoritaire, vous pouvez faire voter un ravalement : +20 % d'état et +6 % de valeur pour tous les lots."))
			var bid: int = b.id
			v.add_child(Kit.button("Voter le ravalement · %s" % Kit.short_money(game.restore_cost(b)), "Accent", func() -> void:
				var err: String = game.restore_building(game.building(bid))
				if err != "":
					_err(err)))
		else:
			v.add_child(_note("Détenez la moitié des lots pour décider des gros travaux de l'immeuble."))
		body.add_child(c)
	PagesPromo.whole_building(hud, game, b, body)
	return {"title": b.name, "sub": String(d["name"]) + " · " + str(Terrain.altitude(Terrain.height(b.x, b.z))) + " m", "live": true, "building": b.id}


# =============================================================================================
# Lot
# =============================================================================================

func _lot(id: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var l: Lot = game.lot(id)
	var b: Building = game.building_of(l)
	var value: int = game.value_of(l)
	# En-tête illustré : type de bien, estimation en grand, standing.
	body.add_child(Kit.hero(Icon.kind_vignette(l.kind), "Estimation", Catalog.money(value),
		"%s le m² · %s" % [Catalog.money(int(float(value) / float(maxi(1, l.surface)))), Catalog.STANDING_NAMES[l.standing]]))
	# Action principale en tête de fiche (cycle D) : acheter un bien en vente, louer un bien libre.
	if l.owner != 0 and l.listed:
		_quick_buy(l, state, body)
	elif l.owner == 0 and l.rent_mode == "" and not l.in_works() and not l.selling and l.venture == "" and l.kind != "commerce":
		var rid: int = l.id
		body.add_child(Kit.button("Louer ce bien · ~%s / mois" % Kit.short_money(game.est_month_rent(l, game.rent_modes(l)[0])), "Primary",
			func() -> void: hud.open_page("rent", rid, {})))
	var g: GridContainer = _grid()
	var sv: VBoxContainer = Kit.vbox(0)
	sv.add_child(_stars(l.standing))
	sv.add_child(Kit.label(Catalog.STANDING_NAMES[l.standing], "Caption"))
	g.add_child(_fact("Standing", sv))
	var cv: VBoxContainer = Kit.vbox(3)
	cv.add_child(Kit.label("%d %%" % int(l.condition), "H2"))
	cv.add_child(Kit.progress(l.condition / 100.0, Kit.GREEN if l.condition > 60.0 else (Kit.GOLD if l.condition > 35.0 else Kit.RED)))
	g.add_child(_fact("État", cv))
	var dh: HBoxContainer = Kit.hbox(6)
	dh.add_child(Kit.chip(" " + l.dpe_letter() + " ", Kit.dpe_color(l.dpe)))
	dh.add_child(Kit.label("DPE" + (" · location interdite" if l.dpe >= 6 else ""), "Caption"))
	g.add_child(_fact("Énergie", dh))
	var exploit: bool = l.is_open() or (l.venture != "" and l.owner != 0)
	var rent_est: int = game.est_month_rent(l, "exploit" if exploit else game.rent_modes(l)[0])
	g.add_child(_fact("Bénéfice moyen estimé" if exploit else "Loyer net estimé", Kit.label(Catalog.money(rent_est) + " / mois", "H2")))
	body.add_child(g)
	if l.has_spa:
		body.add_child(_note("Spa et piscine : très recherché par la clientèle aisée."))
	if l.social:
		body.add_child(_note("Logement conventionné : loyer plafonné, location à l'année uniquement."))
	if l.venture != "" and l.owner != 0:
		var vd: Dictionary = Catalog.venture(l.venture)
		body.add_child(_note("%s Vendu murs et fonds : vous reprenez l'affaire et son personnel. Chiffre d'affaires estimé %s par an, résultat %s par mois en moyenne." % [
			String(vd["blurb"]), Kit.short_money(Ventures.est_year_revenue(game, l)), Catalog.money(Ventures.est_month_profit(game, l))]))
	if l.owner == 0:
		_lot_owned(l, body)
	elif l.listed:
		pass  # achat au prix déjà proposé en tête de fiche
	elif not game.auction.is_empty() and game.auction_lot() == l:
		body.add_child(_auction_card())
	else:
		body.add_child(_note("Propriétaire : %s. Ce bien n'est pas à vendre pour l'instant." % _owner_name(l.owner)))
	return {"title": l.title(), "sub": "%s · %s · %s" % [b.name, String(Catalog.district(b.district)["name"]), l.label], "live": l.owner == 0, "building": b.id}


## Achat au prix en un écran : financement par défaut pré-rempli, un bouton pour signer.
func _quick_buy(l: Lot, state: Dictionary, body: VBoxContainer) -> void:
	if not state.has("qb_down"):
		state["qb_down"] = _default_down(l)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(8)
	var ask_v: VBoxContainer = Kit.vbox(0)
	ask_v.add_child(Kit.label("PRIX DEMANDÉ", "Brass"))
	ask_v.add_child(Kit.label(Catalog.money(l.ask), "Big"))
	ask_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ask_v)
	h.add_child(_deal_chip(l))
	v.add_child(h)
	var why: String = "Vendu par un particulier." if l.owner < 0 else "Vendu par %s." % _owner_name(l.owner)
	if l.motive == "succession":
		why = "Succession : les héritiers veulent conclure vite, mais tiennent à un prix plancher."
	elif l.motive == "pressé":
		why = "Vendeur pressé : une offre un peu sous le prix a de bonnes chances."
	v.add_child(_note(why + " En ligne " + Catalog.days_ago(game.day - l.listed_day) + "."))
	var downs: Array = [[0.1, "10 %"], [0.2, "20 %"], [0.4, "40 %"], [1.0, "Comptant"]]
	var tiles: VBoxContainer = Kit.vbox(6)
	var sign: Button = Kit.button("Acheter au prix · " + Kit.short_money(l.ask), "Accent")
	var refresh: Callable = func() -> void:
		for ch: Node in tiles.get_children():
			tiles.remove_child(ch)
			ch.queue_free()
		var q: Dictionary = game.quote(l, l.ask, float(state["qb_down"]), 20)
		var monthly: int = int(q["monthly"])
		var flow: int = game.est_month_rent(l, game.rent_modes(l)[0]) - monthly
		tiles.add_child(Kit.stats_row([["À sortir", Kit.short_money(int(q["need"]))],
			["Crédit 20 ans", (Catalog.money(monthly) + "/mois") if monthly > 0 else "Aucun"],
			["Solde / mois", ("+" if flow >= 0 else "") + Catalog.money(flow), Kit.GREEN if flow >= 0 else Kit.RED]]))
		if not bool(q["ok"]):
			tiles.add_child(_note(String(q["reason"]), Kit.RED))
		sign.disabled = not bool(q["ok"])
	var seg_box: HBoxContainer = Kit.hbox(0)
	var build_seg: Callable = func(self_ref: Callable) -> void:
		for ch: Node in seg_box.get_children():
			seg_box.remove_child(ch)
			ch.queue_free()
		var sg: HBoxContainer = _seg(downs, float(state["qb_down"]), func(k: Variant) -> void:
			state["qb_down"] = float(k)
			self_ref.call(self_ref)
			refresh.call())
		sg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg_box.add_child(sg)
	var ah: HBoxContainer = Kit.hbox(6)
	var al: Label = Kit.label("Apport", "Small")
	al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ah.add_child(al)
	v.add_child(ah)
	v.add_child(seg_box)
	build_seg.call(build_seg)
	v.add_child(tiles)
	refresh.call()
	var lid: int = l.id
	sign.pressed.connect(func() -> void:
		var lot: Lot = game.lot(lid)
		var err: String = game.buy(lot, lot.ask, float(state["qb_down"]), 20)
		if err != "":
			_err(err)
			return
		hud.toast("Félicitations, vous êtes propriétaire !", "goal")
		hud._stack.clear()
		hud.open_page("lot", lid))
	sign.custom_minimum_size.y = 56.0
	v.add_child(sign)
	v.add_child(Kit.button("Faire une offre plus basse", "", func() -> void: hud.open_page("offer", lid, {})))
	body.add_child(c)


## Apport par défaut : 20 % si la banque suit, sinon le plus petit apport accepté.
func _default_down(l: Lot) -> float:
	for d: float in [0.2, 0.1, 0.4, 1.0]:
		if bool(game.quote(l, l.ask, d, 20)["ok"]):
			return d
	return 0.2


func _lot_owned(l: Lot, body: VBoxContainer) -> void:
	var lid: int = l.id
	var h: HBoxContainer = Kit.hbox(8)
	h.add_child(_status_chip(l))
	if l.rent_mode != "" and not l.in_works():
		h.add_child(_stars(int(round(l.rating))))
	body.add_child(h)
	if l.venture != "" or l.kind == "commerce":
		body.add_child(_venture_card(l))
	# Location.
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.section("Location"))
	if l.in_works():
		v.add_child(_note("Pas de location pendant le chantier."))
	elif l.is_open():
		v.add_child(_note("Vous exploitez vous-même. Pour toucher un loyer sans rien gérer, mettez l'affaire en gérance."))
	elif l.selling:
		v.add_child(_note("Le bien est en vente, il n'est plus loué."))
	elif l.rent_mode == "":
		v.add_child(_note("Bien libre : il ne rapporte rien et coûte ses charges."))
	else:
		var unit: String = " / mois" if l.rent_mode == "annee" else " / semaine (pleine saison)"
		if l.rent_mode == "hotel":
			v.add_child(Kit.kv(Game.mode_name(l.rent_mode), "%s / nuit · %d chambres" % [Catalog.money(int(round(float(l.rent_price) / 7.0 / float(Game.hotel_rooms(l))))), Game.hotel_rooms(l)]))
		else:
			v.add_child(Kit.kv(Game.mode_name(l.rent_mode), Catalog.money(l.rent_price) + unit))
		v.add_child(Kit.kv("Encaissé ce mois-ci", Catalog.money(l.month_income), Kit.GREEN))
		v.add_child(Kit.kv("Moyenne annuelle estimée", Catalog.money(game.est_month_rent(l)) + " / mois net"))
		v.add_child(Kit.kv("Clientèle", game.clientele(l)))
		v.add_child(Kit.kv("Gestion", "majordome" if Butler.handles(game, l) else "agence (prix ajusté chaque mois)" if l.agency else "en direct"))
		if l.review != "":
			var rv: Label = Kit.label("Dernier avis : « %s »" % l.review, "Small", true)
			rv.add_theme_color_override("font_color", Kit.SLATE)
			v.add_child(rv)
	if not l.in_works():
		v.add_child(Kit.button("Mettre en gérance" if l.venture != "" else "Gérer la location", "", func() -> void: hud.open_page("rent", lid, {})))
	body.add_child(c)
	# Travaux.
	var c2: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(6)
	c2.add_child(v2)
	v2.add_child(Kit.section("Travaux"))
	if l.in_works():
		v2.add_child(Kit.label(String(Catalog.work(l.work_id)["name"]), "H2"))
		v2.add_child(Kit.progress(1.0 - float(l.work_days_left) / float(maxi(1, l.work_days_total)), Kit.GOLD))
		v2.add_child(Kit.kv("Fin prévue", "dans " + Catalog.days(l.work_days_left)))
	else:
		v2.add_child(_note("Rénover fait monter l'estimation, le loyer et la note des locataires."))
		v2.add_child(Kit.button("Lancer des travaux", "", func() -> void: hud.open_page("renovate", lid, {"artisan": 1})))
	body.add_child(c2)
	# Finances.
	var c3: PanelContainer = Kit.card()
	var v3: VBoxContainer = Kit.vbox(5)
	c3.add_child(v3)
	v3.add_child(Kit.section("Finances"))
	v3.add_child(Kit.kv("Prix d'achat (frais compris)", Catalog.money(l.buy_price)))
	if l.invested > 0:
		v3.add_child(Kit.kv("Travaux réalisés", Catalog.money(l.invested)))
	var latent: int = game.value_of(l) - l.buy_price - l.invested
	v3.add_child(Kit.kv("Plus-value latente", ("+" if latent >= 0 else "") + Catalog.money(latent), Kit.GREEN if latent >= 0 else Kit.RED, true))
	if l.loan_left > 0:
		v3.add_child(Kit.kv("Prêt restant", Catalog.money(l.loan_left)))
		v3.add_child(Kit.kv("Mensualité", "%s à %s" % [Catalog.money(l.loan_monthly), Catalog.pct(l.loan_rate / 100.0, 2)]))
	else:
		v3.add_child(Kit.kv("Prêt", "aucun"))
	body.add_child(c3)
	if l.selling:
		var c4: PanelContainer = Kit.card()
		var v4: VBoxContainer = Kit.vbox(6)
		c4.add_child(v4)
		v4.add_child(Kit.kv("En vente à", Catalog.money(l.sell_ask), Kit.INK, true))
		v4.add_child(_note("Les visites s'enchaînent ; un acquéreur peut signer à tout moment."))
		v4.add_child(Kit.button("Retirer l'annonce", "", func() -> void:
			game.cancel_sale(l)
			hud.rerender()))
		body.add_child(c4)
	elif not l.in_works():
		body.add_child(Kit.button("Vendre ce bien", "Accent", func() -> void: hud.open_page("sell", lid, {})))


# =============================================================================================
# Offre et financement
# =============================================================================================

func _offer(id: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var l: Lot = game.lot(id)
	if not state.has("offer"):
		state["offer"] = int(round(float(l.ask) * (0.94 if l.motive != "" else 0.96) / 1000.0)) * 1000
		state["down"] = 0.15
		state["years"] = 20
		state["accepted"] = false
		state["msg"] = ""
	var accepted: bool = bool(state["accepted"])
	var offer: int = int(state["offer"])
	if not l.listed and not accepted:
		body.add_child(_note("Ce bien vient d'être vendu à quelqu'un d'autre.", Kit.RED))
		return {"title": "Offre d'achat", "sub": l.title()}
	# Offre.
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var oh: HBoxContainer = Kit.hbox(6)
	var ol: Label = Kit.label("Votre offre", "Small")
	ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oh.add_child(ol)
	var ov: Label = Kit.label(Catalog.money(offer), "Value")
	oh.add_child(ov)
	v.add_child(oh)
	var pct_l: Label = Kit.label("", "Caption")
	v.add_child(pct_l)
	var refresh_pct: Callable = func() -> void:
		pct_l.text = "%s du prix demandé (%s) · estimation %s" % [Catalog.pct(float(int(state["offer"])) / float(l.ask)), Catalog.money(l.ask), Catalog.money(game.value_of(l))]
	refresh_pct.call()
	if not accepted:
		v.add_child(_slider(float(l.ask) * 0.8, float(l.ask), 1000.0, float(offer), func(x: float) -> void:
			state["offer"] = int(x)
			ov.text = Catalog.money(int(x))
			refresh_pct.call()
			_update_quote(l, state)))
	body.add_child(c)
	# Financement.
	var c2: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(6)
	c2.add_child(v2)
	v2.add_child(Kit.section("Financement"))
	var dh: HBoxContainer = Kit.hbox(6)
	var dl: Label = Kit.label("Apport", "Small")
	dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(dl)
	var dv: Label = Kit.label(Catalog.pct(float(state["down"])), "H2")
	dh.add_child(dv)
	v2.add_child(dh)
	v2.add_child(_slider(0.1, 1.0, 0.05, float(state["down"]), func(x: float) -> void:
		state["down"] = x
		dv.text = Catalog.pct(x)
		_update_quote(l, state)))
	v2.add_child(_seg([[15, "15 ans"], [20, "20 ans"], [25, "25 ans"]], int(state["years"]), func(k: Variant) -> void:
		state["years"] = int(k)
		hud.rerender()))
	var qbox: VBoxContainer = Kit.vbox(4)
	qbox.name = "Quote"
	v2.add_child(qbox)
	state["_qbox"] = qbox
	body.add_child(c2)
	_update_quote(l, state)
	if String(state["msg"]) != "":
		var mc: PanelContainer = Kit.card("Ink")
		mc.add_child(Kit.label(String(state["msg"]), "Light", true))
		body.add_child(mc)
	var lid: int = l.id
	if accepted:
		body.add_child(Kit.button("Signer l'acte chez le notaire", "Accent", func() -> void:
			var err: String = game.buy(l, int(state["offer"]), float(state["down"]), int(state["years"]))
			if err != "":
				_err(err)
				return
			hud.toast("Félicitations, vous êtes propriétaire !", "goal")
			hud._stack.clear()
			hud.open_page("lot", lid)))
	else:
		var counter: int = int(state.get("counter", 0))
		if counter > 0:
			body.add_child(Kit.button("Accepter la contre-proposition (%s)" % Kit.short_money(counter), "Primary", func() -> void:
				state["offer"] = counter
				state["accepted"] = true
				state["msg"] = "Accord trouvé à %s. Il ne reste qu'à signer." % Catalog.money(counter)
				hud.rerender()))
		body.add_child(Kit.button("Proposer %s au vendeur" % Kit.short_money(offer), "Primary" if counter == 0 else "", func() -> void:
			var r: Dictionary = game.make_offer(l, int(state["offer"]))
			state["msg"] = String(r["text"])
			match String(r["result"]):
				"accepted":
					state["accepted"] = true
				"counter":
					state["counter"] = int(r["price"])
				_:
					state["counter"] = 0
			hud.rerender()))
	return {"title": "Offre d'achat", "sub": l.title() + " · " + game.building_of(l).name, "building": l.building}


func _update_quote(l: Lot, state: Dictionary) -> void:
	var box: VBoxContainer = state.get("_qbox", null) as VBoxContainer
	if box == null or not is_instance_valid(box):
		return
	for ch: Node in box.get_children():
		box.remove_child(ch)
		ch.queue_free()
	var q: Dictionary = game.quote(l, int(state["offer"]), float(state["down"]), int(state["years"]))
	box.add_child(Kit.kv("Frais de notaire", Catalog.money(int(q["notary"]))))
	box.add_child(Kit.kv("À sortir de votre trésorerie", Catalog.money(int(q["need"])), Kit.INK, true))
	box.add_child(Kit.kv("Emprunt", "%s à %s" % [Catalog.money(int(q["loan"])), Catalog.pct(float(q["rate"]) / 100.0, 2)]))
	box.add_child(Kit.kv("Mensualité", Catalog.money(int(q["monthly"])) + " / mois", Kit.INK, true))
	box.add_child(Kit.kv("Loyer net estimé", Catalog.money(game.est_month_rent(l, game.rent_modes(l)[0])) + " / mois", Kit.GREEN))
	if bool(q["ok"]):
		box.add_child(Kit.chip("La banque suit", Kit.GREEN))
	else:
		box.add_child(_note(String(q["reason"]), Kit.RED))


# =============================================================================================
# Location
# =============================================================================================

func _rent(id: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var l: Lot = game.lot(id)
	var modes: Array[String] = game.rent_modes(l)
	if not state.has("mode"):
		state["mode"] = l.rent_mode if l.rent_mode != "" else modes[0]
	var mode: String = String(state["mode"])
	var fair: int = game.fair_month(l) if mode == "annee" else game.fair_week(l, mode)
	if not state.has("price") or int(state.get("price_mode_fair", -1)) != fair:
		state["price"] = l.rent_price if (l.rent_mode == mode and l.rent_price > 0) else fair
		state["price_mode_fair"] = fair
	var opts: Array = []
	var names: Dictionary = {"saison": "Saisonnier", "annee": "À l'année", "luxe": "Conciergerie", "hotel": "Exploiter l'hôtel"}
	for m: String in modes:
		opts.append([m, names[m]])
	body.add_child(_seg(opts, mode, func(k: Variant) -> void:
		state["mode"] = String(k)
		state.erase("price")
		hud.rerender()))
	var blurb: String = {
		"saison": "À la semaine, au rythme des vacances : très rentable l'hiver, creux en intersaison. Ménage et plateformes : 22 %.",
		"annee": "Un bail à l'année : revenu stable, sans saisonnalité, mais plus faible. Idéal pour les saisonniers et les commerces.",
		"luxe": "Une conciergerie haut de gamme gère tout (30 %) et attire une clientèle aisée qui paie plus cher.",
		"hotel": "Vous exploitez l'hôtel : personnel, restaurant et linge coûtent 55 % des recettes, mais séminaires et groupes remplissent l'intersaison.",
	}[mode]
	body.add_child(_note(blurb))
	body.add_child(_note("Clientèle attendue : " + game.clientele(l, mode).to_lower() + "."))
	if l.dpe >= 6:
		body.add_child(_note("DPE G : location interdite. Lancez d'abord des travaux d'isolation.", Kit.RED))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var ph: HBoxContainer = Kit.hbox(6)
	var rooms: int = Game.hotel_rooms(l)
	var shown: Callable = func(wk: int) -> String:
		if mode == "hotel":
			return Catalog.money(int(round(float(wk) / 7.0 / float(rooms)))) + " / nuit"
		return Catalog.money(wk)
	var pl: Label = Kit.label("Loyer par mois" if mode == "annee" else ("Chambre en février (%d chambres)" % rooms if mode == "hotel" else "Prix de la semaine en février"), "Small")
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(pl)
	var pv: Label = Kit.label(shown.call(int(state["price"])), "Value")
	ph.add_child(pv)
	v.add_child(ph)
	var est: VBoxContainer = Kit.vbox(4)
	var update_est: Callable = func() -> void:
		for ch: Node in est.get_children():
			est.remove_child(ch)
			ch.queue_free()
		var p: int = int(state["price"])
		var r: float = float(p) / maxf(1.0, float(fair))
		est.add_child(Kit.kv("Prix conseillé", String(shown.call(fair)) + ("  (vous : %s)" % Catalog.pct(r))))
		est.add_child(Kit.kv("Revenu net moyen estimé", Catalog.money(game.est_month_rent(l, mode, p)) + " / mois", Kit.GREEN, true))
		if r > 1.15:
			est.add_child(_note("Trop cher : les réservations vont fondre et les avis baisser.", Kit.RED))
		elif r < 0.85:
			est.add_child(_note("Très bon marché : complet, mais vous laissez de l'argent sur la table.", Kit.GOLD))
	v.add_child(_slider(float(fair) * 0.6, float(fair) * 1.5, 10.0, float(state["price"]), func(x: float) -> void:
		state["price"] = int(x)
		pv.text = String(shown.call(int(x)))
		update_est.call()))
	v.add_child(est)
	update_est.call()
	body.add_child(c)
	var lid: int = l.id
	body.add_child(Kit.button("Appliquer", "Primary", func() -> void:
		var err: String = game.set_rent(l, String(state["mode"]), int(state["price"]))
		if err != "":
			_err(err)
			return
		hud.toast("%s : %s." % [Game.mode_name(String(state["mode"])), l.title()], "good")
		hud.back()))
	if bool(game.butler["on"]) and l.venture == "":
		body.add_child(_toggle("Confié au majordome : " + ("non" if l.butler_off else "oui"), not l.butler_off, func() -> void:
			l.butler_off = not l.butler_off
			hud.rerender()))
		if not l.butler_off:
			body.add_child(_note("Le majordome remettra le prix au marché au début du mois. Reprenez ce bien pour garder votre réglage."))
	if l.rent_mode != "" and not Butler.handles(game, l):
		var ag: Button = _toggle("Gestion par une agence : " + ("oui" if l.agency else "non"), l.agency, func() -> void:
			game.set_agency(l, not l.agency)
			hud.rerender())
		body.add_child(ag)
		body.add_child(_note("L'agence remet votre prix au niveau du marché chaque mois et gère les locataires, contre 7 % des loyers."))
	if l.rent_mode != "":
		body.add_child(Kit.button("Arrêter la location", "", func() -> void:
			game.set_rent(l, "", 0)
			if bool(game.butler["on"]):
				l.butler_off = true   # sinon il le relouerait dès demain
			hud.back()))
	return {"title": "Location", "sub": l.title() + " · " + game.building_of(l).name, "building": l.building}


# =============================================================================================
# Travaux
# =============================================================================================

func _renovate(id: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var l: Lot = game.lot(id)
	var art: int = int(state.get("artisan", 1))
	body.add_child(_seg([[0, "Économique"], [1, "Artisans du village"], [2, "Prestige"]], art, func(k: Variant) -> void:
		state["artisan"] = int(k)
		hud.rerender()))
	var a: Dictionary = Catalog.ARTISANS[art]
	body.add_child(_note("%s : prix ×%s, délais ×%s, risque d'aléa %s." % [String(a["name"]), str(a["cost"]).replace(".", ","),
		str(a["time"]).replace(".", ","), Catalog.pct(float(a["risk"]))]))
	var lid: int = l.id
	for w: Dictionary in game.works_for(l):
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(5)
		c.add_child(v)
		var h: HBoxContainer = Kit.hbox(6)
		var t: Label = Kit.label(String(w["name"]), "H2")
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		h.add_child(Kit.label(Catalog.money(game.works_cost(l, w, art)), "H2"))
		v.add_child(h)
		v.add_child(_note(String(w["blurb"])))
		var eff: PackedStringArray = PackedStringArray()
		if int(w["standing"]) > 0:
			eff.append("standing +%d" % int(w["standing"]))
		if int(w["dpe"]) < 0:
			eff.append("DPE %s → %s" % [l.dpe_letter(), Catalog.DPE_LETTERS[clampi(l.dpe + int(w["dpe"]), 0, 6)]])
		if int(w["cond"]) > 0:
			eff.append("état → %d %%" % (100 if int(w["cond"]) >= 100 else mini(100, int(l.condition) + int(w["cond"]))))
		if String(w["id"]) == "extend":
			eff.append("surface %d → %d m²" % [l.surface, int(round(float(l.surface) * 1.25))])
		if String(w["id"]) == "split":
			eff.append("2 logements de %d m²" % (l.surface / 2))
		eff.append("%d jours" % game.works_days(w, art))
		v.add_child(Kit.label(", ".join(eff), "Caption"))
		var after: int = game.value_after(l, String(w["id"]))
		var gain: int = after - game.value_of(l) - game.works_cost(l, w, art)
		v.add_child(Kit.kv("Estimation après travaux", Catalog.money(after), Kit.INK, true))
		v.add_child(Kit.kv("Gain net de valeur (travaux payés)", ("+" if gain >= 0 else "") + Catalog.money(gain), Kit.GREEN if gain >= 0 else Kit.RED))
		var wid: String = String(w["id"])
		v.add_child(Kit.button("Lancer (acompte 40 %)", "Primary", func() -> void:
			var err: String = game.start_works(l, wid, int(state.get("artisan", 1)))
			if err != "":
				_err(err)
				return
			hud.back()))
		body.add_child(c)
	return {"title": "Travaux", "sub": l.title() + " · " + game.building_of(l).name, "building": l.building}


# =============================================================================================
# Vente
# =============================================================================================

func _sell(id: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var l: Lot = game.lot(id)
	var value: int = game.value_of(l)
	if not state.has("price"):
		state["price"] = value
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(6)
	var pl: Label = Kit.label("Prix affiché", "Small")
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(pl)
	var pv: Label = Kit.label(Catalog.money(int(state["price"])), "Value")
	h.add_child(pv)
	v.add_child(h)
	var br: VBoxContainer = Kit.vbox(4)
	var upd: Callable = func() -> void:
		for ch: Node in br.get_children():
			br.remove_child(ch)
			ch.queue_free()
		var p: int = int(state["price"])
		var s: Dictionary = game.sale_breakdown(l, p)
		br.add_child(Kit.kv("Estimation", Catalog.money(value) + "  (vous : %s)" % Catalog.pct(float(p) / float(value))))
		br.add_child(Kit.kv("Frais d'agence (4 %)", Catalog.neg(int(s["agency"]))))
		br.add_child(Kit.kv("Plus-value brute", Catalog.money(int(s["gain"])), Kit.GREEN if int(s["gain"]) >= 0 else Kit.RED))
		br.add_child(Kit.kv("Impôt sur la plus-value", Catalog.neg(int(s["tax"]))))
		if float(s["abate"]) > 0.0:
			br.add_child(_note("Abattement pour durée de détention : %s." % Catalog.pct(float(s["abate"]))))
		if int(s["loan"]) > 0:
			br.add_child(Kit.kv("Remboursement du prêt", Catalog.neg(int(s["loan"]) + int(s["penalty"]))))
		br.add_child(Kit.kv("Net encaissé", Catalog.money(int(s["net"])), Kit.INK, true))
		var r: float = float(p) / float(value)
		var days: String = "2 à 5 semaines" if r <= 1.0 else ("1 à 3 mois" if r <= 1.08 else "long, voire jamais")
		br.add_child(_note("Délai de vente probable : %s." % days))
	v.add_child(_slider(float(value) * 0.85, float(value) * 1.25, 1000.0, float(state["price"]), func(x: float) -> void:
		state["price"] = int(x)
		pv.text = Catalog.money(int(x))
		upd.call()))
	v.add_child(br)
	upd.call()
	body.add_child(c)
	var lid: int = l.id
	body.add_child(Kit.button("Mettre en vente", "Primary", func() -> void:
		var err: String = game.list_for_sale(l, int(state["price"]))
		if err != "":
			_err(err)
			return
		hud.back()))
	var express: int = int(float(value) * 0.86 / 1000.0) * 1000
	body.add_child(Kit.button("Vente express à un marchand · %s" % Kit.short_money(express), "", func() -> void:
		var err2: String = game.sell_express(l)
		if err2 != "":
			_err(err2)
			return
		hud._stack.clear()
		hud.open_page("mine", -1)))
	return {"title": "Vendre", "sub": l.title() + " · " + game.building_of(l).name, "building": l.building}


# =============================================================================================
# Terrain et programme neuf
# =============================================================================================

func _plot(id: int, body: VBoxContainer) -> Dictionary:
	var p: Building = game.building(id)
	var d: Dictionary = Catalog.district(p.district)
	body.add_child(Kit.hero("v_plot", "Terrain · %s m²" % Catalog.group(p.plot_area),
		Catalog.money(game.plot_value(p)) if p.plot_owner != 0 else "À vous",
		"%s m² constructibles" % Catalog.group(p.sdp_max)))
	var g: GridContainer = _grid()
	g.add_child(_fact("Quartier", Kit.label(String(d["name"]), "H2")))
	g.add_child(_fact("Prix au m² habitable", Kit.label(Catalog.money(game.district_price(p.district)), "H2")))
	body.add_child(g)
	var pid: int = p.id
	if p.plot_owner != 0:
		var price: int = game.plot_value(p)
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(6)
		c.add_child(v)
		v.add_child(Kit.kv("Prix", Catalog.money(price), Kit.INK, true))
		v.add_child(Kit.kv("Frais de notaire", Catalog.money(int(float(price) * Catalog.NOTARY_OLD))))
		v.add_child(_note("Paiement comptant exigé : les banques ne financent pas le foncier nu."))
		if p.plot_listed:
			var ab: Button = Kit.button("Acheter le terrain · %s" % Kit.short_money(price + int(float(price) * Catalog.NOTARY_OLD)), "Accent", func() -> void:
				var err: String = game.buy_plot(p)
				if err != "":
					_err(err)
					return
				hud.rerender())
			ab.custom_minimum_size.y = 56.0
			v.add_child(ab)
		else:
			v.add_child(_note("Pas à vendre pour l'instant."))
		body.add_child(c)
	else:
		match p.phase:
			"permit":
				var c2: PanelContainer = Kit.card()
				var v2: VBoxContainer = Kit.vbox(6)
				c2.add_child(v2)
				v2.add_child(Kit.label("Permis en instruction : %s" % String(Catalog.program(p.program)["name"]), "H2"))
				v2.add_child(Kit.progress(1.0 - float(p.days_left) / 20.0, Kit.SKY))
				v2.add_child(Kit.kv("Réponse de la mairie", "dans " + Catalog.days(p.days_left)))
				v2.add_child(Kit.kv("Chances estimées", Catalog.pct(game.permit_chance(p, Catalog.program(p.program)))))
				body.add_child(c2)
			"build":
				var pr: Dictionary = Catalog.program(p.program)
				var c3: PanelContainer = Kit.card()
				var v3: VBoxContainer = Kit.vbox(6)
				c3.add_child(v3)
				v3.add_child(Kit.label("%s · standing %d" % [String(pr["name"]), p.prog_standing], "H2"))
				v3.add_child(Kit.progress(p.progress(), Kit.GOLD))
				v3.add_child(Kit.kv("Livraison", "dans " + Catalog.days(p.days_left)))
				v3.add_child(Kit.kv("Coût payé / total", "%s / %s" % [Kit.short_money(p.cost_paid), Kit.short_money(p.cost_total)]))
				var unit: int = game.program_unit_value(p, pr, p.prog_standing)
				v3.add_child(Kit.kv("Valeur estimée d'un lot", Catalog.money(unit)))
				var left: int = int(pr["lots"]) - p.presold
				v3.add_child(Kit.kv("Lots vendus sur plan", "%d / %d" % [p.presold, int(pr["lots"])]))
				if left > 0:
					v3.add_child(_note("Vente sur plan : 92 %% de la valeur, 35 %% encaissés tout de suite, le solde à la livraison."))
					v3.add_child(Kit.button("Vendre 1 lot sur plan", "Primary", func() -> void:
						_err(game.presell(p, 1))
						hud.rerender()))
					if left > 1:
						v3.add_child(Kit.button("Vendre les %d lots restants" % left, "", func() -> void:
							_err(game.presell(p, left))
							hud.rerender()))
				body.add_child(c3)
			_:
				body.add_child(_note("Votre terrain est prêt. Choisissez un programme : la mairie instruit le permis en 20 jours."))
				body.add_child(Kit.button("Construire", "Accent", func() -> void: hud.open_page("program", pid, {"standing": 4})))
	return {"title": p.name, "sub": String(d["name"]) + " · " + str(Terrain.altitude(Terrain.height(p.x, p.z))) + " m", "live": true, "building": p.id}


func _program(id: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var p: Building = game.building(id)
	var st: int = int(state.get("standing", 4))
	body.add_child(_seg([[2, "Simple"], [3, "Confort"], [4, "Haut de gamme"], [5, "Prestige"]], st, func(k: Variant) -> void:
		state["standing"] = int(k)
		hud.rerender()))
	var rank: int = game.rank()
	# Programme le plus rentable parmi ceux autorisés sur ce terrain (aide à choisir).
	var best_id: String = ""
	var best_m: int = 0
	for q: Dictionary in game.programs_for(p):
		var sq: int = Game.program_standing(q, st)
		var mq: int = game.program_unit_value(p, q, sq) * int(q["lots"]) - game.program_cost(q, sq) - p.plot_price
		if mq > best_m:
			best_m = mq
			best_id = String(q["id"])
	body.add_child(_note("Le terrain se rentabilise en construisant assez de surface : comparez les marges."))
	var order: Array[Dictionary] = Catalog.PROGRAMS.duplicate()
	var marg: Callable = func(q: Dictionary) -> int:
		if int(q["sdp"]) > p.sdp_max:
			return -1000000000
		var sq: int = Game.program_standing(q, st)
		return game.program_unit_value(p, q, sq) * int(q["lots"]) - game.program_cost(q, sq)
	order.sort_custom(func(a: Dictionary, b2: Dictionary) -> bool: return int(marg.call(a)) > int(marg.call(b2)))
	for pr: Dictionary in order:
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(5)
		c.add_child(v)
		var s2: int = Game.program_standing(pr, st)
		var cost: int = game.program_cost(pr, s2)
		var unit: int = game.program_unit_value(p, pr, s2)
		var total: int = unit * int(pr["lots"])
		var h: HBoxContainer = Kit.hbox(6)
		var t: Label = Kit.label(String(pr["name"]), "H2")
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		if String(pr["id"]) == best_id:
			h.add_child(Kit.chip("Le plus rentable", Kit.GREEN))
		h.add_child(Kit.label("%d lot%s" % [int(pr["lots"]), "s" if int(pr["lots"]) > 1 else ""], "Caption"))
		v.add_child(h)
		v.add_child(_note(String(pr["blurb"])))
		if s2 != st:
			v.add_child(_note("Standing imposé par ce programme : %s." % Catalog.STANDING_NAMES[s2]))
		v.add_child(Kit.kv("Surface / durée", "%s m² · %d jours" % [Catalog.group(int(pr["sdp"])), int(pr["days"])]))
		v.add_child(Kit.kv("Coût de construction", Catalog.money(cost)))
		v.add_child(Kit.kv("Valeur à la livraison", Catalog.money(total), Kit.GREEN))
		var margin: int = total - cost - p.plot_price
		v.add_child(Kit.kv("Marge estimée (terrain compris)", Catalog.money(margin), Kit.GREEN if margin > 0 else Kit.RED, true))
		v.add_child(Kit.kv("Chances de permis", Catalog.pct(game.permit_chance(p, pr))))
		var locked: String = ""
		if int(pr["sdp"]) > p.sdp_max:
			locked = "Trop grand pour ce terrain (%s m² max)." % Catalog.group(p.sdp_max)
		elif rank < int(pr["rank"]):
			locked = "Rang requis : %s." % String(Catalog.RANKS[int(pr["rank"])]["name"])
		if locked != "":
			v.add_child(_note(locked, Kit.RED))
		else:
			var pid: String = String(pr["id"])
			v.add_child(Kit.button("Déposer le permis (2 %% · %s)" % Kit.short_money(int(float(cost) * 0.02)), "Primary", func() -> void:
				var err: String = game.start_program(p, pid, int(state.get("standing", 4)))
				if err != "":
					_err(err)
					return
				hud.back()))
		body.add_child(c)
	return {"title": "Construire", "sub": p.name, "building": p.id}


# =============================================================================================
# Ventes aux enchères
# =============================================================================================

func _auction_card() -> Button:
	var l: Lot = game.auction_lot()
	var row: Button = Button.new()
	row.theme_type_variation = "Row"
	row.focus_mode = Control.FOCUS_NONE
	var s: StyleBoxFlat = Kit.flat(Kit.INK, 12, Kit.BRASS, 2, 12.0)
	row.add_theme_stylebox_override("normal", s)
	row.add_theme_stylebox_override("hover", s)
	row.add_theme_stylebox_override("pressed", s)
	var v: VBoxContainer = Kit.vbox(4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h: HBoxContainer = Kit.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl: Label = Kit.label("VENTE AUX ENCHÈRES · J-%d" % game.auction_days_left(), "Brass")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tl)
	var leader: int = int(game.auction["leader"])
	if leader == 0:
		h.add_child(Kit.chip("Vous menez", Kit.GREEN))
	elif leader > 0 and _player_bid_in_auction():
		h.add_child(Kit.chip("Dépassé", Kit.RED))
	v.add_child(h)
	var h2: HBoxContainer = Kit.hbox(8)
	h2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm: Label = Kit.label("%s · %s" % [l.title(), game.building_of(l).name], "Light")
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	h2.add_child(nm)
	h2.add_child(Kit.label(Kit.short_money(int(game.auction["bid"])), "LightValue"))
	v.add_child(h2)
	row.custom_minimum_size = Vector2(0, 76)
	row.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	row.pressed.connect(func() -> void: hud.open_page("auction", -1, {}))
	return row


func _auction(state: Dictionary, body: VBoxContainer) -> Dictionary:
	if game.auction.is_empty():
		body.add_child(_note("La vente est close. Le résultat est dans le journal de la station."))
		return {"title": "Enchères", "sub": "Vente terminée", "live": true}
	var l: Lot = game.auction_lot()
	var b: Building = game.building_of(l)
	if not state.has("down"):
		state["down"] = 0.2
		state["years"] = 20
		state["msg"] = ""
	var leader: int = int(game.auction["leader"])
	var bid: int = int(game.auction["bid"])
	var c: PanelContainer = Kit.card("Sheet")
	var s: StyleBoxFlat = Kit.flat(Kit.INK, 14, Kit.BRASS, 2, 14.0)
	c.add_theme_stylebox_override("panel", s)
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var g: GridContainer = _grid()
	var lab: Callable = func(t: String, val: String, style: String) -> VBoxContainer:
		var x: VBoxContainer = Kit.vbox(0)
		x.add_child(Kit.label(t, "Brass"))
		x.add_child(Kit.label(val, style))
		return x
	g.add_child(lab.call("ENCHÈRE ACTUELLE" if leader >= 0 else "MISE À PRIX", Catalog.money(bid), "LightValue"))
	g.add_child(lab.call("CLÔTURE", "dans " + Catalog.days(game.auction_days_left()), "LightValue"))
	g.add_child(lab.call("EN TÊTE", "personne" if leader < 0 else ("vous" if leader == 0 else String(Catalog.RIVALS[leader - 1]["name"])), "Light"))
	g.add_child(lab.call("ESTIMATION", Catalog.money(game.value_of(l)), "Light"))
	v.add_child(g)
	body.add_child(c)
	body.add_child(_note("Saisie ou liquidation : on part de loin sous l'estimation, mais les rivaux enchérissent jusqu'à leur plafond secret. Une enchère dans les 2 derniers jours prolonge la vente."))
	# Financement prévu.
	var c2: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(6)
	c2.add_child(v2)
	v2.add_child(Kit.label("VOTRE FINANCEMENT", "Brass"))
	v2.add_child(_seg([[0.2, "Apport 20 %"], [0.35, "35 %"], [0.5, "50 %"]], float(state["down"]), func(k: Variant) -> void:
		state["down"] = float(k)
		hud.rerender()))
	v2.add_child(_seg([[15, "15 ans"], [20, "20 ans"], [25, "25 ans"]], int(state["years"]), func(k: Variant) -> void:
		state["years"] = int(k)
		hud.rerender()))
	var nxt: int = game.auction_next_bid()
	var q: Dictionary = game.quote(l, nxt, float(state["down"]), int(state["years"]))
	v2.add_child(Kit.kv("À sortir de votre trésorerie", Catalog.money(int(q["need"]))))
	v2.add_child(Kit.kv("Mensualité", "%s / mois" % Catalog.money(int(q["monthly"]))))
	if not bool(q["ok"]):
		v2.add_child(_note(String(q["reason"]), Kit.RED))
	body.add_child(c2)
	if leader == 0:
		body.add_child(Kit.chip("Vous êtes en tête à %s" % Catalog.money(bid), Kit.GREEN))
	else:
		var btn: Button = Kit.button("Enchérir à %s" % Catalog.money(nxt), "Accent", func() -> void:
			state["msg"] = game.place_bid(float(state["down"]), int(state["years"]))
			hud.rerender())
		btn.disabled = not bool(q["ok"])
		body.add_child(btn)
	if String(state["msg"]) != "":
		body.add_child(_note(String(state["msg"]), Kit.RED))
	# Historique.
	var entries: Array = game.auction.get("log", []) as Array
	if not entries.is_empty():
		body.add_child(Kit.section("Dernières enchères"))
		var c3: PanelContainer = Kit.card()
		var v3: VBoxContainer = Kit.vbox(4)
		c3.add_child(v3)
		for e: Variant in entries:
			var d: Dictionary = e as Dictionary
			var who: int = int(d["who"])
			v3.add_child(Kit.kv("Vous" if who == 0 else String(Catalog.RIVALS[who - 1]["name"]), Catalog.money(int(d["amount"])),
				Kit.GREEN if who == 0 else Kit.INK))
		body.add_child(c3)
	var lid: int = l.id
	body.add_child(Kit.button("Voir la fiche du bien", "Ghost", func() -> void: hud.open_page("lot", lid)))
	return {"title": "Vente aux enchères", "sub": "%s · %s" % [l.title(), b.name], "live": true, "building": b.id}


func _player_bid_in_auction() -> bool:
	for e: Variant in (game.auction.get("log", []) as Array):
		if int((e as Dictionary)["who"]) == 0:
			return true
	return false


func _toggle(text: String, on: bool, cb: Callable) -> Button:
	var b: Button = Kit.button(text, "Seg", cb)
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


# =============================================================================================
# Placements
# =============================================================================================

func _invest_card() -> PanelContainer:
	var m: Markets = game.markets
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(5)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(8)
	var t: Label = Kit.label("Vos placements", "H2")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(Kit.label(Catalog.money(m.value()), "H2"))
	v.add_child(h)
	var latent: int = m.stocks_value() - _stocks_basis()
	if m.value() > 0:
		v.add_child(Kit.kv("Livret · obligations · bourse", "%s · %s · %s" % [Kit.short_money(m.livret), Kit.short_money(m.bonds_value()), Kit.short_money(m.stocks_value())]))
		if m.stocks_value() > 0:
			v.add_child(Kit.kv("Plus-value latente en bourse", ("+" if latent >= 0 else "") + Catalog.money(latent), Kit.GREEN if latent >= 0 else Kit.RED))
	else:
		v.add_child(_note("Faites travailler votre trésorerie qui dort : livret sans risque, obligations, ou bourse pour viser plus."))
	v.add_child(Kit.button("Gérer mes placements", "Primary", func() -> void: hud.open_page("invest", -1, {})))
	return c


func _stocks_basis() -> int:
	var s: int = 0
	for a: Dictionary in Catalog.ASSETS:
		s += game.markets.position_basis(String(a["id"]))
	return s


## Montants proposés pour un ordre, plafonnés à ce qui est disponible.
func _amounts(avail: int) -> Array:
	var out: Array = []
	for a: int in [5000, 20000, 50000, 200000]:
		if a < avail:
			out.append([a, Kit.short_money(a)])
	if avail >= 500:
		out.append([avail, "Tout"])
	return out


func _invest(state: Dictionary, body: VBoxContainer) -> Dictionary:
	var m: Markets = game.markets
	# Synthèse.
	var c: PanelContainer = Kit.card("Ink")
	var g: GridContainer = _grid()
	c.add_child(g)
	var latent: int = m.stocks_value() - _stocks_basis()
	for kv: Array in [["Placé au total", Catalog.money(m.value())], ["Trésorerie disponible", Catalog.money(maxi(0, game.cash))],
			["Plus-value latente", ("+" if latent >= 0 else "") + Catalog.money(latent)], ["Gains réalisés", Catalog.money(m.realized)]]:
		var vv: VBoxContainer = Kit.vbox(0)
		var k: Label = Kit.label(String(kv[0]).to_upper(), "Caption")
		k.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
		vv.add_child(k)
		vv.add_child(Kit.label(String(kv[1]), "LightValue"))
		g.add_child(vv)
	body.add_child(c)
	body.add_child(_note("Les placements comptent dans votre patrimoine net. Sur la durée, un bien bien géré et financé à crédit rapporte souvent plus, mais la bourse ne demande aucun travail."))
	# Livret.
	var cash_av: int = maxi(0, game.cash)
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
	var lrow: HBoxContainer = Kit.hbox(8)
	var room: int = mini(cash_av, maxi(0, Catalog.LIVRET_CAP - m.livret))
	var dep: Button = Kit.button("Verser %s" % Kit.short_money(room), "", func() -> void:
		_err(m.livret_deposit(game, room))
		hud.rerender())
	dep.disabled = room <= 0
	dep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lrow.add_child(dep)
	var wd: Button = Kit.button("Tout retirer", "", func() -> void:
		_err(m.livret_withdraw(game, m.livret))
		hud.rerender())
	wd.disabled = m.livret <= 0
	wd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lrow.add_child(wd)
	lv.add_child(lrow)
	body.add_child(lc)
	# Obligations.
	var bc: PanelContainer = Kit.card()
	var bv: VBoxContainer = Kit.vbox(6)
	bc.add_child(bv)
	var bh: HBoxContainer = Kit.hbox(6)
	var bt: Label = Kit.label("Obligations d'État · 12 mois", "H2")
	bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(bt)
	bh.add_child(Kit.chip(Catalog.pct(m.bond_rate(game) / 100.0, 2), Kit.SKY))
	bv.add_child(bh)
	bv.add_child(_note("Taux fixe, argent bloqué un an. Intérêts versés à l'échéance, moins 30 % de flat tax."))
	for b: Dictionary in m.bonds:
		bv.add_child(Kit.kv("%s à %s" % [Catalog.money(int(b["amount"])), Catalog.pct(float(b["rate"]) / 100.0, 2)],
			"échéance dans " + Catalog.days(int(b["end"]) - game.day)))
	var bamt: int = int(state.get("bond", 20000))
	var bopts: Array = []
	for a: int in [10000, 50000, 200000]:
		bopts.append([a, Kit.short_money(a)])
	bv.add_child(_seg(bopts, bamt, func(k: Variant) -> void:
		state["bond"] = int(k)
		hud.rerender()))
	var bb: Button = Kit.button("Souscrire %s" % Catalog.money(bamt), "", func() -> void:
		_err(m.buy_bond(game, bamt))
		hud.rerender())
	bb.disabled = bamt > cash_av
	bv.add_child(bb)
	body.add_child(bc)
	# Bourse.
	body.add_child(Kit.section("Bourse"))
	for a2: Dictionary in Catalog.ASSETS:
		body.add_child(_asset_row(a2))
	body.add_child(_note("Courtage %s par ordre (minimum %s). Flat tax de 30 %% sur les plus-values ; les moins-values s'imputent sur les gains suivants." % [
		Catalog.pct(Catalog.BROKER_FEE, 1), Catalog.money(Catalog.BROKER_MIN)]))
	if m.loss_carry > 0:
		body.add_child(_note("Moins-values à reporter : %s." % Catalog.money(m.loss_carry)))
	return {"title": "Placements", "sub": "Banque des Cimes · conseil en gestion", "live": true}


func _asset_row(a: Dictionary) -> Button:
	var id: String = String(a["id"])
	var m: Markets = game.markets
	var row: Button = Button.new()
	row.theme_type_variation = "Row"
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, 64)
	var h: HBoxContainer = Kit.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -10
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v: VBoxContainer = Kit.vbox(1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Label = Kit.label(String(a["name"]), "H2")
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(t)
	var held: int = m.position_value(id)
	v.add_child(Kit.label("Vous détenez %s" % Catalog.money(held) if held > 0 else "Volatilité %s par an" % Catalog.pct(float(a["sigma"])), "Caption"))
	h.add_child(v)
	var spark: Control = _price_chart(m.history.get(id, []) as Array, false)
	spark.custom_minimum_size = Vector2(64, 34)
	spark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(spark)
	var r: VBoxContainer = Kit.vbox(1)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pl: Label = Kit.label(_price_text(m.price(id)), "H2")
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(pl)
	var ch: float = m.change(id, 360)
	var cl: Label = Kit.label(("+" if ch >= 0.0 else "") + Catalog.pct(ch, 1) + " / an", "Caption")
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cl.add_theme_color_override("font_color", Kit.GREEN if ch >= 0.0 else Kit.RED)
	r.add_child(cl)
	h.add_child(r)
	row.add_child(h)
	row.pressed.connect(func() -> void: hud.open_page("asset", -1, {"asset": id, "amount": 20000}))
	return row


static func _price_text(p: float) -> String:
	return ("%.2f" % p).replace(".", ",") + " €"


## Courbe de cours (aire teintée) ; `full` ajoute le cadre et les bornes.
func _price_chart(values: Array, full: bool) -> Control:
	var c: Control = Control.new()
	var vals: Array = values.duplicate()
	c.draw.connect(func() -> void:
		var sz: Vector2 = c.size
		var r: Rect2 = Rect2(Vector2(8, 10), sz - Vector2(16, 28)) if full else Rect2(Vector2(2, 3), sz - Vector2(4, 6))
		if full:
			c.draw_style_box(Kit.flat(Kit.PAPER, 10, Kit.LINE, 1, 0.0), Rect2(Vector2.ZERO, sz))
		if vals.size() < 2:
			return
		var lo: float = 1e12
		var hi: float = -1e12
		for x: Variant in vals:
			lo = minf(lo, float(x))
			hi = maxf(hi, float(x))
		if hi - lo < 0.01:
			hi = lo + 0.01
		var up: bool = float(vals[vals.size() - 1]) >= float(vals[0])
		var col: Color = Kit.GREEN if up else Kit.RED
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in vals.size():
			pts.append(Vector2(r.position.x + r.size.x * float(i) / float(vals.size() - 1),
				r.position.y + r.size.y * (1.0 - (float(vals[i]) - lo) / (hi - lo))))
		var area: PackedVector2Array = pts.duplicate()
		area.append(Vector2(r.end.x, r.end.y))
		area.append(Vector2(r.position.x, r.end.y))
		c.draw_colored_polygon(area, Color(col, 0.12))
		c.draw_polyline(pts, col, 2.0 if full else 1.5, true)
		if full:
			c.draw_circle(pts[pts.size() - 1], 4.0, Kit.BRASS)
			var f: Font = Kit.base_font()
			c.draw_string(f, Vector2(r.position.x, sz.y - 5), "il y a %d jours" % (vals.size() - 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Kit.SLATE_SOFT)
			var hl: String = "haut " + _price_text(hi) + " · bas " + _price_text(lo)
			var w: float = f.get_string_size(hl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			c.draw_string(f, Vector2(r.end.x - w, sz.y - 5), hl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Kit.SLATE))
	return c


func _asset(state: Dictionary, body: VBoxContainer) -> Dictionary:
	var id: String = String(state.get("asset", "index"))
	var a: Dictionary = Catalog.asset(id)
	var m: Markets = game.markets
	var g: GridContainer = _grid()
	g.add_child(_fact("Cours", Kit.label(_price_text(m.price(id)), "Value")))
	var ch: float = m.change(id, 360)
	var cl: Label = Kit.label(("+" if ch >= 0.0 else "") + Catalog.pct(ch, 1), "Value")
	cl.add_theme_color_override("font_color", Kit.GREEN if ch >= 0.0 else Kit.RED)
	g.add_child(_fact("Sur un an", cl))
	body.add_child(g)
	var chart: Control = _price_chart(m.history.get(id, []) as Array, true)
	chart.custom_minimum_size = Vector2(0, 150)
	body.add_child(chart)
	body.add_child(_note(String(a["blurb"]) + " Rendement moyen visé %s par an, volatilité %s." % [Catalog.pct(float(a["mu"])), Catalog.pct(float(a["sigma"]))]))
	# Position.
	var held: int = m.position_value(id)
	if held > 0:
		var pc: PanelContainer = Kit.card()
		var pv: VBoxContainer = Kit.vbox(5)
		pc.add_child(pv)
		pv.add_child(Kit.section("Votre position"))
		pv.add_child(Kit.kv("Valeur actuelle", Catalog.money(held), Kit.INK, true))
		pv.add_child(Kit.kv("Prix de revient (frais compris)", Catalog.money(m.position_basis(id))))
		var lat: int = held - m.position_basis(id)
		pv.add_child(Kit.kv("Plus-value latente", ("+" if lat >= 0 else "") + Catalog.money(lat), Kit.GREEN if lat >= 0 else Kit.RED))
		var frac: float = float(state.get("sell", 1.0))
		pv.add_child(_seg([[0.25, "Un quart"], [0.5, "La moitié"], [1.0, "Tout"]], frac, func(k: Variant) -> void:
			state["sell"] = float(k)
			hud.rerender()))
		var sp: Dictionary = m.sale_preview(id, frac)
		pv.add_child(Kit.kv("Frais · impôt", "%s · %s" % [Catalog.neg(int(sp["fee"])), Catalog.neg(int(sp["tax"]))]))
		pv.add_child(Kit.kv("Vous recevrez", Catalog.money(int(sp["net"])), Kit.GREEN, true))
		pv.add_child(Kit.button("Vendre · %s" % Kit.short_money(int(sp["net"])), "Accent", func() -> void:
			_err(m.sell(game, id, frac))
			hud.rerender()))
		body.add_child(pc)
	# Achat.
	var bc: PanelContainer = Kit.card()
	var bv: VBoxContainer = Kit.vbox(6)
	bc.add_child(bv)
	bv.add_child(Kit.section("Acheter"))
	var avail: int = maxi(0, game.cash)
	var opts: Array = _amounts(avail)
	if opts.is_empty():
		bv.add_child(_note("Pas de trésorerie disponible : on n'achète pas d'actions à découvert."))
	else:
		var amt: int = mini(int(state.get("amount", 20000)), avail)
		bv.add_child(_seg(opts, amt, func(k: Variant) -> void:
			state["amount"] = int(k)
			hud.rerender()))
		bv.add_child(Kit.kv("Frais de courtage", Catalog.neg(Markets.fee_for(amt))))
		var bb: Button = Kit.button("Acheter · %s" % Catalog.money(amt), "Primary", func() -> void:
			_err(m.buy(game, id, amt))
			hud.rerender())
		bb.disabled = amt < 500
		bv.add_child(bb)
	body.add_child(bc)
	return {"title": String(a["name"]), "sub": "Bourse · cours du jour", "live": true}


# =============================================================================================
# Activités commerciales
# =============================================================================================

func _venture_card(l: Lot) -> PanelContainer:
	var lid: int = l.id
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	if l.venture == "":
		v.add_child(Kit.section("Activité"))
		v.add_child(_note("Ce local peut accueillir un commerce : boulangerie, bar, location de skis ou restaurant. Plus rentable qu'un bail, mais il faut le gérer."))
		var ob: Button = Kit.button("Ouvrir une activité", "Accent", func() -> void: hud.open_page("venture_open", lid))
		ob.disabled = l.in_works() or l.selling
		v.add_child(ob)
		return c
	var h: HBoxContainer = Kit.hbox(8)
	var t: Label = Kit.label(l.kind_name(), "H2")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(_stars(int(round(l.rating))))
	v.add_child(h)
	if l.is_open():
		v.add_child(Kit.kv("Gamme · effectif", "%s · %s" % [Catalog.GAMME_NAMES[l.v_gamme], Catalog.STAFF_NAMES[l.v_staff]]))
		v.add_child(Kit.kv("Chiffre d'affaires du mois", Catalog.money(l.v_revenue)))
		v.add_child(Kit.kv("Bénéfice du mois", Catalog.money(l.month_income), Kit.GREEN if l.month_income >= 0 else Kit.RED))
		v.add_child(Kit.kv("Mois dernier", Catalog.money(l.v_profit), Kit.GREEN if l.v_profit >= 0 else Kit.RED))
		v.add_child(Kit.kv("Moyenne sur l'année", Catalog.money(Ventures.est_month_profit(game, l)) + " / mois"))
		if l.review != "":
			var rv: Label = Kit.label("Avis : « %s »" % l.review, "Small", true)
			rv.add_theme_color_override("font_color", Kit.SLATE)
			v.add_child(rv)
	elif l.rent_mode == "annee":
		v.add_child(_note("En gérance : un exploitant vous verse un loyer et fait tourner l'affaire."))
	else:
		v.add_child(_note("Fermé : ni recettes ni salaires. Rouvrez ou mettez en gérance."))
	v.add_child(Kit.button("Gérer l'établissement", "Primary", func() -> void: hud.open_page("venture", lid)))
	return c


func _venture_open(id: int, body: VBoxContainer) -> Dictionary:
	var l: Lot = game.lot(id)
	body.add_child(_note("Choisissez l'activité. Les estimations tiennent compte du quartier et de la saison ; la note des clients fera le reste."))
	for vid: String in Ventures.IN_SHOP:
		var d: Dictionary = Catalog.venture(vid)
		var probe: Lot = Lot.new()
		probe.kind = l.kind
		probe.building = l.building
		probe.surface = l.surface
		probe.venture = vid
		probe.condition = l.condition
		probe.rating = 3.6
		probe.v_gamme = Ventures.ideal_gamme(game.building_of(l).district) if vid != "boulangerie" else 2
		var c: PanelContainer = Kit.card()
		var v: VBoxContainer = Kit.vbox(5)
		c.add_child(v)
		v.add_child(Kit.label(String(d["name"]), "H2"))
		v.add_child(_note(String(d["blurb"])))
		var cost: int = Ventures.open_cost(l, vid)
		v.add_child(Kit.kv("Aménagement et matériel", Catalog.money(cost)))
		v.add_child(Kit.kv("Chiffre d'affaires estimé", Kit.short_money(Ventures.est_year_revenue(game, probe)) + " / an"))
		var pr: int = Ventures.est_month_profit(game, probe)
		v.add_child(Kit.kv("Bénéfice moyen estimé", Catalog.money(pr) + " / mois", Kit.GREEN if pr > 0 else Kit.RED, true))
		v.add_child(Kit.kv("Personnel", "%d salariés en saison" % int(d["staff"])))
		var vk: String = vid
		v.add_child(Kit.button("Ouvrir · %s" % Kit.short_money(cost), "Primary", func() -> void:
			var err: String = Ventures.open_in(game, game.lot(id), vk)
			if err != "":
				_err(err)
				return
			hud.back()))
		body.add_child(c)
	return {"title": "Ouvrir une activité", "sub": "%s · %d m²" % [game.building_of(l).name, l.surface], "building": l.building}


func _venture(id: int, body: VBoxContainer) -> Dictionary:
	var l: Lot = game.lot(id)
	var d: Dictionary = Catalog.venture(l.venture)
	var g: GridContainer = _grid()
	var sv: VBoxContainer = Kit.vbox(0)
	sv.add_child(_stars(int(round(l.rating))))
	sv.add_child(Kit.label("%s / 5 · vise %s" % [("%.1f" % l.rating).replace(".", ","), ("%.1f" % Ventures.target_rating(game, l)).replace(".", ",")], "Caption"))
	g.add_child(_fact("Note des clients", sv))
	var pr: int = Ventures.est_month_profit(game, l)
	var pl: Label = Kit.label(Catalog.money(pr), "Value")
	pl.add_theme_color_override("font_color", Kit.GREEN if pr >= 0 else Kit.RED)
	g.add_child(_fact("Bénéfice moyen / mois", pl))
	g.add_child(_fact("CA estimé / an", Kit.label(Kit.short_money(Ventures.est_year_revenue(game, l)), "H2")))
	g.add_child(_fact("Valeur du fonds", Kit.label(Kit.short_money(Ventures.goodwill(game, l)), "H2")))
	body.add_child(g)
	body.add_child(_note(String(d["blurb"])))
	var lid: int = l.id
	# Réglages.
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.section("Gamme"))
	v.add_child(_seg([[1, "Simple"], [2, "Soignée"], [3, "Haut de gamme"]], l.v_gamme, func(k: Variant) -> void:
		Ventures.set_gamme(game, game.lot(lid), int(k))
		hud.rerender()))
	var ideal: int = Ventures.ideal_gamme(game.building_of(l).district)
	v.add_child(_note("La clientèle du quartier attend une gamme %s. Plus cher rapporte plus, si la note suit." % Catalog.GAMME_NAMES[ideal].to_lower()))
	v.add_child(Kit.section("Personnel"))
	v.add_child(_seg([[1, "Réduit"], [2, "Normal"], [3, "Renforcé"]], l.v_staff, func(k: Variant) -> void:
		Ventures.set_staff(game, game.lot(lid), int(k))
		hud.rerender()))
	var heads: int = int(round(float(d["staff"]) * Ventures.STAFF_MULT[l.v_staff]))
	v.add_child(_note("%d salariés en pleine saison, moins l'été. Moins de personnel coûte moins cher mais fait baisser la note." % heads))
	body.add_child(c)
	# Améliorations.
	var c2: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(6)
	c2.add_child(v2)
	v2.add_child(Kit.kv("Améliorations", "%d / 3" % l.v_level, Kit.INK, true))
	if l.v_level < 3:
		v2.add_child(_note("Terrasse, décor, équipements : +8 % de chiffre d'affaires et une meilleure note à chaque niveau."))
		var ub: Button = Kit.button("Améliorer · %s" % Kit.short_money(Ventures.upgrade_cost(l)), "", func() -> void:
			_err(Ventures.upgrade(game, game.lot(lid)))
			hud.rerender())
		ub.disabled = l.in_works()
		v2.add_child(ub)
	body.add_child(c2)
	# Exploitation.
	var c3: PanelContainer = Kit.card()
	var v3: VBoxContainer = Kit.vbox(6)
	c3.add_child(v3)
	v3.add_child(Kit.kv("Attrait pour la station", "+%s points si bien noté" % ("%.1f" % float(d["attract"])).replace(".", ",")))
	if l.is_open():
		v3.add_child(Kit.button("Fermer l'établissement", "", func() -> void:
			Ventures.close(game, game.lot(lid))
			hud.rerender()))
	else:
		var ob: Button = Kit.button("Ouvrir et exploiter", "Primary", func() -> void:
			_err(Ventures.open_in(game, game.lot(lid), game.lot(lid).venture))
			hud.rerender())
		ob.disabled = l.in_works() or l.selling
		v3.add_child(ob)
	if l.kind == "commerce":
		v3.add_child(Kit.button("Revendre le fonds · %s net" % Kit.short_money(Ventures.goodwill_sale_net(game, l)), "Accent", func() -> void:
			var err: String = Ventures.sell_goodwill(game, game.lot(lid))
			if err != "":
				_err(err)
				return
			hud.back()))
		v3.add_child(_note("Vous gardez les murs : le local redevient libre."))
	body.add_child(c3)
	return {"title": l.kind_name(), "sub": "%s · %s" % [game.building_of(l).name, "ouvert" if l.is_open() else "fermé"], "live": true, "building": l.building}
