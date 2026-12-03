class_name AltitudeTheme
extends RefCounted
## Thème « premium alpine » construit par code : verre givré clair, liserés laiton fins, texte ardoise.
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
const GLASS: Color = Color(0.965, 0.972, 0.982, 0.80)
const GLASS_HOVER: Color = Color(0.99, 0.99, 0.995, 0.92)
const GLASS_PRESSED: Color = Color(0.93, 0.89, 0.80, 0.95)
const SELECTED: Color = Color(0.122, 0.165, 0.2, 0.92)
const SHADOW: Color = Color(0.06, 0.10, 0.16, 0.16)
const RADIUS: int = 14

static var _msdf_font: FontFile


## compact = écran de téléphone en paysage (hauteur < ~480 pt) : typographie resserrée.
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
	var fs_value: int = 19 if compact else 24
	var fs_caption: int = 10 if compact else 12
	var fs_tool: int = 10 if compact else 12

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
		var normal: StyleBoxFlat = _flat(Color(1, 1, 1, 0.0), Color(0, 0, 0, 0), 0, r)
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
	return t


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
		_msdf_font.msdf_size = 48
	return _msdf_font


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
