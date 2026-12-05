class_name BuildingPicker
extends PanelContainer
## Sélecteur des bâtiments du village (outil « Village »), affiché par BuildBar juste au-dessus de sa
## barre. En haut, quatre onglets (BuildingCatalog.CATEGORIES : Services, Hébergement, Loisirs, Décor) ;
## en dessous, une rangée de cartes de la catégorie choisie (ordre BuildingCatalog.ORDER) :
##   [pastille couleur + pictogramme]  Nom complet (2 lignes au plus)
##                                      (pièce) prix
##   Phrase courte : à quoi ça sert (tablette/PC ; sur téléphone la carte reste basse, sans phrase).
## Carte grisée (et prix en rouge) quand l'argent manque : on peut la toucher pour lire, mais la
## barre refusera de construire. La rangée défile au doigt si elle dépasse la largeur de l'écran :
## la dernière carte visible est coupée, un dégradé et une flèche au bord indiquent qu'il y en a d'autres.
## Couleur toujours doublée d'un pictogramme et d'un mot (bible graphique).

signal type_selected(type_id: String)

## Phrases de carte : BuildingCatalog.card_text (courtes : 3 lignes au plus sur téléphone).
const SHORT_RED: Color = Color("B5483D")

var compact: bool = true
var selected: String = ""
var _money: int = 0
var _cards: Dictionary = {}     ## type_id → Button
var _prices: Dictionary = {}    ## type_id → Label
var _texts: Dictionary = {}     ## type_id → Label (phrase de la carte)
var _locks: Dictionary = {}     ## type_id → BuildIcon (cadenas)
var _locked: Dictionary = {}    ## type_id → raison du verrou (progression)
var _card_w: float = 128.0
var category: String = BuildingCatalog.CAT_SERVICES
var _tabs: Dictionary = {}      ## catégorie → Button (onglet)
var _scroll: ScrollContainer
var _hint: ScrollHint


## Indice de défilement : dégradé vers le fond du panneau au bord droit (et gauche si on a défilé),
## avec un chevron dans une pastille. N'intercepte aucun toucher.
class ScrollHint extends Control:
	var more_right: bool = false
	var more_left: bool = false
	var bg: Color = Color(AltitudeTheme.CREAM, 0.95)   ## fond de BuildPanel (plaque crème)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if more_right:
			_side(size.x, -1.0)
		if more_left:
			_side(0.0, 1.0)

	func _side(x0: float, dir: float) -> void:
		var w: float = 34.0
		var steps: int = 8
		for i: int in steps:
			var a0: float = float(i) / float(steps)
			var r: Rect2 = Rect2(x0 + dir * w * a0 - (w / float(steps) if dir < 0.0 else 0.0), 0.0, w / float(steps) + 0.5, size.y)
			draw_rect(r, Color(bg, bg.a * pow(1.0 - a0, 1.3)))
		# Pastille + chevron, centrés verticalement, côté bord.
		var c: Vector2 = Vector2(x0 + dir * 13.0, size.y * 0.5)
		draw_circle(c, 11.0, Color(AltitudeTheme.SLATE, 0.82), true, -1.0, true)
		var k: float = -dir   # > 0 : chevron vers la droite
		var pts: PackedVector2Array = PackedVector2Array([c + Vector2(-2.5 * k, -5.0), c + Vector2(2.5 * k, 0.0), c + Vector2(-2.5 * k, 5.0)])
		draw_polyline(pts, AltitudeTheme.SNOW_WHITE, 2.2, true)


## Pastille ronde de couleur avec le pictogramme crème du bâtiment (mêmes formes que les repères 3D).
class Badge extends Control:
	var type_id: String = ""

	func _init(p_type: String, p_size: float) -> void:
		type_id = p_type
		custom_minimum_size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		var c: Vector2 = size * 0.5
		var r: float = s * 0.5
		# Médaillon émaillé : anneau laiton, émail de la catégorie assourdi (moins « appli générique »).
		draw_circle(c, r, AltitudeTheme.BRASS_DARK, true, -1.0, true)
		draw_circle(c, r * 0.9, AltitudeTheme.BRASS_LIGHT, true, -1.0, true)
		draw_circle(c, r * 0.8, BuildingCatalog.color_of(type_id).lerp(AltitudeTheme.SLATE, 0.28), true, -1.0, true)
		var g: float = r * 0.58
		for poly: PackedVector2Array in BuildingGlyphs.polys(BuildingCatalog.glyph_of(type_id)):
			var pts: PackedVector2Array = PackedVector2Array()
			for p: Vector2 in poly:
				pts.append(c + Vector2(p.x, -p.y) * g)
			if pts.size() >= 3:
				draw_colored_polygon(pts, Color(0.96, 0.95, 0.93))


func _init(p_compact: bool = true) -> void:
	compact = p_compact
	theme_type_variation = "BuildPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_build_cards()


func _build_cards() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_cards.clear()
	_prices.clear()
	_texts.clear()
	_locks.clear()
	_tabs.clear()
	var t: Theme = _theme()
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4 if compact else 6)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(box)
	# Onglets des catégories : largeur partagée, mot toujours visible (couleur doublée d'un mot).
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(tabs)
	for cat: Array in BuildingCatalog.CATEGORIES:
		var tb: Button = Button.new()
		tb.toggle_mode = true
		tb.focus_mode = Control.FOCUS_NONE
		tb.text = str(cat[1])
		tb.clip_text = false
		tb.theme_type_variation = "ToolLabel"
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0.0, 28.0 if compact else 38.0)
		tb.add_theme_font_size_override("font_size", 12 if compact else 15)
		_style_tab(tb)
		tb.pressed.connect(set_category.bind(str(cat[0])))
		tabs.add_child(tb)
		_tabs[str(cat[0])] = tb
	var area: PanelContainer = PanelContainer.new()
	area.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	area.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(area)
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = 8
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	area.add_child(_scroll)
	_hint = ScrollHint.new()
	area.add_child(_hint)   # PanelContainer : l'indice recouvre exactement la zone de défilement
	_scroll.get_h_scroll_bar().value_changed.connect(func(_v: float) -> void: _update_hint())
	_scroll.get_h_scroll_bar().changed.connect(_update_hint)
	_scroll.resized.connect(_update_hint)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6 if compact else 10)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(row)
	var card_w: float = 134.0 if compact else 176.0
	var margin: float = 6.0 if compact else 9.0
	var badge: float = 28.0 if compact else 36.0
	var name_font: Font = t.get_font("font", "StatStrong") if t != null else ThemeDB.fallback_font
	var name_fs: int = t.get_font_size("font_size", "StatStrong") if t != null else 14
	var font: Font = t.get_font("font", "StatLabel") if t != null else ThemeDB.fallback_font
	var fs: int = t.get_font_size("font_size", "StatLabel") if t != null else 11
	var tallest: float = 0.0
	for type_id: String in BuildingCatalog.ORDER:
		var b: Button = Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS   # le glisser fait défiler la rangée
		b.custom_minimum_size = Vector2(card_w, 0.0)
		row.add_child(b)
		b.tooltip_text = BuildingCatalog.display_name(type_id)
		_style_card(b)
		var col: VBoxContainer = VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 3)
		var m: MarginContainer = MarginContainer.new()
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side: String in ["left", "right", "top", "bottom"]:
			m.add_theme_constant_override("margin_" + side, int(margin))
		b.add_child(m)
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.add_child(col)
		var head: HBoxContainer = HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_constant_override("separation", 6)
		col.add_child(head)
		var bd: Badge = Badge.new(type_id, badge)
		bd.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.add_child(bd)
		var names: VBoxContainer = VBoxContainer.new()
		names.mouse_filter = Control.MOUSE_FILTER_IGNORE
		names.add_theme_constant_override("separation", 0)
		head.add_child(names)
		var nl: Label = Label.new()
		nl.name = "Name"
		nl.theme_type_variation = "StatStrong"
		# Nom complet, sur deux lignes au besoin (jamais coupé).
		nl.text = AltitudeTheme.wrap_text(BuildingCatalog.display_name(type_id), name_font, name_fs, card_w - 2.0 * margin - badge - 6.0)
		names.add_child(nl)
		var pr: HBoxContainer = HBoxContainer.new()
		pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pr.add_theme_constant_override("separation", 3)
		names.add_child(pr)
		pr.add_child(HudIcon.new(HudIcon.Kind.COIN, 13.0 if compact else 15.0))
		var pl: Label = Label.new()
		pl.theme_type_variation = "StatLabel"
		pl.text = Hud.format_thousands(BuildingCatalog.build_cost(type_id))
		pr.add_child(pl)
		_prices[type_id] = pl
		# Quartier conseillé (pastille de sa couleur) : « où va chaque élément ».
		var zone: String = VillageZones.zone_for_type(type_id)
		if zone != VillageZones.ANY:
			var zl: Label = Label.new()
			zl.name = "Zone"
			zl.theme_type_variation = "StatLabel"
			zl.text = "● " + VillageZones.zone_name(zone)
			zl.add_theme_color_override("font_color", VillageZones.zone_color(zone).darkened(0.3))
			names.add_child(zl)
		# Téléphone : pas de phrase sur la carte (rangée basse, le village reste visible au-dessus) ;
		# la phrase s'affiche dans la consigne de la barre une fois la carte touchée.
		if not compact:
			var ex: Label = Label.new()
			ex.theme_type_variation = "StatLabel"
			ex.text = AltitudeTheme.wrap_text(BuildingCatalog.card_text(type_id), font, fs, card_w - 2.0 * margin)
			col.add_child(ex)
			_texts[type_id] = ex
		var lock: BuildIcon = BuildIcon.new(BuildIcon.Kind.LOCK, 16.0)
		lock.color = AltitudeTheme.SLATE
		lock.visible = false
		b.add_child(lock)
		lock.position = Vector2(card_w - 22.0, 6.0)
		_locks[type_id] = lock
		tallest = maxf(tallest, m.get_combined_minimum_size().y)
		b.pressed.connect(_on_card.bind(type_id))
		_cards[type_id] = b
	for b2: Button in _cards.values():
		b2.custom_minimum_size.y = tallest
	_card_w = card_w
	_show_category()
	_refresh()


## Onglet choisi : n'affiche que les cartes de la catégorie (la rangée revient au début).
func set_category(cat: String) -> void:
	category = cat
	_show_category()
	if _scroll != null:
		_scroll.scroll_horizontal = 0
	_update_hint.call_deferred()


func _show_category() -> void:
	for type_id: String in _cards:
		(_cards[type_id] as Button).visible = BuildingCatalog.category_of(type_id) == category
	for cat: String in _tabs:
		(_tabs[cat] as Button).set_pressed_no_signal(cat == category)


## Cartes visibles (catégorie en cours).
func visible_cards() -> Array[String]:
	var out: Array[String] = []
	for type_id: String in _cards:
		if (_cards[type_id] as Button).visible:
			out.append(type_id)
	return out


## Hauteur voulue (pt) : celle des cartes plus le cadre.
func wanted_height() -> float:
	return get_combined_minimum_size().y


func set_money(amount: int) -> void:
	if amount == _money and not _cards.is_empty():
		return
	_money = amount
	_refresh()


func set_selected(type_id: String) -> void:
	if type_id == selected:
		return
	selected = type_id
	if type_id != "" and BuildingCatalog.has_type(type_id) and BuildingCatalog.category_of(type_id) != category:
		set_category(BuildingCatalog.category_of(type_id))
	_refresh()
	var b: Button = _cards.get(type_id, null)
	if b != null and _scroll != null and is_inside_tree():
		_scroll.ensure_control_visible.call_deferred(b)


## Vrai si la carte est grisée (argent insuffisant).
func is_card_dimmed(type_id: String) -> bool:
	var b: Button = _cards.get(type_id, null)
	return b != null and b.modulate.a < 0.99


## Cartes verrouillées par la progression : {type_id: raison}. La phrase de la carte devient la raison.
func set_locked(locks: Dictionary) -> void:
	if locks == _locked:
		return
	_locked = locks.duplicate()
	var t: Theme = _theme()
	for type_id: String in _texts:
		var ex: Label = _texts[type_id]
		var txt: String = String(_locked.get(type_id, BuildingCatalog.card_text(type_id)))
		if t != null:
			var inner: float = (_cards[type_id] as Button).custom_minimum_size.x - 2.0 * (7.0 if compact else 9.0)
			txt = AltitudeTheme.wrap_text(txt, t.get_font("font", "StatLabel"), t.get_font_size("font_size", "StatLabel"), inner)
		ex.text = txt
	_refresh()


func is_card_locked(type_id: String) -> bool:
	return _locked.has(type_id)


func card_count() -> int:
	return _cards.size()


func _refresh() -> void:
	for type_id: String in _cards:
		var b: Button = _cards[type_id]
		var short: bool = BuildingCatalog.build_cost(type_id) > _money
		var lk: bool = _locked.has(type_id)
		b.set_pressed_no_signal(type_id == selected)
		b.modulate = Color(1, 1, 1, 0.55) if short or lk else Color.WHITE
		(_locks[type_id] as BuildIcon).visible = lk
		var pl: Label = _prices[type_id]
		var col: Color = SHORT_RED if short else AltitudeTheme.SLATE
		pl.add_theme_color_override("font_color", col)
		pl.add_theme_color_override("font_outline_color", col)


## Met à jour l'indice de défilement (plus de cartes à droite / à gauche).
func _update_hint() -> void:
	if _hint == null or _scroll == null:
		return
	var sb: ScrollBar = _scroll.get_h_scroll_bar()
	var v: float = sb.value
	_hint.more_right = v + sb.page < sb.max_value - 2.0
	_hint.more_left = v > 2.0
	_hint.queue_redraw()


## Vrai si des cartes restent cachées à droite (indice affiché).
func has_more_right() -> bool:
	return _hint != null and _hint.more_right


func _on_card(type_id: String) -> void:
	selected = type_id
	_refresh()
	type_selected.emit(type_id)


func _theme() -> Theme:
	var n: Node = self
	while n != null:
		if n is Control and (n as Control).theme != null:
			return (n as Control).theme
		n = n.get_parent()
	return null


func _style_tab(b: Button) -> void:
	var normal: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.CREAM, 0.7), Color(AltitudeTheme.BRASS, 0.45), 1, 10)
	var sel: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.SELECTED, AltitudeTheme.BRASS, 1, 10)
	for sb: StyleBoxFlat in [normal, sel]:
		sb.content_margin_left = 2.0
		sb.content_margin_right = 2.0
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", sel)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st: String in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(st, AltitudeTheme.SLATE)
	for st2: String in ["font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st2, AltitudeTheme.BRASS_LIGHT)


func _style_card(b: Button) -> void:
	var normal: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SNOW_WHITE, 0.8), Color(AltitudeTheme.BRASS, 0.6), 1, 12)
	var hover: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.SNOW_WHITE, AltitudeTheme.BRASS, 1, 12)
	var sel: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.GLASS_PRESSED, AltitudeTheme.BRASS_DARK, 2, 12)
	for st: String in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", sel)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
