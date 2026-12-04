class_name HotelPanel
extends ProgressionSheet
## Panneaux « Hébergement » et « Marketing » (étape 8, lot G), en feuille du bas, deux onglets :
## - Hébergement : taux de la station, puis chaque établissement (nom, étoiles, lits, occupés, %, prix de la
##   nuit réglable – / +, recette, services petit-déjeuner et navette) ;
## - Marketing : campagnes de publicité (région, national, international) et offres (forfait + hébergement,
##   famille, semaine).
## Agit directement sur `sim` (ResortSim : set_lodging_price, set_lodging_service, launch_campaign, set_offer)
## puis émet `changed` (la scène sauvegarde).

signal changed

const TAB_LODGING: String = "lodging"
const TAB_MARKETING: String = "marketing"

var sim: ResortSim
var tab: String = TAB_LODGING
var focus_id: int = 0


func _ready() -> void:
	layer = 22
	super._ready()


## Ouvre sur un onglet ; `focus` = id d'un hébergement à mettre en tête (depuis sa fiche).
func open_tab(p_tab: String, focus: int = 0) -> void:
	tab = p_tab
	focus_id = focus
	_rebuild()
	open_sheet()


func _build_content(_c: bool) -> void:
	_make_sheet()
	_rebuild()


func _rebuild() -> void:
	if _content == null or sim == null:
		return
	var keep_scroll: int = _scroll.scroll_vertical if _scroll != null else 0
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	var head: HBoxContainer = make_hbox(8)
	var tabs: HBoxContainer = make_hbox(6)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t: Array in [[TAB_LODGING, "Hébergement"], [TAB_MARKETING, "Marketing"]]:
		var b: Button = make_button(String(t[1]), "BrassButton" if tab == t[0] else "GhostButton")
		b.name = "Tab_%s" % t[0]
		b.pressed.connect(func() -> void:
			tab = String(t[0])
			_rebuild())
		tabs.add_child(b)
	head.add_child(tabs)
	var close: Button = make_close_button()
	close.pressed.connect(close_sheet)
	head.add_child(close)
	_content.add_child(head)
	if tab == TAB_MARKETING:
		_marketing(w)
	else:
		_lodging(w)
	for c: Node in _footer.get_children():
		_footer.remove_child(c)
		c.queue_free()
	_footer.visible = false
	_place_sheet()
	if _scroll != null:
		_scroll.set_deferred("scroll_vertical", keep_scroll)


func _lodging(w: float) -> void:
	var ov: Dictionary = sim.lodging_overview()
	var rows: Array = ov["rows"]
	var hv: VBoxContainer = make_vbox(-2)
	hv.add_child(make_label("HÉBERGEMENT", "OverLabel"))
	if rows.is_empty():
		hv.add_child(make_label("Aucun hébergement", "SheetTitle"))
		hv.add_child(make_wrapped("Construis un hôtel, des chalets ou une résidence (outil Village, Hébergement) : les touristes dorment sur place et paient leurs nuits.", "SoftLabel", w))
		_content.add_child(hv)
		return
	hv.add_child(make_label("Station remplie à %d %%" % int(ov["rate"]), "SheetTitle"))
	_content.add_child(hv)
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	var cv: VBoxContainer = make_vbox(2)
	card.add_child(cv)
	cv.add_child(_kv("Lits occupés (dernière nuit)", "%s / %s" % [Hud.format_thousands(int(ov["occupied"])), Hud.format_thousands(int(ov["beds"]))]))
	cv.add_child(_kv("Recette de la nuit", Hud.format_thousands(int(ov["revenue"]))))
	var note: String = "Séjour moyen : %s nuits" % String.num(float(ov["stay"]), 1).replace(".", ",")
	if bool(ov["high_season"]):
		note += " · haute saison : prix acceptés +15 %"
	if bool(ov["forecast"]):
		note += "\nEn gris : prévision (pas encore de nuit passée)."
	cv.add_child(make_wrapped(note, "SoftLabel", w - 24.0))
	_content.add_child(card)
	_content.add_child(_table(rows, ov, w))
	_content.add_child(make_label("PRIX ET SERVICES", "OverLabel"))
	var ordered: Array = []
	for r: Variant in rows:
		if int((r as Dictionary)["id"]) == focus_id:
			ordered.push_front(r)
		else:
			ordered.append(r)
	for r: Variant in ordered:
		_content.add_child(_lodging_card(r as Dictionary, w))


## Tableau compact : un établissement par ligne, total de la station en bas.
func _table(rows: Array, ov: Dictionary, w: float) -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.name = "LodgingTable"
	g.columns = 6
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 2)
	var name_w: float = maxf(80.0, w - 5.0 * 46.0 - 30.0)
	for hname: String in ["Établissement", "Lits", "Occ.", "%", "Nuit", "Recette"]:
		var hl: Label = make_label(hname, "OverLabel", HORIZONTAL_ALIGNMENT_LEFT if hname == "Établissement" else HORIZONTAL_ALIGNMENT_RIGHT)
		hl.custom_minimum_size.x = name_w if hname == "Établissement" else 40.0
		g.add_child(hl)
	var all: Array = rows.duplicate()
	all.append({"name": "Total", "beds": ov["beds"], "occupied": ov["occupied"], "rate": ov["rate"], "price": -1,
		"revenue": ov["revenue"], "known": not bool(ov["forecast"]), "total": true})
	for r: Variant in all:
		var rd: Dictionary = r
		var strong: bool = rd.has("total")
		var var_name: String = "StrongLabel" if strong else "SoftLabel"
		var nl: Label = make_label(String(rd["name"]), var_name)
		nl.custom_minimum_size.x = name_w
		nl.clip_text = true
		g.add_child(nl)
		for txt: String in ["%d" % int(rd["beds"]), "%d" % int(rd["occupied"])]:
			g.add_child(make_label(txt, var_name, HORIZONTAL_ALIGNMENT_RIGHT))
		var pl: Label = make_label("%d %%" % int(rd["rate"]), "StrongLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		pl.add_theme_color_override("font_color", OccupancyOverlay.rate_color(int(rd["rate"])) if bool(rd.get("known", false)) else OccupancyOverlay.FORECAST)
		g.add_child(pl)
		g.add_child(make_label("" if int(rd["price"]) < 0 else "%d" % int(rd["price"]), var_name, HORIZONTAL_ALIGNMENT_RIGHT))
		g.add_child(make_label(Hud.format_thousands(int(rd["revenue"])), var_name, HORIZONTAL_ALIGNMENT_RIGHT))
	return g


func _kv(k: String, v: String) -> HBoxContainer:
	var h: HBoxContainer = make_hbox(8)
	var l: Label = make_label(k, "SoftLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(make_label(v, "StrongLabel"))
	return h


func _lodging_card(r: Dictionary, w: float) -> PanelContainer:
	var id: int = int(r["id"])
	var card: PanelContainer = PanelContainer.new()
	card.name = "Lodging_%d" % id
	card.theme_type_variation = "SoftPanel"
	var v: VBoxContainer = make_vbox(4)
	card.add_child(v)
	var top: HBoxContainer = make_hbox(6)
	var nl: Label = make_label(String(r["name"]), "StrongLabel")
	top.add_child(nl)
	if int(r["stars"]) > 0:
		var st: HBoxContainer = make_stars(int(r["stars"]), 12.0)
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(st)
	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(sp)
	var known: bool = bool(r.get("known", false))
	var rate: Label = make_label("%d %%" % int(r["rate"]), "BigLabel")
	var rc: Color = OccupancyOverlay.rate_color(int(r["rate"])) if known else OccupancyOverlay.FORECAST
	rate.add_theme_color_override("font_color", rc)
	top.add_child(rate)
	v.add_child(top)
	v.add_child(make_wrapped("%d lits · %d occupés · recette %s" % [int(r["beds"]), int(r["occupied"]),
		Hud.format_thousands(int(r["revenue"]))], "SoftLabel", w - 24.0))
	# Prix de la nuit.
	var pr: HBoxContainer = make_hbox(6)
	var pv: VBoxContainer = make_vbox(-2)
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_child(make_label("Prix de la nuit", "StrongLabel"))
	var pct: int = int(r["pct"])
	var hint: String = "conseillé %d" % int(r["base_price"])
	if pct > 120:
		hint += " · cher : moins de clients"
	elif pct < 90:
		hint += " · bon marché : plus de clients"
	pv.add_child(make_wrapped(hint, "SoftLabel", maxf(110.0, w - 230.0)))
	pr.add_child(pv)
	var minus: Button = make_button("–", "RoundButton")
	minus.name = "PriceMinus_%d" % id
	minus.disabled = pct <= Hospitality.PRICE_MIN_PCT
	minus.pressed.connect(func() -> void: _set_price(id, pct - Hospitality.PRICE_STEP_PCT))
	pr.add_child(minus)
	pr.add_child(HudIcon.new(HudIcon.Kind.COIN, 16.0))
	var pl: Label = make_label("%d" % int(r["price"]), "BigLabel", HORIZONTAL_ALIGNMENT_CENTER)
	pl.custom_minimum_size.x = 40.0
	pr.add_child(pl)
	var plus: Button = make_button("+", "RoundButton")
	plus.name = "PricePlus_%d" % id
	plus.disabled = pct >= Hospitality.PRICE_MAX_PCT
	plus.pressed.connect(func() -> void: _set_price(id, pct + Hospitality.PRICE_STEP_PCT))
	pr.add_child(plus)
	v.add_child(pr)
	# Services.
	var sv: HBoxContainer = make_hbox(6)
	var services: Array = r["services"]
	for key: String in Hospitality.SERVICE_ORDER:
		var on: bool = services.has(key)
		var b: Button = make_button(("✓ " if on else "+ ") + String(Hospitality.SERVICES[key]["short"]), "BrassButton" if on else "GhostButton")
		b.name = "Service_%s_%d" % [key, id]
		b.tooltip_text = String(Hospitality.SERVICES[key]["explain"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			sim.set_lodging_service(id, key, not on)
			_after_change())
		sv.add_child(b)
	v.add_child(sv)
	return card


func _set_price(id: int, pct: int) -> void:
	sim.set_lodging_price(id, pct)
	_after_change()


func _after_change() -> void:
	changed.emit()
	_rebuild()


func _marketing(w: float) -> void:
	var mk: Dictionary = sim.hotel.marketing_info()
	var hv: VBoxContainer = make_vbox(-2)
	hv.add_child(make_label("MARKETING", "OverLabel"))
	hv.add_child(make_label("Attirer du monde", "SheetTitle"))
	var eff: String = "Effet actuel : +%d %% de visiteurs, +%d %% de réservations" % [int(mk["demand_pct"]), int(mk["lodging_pct"])] \
		if int(mk["demand_pct"]) > 0 or int(mk["lodging_pct"]) > 0 else "Aucune campagne ni offre : lance-en une pour remplir tes lits."
	hv.add_child(make_wrapped(eff, "SoftLabel", w))
	_content.add_child(hv)
	_content.add_child(make_label("CAMPAGNES DE PUBLICITÉ", "OverLabel"))
	for c: Variant in mk["campaigns"]:
		_content.add_child(_campaign_card(c as Dictionary, w))
	_content.add_child(make_label("OFFRES", "OverLabel"))
	for o: Variant in mk["offers"]:
		var od: Dictionary = o
		var row: HBoxContainer = make_hbox(8)
		var tv: VBoxContainer = make_vbox(-2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(make_label(String(od["name"]), "StrongLabel"))
		tv.add_child(make_wrapped(String(od["explain"]), "SoftLabel", w - 160.0))
		row.add_child(tv)
		var on: bool = bool(od["on"])
		var b: Button = make_button("Active" if on else "Activer", "BrassButton" if on else "GhostButton")
		b.name = "Offer_%s" % String(od["key"])
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void:
			sim.set_offer(String(od["key"]), not on)
			_after_change())
		row.add_child(b)
		_content.add_child(row)


func _campaign_card(c: Dictionary, w: float) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "SoftPanel"
	var row: HBoxContainer = make_hbox(8)
	card.add_child(row)
	var tv: VBoxContainer = make_vbox(-2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(make_label(String(c["name"]), "StrongLabel"))
	tv.add_child(make_wrapped(String(c["who"]), "SoftLabel", w - 170.0))
	tv.add_child(make_wrapped("%s · %d jours · +%d %% visiteurs" % [Hud.format_thousands(int(c["cost"])), int(c["days"]),
		int(c["demand_pct"])], "SoftLabel", w - 170.0))
	row.add_child(tv)
	var left: int = int(c["days_left"])
	var money: int = sim.economy.money
	var b: Button
	if left > 0:
		b = make_button("En cours : %d j" % left, "GhostButton")
		b.disabled = true
	elif money < int(c["cost"]):
		b = make_button("Il manque %s" % Hud.format_money_short(int(c["cost"]) - money), "GhostButton")
		b.disabled = true
	else:
		b = make_button("Lancer", "PrimaryButton")
	b.name = "Campaign_%s" % String(c["key"])
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void:
		if sim.launch_campaign(String(c["key"])):
			_after_change())
	row.add_child(b)
	return card
