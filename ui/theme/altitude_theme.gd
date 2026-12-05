class_name AltitudeTheme
extends RefCounted
## Thème « station alpine haut de gamme » construit par code : panneaux crème cassé à liseré laiton,
## plaques émaillées (bleu nuit, crème) pour les boutons, titrage Caladea en capitales espacées, rouge alpin
## réservé aux accents. Texte ardoise.
## Toutes les tailles sont en points (le HUD applique lui-même l'échelle écran → points).
##
## Variations de type disponibles :
##   PanelContainer : "GlassPanel" (verre clair), "GlassPill" (pilule compacte), "PerfPanel" (ardoise discrète)
##   Button         : "HudButton" (outil de construction), "SegmentButton" (vitesse)
##   Label          : "ValueLabel" (chiffres en grand), "CaptionLabel" (petite légende), "ToolLabel", "PerfLabel"

const SLATE: Color = Color("1F2A33")
const SLATE_SOFT: Color = Color("4A5A66")
const BRASS: Color = Color("C8A15A")
const BRASS_DARK: Color = Color("9C7A3C")
const BRASS_LIGHT: Color = Color("E9D3A1")
const SNOW_WHITE: Color = Color("FBFAF7")
const CREAM: Color = Color("F4EEE2")
const CREAM_DEEP: Color = Color("E8DEC9")
const INK: Color = Color("1D3447")
const ALPINE_RED: Color = Color("A8232C")
const GLASS: Color = Color(0.957, 0.933, 0.886, 0.94)
const GLASS_HOVER: Color = Color(0.975, 0.955, 0.915, 0.97)
const GLASS_PRESSED: Color = Color(0.91, 0.87, 0.78, 0.97)
const SELECTED: Color = Color(0.114, 0.204, 0.278, 0.95)
const SHADOW: Color = Color(0.12, 0.08, 0.04, 0.18)
const RADIUS: int = 9

static var _msdf_font: FontFile
static var _display_font: FontFile


## compact = écran de téléphone (portrait < 600 pt de large, ou paysage < 480 pt de haut) : typographie resserrée.
static func build(compact: bool = false) -> Theme:
	var t: Theme = Theme.new()
	var base: Font = base_font()
	var regular: FontVariation = FontVariation.new()
	regular.base_font = base
	var bold: FontVariation = FontVariation.new()
	bold.base_font = base
	bold.spacing_glyph = 1
	var semi: FontVariation = FontVariation.new()
	semi.base_font = base
	semi.spacing_glyph = 1

	var fs_default: int = 13 if compact else 15
	var fs_value: int = 18 if compact else 24
	var fs_caption: int = 11 if compact else 12
	var fs_tool: int = 11 if compact else 12

	t.default_font = regular
	t.default_font_size = fs_default

	# --- Panneaux ---
	t.set_stylebox("panel", "PanelContainer", _glass(GLASS, BRASS, 1, RADIUS, 8.0 if compact else 10.0))
	t.add_type("GlassPanel")
	t.set_type_variation("GlassPanel", "PanelContainer")
	var gp: StyleBoxFlat = _glass(GLASS, BRASS, 1, RADIUS, 6.0 if compact else 10.0)
	gp.content_margin_left = 10.0 if compact else 14.0
	gp.content_margin_right = 12.0 if compact else 16.0
	gp.content_margin_top = 4.0 if compact else 7.0
	gp.content_margin_bottom = 4.0 if compact else 7.0
	t.set_stylebox("panel", "GlassPanel", gp)
	t.add_type("GlassPill")
	t.set_type_variation("GlassPill", "PanelContainer")
	var pill: StyleBoxFlat = _glass(GLASS, BRASS, 1, RADIUS, 6.0 if compact else 10.0)
	pill.set_content_margin_all(3.0 if compact else 4.0)
	t.set_stylebox("panel", "GlassPill", pill)
	t.add_type("PerfPanel")
	t.set_type_variation("PerfPanel", "PanelContainer")
	var perf: StyleBoxFlat = _glass(Color(SLATE, 0.80), Color(BRASS, 0.55), 1, 10, 6.0)
	perf.content_margin_left = 10.0
	perf.content_margin_right = 10.0
	perf.content_margin_top = 6.0
	perf.content_margin_bottom = 7.0
	t.set_stylebox("panel", "PerfPanel", perf)

	# --- Labels ---
	t.set_color("font_color", "Label", SLATE)
	t.add_type("ValueLabel")
	t.set_type_variation("ValueLabel", "Label")
	t.set_font("font", "ValueLabel", bold)
	t.set_font_size("font_size", "ValueLabel", fs_value)
	t.set_color("font_color", "ValueLabel", SLATE)
	_weight(t, "ValueLabel", SLATE, 2)
	t.add_type("CaptionLabel")
	t.set_type_variation("CaptionLabel", "Label")
	t.set_font("font", "CaptionLabel", semi)
	t.set_font_size("font_size", "CaptionLabel", fs_caption)
	t.set_color("font_color", "CaptionLabel", SLATE_SOFT)
	_weight(t, "CaptionLabel", SLATE_SOFT, 1)
	t.add_type("ToolLabel")
	t.set_type_variation("ToolLabel", "Label")
	t.set_font("font", "ToolLabel", semi)
	t.set_font_size("font_size", "ToolLabel", fs_tool)
	t.set_color("font_color", "ToolLabel", SLATE)
	_weight(t, "ToolLabel", SLATE, 1)
	t.add_type("PerfLabel")
	t.set_type_variation("PerfLabel", "Label")
	t.set_font("font", "PerfLabel", semi)
	t.set_font_size("font_size", "PerfLabel", 11 if compact else 12)
	t.set_color("font_color", "PerfLabel", Color(0.93, 0.94, 0.95))
	_weight(t, "PerfLabel", Color(0.93, 0.94, 0.95), 1)
	t.set_constant("line_spacing", "PerfLabel", 1)

	# --- Boutons ---
	for type_name: String in ["HudButton", "SegmentButton"]:
		t.add_type(type_name)
		t.set_type_variation(type_name, "Button")
		var r: int = 11 if type_name == "HudButton" else 10
		# État normal transparent : StyleBoxEmpty (rien à dessiner, pas d'appel de dessin), mêmes marges.
		var normal: StyleBoxEmpty = StyleBoxEmpty.new()
		normal.set_content_margin_all(4.0)
		var hover: StyleBoxFlat = _flat(Color(1, 1, 1, 0.75), Color(BRASS, 0.9), 1, r)
		var selected: StyleBoxFlat = _flat(SELECTED, BRASS, 1, r)
		var focus: StyleBoxEmpty = StyleBoxEmpty.new()
		t.set_stylebox("normal", type_name, normal)
		t.set_stylebox("hover", type_name, hover)
		t.set_stylebox("pressed", type_name, selected)          # état « sélectionné » (toggle)
		t.set_stylebox("hover_pressed", type_name, selected)
		t.set_stylebox("disabled", type_name, normal)
		t.set_stylebox("focus", type_name, focus)
		t.set_font("font", type_name, semi)
		t.set_font_size("font_size", type_name, fs_tool)
		t.set_color("font_color", type_name, SLATE)
		t.set_color("font_hover_color", type_name, SLATE)
		t.set_color("font_pressed_color", type_name, BRASS_LIGHT)
	# Bouton générique (pour les écrans futurs).
	t.set_stylebox("normal", "Button", _glass(GLASS, BRASS, 1, RADIUS, 6.0))
	t.set_stylebox("hover", "Button", _glass(GLASS_HOVER, BRASS, 1, RADIUS, 8.0))
	t.set_stylebox("pressed", "Button", _flat(GLASS_PRESSED, BRASS, 1, RADIUS))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", SLATE)
	t.set_color("font_hover_color", "Button", SLATE)
	t.set_color("font_pressed_color", "Button", SLATE)
	touch_fix(t)
	return t


## -1 : détection automatique ; 0 / 1 : forcé (tests).
static var touch_override: int = -1


## Écran tactile : il n'y a pas de survol. Sans correction, le doigt levé laisse le « pointeur » sur le
## bouton et son état survolé reste allumé (Pistes, « + »… paraissent encore enfoncés).
static func is_touch() -> bool:
	if touch_override >= 0:
		return touch_override == 1
	return DisplayServer.is_touchscreen_available()


## Sur écran tactile, l'état « survol » de chaque bouton du thème reprend l'état normal (ou appuyé).
## À appeler sur un thème fini (après ses variations propres).
static func touch_fix(t: Theme) -> void:
	if not is_touch():
		return
	for type_name: String in t.get_stylebox_type_list():
		if t.has_stylebox("hover", type_name) and t.has_stylebox("normal", type_name):
			t.set_stylebox("hover", type_name, t.get_stylebox("normal", type_name))
		if t.has_stylebox("hover_pressed", type_name) and t.has_stylebox("pressed", type_name):
			t.set_stylebox("hover_pressed", type_name, t.get_stylebox("pressed", type_name))
	for type_name2: String in t.get_color_type_list():
		if t.has_color("font_hover_color", type_name2) and t.has_color("font_color", type_name2):
			t.set_color("font_hover_color", type_name2, t.get_color("font_color", type_name2))


# --- Points d'écran et zones sûres (partagés par le HUD, la barre de construction, le chargement) ---

## Facteur pixels physiques → points (ex. 3 sur iPhone). ALTITUDE_SCREEN_SCALE le force (captures).
static func screen_scale() -> float:
	var env: String = OS.get_environment("ALTITUDE_SCREEN_SCALE")
	if env != "":
		return maxf(float(env), 0.1)
	return maxf(DisplayServer.screen_get_scale(), 0.01)


## Unités du viewport par point d'écran (le projet s'étire : 1 pt ≠ 1 unité).
static func units_per_pt(vp: Viewport) -> float:
	var vis: Vector2 = vp.get_visible_rect().size
	var win: Vector2 = Vector2(DisplayServer.window_get_size())
	if vp is SubViewport or win.y <= 0.0:
		return 1.0  # tests : une SubViewport est mesurée directement en points
	return vis.y / (win.y / screen_scale())


## Marges sûres en pt (gauche, haut, droite, bas) : encoche, île dynamique, barre d'accueil.
static func safe_insets_pt() -> Vector4:
	var win: Rect2i = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var inter: Rect2i = win.intersection(safe)
	if inter.size.x <= 0 or inter.size.y <= 0:
		return Vector4.ZERO
	var sc: float = screen_scale()
	return Vector4(
		float(inter.position.x - win.position.x),
		float(inter.position.y - win.position.y),
		float(win.end.x - inter.end.x),
		float(win.end.y - inter.end.y)) / sc


## Retour à la ligne calculé (mot à mot) : renvoie le texte avec des « \n », dont chaque ligne tient dans
## max_w. On évite l'autowrap des Label, dont la hauteur minimale dépend d'une largeur pas encore connue.
static func wrap_text(text: String, font: Font, font_size: int, max_w: float) -> String:
	var out: PackedStringArray = PackedStringArray()
	for para: String in fr_glue(text).split("\n"):
		var line: String = ""
		for word: String in para.split(" ", false):
			var trial: String = word if line == "" else line + " " + word
			if line != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > max_w:
				out.append(line)
				line = word
			else:
				line = trial
		out.append(line)
	# Les espaces insécables ont servi à ne pas couper ; le texte affiché garde des espaces simples.
	return "\n".join(out).replace(NBSP, " ")


const NBSP: String = "\u00A0"


## Typographie française : jamais de retour à la ligne juste après « ni juste avant », :, ;, !, ?, %
## (espaces insécables), ni entre un nombre et son unité courte (« 25 % », « 3 000 »).
static func fr_glue(text: String) -> String:
	var s: String = text.replace("« ", "«" + NBSP).replace(" »", NBSP + "»")
	for p: String in [" :", " ;", " !", " ?", " %"]:
		s = s.replace(p, NBSP + p.substr(1))
	return s


## Vrai pour un écran de téléphone (taille en points).
static func is_phone(pt_size: Vector2) -> bool:
	return pt_size.x < 600.0 or pt_size.y < 480.0


## Police par défaut de Godot en MSDF : reste nette quel que soit le facteur d'échelle
## (le HUD est mis à l'échelle en points, ce qui flouterait une police rastérisée).
static func base_font() -> Font:
	if _msdf_font == null:
		var src: FontFile = ThemeDB.fallback_font as FontFile
		if src == null:
			return ThemeDB.fallback_font
		_msdf_font = src.duplicate() as FontFile
		_msdf_font.multichannel_signed_distance_field = true
		_msdf_font.msdf_pixel_range = 16
		# 72 (et non 48) : le moteur dimensionne la texture de glyphes à ~8 × msdf_size (puissance de 2),
		# soit 1024² au lieu de 512². Tous les glyphes du jeu tiennent alors dans UNE texture : un texte
		# ne se découpe plus en plusieurs appels de dessin (2 à 4 par étiquette avant).
		_msdf_font.msdf_size = 72
	return _msdf_font


## Police de titrage (Caladea Bold, OFL) : enseignes, titres de fiches, en-têtes en capitales espacées.
static func display_font() -> Font:
	if _display_font == null:
		var src: FontFile = load("res://ui/theme/fonts/Caladea-Bold.ttf") as FontFile
		if src == null:
			return base_font()
		_display_font = src.duplicate() as FontFile
		_display_font.multichannel_signed_distance_field = true
		_display_font.msdf_pixel_range = 16
		_display_font.msdf_size = 48
	return _display_font


## Graisse simulée : contour MSDF de la couleur du texte (net, sans les artefacts de l'embolden en MSDF).
static func _weight(t: Theme, type_name: String, col: Color, px: int) -> void:
	t.set_color("font_outline_color", type_name, col)
	t.set_constant("outline_size", type_name, px)


static func _flat(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.corner_detail = 6
	s.anti_aliasing = true
	s.anti_aliasing_size = 0.8
	s.set_content_margin_all(4.0)
	return s


static func _glass(bg: Color, border: Color, bw: int, radius: int, shadow: float) -> StyleBoxFlat:
	var s: StyleBoxFlat = _flat(bg, Color(border, 0.85), bw, radius)
	s.shadow_color = SHADOW
	s.shadow_size = int(shadow)
	s.shadow_offset = Vector2(0.0, shadow * 0.3)
	return s
