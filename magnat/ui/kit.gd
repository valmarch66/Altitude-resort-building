class_name Kit
extends RefCounted
## Thème et petites fabriques d'interface « air d'altitude » : verre bleu nuit posé sur la carte, fiches blanches et froides, or et corail en accent.
## Toutes les tailles sont en points (le viewport fait 390 pt de large).

const INK: Color = Color("14263B")
const NIGHT: Color = Color("0C1826")        ## panneaux sombres translucides posés sur la carte
const OR: Color = Color("D3A650")           ## action principale : or mat, texte bleu nuit
const CORAL: Color = Color("E9573F")        ## alerte, démolition
const LINE: Color = Color("CBD5DF")         ## filets et contours discrets
const MIST: Color = Color("A9B9C9")         ## texte secondaire sur fond sombre
const SLATE: Color = Color("1C2835")
const SLATE_SOFT: Color = Color("56636E")
const BRASS: Color = Color("E0A63C")
const BRASS_DARK: Color = Color("8F6414")
const BRASS_LIGHT: Color = Color("FFF3DA")
const CREAM: Color = Color("F1F5F9")
const CREAM_DEEP: Color = Color("E1E8EF")
const PAPER: Color = Color("FFFFFF")
const RED: Color = Color("C8372D")
const GREEN: Color = Color("1E7A55")
const GOLD: Color = Color("B8862F")
const SKY: Color = Color("3D6E9E")
const DISTRICT_COLORS: Array[Color] = [Color("2F5F8F"), Color("A8232C"), Color("C88A2A"), Color("6B7B4A"), Color("2F6B4A")]

static var _base: FontFile
static var _title_face: FontFile
static var _display: FontFile
static var _bold: FontFile
static var theme_cache: Theme


static func base_font() -> Font:
	if _base == null:
		var src: FontFile = ThemeDB.fallback_font as FontFile
		if src == null:
			return ThemeDB.fallback_font
		_base = src.duplicate() as FontFile
		_base.multichannel_signed_distance_field = true
		_base.msdf_pixel_range = 14
		_base.msdf_size = 64
	return _base


## Vrai gras (Open Sans Bold). L'épaississement artificiel mouchetait les lettres agrandies par champ de distance.
static func bold_font() -> Font:
	if _bold == null:
		var src: FontFile = load("res://ui/theme/fonts/OpenSans-Bold.woff2") as FontFile
		if src == null:
			return base_font()
		_bold = src.duplicate() as FontFile
		_bold.multichannel_signed_distance_field = true
		_bold.msdf_pixel_range = 14
		_bold.msdf_size = 64
		_bold.fallbacks = [base_font()]
	return _bold


static func display_font() -> Font:
	if _display == null:
		var src: FontFile = load("res://ui/theme/fonts/Jost-SemiBold.ttf") as FontFile
		if src == null:
			return base_font()
		_display = src.duplicate() as FontFile
		_display.multichannel_signed_distance_field = true
		_display.msdf_pixel_range = 14
		_display.msdf_size = 48
	return _display


## Nom du jeu sur l'accueil : même police que la page de chargement.
static func title_font() -> Font:
	if _title_face == null:
		_title_face = (load("res://ui/theme/fonts/Caladea-Bold.ttf") as FontFile).duplicate() as FontFile
		_title_face.multichannel_signed_distance_field = true
		_title_face.msdf_pixel_range = 14
		_title_face.msdf_size = 48
	return _title_face


## Titres de l'histoire : capitales espacées. `gap` : espace ajouté entre les lettres, en points.
static func caps_font(gap: int = 3) -> Font:
	var v: FontVariation = FontVariation.new()
	v.base_font = display_font()
	v.spacing_glyph = gap
	return v


## Panneau de verre sombre posé sur la carte.
static func glass(radius: int, margin: float = 8.0, alpha: float = 0.82) -> StyleBoxFlat:
	var s: StyleBoxFlat = flat(Color(NIGHT, alpha), radius, Color(1, 1, 1, 0.16), 1, margin)
	s.shadow_color = Color(0.02, 0.05, 0.10, 0.28)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 3)
	return s


static func flat(bg: Color, radius: int = 10, border: Color = Color(0, 0, 0, 0), bw: int = 0, margin: float = 8.0) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 6
	s.anti_aliasing = true
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.set_content_margin_all(margin)
	return s


static func build_theme() -> Theme:
	if theme_cache != null:
		return theme_cache
	var t: Theme = Theme.new()
	var regular: FontVariation = FontVariation.new()
	regular.base_font = base_font()
	var bold: FontVariation = FontVariation.new()
	bold.base_font = bold_font()
	var tracked: FontVariation = FontVariation.new()
	tracked.base_font = base_font()
	tracked.spacing_glyph = 1
	t.default_font = regular
	t.default_font_size = 14
	t.set_color("font_color", "Label", SLATE)
	# Panneaux.
	var card: StyleBoxFlat = flat(Color(CREAM, 0.97), 16, LINE, 1, 10.0)
	card.shadow_color = Color(0.1, 0.07, 0.03, 0.18)
	card.shadow_size = 8
	card.shadow_offset = Vector2(0, 2)
	t.set_stylebox("panel", "PanelContainer", card)
	t.add_type("Card")
	t.set_type_variation("Card", "PanelContainer")
	var c2: StyleBoxFlat = flat(PAPER, 16, LINE, 1, 12.0)
	c2.shadow_color = Color(0.30, 0.22, 0.10, 0.10)
	c2.shadow_size = 6
	c2.shadow_offset = Vector2(0, 2)
	t.set_stylebox("panel", "Card", c2)
	t.add_type("Sheet")
	t.set_type_variation("Sheet", "PanelContainer")
	var sh: StyleBoxFlat = flat(CREAM, 0, Color(BRASS, 0.9), 0, 0.0)
	sh.corner_radius_top_left = 26
	sh.corner_radius_top_right = 26
	sh.shadow_color = Color(0.05, 0.05, 0.1, 0.3)
	sh.shadow_size = 16
	t.set_stylebox("panel", "Sheet", sh)
	t.add_type("Bar")
	t.set_type_variation("Bar", "PanelContainer")
	var bar: StyleBoxFlat = flat(Color(NIGHT, 0.82), 22, Color(1, 1, 1, 0.16), 1, 10.0)
	bar.shadow_color = Color(0.1, 0.07, 0.03, 0.22)
	bar.shadow_size = 10
	bar.shadow_offset = Vector2(0, 3)
	t.set_stylebox("panel", "Bar", bar)
	t.add_type("Ink")
	t.set_type_variation("Ink", "PanelContainer")
	t.set_stylebox("panel", "Ink", flat(Color(INK, 0.96), 16, Color(1, 1, 1, 0.12), 1, 10.0))
	t.add_type("Tile")
	t.set_type_variation("Tile", "PanelContainer")
	t.set_stylebox("panel", "Tile", flat(Color(CREAM_DEEP, 0.55), 12, LINE, 1, 8.0))
	# Labels.
	for spec: Array in [["Title", 22, INK, true], ["H2", 16, INK, false], ["Value", 19, SLATE, false], ["Caption", 12, SLATE_SOFT, false],
			["Small", 12.5, SLATE, false], ["Body", 14, SLATE, false], ["Light", 13, CREAM, false], ["LightValue", 17, CREAM, false],
			["Brass", 12, BRASS_DARK, false], ["Big", 27, INK, true]]:
		var nm: String = spec[0]
		t.add_type(nm)
		t.set_type_variation(nm, "Label")
		t.set_font_size("font_size", nm, int(spec[1]))
		t.set_color("font_color", nm, spec[2] as Color)
		if bool(spec[3]):
			t.set_font("font", nm, bold)
		elif nm == "Brass":
			t.set_font("font", nm, tracked)
		elif nm in ["H2", "Value", "LightValue"]:
			t.set_font("font", nm, bold)
	# Boutons.
	t.set_stylebox("normal", "Button", flat(PAPER, 14, LINE, 1, 9.0))
	t.set_stylebox("hover", "Button", flat(PAPER, 14, LINE, 1, 9.0))
	t.set_stylebox("pressed", "Button", flat(CREAM_DEEP, 14, LINE, 1, 9.0))
	t.set_stylebox("disabled", "Button", flat(Color(CREAM_DEEP, 0.6), 14, LINE, 1, 9.0))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(SLATE_SOFT, 0.6))
	t.set_font("font", "Button", bold)
	t.set_font_size("font_size", "Button", 15)
	t.add_type("Primary")
	t.set_type_variation("Primary", "Button")
	var prim: StyleBoxFlat = flat(INK, 16, Color(0, 0, 0, 0), 0, 12.0)
	prim.shadow_color = Color(0.05, 0.08, 0.14, 0.25)
	prim.shadow_size = 6
	prim.shadow_offset = Vector2(0, 2)
	t.set_stylebox("normal", "Primary", prim)
	t.set_stylebox("hover", "Primary", prim)
	t.set_stylebox("pressed", "Primary", flat(INK.darkened(0.25), 16, Color(0, 0, 0, 0), 0, 12.0))
	t.set_stylebox("disabled", "Primary", flat(Color(INK, 0.35), 16, LINE, 1, 11.0))
	t.set_color("font_color", "Primary", BRASS_LIGHT)
	t.set_color("font_hover_color", "Primary", BRASS_LIGHT)
	t.set_color("font_pressed_color", "Primary", BRASS_LIGHT)
	t.set_color("font_disabled_color", "Primary", Color(BRASS_LIGHT, 0.5))
	t.add_type("Accent")
	t.set_type_variation("Accent", "Button")
	t.set_stylebox("normal", "Accent", flat(OR, 10, Color("F0D08A"), 1, 12.0))
	t.set_stylebox("hover", "Accent", flat(OR, 10, Color("F0D08A"), 1, 12.0))
	t.set_stylebox("pressed", "Accent", flat(OR.darkened(0.18), 10, Color("F0D08A"), 1, 12.0))
	t.set_color("font_color", "Accent", INK)
	t.set_color("font_hover_color", "Accent", INK)
	t.set_color("font_pressed_color", "Accent", INK)
	t.add_type("Row")
	t.set_type_variation("Row", "Button")
	var row: StyleBoxFlat = flat(PAPER, 14, LINE, 1, 10.0)
	row.shadow_color = Color(0.30, 0.22, 0.10, 0.09)
	row.shadow_size = 5
	row.shadow_offset = Vector2(0, 2)
	t.set_stylebox("normal", "Row", row)
	t.set_stylebox("hover", "Row", row)
	t.set_stylebox("pressed", "Row", flat(CREAM_DEEP, 14, LINE, 1, 10.0))
	# Ligne de liste : zone d'appui pleine hauteur, carte dessinée en retrait (pas de trou entre deux lignes).
	t.add_type("ListRow")
	t.set_type_variation("ListRow", "Button")
	for st: String in ["normal", "hover", "pressed"]:
		var lr: StyleBoxFlat = (row if st != "pressed" else flat(CREAM_DEEP, 14, LINE, 1, 10.0)).duplicate() as StyleBoxFlat
		lr.expand_margin_top = -5.0
		lr.expand_margin_bottom = -5.0
		t.set_stylebox(st, "ListRow", lr)
	t.add_type("Seg")
	t.set_type_variation("Seg", "Button")
	t.set_stylebox("normal", "Seg", flat(Color(PAPER, 0.0), 12, LINE, 1, 7.0))
	t.set_stylebox("hover", "Seg", flat(Color(PAPER, 0.0), 12, LINE, 1, 7.0))
	t.set_stylebox("pressed", "Seg", flat(INK, 12, INK, 1, 7.0))
	t.set_stylebox("hover_pressed", "Seg", flat(INK, 12, INK, 1, 7.0))
	t.set_stylebox("disabled", "Seg", flat(Color(CREAM_DEEP, 0.5), 12, LINE, 1, 7.0))
	t.set_color("font_pressed_color", "Seg", BRASS_LIGHT)
	t.set_color("font_hover_pressed_color", "Seg", BRASS_LIGHT)
	t.set_font_size("font_size", "Seg", 13)
	t.add_type("Ghost")
	t.set_type_variation("Ghost", "Button")
	var ghost: StyleBoxEmpty = StyleBoxEmpty.new()
	ghost.set_content_margin_all(6.0)
	t.set_stylebox("normal", "Ghost", ghost)
	t.set_stylebox("hover", "Ghost", ghost)
	t.set_stylebox("pressed", "Ghost", flat(INK, 12, Color(0, 0, 0, 0), 0, 6.0))
	t.set_stylebox("hover_pressed", "Ghost", flat(INK, 9, BRASS, 1, 6.0))
	t.set_color("font_hover_pressed_color", "Ghost", BRASS_LIGHT)
	t.set_color("font_pressed_color", "Ghost", BRASS_LIGHT)
	# Curseurs.
	var track: StyleBoxFlat = flat(CREAM_DEEP, 4, LINE, 1, 0.0)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	t.set_stylebox("slider", "HSlider", track)
	var fill: StyleBoxFlat = flat(INK, 4, Color(0, 0, 0, 0), 0, 0.0)
	fill.content_margin_top = 4.0
	fill.content_margin_bottom = 4.0
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _knob(BRASS))
	t.set_icon("grabber_highlight", "HSlider", _knob(BRASS_LIGHT))
	# Défilement discret.
	var sb: StyleBoxFlat = flat(Color(BRASS, 0.0), 3, Color(0, 0, 0, 0), 0, 0.0)
	t.set_stylebox("scroll", "VScrollBar", sb)
	var grab: StyleBoxFlat = flat(Color(BRASS, 0.5), 3, Color(0, 0, 0, 0), 0, 2.0)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)
	var pb_bg: StyleBoxFlat = flat(CREAM_DEEP, 4, Color(0, 0, 0, 0), 0, 0.0)
	var pb_fg: StyleBoxFlat = flat(GREEN, 4, Color(0, 0, 0, 0), 0, 0.0)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fg)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	theme_cache = t
	return t


static func _knob(c: Color) -> ImageTexture:
	var s: int = 44
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	var r: float = s * 0.5 - 2.0
	for y: int in s:
		for x: int in s:
			var d: float = Vector2(x + 0.5 - s * 0.5, y + 0.5 - s * 0.5).length()
			var a: float = clampf(r - d + 0.5, 0.0, 1.0)
			var col: Color = c if d < r - 3.0 else INK
			if d < r * 0.35:
				col = PAPER
			img.set_pixel(x, y, Color(col, a))
	img.resize(22, 22, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(img)


# =============================================================================================
# Fabriques
# =============================================================================================

static func label(text: String, variation: String = "Body", wrap: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 10.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, variation: String = "", cb: Callable = Callable()) -> Button:
	var b: Button = Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	b.custom_minimum_size.y = 50.0
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func hbox(sep: int = 8) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


static func vbox(sep: int = 8) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v


static func spacer() -> Control:
	var c: Control = Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func card(variation: String = "Card") -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.theme_type_variation = variation
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## Ligne « libellé ……… valeur ».
static func kv(key: String, value: String, value_color: Color = SLATE, strong: bool = false) -> HBoxContainer:
	var h: HBoxContainer = hbox(6)
	var k: Label = label(key, "Small")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(k)
	var v: Label = label(value, "H2" if strong else "Small")
	v.add_theme_color_override("font_color", value_color)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(v)
	return h


static func chip(text: String, bg: Color, fg: Color = PAPER) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	var s: StyleBoxFlat = flat(bg, 8, Color(0, 0, 0, 0), 0, 0.0)
	s.content_margin_left = 7.0
	s.content_margin_right = 7.0
	s.content_margin_top = 2.0
	s.content_margin_bottom = 3.0
	p.add_theme_stylebox_override("panel", s)
	var l: Label = label(text, "Caption")
	l.add_theme_color_override("font_color", fg)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


## Filet laiton fin (ligne horizontale qui s'étire).
static func rule(alpha: float = 0.45) -> ColorRect:
	var c: ColorRect = ColorRect.new()
	c.color = Color(BRASS, alpha)
	c.custom_minimum_size = Vector2(0, 1)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Petit losange dessiné (le caractère équivalent manque dans la police : le navigateur affichait un carré).
static func diamond(side: float, col: Color) -> Control:
	var c: Control = Control.new()
	c.custom_minimum_size = Vector2(side, side)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var r: float = side * 0.5
		c.draw_colored_polygon(PackedVector2Array([Vector2(r, 0.0), Vector2(side, r), Vector2(r, side), Vector2(0.0, r)]), col))
	return c


## Séparateur « filet — losange — filet » en laiton.
static func separator() -> Control:
	var h: HBoxContainer = hbox(6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(rule(0.4))
	h.add_child(diamond(6.0, Color(BRASS, 0.8)))
	h.add_child(rule(0.4))
	return h


## Titre de section : capitales espacées en laiton suivies d'un filet.
static func section(title: String) -> Control:
	var h: HBoxContainer = hbox(10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = label(title.to_upper(), "Brass")
	l.add_theme_constant_override("outline_size", 1)
	l.add_theme_color_override("font_outline_color", BRASS_DARK)
	h.add_child(l)
	h.add_child(rule(0.5))
	return h


static func progress(v: float, col: Color = GREEN) -> ProgressBar:
	var p: ProgressBar = ProgressBar.new()
	p.min_value = 0.0
	p.max_value = 1.0
	p.value = clampf(v, 0.0, 1.0)
	p.show_percentage = false
	p.custom_minimum_size = Vector2(0, 8)
	var fg: StyleBoxFlat = flat(col, 4, Color(0, 0, 0, 0), 0, 0.0)
	p.add_theme_stylebox_override("fill", fg)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Montant court pour les étiquettes de carte : « 245 k€ », « 1,2 M€ ».
static func short_money(v: int) -> String:
	if absi(v) >= 1000000:
		return ("%.1f" % (float(v) / 1000000.0)).replace(".", ",") + " M€"
	if absi(v) >= 1000:
		return str(int(round(float(v) / 1000.0))) + " k€"
	return str(v) + " €"


static func stars(n: int) -> String:
	var s: String = ""
	for i: int in 5:
		s += "★" if i < n else "☆"
	return s


static func dpe_color(i: int) -> Color:
	var cols: Array[Color] = [Color("2F8A4A"), Color("5BA145"), Color("A6C23A"), Color("E2C53A"), Color("E59A30"), Color("D8622A"), Color("C0302A")]
	return cols[clampi(i, 0, 6)]


## En-tête de fiche : vignette illustrée du type de bien, surtitre laiton, chiffre clé en grand.
static func hero(vignette: String, eyebrow: String, value: String, caption: String = "") -> PanelContainer:
	var c: PanelContainer = card()
	var h: HBoxContainer = hbox(14)
	c.add_child(h)
	h.add_child(Icon.make(vignette, INK, 78.0))
	var v: VBoxContainer = vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(label(eyebrow.to_upper(), "Brass"))
	v.add_child(label(value, "Big"))
	if caption != "":
		v.add_child(label(caption, "Caption", true))
	h.add_child(v)
	return c


## En-tête de fiche : carte postale du bien en pleine largeur, le chiffre écrit sur la neige du bas.
static func postcard(photo: String, eyebrow: String, value: String, caption: String = "", h: float = 176.0, big: String = "Big") -> Control:
	var box: Control = Control.new()
	box.custom_minimum_size = Vector2(0, h)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ph: Photo = Photo.make(photo, Vector2.ZERO, 18.0)
	ph.frame = Color(BRASS, 0.55)
	ph.shade = 0.86 if not photo.begins_with("dom/") else 0.5      # scènes de nuit : déjà sombres
	ph.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(ph)
	var v: VBoxContainer = vbox(-2)
	v.alignment = BoxContainer.ALIGNMENT_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 16
	v.offset_right = -16
	v.offset_bottom = -12
	var e: Label = label(eyebrow.to_upper(), "Brass")
	e.add_theme_color_override("font_color", BRASS_LIGHT)
	v.add_child(e)
	var b: Label = label(value, big)
	b.add_theme_color_override("font_color", CREAM)
	b.clip_text = true
	v.add_child(b)
	if caption != "":
		var c: Label = label(caption, "Caption")
		c.add_theme_color_override("font_color", MIST)
		c.clip_text = true
		v.add_child(c)
	box.add_child(v)
	return box


## Tuile de chiffre clé (titre court, valeur en gras).
static func stat(title: String, value: String, col: Color = INK, dark: bool = false) -> PanelContainer:
	var p: PanelContainer = card("Tile")
	if dark:
		p.add_theme_stylebox_override("panel", flat(Color(PAPER, 0.07), 12, Color(BRASS_LIGHT, 0.30), 1, 8.0))
		col = CREAM if col == INK else col
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = vbox(1)
	p.add_child(v)
	var t: Label = label(title, "Caption")
	if dark:
		t.add_theme_color_override("font_color", BRASS_LIGHT)
	t.clip_text = true
	v.add_child(t)
	var val: Label = label(value, "H2")
	val.add_theme_color_override("font_color", col)
	val.clip_text = true
	v.add_child(val)
	return p


## Rangée de tuiles : [[titre, valeur, couleur?], ...].
static func stats_row(items: Array, dark: bool = false) -> HBoxContainer:
	var h: HBoxContainer = hbox(8)
	for it: Variant in items:
		var a: Array = it as Array
		h.add_child(stat(String(a[0]), String(a[1]), a[2] as Color if a.size() > 2 else INK, dark))
	return h
