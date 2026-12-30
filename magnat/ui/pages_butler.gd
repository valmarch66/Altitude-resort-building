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


static func portrait(id: String, side: float) -> Control:
	var path: String = "res://assets/people/%s.webp" % id
	if not ResourceLoader.exists(path):
		return PagesTeam.initials(id, side)
	var t: TextureRect = TextureRect.new()
	t.texture = load(path) as Texture2D
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame: Panel = Panel.new()
	frame.custom_minimum_size = Vector2(side, side)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", Kit.flat(Color.WHITE, 16, Color(0, 0, 0, 0), 0, 0.0))
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(t)
	return frame


static func _pro(p: Dictionary, g: Game) -> int:
	return int(p["xp"]) + (Butler.years(g) if _is_on(g) and String(g.butler["who"]) == String(p["id"]) else 0)


## Points forts chiffrés, en clair.
static func _powers(p: Dictionary) -> String:
	var out: Array[String] = []
	if float(p["fill"]) > 0.0:
		out.append("+%d %% de remplissage" % roundi(float(p["fill"]) * 100.0))
	if float(p["works"]) > 0.0:
		out.append("travaux -%d %%" % roundi(float(p["works"]) * 100.0))
	if float(p["loan"]) > 0.0:
		out.append("frais de prêt -%d %%" % roundi(float(p["loan"]) * 100.0))
	out.append("%d tournée%s par mois" % [int(p["rounds"]), "s" if int(p["rounds"]) > 1 else ""])
	return ", ".join(PackedStringArray(out))


## Fiche d'une personne : portrait, âge, expérience, salaire, points forts et effet estimé sur vos biens.
static func _person(hud: Hud, g: Game, p: Dictionary, open: bool, state: Dictionary) -> PanelContainer:
	var id: String = String(p["id"])
	var here: bool = _is_on(g) and String(g.butler["who"]) == id
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(7)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(12)
	v.add_child(h)
	h.add_child(portrait(id, 116.0 if open else 92.0))
	var t: VBoxContainer = Kit.vbox(2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	t.add_child(Kit.label(String(p["name"]), "H2"))
	t.add_child(_note("%d ans · %d ans d'expérience" % [int(p["age"]) + (Butler.years(g) if here else 0), _pro(p, g)]))
	t.add_child(_note(String(p["job"])))
	var chip: HBoxContainer = Kit.hbox(0)
	chip.add_child(Kit.chip("À votre service" if here else String(p["talent"]), Kit.GREEN if here else Kit.BRASS_DARK))
	t.add_child(chip)
	v.add_child(Kit.kv("Salaire", "%s / mois + %s des loyers" % [Catalog.money(int(p["wage"])), Catalog.pct(float(p["fee"]), 1)]))
	v.add_child(_note(_powers(p)))
	if not open:
		v.add_child(Kit.button("Voir sa fiche", "", func() -> void:
			state["who"] = id
			hud.rerender()))
		return c
	v.add_child(Kit.label(String(p["bio"]), "Body", true))
	var f: Dictionary = Butler.forecast(g, p)
	if int(f["rent"]) > 0:
		v.add_child(Kit.kv("Vos loyers aujourd'hui", Catalog.money(int(f["rent"])) + " / mois"))
		v.add_child(Kit.kv("Loyers en plus grâce au remplissage", "+" + Catalog.money(int(f["gain"])), Kit.GREEN))
		v.add_child(Kit.kv("Salaire et part des loyers", Catalog.neg(int(f["cut"]) + int(p["wage"]))))
		v.add_child(Kit.kv("Coût net par mois" if int(f["net"]) < 0 else "Gain net par mois", Catalog.money(absi(int(f["net"]))), Kit.RED if int(f["net"]) < 0 else Kit.GREEN, true))
		v.add_child(_note("Hors temps gagné, travaux moins chers et biens reloués sans attendre."))
	if not here:
		v.add_child(Kit.button("Engager %s" % String(p["name"]).get_slice(" ", 0), "Primary", func() -> void:
			Butler.hire(g, true, id)
			state.erase("who")
			state.erase("pick")
			hud.toast("%s gère vos locations." % String(p["name"]), "good")
			hud.rerender()))
	return c


static func card(hud: Hud, g: Game) -> PanelContainer:
	var on: bool = _is_on(g)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(12)
	v.add_child(h)
	var todo: String = todo_text(g)
	if on:
		var p: Dictionary = Butler.current(g)
		h.add_child(portrait(String(p["id"]), 76.0))
		var t: VBoxContainer = Kit.vbox(2)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		t.add_child(Kit.label(String(p["name"]), "H2"))
		var log: Array = g.butler["log"]
		t.add_child(_note(String((log[0] as Dictionary)["text"]) if not log.is_empty() else "Tout est à jour."))
		v.add_child(Kit.button("Consignes et journal", "", func() -> void: hud.open_page("butler", -1, {})))
	else:
		var t2: VBoxContainer = Kit.vbox(4)
		t2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t2)
		t2.add_child(Kit.label("Choisissez votre gestionnaire", "H2"))
		t2.add_child(_note("Il loue vos biens libres, met les loyers à jour, entretient et renégocie vos prêts."))
		if todo != "":
			t2.add_child(_note("À faire en ce moment : %s." % todo, Kit.BRASS_DARK))
		var faces: HBoxContainer = Kit.hbox(6)
		for q: Dictionary in Butler.PEOPLE:
			faces.add_child(portrait(String(q["id"]), 48.0))
		v.add_child(faces)
		v.add_child(Kit.button("Rencontrer les candidats", "Primary", func() -> void: hud.open_page("butler", -1, {})))
	return c


static func page(hud: Hud, g: Game, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var on: bool = _is_on(g)
	var todo: String = todo_text(g)
	if not on or bool(state.get("pick", false)):
		body.add_child(_note("Six personnes de la vallée postulent. Chaque profil change vraiment vos loyers, vos travaux et vos frais. Vous pourrez en changer quand vous voulez."))
		for p: Dictionary in Butler.PEOPLE:
			body.add_child(_person(hud, g, p, String(state.get("who", "")) == String(p["id"]), state))
		if on:
			body.add_child(Kit.button("Garder %s" % String(Butler.current(g)["name"]), "", func() -> void:
				state.erase("pick")
				hud.rerender()))
		return {"title": "Gestionnaire de location", "sub": "Six candidats", "live": true}
	body.add_child(PagesTeam.account(g, Team.RENTAL))
	body.add_child(_person(hud, g, Butler.current(g), true, state))
	var acts: HBoxContainer = Kit.hbox(8)
	var change: Button = Kit.button("Changer de personne", "", func() -> void:
		state["pick"] = true
		hud.rerender())
	change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acts.add_child(change)
	var stop: Button = Kit.button("Reprendre la main", "Ghost", func() -> void:
		Butler.hire(g, false)
		hud.rerender())
	acts.add_child(stop)
	body.add_child(acts)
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
	return {"title": "Gestionnaire de location", "sub": "%d bien%s confié%s" % [_count(g), "s" if _count(g) > 1 else "", "s" if _count(g) > 1 else ""] if on else "Pas encore en service", "live": true}


static func _count(g: Game) -> int:
	var n: int = 0
	for l: Lot in g.my_lots():
		if Butler.handles(g, l):
			n += 1
	return n
