class_name ChainsPanel
extends ProgressionSheet
## Panneau « Enseignes » (étape 14, lot W), en feuille du bas : les chaînes d'après-ski du groupe.
## - chaque enseigne : couleur, nom, famille et standing, réputation et notoriété, affluence d'hier par
##   demi-heure, établissements par station (bénéfice du jour, clients, fermer), ouverture dans une autre
##   station du groupe, améliorations achetables une fois (valables partout) ;
## - création d'une enseigne (3 au plus) : famille, nom choisi dans une liste générée, couleur, standing.
## Agit sur `network` (ChainNetwork du groupe) et paie sur `economy` (caisse de la station jouée), puis émet
## `action` (la scène sauvegarde le groupe, pose le bâtiment dans la station, compte les missions).

signal action(kind: String, outlet_id: int)   ## "created", "opened", "closed", "upgraded"

var network: ChainNetwork
var economy: Economy
var group: ResortGroup
var site: String = ResortGroup.ORIGIN
var day: int = 1
## (site: String) -> {visitors, guests, weather} : conditions pour l'estimation « €/jour ».
var inputs_source: Callable = Callable()

var _new_family: String = ChainBrand.TEA
var _new_name: String = ""
var _new_color: int = 0
var _new_standing: int = 0
var _roll: int = 0
var _target_site: Dictionary = {}      ## brand id → site choisi pour ouvrir
var _creating: bool = false


func _ready() -> void:
	layer = 42
	super._ready()


func open_panel() -> void:
	_creating = network != null and network.brands.is_empty()
	_rebuild()
	open_sheet()


func refresh() -> void:
	if is_open():
		_rebuild()


func _build_content(_c: bool) -> void:
	_make_sheet()
	_rebuild()


func _rebuild() -> void:
	if _content == null or network == null:
		return
	var keep_scroll: int = _scroll.scroll_vertical if _scroll != null else 0
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var w: float = sheet_inner_width()
	var head: HBoxContainer = make_hbox(8)
	var hv: VBoxContainer = make_vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(make_label("ENSEIGNES", "OverLabel"))
	hv.add_child(make_label("Salons de thé et restaurants", "SheetTitle"))
	head.add_child(hv)
	var close: Button = make_close_button()
	close.pressed.connect(close_sheet)
	head.add_child(close)
	_content.add_child(head)
	_summary(w)
	for b: ChainBrand in network.brands:
		_brand_card(b, w)
	if network.brands.size() < ChainNetwork.MAX_BRANDS:
		if _creating:
			_create_card(w)
		else:
			var nb: Button = make_button("Nouvelle enseigne", "GhostButton")
			nb.name = "NewBrand"
			nb.pressed.connect(func() -> void:
				_creating = true
				_rebuild())
			_content.add_child(nb)
	_place_sheet()
	if _scroll != null:
		_scroll.set_deferred("scroll_vertical", keep_scroll)


func _card(variation: String = "CardPanel") -> VBoxContainer:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = variation
	_content.add_child(card)
	var v: VBoxContainer = make_vbox(6)
	card.add_child(v)
	return v


func _summary(w: float) -> void:
	if network.outlets.is_empty():
		_content.add_child(make_wrapped("Crée ta chaîne d'après-ski : un salon de thé pour le chocolat chaud de 16 h, ou un restaurant pour midi et le soir. "
			+ "Ouvre-la ensuite dans chaque station du groupe : une enseigne connue attire plus de monde dès l'ouverture.", "SoftLabel", w))
		return
	var ld: Dictionary = network.last_day
	var row: HBoxContainer = make_hbox(8)
	var l: Label = make_label("Hier, toutes enseignes", "StrongLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var net: int = int(ld.get("net", 0))
	row.add_child(make_label("%s%s €" % ["+" if net >= 0 else "−", Hud.format_thousands(absi(net))], "PositiveLabel" if net >= 0 else "NegativeLabel"))
	_content.add_child(row)


# --- Une enseigne ---------------------------------------------------------------------------------------

func _brand_card(b: ChainBrand, w: float) -> void:
	var v: VBoxContainer = _card()
	var head: HBoxContainer = make_hbox(10)
	head.add_child(Swatch.new(ChainNetwork.color_of(b), b.family))
	var tv: VBoxContainer = make_vbox(-2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(make_label(b.name, "StrongLabel"))
	tv.add_child(make_label("%s · %s" % [ChainBrand.family_label(b.family), ChainNetwork.STANDINGS[b.standing]], "SoftLabel"))
	head.add_child(tv)
	var rv: VBoxContainer = make_vbox(-2)
	rv.add_child(make_label("Réputation %d" % int(round(b.reputation)), "BodyLabel", HORIZONTAL_ALIGNMENT_RIGHT))
	rv.add_child(make_label("Notoriété %d %%" % int(round(network.notoriety(b) * 100.0)), "SoftLabel", HORIZONTAL_ALIGNMENT_RIGHT))
	head.add_child(rv)
	v.add_child(head)
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 6.0)
	bar.max_value = 100.0
	bar.value = b.reputation
	v.add_child(bar)
	# Affluence d'hier par demi-heure (somme des établissements).
	var slots: Array[float] = []
	slots.resize(ChainNetwork.SLOTS)
	slots.fill(0.0)
	var any: bool = false
	for o: Dictionary in network.outlets_of(b.id):
		var s: Variant = (o.get("last", {}) as Dictionary).get("slots", null)
		if s is Array:
			any = true
			for i: int in mini(ChainNetwork.SLOTS, (s as Array).size()):
				slots[i] += float((s as Array)[i])
	if any:
		v.add_child(make_label("Affluence d'hier, de 8 h à 22 h", "SoftLabel"))
		var chart: HourChart = HourChart.new(slots, ChainNetwork.color_of(b))
		chart.custom_minimum_size = Vector2(minf(w - 24.0, 560.0), 54.0)
		v.add_child(chart)
	else:
		v.add_child(make_wrapped("Pic d'affluence : %s." % ("15 h 30 – 18 h, au retour des pistes" if b.family == ChainBrand.TEA else "12 h et 19 h 30"), "SoftLabel", w - 24.0))
	# Établissements.
	for o: Dictionary in network.outlets_of(b.id):
		v.add_child(_outlet_row(b, o, w))
	_open_row(b, v, w)
	_upgrades(b, v, w)


func _outlet_row(b: ChainBrand, o: Dictionary, w: float) -> HBoxContainer:
	var row: HBoxContainer = make_hbox(8)
	var tv: VBoxContainer = make_vbox(-2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sname: String = group.display_name(String(o["site"])) if group != null else String(o["site"])
	tv.add_child(make_label(sname + (" · ici" if String(o["site"]) == site else ""), "BodyLabel"))
	var last: Dictionary = o.get("last", {})
	var sub: String
	if last.is_empty():
		sub = "Ouvert aujourd'hui · environ %s €/jour" % _signed(network.estimate(b, String(o["site"]), _inputs(String(o["site"]))))
	else:
		sub = "%s €/jour · %d clients · notoriété locale %d %%" % [_signed(int(last.get("net", 0))), int(last.get("customers", 0)),
			int(round(float(o.get("aware", 1.0)) * 100.0))]
	tv.add_child(make_wrapped(sub, "SoftLabel" if int(last.get("net", 0)) >= 0 else "NegativeLabel", w - 170.0))
	row.add_child(tv)
	var c: Button = make_button("Fermer", "GhostButton")
	c.name = "Close%d" % int(o["id"])
	var oid: int = int(o["id"])
	c.pressed.connect(func() -> void:
		if network.close_outlet(oid):
			action.emit("closed", oid)
			_rebuild())
	row.add_child(c)
	return row


func _open_row(b: ChainBrand, v: VBoxContainer, w: float) -> void:
	var free: Array[String] = []
	var sites: Array[String] = [site]
	if group != null:
		sites = group.open
	for id: String in sites:
		if network.open_block_reason(b.id, id, 1 << 40) == "":
			free.append(id)
	if free.is_empty():
		v.add_child(make_wrapped("Ouverte dans toutes tes stations. Ouvre de nouvelles stations depuis la carte du groupe.", "SoftLabel", w - 24.0))
		return
	var pick: String = String(_target_site.get(b.id, site if free.has(site) else free[0]))
	if not free.has(pick):
		pick = free[0]
	var sel: HBoxContainer = make_hbox(6)
	for id: String in free:
		var sb: Button = make_button(group.display_name(id) if group != null else id, "BrassButton" if id == pick else "GhostButton", Vector2(0, 40))
		sb.name = "Site_%d_%s" % [b.id, id]
		sb.pressed.connect(func() -> void:
			_target_site[b.id] = id
			_rebuild())
		sel.add_child(sb)
	var sc: ScrollContainer = ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(w - 24.0, 48.0)
	sc.add_child(sel)
	v.add_child(sc)
	var cost: int = ChainNetwork.opening_cost(b, pick)
	var row: HBoxContainer = make_hbox(8)
	var est: int = network.estimate(b, pick, _inputs(pick))
	var info: Label = make_wrapped("Loyer et personnel %s €/jour · bénéfice estimé %s €/jour" % [Hud.format_thousands(ChainNetwork.daily_costs(b, pick)),
		_signed(est)], "SoftLabel", w - 220.0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var ob: Button = make_button("Ouvrir · %s €" % Hud.format_thousands(cost), "BrassButton")
	ob.name = "Open_%d" % b.id
	ob.disabled = economy == null or economy.money < cost
	ob.pressed.connect(func() -> void:
		var oid: int = network.open_outlet(b.id, pick, economy, day)
		if oid > 0:
			action.emit("opened", oid)
			_rebuild())
	row.add_child(ob)
	v.add_child(row)


func _upgrades(b: ChainBrand, v: VBoxContainer, w: float) -> void:
	v.add_child(make_label("AMÉLIORATIONS · TOUS LES ÉTABLISSEMENTS", "OverLabel"))
	for up: String in ChainNetwork.UPGRADE_ORDER:
		var spec: Dictionary = ChainNetwork.UPGRADES[up]
		var row: HBoxContainer = make_hbox(8)
		var tv: VBoxContainer = make_vbox(-2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(make_label(String(spec["name"]), "BodyLabel" if not b.has_upgrade(up) else "PositiveLabel"))
		tv.add_child(make_wrapped(String(spec["text"]), "SoftLabel", w - 210.0))
		row.add_child(tv)
		if b.has_upgrade(up):
			row.add_child(make_label("Acquis", "SoftLabel"))
		else:
			var cost: int = network.upgrade_cost(b, up)
			var ub: Button = make_button("%s €" % Hud.format_thousands(cost), "GhostButton")
			ub.name = "Up_%d_%s" % [b.id, up]
			ub.disabled = economy == null or economy.money < cost
			ub.pressed.connect(func() -> void:
				if network.buy_upgrade(b.id, up, economy):
					action.emit("upgraded", 0)
					_rebuild())
			row.add_child(ub)
		v.add_child(row)


# --- Création -------------------------------------------------------------------------------------------

func _create_card(w: float) -> void:
	var v: VBoxContainer = _card("SoftPanel")
	v.add_child(make_label("NOUVELLE ENSEIGNE", "OverLabel"))
	var fam: HBoxContainer = make_hbox(6)
	for f: String in ChainBrand.FAMILIES:
		var fb: Button = make_button(ChainBrand.family_label(f), "BrassButton" if f == _new_family else "GhostButton")
		fb.name = "Family_%s" % f
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.pressed.connect(func() -> void:
			_new_family = f
			_new_name = ""
			_rebuild())
		fam.add_child(fb)
	v.add_child(fam)
	v.add_child(make_label("Nom", "StrongLabel"))
	var names: Array[String] = network.name_choices(_new_family, _roll)
	if _new_name == "" or not names.has(_new_name):
		_new_name = names[0] if not names.is_empty() else ""
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for n: String in names:
		var nb: Button = make_button(n, "BrassButton" if n == _new_name else "GhostButton", Vector2(0, 40))
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.custom_minimum_size.x = (w - 40.0) * 0.5
		nb.pressed.connect(func() -> void:
			_new_name = n
			_rebuild())
		grid.add_child(nb)
	v.add_child(grid)
	var rb: Button = make_button("Autres noms", "GhostButton", Vector2(0, 40))
	rb.name = "Reroll"
	rb.pressed.connect(func() -> void:
		_roll += 1
		_new_name = ""
		_rebuild())
	v.add_child(rb)
	v.add_child(make_label("Couleur · %s" % String(ChainNetwork.COLORS[_new_color][0]), "StrongLabel"))
	var cols: HBoxContainer = make_hbox(6)
	for i: int in ChainNetwork.COLORS.size():
		var cb: Button = Button.new()
		cb.custom_minimum_size = Vector2(40, 40)
		cb.focus_mode = Control.FOCUS_NONE
		cb.name = "Color%d" % i
		var sw: Swatch = Swatch.new(ChainNetwork.COLORS[i][1], "", i == _new_color)
		sw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cb.flat = true
		cb.add_child(sw)
		cb.pressed.connect(func() -> void:
			_new_color = i
			_rebuild())
		cols.add_child(cb)
	v.add_child(cols)
	v.add_child(make_label("Standing", "StrongLabel"))
	var st: HBoxContainer = make_hbox(6)
	for i: int in 3:
		var sb: Button = make_button(ChainNetwork.STANDINGS[i], "BrassButton" if i == _new_standing else "GhostButton", Vector2(0, 40))
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.pressed.connect(func() -> void:
			_new_standing = i
			_rebuild())
		st.add_child(sb)
	v.add_child(st)
	var e: Dictionary = ChainNetwork.ECON[_new_family]
	v.add_child(make_wrapped("Panier moyen %d € · ouverture %s € · personnel et loyer ~%s €/jour (Val d'Altitude). Plus chic : moins de clients, mais qui dépensent plus." % [
		int((e["ticket"] as Array)[_new_standing]), Hud.format_thousands(int((e["open"] as Array)[_new_standing])),
		Hud.format_thousands(int((e["staff"] as Array)[_new_standing]) + int(round(float(e["rent"]) * (1.0 + 0.4 * _new_standing))))], "SoftLabel", w - 24.0))
	var reason: String = network.create_block_reason(_new_family, _new_name, economy.money if economy != null else 0)
	var cr: Button = make_button("Créer « %s » · %s €" % [_new_name, Hud.format_thousands(ChainNetwork.BRAND_COST)], "BrassButton")
	cr.name = "CreateBrand"
	cr.disabled = reason != ""
	cr.pressed.connect(func() -> void:
		var b: ChainBrand = network.create_brand(_new_family, _new_name, _new_color, _new_standing, economy, day)
		if b != null:
			_creating = false
			_new_name = ""
			_new_color = (_new_color + 3) % ChainNetwork.COLORS.size()
			action.emit("created", 0)
			_rebuild())
	v.add_child(cr)
	if reason != "":
		v.add_child(make_wrapped(reason, "NegativeLabel", w - 24.0))


func _inputs(s: String) -> Dictionary:
	if inputs_source.is_valid():
		return inputs_source.call(s)
	return {"visitors": ChainNetwork.DEFAULT_VISITORS, "weather": 0}


static func _signed(v: int) -> String:
	return "%s%s" % ["+" if v >= 0 else "−", Hud.format_thousands(absi(v))]


## Pastille de couleur d'enseigne (tasse pour le thé, assiette pour le restaurant), cerclée si choisie.
class Swatch extends Control:
	var col: Color
	var family: String = ""
	var selected: bool = false

	func _init(p_col: Color, p_family: String = "", p_selected: bool = false) -> void:
		col = p_col
		family = p_family
		selected = p_selected
		custom_minimum_size = Vector2(34, 34)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 3.0
		draw_circle(c, r, col)
		if selected:
			draw_arc(c, r + 2.0, 0.0, TAU, 32, AltitudeTheme.BRASS_DARK, 2.5, true)
		var ink: Color = AltitudeTheme.CREAM
		if family == ChainBrand.TEA:
			draw_rect(Rect2(c + Vector2(-6, -3), Vector2(10, 9)), ink)
			draw_arc(c + Vector2(5, 1), 3.0, -PI * 0.5, PI * 0.5, 10, ink, 2.0, true)
			draw_line(c + Vector2(-8, 7), c + Vector2(8, 7), ink, 2.0)
		elif family == ChainBrand.RESTO:
			draw_arc(c, r * 0.55, 0.0, TAU, 24, ink, 2.0, true)
			draw_line(c + Vector2(-r * 0.85, -5), c + Vector2(-r * 0.85, 6), ink, 2.0)
			draw_line(c + Vector2(r * 0.85, -5), c + Vector2(r * 0.85, 6), ink, 2.0)


## Histogramme de l'affluence par demi-heure (8 h → 22 h), repères à 12 h, 16 h et 20 h.
class HourChart extends Control:
	var slots: Array[float] = []
	var col: Color

	func _init(p_slots: Array[float], p_col: Color) -> void:
		slots = p_slots
		col = p_col
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var top: float = 0.001
		for s: float in slots:
			top = maxf(top, s)
		var n: int = maxi(1, slots.size())
		var bw: float = size.x / float(n)
		var h: float = size.y - 14.0
		draw_line(Vector2(0, h), Vector2(size.x, h), AltitudeTheme.SLATE_SOFT, 1.0)
		for i: int in slots.size():
			var bh: float = h * slots[i] / top
			draw_rect(Rect2(i * bw + 1.0, h - bh, bw - 2.0, bh), col)
		var font: Font = get_theme_default_font()
		for hour: int in [8, 12, 16, 20]:
			var x: float = float(hour - 8) * 2.0 * bw
			draw_string(font, Vector2(x, size.y - 1.0), "%d h" % hour, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, AltitudeTheme.SLATE_SOFT)
