class_name Hud
extends Control
## Interface en portrait : barre du haut (trésorerie, patrimoine, date, vitesse), objectif, barre d'onglets
## (Marché, Mes biens, Banque, Chantiers, Station), feuille coulissante pour les fiches, bandeaux d'actualité,
## bilan mensuel. Les fiches sont construites par Pages.

signal speed_changed(speed: int)
signal focus_building(id: int)
signal film_asked
signal travel_asked(to: int)                    ## partir pour un autre village du groupe
signal link_seen(kind: String)                 ## montrer une liaison du village sur la carte 3D
signal party_seen                              ## montrer la fête en cours sur la carte 3D
signal site_seen(sector: int)                   ## montrer un secteur sur la carte 3D
signal time_jumped                             ## jours passés d'un coup (vente aux enchères)
signal site_asked(item: String, parcel: int)   ## ouvrir Construire sur une parcelle, entreprise déjà choisie

const TABS: Array[Array] = [["market", "Marché", "market"], ["mine", "Mes biens", "keys"], ["bank", "Banque", "bank"],
	["works", "Chantiers", "crane"], ["station", "Station", "mountain"]]

var game: Game
var pages: Pages
var markers: Markers
var safe_top: float = 0.0
var safe_bottom: float = 0.0
var speed: int = 1

var _top: PanelContainer
var _cash: Label
var _worth: Label
var _date: Label
var _season: Label
var _rank: Label
var _speed_btns: Array[Button] = []
var _objective: PanelContainer
var _obj_label: Label
var _obj_hint: Label
var _obj_kick: Label
var _obj_star: Icon
var _obj_info: Icon
var _obj_go: Button
## Parcours guidé du Hameau (ui/guide.gd), posé par scenes/main.gd.
var guide: Guide
var _tabbar: PanelContainer
var _tab_btns: Array[Button] = []
var _sheet: PanelContainer
var _sheet_title: Label
var _sheet_sub: Label
var _back_btn: Button
var _scroll: ScrollContainer
var _body: VBoxContainer
var _stack: Array[Dictionary] = []
var _toasts: VBoxContainer
var _modal: Control
var _dirty: bool = false
var _refresh_cd: float = 0.0
var _sheet_tween: Tween
var _layer_btn: Button
var compass: Compass
var map: RegionMap        ## carte de la région ouverte (le temps est alors arrêté)
var _map_btn: Button
var hall: AuctionHall     ## salle des ventes ouverte (le temps est alors arrêté)
var _sale_btn: Button        ## pastille « vente aux enchères » sur la carte
var _obj_face: Panel          ## portrait de Victoire dans le bandeau
var _obj_steps: Control       ## neuf étapes du parcours
var _life_btn: Button        ## pastille « fête en cours » ou « imprévu »
var _hold_report: bool = false
var _held_report: Dictionary = {}   ## bilan arrivé pendant un saut au jour de la vente, montré en sortant de la salle
var _compass_floor: float = -1.0
var _sheet_pad: Control
var _pop_btn: Button   ## Hameau : habitants et humeur, ouvre la fiche Habitants
var _pop_label: Label
var sound: Sound
## Défilement tactile maison de la feuille (le ScrollContainer ne défile pas quand le doigt part d'un bouton).
var _drag_on: bool = false
var _drag_mode: int = 0  # 0 indécis, 1 défilement liste, 2 poignée (agrandir / réduire)
var _drag_start: Vector2 = Vector2.ZERO
var _drag_scroll0: float = 0.0
var _drag_last_y: float = 0.0
var _drag_last_t: float = 0.0
var _fling_v: float = 0.0
var _scroll_quiet: float = 0.0
var _expanded: bool = false
var _cancelling: bool = false
var _swallow_touch: bool = false


func setup(g: Game) -> void:
	game = g
	theme = Kit.build_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages = Pages.new(self, g)
	markers = Markers.new()
	markers.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(markers)
	_build_top()
	_build_objective()
	_build_toasts()
	_build_sheet()
	_build_tabbar()
	_build_layer_btn()
	g.changed.connect(_on_changed)
	g.news_added.connect(_on_news)
	g.month_closed.connect(_on_month)
	refresh_bar()


func set_safe(top: float, bottom: float) -> void:
	safe_top = top
	safe_bottom = bottom
	_layout()


func _layout() -> void:
	# Grands textes : l'écran compte moins de points de large, le bandeau se resserre pour garder les trois vitesses.
	var tight: bool = size.x < 372.0
	_cash.add_theme_font_size_override("font_size", 18 if tight else 21)
	_worth.add_theme_font_size_override("font_size", 15 if tight else 17)
	if game.city != null and tight == _pop_label.text.contains("%"):
		refresh_bar.call_deferred()
	(_cash.get_parent().get_parent() as HBoxContainer).add_theme_constant_override("separation", 6 if tight else 10)
	for sb: Button in _speed_btns:
		sb.custom_minimum_size = Vector2(38.0 if tight else 44.0, 44.0)
	_top.position = Vector2(10.0, safe_top + 8.0)
	_top.size = Vector2(size.x - 20.0, 0.0)
	_objective.position = Vector2(10.0, _top.position.y + _top.size.y + 6.0)
	if _obj_face.visible:
		_obj_label.custom_minimum_size.x = size.x - 98.0 - ((_obj_go.get_combined_minimum_size().x + 8.0) if _obj_go.visible else 0.0)
	_obj_hint.custom_minimum_size.x = size.x - 46.0 - (56.0 if _obj_face.visible else 0.0) - ((_obj_go.get_combined_minimum_size().x + 8.0) if _obj_go.visible else 0.0)
	_objective.size = Vector2(size.x - 20.0, 0.0)
	_place_sale()
	_toasts.size = Vector2(size.x - 28.0, 0.0)
	var tab_h: float = 62.0 + safe_bottom
	_tabbar.position = Vector2(10.0, size.y - tab_h - 2.0)
	_tabbar.size = Vector2(size.x - 20.0, 60.0)
	if _sheet_pad != null:
		_sheet_pad.custom_minimum_size.y = tab_h + 4.0
	_layer_btn.position = Vector2(size.x - 12.0 - _layer_btn.size.x, size.y - tab_h - 12.0 - _layer_btn.size.y)
	_map_btn.position = Vector2(_layer_btn.position.x + _layer_btn.size.x - _map_btn.size.x, _layer_btn.position.y - 8.0 - _map_btn.size.y)
	if _compass_floor < 0.0:
		place_compass(-1.0)
	var sh_h: float = _sheet_height()
	_sheet.size = Vector2(size.x, sh_h)
	if _sheet.visible and (_sheet_tween == null or not _sheet_tween.is_running()):
		_sheet.position = Vector2(0.0, size.y - sh_h)


## Boussole au-dessus des boutons ronds, ou au-dessus du bandeau Construire (`floor_y`).
func place_compass(floor_y: float) -> void:
	_compass_floor = floor_y
	_layer_btn.visible = floor_y < 0.0
	_map_btn.visible = floor_y < 0.0 and game.region != null
	_sync_sale()
	_sync_life()
	compass.position = Vector2(size.x - 12.0 - compass.size.x, (floor_y if floor_y >= 0.0 else (_map_btn if game.region != null else _layer_btn).position.y - 10.0) - compass.size.y)


func _sheet_height() -> float:
	var tab_h: float = 62.0 + safe_bottom
	if _expanded:
		return maxf(360.0, size.y - safe_top - 64.0)
	return clampf(size.y * 0.52, 360.0, size.y - 150.0) + tab_h


## Agrandit la feuille presque en plein écran (ou la remet à mi-hauteur).
func set_sheet_expanded(on: bool) -> void:
	if on == _expanded:
		return
	_expanded = on
	var h: float = _sheet_height()
	if _sheet_tween != null:
		_sheet_tween.kill()
	_sheet_tween = create_tween().set_parallel(true)
	_sheet_tween.tween_property(_sheet, "size:y", h, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_sheet_tween.tween_property(_sheet, "position:y", size.y - h, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func is_sheet_expanded() -> bool:
	return _expanded


func _input(event: InputEvent) -> void:
	if _cancelling:
		return
	if _sheet == null or not _sheet.visible or _modal != null:
		_drag_on = false
		return
	# Les évènements tactiles bruts suivent leurs équivalents souris émulés : pendant un glissé
	# on les avale aussi, sinon boutons et ScrollContainer réagissent quand même.
	if event is InputEventScreenDrag:
		if _drag_on and _drag_mode != 0:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if not (event as InputEventScreenTouch).pressed and _swallow_touch:
			_swallow_touch = false
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			var r: Rect2 = _sheet.get_global_rect()
			if not r.has_point(mb.position):
				return
			var hov: Control = get_viewport().gui_get_hovered_control()
			if hov is Slider or hov is LineEdit:
				return
			_drag_on = true
			_drag_mode = 0
			_fling_v = 0.0
			_drag_start = mb.position
			_drag_scroll0 = float(_scroll.scroll_vertical)
			_drag_last_y = mb.position.y
			_drag_last_t = Time.get_ticks_msec() / 1000.0
		elif _drag_on:
			_drag_on = false
			_swallow_touch = _drag_mode != 0
			if _drag_mode == 1:
				get_viewport().set_input_as_handled()
				_scroll_quiet = 0.8
			elif _drag_mode == 2:
				get_viewport().set_input_as_handled()
				var dy: float = mb.position.y - _drag_start.y
				if dy < -30.0:
					set_sheet_expanded(true)
				elif dy > 30.0:
					if _expanded:
						set_sheet_expanded(false)
					else:
						close_sheet()
			elif _in_grip(_drag_start):
				set_sheet_expanded(not _expanded)
			_drag_mode = 0
	elif event is InputEventMouseMotion and _drag_on:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var d: Vector2 = mm.position - _drag_start
		if _drag_mode == 0 and absf(d.y) > 10.0 and absf(d.y) > absf(d.x):
			_drag_mode = 2 if _in_header(_drag_start) else 1
			_cancel_gui_press()
		if _drag_mode == 1:
			_scroll.scroll_vertical = int(_drag_scroll0 - d.y)
			var t: float = Time.get_ticks_msec() / 1000.0
			var dt: float = maxf(t - _drag_last_t, 0.001)
			_fling_v = lerpf(_fling_v, -(mm.position.y - _drag_last_y) / dt, 0.5)
			_drag_last_y = mm.position.y
			_drag_last_t = t
			_scroll_quiet = 0.8
		if _drag_mode != 0:
			get_viewport().set_input_as_handled()


func is_dragging() -> bool:
	return _drag_on and _drag_mode == 1


func _in_header(p: Vector2) -> bool:
	return p.y < _scroll.get_global_rect().position.y


func _in_grip(p: Vector2) -> bool:
	return p.y < _sheet.get_global_rect().position.y + 18.0


## Annule l'appui en cours sur un bouton de la liste : un faux glissé puis un faux relâchement
## hors écran font perdre le focus souris au bouton, qui ne se déclenchera donc pas.
func _cancel_gui_press() -> void:
	var far: Vector2 = Vector2(-4000.0, -4000.0)
	var mv: InputEventMouseMotion = InputEventMouseMotion.new()
	mv.position = far
	mv.global_position = far
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	ev.position = Vector2(-4000.0, -4000.0)
	ev.global_position = ev.position
	_cancelling = true
	get_viewport().push_input(mv, true)
	get_viewport().push_input(ev, true)
	_cancelling = false


func _build_layer_btn() -> void:
	_layer_btn = Kit.button("Prix au m²", "Ghost")
	_layer_btn.toggle_mode = true
	_layer_btn.custom_minimum_size = Vector2(ROUND, ROUND)
	var sb: StyleBoxFlat = Kit.glass(23, 10.0)
	for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		_layer_btn.add_theme_color_override(fc, Color.WHITE)
	_layer_btn.add_theme_font_size_override("font_size", 14)
	_layer_btn.add_theme_stylebox_override("normal", sb)
	_layer_btn.add_theme_stylebox_override("hover", sb)
	_layer_btn.toggled.connect(_on_layer_toggled)
	_layer_icon = _round_icon(_layer_btn, "layers")
	add_child(_layer_btn)
	move_child(_layer_btn, markers.get_index() + 1)
	_map_btn = Kit.button("", "Ghost", open_map)
	_map_btn.custom_minimum_size = Vector2(ROUND, ROUND)
	_map_btn.tooltip_text = "Carte de la région"
	for st: String in ["normal", "hover", "pressed"]:
		_map_btn.add_theme_stylebox_override(st, sb)
	for fc2: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		_map_btn.add_theme_color_override(fc2, Color.WHITE)
	_map_btn.add_theme_font_size_override("font_size", 14)
	_round_icon(_map_btn, "map")
	add_child(_map_btn)
	move_child(_map_btn, markers.get_index() + 1)
	_sale_btn = Button.new()
	_sale_btn.focus_mode = Control.FOCUS_NONE
	_sale_btn.theme_type_variation = "Ghost"
	_sale_btn.visible = false
	var sale_box: StyleBoxFlat = Kit.flat(Color("7A1E25"), 22, Color("F2C46B"), 2, 10.0)
	sale_box.content_margin_left = 38.0
	sale_box.content_margin_right = 14.0
	sale_box.shadow_color = Color(0.02, 0.05, 0.10, 0.3)
	sale_box.shadow_size = 8
	for sst: String in ["normal", "hover", "pressed"]:
		_sale_btn.add_theme_stylebox_override(sst, sale_box)
	for sfc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_sale_btn.add_theme_color_override(sfc, Color.WHITE)
	_sale_btn.add_theme_font_size_override("font_size", 14)
	var gavel: Icon = Icon.make("gavel", Color("F2C46B"), 20.0)
	gavel.position = Vector2(12, 12)
	gavel.size = Vector2(20, 20)
	_sale_btn.add_child(gavel)
	_sale_btn.pressed.connect(open_sale)
	_life_btn = Button.new()
	_life_btn.focus_mode = Control.FOCUS_NONE
	_life_btn.theme_type_variation = "Ghost"
	_life_btn.visible = false
	var life_box: StyleBoxFlat = Kit.flat(Color("1F3A63"), 22, Color("F2C46B"), 2, 10.0)
	life_box.content_margin_left = 16.0
	life_box.content_margin_right = 16.0
	for lst: String in ["normal", "hover", "pressed"]:
		_life_btn.add_theme_stylebox_override(lst, life_box)
	for lfc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_life_btn.add_theme_color_override(lfc, Color.WHITE)
	_life_btn.add_theme_font_size_override("font_size", 14)
	_life_btn.set_meta("life", "chip")
	_life_btn.pressed.connect(func() -> void:
		_stack.clear()
		if game.life.pending(game).is_empty():
			show_party()
		else:
			open_page("life", -1, {}))
	add_child(_life_btn)
	move_child(_life_btn, markers.get_index() + 1)
	_objective.resized.connect(_place_sale)
	add_child(_sale_btn)
	move_child(_sale_btn, markers.get_index() + 1)
	compass = Compass.new()
	add_child(compass)
	move_child(compass, markers.get_index() + 1)


## Val Sorbier : prix au m² oui / non. Hameau : chaque appui passe au calque suivant (prix, satisfaction,
## demande, aucun).
func _on_layer_toggled(on: bool) -> void:
	if game.city == null:
		markers.layer = "price" if on else ""
	else:
		var order: Array[String] = ["", "price", "sat", "demand"]
		markers.layer = order[(order.find(markers.layer) + 1) % order.size()]
		_layer_btn.set_pressed_no_signal(markers.layer != "")
	_sync_layer_btn()
	markers.queue_redraw()


## Bouton rond tant qu'aucun calque n'est affiché ; il s'allonge pour nommer le calque en cours.
func _sync_layer_btn() -> void:
	var t: String = {"": "", "price": "Prix au m²", "sat": "Satisfaction", "demand": "Demande"}[markers.layer]
	_layer_btn.tooltip_text = "Calques" if game.city != null else "Prix au m²"
	if _layer_btn.text == t:
		return
	_layer_btn.text = t
	_layer_icon.visible = t == ""
	_layer_btn.size = Vector2.ZERO
	_layer_btn.reset_size()
	_layout()


const ROUND: float = 46.0
var _layer_icon: Icon


func _round_icon(b: Button, id: String) -> Icon:
	var ic: Icon = Icon.make(id, Color.WHITE, 22.0)
	ic.size = Vector2(22.0, 22.0)
	ic.position = Vector2(ROUND - 22.0, ROUND - 22.0) * 0.5
	b.add_child(ic)
	return ic


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _top != null:
		_layout()


func sheet_top() -> float:
	return _sheet.position.y if _sheet.visible else _tabbar.position.y


# =============================================================================================
# Barre du haut
# =============================================================================================

func _build_top() -> void:
	_top = Kit.card("Bar")
	add_child(_top)
	var v: VBoxContainer = Kit.vbox(2)
	_top.add_child(v)
	# Toucher le bandeau ouvre « Mon patrimoine » (les boutons de vitesse gardent leur rôle).
	_top.mouse_filter = Control.MOUSE_FILTER_STOP
	_top.gui_input.connect(func(e: InputEvent) -> void:
		var mb: InputEventMouseButton = e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _modal == null:
			_stack.clear()
			open_page("wealth", -1, {}))
	var row: HBoxContainer = Kit.hbox(10)
	v.add_child(row)
	var c1: VBoxContainer = Kit.vbox(0)
	c1.add_child(_mist("TRÉSORERIE"))
	_cash = Kit.label("", "Value")
	_cash.add_theme_font_size_override("font_size", 21)
	c1.add_child(_cash)
	row.add_child(c1)
	var c2: VBoxContainer = Kit.vbox(0)
	c2.add_child(_mist("PATRIMOINE  ›"))
	_worth = Kit.label("", "Value")
	_worth.add_theme_color_override("font_color", Color.WHITE)
	_worth.add_theme_font_size_override("font_size", 17)
	c2.add_child(_worth)
	row.add_child(c2)
	row.add_child(Kit.spacer())
	var speed_box: PanelContainer = PanelContainer.new()
	speed_box.add_theme_stylebox_override("panel", Kit.flat(Color(1, 1, 1, 0.10), 16, Color(0, 0, 0, 0), 0, 0.0))
	speed_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var speeds: HBoxContainer = Kit.hbox(0)
	speed_box.add_child(speeds)
	for i: int in 3:
		var b: Button = Button.new()
		b.theme_type_variation = "Ghost"
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(44, 44)
		b.focus_mode = Control.FOCUS_NONE
		for sp: String in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(sp, Kit.flat(Color.WHITE, 16, Color(0, 0, 0, 0), 0, 6.0))
		var ic: Icon = Icon.make(["pause", "play", "fast"][i], Kit.INK, 18.0)
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		b.add_child(ic)
		var idx: int = [0, 1, 2][i]
		b.set_meta("guide_speed", idx)
		b.pressed.connect(func() -> void: set_speed(idx))
		speeds.add_child(b)
		_speed_btns.append(b)
	row.add_child(speed_box)
	var row2: HBoxContainer = Kit.hbox(6)
	v.add_child(row2)
	_date = Kit.label("", "Small")
	_date.add_theme_color_override("font_color", Color.WHITE)
	row2.add_child(_date)
	_season = _mist("")
	row2.add_child(_season)
	row2.add_child(Kit.spacer())
	# Hameau : habitants et humeur (toucher : fiche Habitants).
	_pop_btn = Button.new()
	_pop_btn.theme_type_variation = "Ghost"
	_pop_btn.focus_mode = Control.FOCUS_NONE
	_pop_btn.custom_minimum_size = Vector2(0, 30)
	var psb: StyleBoxFlat = Kit.flat(Color(1, 1, 1, 0.12), 15, Color(0, 0, 0, 0), 0, 0.0)
	psb.content_margin_left = 10.0
	psb.content_margin_right = 10.0
	for st: String in ["normal", "hover", "pressed"]:
		_pop_btn.add_theme_stylebox_override(st, psb)
	_pop_label = Kit.label("", "Small")
	_pop_label.add_theme_color_override("font_color", Color.WHITE)
	_pop_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pop_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pop_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pop_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop_btn.add_child(_pop_label)
	_pop_btn.tooltip_text = "Habitants"
	_pop_btn.pressed.connect(func() -> void: PagesCity.show_people(self, game))
	_pop_btn.visible = false
	row2.add_child(_pop_btn)
	_rank = Kit.label("", "Brass")
	_rank.add_theme_color_override("font_color", Kit.BRASS)
	row2.add_child(_rank)
	_top.gui_input.connect(func(e: InputEvent) -> void: pass)


func _mist(text: String) -> Label:
	var l: Label = Kit.label(text, "Caption")
	l.add_theme_color_override("font_color", Kit.MIST)
	return l


func set_speed(s: int) -> void:
	speed = s
	for i: int in _speed_btns.size():
		_speed_btns[i].set_pressed_no_signal(i == s)
		(_speed_btns[i].get_child(0) as Icon).set_icon(["pause", "play", "fast"][i], Kit.INK if i == s else Color.WHITE)
	speed_changed.emit(s)


## La pastille des enchères se pose sous l'objectif ; les bandeaux commencent dessous.
func _place_sale() -> void:
	var y: float = _objective.position.y + _objective.size.y
	_sale_btn.position = Vector2(12.0, y + 8.0)
	_life_btn.position = Vector2(12.0, y + (60.0 if _sale_btn.visible else 8.0))
	_toasts.position = Vector2(14.0, y + 6.0 + (54.0 if _sale_btn.visible else 0.0) + (54.0 if _life_btn.visible else 0.0))


## Voir la fête ou la course en cours : la fiche se ferme et la caméra s'y rend.
func show_party() -> void:
	close_sheet()
	party_seen.emit()


func _sync_life() -> void:
	var was: bool = _life_btn.visible
	var e: Dictionary = game.life.running(game) if game.city != null else {}
	_life_btn.visible = _compass_floor < 0.0 and not e.is_empty() and not (guide != null and guide.in_tutorial())
	if was != _life_btn.visible:
		_layout.call_deferred()
	if not _life_btn.visible:
		return
	_life_btn.text = "Imprévu : à vous de décider" if not game.life.pending(game).is_empty() else String(Life.event(String(e["id"]))["name"]) + " : voir"
	_life_btn.reset_size()
	_life_btn.size.y = 44.0


## Pastille de la vente en cours : visible tant qu'il y a une vente, sauf pendant le parcours guidé et en construction.
func _sync_sale() -> void:
	var st: String = Auctions.stage(game)
	var was: bool = _sale_btn.visible
	_sale_btn.visible = _compass_floor < 0.0 and (st in ["annonce", "vente"] or Auctions.won(game)) and not (guide != null and guide.in_tutorial())
	if was != _sale_btn.visible:
		_layout.call_deferred()
	if not _sale_btn.visible:
		return
	var left: int = game.auction_days_left()
	if Auctions.won(game):
		_sale_btn.text = "Enchères : lot à payer"
	elif st == "vente":
		_sale_btn.text = "Enchères : on vous attend"
	else:
		_sale_btn.text = "Enchères " + Auctions.day_label(game, left)
	_sale_btn.reset_size()
	_sale_btn.size.y = 44.0


func refresh_bar() -> void:
	_cash.text = Catalog.money(game.cash)
	_cash.add_theme_color_override("font_color", Color("FF8F7E") if game.cash < 0 else Color.WHITE)
	_worth.text = Catalog.money(game.group_worth())
	_map_btn.visible = game.region != null and _layer_btn.visible
	_sync_sale()
	_sync_life()
	_date.text = game.date_label()
	_season.text = "· " + game.season_label()
	_rank.text = game.rank_name().to_upper()
	_pop_btn.visible = game.city != null
	_sync_layer_btn()
	_rank.visible = game.city == null
	if game.city != null:
		var ms: int = int(game.city.people.resident_sat() * 100.0)
		_pop_label.text = ("%d hab." % game.city.pop) if size.x < 372.0 else "%d hab. · %d %%" % [game.city.pop, ms]
		_pop_btn.custom_minimum_size.x = Kit.base_font().get_string_size(_pop_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 26.0
	if game.city != null:
		_refresh_guide()
	elif game.objective < Game.OBJECTIVES.size():
		_obj_label.text = String(Game.OBJECTIVES[game.objective]["text"])
		_obj_hint.text = String(Game.OBJECTIVES[game.objective]["hint"])
	else:
		_obj_label.text = "Val Sorbier est à vous. Continuez à bâtir votre empire."
		_obj_hint.text = ""
	if game.city == null and _obj_kick.visible:
		_obj_face.visible = false
		_obj_steps.visible = false
		_obj_kick.visible = false
		_obj_go.visible = false
		_obj_star.visible = true
		_obj_info.visible = true
		call_deferred("_layout")


## Bandeau du Hameau : étape du parcours, puis mission de l'histoire, avec avancement chiffré et bouton d'action.
func _refresh_guide() -> void:
	var was: String = _obj_kick.text + _obj_label.text + _obj_hint.text + str(_obj_go.visible)
	_obj_star.visible = false
	_obj_info.visible = false
	_obj_kick.visible = true
	_obj_face.visible = true
	if _obj_label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		_obj_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # deux lignes au plus, jamais de phrase coupée
		_obj_label.max_lines_visible = 2
		_obj_label.clip_text = false
		_obj_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_obj_label.add_theme_constant_override("line_spacing", -2)
		_layout.call_deferred()
	var tut: bool = game.guide < Game.GUIDE_STEPS
	_obj_steps.visible = tut
	if tut:
		var g: Dictionary = game.guide_goal()
		_obj_kick.text = "ÉTAPE %d SUR %d" % [game.guide + 1, Game.GUIDE_STEPS] + ("  ·  +" + Catalog.money(int(g["reward"])) if int(g["reward"]) > 0 else "")
		_obj_label.text = String(g["text"])
		_obj_hint.text = game.guide_progress()
		(_obj_steps as Steps).at(game.guide, Game.GUIDE_STEPS)
	elif game.region != null:
		var s: Story = game.region.story
		var m: Dictionary = s.next_mission()
		_obj_kick.text = "L'APRÈS WALL STREET" if s.phase == Story.END else "CHAPITRE %d  ·  MISSION %d SUR %d" % [s.chapter + 1, s.done_count() + 1, s.missions().size()] if not m.is_empty() else "CHAPITRE %d  ·  %s" % [s.chapter + 1, String(s.current()["title"]).to_upper()]
		_obj_label.text = String(m["text"]) if not m.is_empty() else "Victoire vous attend" if s.waiting() else "Votre histoire continue"
		_obj_hint.text = Story.progress_text(game, String(m["id"])) if not m.is_empty() else ""
	_obj_hint.visible = _obj_hint.text != ""
	_obj_go.text = guide.go_label() if guide != null else "Y aller"
	_obj_go.visible = true
	if was != _obj_kick.text + _obj_label.text + _obj_hint.text + str(_obj_go.visible):
		_objective.reset_size()
		call_deferred("_layout")


# =============================================================================================
# Objectif
# =============================================================================================

func _build_objective() -> void:
	_objective = Kit.card("Ink")
	var st: StyleBoxFlat = Kit.flat(Color(Kit.PAPER, 0.97), 20, Kit.BRASS, 0, 8.0)
	st.shadow_color = Color(0.02, 0.05, 0.10, 0.26)
	st.shadow_size = 8
	st.shadow_offset = Vector2(0, 2)
	_objective.add_theme_stylebox_override("panel", st)
	_objective.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_objective)
	var row: HBoxContainer = Kit.hbox(8)
	_objective.add_child(row)
	_obj_face = StoryView.medal("victoire", 48.0)
	_obj_face.visible = false
	row.add_child(_obj_face)
	var v: VBoxContainer = Kit.vbox(1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	# Hameau : « ÉTAPE 2 / 9 · PRIME 2 000 € » au-dessus de la phrase de l'étape.
	_obj_kick = Kit.label("", "Caption")
	_obj_kick.add_theme_color_override("font_color", Kit.BRASS_DARK)
	_obj_kick.visible = false
	v.add_child(_obj_kick)
	var h: HBoxContainer = Kit.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	_obj_star = Icon.make("star", Kit.BRASS, 16.0)
	h.add_child(_obj_star)
	_obj_label = Kit.label("", "H2")
	_obj_label.add_theme_font_size_override("font_size", 14)
	_obj_label.clip_text = true
	_obj_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_obj_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_obj_label)
	_obj_info = Icon.make("info", Kit.SLATE_SOFT, 16.0)
	h.add_child(_obj_info)
	_obj_hint = Kit.label("", "Caption", true)
	_obj_hint.add_theme_color_override("font_color", Kit.SLATE_SOFT)
	_obj_hint.visible = false
	v.add_child(_obj_hint)
	_obj_steps = Steps.new()
	_obj_steps.custom_minimum_size = Vector2(0, 9)
	_obj_steps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_steps.visible = false
	v.add_child(_obj_steps)
	# Hameau : bouton de l'étape, qui ouvre directement la bonne fiche ou le bon outil (ui/guide.gd).
	_obj_go = Kit.button("Y aller", "Accent")
	_obj_go.custom_minimum_size = Vector2(0, 44)
	_obj_go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_obj_go.set_meta("guide_go", true)
	_obj_go.visible = false
	_obj_go.pressed.connect(func() -> void:
		if guide != null:
			guide.go())
	row.add_child(_obj_go)
	_objective.gui_input.connect(func(e: InputEvent) -> void:
		if _is_tap(e):
			if game.city != null and guide != null:
				if guide.in_tutorial() or game.region == null:
					guide.show_advice()
				else:
					_stack.clear()
					open_page("story", -1, {})
				return
			_obj_hint.visible = not _obj_hint.visible
			_objective.reset_size()
			call_deferred("_layout"))


## Bouton « Y aller » de l'étape en cours (cible du halo quand rien d'autre n'est ouvert).
func guide_button() -> Button:
	return _obj_go if _obj_go.is_visible_in_tree() else null


func _is_tap(e: InputEvent) -> bool:
	if e is InputEventMouseButton:
		var mb: InputEventMouseButton = e
		return mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed
	if e is InputEventScreenTouch:
		return not (e as InputEventScreenTouch).pressed
	return false


# =============================================================================================
# Bandeaux d'actualité
# =============================================================================================

func _build_toasts() -> void:
	_toasts = Kit.vbox(6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)


func _on_news(text: String, kind: String) -> void:
	if sound != null:
		if kind == "goal":
			sound.play("objective")
		elif text.begins_with("Acte signé") or text.begins_with("Adjugé") or text.begins_with("Vendu"):
			sound.play("purchase")
		elif text.begins_with("Chantier lancé") or text.begins_with("Permis") or text.begins_with("Travaux terminés"):
			sound.play("build", 0.8)
		elif kind == "good":
			sound.play("coins", 0.8)
	if kind == "info" and _stack.size() > 0:
		return
	# Parcours guidé du Hameau : on garde l'écran calme (annonces, rivaux, événements restent dans le journal).
	if guide != null and guide.in_tutorial() and kind in ["deal", "rival", "event"]:
		return
	if kind == "goal" and text.begins_with("Étape "):
		return   # la médaille du parcours le dit déjà (ui/guide.gd)
	toast(text, kind)


func clear_toasts() -> void:
	for c: Node in _toasts.get_children():
		c.queue_free()


func toast(text: String, kind: String = "info") -> void:
	while _toasts.get_child_count() >= 3:
		var old: Node = _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	var p: PanelContainer = PanelContainer.new()
	var col: Color = Kit.PAPER
	var edge: Color = Kit.BRASS
	match kind:
		"good", "goal":
			edge = Kit.GREEN
		"bad":
			edge = Kit.RED
		"rival":
			edge = Kit.SLATE_SOFT
		"deal":
			edge = Kit.GOLD
		"event":
			edge = Kit.SKY
	var s: StyleBoxFlat = Kit.flat(Color(col, 0.97), 10, edge, 0, 8.0)
	s.border_width_left = 5
	s.border_color = edge
	s.content_margin_left = 12.0
	s.shadow_color = Color(0, 0, 0, 0.15)
	s.shadow_size = 6
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = Kit.label(text, "Small", true)
	l.custom_minimum_size.x = size.x - 54.0
	p.add_child(l)
	_toasts.add_child(p)
	p.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval(4.2 if kind != "goal" else 6.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


# =============================================================================================
# Onglets
# =============================================================================================

func _build_tabbar() -> void:
	_tabbar = PanelContainer.new()
	var st: StyleBoxFlat = Kit.glass(24, 4.0, 0.88)
	_tabbar.add_theme_stylebox_override("panel", st)
	add_child(_tabbar)
	var h: HBoxContainer = Kit.hbox(0)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabbar.add_child(h)
	for t: Array in TABS:
		var b: Button = Button.new()
		b.theme_type_variation = "Ghost"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 52)
		for sp: String in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(sp, Kit.flat(Color.WHITE, 20, Color(0, 0, 0, 0), 0, 4.0))
		b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var v: VBoxContainer = Kit.vbox(1)
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic: Icon = Icon.make(String(t[2]), Color.WHITE, 22.0)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(ic)
		var l: Label = Kit.label(String(t[1]), "Caption")
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Kit.MIST)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		b.add_child(v)
		var key: String = String(t[0])
		b.pressed.connect(func() -> void: _tab_pressed(key))
		h.add_child(b)
		_tab_btns.append(b)


func _tab_pressed(key: String) -> void:
	if not _stack.is_empty() and String(_stack[0]["kind"]) == key and _sheet.visible:
		close_sheet()
		return
	_stack.clear()
	open_page(key, -1)


func _sync_tabs() -> void:
	var root: String = String(_stack[0]["kind"]) if not _stack.is_empty() else ""
	for i: int in TABS.size():
		var on: bool = String(TABS[i][0]) == root
		_tab_btns[i].set_pressed_no_signal(on)
		var v: VBoxContainer = _tab_btns[i].get_child(0) as VBoxContainer
		(v.get_child(0) as Icon).set_icon(String(TABS[i][2]), Kit.INK if on else Color.WHITE)
		(v.get_child(1) as Label).add_theme_color_override("font_color", Kit.INK if on else Kit.MIST)


# =============================================================================================
# Feuille coulissante
# =============================================================================================

func _build_sheet() -> void:
	_sheet = Kit.card("Sheet")
	_sheet.visible = false
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_sheet)
	var v: VBoxContainer = Kit.vbox(0)
	_sheet.add_child(v)
	var grip: ColorRect = ColorRect.new()
	grip.color = Kit.LINE
	grip.custom_minimum_size = Vector2(44, 4)
	grip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var gm: MarginContainer = MarginContainer.new()
	gm.add_theme_constant_override("margin_top", 7)
	gm.add_child(grip)
	v.add_child(gm)
	var hm: MarginContainer = MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 10)
	hm.add_theme_constant_override("margin_right", 8)
	hm.add_theme_constant_override("margin_top", 2)
	hm.add_theme_constant_override("margin_bottom", 6)
	v.add_child(hm)
	var head: HBoxContainer = Kit.hbox(6)
	hm.add_child(head)
	_back_btn = Button.new()
	_back_btn.theme_type_variation = "Ghost"
	_back_btn.custom_minimum_size = Vector2(44, 44)
	_back_btn.focus_mode = Control.FOCUS_NONE
	var bi: Icon = Icon.make("back", Kit.INK, 20.0)
	bi.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back_btn.add_child(bi)
	_back_btn.pressed.connect(back)
	head.add_child(_back_btn)
	var tv: VBoxContainer = Kit.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_title = Kit.label("", "Title")
	_sheet_title.clip_text = true
	_sheet_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(_sheet_title)
	_sheet_sub = Kit.label("", "Caption")
	_sheet_sub.clip_text = true
	_sheet_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(_sheet_sub)
	head.add_child(tv)
	var close: Button = Button.new()
	close.theme_type_variation = "Ghost"
	close.custom_minimum_size = Vector2(44, 44)
	close.focus_mode = Control.FOCUS_NONE
	var ci: Icon = Icon.make("close", Kit.SLATE_SOFT, 18.0)
	ci.set_anchors_preset(Control.PRESET_FULL_RECT)
	close.add_child(ci)
	close.pressed.connect(close_sheet)
	head.add_child(close)
	v.add_child(Kit.separator())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 8
	v.add_child(_scroll)
	var m: MarginContainer = MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right"]:
		m.add_theme_constant_override(side, 14)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 18)
	_scroll.add_child(m)
	_body = Kit.vbox(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(_body)
	_sheet_pad = Control.new()
	_sheet_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_sheet_pad)


func open_page(kind: String, id: int, state: Dictionary = {}) -> void:
	_stack.append({"kind": kind, "id": id, "state": state})
	_render(true)
	_show_sheet()


func replace_page(kind: String, id: int, state: Dictionary = {}) -> void:
	if not _stack.is_empty():
		_stack.pop_back()
	open_page(kind, id, state)


func back() -> void:
	if _stack.size() <= 1:
		close_sheet()
		return
	_stack.pop_back()
	_render(true)


func close_sheet() -> void:
	_stack.clear()
	_fling_v = 0.0
	if _expanded:
		_expanded = false
		_sheet.size.y = _sheet_height()
	_sync_tabs()
	markers.selected = -1
	focus_building.emit(-1)
	if not _sheet.visible:
		return
	if _sheet_tween != null:
		_sheet_tween.kill()
	_sheet_tween = create_tween()
	_sheet_tween.tween_property(_sheet, "position:y", size.y, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_sheet_tween.tween_callback(func() -> void: _sheet.visible = false)


func _show_sheet() -> void:
	var target: float = size.y - _sheet.size.y
	if _sheet.visible and absf(_sheet.position.y - target) < 1.0:
		return
	if not _sheet.visible:
		_sheet.position.y = size.y
	_sheet.visible = true
	if _sheet_tween != null:
		_sheet_tween.kill()
	_sheet_tween = create_tween()
	_sheet_tween.tween_property(_sheet, "position:y", target, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func current_page() -> Dictionary:
	return _stack[_stack.size() - 1] if not _stack.is_empty() else {}


func _render(reset_scroll: bool) -> void:
	if _stack.is_empty():
		return
	var keep: int = _scroll.scroll_vertical
	for c: Node in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var pg: Dictionary = current_page()
	var info: Dictionary = pages.build(String(pg["kind"]), int(pg["id"]), pg["state"] as Dictionary, _body)
	_sheet_title.text = String(info.get("title", ""))
	_sheet_sub.text = String(info.get("sub", ""))
	pg["live"] = bool(info.get("live", false))
	_back_btn.visible = _stack.size() > 1
	_sync_tabs()
	var bid: int = int(info.get("building", -1))
	markers.selected = bid
	focus_building.emit(bid)
	if reset_scroll:
		_scroll.scroll_vertical = 0
	else:
		_scroll.set_deferred("scroll_vertical", keep)


## Re-dessine la fiche courante (après une action du joueur).
## Pendant la composition d'un projet, le bandeau d'étape laisse la place au bâtiment.
func set_quiet(on: bool) -> void:
	_objective.visible = not on
	guide.visible = not on


func rerender() -> void:
	_render(false)


func _on_changed() -> void:
	_dirty = true


func _process(delta: float) -> void:
	_scroll_quiet = maxf(0.0, _scroll_quiet - delta)
	if not _drag_on and absf(_fling_v) > 30.0 and _sheet != null and _sheet.visible:
		_scroll.scroll_vertical = int(float(_scroll.scroll_vertical) + _fling_v * delta)
		_fling_v *= exp(-4.0 * delta)
		_scroll_quiet = 0.5
	_refresh_cd -= delta
	if _dirty and _refresh_cd <= 0.0:
		_dirty = false
		_refresh_cd = 0.4
		refresh_bar()
		var pg: Dictionary = current_page()
		if _sheet.visible and not pg.is_empty() and bool(pg.get("live", false)) and not _scroll_touched():
			_render(false)


func _scroll_touched() -> bool:
	var vp: Viewport = get_viewport()
	var c: Control = vp.gui_get_focus_owner() if vp != null else null
	return c is Slider or _drag_on or _scroll_quiet > 0.0


# =============================================================================================
# Fenêtres modales (bilan, accueil)
# =============================================================================================

func _on_month(report: Dictionary) -> void:
	if sound != null and int(report.get("rent", 0)) > 0:
		sound.play("coins")
	if _hold_report:
		_held_report = report
		return
	show_report(report)


func show_modal(content: Control, on_close: Callable = Callable()) -> void:
	close_modal()
	_modal = Control.new()
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.06, 0.09, 0.13, 0.45)
	_modal.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	_modal.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p: PanelContainer = Kit.card("Card")
	var st: StyleBoxFlat = Kit.flat(Kit.PAPER, 24, Color(0, 0, 0, 0), 0, 20.0)
	st.shadow_color = Color(0, 0, 0, 0.3)
	st.shadow_size = 18
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size = Vector2(minf(size.x - 32.0, 360.0), 0)
	center.add_child(p)
	p.add_child(content)
	_modal.set_meta("on_close", on_close)
	p.scale = Vector2(0.94, 0.94)
	p.pivot_offset = p.custom_minimum_size * 0.5
	_modal.modulate.a = 0.0
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(_modal, "modulate:a", 1.0, 0.2)
	tw.tween_property(p, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Scène plein écran (accueil, histoire) : elle occupe tout et se ferme comme une fenêtre.
func show_scene(view: Control) -> void:
	close_modal()
	_modal = view
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.modulate.a = 0.0
	create_tween().tween_property(view, "modulate:a", 1.0, 0.35)


func close_modal() -> void:
	if _modal == null:
		return
	var cb: Callable = _modal.get_meta("on_close") if _modal.has_meta("on_close") else Callable()
	_modal.queue_free()
	_modal = null
	if cb.is_valid():
		cb.call()


func has_modal() -> bool:
	return _modal != null or hall != null or map != null


func show_report(r: Dictionary, detail: bool = false) -> void:
	var v: VBoxContainer = Kit.vbox(6)
	var t: Label = Kit.label(String(r.get("title", "Bilan du mois")), "Title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub: Label = Kit.label(game.date_label() + " · " + (game.city.tier_name() if game.city != null else String(r.get("rank", ""))), "Caption")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(Kit.separator())
	if game.city != null and r.has("pop") and not detail:
		_report_hameau(v, r)
		show_modal(v)
		return
	v.add_child(Kit.section("Entrées"))
	v.add_child(Kit.kv("Loyers encaissés", Catalog.money(int(r["rent"])), Kit.GREEN))
	v.add_child(Kit.kv("Revenus d'activité", Catalog.money(int(r["salary"])), Kit.GREEN))
	if int(r["sales"]) > 0:
		v.add_child(Kit.kv("Ventes (net)", Catalog.money(int(r["sales"])), Kit.GREEN))
	if int(r.get("ventures", 0)) != 0:
		var vn: int = int(r["ventures"])
		v.add_child(Kit.kv("Bénéfice des commerces", Catalog.money(vn), Kit.GREEN if vn >= 0 else Kit.RED))
	if int(r.get("domaines", 0)) != 0:
		v.add_child(Kit.kv("Vos grands domaines", Catalog.money(int(r["domaines"])), Kit.GREEN if int(r["domaines"]) > 0 else Kit.RED))
	if int(r.get("livret", 0)) > 0:
		v.add_child(Kit.kv("Intérêts du livret (placés)", Catalog.money(int(r["livret"])), Kit.GREEN))
	if int(r.get("resort", 0)) != 0:
		v.add_child(Kit.kv("Votre domaine skiable", ("+" if int(r["resort"]) > 0 else "") + Catalog.money(int(r["resort"])), Kit.GREEN if int(r["resort"]) >= 0 else Kit.RED))
	v.add_child(Kit.section("Sorties"))
	v.add_child(Kit.kv("Ménage, gestion", Catalog.neg(int(r["rent_costs"]))))
	v.add_child(Kit.kv("Charges et taxe foncière", Catalog.neg(int(r["charges"]))))
	v.add_child(Kit.kv("Mensualités (intérêts + capital)", Catalog.neg(int(r["interest"]) + int(r["principal"]))))
	if int(r["tax"]) > 0:
		v.add_child(Kit.kv("Impôt sur les loyers et commerces", Catalog.neg(int(r["tax"]))))
	if int(r.get("team", 0)) > 0:
		v.add_child(Kit.kv("Votre équipe", Catalog.neg(int(r["team"]))))
	if int(r["works"]) > 0:
		v.add_child(Kit.kv("Travaux", Catalog.neg(int(r["works"]))))
	if int(r["build"]) > 0:
		v.add_child(Kit.kv("Chantiers neufs", Catalog.neg(int(r["build"]))))
	if int(r.get("invest", 0)) > 0:
		v.add_child(Kit.kv("Placements (achats − ventes)", Catalog.neg(int(r["invest"]))))
	elif int(r.get("invest", 0)) < 0:
		v.add_child(Kit.kv("Placements récupérés", Catalog.money(-int(r["invest"])), Kit.GREEN))
	if int(r["purchases"]) > 0:
		v.add_child(Kit.kv("Achats (apports et frais)", Catalog.neg(int(r["purchases"]))))
	if int(r["overdraft"]) > 0:
		v.add_child(Kit.kv("Agios du découvert", Catalog.neg(int(r["overdraft"])), Kit.RED))
	v.add_child(Kit.separator())
	v.add_child(Kit.kv("Trésorerie", Catalog.money(int(r["cash"])), Kit.RED if int(r["cash"]) < 0 else Kit.INK, true))
	var dw: int = int(r["worth_delta"])
	v.add_child(Kit.kv("Patrimoine net", "%s  (%s%s)" % [Catalog.money(int(r["worth"])), "+" if dw >= 0 else "", Catalog.money(dw)],
		Kit.GREEN if dw >= 0 else Kit.RED, true))
	for e: Variant in (r.get("events", []) as Array):
		var ev: PanelContainer = Kit.card("Ink")
		ev.add_child(Kit.label(String(e), "Light", true))
		v.add_child(ev)
	var b: Button = Kit.button("Continuer", "Primary", close_modal)
	v.add_child(b)
	show_modal(v)


## Bilan du Hameau en quatre lignes : vos locations (nettes du crédit), vos chantiers, la commune, les habitants.
func _report_hameau(v: VBoxContainer, r: Dictionary) -> void:
	var net_rent: int = int(r["rent"]) - int(r["rent_costs"]) - int(r["charges"]) - int(r["interest"]) - int(r["principal"]) - int(r["tax"])
	var nr: int = int(r.get("rented", 0))
	var rows: Array[Array] = [
		["Vos locations", ("Loyers %s − crédit et charges %s%s" % [Catalog.money(int(r["rent"])), Catalog.money(int(r["rent"]) - net_rent),
			" · l'hiver rapporte bien plus" if net_rent < 0 and not ((game.month_index() + 11) % 12 in [11, 0, 1, 2]) else ""]) if nr > 0 else "Aucun bien loué : louez pour encaisser", net_rent],
		["Votre domaine", "%d skieurs par jour" % int(r.get("resort_riders", 0)) if int(r.get("resort_riders", 0)) > 0 else "Pistes au repos", int(r.get("resort", 0))],
		["Vos entreprises", "%d entreprise%s, impôts et prêts payés" % [int(r.get("firms_n", 0)), "s" if int(r.get("firms_n", 0)) > 1 else ""], int(r.get("firms", 0))],
		["Votre casino", "Résultat, impôts et prêt payés", int(r.get("casino", 0))],
		["Vos monuments", "Tour, palais et palace, impôt payé", int(r.get("prestige", 0))],
		["Vie du village", "Fêtes, courses et champion", int(r.get("life", 0))],
		["Votre équipe", "%s économisés ce mois" % Catalog.money(int(r.get("team_saved", 0))), -int(r.get("team", 0))],
		["Vos copromotions", "Mises et retours avec vos partenaires", int(r.get("partners", 0))],
		["Vos secteurs", "Forêt, versant, lac et alpage", int(r.get("sectors", 0))],
		["Votre groupe", "Liaisons, services communs, fonds remontés", int(r.get("group", 0))],
		["Vos chantiers", ("%d en cours · apports versés" % int(r.get("sites", 0))) if int(r.get("sites", 0)) > 0 else "Aucun chantier en cours", -int(r["build"])],
		["La commune", "Taxes reversées, subventions, entretien", int(r.get("city_net", 0))],
	]
	for row: Array in rows:
		if String(row[0]) == "Vos entreprises" and int(r.get("firms_n", 0)) == 0 and int(row[2]) == 0:
			continue
		if String(row[0]) in ["Vie du village", "Vos monuments", "Votre casino", "Votre équipe", "Vos copromotions", "Vos secteurs", "Votre groupe"] and int(row[2]) == 0:
			continue
		v.add_child(_report_line(String(row[0]), String(row[1]), Catalog.money(int(row[2])) if int(row[2]) <= 0 else "+" + Catalog.money(int(row[2])),
			Kit.GREEN if int(row[2]) > 0 else (Kit.RED if int(row[2]) < 0 else Kit.SLATE_SOFT)))
	var dp: int = int(r.get("pop_delta", 0))
	v.add_child(_report_line("Habitants", "%d au total" % int(r["pop"]), ("+%d" % dp) if dp >= 0 else str(dp), Kit.GREEN if dp > 0 else (Kit.RED if dp < 0 else Kit.SLATE_SOFT)))
	v.add_child(Kit.separator())
	var dc: int = int(r.get("cash_delta", 0))
	v.add_child(Kit.kv("Trésorerie", "%s  (%s%s ce mois)" % [Catalog.money(int(r["cash"])), "+" if dc >= 0 else "", Catalog.money(dc)], Kit.RED if int(r["cash"]) < 0 else Kit.INK, true))
	var other: String = "Dont votre salaire de consultant +%s" % Catalog.money(int(r["salary"]))
	if int(r["purchases"]) > 0:
		other += " et vos achats −%s" % Catalog.money(int(r["purchases"]))
	v.add_child(Kit.label(other + ".", "Caption", true))
	for e: Variant in (r.get("events", []) as Array):
		var ev: PanelContainer = Kit.card("Ink")
		ev.add_child(Kit.label(String(e), "Light", true))
		v.add_child(ev)
	var g: Dictionary = game.guide_goal()
	if not g.is_empty():
		var nx: Label = Kit.label("Prochaine étape : " + String(g["text"]), "Small", true)
		nx.add_theme_color_override("font_color", Kit.BRASS_DARK)
		nx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nx)
	v.add_child(Kit.button("Continuer", "Primary", close_modal))
	v.add_child(Kit.button("Voir le détail", "Ghost", func() -> void: show_report(r, true)))


func _report_line(title: String, sub: String, value: String, col: Color) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(8)
	var tv: VBoxContainer = Kit.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(Kit.label(title, "H2"))
	var sl: Label = Kit.label(sub, "Caption", true)
	tv.add_child(sl)
	h.add_child(tv)
	var vl: Label = Kit.label(value, "Value")
	vl.add_theme_color_override("font_color", col)
	vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(vl)
	return h


## Carte de la région, sur le village `sel`.
func open_map(sel: int = -1) -> void:
	if map != null or game.region == null:
		return
	close_modal()
	close_sheet()
	clear_toasts()
	map = RegionMap.new(self, sel)
	map.closed.connect(func() -> void:
		map = null
		refresh_bar())
	map.travel_asked.connect(func(to: int) -> void: travel_asked.emit(to))
	add_child(map)
	move_child(_toasts, -1)   # les bandeaux restent lisibles devant la carte


## Entre dans la salle des ventes (ou y revient pour payer).
func open_hall() -> void:
	if hall != null or game.auction.is_empty():
		return
	close_modal()
	close_sheet()
	clear_toasts()
	hall = AuctionHall.new(self)
	hall.closed.connect(func() -> void:
		hall = null
		refresh_bar()
		if not _held_report.is_empty():
			var late: Dictionary = _held_report
			_held_report = {}
			show_report.call_deferred(late))
	add_child(hall)


## Ouvre la vente en cours là où le joueur en est (ou la page des ventes s'il n'y en a pas).
func open_sale() -> void:
	if has_modal():
		return
	if Auctions.won(game) or Auctions.stage(game) == "vente":
		open_hall()
		return
	_stack.clear()
	open_page("auction" if Auctions.stage(game) == "annonce" else "auctions", -1, {})
	set_sheet_expanded(true)


## Passe directement au jour de la vente : les jours s'écoulent normalement (loyers, chantiers), le bilan attend la sortie.
func go_to_sale() -> void:
	Auctions.attend(game, true)
	_hold_report = true
	for i: int in Auctions.ANNOUNCE_DAYS + 2:
		if Auctions.stage(game) != "annonce" or game.auction_days_left() <= 0:
			break
		game.step_day()
	_hold_report = false
	time_jumped.emit()
	open_hall()


## Le jour de la vente, si le joueur s'est inscrit.
func call_to_hall() -> void:
	if has_modal() or Auctions.stage(game) != "annonce" or not bool(game.auction.get("late", false)):
		return
	var l: Lot = Auctions.lot(game)
	var v: VBoxContainer = Kit.vbox(9)
	v.add_child(PagesFirms.framed("res://assets/auction/salle.webp", 170.0))
	var t: Label = Kit.label("La vente commence", "Title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(Kit.label("%s, %s. Mise à prix %s. On n'attend plus que vous." % [l.title(), game.building_of(l).name, Catalog.money(int(game.auction["start"]))], "Body", true))
	v.add_child(Kit.button("Entrer dans la salle", "Accent", open_hall))
	v.add_child(Kit.button("Ne pas y aller", "Ghost", func() -> void:
		close_modal()
		Auctions._without_you(game)
		game.changed.emit()))
	show_modal(v)


## Neuf petits segments : les étapes faites en laiton, l'étape en cours à moitié.
class Steps extends Control:
	var done: int = 0
	var total: int = 9

	func at(d: int, t: int) -> void:
		if d != done or t != total:
			done = d
			total = t
			queue_redraw()

	func _draw() -> void:
		var gap: float = 3.0
		var w: float = (size.x - gap * float(total - 1)) / float(total)
		for i: int in total:
			var sb: StyleBoxFlat = Kit.flat(Kit.BRASS if i < done else Kit.INK if i == done else Kit.CREAM_DEEP, 2, Color(0, 0, 0, 0), 0, 0.0)
			draw_style_box(sb, Rect2(float(i) * (w + gap), 4.0, w, 4.0))
