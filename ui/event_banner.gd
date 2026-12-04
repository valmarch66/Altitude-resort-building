class_name EventBanner
extends CanvasLayer
## Bandeau discret du jour (étape 5) : « Coupe de géant aujourd'hui · Grand beau ».
## Centré juste sous le HUD du haut (Hud.top_reserved_px), invisible quand il n'y a rien à annoncer
## et pendant la nuit. Lit ResortSim.events, n'écrit jamais la simulation.

var sim: ResortSim
var hud: Hud
var _panel: PanelContainer
var _label: Label
var _text: String = "?"


func _ready() -> void:
	layer = 9   # sous le HUD (10) et les feuilles
	_panel = PanelContainer.new()
	_panel.name = "EventBanner"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(AltitudeTheme.SLATE, 0.82)
	sb.border_color = Color(AltitudeTheme.BRASS, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	_panel.add_theme_stylebox_override("panel", sb)
	_label = Label.new()
	_label.add_theme_font_override("font", AltitudeTheme.base_font())
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", AltitudeTheme.BRASS_LIGHT)
	_panel.add_child(_label)
	add_child(_panel)
	_panel.visible = false


func setup(p_sim: ResortSim, p_hud: Hud) -> void:
	sim = p_sim
	hud = p_hud


func _process(_delta: float) -> void:
	if sim == null:
		return
	var t: String = "" if sim.clock.is_night() else sim.events.banner_text()
	if t != _text:
		_text = t
		_label.text = t
		_panel.visible = t != ""
		_panel.size = Vector2.ZERO
	if not _panel.visible:
		return
	var u: float = AltitudeTheme.units_per_pt(get_viewport())
	_panel.scale = Vector2(u, u)
	var vp: Rect2 = get_viewport().get_visible_rect()
	var top: float = hud.top_reserved_px() if hud != null else 60.0
	_panel.position = Vector2(vp.position.x + (vp.size.x - _panel.size.x * u) * 0.5, top + 2.0 * u)


## Rectangle du bandeau (pixels du viewport), Rect2() s'il est caché : le bandeau de récompense l'évite.
func rect_px() -> Rect2:
	if _panel == null or not _panel.visible:
		return Rect2()
	return Rect2(_panel.position, _panel.size * _panel.scale)
