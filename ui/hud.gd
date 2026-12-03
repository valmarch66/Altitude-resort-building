class_name Hud
extends CanvasLayer
## HUD squelette, mode paysage. Tout est construit en code avec AltitudeTheme.
##   haut-gauche : argent (appui long 1,5 s = panneau de performance)
##   haut-centre : jour + heure
##   haut-droite : étoiles de station (0–5) + vitesse (pause, ×1, ×2, ×3)
##   bord droit  : barre de construction verticale (Pistes, Remontées, Village, Routes, Démolir)
## Les tailles sont exprimées en points d'écran (pt) : le HUD calcule lui-même l'échelle pt → unités
## du viewport, pour garder des cibles tactiles ≥ 44 pt quel que soit l'étirement du projet.
## Les zones sûres (encoche, barre d'accueil) viennent de DisplayServer.get_display_safe_area().

signal speed_selected(index: int)       ## 0 = pause, 1..3 = ×1..×3
signal tool_selected(tool_id: String)   ## "" = aucun outil
signal perf_toggled(visible: bool)

const TOOLS: Array[Dictionary] = [
	{"id": "pistes", "label": "Pistes", "icon": HudIcon.Kind.PISTE},
	{"id": "lifts", "label": "Remontées", "icon": HudIcon.Kind.LIFT},
	{"id": "village", "label": "Village", "icon": HudIcon.Kind.VILLAGE},
	{"id": "roads", "label": "Routes", "icon": HudIcon.Kind.ROAD},
	{"id": "demolish", "label": "Démolir", "icon": HudIcon.Kind.DEMOLISH},
]
const SPEED_ICONS: Array[HudIcon.Kind] = [HudIcon.Kind.PAUSE, HudIcon.Kind.SPEED1, HudIcon.Kind.SPEED2, HudIcon.Kind.SPEED3]
const SPEED_NAMES: Array[String] = ["Pause", "Vitesse ×1", "Vitesse ×2", "Vitesse ×3"]
const LONG_PRESS_S: float = 1.5

## Multiplicateur d'échelle utilisateur (réglage d'accessibilité futur).
@export var ui_scale: float = 1.0
## Zones sûres simulées en pt (gauche, haut, droite, bas) pour tester l'encoche sur PC. (-1 = réel)
var simulated_safe_insets: Vector4 = Vector4(-1, -1, -1, -1)

var root: Control
var perf_overlay: PerfOverlay

var _compact: bool = false
var _built_compact: int = -1
var _money_panel: PanelContainer
var _money_label: Label
var _time_panel: PanelContainer
var _day_label: Label
var _clock_label: Label
var _right_group: HBoxContainer
var _stars: Array[HudIcon] = []
var _star_label: Label
var _speed_buttons: Array[HudButton] = []
var _build_panel: PanelContainer
var _tool_buttons: Array[HudButton] = []
var _scrim: TextureRect
var _press_timer: Timer
var _press_tween: Tween

var _money: int = 12500
var _day: int = 1
var _minutes: int = 8 * 60 + 30
var _star_count: int = 0
var _speed: int = 1


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.name = "HudRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_press_timer = Timer.new()
	_press_timer.one_shot = true
	_press_timer.wait_time = LONG_PRESS_S
	_press_timer.timeout.connect(_on_long_press)
	add_child(_press_timer)
	get_viewport().size_changed.connect(_relayout)
	_relayout()


# --- API publique ---------------------------------------------------------------------------------

func set_money(amount: int) -> void:
	_money = amount
	if _money_label != null:
		_money_label.text = format_thousands(amount)


func set_clock(day: int, minutes_of_day: int) -> void:
	_day = day
	_minutes = minutes_of_day
	if _clock_label != null:
		_day_label.text = "JOUR %d" % day
		_clock_label.text = "%02d:%02d" % [(minutes_of_day / 60) % 24, minutes_of_day % 60]


func set_stars(count: int) -> void:
	_star_count = clampi(count, 0, 5)
	for i: int in _stars.size():
		_stars[i].filled = i < _star_count
	if _star_label != null:
		_star_label.text = "%d/5" % _star_count


func set_speed(index: int) -> void:
	_speed = clampi(index, 0, 3)
	if _speed < _speed_buttons.size():
		_speed_buttons[_speed].set_pressed_no_signal(true)
		for b: HudButton in _speed_buttons:
			b.queue_redraw()


func toggle_perf() -> void:
	perf_overlay.toggle()
	perf_toggled.emit(perf_overlay.visible)


## « 12500 » → « 12 500 » (espace insécable).
static func format_thousands(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	var c: int = 0
	for i: int in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = " " + out
	return ("-" if n < 0 else "") + out


# --- Construction ---------------------------------------------------------------------------------

func _build(compact: bool) -> void:
	for c: Node in root.get_children():
		c.queue_free()
	_stars.clear()
	_speed_buttons.clear()
	_tool_buttons.clear()
	root.theme = AltitudeTheme.build(compact)
	var bar_h: float = 44.0 if compact else 52.0

	# Voile dégradé en haut : améliore la lisibilité sur ciel clair sans boîte visible.
	_scrim = TextureRect.new()
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(AltitudeTheme.SLATE, 0.10))
	grad.set_color(1, Color(AltitudeTheme.SLATE, 0.0))
	var gt: GradientTexture2D = GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 4
	gt.height = 64
	_scrim.texture = gt
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_scrim)

	# Argent.
	_money_panel = PanelContainer.new()
	_money_panel.theme_type_variation = "GlassPanel"
	_money_panel.custom_minimum_size = Vector2(0.0, bar_h)
	_money_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_money_panel.tooltip_text = "Trésorerie (appui long : performances)"
	_money_panel.gui_input.connect(_on_money_input)
	_money_panel.mouse_exited.connect(func() -> void:
		_press_timer.stop()
		_reset_press_feedback())
	var mh: HBoxContainer = _hbox(8 if compact else 10)
	_money_panel.add_child(mh)
	mh.add_child(HudIcon.new(HudIcon.Kind.COIN, 22.0 if compact else 28.0))
	_money_label = Label.new()
	_money_label.theme_type_variation = "ValueLabel"
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_money_label.custom_minimum_size.x = 64.0 if compact else 86.0
	mh.add_child(_money_label)
	root.add_child(_money_panel)

	# Jour / heure.
	_time_panel = PanelContainer.new()
	_time_panel.theme_type_variation = "GlassPanel"
	_time_panel.custom_minimum_size = Vector2(0.0, bar_h)
	_time_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var th: HBoxContainer = _hbox(7 if compact else 10)
	_time_panel.add_child(th)
	th.add_child(HudIcon.new(HudIcon.Kind.CLOCK, 18.0 if compact else 24.0))
	var tv: VBoxContainer = VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", -3 if compact else -2)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(tv)
	_day_label = Label.new()
	_day_label.theme_type_variation = "CaptionLabel"
	_day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(_day_label)
	_clock_label = Label.new()
	_clock_label.theme_type_variation = "ValueLabel"
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(_clock_label)
	root.add_child(_time_panel)

	# Étoiles + vitesse.
	_right_group = _hbox(6 if compact else 10)
	root.add_child(_right_group)
	var sp: PanelContainer = PanelContainer.new()
	sp.theme_type_variation = "GlassPanel"
	sp.custom_minimum_size = Vector2(0.0, bar_h)
	sp.mouse_filter = Control.MOUSE_FILTER_STOP
	sp.tooltip_text = "Note de la station"
	var sh: HBoxContainer = _hbox(1 if compact else 2)
	sp.add_child(sh)
	for i: int in 5:
		var st: HudIcon = HudIcon.new(HudIcon.Kind.STAR, 14.0 if compact else 19.0)
		_stars.append(st)
		sh.add_child(st)
	_star_label = Label.new()
	_star_label.theme_type_variation = "CaptionLabel"
	_star_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var spacer: Control = Control.new()
	spacer.custom_minimum_size.x = 3.0 if compact else 5.0
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(spacer)
	sh.add_child(_star_label)
	_right_group.add_child(sp)

	var speed_panel: PanelContainer = PanelContainer.new()
	speed_panel.theme_type_variation = "GlassPill"
	speed_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sph: HBoxContainer = _hbox(2)
	speed_panel.add_child(sph)
	var speed_group: ButtonGroup = ButtonGroup.new()
	var seg: float = bar_h - 2.0 * (3.0 if compact else 4.0) - 2.0  # bordure de la pilule
	seg = maxf(seg, 44.0) if compact else maxf(seg, 42.0)
	for i: int in 4:
		var b: HudButton = HudButton.new(SPEED_ICONS[i], SPEED_NAMES[i], Vector2(seg, seg), 16.0 if compact else 20.0, "SegmentButton")
		b.button_group = speed_group
		b.pressed.connect(_on_speed.bind(i))
		_speed_buttons.append(b)
		sph.add_child(b)
	_right_group.add_child(speed_panel)

	# Barre de construction.
	_build_panel = PanelContainer.new()
	_build_panel.theme_type_variation = "GlassPill"
	_build_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bv: VBoxContainer = VBoxContainer.new()
	bv.add_theme_constant_override("separation", 2 if compact else 4)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panel.add_child(bv)
	var tool_group: ButtonGroup = ButtonGroup.new()
	tool_group.allow_unpress = true
	var tsz: Vector2 = Vector2(64.0, 50.0) if compact else Vector2(76.0, 66.0)
	for i: int in TOOLS.size():
		var d: Dictionary = TOOLS[i]
		var tb: HudButton = HudButton.new(d["icon"] as HudIcon.Kind, d["label"] as String, tsz, 22.0 if compact else 30.0, "HudButton")
		tb.button_group = tool_group
		tb.toggled.connect(_on_tool_toggled.bind(d["id"] as String))
		_tool_buttons.append(tb)
		bv.add_child(tb)
		if i == TOOLS.size() - 2:
			# Fin liseré laiton avant « Démolir » (action destructive à part).
			var sep: ColorRect = ColorRect.new()
			sep.color = Color(AltitudeTheme.BRASS, 0.55)
			sep.custom_minimum_size = Vector2(tsz.x * 0.6, 1.0)
			sep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bv.add_child(sep)
	root.add_child(_build_panel)

	# Performances (masqué par défaut si déjà créé avant).
	var was_visible: bool = perf_overlay != null and perf_overlay.visible
	perf_overlay = PerfOverlay.new()
	perf_overlay.visible = was_visible
	root.add_child(perf_overlay)

	set_money(_money)
	set_clock(_day, _minutes)
	set_stars(_star_count)
	set_speed(_speed)


func _hbox(sep: int) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


# --- Mise en page ---------------------------------------------------------------------------------

## Unités du viewport par point d'écran.
func _units_per_pt() -> float:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var win: Vector2 = Vector2(DisplayServer.window_get_size())
	var pt_h: float = win.y / maxf(DisplayServer.screen_get_scale(), 0.01)
	if pt_h <= 0.0:
		return 1.0
	return vp.y / pt_h


## Marges sûres en pt (gauche, haut, droite, bas).
func _safe_insets_pt() -> Vector4:
	if simulated_safe_insets.x >= 0.0:
		return simulated_safe_insets
	var win: Rect2i = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var inter: Rect2i = win.intersection(safe)
	if inter.size.x <= 0 or inter.size.y <= 0:
		return Vector4.ZERO
	var sc: float = maxf(DisplayServer.screen_get_scale(), 0.01)
	return Vector4(
		float(inter.position.x - win.position.x),
		float(inter.position.y - win.position.y),
		float(win.end.x - inter.end.x),
		float(win.end.y - inter.end.y)) / sc


func _relayout() -> void:
	if root == null:
		return
	var u: float = _units_per_pt() * ui_scale
	var vis: Rect2 = get_viewport().get_visible_rect()
	var pt_size: Vector2 = vis.size / u
	_compact = pt_size.y / ui_scale < 480.0
	if _built_compact != int(_compact):
		_built_compact = int(_compact)
		_build(_compact)
	root.position = vis.position
	root.scale = Vector2(u, u)
	root.size = pt_size
	_place.call_deferred()


func _place() -> void:
	var W: float = root.size.x
	var H: float = root.size.y
	var ins: Vector4 = _safe_insets_pt()
	var m: float = 8.0 if _compact else 16.0
	var L: float = ins.x + m
	var T: float = ins.y + m * (0.75 if _compact else 1.0)
	var R: float = ins.z + m
	var B: float = ins.w + m * 0.75
	for c: Control in [_money_panel, _time_panel, _right_group, _build_panel, perf_overlay]:
		c.size = c.get_combined_minimum_size()
	_scrim.position = Vector2.ZERO
	_scrim.size = Vector2(W, T + _money_panel.size.y + 36.0)
	_money_panel.position = Vector2(L, T)
	_right_group.position = Vector2(W - R - _right_group.size.x, T)
	# Centré à l'écran, mais jamais par-dessus ses voisins.
	var tx: float = (W - _time_panel.size.x) * 0.5
	var lo: float = _money_panel.position.x + _money_panel.size.x + m
	var hi: float = _right_group.position.x - m - _time_panel.size.x
	if hi >= lo:
		tx = clampf(tx, lo, hi)
	_time_panel.position = Vector2(tx, T)
	var top_used: float = T + _money_panel.size.y + (6.0 if _compact else 14.0)
	var avail: float = H - B - top_used
	var by: float = top_used + maxf(0.0, (avail - _build_panel.size.y) * 0.5)
	_build_panel.position = Vector2(W - R - _build_panel.size.x, by)
	# En bas à gauche : grandit vers le haut quand son texte change.
	perf_overlay.grow_vertical = Control.GROW_DIRECTION_BEGIN
	perf_overlay.position = Vector2(L, H - B - perf_overlay.size.y)


# --- Événements -----------------------------------------------------------------------------------

## Désélectionne l'outil actif sans émettre tool_selected (l'outil s'est fermé de lui-même).
func clear_tool() -> void:
	for b: HudButton in _tool_buttons:
		b.set_pressed_no_signal(false)


func _on_speed(i: int) -> void:
	_speed = i
	speed_selected.emit(i)


func _on_tool_toggled(on: bool, id: String) -> void:
	if on:
		tool_selected.emit(id)
	else:
		var any: bool = false
		for b: HudButton in _tool_buttons:
			any = any or b.button_pressed
		if not any:
			tool_selected.emit("")


func _on_money_input(event: InputEvent) -> void:
	var down: int = -1
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		down = 1 if (event as InputEventMouseButton).pressed else 0
	elif event is InputEventScreenTouch:
		down = 1 if (event as InputEventScreenTouch).pressed else 0
	if down == 1 and _press_timer.is_stopped():
		_press_timer.start()
		_press_tween = create_tween()
		_press_tween.tween_property(_money_panel, "modulate", Color(1.0, 0.93, 0.8), LONG_PRESS_S)
	elif down == 0:
		_press_timer.stop()
		_reset_press_feedback()


func _reset_press_feedback() -> void:
	if _press_tween != null and _press_tween.is_valid():
		_press_tween.kill()
	if _money_panel != null:
		_money_panel.modulate = Color.WHITE


func _on_long_press() -> void:
	toggle_perf()
	_reset_press_feedback()
	_money_panel.pivot_offset = _money_panel.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(_money_panel, "scale", Vector2(1.06, 1.06), 0.08)
	tw.tween_property(_money_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
