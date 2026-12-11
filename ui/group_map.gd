class_name GroupMap
extends ProgressionSheet
## « Carte du massif » (étape 10, lot N) : écran portrait plein écran du groupe de stations.
## En haut, l'affiche du massif (ui/group_map/massif.svg, tools/gen_massif_map.py) avec une pastille par site :
## station ouverte (rouge alpin, drapeau) ou site à ouvrir (ardoise, cadenas). En bas, une carte par site :
## stations ouvertes (note, revenus, Jouer, Renommer), sites verrouillés (condition, prix, Ouvrir avec
## confirmation). Trésorerie du groupe en tête ; virements avec la station en cours (depuis le jeu seulement).
##
## Ne lit ni n'écrit aucun fichier : main.gd fournit le groupe et enregistre sur group_changed.

signal play_requested(site_id: String)
signal group_changed
## Virement : amount > 0 = station → groupe, < 0 = groupe → station (main.gd applique au solde de la station).
signal transfer_requested(amount: int)
signal chains_requested                 ## étape 14 : panneau « Enseignes » (station en cours seulement)
signal transport_requested              ## étape 15 : panneau « Accès et transports » (lignes, aéroport)

const MAP_SVG: String = "res://ui/group_map/massif.svg"
## Étape 13 (lot U) : vue « Monde » (tools/gen_world_map.py), hémisphère nord vu du pôle. Même cadre 1000×1300.
const WORLD_SVG: String = "res://ui/group_map/world.svg"
const WORLD_CENTER: Vector2 = Vector2(500.0, 600.0)
const WORLD_RADIUS: float = 470.0
const WORLD_LAT_MIN: float = 20.0
const WORLD_LON0: float = -30.0
## Cadre utile de la carte du monde (repère 1000×1300) : le globe, recadré pour remplir l'affiche.
const WORLD_FRAME: Rect2 = Rect2(20.0, 110.0, 960.0, 980.0)
const VB: Vector2 = Vector2(1000, 1300)
const WOOD: Color = Color("3b2618")
const STEP: int = 10000

var group: ResortGroup = ResortGroup.new()
## Site joué en ce moment ("" depuis l'accueil : aucun virement possible).
var current_site: String = ""
## Solde de la station en cours (pour les virements).
var station_money: int = 0

var selected: String = ""
## "massif" (carte du massif, étape 10) ou "world" (carte du monde, étape 13).
var view: String = "massif"
var _tabs: HBoxContainer
var _confirm: String = ""      ## site dont l'ouverture attend confirmation
var _renaming: String = ""     ## station en cours de renommage
var _map: Control
var _tex: Texture2D
var _tex_key: Vector2i = Vector2i.ZERO
var _map_rect: Rect2
var _scale: float = 1.0
var _offset: Vector2 = Vector2.ZERO
var _pin_labels: Dictionary = {}
var _head: VBoxContainer
var _treasury: Label
var _back: Button
var _panel: PanelContainer
var _list_scroll: ScrollContainer
var _list: VBoxContainer


func _ready() -> void:
	layer = 62
	close_on_outside = false
	super._ready()
	if is_inside_tree():
		root.modulate.a = 0.0
		create_tween().tween_property(root, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)


func _build_content(_c: bool) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg: ColorRect = ColorRect.new()
	bg.color = WOOD
	bg.name = "Wood"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	_map = Control.new()
	_map.name = "Map"
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_map.clip_contents = true
	_map.draw.connect(_draw_map)
	_map.gui_input.connect(_on_map_input)
	root.add_child(_map)
	_pin_labels.clear()
	for id: String in ResortGroup.ORDER + ResortGroup.WORLD_ORDER:
		var l: Label = make_label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_color_override("font_color", AltitudeTheme.INK)
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", Color(0.98, 0.97, 0.94, 0.92))
		l.add_theme_font_size_override("font_size", 14)
		_map.add_child(l)
		_pin_labels[id] = l
	# Plaque de titre : nom de l'écran et trésorerie du groupe.
	_head = make_vbox(0)
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_head)
	var plate: PanelContainer = PanelContainer.new()
	plate.theme_type_variation = "CardPanel"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_child(plate)
	var pv: VBoxContainer = make_vbox(0)
	plate.add_child(pv)
	var t: Label = make_label("Carte du monde" if view == "world" else "Carte du massif", "SheetTitle", HORIZONTAL_ALIGNMENT_CENTER)
	t.name = "MapTitle"
	t.add_theme_font_override("font", AltitudeTheme.display_font())
	pv.add_child(t)
	_treasury = make_label("", "SoftLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_treasury.name = "Treasury"
	pv.add_child(_treasury)
	_back = make_button("‹  Retour", "GhostButton", Vector2(0.0, TOUCH_MIN))
	_back.name = "BackButton"
	_back.add_theme_color_override("font_color", AltitudeTheme.INK)
	_back.pressed.connect(close)
	root.add_child(_back)
	# Onglets Massif / Monde (étape 13).
	_tabs = make_hbox(4)
	_tabs.name = "ViewTabs"
	for v2: Array in [["massif", "Massif"], ["world", "Monde"]]:
		var tb: Button = make_button(String(v2[1]), "BrassButton" if view == String(v2[0]) else "GhostButton", Vector2(0.0, TOUCH_MIN))
		tb.name = "Tab_" + String(v2[0])
		var vid: String = String(v2[0])
		tb.pressed.connect(func() -> void: set_view(vid))
		_tabs.add_child(tb)
	root.add_child(_tabs)
	# Liste des sites sous l'affiche.
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "SheetPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_panel)
	_list_scroll = ScrollContainer.new()
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_list_scroll)
	_list = make_vbox(10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.add_child(_list)
	refresh()


func _place() -> void:
	if _map == null:
		return
	var sr: Rect2 = safe_rect()
	(root.get_node("Wood") as ColorRect).size = root.size
	# Affiche : toute la largeur, environ la moitié haute de l'écran (jusqu'au bord haut, sous l'encoche).
	var mh: float = clampf(sr.size.y * 0.52, 300.0, sr.size.x * 1.3)
	_map_rect = Rect2(0.0, 0.0, root.size.x, sr.position.y + mh)
	_map.position = _map_rect.position
	_map.size = _map_rect.size
	var fr: Rect2 = WORLD_FRAME if view == "world" else Rect2(Vector2.ZERO, VB)
	_scale = maxf(_map_rect.size.x / fr.size.x, _map_rect.size.y / fr.size.y)
	_offset = (_map_rect.size - fr.size * _scale) * 0.5 - fr.position * _scale
	var w: float = minf(sr.size.x - 24.0, 420.0)
	_back.position = Vector2(sr.position.x + 8.0, sr.position.y + 8.0)
	_back.size = _back.get_combined_minimum_size()
	_tabs.size = _tabs.get_combined_minimum_size()
	_tabs.position = Vector2(sr.position.x + 8.0, _back.position.y + _back.size.y + 6.0)
	var hx: float = _back.position.x + _back.size.x + 8.0
	var hw: float = minf(sr.end.x - 8.0 - hx, 300.0)
	_head.position = Vector2(sr.end.x - 8.0 - hw, sr.position.y + 4.0)
	_head.size = Vector2(hw, 0.0)
	var top: float = _map_rect.end.y - 18.0
	_panel.position = Vector2(sr.position.x + (sr.size.x - w - 8.0) * 0.5, top)
	_panel.size = Vector2(w + 8.0, sr.end.y - top - 4.0)
	var sb: StyleBox = _panel.get_theme_stylebox("panel")
	var pad: float = sb.get_minimum_size().x if sb != null else 32.0
	var lw: float = w + 8.0 - pad - SCROLLBAR_W - 6.0
	if absf(lw - _list.custom_minimum_size.x) > 0.5:
		_list.custom_minimum_size.x = lw
		refresh()
	for id: String in _pin_labels:
		var l: Label = _pin_labels[id]
		var p: Vector2 = pin_pt(id)
		l.visible = map_ids().has(id)
		var lbw: float = 150.0 if view == "world" else 180.0
		l.size = Vector2(lbw, 22.0)
		l.position = Vector2(p.x - lbw * 0.5, p.y + 16.0)
	_update_texture()
	_map.queue_redraw()


## Sites affichés sur la carte courante (monde : le massif d'origine, puis les stations des autres massifs).
func map_ids() -> Array[String]:
	if view == "world":
		var out: Array[String] = [ResortGroup.ORIGIN]
		out.append_array(ResortGroup.WORLD_ORDER)
		return out
	return ResortGroup.ORDER


## Change de carte (massif / monde).
func set_view(v: String) -> void:
	if v == view:
		return
	view = v
	selected = ""
	_tex = null
	_built_key = -1
	_relayout()


## Position d'une pastille (points, repère de l'affiche).
func pin_pt(id: String) -> Vector2:
	var sd: Dictionary = ResortGroup.SITES.get(id, {}) as Dictionary
	var f: Vector2 = sd.get("map", Vector2(0.5, 0.5))
	if view == "world":
		f = ResortGroup.HOME_WORLD if id == ResortGroup.ORIGIN else sd.get("world", Vector2(0.5, 0.5))
	return _offset + f * VB * _scale


## Projection de la carte du monde (comme tools/gen_world_map.py) : (lon, lat) → fraction du cadre.
static func world_frac(geo: Vector2) -> Vector2:
	var r: float = WORLD_RADIUS * (90.0 - maxf(geo.y, WORLD_LAT_MIN - 2.0)) / (90.0 - WORLD_LAT_MIN)
	var t: float = deg_to_rad(geo.x - WORLD_LON0)
	return Vector2((WORLD_CENTER.x + r * sin(t)) / VB.x, (WORLD_CENTER.y + r * cos(t)) / VB.y)


## Point géographique réel d'un site sur la carte du monde (points), relié à sa pastille par un trait.
func geo_pt(id: String) -> Vector2:
	var g: Vector2 = ResortGroup.HOME_GEO if id == ResortGroup.ORIGIN else (ResortGroup.SITES.get(id, {}) as Dictionary).get("geo", Vector2.ZERO)
	return _offset + world_frac(g) * VB * _scale


func _update_texture() -> void:
	var px: float = AltitudeTheme.units_per_pt(get_viewport()) * ui_scale if is_inside_tree() else 1.0
	var full: Vector2 = VB * _scale * px
	var cap: float = minf(1.0, 2000.0 / maxf(full.x, full.y))
	var key: Vector2i = Vector2i(maxi(64, int(full.x * cap)), maxi(64, int(full.y * cap)))
	if key == _tex_key and _tex != null:
		return
	_tex_key = key
	_tex = WaitingRoomView._svg_texture(WORLD_SVG if view == "world" else MAP_SVG, "", key)


func _draw_map() -> void:
	var c: Control = _map
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("e9e4d8"))
	if _tex != null:
		c.draw_texture_rect(_tex, Rect2(_offset, VB * _scale), false)
	# Fondu bas de l'affiche vers le bois (la liste se pose dessus).
	var h: float = 40.0
	var y0: float = c.size.y - h
	c.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(c.size.x, y0), Vector2(c.size.x, c.size.y), Vector2(0, c.size.y)]),
		PackedColorArray([Color(WOOD, 0.0), Color(WOOD, 0.0), Color(WOOD, 0.55), Color(WOOD, 0.55)]))
	if view == "world":
		for id: String in map_ids():
			var g: Vector2 = geo_pt(id)
			c.draw_line(g, pin_pt(id), Color(AltitudeTheme.INK, 0.55), 1.5, true)
			c.draw_circle(g, 3.5, AltitudeTheme.ALPINE_RED if group.is_open(id) else AltitudeTheme.INK)
			c.draw_arc(g, 3.5, 0.0, TAU, 12, AltitudeTheme.CREAM, 1.2, true)
	_draw_transport(c)
	for id: String in map_ids():
		_draw_pin(c, id)


## Étape 15 : lignes de train du massif (tirets crème sur trait rouge alpin, comme une voie sur l'affiche).
func _draw_transport(c: Control) -> void:
	if view == "world" or group == null:
		return
	var gt: GroupTransport = group.transport
	if gt.airport > 0:
		var ap: Vector2 = _offset + GroupTransport.AIRPORT_MAP * VB * _scale
		for sid: Variant in gt.air_links:
			var sp: Vector2 = pin_pt(String(sid))
			var n2: int = int(ap.distance_to(sp) / 8.0)
			for i2: int in n2:
				if i2 % 2 == 0:
					c.draw_line(ap.lerp(sp, float(i2) / float(n2)), ap.lerp(sp, float(i2 + 1) / float(n2)), AltitudeTheme.BRASS_DARK, 2.5, true)
		c.draw_circle(ap, 13.0, AltitudeTheme.INK)
		c.draw_arc(ap, 13.0, 0.0, TAU, 20, AltitudeTheme.CREAM, 1.6, true)
		# Avion stylisé (fuselage, ailes, dérive) : forme doublée du mot « Aéroport ».
		c.draw_line(ap + Vector2(0, -8), ap + Vector2(0, 8), AltitudeTheme.CREAM, 2.4, true)
		c.draw_colored_polygon(PackedVector2Array([ap + Vector2(-8, 1), ap + Vector2(0, -3), ap + Vector2(8, 1), ap + Vector2(0, 1)]), AltitudeTheme.CREAM)
		c.draw_colored_polygon(PackedVector2Array([ap + Vector2(-3.5, 7.5), ap + Vector2(0, 5), ap + Vector2(3.5, 7.5)]), AltitudeTheme.CREAM)
		c.draw_string(c.get_theme_default_font(), ap + Vector2(-45, 30), "Aéroport", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 13, AltitudeTheme.INK)
	for p: Array in group.transport.links:
		var a: Vector2 = pin_pt(String(p[0]))
		var b: Vector2 = pin_pt(String(p[1]))
		c.draw_line(a, b, AltitudeTheme.ALPINE_RED, 5.0, true)
		var n: int = int(a.distance_to(b) / 10.0)
		for i: int in n:
			if i % 2 == 0:
				c.draw_line(a.lerp(b, float(i) / float(n)), a.lerp(b, float(i + 1) / float(n)), AltitudeTheme.CREAM, 2.0, true)


func _draw_pin(c: Control, id: String) -> void:
	var p: Vector2 = pin_pt(id)
	var open: bool = group.is_open(id)
	var sel: bool = id == selected
	var r: float = 15.0 if sel else 13.0
	c.draw_circle(p + Vector2(0, 2.5), r + 2.0, Color(0.1, 0.07, 0.04, 0.28))
	c.draw_circle(p, r + 2.5, AltitudeTheme.BRASS if sel else AltitudeTheme.SNOW_WHITE)
	c.draw_circle(p, r, AltitudeTheme.ALPINE_RED if open else AltitudeTheme.SLATE_SOFT)
	if open:
		# Drapeau : mât et fanion crème.
		c.draw_line(p + Vector2(-4, 7), p + Vector2(-4, -8), AltitudeTheme.CREAM, 2.0)
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-3, -8), p + Vector2(7, -4.5), p + Vector2(-3, -1)]), AltitudeTheme.CREAM)
	else:
		# Cadenas.
		c.draw_arc(p + Vector2(0, -2), 4.2, PI, TAU, 10, AltitudeTheme.CREAM, 1.8)
		c.draw_rect(Rect2(p + Vector2(-5.5, -2), Vector2(11, 8.5)), AltitudeTheme.CREAM)
		c.draw_circle(p + Vector2(0, 2), 1.4, AltitudeTheme.SLATE_SOFT)


func _on_map_input(event: InputEvent) -> void:
	var pos: Vector2 = Vector2.INF
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		pos = (event as InputEventScreenTouch).position
	if pos == Vector2.INF:
		return
	for id: String in map_ids():
		if pos.distance_to(pin_pt(id)) < 30.0:
			if view == "world" and id == ResortGroup.ORIGIN:
				set_view("massif")   # le massif d'origine s'ouvre sur sa propre carte
				return
			select(id)
			return


## Met une station en avant (pastille dorée, carte amenée en vue).
func select(id: String) -> void:
	selected = id
	refresh()
	_show_card.call_deferred(id)


func _show_card(id: String) -> void:
	if _list == null:
		return
	var card: Control = _list.get_node_or_null("Card_" + id) as Control
	if card != null and not card.is_queued_for_deletion():
		_list_scroll.ensure_control_visible(card)


func close() -> void:
	if not is_inside_tree():
		queue_free()
		return
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw: Tween = create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		closed.emit()
		queue_free())


# --- Liste ------------------------------------------------------------------------------------------

func refresh() -> void:
	if _list == null:
		return
	_treasury.text = "Trésorerie du groupe · %s\u00A0€" % Hud.format_thousands(group.treasury)
	for id: String in _pin_labels:
		var nm: String = group.display_name(id)
		if view == "world":
			nm = ("Ton massif" if id == ResortGroup.ORIGIN else nm) + "\n" + ResortGroup.region_of(id)
		(_pin_labels[id] as Label).text = nm
	for ch: Node in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	var w: float = _list.custom_minimum_size.x
	var rank: Array[String] = group.ranking()
	if group.open.size() > 1:
		_list.add_child(_section("Classement du groupe · revenus cumulés %s\u00A0€" % Hud.format_thousands(group.total_revenue())))
		if not group.earnings.is_empty():
			var tot: Label = make_label("Gains du groupe · %s" % ResortGroup.per_minute_text(group.total_earnings_per_minute()), "StrongLabel")
			tot.name = "GroupEarnings"
			_list.add_child(tot)
	for id: String in rank:
		if view == "world" or not ResortGroup.is_world(id):
			_list.add_child(_open_card(id, rank.find(id) + 1, w))
	var locked: Array[String] = []
	for id: String in map_ids():
		if not group.is_open(id):
			locked.append(id)
	if not locked.is_empty():
		_list.add_child(_section("Stations à ouvrir dans le monde" if view == "world" else "Sites à ouvrir"))
		for id: String in locked:
			_list.add_child(_locked_card(id, w))
	if _map != null:
		_map.queue_redraw()


func _section(text: String) -> Label:
	var l: Label = make_label(text.to_upper(), "SoftLabel")
	l.add_theme_font_size_override("font_size", 12)
	return l


func _card(id: String) -> Array:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	card.name = "Card_" + id
	if id == selected:
		var sb: StyleBox = root.theme.get_stylebox("panel", "CardPanel") if root.theme != null else null
		if sb is StyleBoxFlat:
			var hl: StyleBoxFlat = (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			hl.border_color = AltitudeTheme.BRASS
			hl.set_border_width_all(2)
			card.add_theme_stylebox_override("panel", hl)
	var v: VBoxContainer = make_vbox(6)
	card.add_child(v)
	return [card, v]


func _alt_text(id: String) -> String:
	var inf: Dictionary = ResortGroup.info(id)
	return "Village %s m · sommet %s m" % [Hud.format_thousands(int(inf.get("village_alt", 0))),
		Hud.format_thousands(int(inf.get("top_alt", 0)))]


func _open_card(id: String, place: int, w: float) -> PanelContainer:
	var cv: Array = _card(id)
	var card: PanelContainer = cv[0]
	var v: VBoxContainer = cv[1]
	var top: HBoxContainer = make_hbox(8)
	v.add_child(top)
	if group.open.size() > 1:
		var n: Label = make_label("%d" % place, "StrongLabel")
		n.add_theme_color_override("font_color", AltitudeTheme.BRASS_DARK)
		top.add_child(n)
	if _renaming == id:
		var le: LineEdit = LineEdit.new()
		le.name = "NameEdit"
		le.text = group.display_name(id)
		le.max_length = ResortGroup.NAME_MAX
		le.custom_minimum_size = Vector2(0, TOUCH_MIN)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.select_all_on_focus = true
		le.text_submitted.connect(func(t: String) -> void: _finish_rename(id, t))
		top.add_child(le)
		var ok: Button = make_button("OK", "PrimaryButton")
		ok.pressed.connect(func() -> void: _finish_rename(id, le.text))
		top.add_child(ok)
		le.grab_focus.call_deferred()
	else:
		var t: Label = make_label(group.display_name(id) + ((" · " + ResortGroup.region_of(id)) if ResortGroup.is_world(id) else ""), "StrongLabel")
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		top.add_child(make_stars(group.station_tier(id), 15.0))
	v.add_child(make_wrapped(_alt_text(id), "SoftLabel", w - 64.0))
	var st: Dictionary = group.stats.get(id, {}) as Dictionary
	var facts: String = "Revenus cumulés %s\u00A0€" % Hud.format_thousands(int(group.revenue.get(id, 0)))
	if st.has("money"):
		facts += " · trésorerie %s\u00A0€" % Hud.format_thousands(int(st["money"]))
	v.add_child(make_wrapped(facts, "BodyLabel", w - 64.0))
	if group.earnings.has(id):
		var epm: float = group.earnings_per_minute(id)
		var gl: Label = make_label("Gains %s · moyenne des %d derniers jours" % [ResortGroup.per_minute_text(epm),
			(group.earnings[id] as Array).size()], "NegativeLabel" if epm < 0.0 else "SoftLabel")
		gl.name = "Earnings_" + id
		v.add_child(gl)
	var row: HBoxContainer = make_hbox(8)
	v.add_child(row)
	if id == current_site:
		var here: Label = make_label("Station en cours", "SoftLabel")
		here.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(here)
	else:
		var play: Button = make_button("Jouer", "PrimaryButton", Vector2(0.0, TOUCH_MIN))
		play.name = "Play_" + id
		play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		play.pressed.connect(func() -> void: play_requested.emit(id))
		row.add_child(play)
	if _renaming != id:
		var rn: Button = make_button("Renommer", "Button", Vector2(0.0, TOUCH_MIN))
		rn.name = "Rename_" + id
		rn.pressed.connect(func() -> void:
			_renaming = id
			refresh())
		row.add_child(rn)
	if id == current_site:
		v.add_child(_transfer_row())
		var n: int = group.chains.outlets_at(id).size()
		var ch: Button = make_button("Enseignes · %d établissement%s ici" % [n, "s" if n > 1 else ""] if n > 0 else "Enseignes : salons de thé et restaurants",
			"Button", Vector2(0.0, TOUCH_MIN))
		ch.name = "Chains"
		ch.pressed.connect(func() -> void: chains_requested.emit())
		v.add_child(ch)
		var nl: int = group.transport.links_of(id).size()
		var tb: Button = make_button("Trains · %d ligne%s" % [nl, "s" if nl > 1 else ""] if nl > 0 else "Accès : gare, lignes de train",
			"Button", Vector2(0.0, TOUCH_MIN))
		tb.name = "Transport"
		tb.pressed.connect(func() -> void: transport_requested.emit())
		v.add_child(tb)
	return card


func _transfer_row() -> VBoxContainer:
	var row: VBoxContainer = make_vbox(6)
	var dep: Button = make_button("Verser %s\u00A0€ au groupe" % Hud.format_thousands(STEP), "Button", Vector2(0.0, TOUCH_MIN))
	dep.name = "Deposit"
	dep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dep.disabled = station_money < STEP
	dep.tooltip_text = "De la station vers le groupe"
	dep.pressed.connect(func() -> void: transfer_requested.emit(STEP))
	row.add_child(dep)
	var wd: Button = make_button("Reprendre %s\u00A0€ au groupe" % Hud.format_thousands(STEP), "Button", Vector2(0.0, TOUCH_MIN))
	wd.name = "Withdraw"
	wd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wd.disabled = group.treasury < STEP
	wd.tooltip_text = "Du groupe vers la station"
	wd.pressed.connect(func() -> void: transfer_requested.emit(-STEP))
	row.add_child(wd)
	return row


func _finish_rename(id: String, text: String) -> void:
	_renaming = ""
	if group.rename(id, text):
		group_changed.emit()
	refresh()


func _locked_card(id: String, w: float) -> PanelContainer:
	var cv: Array = _card(id)
	var card: PanelContainer = cv[0]
	var v: VBoxContainer = cv[1]
	var s: Dictionary = ResortGroup.SITES[id]
	var top: HBoxContainer = make_hbox(8)
	var t: Label = make_label(group.display_name(id), "StrongLabel")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(make_label("%s\u00A0€" % Hud.format_thousands(int(s["price"])), "StrongLabel"))
	v.add_child(top)
	v.add_child(make_wrapped(String(ResortGroup.info(id).get("pitch", s.get("pitch", ""))), "BodyLabel", w - 64.0))
	v.add_child(make_wrapped(_alt_text(id), "SoftLabel", w - 64.0))
	if ResortGroup.is_world(id):
		var pm: Label = make_label("%s · gains attendus %s" % [ResortGroup.region_of(id), ResortGroup.per_minute_text(group.shown_per_minute(id))], "StrongLabel")
		pm.name = "Potential_" + id
		v.add_child(pm)
	var need: String = "Condition : %s à %s · prix payé par le groupe" % [group.display_name(ResortGroup.ORIGIN),
		ResortGroup.tier_label(int(s["tier"]))]
	v.add_child(make_wrapped(need, "SoftLabel", w - 64.0))
	var why: String = group.open_block_reason(id)
	if _confirm == id and why == "":
		v.add_child(make_wrapped("Ouvrir %s pour %s\u00A0€ ? La somme est prélevée sur la trésorerie du groupe."
			% [group.display_name(id), Hud.format_thousands(int(s["price"]))], "BodyLabel", w - 64.0))
		var row: HBoxContainer = make_hbox(8)
		var ok: Button = make_button("Confirmer", "PrimaryButton", Vector2(0.0, TOUCH_MIN))
		ok.name = "ConfirmOpen_" + id
		ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ok.pressed.connect(func() -> void: confirm_open(id))
		row.add_child(ok)
		var no: Button = make_button("Annuler", "Button", Vector2(0.0, TOUCH_MIN))
		no.pressed.connect(func() -> void:
			_confirm = ""
			refresh())
		row.add_child(no)
		v.add_child(row)
	else:
		if why != "":
			var l: Label = make_wrapped(why, "SoftLabel", w - 64.0)
			l.add_theme_color_override("font_color", NEGATIVE)
			v.add_child(l)
		var op: Button = make_button("Ouvrir", "PrimaryButton", Vector2(0.0, TOUCH_MIN))
		op.name = "Open_" + id
		op.disabled = why != ""
		op.pressed.connect(func() -> void:
			_confirm = id
			selected = id
			refresh())
		v.add_child(op)
	return card


## Ouverture confirmée : le groupe paie, la station apparaît (Jouer).
func confirm_open(id: String) -> bool:
	_confirm = ""
	var ok: bool = group.open_site(id)
	if ok:
		selected = id
		group_changed.emit()
	refresh()
	return ok
