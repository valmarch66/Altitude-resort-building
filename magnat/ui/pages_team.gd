class_name PagesTeam
extends RefCounted
## « Mon équipe » (sim/team.gd) : bandeau des six postes (Mon patrimoine, Mes biens), vue d'ensemble et choix des candidats.

const TINTS: Array[Color] = [Color("1F3B63"), Color("7A5C2E"), Color("3E6E5A"), Color("8A4B3A"), Color("55507A"), Color("4E6478")]
const FACE: float = 48.0


static func _note(text: String, col: Color = Kit.SLATE_SOFT) -> Label:
	var l: Label = Kit.label(text, "Caption", true)
	l.add_theme_color_override("font_color", col)
	return l


static func _first(p: Dictionary) -> String:
	return String(p["name"]).get_slice(" ", 0)


static func _index(post_id: String) -> int:
	for i: int in Team.POSTS.size():
		if String(Team.POSTS[i]["id"]) == post_id:
			return i
	return 0


static func open_post(hud: Hud, i: int) -> void:
	if i == 0:
		hud.open_page("butler", -1, {})
	else:
		hud.open_page("team_post", i, {})


## Portrait de secours : initiales sur fond uni, quand l'image manque.
static func initials(id: String, side: float) -> Control:
	var full: String = String(Team.person(id).get("name", id))
	var text: String = ""
	for part: String in full.split(" ", false):
		text += part.left(1).to_upper()
	var frame: Panel = Panel.new()
	frame.custom_minimum_size = Vector2(side, side)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", Kit.flat(TINTS[absi(id.hash()) % TINTS.size()], int(minf(16.0, side * 0.3)), Color(0, 0, 0, 0), 0, 0.0))
	var l: Label = Kit.label(text.left(2), "H2")
	l.add_theme_font_size_override("font_size", int(side * 0.38))
	l.add_theme_color_override("font_color", Kit.CREAM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(l)
	return frame


## Place libre : un cadre clair et un « + ».
static func _vacant(side: float) -> Control:
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(side, side)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, c.size).grow(-1.0)
		c.draw_style_box(Kit.flat(Kit.CREAM, 14, Kit.BRASS, 2, 0.0), r)
		var m: Vector2 = r.get_center()
		var a: float = side * 0.16
		c.draw_line(m - Vector2(a, 0), m + Vector2(a, 0), Kit.BRASS_DARK, 2.5, true)
		c.draw_line(m - Vector2(0, a), m + Vector2(0, a), Kit.BRASS_DARK, 2.5, true))
	return c


static func summary(g: Game) -> String:
	var n: int = g.team.count(g)
	if n == 0:
		return "Six postes libres. Ces personnes font baisser vos dépenses."
	var saved: int = 0
	var last: int = 0
	for p: Dictionary in Team.POSTS:
		var l: Dictionary = g.team.ledger(g, String(p["id"]))
		saved += int(l["month"])
		last += int(l["last"])
	if last > saved:
		return "%d personne%s, %s économisés le mois dernier." % [n, "s" if n > 1 else "", Catalog.money(last)]
	return "%d personne%s, %s économisés ce mois." % [n, "s" if n > 1 else "", Catalog.money(saved)]


## Bandeau des six postes : un visage ou un « + », un toucher ouvre le poste.
static func faces(hud: Hud, g: Game) -> PanelContainer:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	var top: HBoxContainer = Kit.hbox(8)
	v.add_child(top)
	var tv: VBoxContainer = Kit.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	tv.add_child(Kit.label("Mon équipe", "H2"))
	tv.add_child(_note(summary(g)))
	var all: Button = Kit.button("Voir", "", func() -> void: hud.open_page("team", -1, {}))
	all.custom_minimum_size = Vector2(64, 44)
	all.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	all.set_meta("team", "all")
	top.add_child(all)
	var row: HBoxContainer = Kit.hbox(2)
	v.add_child(row)
	for i: int in Team.POSTS.size():
		var post: Dictionary = Team.POSTS[i]
		var p: Dictionary = g.team.holder(g, String(post["id"]))
		var b: Button = Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, FACE + 22.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("post", String(post["id"]))
		var bv: VBoxContainer = Kit.vbox(3)
		bv.set_anchors_preset(Control.PRESET_FULL_RECT)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pic: Control = _vacant(FACE) if p.is_empty() else PagesButler.portrait(String(p["id"]), FACE)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bv.add_child(pic)
		var l: Label = Kit.label(String(post["short"]), "Caption")
		l.add_theme_font_size_override("font_size", 11)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		bv.add_child(l)
		b.add_child(bv)
		var idx: int = i
		b.pressed.connect(func() -> void: open_post(hud, idx))
		row.add_child(b)
	return c


## Entrée de l'onglet Mes biens.
static func entry(hud: Hud, g: Game) -> PanelContainer:
	return faces(hud, g)


## Phrase des comptes : ce que la personne coûte et ce qu'elle a fait économiser.
static func account(g: Game, post_id: String) -> PanelContainer:
	var l: Dictionary = g.team.ledger(g, post_id)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(6)
	c.add_child(v)
	v.add_child(Kit.label(sentence(g, post_id), "Body", true))
	var total: int = int(l["total"])
	var paid: int = int(l["paid"])
	if paid > 0 or total > 0:
		var net: int = total - paid
		v.add_child(Kit.kv("Bilan depuis l'embauche", ("+" if net >= 0 else "") + Catalog.money(net), Kit.GREEN if net >= 0 else Kit.RED, true))
	if post_id != Team.RENTAL and g.team.grip(g, post_id) < 0.999:
		v.add_child(_note("Prend ses marques : %s de son efficacité, pleine dans %s." % [Catalog.pct(g.team.grip(g, post_id)), Catalog.days(Team.RAMP - g.team.days_in(g, post_id))]))
	return c


static func sentence(g: Game, post_id: String) -> String:
	var l: Dictionary = g.team.ledger(g, post_id)
	return "Coûte %s par mois, vous a fait %s %s ce mois, %s depuis l'embauche." % [Catalog.money(int(l["cost"])), "gagner ou économiser" if post_id == Team.RENTAL else "économiser", Catalog.money(int(l["month"])), Catalog.money(int(l["total"]))].map(func(x: Variant) -> String: return String(x).replace(" €", "\u00a0€"))


# ---- Vue d'ensemble ---------------------------------------------------------------------------------

static func page(hud: Hud, g: Game, _state: Dictionary, body: VBoxContainer) -> Dictionary:
	body.add_child(_note("Chaque personne a un salaire et réduit une dépense précise. Elle devient rentable quand votre patrimoine est assez grand."))
	var b: Dictionary = g.team.base(g)
	for i: int in Team.POSTS.size():
		body.add_child(_post_row(hud, g, i, b))
	var n: int = g.team.count(g)
	return {"title": "Mon équipe", "sub": "%d poste%s occupé%s sur %d" % [n, "s" if n > 1 else "", "s" if n > 1 else "", Team.POSTS.size()], "live": true}


static func _post_row(hud: Hud, g: Game, i: int, b: Dictionary) -> PanelContainer:
	var post: Dictionary = Team.POSTS[i]
	var id: String = String(post["id"])
	var p: Dictionary = g.team.holder(g, id)
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(12)
	v.add_child(h)
	h.add_child(_vacant(64.0) if p.is_empty() else PagesButler.portrait(String(p["id"]), 64.0))
	var t: VBoxContainer = Kit.vbox(2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	t.add_child(Kit.label(String(post["name"]), "H2", true))
	if p.is_empty():
		t.add_child(_note(String(post["does"])))
		t.add_child(_verdict(g, id, b))
	else:
		t.add_child(_note(String(p["name"]), Kit.SLATE))
		t.add_child(_note(sentence(g, id)))
	var go: Button = Kit.button("Voir les candidats" if p.is_empty() else "Voir la fiche de %s" % _first(p), "", func() -> void: open_post(hud, i))
	go.set_meta("open_post", id)
	v.add_child(go)
	return c


## Poste libre : vaut-il la peine d'embaucher aujourd'hui ?
static func _verdict(g: Game, id: String, b: Dictionary) -> Label:
	var top: int = 0
	if id == Team.RENTAL:
		for q: Dictionary in Butler.PEOPLE:
			top = maxi(top, int(Butler.forecast(g, q)["net"]))
	else:
		var w: Dictionary = g.team.best(g, id, b)
		if not w.is_empty():
			top = int(g.team.forecast(g, w, b)["net"])
	return _note("Gain estimé : %s par mois." % Catalog.money(top), Kit.GREEN) if top > 0 else _note("Pas encore rentable pour vous.", Kit.BRASS_DARK)


# ---- Un poste ---------------------------------------------------------------------------------------

## Ce que la personne change, en clair.
static func powers(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for row: Array in [["build", "Chantiers neufs"], ["reno", "Rénovations"], ["speed", "Durée des travaux"], ["tax", "Impôts"], ["fee", "Frais de renégociation"], ["energy", "Charges et énergie"],
			["upkeep", "Charges des biens"], ["wear", "Usure des biens"], ["damage", "Facture des sinistres"], ["lifts", "Entretien des remontées"]]:
		if float(p.get(row[0], 0.0)) > 0.0:
			out.append("%s -%s" % [String(row[1]), Catalog.pct(float(p[row[0]]), 1 if fmod(float(p[row[0]]) * 100.0, 1.0) > 0.01 else 0)])
	if float(p.get("points", 0.0)) > 0.0:
		out.append("Taux de vos prêts -%s point" % ("%.2f" % float(p["points"])).replace(".", ","))
	if float(p.get("risk", 0.0)) > 0.0:
		out.append("Retards et surcoûts -%s" % Catalog.pct(float(p["risk"])))
	return out


static func _estimate(g: Game, p: Dictionary, b: Dictionary) -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox(4)
	var f: Dictionary = g.team.forecast(g, p, b)
	v.add_child(Kit.kv("Économies estimées", Catalog.money(int(f["saved"])) + " / mois", Kit.GREEN))
	v.add_child(Kit.kv("Salaire", Catalog.neg(int(f["cost"])) + " / mois"))
	var net: int = int(f["net"])
	v.add_child(Kit.kv("Gain net" if net > 0 else "Pas encore rentable", ("+" if net > 0 else "") + Catalog.money(net) + " / mois", Kit.GREEN if net > 0 else Kit.BRASS_DARK, true))
	return v


static func post_page(hud: Hud, g: Game, i: int, state: Dictionary, body: VBoxContainer) -> Dictionary:
	var post: Dictionary = Team.POSTS[clampi(i, 1, Team.POSTS.size() - 1)]
	var id: String = String(post["id"])
	var now: Dictionary = g.team.holder(g, id)
	var b: Dictionary = g.team.base(g)
	var list: Array[Dictionary] = Team.candidates(id)
	if not now.is_empty() and not bool(state.get("pick", false)):
		_holder_card(hud, g, id, now, state, body, list.size() > 1)
		return {"title": String(post["name"]), "sub": "Dans votre équipe", "live": true}
	body.add_child(_note(String(post["does"])))
	var who: String = String(state.get("who", ""))
	if String(Team.person(who).get("post", "")) != id:
		var w: Dictionary = g.team.best(g, id, b)
		who = String(w["id"]) if not w.is_empty() else String(list[0]["id"])
		if not now.is_empty() and who == String(now["id"]):
			who = String(list[1]["id"]) if String(list[0]["id"]) == who else String(list[0]["id"])
	var row: HBoxContainer = Kit.hbox(10)
	body.add_child(row)
	var picked: Dictionary = list[0]
	for p: Dictionary in list:
		var on: bool = String(p["id"]) == who
		if on:
			picked = p
		row.add_child(_candidate(hud, p, on, list.size() == 1, state))
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	v.add_child(Kit.label("Avec %s" % _first(picked), "H2"))
	v.add_child(_note(", ".join(PackedStringArray(powers(picked))) + "."))
	v.add_child(_estimate(g, picked, b))
	v.add_child(_note("Estimation sur votre patrimoine et vos travaux des douze derniers mois. Pleine efficacité après trois mois."))
	body.add_child(c)
	var same: bool = not now.is_empty() and String(now["id"]) == String(picked["id"])
	if same:
		body.add_child(Kit.button("Garder %s" % _first(picked), "", func() -> void:
			state.erase("pick")
			state.erase("who")
			hud.rerender()))
	else:
		if not now.is_empty():
			body.add_child(_note("%s partira avec un mois de préavis : %s." % [_first(now), Catalog.money(g.team.leave_cost(g, id))]))
		var hire: Button = Kit.button("Engager %s" % _first(picked), "Primary", func() -> void:
			var err: String = g.team.hire(g, String(picked["id"]))
			state.erase("pick")
			state.erase("who")
			hud.toast(err if err != "" else "%s rejoint votre équipe." % String(picked["name"]), "bad" if err != "" else "good")
			hud.rerender())
		hire.set_meta("hire", String(picked["id"]))
		body.add_child(hire)
	return {"title": String(post["name"]), "sub": "%d candidat%s" % [list.size(), "s" if list.size() > 1 else ""], "live": true}


## Carte d'un candidat ; un toucher le sélectionne.
static func _candidate(hud: Hud, p: Dictionary, on: bool, alone: bool, state: Dictionary) -> PanelContainer:
	var id: String = String(p["id"])
	var c: PanelContainer = Kit.card()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_stylebox_override("panel", Kit.flat(Kit.PAPER, 16, Kit.BRASS if on else Kit.LINE, 3 if on else 1, 10.0))
	var v: VBoxContainer = Kit.vbox(4)
	c.add_child(v)
	var pic: Control = PagesButler.portrait(id, 104.0)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	var n: Label = Kit.label(String(p["name"]), "H2", true)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var a: Label = _note("%d ans · %d ans de métier" % [int(p["age"]), int(p["xp"])])
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var w: Label = Kit.label("%s / mois" % Catalog.money(int(p["wage"])), "Body")
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(w)
	v.add_child(_trait(String(p["plus"]), Kit.GREEN, true))
	v.add_child(_trait(String(p["minus"]), Kit.BRASS_DARK, false))
	if not alone:
		var b: Button = Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		b.set_meta("candidate", id)
		b.pressed.connect(func() -> void:
			state["who"] = id
			hud.rerender())
		c.add_child(b)
	return c


## Qualité (+) ou limite (-), le signe dessiné devant.
static func _trait(text: String, col: Color, plus: bool) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(6)
	var s: Control = Control.new()
	s.custom_minimum_size = Vector2(12, 18)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.draw.connect(func() -> void:
		s.draw_line(Vector2(1, 9), Vector2(11, 9), col, 2.0, true)
		if plus:
			s.draw_line(Vector2(6, 4), Vector2(6, 14), col, 2.0, true))
	h.add_child(s)
	var l: Label = _note(text, Kit.SLATE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


static func _holder_card(hud: Hud, g: Game, id: String, p: Dictionary, state: Dictionary, body: VBoxContainer, choice: bool) -> void:
	var c: PanelContainer = Kit.card()
	var v: VBoxContainer = Kit.vbox(8)
	c.add_child(v)
	var h: HBoxContainer = Kit.hbox(12)
	v.add_child(h)
	h.add_child(PagesButler.portrait(String(p["id"]), 116.0))
	var t: VBoxContainer = Kit.vbox(3)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var years: int = int(float(g.team.days_in(g, id)) / 360.0)
	t.add_child(Kit.label(String(p["name"]), "H2", true))
	t.add_child(_note("%d ans · %d ans de métier" % [int(p["age"]) + years, int(p["xp"]) + years]))
	t.add_child(_trait(String(p["plus"]), Kit.GREEN, true))
	t.add_child(_trait(String(p["minus"]), Kit.BRASS_DARK, false))
	v.add_child(_note(String(p["bio"])))
	body.add_child(c)
	body.add_child(account(g, id))
	var pc: PanelContainer = Kit.card()
	var pv: VBoxContainer = Kit.vbox(4)
	pc.add_child(pv)
	pv.add_child(Kit.label("Ce que cela change", "H2"))
	for s: String in powers(p):
		pv.add_child(Kit.label(s, "Small", true))
	body.add_child(pc)
	if choice:
		body.add_child(Kit.button("Changer de personne", "", func() -> void:
			state["pick"] = true
			hud.rerender()))
	if bool(state.get("leave", false)):
		body.add_child(Kit.button("Confirmer le départ · %s" % Catalog.money(g.team.leave_cost(g, id)), "Accent", func() -> void:
			g.team.dismiss(g, id)
			state.erase("leave")
			hud.rerender()))
	else:
		body.add_child(Kit.button("Se séparer de %s" % _first(p), "Ghost", func() -> void:
			state["leave"] = true
			hud.rerender()))
