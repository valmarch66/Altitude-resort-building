class_name PagesDomaines
extends RefCounted
## Grands domaines (sim/holdings.gd) : un catalogue en images, puis une fiche courte par domaine.


static func _risk(it: Dictionary) -> String:
	var s: float = float(it["sigma"])
	return "calme" if s < 0.06 else ("modéré" if s < 0.11 else "vif")


static func list(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> void:
	var h: Holdings = g.markets.holdings
	# Offre reçue : une décision, tout de suite.
	if not h.offer.is_empty():
		var oid: String = String(h.offer["id"])
		var oc: PanelContainer = Kit.card("Ink")
		var ov: VBoxContainer = Kit.vbox(6)
		oc.add_child(ov)
		var ok: Label = Kit.label("OFFRE D'ACHAT · CE MOIS-CI", "Caption")
		ok.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
		ov.add_child(ok)
		var ot: Label = Kit.label(String(Holdings.item(oid)["name"]), "H2")
		ot.add_theme_color_override("font_color", Kit.CREAM)
		ov.add_child(ot)
		var sp: Dictionary = h.sale_preview(oid, 1.0, int(h.offer["price"]))
		ov.add_child(Kit.stats_row([["Au-dessus du prix", "+" + Catalog.pct(float(int(h.offer["price"])) / float(h.price(oid)) - 1.0)], ["Net pour vous", Kit.short_money(int(sp["net"]))]], true))
		ov.add_child(Kit.button("Accepter", "Accent", func() -> void:
			hud.pages._err(h.accept(g))
			hud.rerender()))
		body.add_child(oc)
	if not h.mine.is_empty():
		body.add_child(Kit.section("Vos domaines"))
		for id: String in h.mine:
			body.add_child(_card(hud, g, Holdings.item(id)))
		if h.network() > 0.0:
			body.add_child(PagesInvest._note("Effet de réseau : +%s de revenus sur tous vos domaines." % Catalog.pct(h.network())))
	if not h.deal.is_empty() and h.share(String(h.deal["id"])) < 0.999:
		body.add_child(Kit.section("Affaire du mois"))
		body.add_child(_card(hud, g, Holdings.item(String(h.deal["id"]))))
	body.add_child(Kit.section("À acquérir"))
	var fam: String = String(state.get("dom", "Hôtels"))
	var opts: Array = []
	for f: String in Holdings.FAMILIES:
		opts.append([f, f])
	for r: int in 2:
		body.add_child(hud.pages._seg(opts.slice(r * 3, r * 3 + 3), fam, func(k: Variant) -> void:
			state["dom"] = String(k)
			hud.rerender()))
	body.add_child(PagesInvest._note(String(Holdings.NOTES[fam])))
	for it: Dictionary in Holdings.ITEMS:
		if String(it["fam"]) == fam and not h.mine.has(String(it["id"])):
			body.add_child(_card(hud, g, it))


## Grande image, nom, prix et rendement : rien d'autre.
static func _card(hud: Hud, g: Game, it: Dictionary) -> Button:
	var h: Holdings = g.markets.holdings
	var id: String = String(it["id"])
	var own: float = h.share(id)
	var b: Button = Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 148)
	b.set_meta("estate", id)
	for st: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var line: String = "%s · %s par an · %s" % [Kit.short_money(h.asked(id)), Catalog.pct(h.month_gross(id) * 12.0 / float(h.asked(id)), 1), _risk(it)]
	if own > 0.0:
		line = "%s à vous · %s par mois" % [Catalog.pct(own), Catalog.money(h.month_net(g, id, true))]
	var eye: String = String(it["where"])
	if String(h.deal.get("id", "")) == id:
		eye += " · -%s ce mois-ci" % Catalog.pct(float(h.deal["off"]))
	var pc: Control = Kit.postcard("dom/" + id, eye, String(it["name"]), line, 148.0, "Title")
	b.add_child(pc)
	pc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.pressed.connect(func() -> void: hud.open_page("estate", -1, {"id": id}))
	return b


static func sheet(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var h: Holdings = g.markets.holdings
	var id: String = String(state["id"])
	var it: Dictionary = Holdings.item(id)
	var own: float = h.share(id)
	body.add_child(Kit.postcard("dom/" + id, String(it["where"]), Kit.short_money(h.asked(id)), "", 210.0))
	body.add_child(PagesInvest._note(String(it["blurb"]), Kit.INK))
	body.add_child(Kit.stats_row([["Revenu par an", Catalog.pct(h.month_gross(id) * 12.0 / float(h.asked(id)), 1)], ["Valeur", "+%s / an" % Catalog.pct(float(it["grow"]), 1)], ["Rythme", _risk(it).capitalize()]]))
	if own > 0.0:
		_owned(hud, g, id, state, body)
	if own < 0.999:
		_buy(hud, g, id, state, body)
	body.add_child(PagesInvest._note("Revenus imposés à 30 %. Frais de notaire et de conseil : 2,5 %."))
	return {"title": String(it["name"]), "sub": "%s disponibles" % Catalog.money(maxi(0, g.cash)), "live": true}


static func _owned(hud: Hud, g: Game, id: String, state: Dictionary, body: VBoxContainer) -> void:
	var h: Holdings = g.markets.holdings
	var m: Dictionary = h.mine[id]
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.kv("Votre part", "%s · %s" % [Catalog.pct(float(m["share"])), Catalog.money(h.value_of(id))], Kit.INK, true))
	var net: int = h.month_net(g, id, true)
	v.add_child(Kit.kv("Revenu net du mois", Catalog.money(net), Kit.GREEN if net >= 0 else Kit.RED))
	if int(m["mult_left"]) > 0:
		v.add_child(PagesInvest._note("%s pendant encore %d mois." % ["Recettes exceptionnelles" if float(m["mult"]) > 1.0 else "Recettes en baisse", int(m["mult_left"])], Kit.GREEN if float(m["mult"]) > 1.0 else Kit.RED))
	if int(m["debt"]) > 0:
		v.add_child(Kit.kv("Prêt en cours", Catalog.money(int(m["debt"]))))
		if g.cash >= int(m["debt"]):
			v.add_child(Kit.button("Solder le prêt", "Ghost", func() -> void:
				hud.pages._err(h.repay(g, id))
				hud.rerender()))
	if float(m["share"]) < 0.999:
		v.add_child(hud.pages._seg([["cash", "Encaisser"], ["grow", "Réinvestir"]], String(m["mode"]), func(k: Variant) -> void:
			h.set_mode(id, String(k))
			hud.rerender()))
	body.add_child(c)
	# Le joueur décide à partir de la moitié du capital.
	var w: PanelContainer = Kit.card()
	var wv: VBoxContainer = Kit.vbox(6)
	w.add_child(wv)
	wv.add_child(Kit.kv("Standing", Holdings.GRADES[h.grade(id)], Kit.INK, true))
	if int(m["works"]) > 0:
		wv.add_child(Kit.progress(1.0 - float(int(m["works"])) / float(Holdings.WORKS_MONTHS), Kit.BRASS))
		wv.add_child(PagesInvest._note("Travaux : encore %d mois." % int(m["works"])))
	elif h.grade(id) >= Holdings.GRADES.size() - 1:
		wv.add_child(PagesInvest._note("Le domaine est au sommet de son art."))
	elif not h.controls(id):
		wv.add_child(PagesInvest._note("À partir de la moitié du capital, c'est vous qui décidez des travaux."))
	else:
		wv.add_child(PagesInvest._note("Valeur +%s, revenus en hausse. Quatre mois de travaux." % Catalog.pct(Holdings.GRADE_VALUE)))
		var go: Button = Kit.button("Monter en gamme · %s" % Kit.short_money(h.works_cost(id)), "Primary", func() -> void:
			hud.pages._err(h.improve(g, id))
			hud.rerender())
		go.disabled = h.works_cost(id) > g.cash
		wv.add_child(go)
	body.add_child(w)
	var s: PanelContainer = Kit.card()
	var sv: VBoxContainer = Kit.vbox(6)
	s.add_child(sv)
	sv.add_child(Kit.label("Revendre", "H2"))
	var fr: float = float(state.get("sell", 1.0))
	sv.add_child(hud.pages._seg([[0.5, "La moitié"], [1.0, "Tout"]], fr, func(k2: Variant) -> void:
		state["sell"] = float(k2)
		hud.rerender()))
	var sp: Dictionary = h.sale_preview(id, fr)
	sv.add_child(Kit.kv("Gain · impôt", "%s · %s" % [PagesInvest._plus(int(sp["gain"])), Catalog.neg(int(sp["tax"]))]))
	sv.add_child(Kit.button("Vendre · %s nets" % Kit.short_money(int(sp["net"])), "Accent", func() -> void:
		hud.pages._err(h.sell(g, id, fr))
		hud.rerender()))
	body.add_child(s)


static func _buy(hud: Hud, g: Game, id: String, state: Dictionary, body: VBoxContainer) -> void:
	var h: Holdings = g.markets.holdings
	var left: float = 1.0 - h.share(id)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label("Votre part" if left > 0.999 else "Renforcer votre part", "H2"))
	var opts: Array = []
	for f: float in Holdings.FRACTIONS:
		if f < left - 0.001:
			opts.append([f, Catalog.pct(f)])
	opts.append([1.0, "Tout" if left > 0.999 else "Le reste"])
	# Par défaut, la plus grande part que la trésorerie permet.
	var pick: float = float(state.get("frac", 0.0))
	var bank: bool = bool(state.get("bank", false))
	if pick <= 0.0:
		pick = float(opts[0][0])
		for o: Array in opts:
			if int(h.quote(id, float(o[0]), false)["down"]) <= g.cash:
				pick = float(o[0])
	v.add_child(hud.pages._seg(opts, pick, func(k: Variant) -> void:
		state["frac"] = float(k)
		hud.rerender()))
	var can_bank: bool = int(h.quote(id, pick, true)["loan"]) > 0
	bank = bank and can_bank
	v.add_child(hud.pages._seg([[false, "Comptant"], [true, "Avec la banque"]], bank, func(k2: Variant) -> void:
		state["bank"] = bool(k2)
		hud.rerender(), [] if can_bank else [true]))
	var q: Dictionary = h.quote(id, pick, bank)
	var month: int = int((h.month_gross(id) * float(q["share"]) - float(int(q["loan"])) * Holdings.rate(g) / 1200.0) * (1.0 - Catalog.FLAT_TAX))
	if bank:
		v.add_child(Kit.kv("Prêt à %s" % Catalog.pct(Holdings.rate(g) / 100.0, 1), Catalog.money(int(q["loan"]))))
	v.add_child(Kit.kv("Vous rapporte", "%s / mois" % Catalog.money(month), Kit.GREEN if month >= 0 else Kit.RED, true))
	var b: Button = Kit.button("Acquérir · %s" % Kit.short_money(int(q["down"])), "Accent", func() -> void:
		var err: String = h.buy(g, id, pick, bank)
		hud.pages._err(err)
		if err == "":
			state.erase("frac")
		hud.rerender())
	b.disabled = int(q["down"]) > g.cash
	v.add_child(b)
	if b.disabled:
		v.add_child(PagesInvest._note("Il vous manque %s." % Catalog.money(int(q["down"]) - g.cash)))
	body.add_child(c)
