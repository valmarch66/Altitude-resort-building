class_name LoadingScreen
extends CanvasLayer
## Écran de chargement pendant la génération du monde : ciel de fin de journée, silhouette de montagne,
## titre, barre de progression laiton et étape en cours. Disparaît en fondu avec finish().
## Tailles en points d'écran (comme le HUD). En portrait, les crêtes sont plus hautes et moins nombreuses,
## et le titre se place au tiers supérieur du ciel.

const SKY_TOP: Color = Color("2B3A55")
const SKY_LOW: Color = Color("E9B98F")
const RIDGE_FAR: Color = Color("8A8FAE")
const RIDGE_MID: Color = Color("5D6A8C")
const RIDGE_NEAR: Color = Color("344262")

var _root: Control
var _bar_fill: ColorRect
var _bar_back: ColorRect
var _status: Label
var _progress: float = 0.0
var _sky: GradientTexture2D


func _init() -> void:
	layer = 100


func _ready() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = AltitudeTheme.build(_is_compact())
	add_child(_root)
	_fit_root()
	get_viewport().size_changed.connect(_fit_root)
	var bg: Control = Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.draw.connect(_draw_backdrop.bind(bg))
	bg.resized.connect(bg.queue_redraw)
	_root.add_child(bg)

	var box: VBoxContainer = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position.y -= 40.0 if not _is_portrait() else 0.0
	if _is_portrait():
		box.anchor_top = 0.36
		box.anchor_bottom = 0.36
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	_root.add_child(box)
	var title: Label = Label.new()
	title.text = "ALTITUDE"
	title.theme_type_variation = "ValueLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52 if _is_portrait() else (44 if _is_compact() else 64))
	title.add_theme_color_override("font_color", AltitudeTheme.SNOW_WHITE)
	title.add_theme_constant_override("outline_size", 0)
	box.add_child(title)
	var sub: Label = Label.new()
	sub.text = "RESORT BUILDER"
	sub.theme_type_variation = "CaptionLabel"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", AltitudeTheme.BRASS_LIGHT)
	box.add_child(sub)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 18)
	box.add_child(spacer)
	_bar_back = ColorRect.new()
	_bar_back.custom_minimum_size = Vector2(220 if _is_portrait() else 240, 4)
	_bar_back.color = Color(1, 1, 1, 0.22)
	_bar_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_bar_back)
	_bar_fill = ColorRect.new()
	_bar_fill.color = AltitudeTheme.BRASS
	_bar_fill.size = Vector2(0, 4)
	_bar_back.add_child(_bar_fill)
	_status = Label.new()
	_status.theme_type_variation = "CaptionLabel"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", Color(1, 1, 1, 0.78))
	box.add_child(_status)


## Met à jour la barre (0..1) et le libellé de l'étape en cours.
func set_progress(value: float, status: String) -> void:
	_progress = clampf(value, 0.0, 1.0)
	if _status != null:
		_status.text = status
		_bar_fill.size = Vector2(_bar_back.custom_minimum_size.x * _progress, 4)


## Termine : barre pleine, fondu, puis libération.
func finish() -> void:
	set_progress(1.0, "")
	var tw: Tween = create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_delay(0.1)
	tw.tween_callback(queue_free)


## Taille de l'écran en points.
func _pt_size() -> Vector2:
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp == null:
		return Vector2(1280, 720)
	return vp.get_visible_rect().size / AltitudeTheme.units_per_pt(vp)


func _is_compact() -> bool:
	return AltitudeTheme.is_phone(_pt_size())


func _is_portrait() -> bool:
	var s: Vector2 = _pt_size()
	return s.y > s.x


## Le contenu est dessiné en points, puis mis à l'échelle du viewport.
func _fit_root() -> void:
	var vp: Viewport = get_viewport()
	var u: float = AltitudeTheme.units_per_pt(vp)
	var vis: Rect2 = vp.get_visible_rect()
	_root.position = vis.position
	_root.scale = Vector2(u, u)
	_root.size = vis.size / u


## Ciel en dégradé lisse (texture), étoiles discrètes, trois plans de crêtes en bas de l'écran.
func _draw_backdrop(c: Control) -> void:
	var sz: Vector2 = c.size
	if _sky == null:
		var g: Gradient = Gradient.new()
		g.set_color(0, SKY_TOP)
		g.set_color(1, SKY_LOW)
		g.add_point(0.55, Color("6B6F8E"))
		_sky = GradientTexture2D.new()
		_sky.gradient = g
		_sky.fill_from = Vector2(0.5, 0.0)
		_sky.fill_to = Vector2(0.5, 1.0)
		_sky.width = 4
		_sky.height = 256
	c.draw_texture_rect(_sky, Rect2(Vector2.ZERO, sz), false)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	for i: int in 60:
		var p: Vector2 = Vector2(rng.randf() * sz.x, rng.randf() * sz.y * 0.4)
		c.draw_circle(p, rng.randf_range(0.6, 1.4), Color(1, 1, 1, rng.randf_range(0.15, 0.5)))
	# Portrait : crêtes moins nombreuses (pics moins pointus) et plus présentes à l'écran.
	var aspect: float = sz.x / maxf(sz.y, 1.0)
	var k: float = clampf(aspect / 1.78, 0.4, 1.0)
	var tall: float = 1.0 if aspect >= 1.0 else 1.25
	c.draw_colored_polygon(_ridge(sz, 0.80 - 0.06 * (tall - 1.0) * 4.0, 0.16 * tall * k * 1.4 if aspect < 1.0 else 0.16, maxi(3, int(11 * k)), 3), RIDGE_FAR)
	c.draw_colored_polygon(_ridge(sz, 0.88 - 0.04 * (tall - 1.0) * 4.0, 0.13 * tall * k * 1.4 if aspect < 1.0 else 0.13, maxi(3, int(9 * k)), 5), RIDGE_MID)
	c.draw_colored_polygon(_ridge(sz, 0.96, 0.10 * tall * k * 1.4 if aspect < 1.0 else 0.10, maxi(2, int(7 * k)), 9), RIDGE_NEAR)


## Polygone de crête dentelée et déterministe : `base` = pied (fraction de la hauteur), `amp` = pics.
func _ridge(sz: Vector2, base: float, amp: float, peaks: int, seed_value: int) -> PackedVector2Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var pts: PackedVector2Array = PackedVector2Array()
	pts.append(Vector2(0.0, sz.y))
	var n: int = peaks * 2
	for i: int in n + 1:
		var x: float = float(i) / n * sz.x + (rng.randf_range(-0.3, 0.3) * sz.x / n if i > 0 and i < n else 0.0)
		var h: float = rng.randf_range(0.55, 1.0) if i % 2 == 0 else rng.randf_range(0.0, 0.35)
		pts.append(Vector2(x, sz.y * (base - amp * h)))
	pts.append(Vector2(sz.x, sz.y))
	return pts
