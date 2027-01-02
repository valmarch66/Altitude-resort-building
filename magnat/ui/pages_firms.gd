class_name PagesFirms
extends RefCounted
## Entreprises du groupe : vue d'ensemble, fiche d'une entreprise, structure fiscale, trésorerie et crédit.

const COLORS: Dictionary = {"mat": Color("1F3A63"), "wages": Color("C99A3B"), "energy": Color("8FA9C7"), "fixed": Color("9A8F80"), "ebitda": Color("3D8F6A")}


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _signed(v: int) -> String:
	return ("+" if v >= 0 else "") + Catalog.money(v)


static func _short(v: int) -> String:
	return ("+" if v >= 0 else "") + Kit.short_money(v)


static func _tone(v: int) -> Color:
	return Kit.GREEN if v >= 0 else Kit.RED


static func _done(hud: Hud, err: String) -> void:
	if err != "":
		hud.toast(err, "bad")
	hud.rerender()


static func picture(id: String, height: float) -> Control:
	return framed("res://assets/firms/%s.webp" % id, height)


## Image recadrée aux coins arrondis.
static func framed(path: String, height: float, top: bool = false) -> Control:
	var frame: Panel = Panel.new()
	frame.custom_minimum_size = Vector2(0, height)
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", Kit.flat(Kit.CREAM_DEEP, 14, Color(0, 0, 0, 0), 0, 0.0))
	if ResourceLoader.exists(path):
		var t: TextureRect = TextureRect.new()
		t.texture = load(path) as Texture2D
		if top:          # scène avec des personnages : on garde le haut, où sont les visages
			var cut: AtlasTexture = AtlasTexture.new()
			cut.atlas = t.texture
			cut.region = Rect2(Vector2.ZERO, t.texture.get_size() * Vector2(1.0, 0.66))
			t.texture = cut
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.add_child(t)
	return frame


## Bascule en tête de « Mes biens » : immobilier ou entreprises.
static func switcher(hud: Hud, g: Game, now: String) -> HBoxContainer:
	return hud.pages._seg([["mine", "Immobilier"], ["firms", "Entreprises" + (" · %d" % g.firms.mine().size() if not g.firms.mine().is_empty() else "")]], now, func(key: Variant) -> void:
		if String(key) != now:
			hud._stack.clear()
			hud.open_page(String(key), -1, {}))


# ---- Vue d'ensemble --------------------------------------------------------------------------------

static func page(hud: Hud, g: Game, _state: Dictionary, body: VBoxContainer) -> Dictionary:
	var o: Firms = g.firms
	body.add_child(switcher(hud, g, "firms"))
	var mine: Array[Dictionary] = o.mine()
	var year: int = 0
	var jobs: int = 0
	var debt: int = 0
	for f: Dictionary in mine:
		if Firms.is_open(g, f):
			year += int(float(o.year_net(g, f)) * float(f["share"]))
			jobs += Firms.jobs_of(f)
		debt += int(f["loan"])
	if not mine.is_empty():
		var c: PanelContainer = Kit.card("Ink")
		var v: VBoxContainer = Kit.vbox(4)
		c.add_child(v)
		var k: Label = Kit.label("VALEUR DE VOS PARTS, DETTES DÉDUITES", "Caption")
		k.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
		v.add_child(k)
		var big: Label = Kit.label(Catalog.money(o.value(g)), "Big")
		big.add_theme_color_override("font_color", Kit.CREAM)
		v.add_child(big)
		v.add_child(Kit.stats_row([["Bénéfice / an", _short(year), Color("8FD6A8") if year >= 0 else Color("F0A36B")], ["Emplois", str(jobs)], ["Dette", Kit.short_money(debt)]], true))
		body.add_child(c)
	else:
		body.add_child(_note("Créez votre première entreprise, ou entrez au capital d'une affaire familiale. Elles vivent de la taille du village et se servent entre elles."))
	body.add_child(_climate(g))
	if not mine.is_empty():
		body.add_child(Kit.section("Vos entreprises"))
		for f2: Dictionary in mine:
			body.add_child(_row(hud, g, f2))
	var others: Array[Dictionary] = []
	for f3: Dictionary in o.list:
		if float(f3["share"]) <= 0.0:
			others.append(f3)
	if not others.is_empty():
		body.add_child(Kit.section("Tenues par d'autres"))
		for f4: Dictionary in others:
			body.add_child(_row(hud, g, f4))
	if g.city != null:
		body.add_child(Kit.section("Loisirs"))
		body.add_child(PagesCasino.card(hud, g))
	var free: Array[Dictionary] = []
	for it: Dictionary in Firms.ITEMS:
		if o.find(String(it["id"])).is_empty():
			free.append(it)
	if not free.is_empty():
		body.add_child(Kit.section("À créer"))
		free.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _yield(g, String(a["id"])) > _yield(g, String(b["id"])))
		for it2: Dictionary in free:
			body.add_child(_offer(hud, g, it2))
	body.add_child(_chain(g))
	body.add_child(Kit.button("Structure et impôts : %s  ›" % String(Firms.STRUCTURES[o.structure][0]), "", func() -> void: hud.open_page("tax", -1, {})))
	return {"title": "Entreprises", "sub": "%d à vous · conjoncture : %s" % [mine.size(), String(Firms.CYCLE[o.phase][0]).to_lower()], "live": true}


static func _yield(g: Game, id: String) -> float:
	return float(g.firms.year_net(g, g.firms.sample(g, id))) / float(int(Firms.item(id)["cost"]))


static func _climate(g: Game) -> PanelContainer:
	var o: Firms = g.firms
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.kv("Conjoncture", String(Firms.CYCLE[o.phase][0]), Kit.GREEN if o.conj() >= 1.0 else Kit.RED, true))
	var h: HBoxContainer = Kit.hbox(4)
	for i: int in Firms.CYCLE.size():
		var p: Panel = Panel.new()
		p.custom_minimum_size = Vector2(0, 7)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", Kit.flat(Kit.BRASS if i == o.phase else Kit.CREAM_DEEP, 4, Color(0, 0, 0, 0), 0, 0.0))
		h.add_child(p)
	v.add_child(h)
	var tell: Array[String] = ["Les ventes suivent, les taux montent doucement.", "Les ventes montent de 12 %, mais le crédit renchérit. Bon moment pour vendre.",
		"Les ventes baissent de 14 % et le crédit devient moins cher. Bon moment pour racheter.", "Les commandes reviennent. Bon moment pour agrandir."]
	v.add_child(_note(tell[o.phase]))
	return c


static func _row(hud: Hud, g: Game, f: Dictionary) -> Button:
	var b: Button = Button.new()
	b.theme_type_variation = "Row"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 78)
	var h: HBoxContainer = Kit.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -12
	h.offset_top = 8
	h.offset_bottom = -8
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic: Control = picture(String(f["id"]), 62.0)
	pic.custom_minimum_size.x = 84
	h.add_child(pic)
	var tv: VBoxContainer = Kit.vbox(1)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Label = Kit.label(Firms.label(f), "H2")
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(t)
	var open: bool = Firms.is_open(g, f)
	var sub: String = "%s · %d emplois" % [Firms.size_name(f), Firms.jobs_of(f)]
	if not open:
		sub = "Ouverture dans %s" % Catalog.days(int(g.city.civic_at(int(f["p"]))["left"]))
	elif float(f["share"]) <= 0.0:
		sub = "%s · vaut %s" % [Firms.holder(f), Kit.short_money(g.firms.worth(g, f))]
	elif float(f["share"]) < 0.99:
		sub += " · %s à vous" % Catalog.pct(float(f["share"]))
	tv.add_child(Kit.label(sub, "Caption"))
	h.add_child(tv)
	if open:
		var y: int = g.firms.year_net(g, f)
		var rv: VBoxContainer = Kit.vbox(0)
		rv.alignment = BoxContainer.ALIGNMENT_CENTER
		rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var yl: Label = Kit.label(_short(y), "H2")
		yl.add_theme_color_override("font_color", _tone(y))
		yl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rv.add_child(yl)
		var per: Label = Kit.label("par an", "Caption")
		per.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rv.add_child(per)
		h.add_child(rv)
	b.add_child(h)
	b.set_meta("firm", String(f["id"]))
	b.pressed.connect(func() -> void: hud.open_page("firm", int(f["p"]), {}))
	return b


## Qui sert qui : les liens actifs en vert, les autres en gris.
static func _chain(g: Game) -> VBoxContainer:
	var out: VBoxContainer = Kit.vbox(8)
	out.add_child(Kit.section("Ce qu'elles vous apportent"))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	for it: Dictionary in Firms.ITEMS:
		var on: bool = g.firms.runs(g, String(it["id"]))
		var h: HBoxContainer = Kit.hbox(8)
		var d: Control = PagesWealth.dot(Kit.GREEN if on else Kit.LINE)
		d.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(d)
		var l: Label = Kit.label("%s : %s" % [String(it["short"]), String(it["effect"]).left(1).to_lower() + String(it["effect"]).substr(1)], "Small", true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color", Kit.INK if on else Kit.SLATE_SOFT)
		h.add_child(l)
		v.add_child(h)
	v.add_child(_note("Il faut contrôler l'entreprise (au moins la moitié du capital) pour en profiter."))
	out.add_child(c)
	return out


static func _offer(hud: Hud, g: Game, it: Dictionary) -> PanelContainer:
	var id: String = String(it["id"])
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(5)
	c.add_child(v)
	v.add_child(picture(id, 132.0))
	v.add_child(Kit.kv(String(it["name"]), Kit.short_money(int(it["cost"])), Kit.INK, true))
	v.add_child(_note(String(it["blurb"])))
	var y: float = _yield(g, id)
	v.add_child(Kit.kv("Rentabilité aujourd'hui", Catalog.pct(y, 1) + " / an", _tone(int(y * 1000.0))))
	v.add_child(Kit.kv("Clients pour un atelier", Catalog.pct(minf(g.firms.demand(g, id), 9.9)), Kit.GREEN if g.firms.demand(g, id) >= 0.8 else Kit.GOLD))
	var err: String = g.firms.create_error(g, id)
	if err != "":
		v.add_child(_note(err, Kit.BRASS_DARK))
		return c
	var b: Button = Kit.button("Choisir l'emplacement", "Primary" if y > 0.05 else "", func() -> void: place(hud, g, id))
	b.set_meta("create", id)
	v.add_child(b)
	return c


## Ouvre l'outil Construire sur la meilleure parcelle ; le joueur peut en toucher une autre.
static func place(hud: Hud, g: Game, id: String) -> void:
	var p: int = g.firms.spot(g, id)
	if p >= 0:
		hud.site_asked.emit(id, p)
	else:
		hud.toast("Aucune parcelle libre au bord d'une route : tracez une rue.", "info")


# ---- Fiche d'une entreprise --------------------------------------------------------------------------

static func firm(hud: Hud, g: Game, p: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var o: Firms = g.firms
	var f: Dictionary = o.at(p)
	if f.is_empty():
		return page(hud, g, state, body)
	var id: String = String(f["id"])
	var it: Dictionary = Firms.item(id)
	var share: float = float(f["share"])
	var open: bool = Firms.is_open(g, f)
	var out: Dictionary = {"title": Firms.label(f), "live": true,
		"sub": Firms.holder(f) if share <= 0.0 else "%s · %s à vous" % [Firms.size_name(f), Catalog.pct(share)]}
	body.add_child(picture(id, 168.0))
	if not open:
		var left: int = int(g.city.civic_at(p)["left"])
		body.add_child(Kit.progress(g.city.civic_progress(p), Kit.BRASS))
		body.add_child(_note("Les travaux avancent : ouverture dans %s." % Catalog.days(left)))
	var y: int = o.year_net(g, f)
	body.add_child(Kit.stats_row([["Valeur", Kit.short_money(o.worth(g, f))], ["Bénéfice / an", _short(y), _tone(y)], ["Emplois", str(Firms.jobs_of(f))]]))
	body.add_child(_note("%s" % String(it["effect"]), Kit.GREEN if o.runs(g, id) else Kit.SLATE_SOFT))
	# Clients et capacité.
	var mi: int = g.month_index()
	var r: Dictionary = o.month(g, f, mi)
	if id != "hydro":
		body.add_child(Kit.section("Clients"))
		var dc: PanelContainer = Kit.card()
		var dv: VBoxContainer = Kit.vbox(6)
		dc.add_child(dv)
		var use: float = float(r["demand"]) / float(r["cap"])
		dv.add_child(Kit.kv("Demande face à votre capacité", Catalog.pct(use), Kit.GREEN if use >= 0.85 else Kit.GOLD, true))
		dv.add_child(Kit.progress(clampf(use, 0.0, 1.0), Kit.GREEN if use >= 0.85 else Kit.GOLD))
		dv.add_child(_note("%s." % String(it["client"]) + (" La demande dépasse ce que vous produisez : agrandissez ou montez en gamme." if use > 1.15 else
			(" L'atelier tourne loin de son plein : faites grandir le village." if use < 0.7 else ""))))
		if share >= 0.5:
			dv.add_child(Kit.label("Votre politique de prix", "Small"))
			dv.add_child(hud.pages._seg([[0, "Prix doux"], [1, "Du marché"], [2, "Haut de gamme"]], int(f["price"]), func(key: Variant) -> void:
				o.set_price(g, f, int(key))
				hud.rerender()))
			var best: int = int(f["price"])
			var by: int = y
			for q: int in 3:
				var t: Dictionary = f.duplicate(true)
				t["price"] = q
				if o.year_net(g, t) > by + 1500:
					by = o.year_net(g, t)
					best = q
			dv.add_child(_note("C'est le plus rentable aujourd'hui." if best == int(f["price"]) else "« %s » rapporterait %s de plus par an." % [String(Firms.PRICES[best][0]), Catalog.money(by - y)], Kit.GREEN if best == int(f["price"]) else Kit.BRASS_DARK))
		body.add_child(dc)
	# Compte du mois.
	if open:
		body.add_child(Kit.section("Compte de %s (estimation)" % String(Catalog.MONTH_SHORT[mi])))
		var ac: PanelContainer = Kit.card()
		var av: VBoxContainer = Kit.vbox(5)
		ac.add_child(av)
		av.add_child(Kit.kv("Ventes", _signed(int(r["sales"])), Kit.INK, true))
		av.add_child(PagesWealth.share_bar([[int(r["mat"]), COLORS["mat"]], [int(r["wages"]), COLORS["wages"]], [int(r["energy"]), COLORS["energy"]], [int(r["fixed"]), COLORS["fixed"]], [maxi(0, int(r["ebitda"])), COLORS["ebitda"]]]))
		for row: Array in [["mat", "Matières"], ["wages", "Salaires"], ["energy", "Énergie"], ["fixed", "Entretien, loyer du terrain, gestion"]]:
			if int(r[row[0]]) > 0:
				av.add_child(_dot_line(String(row[1]), Catalog.neg(int(r[row[0]])), COLORS[row[0]] as Color, Kit.SLATE))
		av.add_child(_dot_line("Résultat d'exploitation", _signed(int(r["ebitda"])), COLORS["ebitda"] as Color, _tone(int(r["ebitda"]))))
		av.add_child(Kit.separator())
		av.add_child(Kit.kv("Caisse de l'entreprise", Catalog.money(int(f["cash"]))))
		if int(f["loan"]) > 0:
			av.add_child(Kit.kv("Prêt restant", "%s · %s / mois" % [Kit.short_money(int(f["loan"])), Catalog.money(int(f["monthly"]))]))
		if share > 0.0:
			av.add_child(Kit.kv("Vous avez mis", Catalog.money(int(f["put"]))))
			av.add_child(Kit.kv("Reçu, moins ce que vous avez remis", _signed(int(f["got"])), _tone(int(f["got"]))))
		body.add_child(ac)
		var h: Array = f["hist"] as Array
		if h.size() >= 2:
			var ch: Chart = Chart.new()
			var vals: Array[int] = []
			for x: Variant in h:
				vals.append(int(x))
			ch.values = vals
			ch.custom_minimum_size = Vector2(0, 120)
			ch.left_label = "Bénéfice mensuel, %d mois" % h.size()
			body.add_child(ch)
	# Agrandir.
	if open and share >= 0.5 and int(f["level"]) < 3:
		_grow(hud, g, f, state, body)
	_capital(hud, g, f, state, body, open)
	return out


static func _dot_line(title: String, value: String, col: Color, vcol: Color) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(8)
	h.add_child(PagesWealth.dot(col))
	var k: HBoxContainer = Kit.kv(title, value, vcol)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(k)
	return h


static func _grow(hud: Hud, g: Game, f: Dictionary, state: Dictionary, body: VBoxContainer) -> void:
	var o: Firms = g.firms
	body.add_child(Kit.section("Agrandir"))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	body.add_child(c)
	if int(f["grow"]) > 0:
		v.add_child(Kit.kv("Nouveaux ateliers", "dans %s" % Catalog.days(int(f["grow"])), Kit.GOLD, true))
		v.add_child(Kit.progress(1.0 - float(int(f["grow"])) / float(Firms.GROW_DAYS), Kit.BRASS))
		return
	var cost: int = Firms.grow_cost(f)
	var big: Dictionary = Firms.bigger(f)
	big["paid"] = int(f["paid"]) + cost
	var more: int = o.year_net(g, big) - o.year_net(g, f)
	v.add_child(Kit.kv("Passer en %s" % Firms.size_of(String(f["id"]), int(f["level"]) + 1).to_lower(), Kit.short_money(cost), Kit.INK, true))
	v.add_child(Kit.kv("Effet sur le bénéfice annuel", _signed(more), _tone(more)))
	if more < 0:
		v.add_child(_note("Trop tôt : vous paieriez des salaires sans assez de clients.", Kit.BRASS_DARK))
	var credit: bool = bool(state.get("credit", true))
	_pay_choice(hud, g, String(f["id"]), cost, Firms.bigger(f), credit, state, v)
	var err: String = o.grow_error(g, f, credit)
	var b: Button = Kit.button("Agrandir · %s" % Kit.short_money(int(o.funding(g, String(f["id"]), cost, credit, Firms.bigger(f))["down"])), "Primary" if more > 0 else "", func() -> void:
		_done(hud, o.grow(g, f, credit)))
	b.disabled = err != ""
	v.add_child(b)
	if err != "":
		v.add_child(_note(err, Kit.RED))


static func _pay_choice(hud: Hud, g: Game, id: String, cost: int, f: Dictionary, credit: bool, state: Dictionary, v: VBoxContainer) -> void:
	var plan: Dictionary = g.firms.funding(g, id, cost, true, f)
	if int(plan["loan"]) <= 0:
		state["credit"] = false
		v.add_child(_note("La banque ne prête pas : l'entreprise ne gagne pas encore assez pour rembourser."))
		return
	v.add_child(hud.pages._seg([[false, "Comptant"], [true, "Emprunt"]], credit, func(key: Variant) -> void:
		state["credit"] = bool(key)
		hud.rerender()))
	if credit:
		v.add_child(_note("Apport %s, prêt %s sur %d ans : %s par mois, payés par l'entreprise." % [Kit.short_money(int(plan["down"])), Kit.short_money(int(plan["loan"])), Firms.LOAN_YEARS, Catalog.money(int(plan["monthly"]))]))


static func _capital(hud: Hud, g: Game, f: Dictionary, state: Dictionary, body: VBoxContainer, open: bool) -> void:
	var o: Firms = g.firms
	var share: float = float(f["share"])
	body.add_child(Kit.section("Capital"))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	body.add_child(c)
	v.add_child(PagesWealth.share_bar([[int(share * 100.0), Kit.INK], [int(round((1.0 - share) * 100.0)), Kit.BRASS_LIGHT]]))
	v.add_child(Kit.kv("Vos parts", "%s · %s" % [Catalog.pct(share), Kit.short_money(int(float(o.worth(g, f)) * share))]))
	if share < 0.99:
		v.add_child(Kit.kv(Firms.holder(f) if share < 0.5 else "Votre associé", Catalog.pct(1.0 - share)))
		if share <= 0.0:
			var p30: int = o.buy_price(g, f, Firms.PARTNER)
			var b30: Button = Kit.button("Entrer au capital, %s · %s" % [Catalog.pct(Firms.PARTNER), Kit.short_money(p30)], "", func() -> void:
				_done(hud, o.buy_share(g, f, Firms.PARTNER)))
			b30.disabled = g.cash < p30
			v.add_child(b30)
		var rest: int = o.buy_price(g, f, 1.0 - share)
		var ba: Button = Kit.button("%s · %s" % ["Racheter l'entreprise" if share <= 0.0 else "Racheter le reste", Kit.short_money(rest)], "Primary", func() -> void:
			_done(hud, o.buy_share(g, f, 1.0 - float(f["share"]))))
		ba.disabled = g.cash < rest
		v.add_child(ba)
		if g.cash < rest:
			v.add_child(_note("Il vous manque %s." % Catalog.money(rest - g.cash), Kit.RED))
		if share < 0.5:
			v.add_child(_note("Avec 30 %, vous touchez votre part des bénéfices. Au-delà de la moitié, vous décidez et profitez des avantages."))
	if share <= 0.0 or not open:
		return
	if share >= 0.99:
		var s30: Dictionary = o.sale(g, f, Firms.PARTNER)
		if int(s30["net"]) > 0:
			v.add_child(Kit.button("Faire entrer un associé, %s · +%s net" % [Catalog.pct(Firms.PARTNER), Kit.short_money(int(s30["net"]))], "", func() -> void:
				_done(hud, o.sell_share(g, f, Firms.PARTNER))))
			v.add_child(_note("Vous gardez la main et l'argent sert ailleurs ; l'associé touchera 30 % des bénéfices."))
	if int(f["loan"]) > 0 and share >= 0.5:
		var rb: Button = Kit.button("Solder le prêt · %s" % Kit.short_money(int(f["loan"])), "", func() -> void: _done(hud, o.repay(g, f)))
		rb.disabled = g.cash < int(f["loan"])
		v.add_child(rb)
	var all: Dictionary = o.sale(g, f, share)
	var armed: bool = bool(state.get("armed", false))
	if int(all["net"]) > 0:
		v.add_child(Kit.kv("Impôt sur la revente", Kit.short_money(int(all["tax"]))))
	else:
		v.add_child(_note("L'entreprise ne vaut pas plus que sa dette : un repreneur prend les deux, vous ne touchez rien.", Kit.BRASS_DARK))
	v.add_child(Kit.button(("Confirmer la vente · +%s net" if armed else "Tout vendre · +%s net") % Kit.short_money(int(all["net"])), "Accent" if armed else "Ghost", func() -> void:
		if not armed:
			state["armed"] = true
			hud.rerender()
			return
		state["armed"] = false
		_done(hud, o.sell_share(g, f, float(f["share"])))))


# ---- Structure et impôts ------------------------------------------------------------------------------

static func tax(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var o: Firms = g.firms
	body.add_child(_note("Votre structure décide de l'impôt. On commence en nom propre ; une société, puis une holding, deviennent intéressantes quand le groupe grandit."))
	var rent: int = _taxable_year(g)
	var am: int = o.month_amort(g, false) * 12
	var div: int = 0
	for f: Dictionary in o.mine():
		div += int(float(maxi(0, o.year_net(g, f))) * float(f["share"]))
	var own: int = int(float(maxi(0, rent)) * Catalog.RENT_TAX)
	var soc: int = int(float(maxi(0, rent - am)) * Firms.FIRM_TAX) + int(Firms.STRUCTURES[1][2]) * 12
	var costs: Array[int] = [own + int(float(div) * Catalog.FLAT_TAX), soc + int(float(div) * Catalog.FLAT_TAX), int(float(maxi(0, rent - am)) * Firms.FIRM_TAX) + int(Firms.STRUCTURES[2][2]) * 12 + int(float(div) * 0.0125)]
	var pros: Array[Array] = [
		["Rien à gérer : 30 % sur les loyers, 30 % sur les dividendes.", "À la revente d'un bien, l'impôt baisse de 15 points par an de détention."],
		["Loyers taxés à 25 %, travaux et usure des bâtiments déduits, pertes reportées sur les mois suivants.", "Mais les reventes sont toujours taxées à 25 %, usure déduite comprise."],
		["Dividendes et ventes d'entreprises presque sans impôt : l'argent circule dans le groupe.", "Garde les règles de la société pour les biens."],
	]
	for n: int in Firms.STRUCTURES.size():
		var c: PanelContainer = Kit.card("Ink" if n == o.structure else "Card")
		var v: VBoxContainer = Kit.vbox(5)
		c.add_child(v)
		var dark: bool = n == o.structure
		var t: Label = Kit.label(String(Firms.STRUCTURES[n][0]) + ("  ·  votre structure" if dark else ""), "H2")
		if dark:
			t.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
		v.add_child(t)
		for k: String in pros[n] as Array:
			var l: Label = Kit.label(k, "Light" if dark else "Small", true)
			v.add_child(l)
		v.add_child(Kit.stats_row([["Impôts et frais / an", Kit.short_money(costs[n])], ["Comptable", "%s / mois" % Catalog.money(int(Firms.STRUCTURES[n][2])) if n > 0 else "aucun"]], dark))
		if n > o.structure:
			var err: String = o.structure_error(g, n)
			var armed: bool = int(state.get("armed", 0)) == n
			var b: Button = Kit.button("Confirmer : choix définitif" if armed else "Créer · %s" % Catalog.money(int(Firms.STRUCTURES[n][1])), "Accent" if armed else "Primary", func() -> void:
				if not armed:
					state["armed"] = n
					hud.rerender()
					return
				state["armed"] = 0
				_done(hud, o.set_structure(g, n)))
			b.disabled = err != ""
			v.add_child(b)
			if err != "":
				v.add_child(_note(err, Kit.BRASS_DARK))
		body.add_child(c)
	if o.deficit > 0:
		body.add_child(Kit.kv("Déficit à déduire", Catalog.money(o.deficit), Kit.GREEN))
	body.add_child(_note("Estimation sur un an, avec vos biens et vos entreprises d'aujourd'hui."))
	return {"title": "Structure et impôts", "sub": String(Firms.STRUCTURES[o.structure][0]), "live": true}


## Loyers et commerces imposables sur un an, charges et intérêts déduits.
static func _taxable_year(g: Game) -> int:
	var t: int = 0
	for l: Lot in g.my_lots():
		if l.rent_mode != "":
			var m: int = g.est_month_rent(l)
			t += m - (0 if l.rent_mode == "exploit" else int(float(m) * g._manager_fee(l)))
		t -= int(float(l.surface) * float(Catalog.CHARGES_M2_YEAR) / 12.0) + int(float(l.loan_left) * l.loan_rate / 1200.0)
	return t * 12


# ---- Trésorerie et crédit --------------------------------------------------------------------------------

## Encarts de la page Banque : note du groupe, réserve automatique, crédit contre les biens.
static func bank_cards(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var o: Firms = g.firms
	body.add_child(Kit.section("Trésorerie du groupe"))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	body.add_child(c)
	v.add_child(Kit.kv("Compte à terme", Catalog.money(o.deposit), Kit.INK, true))
	v.add_child(_note("%s brut, disponible à tout moment%s." % [Catalog.pct(Firms.deposit_rate(g) / 100.0, 1), ", %s d'intérêts nets reçus" % Catalog.money(o.deposit_got) if o.deposit_got > 0 else ""]))
	v.add_child(Kit.label("Garder en réserve et placer le reste", "Small"))
	v.add_child(hud.pages._seg([[-1, "Non"], [100000, "100 k€"], [250000, "250 k€"], [500000, "500 k€"]], o.reserve if o.sweep else -1, func(key: Variant) -> void:
		o.set_sweep(g, int(key) >= 0, maxi(0, int(key)))
		hud.rerender()))
	v.add_child(_note("Chaque fin de mois, l'excédent part au compte et votre réserve se reconstitue toute seule." if o.sweep else "Vous gérez tout à la main."))
	if o.deposit > 0:
		v.add_child(Kit.button("Tout reprendre · %s" % Kit.short_money(o.deposit), "", func() -> void:
			o.set_sweep(g, false, 0)
			hud.rerender()))
	body.add_child(Kit.section("Emprunter contre vos biens"))
	var c2: PanelContainer = Kit.card()
	var v2: VBoxContainer = Kit.vbox(7)
	c2.add_child(v2)
	body.add_child(c2)
	var n: int = o.grade(g)
	v2.add_child(Kit.kv("Note de la banque", "%s · taux %s" % [Firms.grade_name(n), Catalog.pct(o.firm_rate(g) / 100.0, 2)], [Kit.GREEN, Kit.GREEN, Kit.GOLD, Kit.RED][n], true))
	v2.add_child(_note(["Peu de dettes, revenus solides : meilleur taux.", "Bon dossier.", "Dette lourde : le crédit vous coûte plus cher.", "Dossier tendu : remboursez avant d'emprunter."][n]))
	var room: int = o.refi_room(g)
	if room >= 20000:
		var opts: Array = []
		for part: float in [0.25, 0.5, 1.0]:
			var a: int = int(float(room) * part / 10000.0) * 10000
			if a > 0 and (opts.is_empty() or int((opts[opts.size() - 1] as Array)[0]) != a):
				opts.append([a, Kit.short_money(a)])
		var amt: int = int(state.get("refi", int((opts[0] as Array)[0])))
		var known: bool = false
		for q: Variant in opts:
			known = known or int((q as Array)[0]) == amt
		if not known:
			amt = int((opts[0] as Array)[0])
		v2.add_child(hud.pages._seg(opts, amt, func(key2: Variant) -> void:
			state["refi"] = int(key2)
			hud.rerender()))
		v2.add_child(_note("Sur %d ans : %s par mois. L'argent sert à ce que vous voulez." % [Firms.REFI_YEARS, Catalog.money(Catalog.monthly_payment(amt, o.firm_rate(g), Firms.REFI_YEARS))]))
		v2.add_child(Kit.button("Recevoir %s" % Kit.short_money(amt), "", func() -> void: _done(hud, o.refinance(g, amt))))
	else:
		v2.add_child(_note("Rien à avancer pour l'instant : il faut des biens peu endettés et des revenus qui couvrent les mensualités."))
	for i: int in o.loans.size():
		var l: Dictionary = o.loans[i]
		v2.add_child(Kit.kv(String(l["name"]), "%s · %s / mois" % [Kit.short_money(int(l["left"])), Catalog.money(int(l["monthly"]))]))
		var rb: Button = Kit.button("Solder · %s" % Kit.short_money(int(l["left"])), "Ghost", func() -> void: _done(hud, o.repay_loan(g, i)))
		rb.disabled = g.cash < int(l["left"])
		v2.add_child(rb)
	body.add_child(Kit.button("Structure et impôts : %s  ›" % String(Firms.STRUCTURES[o.structure][0]), "", func() -> void: hud.open_page("tax", -1, {})))
