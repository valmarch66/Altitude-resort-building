class_name ProgressionSheet
extends CanvasLayer
## Base commune des panneaux de progression (objectifs, bilan du soir, tutoriel, bandeau de récompense) :
## mêmes règles que le HUD — tailles en points d'écran (pt), échelle pt → unités du viewport, zones sûres
## (encoche, barre d'accueil) — et thème AltitudeTheme complété de quelques variations.
##
## Mode « feuille du bas » (open_sheet / close_sheet) : un voile assombrit la scène, la feuille monte
## du bas avec une animation douce ; toucher le voile la ferme si close_on_outside.
## Les sous-classes construisent leur contenu dans _build_content(compact) et peuvent surcharger _place().

signal closed

const TOUCH_MIN: float = 44.0
const POSITIVE: Color = Color("2E7D57")
const NEGATIVE: Color = Color("B5483D")
const BUBBLE_BG: Color = Color(0.106, 0.145, 0.176, 0.96)
const SHEET_MAX_W: float = 520.0
const SCROLLBAR_W: float = 6.0

## Multiplicateur d'échelle utilisateur (même rôle que Hud.ui_scale).
var ui_scale: float = 1.0
## Zones sûres simulées en pt (gauche, haut, droite, bas) ; -1 = réelles.
var simulated_safe_insets: Vector4 = Vector4(-1, -1, -1, -1)
## Taille d'écran forcée en pt (tests hors arbre) ; zéro = viewport réel.
var layout_size_override: Vector2 = Vector2.ZERO
## Toucher hors de la feuille la ferme.
var close_on_outside: bool = true

var root: Control
var _compact: bool = true
var _built_key: int = -1
var _scrim: ColorRect
var _sheet: PanelContainer
var _scroll: ScrollContainer
var _content: VBoxContainer
var _footer: VBoxContainer       ## pied de feuille toujours visible (hors défilement), facultatif
var _sheet_tween: Tween
var _open: bool = false


func _init() -> void:
	root = Control.new()
	root.name = "SheetRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)


func _ready() -> void:
	if is_inside_tree():
		get_viewport().size_changed.connect(_relayout)
	_relayout()


## Recalcule l'échelle et reconstruit le contenu si la classe d'écran (téléphone / large) change.
func _relayout() -> void:
	var u: float = 1.0
	var vis: Rect2 = Rect2(Vector2.ZERO, layout_size_override)
	if layout_size_override == Vector2.ZERO:
		if is_inside_tree():
			u = AltitudeTheme.units_per_pt(get_viewport()) * ui_scale
			vis = get_viewport().get_visible_rect()
		else:
			vis = Rect2(0, 0, 390, 844)
	var pt_size: Vector2 = vis.size / u
	_compact = AltitudeTheme.is_phone(pt_size * ui_scale)
	root.position = vis.position
	root.scale = Vector2(u, u)
	root.size = pt_size
	if _built_key != int(_compact):
		_built_key = int(_compact)
		for c: Node in root.get_children():
			root.remove_child(c)
			c.queue_free()
		root.theme = build_theme(_compact)
		_build_content(_compact)
	_place()


## À surcharger : construit les nœuds (root est vide, thème déjà posé).
func _build_content(_c: bool) -> void:
	pass


## À surcharger : place les éléments (pt). Par défaut, place la feuille du bas.
func _place() -> void:
	_place_sheet()


func _safe_insets_pt() -> Vector4:
	if simulated_safe_insets.x >= 0.0:
		return simulated_safe_insets
	return AltitudeTheme.safe_insets_pt()


## Rectangle utilisable (pt) : écran moins zones sûres (et marge minimale de 6 pt en haut/bas sur téléphone).
func safe_rect() -> Rect2:
	var ins: Vector4 = _safe_insets_pt()
	var t: float = maxf(ins.y, 6.0)
	var b: float = maxf(ins.w, 6.0)
	return Rect2(ins.x, t, root.size.x - ins.x - ins.z, root.size.y - t - b)


## Convertit un rectangle en pixels du viewport en pt (repère de root).
func vp_to_pt(r: Rect2) -> Rect2:
	var s: Vector2 = root.scale
	return Rect2((r.position - root.position) / s, r.size / s)


func vp_point_to_pt(p: Vector2) -> Vector2:
	return (p - root.position) / root.scale


# --- Feuille du bas -------------------------------------------------------------------------------

## Crée le voile + la feuille ; le contenu s'ajoute dans le VBoxContainer renvoyé.
func _make_sheet() -> VBoxContainer:
	_scrim = ColorRect.new()
	_scrim.color = Color(AltitudeTheme.SLATE, 0.34)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.gui_input.connect(_on_scrim_input)
	_scrim.visible = _open
	root.add_child(_scrim)
	_sheet = PanelContainer.new()
	_sheet.theme_type_variation = "SheetPanel"
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.visible = _open
	root.add_child(_sheet)
	var col: VBoxContainer = make_vbox(12)
	_sheet.add_child(col)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(_scroll)
	_footer = make_vbox(8)
	_footer.visible = false
	col.add_child(_footer)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_content)
	return _content


## Largeur intérieure (pt) disponible pour le contenu de la feuille.
## (On garde SCROLLBAR_W de côté : si le contenu défile, la barre fine ne recouvre pas le texte.)
func sheet_inner_width() -> float:
	var sr: Rect2 = safe_rect()
	var w: float = minf(sr.size.x - 16.0, SHEET_MAX_W)
	var sb: StyleBox = root.theme.get_stylebox("panel", "SheetPanel") if root.theme != null else null
	var pad: float = (sb.content_margin_left + sb.content_margin_right) if sb != null else 36.0
	return w - pad - SCROLLBAR_W


## Haut maximal de la feuille (pt) : on laisse toujours voir le haut de l'écran (argent, étoiles).
func _sheet_top_limit() -> float:
	var sr: Rect2 = safe_rect()
	return sr.position.y + maxf(56.0, sr.size.y * 0.1)


func _sheet_rest_y() -> float:
	return safe_rect().end.y - 8.0 - _sheet.size.y


func _place_sheet() -> void:
	if _sheet == null:
		return
	_scrim.position = Vector2.ZERO
	_scrim.size = root.size
	var sr: Rect2 = safe_rect()
	var w: float = minf(sr.size.x - 16.0, SHEET_MAX_W)
	var sb: StyleBox = _sheet.get_theme_stylebox("panel")
	var pad_v: float = sb.content_margin_top + sb.content_margin_bottom
	var content_h: float = _content.get_combined_minimum_size().y
	var foot_h: float = (_footer.get_combined_minimum_size().y + 12.0) if _footer.visible else 0.0
	var max_h: float = sr.end.y - 8.0 - _sheet_top_limit()
	var h: float = minf(content_h + pad_v + foot_h, max_h)
	_scroll.custom_minimum_size = Vector2(w - sb.content_margin_left - sb.content_margin_right, h - pad_v - foot_h)
	_sheet.size = Vector2(w, h)
	_sheet.position.x = sr.position.x + (sr.size.x - w) * 0.5
	if _sheet_tween == null or not _sheet_tween.is_running():
		_sheet.position.y = _sheet_rest_y() if _open else root.size.y


## Les tailles minimales des conteneurs se mettent à jour en différé : on replace tant que ça bouge.
func _process(_delta: float) -> void:
	if _sheet == null or not _open:
		return
	var sb: StyleBox = _sheet.get_theme_stylebox("panel")
	var want: float = _content.get_combined_minimum_size().y + sb.content_margin_top + sb.content_margin_bottom
	if _footer.visible:
		want += _footer.get_combined_minimum_size().y + 12.0
	if absf(minf(want, safe_rect().end.y - 8.0 - _sheet_top_limit()) - _sheet.size.y) > 0.5:
		_place_sheet()


func is_open() -> bool:
	return _open


func open_sheet() -> void:
	if _sheet == null:
		return
	var was: bool = _open
	_open = true
	_scrim.visible = true
	_sheet.visible = true
	_place_sheet()
	if was:
		return
	if _sheet_tween != null and _sheet_tween.is_valid():
		_sheet_tween.kill()
	_scroll.scroll_vertical = 0
	var rest: float = _sheet_rest_y()
	_sheet.position.y = rest + 60.0
	_sheet.modulate.a = 0.0
	_scrim.modulate.a = 0.0
	if not is_inside_tree():
		_sheet.position.y = rest
		_sheet.modulate.a = 1.0
		_scrim.modulate.a = 1.0
		return
	_sheet_tween = create_tween().set_parallel(true)
	_sheet_tween.tween_property(_scrim, "modulate:a", 1.0, 0.22)
	_sheet_tween.tween_property(_sheet, "modulate:a", 1.0, 0.18)
	_sheet_tween.tween_property(_sheet, "position:y", rest, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_sheet() -> void:
	if not _open:
		return
	_open = false
	if _sheet_tween != null and _sheet_tween.is_valid():
		_sheet_tween.kill()
	if not is_inside_tree():
		_scrim.visible = false
		_sheet.visible = false
		closed.emit()
		return
	_sheet_tween = create_tween().set_parallel(true)
	_sheet_tween.tween_property(_scrim, "modulate:a", 0.0, 0.2)
	_sheet_tween.tween_property(_sheet, "modulate:a", 0.0, 0.2)
	_sheet_tween.tween_property(_sheet, "position:y", _sheet.position.y + 70.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_sheet_tween.chain().tween_callback(func() -> void:
		_scrim.visible = false
		_sheet.visible = false)
	closed.emit()


func _on_scrim_input(event: InputEvent) -> void:
	var released: bool = false
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		released = mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed
	elif event is InputEventScreenTouch:
		released = not (event as InputEventScreenTouch).pressed
	if released and close_on_outside:
		close_sheet()


# --- Fabriques ------------------------------------------------------------------------------------

func make_label(text: String, variation: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l: Label = Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Police et taille posées explicitement : la mesure (retour à la ligne, tailles minimales) est
	# alors juste même avant que le thème ne soit propagé (construction hors arbre, tests).
	var th: Theme = root.theme
	if th != null and th.has_font_size("font_size", variation):
		l.add_theme_font_override("font", th.get_font("font", variation))
		l.add_theme_font_size_override("font_size", th.get_font_size("font_size", variation))
		l.add_theme_color_override("font_color", th.get_color("font_color", variation))
		l.add_theme_color_override("font_outline_color", th.get_color("font_outline_color", variation))
		l.add_theme_constant_override("outline_size", th.get_constant("outline_size", variation))
	return l


## Label dont le texte est coupé (mot à mot) pour tenir dans max_w pt.
func make_wrapped(text: String, variation: String, max_w: float, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l: Label = make_label("", variation, align)
	l.text = AltitudeTheme.wrap_text(text, root.theme.get_font("font", variation),
			root.theme.get_font_size("font_size", variation), maxf(max_w, 40.0))
	return l


func make_hbox(sep: int, align: BoxContainer.AlignmentMode = BoxContainer.ALIGNMENT_BEGIN) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.alignment = align
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func make_vbox(sep: int) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func make_button(text: String, variation: String, min_size: Vector2 = Vector2(TOUCH_MIN, TOUCH_MIN)) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(maxf(min_size.x, TOUCH_MIN), maxf(min_size.y, TOUCH_MIN))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		var tw: Tween = b.create_tween()
		tw.tween_property(b, "scale", Vector2(0.95, 0.95), 0.06))
	b.button_up.connect(func() -> void:
		var tw: Tween = b.create_tween()
		tw.tween_property(b, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b


## Bouton rond « fermer » (croix dessinée, 44 pt).
func make_close_button() -> Button:
	var b: Button = make_button("", "RoundButton")
	b.tooltip_text = "Fermer"
	var x: CrossMark = CrossMark.new()
	x.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(x)
	return b


## Rangée de 5 étoiles (pleines / contour : la forme double la couleur).
func make_stars(filled: int, star_size: float) -> HBoxContainer:
	var h: HBoxContainer = make_hbox(2)
	for i: int in 5:
		var s: HudIcon = HudIcon.new(HudIcon.Kind.STAR, star_size)
		s.filled = i < filled
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(s)
	# Après 5/5 (paliers 6 à 10) : les étoiles restent pleines et un rang s'ajoute (« Rang 2 »).
	var rank: int = ObjectiveCatalog.rank_of(filled)
	if rank > 0:
		var l: Label = Label.new()
		l.text = "Rang %d" % rank
		l.add_theme_color_override("font_color", AltitudeTheme.BRASS_DARK)
		l.add_theme_font_size_override("font_size", int(star_size * 0.8))
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
	return h


## Montant avec pièce : « (pièce) +3 000 ».
func make_reward(amount: int, variation: String = "RewardLabel", coin: float = 18.0) -> HBoxContainer:
	var h: HBoxContainer = make_hbox(4)
	var c: HudIcon = HudIcon.new(HudIcon.Kind.COIN, coin)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(c)
	h.add_child(make_label("+" + Hud.format_thousands(amount), variation))
	return h


static func signed_money(n: int) -> String:
	return ("+" if n > 0 else ("−" if n < 0 else "")) + Hud.format_thousands(absi(n))


# --- Thème ----------------------------------------------------------------------------------------

static func build_theme(compact: bool) -> Theme:
	var t: Theme = AltitudeTheme.build(compact)
	var semi: Font = t.get_font("font", "CaptionLabel")
	var regular: Font = t.default_font
	var sheet: StyleBoxFlat = AltitudeTheme._glass(Color(0.975, 0.977, 0.982, 1.0), AltitudeTheme.BRASS, 1, 22, 18.0)
	sheet.content_margin_left = 18.0
	sheet.content_margin_right = 18.0
	sheet.content_margin_top = 14.0
	sheet.content_margin_bottom = 16.0
	_variation(t, "SheetPanel", "PanelContainer")
	t.set_stylebox("panel", "SheetPanel", sheet)
	var card: StyleBoxFlat = AltitudeTheme._flat(Color(1, 1, 1, 0.78), Color(AltitudeTheme.BRASS, 0.55), 1, 14)
	card.content_margin_left = 14.0
	card.content_margin_right = 14.0
	card.content_margin_top = 12.0
	card.content_margin_bottom = 12.0
	_variation(t, "CardPanel", "PanelContainer")
	t.set_stylebox("panel", "CardPanel", card)
	var soft: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SLATE, 0.045), Color(0, 0, 0, 0), 0, 12)
	soft.content_margin_left = 12.0
	soft.content_margin_right = 12.0
	soft.content_margin_top = 8.0
	soft.content_margin_bottom = 8.0
	_variation(t, "SoftPanel", "PanelContainer")
	t.set_stylebox("panel", "SoftPanel", soft)
	var bubble: StyleBoxFlat = AltitudeTheme._glass(BUBBLE_BG, AltitudeTheme.BRASS, 1, 16, 12.0)
	bubble.content_margin_left = 14.0
	bubble.content_margin_right = 14.0
	bubble.content_margin_top = 11.0
	bubble.content_margin_bottom = 11.0
	_variation(t, "BubblePanel", "PanelContainer")
	t.set_stylebox("panel", "BubblePanel", bubble)
	var toast: StyleBoxFlat = AltitudeTheme._glass(BUBBLE_BG, AltitudeTheme.BRASS, 2, 18, 14.0)
	toast.content_margin_left = 14.0
	toast.content_margin_right = 18.0
	toast.content_margin_top = 9.0
	toast.content_margin_bottom = 10.0
	_variation(t, "ToastPanel", "PanelContainer")
	t.set_stylebox("panel", "ToastPanel", toast)

	# Barre de défilement fine, laiton discret.
	var grab: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.BRASS, 0.55), Color(0, 0, 0, 0), 0, 3)
	grab.set_content_margin_all(0.0)
	grab.content_margin_left = SCROLLBAR_W * 0.5
	grab.content_margin_right = SCROLLBAR_W * 0.5
	var track: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SLATE, 0.05), Color(0, 0, 0, 0), 0, 3)
	track.set_content_margin_all(0.0)
	track.content_margin_left = SCROLLBAR_W * 0.5
	track.content_margin_right = SCROLLBAR_W * 0.5
	t.set_stylebox("scroll", "VScrollBar", track)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)

	_label_type(t, "SheetTitle", semi, 20, AltitudeTheme.SLATE, 1)
	_label_type(t, "BigLabel", semi, 17, AltitudeTheme.SLATE, 1)
	_label_type(t, "BodyLabel", regular, 14, AltitudeTheme.SLATE, 0)
	_label_type(t, "SoftLabel", regular, 13, AltitudeTheme.SLATE_SOFT, 0)
	_label_type(t, "StrongLabel", semi, 14, AltitudeTheme.SLATE, 1)
	_label_type(t, "OverLabel", semi, 11, AltitudeTheme.BRASS_DARK, 1)
	_label_type(t, "RewardLabel", semi, 15, AltitudeTheme.BRASS_DARK, 1)
	_label_type(t, "PositiveLabel", semi, 15, POSITIVE, 1)
	_label_type(t, "NegativeLabel", semi, 15, NEGATIVE, 1)
	_label_type(t, "ProfitLabel", semi, 24, POSITIVE, 2)
	_label_type(t, "BubbleLabel", regular, 15, AltitudeTheme.SNOW_WHITE, 0)
	_label_type(t, "BubbleTitle", semi, 12, AltitudeTheme.BRASS_LIGHT, 1)
	_label_type(t, "ToastTitle", semi, 12, AltitudeTheme.BRASS_LIGHT, 1)
	_label_type(t, "ToastText", semi, 16, AltitudeTheme.SNOW_WHITE, 1)
	_label_type(t, "ToastReward", semi, 20, AltitudeTheme.BRASS_LIGHT, 1)

	var fs: int = 15
	var gn: StyleBoxFlat = AltitudeTheme._flat(Color(1, 1, 1, 0.6), Color(AltitudeTheme.BRASS, 0.75), 1, 12)
	var gh: StyleBoxFlat = AltitudeTheme._flat(Color(1, 1, 1, 0.92), AltitudeTheme.BRASS, 1, 12)
	var gp: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.GLASS_PRESSED, AltitudeTheme.BRASS, 1, 12)
	var gd: StyleBoxFlat = AltitudeTheme._flat(Color(1, 1, 1, 0.25), Color(AltitudeTheme.BRASS, 0.3), 1, 12)
	for sb: StyleBoxFlat in [gn, gh, gp, gd]:
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
	_variation(t, "GhostButton", "Button")
	_button_styles(t, "GhostButton", gn, gh, gp, gd, semi, fs, AltitudeTheme.SLATE, Color(AltitudeTheme.SLATE, 0.35))
	var pn: StyleBoxFlat = AltitudeTheme._glass(AltitudeTheme.SELECTED, AltitudeTheme.BRASS, 1, 13, 4.0)
	var ph: StyleBoxFlat = AltitudeTheme._glass(Color("2B3945"), AltitudeTheme.BRASS_LIGHT, 1, 13, 6.0)
	var pp: StyleBoxFlat = AltitudeTheme._flat(Color("141C22"), AltitudeTheme.BRASS, 1, 13)
	var pd: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SLATE_SOFT, 0.42), Color(AltitudeTheme.BRASS, 0.25), 1, 13)
	for sb: StyleBoxFlat in [pn, ph, pp, pd]:
		sb.content_margin_left = 18.0
		sb.content_margin_right = 18.0
	_variation(t, "PrimaryButton", "Button")
	_button_styles(t, "PrimaryButton", pn, ph, pp, pd, semi, fs + 1, AltitudeTheme.BRASS_LIGHT, Color(AltitudeTheme.SNOW_WHITE, 0.9))
	var rn: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SLATE, 0.06), Color(AltitudeTheme.BRASS, 0.5), 1, 22)
	var rh: StyleBoxFlat = AltitudeTheme._flat(Color(1, 1, 1, 0.9), AltitudeTheme.BRASS, 1, 22)
	var rp: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.GLASS_PRESSED, AltitudeTheme.BRASS, 1, 22)
	_variation(t, "RoundButton", "Button")
	_button_styles(t, "RoundButton", rn, rh, rp, rn, semi, 20, AltitudeTheme.SLATE, Color(AltitudeTheme.SLATE, 0.3))
	# Bouton « Passer » du tutoriel : texte clair souligné de laiton, sur bulle sombre.
	var sn: StyleBoxEmpty = StyleBoxEmpty.new()   # transparent : aucun appel de dessin
	sn.set_content_margin_all(4.0)
	var sh: StyleBoxFlat = AltitudeTheme._flat(Color(1, 1, 1, 0.08), Color(AltitudeTheme.BRASS, 0.6), 1, 10)
	for sb: StyleBox in [sn, sh]:
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
	_variation(t, "SkipButton", "Button")
	_button_styles(t, "SkipButton", sn, sh, sh, sn, semi, 13, Color(AltitudeTheme.SNOW_WHITE, 0.72), Color(1, 1, 1, 0.3))
	var bn: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.BRASS, AltitudeTheme.BRASS_LIGHT, 1, 10)
	var bh: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.BRASS_LIGHT, AltitudeTheme.BRASS_LIGHT, 1, 10)
	var bp: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.BRASS_DARK, AltitudeTheme.BRASS_LIGHT, 1, 10)
	for sb: StyleBoxFlat in [bn, bh, bp]:
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
	_variation(t, "BrassButton", "Button")
	_button_styles(t, "BrassButton", bn, bh, bp, bn, semi, 14, AltitudeTheme.SLATE, AltitudeTheme.SLATE)
	AltitudeTheme.touch_fix(t)
	return t


static func _variation(t: Theme, name: String, base: String) -> void:
	t.add_type(name)
	t.set_type_variation(name, base)


static func _label_type(t: Theme, name: String, font: Font, fs: int, col: Color, weight: int) -> void:
	_variation(t, name, "Label")
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, fs)
	t.set_color("font_color", name, col)
	t.set_color("font_outline_color", name, col)
	t.set_constant("outline_size", name, weight)


static func _button_styles(t: Theme, name: String, n: StyleBox, h: StyleBox, p: StyleBox, d: StyleBox,
		font: Font, fs: int, col: Color, disabled_col: Color) -> void:
	t.set_stylebox("normal", name, n)
	t.set_stylebox("hover", name, h)
	t.set_stylebox("pressed", name, p)
	t.set_stylebox("hover_pressed", name, p)
	t.set_stylebox("disabled", name, d)
	t.set_stylebox("focus", name, StyleBoxEmpty.new())
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, fs)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, name, col)
	t.set_color("font_disabled_color", name, disabled_col)
	t.set_color("font_outline_color", name, col)
	t.set_constant("outline_size", name, 1)


# --- Petits éléments dessinés ---------------------------------------------------------------------

## Barre de progression arrondie (remplissage laiton, fond ardoise très léger).
class ProgressBarPt extends Control:
	var ratio: float = 0.0:
		set(v):
			ratio = clampf(v, 0.0, 1.0)
			queue_redraw()
	var fill: Color = AltitudeTheme.BRASS

	func _init(h: float = 10.0) -> void:
		custom_minimum_size = Vector2(40.0, h)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r: float = size.y * 0.5
		_pill(Rect2(Vector2.ZERO, size), r, Color(AltitudeTheme.SLATE, 0.10))
		if ratio > 0.0:
			var w: float = maxf(size.y, size.x * ratio)
			_pill(Rect2(0.0, 0.0, w, size.y), r, fill)
			_pill(Rect2(2.0, 1.5, maxf(0.0, w - 4.0), size.y * 0.32), r * 0.4, Color(1, 1, 1, 0.35))

	func _pill(rc: Rect2, r: float, c: Color) -> void:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(int(r))
		sb.anti_aliasing = true
		draw_style_box(sb, rc)


## Croix de fermeture (trait ardoise), centrée.
class CrossMark extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var h: float = 7.0
		draw_line(c + Vector2(-h, -h), c + Vector2(h, h), AltitudeTheme.SLATE, 2.2, true)
		draw_line(c + Vector2(-h, h), c + Vector2(h, -h), AltitudeTheme.SLATE, 2.2, true)


## Coche dans un cercle (rempli = fait) : la forme double la couleur.
class CheckMark extends Control:
	var done: bool = false

	func _init(p_done: bool = false, s: float = 22.0) -> void:
		done = p_done
		custom_minimum_size = Vector2(s, s)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 1.0
		if done:
			draw_circle(c, r, ProgressionSheet.POSITIVE, true, -1.0, true)
			draw_polyline(PackedVector2Array([c + Vector2(-r * 0.45, 0.0), c + Vector2(-r * 0.1, r * 0.38),
					c + Vector2(r * 0.5, -r * 0.35)]), AltitudeTheme.SNOW_WHITE, 2.2, true)
		else:
			draw_arc(c, r, 0.0, TAU, 32, Color(AltitudeTheme.BRASS, 0.9), 1.6, true)
