class_name PagesAuction
extends RefCounted
## Ventes aux enchères côté fiches : carte de la vente en cours, page « Ventes aux enchères » (mode d'emploi, passées),
## et la participation en trois étapes numérotées. La séance elle-même est dans ui/auction_hall.gd.

const WINE: Color = Color("7A1E25")
const STEPS: Array[String] = ["Je découvre", "Mon maximum", "J'enchéris"]


static func _soft(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Small", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _estimate(g: Game) -> String:
	var a: Dictionary = g.auction
	return Catalog.money(g.value_of(Auctions.lot(g))) if bool(a["visited"]) else "%s à %s" % [Kit.short_money(int(a["low"])), Kit.short_money(int(a["high"]))]


## Le bien en une ligne : vignette, nom, adresse.
static func _lot_head(g: Game, dark: bool) -> HBoxContainer:
	var l: Lot = Auctions.lot(g)
	var b: Building = g.building_of(l)
	var h: HBoxContainer = Kit.hbox(12)
	var tile: PanelContainer = PanelContainer.new()
	tile.add_theme_stylebox_override("panel", Kit.flat(Kit.BRASS_LIGHT, 12, Color(0, 0, 0, 0), 0, 4.0))
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(Icon.make(Icon.kind_vignette(l.kind), Kit.INK, 58.0))
	h.add_child(tile)
	var v: VBoxContainer = Kit.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var t: Label = Kit.label(l.title(), "H2", true)
	var s: Label = Kit.label("%s, %s" % [b.name, String(Catalog.district(b.district)["name"])], "Caption", true)
	if dark:
		t.add_theme_color_override("font_color", Kit.CREAM)
		s.add_theme_color_override("font_color", Kit.MIST)
	v.add_child(t)
	v.add_child(s)
	h.add_child(v)
	return h


## Carte de la vente en cours : le bien, la mise à prix, le jour, un seul bouton.
static func card(hud: Hud, g: Game) -> PanelContainer:
	var a: Dictionary = g.auction
	var st: String = Auctions.stage(g)
	var left: int = g.auction_days_left()
	var c: PanelContainer = PanelContainer.new()
	c.add_theme_stylebox_override("panel", Kit.flat(Kit.INK, 18, Kit.BRASS, 2, 13.0))
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var v: VBoxContainer = Kit.vbox(9)
	c.add_child(v)
	var top: HBoxContainer = Kit.hbox(8)
	top.add_child(Icon.make("gavel", Kit.BRASS, 20.0))
	var k: Label = Kit.label("VENTE AUX ENCHÈRES", "Brass")
	k.add_theme_color_override("font_color", Kit.BRASS)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.clip_text = true
	top.add_child(k)
	v.add_child(top)
	v.add_child(_lot_head(g, true))
	if st == "annonce":
		v.add_child(Kit.stats_row([["Mise à prix", Kit.short_money(int(a["start"]))], ["Jour de la vente", Auctions.day_label(g, left).capitalize() if left <= 0 else "Dans %d j" % left]], true))
	elif Auctions.won(g):
		v.add_child(Kit.stats_row([["Gagné pour", Kit.short_money(int(a["bid"]))], ["À payer sous", "%d j" % left]], true))
	var text: String = "Participer"
	if Auctions.won(g):
		text = "Payer et signer"
	elif st == "vente":
		text = "Revenir dans la salle"
	elif st == "adjuge":
		text = "Voir le résultat"
	elif bool(a.get("attend", false)):
		text = "Continuer ma participation"
	v.add_child(Kit.button(text, "Accent", func() -> void:
		if st != "annonce":
			hud.open_hall()
			return
		Auctions.attend(g, true)
		hud.open_page("auction", -1, {})
		hud.set_sheet_expanded(true)))
	return c


## Hors vente : une ligne discrète vers la page.
static func link(hud: Hud, g: Game) -> Button:
	var b: Button = Kit.button("", "Row", func() -> void: hud.open_page("auctions", -1, {}))
	b.custom_minimum_size = Vector2(0, 54)
	b.tooltip_text = "Ventes aux enchères"
	var h: HBoxContainer = Kit.hbox(10)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(Icon.make("gavel", WINE, 22.0))
	var t: Label = Kit.label("Ventes aux enchères", "H2")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	h.add_child(t)
	h.add_child(Kit.label(_next_label(g) + "  ›", "Caption"))
	b.add_child(h)
	return b


static func _next_label(g: Game) -> String:
	return "prochaine dans %d j" % maxi(1, g.next_auction_day - g.day)


# ---- Page « Ventes aux enchères » -----------------------------------------------------------------------

static func page(hud: Hud, g: Game, body: VBoxContainer) -> Dictionary:
	if not g.auction.is_empty():
		Auctions._migrate(g)
	if not g.auction.is_empty():
		body.add_child(card(hud, g))
	else:
		body.add_child(PagesFirms.framed("res://assets/auction/salle.webp", 170.0))
		body.add_child(_soft("Pas de vente en ce moment. La prochaine est annoncée dans %s environ, une pastille rouge apparaîtra sur la carte." % Catalog.days(maxi(1, g.next_auction_day - g.day))))
	body.add_child(Kit.section("Comment ça marche"))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(12)
	c.add_child(v)
	for r: Array in [["eye", "1. Je découvre le bien", "Son prix de départ est bas, souvent la moitié de sa valeur."],
			["limit", "2. Je fixe mon maximum", "Le prix à ne pas dépasser. Le jeu vous conseille."],
			["gavel", "3. J'enchéris dans la salle", "Le dernier qui enchérit gagne. Vous ne payez que si vous gagnez."]]:
		var h: HBoxContainer = Kit.hbox(12)
		var disc: PanelContainer = PanelContainer.new()
		disc.add_theme_stylebox_override("panel", Kit.flat(WINE, 21, Color(0, 0, 0, 0), 0, 10.0))
		disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		disc.add_child(Icon.make(String(r[0]), Color("F2C46B"), 22.0))
		h.add_child(disc)
		var t: VBoxContainer = Kit.vbox(0)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(Kit.label(String(r[1]), "H2", true))
		t.add_child(_soft(String(r[2])))
		h.add_child(t)
		v.add_child(h)
	body.add_child(c)
	body.add_child(Kit.section("Ventes passées"))
	if g.auction_log.is_empty():
		body.add_child(_soft("Aucune pour l'instant."))
	for e: Dictionary in g.auction_log.slice(0, 6):
		body.add_child(_past(g, e))
	return {"title": "Ventes aux enchères", "sub": "Acheter souvent sous la valeur", "live": true}


static func _past(g: Game, e: Dictionary) -> PanelContainer:
	var who: int = int(e["who"])
	var c: PanelContainer = Kit.card("Tile")
	var h: HBoxContainer = Kit.hbox(10)
	c.add_child(h)
	if who > 0 and who <= Catalog.RIVALS.size():
		h.add_child(PagesButler.portrait(String(Catalog.RIVALS[who - 1]["id"]), 44.0))
	else:
		h.add_child(Icon.make("gavel", Kit.GREEN if who == 0 else Kit.SLATE_SOFT, 32.0))
	var v: VBoxContainer = Kit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t: Label = Kit.label(String(e["name"]), "Small")
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(t)
	v.add_child(Kit.label("%s, %s" % ["Gagné par vous" if who == 0 else ("Sans acheteur" if who < 0 else String(Catalog.RIVALS[who - 1]["name"])), "aujourd'hui" if g.day <= int(e["day"]) else "il y a " + Catalog.days(g.day - int(e["day"]))], "Caption", true))
	h.add_child(v)
	if who >= 0:
		var p: VBoxContainer = Kit.vbox(0)
		var n: Label = Kit.label(Kit.short_money(int(e["price"])), "H2")
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		p.add_child(n)
		var s: Label = Kit.label("valeur " + Kit.short_money(int(e["value"])), "Caption")
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		p.add_child(s)
		h.add_child(p)
	return c


# ---- Participer, en trois étapes ------------------------------------------------------------------------

static func sale(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	if not g.auction.is_empty():
		Auctions._migrate(g)
	if Auctions.stage(g) != "annonce":
		return page(hud, g, body)
	var l: Lot = Auctions.lot(g)
	var step: int = int(state.get("step", 3 if g.auction.has("max") else 1))
	body.add_child(_stepper(hud, state, step))
	match step:
		1:
			_discover(hud, g, state, body)
		2:
			_choose_max(hud, g, state, body)
		_:
			_ready_to_bid(hud, g, state, body)
	return {"title": "Vente aux enchères", "sub": "%s, vente %s" % [l.title(), Auctions.day_label(g, g.auction_days_left())], "live": true, "building": l.building}


static func _to(hud: Hud, state: Dictionary, step: int) -> void:
	state["step"] = step
	hud.rerender()
	hud._scroll.scroll_vertical = 0


static func _stepper(hud: Hud, state: Dictionary, step: int) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(4)
	for i: int in 3:
		var n: int = i + 1
		var b: Button = Button.new()
		b.theme_type_variation = "Ghost"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = n > step
		b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		b.draw.connect(func() -> void:
			var c: Vector2 = Vector2(b.size.x * 0.5, 17.0)
			if n > 1:
				b.draw_line(Vector2(-4.0, 17.0), Vector2(c.x - 18.0, 17.0), WINE if n <= step else Kit.LINE, 2.0)
			if n < 3:
				b.draw_line(Vector2(c.x + 18.0, 17.0), Vector2(b.size.x, 17.0), WINE if n < step else Kit.LINE, 2.0)
			b.draw_circle(c, 14.0, WINE if n <= step else Kit.CREAM_DEEP, true, -1.0, true)
			var f: Font = Kit.bold_font()
			b.draw_string(f, Vector2(c.x - 15.0, 22.5), str(n), HORIZONTAL_ALIGNMENT_CENTER, 30.0, 15, Color.WHITE if n <= step else Kit.SLATE_SOFT)
			b.draw_string(f if n == step else Kit.base_font(), Vector2(0.0, 50.0), STEPS[i], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 12, Kit.INK if n <= step else Kit.SLATE_SOFT))
		b.pressed.connect(func() -> void: _to(hud, state, n))
		h.add_child(b)
	return h


static func _discover(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var a: Dictionary = g.auction
	var l: Lot = Auctions.lot(g)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(_lot_head(g, false))
	v.add_child(Kit.stats_row([["Mise à prix", Kit.short_money(int(a["start"])), Kit.GREEN], ["Valeur vérifiée" if bool(a["visited"]) else "Valeur estimée", Kit.short_money(g.value_of(l)) if bool(a["visited"]) else _estimate(g)]]))
	var rent: int = g.est_month_rent(l)
	if rent > 0:
		v.add_child(Kit.kv("Loyer possible", "%s / mois" % Catalog.money(rent)))
	body.add_child(c)
	if bool(a["visited"]):
		var s: Array = Auctions.secret(String(a["secret"]))
		body.add_child(_soft("Visite faite. " + String(s[1]), Kit.RED if String(s[2]) == "bad" else Kit.GREEN))
		body.add_child(_rivals(a["ins"] as Array))
	body.add_child(Kit.button("Étape 2 : fixer mon maximum", "Accent", func() -> void:
		Auctions.attend(g, true)
		_to(hud, state, 2)))
	if not bool(a["visited"]):
		body.add_child(Kit.button("Visiter d'abord · %s" % Catalog.money(Auctions.VISIT_COST), "", func() -> void:
			hud.pages._err(Auctions.visit(g))
			hud.rerender()))
		body.add_child(_soft("Facultatif. La visite révèle la vraie valeur, les défauts cachés et vos adversaires. Elle aide beaucoup à gagner."))
	body.add_child(Kit.button("Comment marche une vente ?", "Ghost", func() -> void: hud.open_page("auctions", -1, {})))


## Les adversaires croisés pendant la visite, en portraits.
static func _rivals(ins: Array) -> Control:
	if ins.is_empty():
		return _soft("Personne d'autre à la visite : c'est bon signe.")
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label("ILS SERONT DANS LA SALLE", "Brass"))
	var h: HBoxContainer = Kit.hbox(8)
	for i: Variant in ins:
		var one: VBoxContainer = Kit.vbox(3)
		one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var p: Control = PagesButler.portrait(String(Catalog.RIVALS[int(i)]["id"]), 64.0)
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		one.add_child(p)
		var n: Label = Kit.label(String(Catalog.RIVALS[int(i)]["lead"]), "Caption", true)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		one.add_child(n)
		h.add_child(one)
	v.add_child(h)
	return c


static func _choose_max(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var a: Dictionary = g.auction
	var most: int = Auctions.limit(g)
	if most <= 0:
		body.add_child(_lot_head(g, false))
		body.add_child(_soft("Cette vente est trop chère pour vous : ni votre trésorerie ni la banque ne suivent à %s." % Catalog.money(int(a["start"])), Kit.RED))
		body.add_child(_soft("Vendez un bien ou attendez quelques loyers. Il y a une vente tous les deux mois environ."))
		body.add_child(Kit.button("Voir les biens à vendre", "Primary", func() -> void:
			Auctions.attend(g, false)
			hud._stack.clear()
			hud.open_page("market", -1)))
		return
	var ref: int = Auctions.worth_guess(g)
	var tip: int = Auctions.suggest(g)
	var lo: int = int(a["start"])
	var top: int = maxi(lo + int(a["step"]), mini(most, int(float(ref) * 1.25 / 1000.0) * 1000))
	state["max"] = clampi(int(state.get("max", Auctions.my_max(g))), lo, top)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	var k: Label = Kit.label("JE N'IRAI PAS PLUS HAUT QUE", "Brass")
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(k)
	var big: Label = Kit.label("", "Big")
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 34)
	v.add_child(big)
	var mood: Label = Kit.label("", "H2", true)
	mood.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mood.add_theme_font_size_override("font_size", 14)
	var fund: Label = _soft("")
	fund.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var show: Callable = func(x: float) -> void:
		var m: int = int(x)
		state["max"] = m
		big.text = Catalog.money(m)
		var gap: int = ref - m
		if absi(gap) < int(float(ref) * 0.015):
			mood.text = "Environ la valeur du bien"
			mood.add_theme_color_override("font_color", Kit.BRASS_DARK)
		else:
			mood.text = "%s %s de la valeur" % [Kit.short_money(absi(gap)), "en dessous" if gap > 0 else "au-dessus"]
			mood.add_theme_color_override("font_color", Kit.GREEN if gap > 0 else Kit.RED)
		var d: float = Auctions.can_pay(g, m)
		if d >= 0.0:
			var q: Dictionary = g.quote(Auctions.lot(g), m, d, 25)
			fund.text = "Si vous gagnez à ce prix : %s à verser%s." % [Kit.short_money(int(q["need"])), (", puis %s par mois" % Catalog.money(int(q["monthly"]))) if int(q["monthly"]) > 0 else ""]
	var sl: HSlider = hud.pages._slider(float(lo), float(top), 1000.0, float(state["max"]), show)
	v.add_child(sl)
	var ends: HBoxContainer = Kit.hbox(4)
	ends.add_child(Kit.label("Départ %s" % Kit.short_money(lo), "Caption"))
	ends.add_child(Kit.spacer())
	ends.add_child(Kit.label(("Vos moyens %s" if top == most else "%s") % Kit.short_money(top), "Caption"))
	v.add_child(ends)
	v.add_child(mood)
	v.add_child(fund)
	show.call(float(state["max"]))
	body.add_child(c)
	body.add_child(Kit.button("Étape 3 : valider ce maximum", "Accent", func() -> void:
		Auctions.set_max(g, int(state["max"]))
		_to(hud, state, 3)))
	var why: String = "la valeur vérifiée. Au-delà, laissez le bien aux autres" if bool(a["visited"]) else "5 % sous l'estimation, car le bien n'a pas été visité"
	if tip == most:
		why = "c'est tout ce que vous pouvez payer"
	body.add_child(_soft("Conseil : %s, %s." % [Catalog.money(tip), why]))
	body.add_child(Kit.button("Suivre le conseil", "", func() -> void: sl.value = float(tip)))


static func _ready_to_bid(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var left: int = g.auction_days_left()
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(9)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(10)
	var t: Label = Kit.label("Vous êtes inscrit", "H2")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(Kit.chip("C'est aujourd'hui" if left <= 0 else "Vente dans %d j" % left, Kit.GREEN if left <= 0 else WINE))
	v.add_child(h)
	v.add_child(Kit.stats_row([["Mise à prix", Kit.short_money(int(g.auction["start"]))], ["Mon maximum", Kit.short_money(Auctions.my_max(g)), Kit.GREEN]]))
	body.add_child(c)
	body.add_child(Kit.button("Entrer dans la salle" if left <= 0 else "Aller au jour de la vente", "Accent", hud.go_to_sale))
	body.add_child(_soft("Dans la salle, le temps s'arrête : prenez le vôtre." if left <= 0 else "Les %d jours passent d'un coup, vos loyers tombent comme d'habitude. Sinon continuez à jouer : on vous appellera." % left if left > 1 else "Demain, on vous appellera. Ou allez-y tout de suite."))
	body.add_child(Kit.button("Ne plus participer", "Ghost", func() -> void:
		Auctions.attend(g, false)
		g.auction.erase("max")
		state.erase("step")
		hud.toast("Inscription annulée. La vente aura lieu sans vous.", "info")
		hud.back()))
