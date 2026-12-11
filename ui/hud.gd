class_name Hud
extends CanvasLayer
## HUD, pensé d'abord pour un téléphone tenu en portrait (fonctionne aussi en paysage / sur PC).
##   haut   : barre compacte. Écran étroit → 2 lignes :
##              [argent]          [jour + heure]          [étoiles]
##              [objectifs] [visiteurs]                  [vitesse ‖ ▶ ▶▶ ▶▶▶]
##            Écran large → 1 ligne (argent, visiteurs, objectifs | heure | étoiles, vitesse).
##            Sous la barre : pastille « prochain objectif » (si un texte est fourni), touchable.
##   bas    : barre d'outils horizontale, à portée du pouce (Pistes, Remontées, Village | Démolir ; Routes masqué : SHOW_ROADS).
## Les tailles sont en points d'écran (pt) : le HUD calcule l'échelle pt → unités du viewport, pour
## garder des cibles tactiles ≥ 44 pt quel que soit l'étirement du projet. Les zones sûres (encoche,
## barre d'accueil) viennent de DisplayServer.get_display_safe_area().
## Les autres panneaux se placent entre top_reserved_px() et bottom_reserved_px() (pixels du viewport).

signal speed_selected(index: int)       ## 0 = pause, 1..3 = ×1..×3
signal tool_selected(tool_id: String)   ## "" = aucun outil
signal perf_toggled(visible: bool)
signal objectives_pressed               ## bouton « Objectifs » ou pastille d'objectif touchés
signal layout_changed                   ## la mise en page a changé (zones réservées à relire)
signal visitors_pressed                 ## étape 8 : compteur de visiteurs touché (panneau Hébergement)
signal city_pressed                     ## étape 12 : bouton Ville (panneau Ville)

const TOOLS: Array[Dictionary] = [
	{"id": "pistes", "label": "Pistes", "icon": HudIcon.Kind.PISTE},
	{"id": "lifts", "label": "Remontées", "icon": HudIcon.Kind.LIFT},
	{"id": "village", "label": "Village", "icon": HudIcon.Kind.VILLAGE},
	{"id": "roads", "label": "Routes", "icon": HudIcon.Kind.ROAD},
	{"id": "demolish", "label": "Démolir", "icon": HudIcon.Kind.DEMOLISH},
]
## Bouton « Routes » : masqué tant que l'outil n'existe pas (pas de bouton mort). Le code reste prêt.
const SHOW_ROADS: bool = false
const SPEED_ICONS: Array[HudIcon.Kind] = [HudIcon.Kind.PAUSE, HudIcon.Kind.SPEED1, HudIcon.Kind.SPEED2, HudIcon.Kind.SPEED3]
const SPEED_NAMES: Array[String] = ["Pause", "Vitesse ×1", "Vitesse ×2", "Vitesse ×3"]
const LONG_PRESS_S: float = 1.5
const TOUCH_MIN: float = 44.0           ## cible tactile minimale (pt)
## Marge minimale en haut / en bas sur téléphone, même sans zone sûre déclarée (navigateur, bords arrondis).
const PHONE_EDGE_MIN: float = 6.0

## Multiplicateur d'échelle utilisateur (réglage d'accessibilité futur).
@export var ui_scale: float = 1.0
## Zones sûres simulées en pt (gauche, haut, droite, bas) pour tester l'encoche sur PC. (-1 = réel)
var simulated_safe_insets: Vector4 = Vector4(-1, -1, -1, -1)
## Taille d'écran forcée en pt (tests hors arbre de scène) ; zéro = viewport réel.
var layout_size_override: Vector2 = Vector2.ZERO

var root: Control
var perf_overlay: PerfOverlay
## Qualité d'image, affichée dans le panneau de performance (appui long sur l'argent).
var quality: QualitySettings:
	set(v):
		quality = v
		if perf_overlay != null:
			perf_overlay.quality = v

var _compact: bool = false
var _two_rows: bool = false
var _built_compact: int = -1
var _money_panel: PanelContainer
var _money_label: Label
var _time_panel: PanelContainer
var _day_label: Label
var _clock_label: Label
var _stars_panel: PanelContainer
var _stars: Array[HudIcon] = []
var _star_label: Label
var _speed_panel: PanelContainer
var _speed_buttons: Array[HudButton] = []
var _visitors_panel: PanelContainer
var _city_button: Button                ## étape 12 : icône Ville, à côté des visiteurs
var _visitors_label: Label
var _objectives_button: Button
var _objectives_label: Label
var _objectives_full_w: float = 0.0
var _hint_panel: PanelContainer
var _hint_label: Label            ## titre court de l'objectif (toujours visible)
var _hint_desc: Label             ## consigne détaillée (pastille dépliée seulement)
var _hint_title: String = ""
var _hint_key: String = ""
var _hint_expanded: bool = false
var _hint_serial: int = 0         ## repli automatique : ignore les minuteries d'un objectif précédent
var _build_panel: PanelContainer
var _tool_buttons: Array[HudButton] = []
var _tool_ids: Array[String] = []
var _scrim: TextureRect
var _press_timer: Timer
## Lot V : statistiques avancées derrière un toucher sur l'argent. () -> Array de [libellé, valeur].
var stats_provider: Callable = Callable()
var _stats_card: PanelContainer
var _stats_serial: int = 0
const STATS_AUTO_HIDE_S: float = 6.0
var _press_tween: Tween
var _top_bottom_pt: float = 0.0
var _bottom_top_pt: float = 0.0

var _money: int = 12500
var _day: int = 1
var _minutes: int = 8 * 60 + 30
var _star_count: int = 0
var _speed: int = 1
var _visitors: int = 0
var _hint: String = ""
var _money_shown: float = 12500.0   ## valeur affichée pendant le défilement du compteur
var _money_target: int = 12500
var _money_rolling: bool = false
var _last_pulse_ms: int = -100000


func _ready() -> void:
	layer = 10
	add_to_group("altitude_hud")
	root = Control.new()
	root.name = "HudRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_press_timer = Timer.new()
	_press_timer.one_shot = true
	_press_timer.wait_time = LONG_PRESS_S
	_press_timer.timeout.connect(_on_long_press)
	add_child(_press_timer)
	if is_inside_tree():
		get_viewport().size_changed.connect(_relayout)
	_relayout()


# --- API publique ---------------------------------------------------------------------------------

func set_money(amount: int) -> void:
	_money = amount
	_money_target = amount
	_money_shown = float(amount)
	_money_rolling = false
	_show_money(amount)


## Comme set_money, mais le compteur défile jusqu'à la nouvelle valeur (≈ 0,4 s) et pulse doucement
## quand l'argent rentre (au plus une pulsation toutes les 0,7 s ; dorée pour un gain).
func set_money_animated(amount: int) -> void:
	if amount == _money_target:
		return
	var gain: bool = amount > _money_target
	_money = amount
	_money_target = amount
	_money_rolling = true
	var now: int = Time.get_ticks_msec()
	if _money_panel != null and is_inside_tree() and now - _last_pulse_ms > 700:
		_last_pulse_ms = now
		_money_panel.pivot_offset = _money_panel.size * 0.5
		var tw: Tween = create_tween()
		var tint: Color = Color(1.0, 0.93, 0.72) if gain else Color(1.0, 0.86, 0.84)
		tw.tween_property(_money_panel, "scale", Vector2(1.05, 1.05), 0.08)
		tw.parallel().tween_property(_money_panel, "modulate", tint, 0.08)
		tw.tween_property(_money_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK)
		tw.parallel().tween_property(_money_panel, "modulate", Color.WHITE, 0.3)


## Valeur actuellement affichée par le compteur (tests).
func money_shown() -> int:
	return int(round(_money_shown))


func _process(delta: float) -> void:
	if not _money_rolling:
		return
	var diff: float = float(_money_target) - _money_shown
	if absf(diff) < 1.0:
		_money_shown = float(_money_target)
		_money_rolling = false
	else:
		_money_shown += diff * clampf(delta * 9.0, 0.0, 1.0)
		if absf(float(_money_target) - _money_shown) < 1.0:
			_money_shown = float(_money_target)
	_show_money(int(round(_money_shown)))


func _show_money(amount: int) -> void:
	if _money_label != null:
		_money_label.text = format_money_short(amount) if _compact else format_thousands(amount)


func set_clock(day: int, minutes_of_day: int) -> void:
	_day = day
	_minutes = minutes_of_day
	if _clock_label != null:
		_day_label.text = SeasonCalendar.date_label(day).to_upper()   # étape 6 : dates de saison
		_clock_label.text = "%02d:%02d" % [(minutes_of_day / 60) % 24, minutes_of_day % 60]


func set_stars(count: int) -> void:
	_star_count = clampi(count, 0, 10)
	for i: int in _stars.size():
		_stars[i].filled = i < _star_count
	if _star_label != null:
		# Paliers 6 à 10 : 5 étoiles pleines + rang (ObjectiveCatalog.rank_of).
		_star_label.text = ("%d/5" % _star_count) if _star_count <= 5 else ("Rang %d" % (_star_count - 5))


func set_speed(index: int) -> void:
	_speed = clampi(index, 0, 3)
	if _speed < _speed_buttons.size():
		for i: int in _speed_buttons.size():
			_speed_buttons[i].set_pressed_no_signal(i == _speed)
		for b: HudButton in _speed_buttons:
			b.queue_redraw()


## Nombre de visiteurs présents dans la station.
func set_visitors(n: int) -> void:
	_visitors = maxi(n, 0)
	if _visitors_label != null:
		# Téléphone : « 12,3 k » au-delà de 10 000, pour garder la ligne du haut sans chevauchement.
		_visitors_label.text = format_count_short(_visitors) if _compact else format_thousands(_visitors)
		_queue_place()


## Pastille d'objectif compacte : une ligne (titre court + avancement) ; un toucher la déplie (consigne
## détaillée) ou la replie. Un nouvel objectif se déplie seul quelques secondes, puis se replie pour
## laisser la vue libre. title = "" : seul le texte est connu (il sert alors de titre).
const HINT_AUTO_COLLAPSE_S: float = 4.0   ## étape 15 : la consigne dépliée s'efface vite (carte visible)


## key : identifiant de l'objectif (le titre change avec l'avancement, pas l'identifiant).
func set_objective(title: String, text: String, key: String = "") -> void:
	var k: String = key if key != "" else title
	var changed: bool = k != _hint_key
	_hint_key = k
	_hint_title = title
	set_objective_hint(text)
	if changed and title != "":
		_set_hint_expanded(true, true)


## Texte seul ("" = masqué) : la pastille l'affiche tel quel, sans titre ni repli.
func set_objective_hint(text: String) -> void:
	_hint = text
	if _hint_label != null:
		_hint_panel.visible = text != ""
		_refresh_hint_text()
		_queue_place()


## Hauteur occupée en haut de l'écran par le HUD (pixels du viewport, depuis le haut du viewport).
func top_reserved_px() -> float:
	if root == null:
		return 0.0
	return root.position.y + _top_bottom_pt * root.scale.y


## Hauteur occupée en bas de l'écran par le HUD (pixels du viewport, depuis le bas du viewport).
func bottom_reserved_px() -> float:
	if root == null:
		return 0.0
	return (root.size.y - _bottom_top_pt) * root.scale.y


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
			out = " " + out
	return ("-" if n < 0 else "") + out


## Version courte pour téléphone : « 1 250 000 » → « 1,25 M » (au-delà du million seulement).
static func format_money_short(n: int) -> String:
	if absi(n) < 1000000:
		return format_thousands(n)
	var m: float = float(n) / 1000000.0
	var txt: String = ("%.2f" % m) if absi(n) < 10000000 else ("%.1f" % m)
	return txt.replace(".", ",") + " M"


## « 9 999 » reste entier ; « 12 345 » → « 12,3 k » ; « 123 456 » → « 123 k ».
static func format_count_short(n: int) -> String:
	if absi(n) < 10000:
		return format_thousands(n)
	if absi(n) < 100000:
		return ("%.1f" % (float(n) / 1000.0)).replace(".", ",") + " k"
	if absi(n) < 1000000:
		return "%d k" % (n / 1000)
	return format_money_short(n)


# --- Construction ---------------------------------------------------------------------------------

func _build(compact: bool) -> void:
	for c: Node in root.get_children():
		root.remove_child(c)
		c.queue_free()
	_stars.clear()
	_speed_buttons.clear()
	_tool_buttons.clear()
	_tool_ids.clear()
	root.theme = AltitudeTheme.build(compact)
	var bar_h: float = TOUCH_MIN if compact else 52.0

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

	# Argent (appui long : panneau de performance).
	_money_panel = _glass_panel(bar_h)
	_money_panel.tooltip_text = "Trésorerie (toucher : en bref ; appui long : performances)"
	_money_panel.gui_input.connect(_on_money_input)
	_money_panel.mouse_exited.connect(func() -> void:
		_press_timer.stop()
		_reset_press_feedback())
	var mh: HBoxContainer = _hbox(7 if compact else 10)
	_money_panel.add_child(mh)
	mh.add_child(HudIcon.new(HudIcon.Kind.COIN, 22.0 if compact else 28.0))
	_money_label = Label.new()
	_money_label.theme_type_variation = "ValueLabel"
	_money_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_money_label.custom_minimum_size.x = 64.0 if compact else 86.0
	mh.add_child(_money_label)
	root.add_child(_money_panel)

	# Jour / heure.
	_time_panel = _glass_panel(bar_h)
	var th: HBoxContainer = _hbox(6 if compact else 10)
	_time_panel.add_child(th)
	th.add_child(HudIcon.new(HudIcon.Kind.CLOCK, 18.0 if compact else 24.0))
	var tv: VBoxContainer = VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", -4 if compact else -2)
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

	# Étoiles (pleines / contour : la forme double la couleur) + « n/5 ».
	_stars_panel = _glass_panel(bar_h)
	_stars_panel.tooltip_text = "Note de la station"
	var sh: HBoxContainer = _hbox(1 if compact else 2)
	_stars_panel.add_child(sh)
	for i: int in 5:
		var st: HudIcon = HudIcon.new(HudIcon.Kind.STAR, 13.0 if compact else 19.0)
		_stars.append(st)
		sh.add_child(st)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size.x = 3.0 if compact else 5.0
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(spacer)
	_star_label = Label.new()
	_star_label.theme_type_variation = "CaptionLabel"
	_star_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sh.add_child(_star_label)
	root.add_child(_stars_panel)

	# Vitesse : pause, ×1, ×2, ×3 (segments ≥ 44 pt).
	_speed_panel = PanelContainer.new()
	_speed_panel.theme_type_variation = "GlassPill"
	_speed_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sph: HBoxContainer = _hbox(0 if compact else 2)
	_speed_panel.add_child(sph)
	var speed_group: ButtonGroup = ButtonGroup.new()
	var seg: float = TOUCH_MIN
	for i: int in 4:
		var b: HudButton = HudButton.new(SPEED_ICONS[i], SPEED_NAMES[i], Vector2(seg, seg), 16.0 if compact else 20.0, "SegmentButton")
		b.button_group = speed_group
		b.pressed.connect(_on_speed.bind(i))
		_speed_buttons.append(b)
		sph.add_child(b)
	root.add_child(_speed_panel)

	# Visiteurs.
	_visitors_panel = _glass_panel(bar_h)
	_visitors_panel.tooltip_text = "Visiteurs dans la station"
	var vh: HBoxContainer = _hbox(5 if compact else 8)
	_visitors_panel.add_child(vh)
	vh.add_child(HudIcon.new(HudIcon.Kind.VISITOR, 20.0 if compact else 26.0))
	_visitors_label = Label.new()
	_visitors_label.theme_type_variation = "ValueLabel"
	_visitors_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_visitors_label.custom_minimum_size.x = 24.0 if compact else 36.0
	if compact:
		_visitors_label.add_theme_font_size_override("font_size", 16)
	vh.add_child(_visitors_label)
	root.add_child(_visitors_panel)
	_visitors_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_visitors_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_visitors_panel.tooltip_text = "Hébergement et marketing"
	_visitors_panel.gui_input.connect(_on_visitors_input)

	# Ville (étape 12) : icône seule, infobulle ; ouvre le panneau Ville.
	_city_button = Button.new()
	_city_button.name = "CityButton"
	_city_button.focus_mode = Control.FOCUS_NONE
	_city_button.tooltip_text = "Ville"
	_city_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_city_button.custom_minimum_size = Vector2(TOUCH_MIN, bar_h)
	_city_button.pressed.connect(func() -> void: city_pressed.emit())
	var cc: CenterContainer = CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_city_button.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.add_child(HudIcon.new(HudIcon.Kind.VILLAGE, 20.0 if compact else 24.0))
	root.add_child(_city_button)

	# Objectifs : fanion + mot (la couleur n'est jamais seule).
	_objectives_button = Button.new()
	_objectives_button.focus_mode = Control.FOCUS_NONE
	_objectives_button.tooltip_text = "Objectifs"
	_objectives_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_objectives_button.pressed.connect(func() -> void: objectives_pressed.emit())
	var ov: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	ov.alignment = BoxContainer.ALIGNMENT_CENTER
	ov.add_theme_constant_override("separation", -1 if compact else 6)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objectives_button.add_child(ov)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var flag: HudIcon = HudIcon.new(HudIcon.Kind.FLAG, 18.0 if compact else 22.0)
	flag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ov.add_child(flag)
	var ol: Label = Label.new()
	ol.text = "Objectifs"
	ol.theme_type_variation = "ToolLabel"
	ol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ol.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ov.add_child(ol)
	var osb: StyleBox = root.theme.get_stylebox("normal", "Button")
	var ow: float = ol.get_minimum_size().x + 8.0
	if not compact:
		ow += 22.0 + 6.0
	_objectives_full_w = maxf(TOUCH_MIN, ow)
	_objectives_label = ol
	_objectives_button.custom_minimum_size = Vector2(_objectives_full_w, bar_h)
	root.add_child(_objectives_button)

	# Pastille « objectif en cours » : une ligne, dépliable d'un toucher (retour à la ligne).
	_hint_panel = _glass_panel(0.0)
	_hint_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_hint_panel.gui_input.connect(_on_hint_input)
	var hh: HBoxContainer = _hbox(6)
	hh.alignment = BoxContainer.ALIGNMENT_BEGIN
	_hint_panel.add_child(hh)
	var hf: HudIcon = HudIcon.new(HudIcon.Kind.FLAG, 16.0 if compact else 18.0)
	hf.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # repliée : fanion et titre centrés dans la plaque
	hh.add_child(hf)
	var hv: VBoxContainer = VBoxContainer.new()
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hv.add_theme_constant_override("separation", 2)
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(hv)
	_hint_label = Label.new()
	_hint_label.theme_type_variation = "ToolLabel"
	# Titre de l'objectif en Caladea (police de titrage du thème), comme les enseignes.
	_hint_label.add_theme_font_override("font", AltitudeTheme.display_font())
	_hint_label.add_theme_font_size_override("font_size", root.theme.get_font_size("font_size", "ToolLabel") + 2)
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hv.add_child(_hint_label)
	_hint_desc = Label.new()
	_hint_desc.theme_type_variation = "CaptionLabel"
	_hint_desc.visible = false
	hv.add_child(_hint_desc)
	root.add_child(_hint_panel)

	# Barre d'outils, en bas (zone du pouce).
	_build_panel = PanelContainer.new()
	_build_panel.theme_type_variation = "GlassPill"
	_build_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bh: HBoxContainer = _hbox(2 if compact else 4)
	_build_panel.add_child(bh)
	var tool_group: ButtonGroup = ButtonGroup.new()
	tool_group.allow_unpress = true
	var tools: Array[Dictionary] = []
	for d0: Dictionary in TOOLS:
		if SHOW_ROADS or d0["id"] != "roads":
			tools.append(d0)
	for i: int in tools.size():
		var d: Dictionary = tools[i]
		var tb: HudButton = HudButton.new(d["icon"] as HudIcon.Kind, d["label"] as String,
				Vector2(76.0, 60.0), 24.0 if compact else 30.0, "HudButton")
		tb.button_group = tool_group
		tb.toggled.connect(_on_tool_toggled.bind(d["id"] as String))
		tb.set_meta("tool_id", d["id"] as String)
		_tool_buttons.append(tb)
		_tool_ids.append(String(d["id"]))
		bh.add_child(tb)
		if i == tools.size() - 2:
			# Fin liseré laiton avant « Démolir » (action destructive à part).
			var sep: ColorRect = ColorRect.new()
			sep.color = Color(AltitudeTheme.BRASS, 0.55)
			sep.custom_minimum_size = Vector2(1.0, 32.0)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bh.add_child(sep)
	root.add_child(_build_panel)

	# Performances (masqué par défaut si déjà créé avant).
	var was_visible: bool = perf_overlay != null and perf_overlay.visible
	perf_overlay = PerfOverlay.new()
	perf_overlay.visible = was_visible
	perf_overlay.quality = quality
	root.add_child(perf_overlay)

	_show_money(int(round(_money_shown)))
	set_clock(_day, _minutes)
	set_stars(_star_count)
	set_speed(_speed)
	set_visitors(_visitors)
	set_objective_hint(_hint)


func _glass_panel(h: float) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.theme_type_variation = "GlassPanel"
	p.custom_minimum_size = Vector2(0.0, h)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _hbox(sep: int) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


# --- Mise en page ---------------------------------------------------------------------------------

## Marges sûres en pt (gauche, haut, droite, bas).
func _safe_insets_pt() -> Vector4:
	if simulated_safe_insets.x >= 0.0:
		return simulated_safe_insets
	return AltitudeTheme.safe_insets_pt()


func _relayout() -> void:
	if root == null:
		return
	var u: float = 1.0
	var vis: Rect2 = Rect2(Vector2.ZERO, layout_size_override)
	if layout_size_override == Vector2.ZERO and is_inside_tree():
		u = AltitudeTheme.units_per_pt(get_viewport()) * ui_scale
		vis = get_viewport().get_visible_rect()
	var pt_size: Vector2 = vis.size / u
	_compact = AltitudeTheme.is_phone(pt_size * ui_scale)
	if _built_compact != int(_compact):
		_built_compact = int(_compact)
		_build(_compact)
	root.position = vis.position
	root.scale = Vector2(u, u)
	root.size = pt_size
	_place()
	_queue_place()


func _queue_place() -> void:
	if is_inside_tree():
		_place.call_deferred()


## Place les éléments (en pt). Appelé aussi directement par les tests.
func _place() -> void:
	if root == null or _money_panel == null:
		return
	var W: float = root.size.x
	var H: float = root.size.y
	var ins: Vector4 = _safe_insets_pt()
	var m: float = 10.0 if _compact else 16.0
	var gap: float = 6.0 if _compact else 12.0
	var edge: float = PHONE_EDGE_MIN if _compact else 0.0
	var L: float = ins.x + m
	var R: float = ins.z + m
	var T: float = maxf(ins.y, edge) + (6.0 if _compact else m)
	var B: float = maxf(ins.w, edge) + (6.0 if _compact else m * 0.75)
	var avail: float = W - L - R

	# Barre d'outils : boutons aussi larges que possible (≤ 76 pt), jamais sous la légende.
	var pill_sb: StyleBox = _build_panel.get_theme_stylebox("panel")
	var pad: float = pill_sb.content_margin_left + pill_sb.content_margin_right
	var sep_w: float = (2.0 if _compact else 4.0)
	var n: float = float(_tool_buttons.size())
	var fixed: float = pad + 1.0 + sep_w * n  # liseré + séparations
	var bw: float = clampf(floorf((avail - fixed) / n), 52.0, 76.0)
	var bh: float = 56.0 if _compact else 64.0
	for tb: HudButton in _tool_buttons:
		var cap: float = tb.caption_label.get_minimum_size().x + 6.0 if tb.caption_label != null else 0.0
		tb.custom_minimum_size = Vector2(maxf(bw, cap), bh)

	# Écran très étroit (iPhone SE, mini) : « Objectifs » passe en icône seule (infobulle conservée).
	_objectives_label.visible = true
	_objectives_button.custom_minimum_size.x = _objectives_full_w
	for c: Control in [_money_panel, _time_panel, _stars_panel, _speed_panel, _visitors_panel, _city_button,
			_objectives_button, _build_panel, perf_overlay]:
		c.size = c.get_combined_minimum_size()
	if _row_width([_objectives_button, _visitors_panel, _city_button, _speed_panel] as Array[Control], gap) > avail:
		_objectives_label.visible = false
		_objectives_button.custom_minimum_size.x = TOUCH_MIN + 4.0
		_objectives_button.size = _objectives_button.get_combined_minimum_size()

	# Haut : une ligne si tout tient, sinon deux.
	var left1: Array[Control] = [_money_panel]
	var right1: Array[Control] = [_stars_panel]
	var left2: Array[Control] = [_objectives_button, _visitors_panel, _city_button]
	var right2: Array[Control] = [_speed_panel]
	var one_row_w: float = _row_width(left1 + left2, gap) + _row_width(right1 + right2, gap) \
			+ _time_panel.size.x + 2.0 * gap
	_two_rows = one_row_w > avail
	# Écran étroit : si la deuxième ligne déborde, le bouton Ville descend à droite de la pastille d'objectif.
	var city_low: bool = _two_rows and _row_width(left2 + right2, gap) > avail
	if city_low:
		left2.erase(_city_button)
	var y: float = T
	if not _two_rows:
		var h1: float = _row_height([_money_panel, _visitors_panel, _objectives_button, _time_panel, _stars_panel, _speed_panel])
		_place_row([_money_panel, _visitors_panel, _city_button, _objectives_button], [_stars_panel, _speed_panel], _time_panel, L, W - R, y, h1, gap)
		y += h1
	else:
		var h1b: float = _row_height([_money_panel, _time_panel, _stars_panel])
		_place_row(left1, right1, _time_panel, L, W - R, y, h1b, gap)
		y += h1b + 6.0
		var h2: float = _row_height([_objectives_button, _visitors_panel, _speed_panel])
		_place_row(left2, right2, null, L, W - R, y, h2, gap)
		y += h2
	# Pastille d'objectif : une ligne (titre) ; dépliée, la consigne passe à la ligne, pleine largeur au plus.
	if _hint_panel.visible:
		var hsb: StyleBox = _hint_panel.get_theme_stylebox("panel")
		var icon_w: float = 16.0 + 6.0
		var max_text: float = avail - hsb.content_margin_left - hsb.content_margin_right - icon_w
		if city_low:
			max_text -= _city_button.size.x + gap
		var font: Font = _hint_label.get_theme_font("font")
		var fs: int = _hint_label.get_theme_font_size("font_size")
		_hint_label.text = AltitudeTheme.wrap_text(_hint_line(), font, fs, max_text)
		_hint_label.custom_minimum_size = Vector2.ZERO
		_hint_desc.visible = _hint_expanded and _hint_title != ""
		if _hint_desc.visible:
			_hint_desc.text = AltitudeTheme.wrap_text(_hint, _hint_desc.get_theme_font("font"),
					_hint_desc.get_theme_font_size("font_size"), max_text)
		# Repliée / dépliée : la taille minimale mise en cache ne suit pas tout de suite la visibilité.
		(_hint_desc.get_parent() as Control).update_minimum_size()
		(_hint_desc.get_parent().get_parent() as Control).update_minimum_size()
		_hint_panel.update_minimum_size()
		_hint_panel.size = Vector2.ZERO
		_hint_panel.size = _hint_panel.get_combined_minimum_size()
		_hint_panel.size.y = maxf(_hint_panel.size.y, TOUCH_MIN)
		_hint_panel.position = Vector2(L, y + 6.0)
		if city_low:
			_city_button.position = Vector2(W - R - _city_button.size.x, y + 6.0)
		y = maxf(_hint_panel.position.y + _hint_panel.size.y, y + 6.0 + _city_button.size.y if city_low else 0.0)
	elif city_low:
		_city_button.position = Vector2(W - R - _city_button.size.x, y + 6.0)
		y += 6.0 + _city_button.size.y
	_top_bottom_pt = y + 6.0
	_scrim.position = Vector2.ZERO
	_scrim.size = Vector2(W, y + 36.0)

	# Bas : barre d'outils centrée.
	_build_panel.position = Vector2(clampf((W - _build_panel.size.x) * 0.5, L, maxf(L, W - R - _build_panel.size.x)),
			H - B - _build_panel.size.y)
	_bottom_top_pt = _build_panel.position.y - 6.0
	# Performances : au-dessus de la barre d'outils, à gauche ; grandit vers le haut.
	perf_overlay.grow_vertical = Control.GROW_DIRECTION_BEGIN
	perf_overlay.position = Vector2(L, _bottom_top_pt - 4.0 - perf_overlay.size.y)
	_place_stats()
	layout_changed.emit()


func _row_width(items: Array[Control], gap: float) -> float:
	var w: float = 0.0
	for c: Control in items:
		w += c.size.x
	return w + gap * maxf(0.0, float(items.size() - 1))


func _row_height(items: Array[Control]) -> float:
	var h: float = 0.0
	for c: Control in items:
		h = maxf(h, c.size.y)
	return h


## Ligne justifiée : groupe gauche, groupe droit, élément central centré (sans jamais chevaucher).
func _place_row(left: Array[Control], right: Array[Control], center: Control, x0: float, x1: float,
		y: float, h: float, gap: float) -> void:
	var x: float = x0
	for c: Control in left:
		c.position = Vector2(x, y + (h - c.size.y) * 0.5)
		x += c.size.x + gap
	var lo: float = x
	var xr: float = x1
	for i: int in range(right.size() - 1, -1, -1):
		var c2: Control = right[i]
		xr -= c2.size.x
		c2.position = Vector2(xr, y + (h - c2.size.y) * 0.5)
		xr -= gap
	if center != null:
		var cx: float = (x0 + x1 - center.size.x) * 0.5
		var hi: float = xr - center.size.x
		cx = clampf(cx, lo, maxf(lo, hi))
		center.position = Vector2(cx, y + (h - center.size.y) * 0.5)


## Rectangles des éléments visibles du HUD, en pixels du viewport (pour les tests et le placement).
func panel_rects() -> Dictionary:
	var out: Dictionary = {}
	var named: Dictionary = {
		"money": _money_panel, "time": _time_panel, "stars": _stars_panel, "speed": _speed_panel,
		"visitors": _visitors_panel, "city": _city_button, "objectives": _objectives_button, "hint": _hint_panel, "tools": _build_panel,
	}
	for k: String in named:
		var c: Control = named[k]
		if c != null and c.visible:
			out[k] = _vp_rect(c)
	return out


## Taille des boutons d'outil et largeur de leur légende (pt), pour les tests.
func tool_button_metrics() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for tb: HudButton in _tool_buttons:
		var cap: float = tb.caption_label.get_minimum_size().x if tb.caption_label != null else 0.0
		out.append(Vector3(tb.size.x, tb.size.y, cap))
	return out


## Rectangle (pixels du viewport) du bouton d'outil `tool_id` ("pistes", "lifts", "village",
## "demolish"), ou Rect2() s'il n'existe pas. Sert au tutoriel (halo et flèche).
func tool_button_rect(tool_id: String) -> Rect2:
	var i: int = _tool_ids.find(tool_id)
	if i < 0 or i >= _tool_buttons.size():
		return Rect2()
	return _tool_buttons[i].get_global_rect()


## Rectangle (pixels du viewport) du sélecteur de vitesse.
func speed_rect() -> Rect2:
	return _speed_panel.get_global_rect() if _speed_panel != null and _speed_panel.visible else Rect2()


## Rectangle (pixels du viewport) du bouton « Objectifs ».
func objectives_rect() -> Rect2:
	return _objectives_button.get_global_rect() if _objectives_button != null and _objectives_button.visible else Rect2()


# --- Événements -----------------------------------------------------------------------------------

## Enfonce le bouton d'un outil (émet tool_selected), ex. « Nouvelle piste depuis le sommet » (étape 11).
func press_tool(id: String) -> void:
	for b: HudButton in _tool_buttons:
		if String(b.get_meta("tool_id", "")) == id and not b.button_pressed:
			b.button_pressed = true


## Désélectionne l'outil actif sans émettre tool_selected (l'outil s'est fermé de lui-même).
func clear_tool() -> void:
	for b: HudButton in _tool_buttons:
		b.set_pressed_no_signal(false)
		b.queue_redraw()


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


## Un toucher sur la pastille la déplie ou la replie (la liste complète reste sous « Objectifs »).
func _on_hint_input(event: InputEvent) -> void:
	var released: bool = false
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		released = mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed
	elif event is InputEventScreenTouch:
		released = not (event as InputEventScreenTouch).pressed
	if released:
		if _hint_title == "":
			objectives_pressed.emit()
		else:
			_set_hint_expanded(not _hint_expanded, false)
		_hint_panel.accept_event()


## Ligne courte de la pastille : titre de l'objectif (ou le texte complet faute de titre).
func _hint_line() -> String:
	return _hint_title if _hint_title != "" else _hint


func is_hint_expanded() -> bool:
	return _hint_expanded


func _set_hint_expanded(on: bool, auto_collapse: bool) -> void:
	_hint_expanded = on
	_hint_serial += 1
	_refresh_hint_text()
	if on and auto_collapse and is_inside_tree():
		var serial: int = _hint_serial
		get_tree().create_timer(HINT_AUTO_COLLAPSE_S).timeout.connect(func() -> void:
			if serial == _hint_serial and _hint_expanded:
				_set_hint_expanded(false, false))


func _refresh_hint_text() -> void:
	if _hint_label == null:
		return
	_hint_label.text = _hint_line()
	_queue_place()
	if is_inside_tree() and not get_tree().process_frame.is_connected(_queue_place):
		get_tree().process_frame.connect(_queue_place, CONNECT_ONE_SHOT)   # une image plus tard : tailles à jour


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
		var short_tap: bool = not _press_timer.is_stopped()
		_press_timer.stop()
		_reset_press_feedback()
		if short_tap:
			toggle_stats()


## Carte « En bref » sous la barre du haut : recettes du jour, visiteurs, satisfaction… (toucher l'argent).
func toggle_stats() -> void:
	if stats_visible():
		_hide_stats()
		return
	if not stats_provider.is_valid() or root == null:
		return
	_hide_stats()
	_stats_card = PanelContainer.new()
	_stats_card.name = "StatsCard"
	_stats_card.theme_type_variation = "GlassPanel"
	var sb: StyleBoxFlat = StyleBoxFlat.new()   # opaque : se lit par-dessus la pastille d'objectif
	sb.bg_color = Color(AltitudeTheme.CREAM, 0.98)
	sb.border_color = Color(AltitudeTheme.BRASS, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	sb.shadow_color = Color(0.1, 0.12, 0.2, 0.25)
	sb.shadow_size = 6
	_stats_card.add_theme_stylebox_override("panel", sb)
	_stats_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_stats_card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not (e as InputEventMouseButton).pressed:
			_hide_stats())
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_card.add_child(grid)
	for row: Variant in stats_provider.call():
		var r: Array = row
		var k: Label = Label.new()
		k.text = str(r[0])
		k.theme_type_variation = "CaptionLabel"
		grid.add_child(k)
		var v: Label = Label.new()
		v.text = str(r[1])
		v.theme_type_variation = "ToolLabel"
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(v)
	root.add_child(_stats_card)
	_place_stats()
	_stats_serial += 1
	if is_inside_tree():
		var serial: int = _stats_serial
		get_tree().create_timer(STATS_AUTO_HIDE_S).timeout.connect(func() -> void:
			if serial == _stats_serial:
				_hide_stats())


func stats_visible() -> bool:
	return _stats_card != null and is_instance_valid(_stats_card)


func _hide_stats() -> void:
	if stats_visible():
		_stats_card.queue_free()
	_stats_card = null


## Sous la rangée de l'argent, par-dessus la pastille d'objectif (passagère : 6 s ou un toucher).
func _place_stats() -> void:
	if not stats_visible() or _money_panel == null:
		return
	_stats_card.size = Vector2.ZERO
	_stats_card.size = _stats_card.get_combined_minimum_size()
	_stats_card.size.x = maxf(_stats_card.size.x, 220.0)
	_stats_card.position = Vector2(_money_panel.position.x, _money_panel.position.y + _money_panel.size.y + 6.0)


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


## Rectangle d'un enfant direct de root, en pixels du viewport (fonctionne aussi hors arbre).
func _vp_rect(c: Control) -> Rect2:
	return Rect2(root.position + c.position * root.scale, c.size * root.scale)


func _on_visitors_input(event: InputEvent) -> void:
	var up: bool = (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and not (event as InputEventMouseButton).pressed)   # le toucher est émulé en souris (réglage par défaut)
	if up:
		visitors_pressed.emit()
