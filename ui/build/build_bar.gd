class_name BuildBar
extends CanvasLayer
## Barre d'outil contextuelle de construction (pistes, remontées), en bas de l'écran, juste au-dessus
## de la barre d'outils du HUD (Hud.bottom_reserved_px, jamais par-dessus). Style « premium alpine ».
## Écran large (une ligne) :
##   [Téléski | Télésiège]  Consigne courte            [↶] [✕ Annuler] [✓ Construire]
##                          Bleue  640 m de long  180 m de dénivelé  (pièce) 4 340
## Téléphone en portrait (pleine largeur, consigne sur 2 lignes si besoin, jamais coupée) :
##   Consigne…
##   Bleue  ↔ 640 m  ↕ 180 m  (pièce) 4 340
##   [Téléski | Télésiège]                  [↶] [✕] [✓ Construire]
## Au-dessus : une pastille de message (erreur en rouge, aimantation / succès en clair), avec retour
## à la ligne : le message se lit toujours en entier.
## Tailles en points d'écran, comme le HUD (mêmes règles d'échelle et de zones sûres).

signal confirm_pressed
signal cancel_pressed
signal undo_pressed
signal redo_pressed                 ## outil Pistes : rétablir la dernière action annulée
signal width_step(delta: int)       ## outil Pistes : -1 rétrécir, +1 élargir (tronçon choisi ou piste entière)
signal kind_selected(kind: int)   ## Lift.Kind
signal piste_color_selected(difficulty: int)   ## outil Pistes : couleur voulue (Piste.Difficulty)
signal rotate_pressed             ## outil Village : tourner le bâtiment de 90°
signal building_type_selected(type_id: String)   ## outil Village : carte touchée
signal undo_build_pressed         ## pastille « Annuler » touchée dans les 10 s suivant une construction

enum Tone { INFO, ERROR, SUCCESS }

const DIFFICULTY_COLORS: Array[Color] = [
	Color("2E8B57"), Color("2F6FD0"), Color("D2443A"), Color("1C2228"),
]
const ERROR_BG: Color = Color("B5483D")
const SUCCESS_BG: Color = Color("2E7D57")

## Multiplicateur d'échelle utilisateur (même rôle que Hud.ui_scale).
var ui_scale: float = 1.0
## Zones sûres simulées en pt (gauche, haut, droite, bas) ; -1 = réelles (voir Hud.simulated_safe_insets).
var simulated_safe_insets: Vector4 = Vector4(-1, -1, -1, -1)
## Taille d'écran forcée en pt (tests hors arbre de scène) ; zéro = viewport réel.
var layout_size_override: Vector2 = Vector2.ZERO
var mode: String = ""            ## "" (fermée), "pistes", "lifts", "village", "demolish"

var root: Control
var _compact: bool = false
var _narrow: bool = false        ## téléphone en portrait : mise en page sur plusieurs lignes
var _built_compact: int = -1
var _hud: Hud
var _bar: PanelContainer
var _kind_box: HBoxContainer
var _kind_buttons: Array[Button] = []
var _color_box: Control
var _color_buttons: Array[Button] = []
var _title: Label
var _stats: HBoxContainer
var _chip: PanelContainer
var _chip_label: Label
var _chip_shape: BuildIcon
## Ligne « objectif » sous les mesures : ce que la piste prévue apporte (vert ✓) ou conseil (laiton).
var _goal_box: HBoxContainer
var _goal_icon: BuildIcon
var _goal_label: Label
var _goal_text: String = ""
var _len_label: Label
var _drop_label: Label
var _len_box: HBoxContainer
var _drop_box: HBoxContainer
var _coin: HudIcon
var _cost_label: Label
var _undo_button: Button
var _redo_button: Button
var _width_box: PanelContainer
var _width_label: Label
var _narrow_button: Button
var _widen_button: Button
var _cancel_button: Button
var _build_button: Button
var _build_icon: BuildIcon
var _build_label: Label
var _rotate_button: Button
var picker: BuildingPicker
var _msg: PanelContainer
var _msg_icon: BuildIcon
var _msg_label: Label
var _bar_tween: Tween
var _msg_tween: Tween
var _state: Dictionary = {}
var _msg_text: String = ""
var _title_text: String = ""
var _msg_tone: Tone = Tone.INFO
## Étape 15 (retour iPhone) : une consigne longue s'affiche en une ligne (première phrase) ; toucher la
## pastille (icône ⓘ) déplie le texte complet, toucher encore le replie.
var _msg_expanded: bool = false
var _cannon_pill: Control = null   ## portrait : pilule « Canons » sur la ligne d'actions (suit l'outil Pistes)
var _was_buildable: bool = false
var _flash_until_ms: int = 0
var _flash_text: String = ""
var _flash_tone: Tone = Tone.SUCCESS
var _kind_locks: Array[BuildIcon] = []
var _undo_pill: Button             ## « ↶ Annuler · 9 s » : visible quelques secondes après une construction
var _undo_label: Label
var _undo_until_ms: int = 0


func _ready() -> void:
	layer = 11
	root = Control.new()
	root.name = "BuildBarRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	if is_inside_tree():
		get_viewport().size_changed.connect(_relayout)
	_relayout()
	_bind_hud.call_deferred()


## Les tailles minimales des conteneurs se mettent à jour en différé (textes, mesures masquées…) :
## on replace la barre dès que sa taille voulue ne correspond plus à sa taille réelle.
func _process(_delta: float) -> void:
	if _undo_until_ms != 0:
		_tick_undo()
	if _bar == null or not _bar.visible:
		return
	var settled: bool = _bar_tween == null or not _bar_tween.is_running()
	if not is_equal_approx(_bar.size.y, _bar.get_combined_minimum_size().y) \
			or (_msg.visible and not is_equal_approx(_msg.size.y, _msg.get_combined_minimum_size().y)) \
			or (settled and not is_equal_approx(_bar.position.y, _bar_rest_y())):
		_place()


## Se cale sur le HUD de la scène (groupe « altitude_hud ») pour rester au-dessus de sa barre d'outils.
func _bind_hud() -> void:
	if _hud != null or not is_inside_tree():
		return
	_hud = get_tree().get_first_node_in_group("altitude_hud") as Hud
	if _hud != null:
		_hud.layout_changed.connect(_place)
		_place()


# --- API publique ---------------------------------------------------------------------------------

## Ouvre la barre pour un outil ("pistes" ou "lifts") avec une animation douce ; "" la ferme.
func open(p_mode: String) -> void:
	if p_mode == "":
		close()
		return
	var was_open: bool = mode != ""
	mode = p_mode
	_apply_mode()
	_place.call_deferred()
	if was_open:
		return
	_animate_bar(true)


func close() -> void:
	if mode == "":
		return
	mode = ""
	if picker != null:
		picker.visible = false
	_animate_bar(false)
	_show_message("", Tone.INFO)


func is_open() -> bool:
	return mode != ""


## Éléments propres à chaque outil : type de remontée, annuler le point, tourner, cartes de bâtiments.
func _apply_mode() -> void:
	if _kind_box == null:
		return
	_kind_box.visible = mode == "lifts"
	_color_box.visible = mode == "pistes"
	if _cannon_pill != null:
		_cannon_pill.visible = mode == "pistes"
	_undo_button.visible = mode == "pistes" or mode == "lifts"
	_redo_button.visible = mode == "pistes"
	_rotate_button.visible = mode == "village"
	if picker != null:
		picker.visible = mode == "village"


## Met à jour l'affichage. Clés reconnues (toutes facultatives) :
##   title: String (consigne), difficulty: int (-1 = pas d'étiquette), length: float, height: float,
##   height_word: String ("dénivelé"), cost: int (-1 = masqué), too_expensive: bool,
##   error: String, info: String, can_build: bool, can_undo: bool, kind: int (Lift.Kind),
##   confirm_text: String (libellé du bouton principal, « Construire » par défaut), can_rotate: bool,
##   money: int (cartes grisées si trop cher), building_type: String (carte sélectionnée).
func show_state(state: Dictionary) -> void:
	_state = state
	if _title == null:
		return
	var locks: Dictionary = state.get("locked", {})
	_title_text = String(state.get("title", ""))
	_title.text = _title_text
	var diff: int = int(state.get("difficulty", -1))
	_chip.visible = diff >= 0
	if diff >= 0:
		_chip_label.text = Piste.difficulty_name(diff)
		_chip_shape.kind = BuildIcon.DIFFICULTY_SHAPES[clampi(diff, 0, 3)]
		var sb: StyleBoxFlat = (_chip.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.bg_color = DIFFICULTY_COLORS[clampi(diff, 0, 3)]
		_chip.add_theme_stylebox_override("panel", sb)
	# Objectif : la piste prévue le remplit-elle ? (dictionnaire {ok, text} ou vide)
	var goal: Dictionary = state.get("goal", {})
	_goal_text = String(goal.get("text", ""))
	_goal_box.visible = _goal_text != ""
	if _goal_box.visible:
		var ok: bool = bool(goal.get("ok", false))
		_goal_icon.kind = BuildIcon.Kind.INFO if ok else BuildIcon.Kind.WARNING
		_goal_icon.color = SUCCESS_BG if ok else AltitudeTheme.BRASS_DARK
		var gc: Color = SUCCESS_BG if ok else Color("7A5A22")
		_goal_label.add_theme_color_override("font_color", gc)
		_goal_label.add_theme_color_override("font_outline_color", gc)
		_goal_label.text = _goal_text
	var length: float = float(state.get("length", 0.0))
	_len_box.visible = length > 0.0
	# Compact : icônes + valeurs ; sinon en toutes lettres.
	_len_label.text = ("%d m" if _compact else "%d m de long") % int(round(length))
	var hgt: float = float(state.get("height", 0.0))
	_drop_box.visible = length > 0.0
	if _compact:
		_drop_label.text = "%d m" % int(round(hgt))
	else:
		_drop_label.text = "%d m de %s" % [int(round(hgt)), String(state.get("height_word", "dénivelé"))]
	var cost: int = int(state.get("cost", -1))
	_coin.visible = cost >= 0
	_cost_label.visible = cost >= 0
	_cost_label.text = Hud.format_thousands(cost)
	var short: bool = bool(state.get("too_expensive", false))
	var cc: Color = ERROR_BG if short else AltitudeTheme.SLATE
	_cost_label.add_theme_color_override("font_color", cc)
	_cost_label.add_theme_color_override("font_outline_color", cc)
	_stats.visible = _chip.visible or _len_box.visible or _cost_label.visible
	var can_build: bool = bool(state.get("can_build", false))
	_build_button.disabled = not can_build
	var bc: Color = AltitudeTheme.BRASS_LIGHT if can_build else Color(AltitudeTheme.SLATE, 0.42)
	_build_icon.color = bc
	var bl: Label = _build_label
	bl.add_theme_color_override("font_color", bc)
	bl.add_theme_color_override("font_outline_color", bc)
	var ctext: String = String(state.get("confirm_text", "Construire"))
	if bl.text != ctext:
		bl.text = ctext
		_build_icon.kind = BuildIcon.Kind.TRASH if ctext == "Démolir" else BuildIcon.Kind.CHECK
	_rotate_button.disabled = not bool(state.get("can_rotate", false))
	(_rotate_button.get_child(0).get_child(0) as BuildIcon).color = Color(AltitudeTheme.SLATE, 1.0 if not _rotate_button.disabled else 0.3)
	if picker != null:
		if state.has("money"):
			picker.set_money(int(state["money"]))
		picker.set_selected(String(state.get("building_type", "")))
		# Téléphone en portrait : pendant la pose, les cartes s'effacent pour libérer la carte (✕ les ramène).
		var placing: bool = _narrow and mode == "village" and bool(state.get("can_undo", false))
		if picker.visible == placing and mode == "village":
			picker.visible = not placing
			_place.call_deferred()
		var tl: Dictionary = {}
		for k: Variant in locks:
			if k is String:
				tl[k] = locks[k]
		picker.set_locked(tl)
	_undo_button.disabled = not bool(state.get("can_undo", false))
	_redo_button.disabled = not bool(state.get("can_redo", false))
	(_redo_button.get_child(0) as BuildIcon).color = Color(AltitudeTheme.SLATE, 1.0 if not _redo_button.disabled else 0.3)
	var wdt: float = float(state.get("width", -1.0))
	_width_box.visible = wdt > 0.0 and mode == "pistes"
	if _narrow:
		(_width_box.get_parent() as Control).visible = _width_box.visible
	if _width_box.visible:
		_width_label.text = "%d m%s" % [int(round(wdt)), "" if _compact else (" · " + String(state.get("width_scope", "")))]
		_width_label.tooltip_text = "Largeur : %s" % String(state.get("width_scope", ""))
		_narrow_button.disabled = not bool(state.get("can_narrow", true))
		_widen_button.disabled = not bool(state.get("can_widen", true))
		(_narrow_button.get_child(0) as BuildIcon).color = Color(AltitudeTheme.SLATE, 0.3 if _narrow_button.disabled else 1.0)
		(_widen_button.get_child(0) as BuildIcon).color = Color(AltitudeTheme.SLATE, 0.3 if _widen_button.disabled else 1.0)
	# ✕ efface le tracé en cours ; sans tracé, il ferme l'outil : le libellé le dit.
	var cancel_text: String = "Annuler" if not _undo_button.disabled else "Fermer"
	_cancel_button.tooltip_text = cancel_text
	if _cancel_button.get_child(0) is BoxContainer:
		(_cancel_button.get_child(0).get_child(1) as Label).text = cancel_text
	(_undo_button.get_child(0) as BuildIcon).color = Color(AltitudeTheme.SLATE, 1.0 if not _undo_button.disabled else 0.3)
	var pc: int = int(state.get("piste_color", -1))
	for d: int in _color_buttons.size():
		_color_buttons[d].set_pressed_no_signal(d == pc)
		_refresh_color_button(_color_buttons[d], d)
	var kind: int = int(state.get("kind", -1))
	for i: int in _kind_buttons.size():
		_kind_buttons[i].set_pressed_no_signal(i == kind)
		_refresh_kind_button(_kind_buttons[i])
		var lk: bool = locks.has(i)
		_kind_buttons[i].modulate = Color(1, 1, 1, 0.5) if lk else Color.WHITE
		_kind_buttons[i].tooltip_text = String(locks.get(i, String(Lift.SPECS[i]["name"])))
		if i < _kind_locks.size():
			_kind_locks[i].visible = lk
	if can_build and not _was_buildable and is_open():
		_bump(_build_button)
	_was_buildable = can_build
	var err: String = String(state.get("error", ""))
	if Time.get_ticks_msec() < _flash_until_ms and (err == "" or _flash_tone == Tone.ERROR):
		_show_message(_flash_text, _flash_tone)  # un message de succès récent reste affiché un instant
	elif err != "":
		_show_message(err, Tone.ERROR)
	else:
		_show_message(String(state.get("info", "")), Tone.INFO)
	_place.call_deferred()


## Message de succès bref (« Piste Bleue 1 construite »).
func flash_success(text: String) -> void:
	_flash(text, Tone.SUCCESS)


## Message d'erreur bref (élément verrouillé…), affiché 3 s même si l'état n'a pas d'erreur.
func flash_error(text: String) -> void:
	_flash(text, Tone.ERROR)


func _flash(text: String, tone: Tone) -> void:
	_flash_until_ms = Time.get_ticks_msec() + 3000
	_flash_text = text
	_flash_tone = tone
	_show_message(text, tone)
	if not is_inside_tree():
		return
	get_tree().create_timer(3.1).timeout.connect(func() -> void:
		if Time.get_ticks_msec() >= _flash_until_ms:
			show_state(_state))


## Propose d'annuler la dernière construction pendant `seconds` (remboursement complet).
func offer_undo(seconds: float = 10.0) -> void:
	_undo_until_ms = Time.get_ticks_msec() + int(seconds * 1000.0)
	if _undo_pill == null or not is_instance_valid(_undo_pill):
		_make_undo_pill()
	_tick_undo()


func clear_undo() -> void:
	_undo_until_ms = 0
	if _undo_pill != null and is_instance_valid(_undo_pill):
		_undo_pill.visible = false


func undo_available() -> bool:
	return _undo_until_ms > Time.get_ticks_msec() and _undo_pill != null and is_instance_valid(_undo_pill) \
			and _undo_pill.visible


func _make_undo_pill() -> void:
	_undo_pill = _icon_button(BuildIcon.Kind.UNDO, "Annuler", "PrimaryButton", Vector2(0.0, 44.0), 18.0)
	_undo_pill.name = "UndoBuild"
	_undo_pill.tooltip_text = "Annuler la construction (remboursée)"
	_undo_label = _undo_pill.get_child(0).get_child(1) as Label
	_undo_pill.pressed.connect(func() -> void:
		clear_undo()
		undo_build_pressed.emit())
	root.add_child(_undo_pill)


func _tick_undo() -> void:
	if _undo_pill == null or not is_instance_valid(_undo_pill):
		_undo_until_ms = 0
		return
	var left: int = _undo_until_ms - Time.get_ticks_msec()
	if left <= 0:
		clear_undo()
		return
	var txt: String = "Annuler · %d s" % ceili(left / 1000.0)
	if _undo_label.text != txt or not _undo_pill.visible:
		_undo_label.text = txt
		_undo_pill.visible = true
	_place_undo()   # chaque image : la taille du libellé suit avec une image de retard


## Pastille d'annulation : au-dessus de la barre (ou de la barre d'outils du HUD si elle est fermée), à gauche.
func _place_undo() -> void:
	if _undo_pill == null or not is_instance_valid(_undo_pill) or not _undo_pill.visible:
		return
	# La largeur du bouton ne suit pas seule son libellé (boîte ancrée) : on la calcule.
	var inner: Control = _undo_pill.get_child(0) as Control
	var sb: StyleBox = _undo_pill.get_theme_stylebox("normal")
	_undo_pill.custom_minimum_size.x = inner.get_combined_minimum_size().x + sb.content_margin_left \
			+ sb.content_margin_right + 8.0
	_undo_pill.size = Vector2.ZERO
	_undo_pill.size = _undo_pill.get_combined_minimum_size()
	var span: Vector2 = _free_span()
	var top: float = _bottom_limit()
	if _bar != null and _bar.visible:
		top = _bar.position.y
	if picker != null and picker.visible:
		top = minf(top, picker.position.y)
	if _msg != null and _msg.visible:
		top = minf(top, _msg.position.y)
	_undo_pill.position = Vector2(span.x, top - _undo_pill.size.y - 8.0)   # à gauche : le bouton Activités est à droite


## Texte affiché dans la pastille de message (pour les tests).
func message_text() -> String:
	return _msg_text


# --- Construction ---------------------------------------------------------------------------------

func _build(compact: bool) -> void:
	for c: Node in root.get_children():
		root.remove_child(c)
		c.queue_free()
	_kind_buttons.clear()
	_kind_locks.clear()
	_color_buttons.clear()
	var t: Theme = AltitudeTheme.build(compact)
	_extend_theme(t, compact)
	AltitudeTheme.touch_fix(t)
	root.theme = t
	var btn_h: float = 44.0 if compact else 52.0

	_bar = PanelContainer.new()
	_bar.theme_type_variation = "BuildPanel"
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	# Portrait : consigne et mesures sur toute la largeur, puis la ligne d'actions en dessous.
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(col)
	var row: HBoxContainer = _hbox(6 if compact else 14)
	var narrow_info: VBoxContainer = null
	if _narrow:
		narrow_info = VBoxContainer.new()
		narrow_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(narrow_info)
	col.add_child(row)

	# Choix du type de remontée (segmenté).
	_kind_box = HBoxContainer.new()
	_kind_box.add_theme_constant_override("separation", 2)
	_kind_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kpanel: PanelContainer = PanelContainer.new()
	kpanel.theme_type_variation = "KindPill"
	kpanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kpanel.add_child(_kind_box)
	var group: ButtonGroup = ButtonGroup.new()
	# Ordre = ordre de Lift.Kind (l'index du bouton est le type).
	var kind_icons: Array[BuildIcon.Kind] = [BuildIcon.Kind.TBAR, BuildIcon.Kind.CHAIR, BuildIcon.Kind.CARPET,
			BuildIcon.Kind.GONDOLA, BuildIcon.Kind.CABLE_CAR]
	for k: int in Lift.SPECS.size():
		# Cinq types : nom court et icône au-dessus du nom (la barre tient sur un téléphone).
		var cap: String = String(Lift.SPECS[k].get("short", Lift.SPECS[k]["name"]))
		var b: Button = _icon_button(kind_icons[k],
				cap, "KindButton", Vector2(0.0, btn_h - 6.0), 19.0 if compact else 22.0, true)
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(func() -> void: kind_selected.emit(k))
		var lock: BuildIcon = BuildIcon.new(BuildIcon.Kind.LOCK, 14.0)
		lock.visible = false
		b.add_child(lock)
		lock.position = Vector2(2.0, 2.0)
		_kind_locks.append(lock)
		_kind_buttons.append(b)
		_kind_box.add_child(b)
	var kwrap: HBoxContainer = _hbox(0)
	kwrap.add_child(kpanel)
	if _narrow:
		# Portrait : le choix Téléski / Télésiège a sa propre ligne, au-dessus de la consigne.
		kwrap.alignment = BoxContainer.ALIGNMENT_BEGIN
		narrow_info.add_child(kwrap)
	else:
		row.add_child(kwrap)
	_kind_box = kwrap  # on masque l'ensemble (pilule comprise) hors outil remontées

	# Choix de la couleur de piste (segmenté) : forme + mot, la couleur n'est jamais seule.
	var cbox: HBoxContainer = HBoxContainer.new()
	cbox.add_theme_constant_override("separation", 2)
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cpanel: PanelContainer = PanelContainer.new()
	cpanel.theme_type_variation = "KindPill"
	cpanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cpanel.add_child(cbox)
	var cgroup: ButtonGroup = ButtonGroup.new()
	for d: int in 4:
		var cb: Button = _icon_button(BuildIcon.DIFFICULTY_SHAPES[d], Piste.difficulty_name(d), "KindButton",
				Vector2(0.0, btn_h - 6.0), 13.0 if compact else 16.0, compact)
		cb.toggle_mode = true
		cb.button_group = cgroup
		cb.tooltip_text = "Piste %s" % Piste.difficulty_name(d).to_lower()
		cb.pressed.connect(func() -> void: piste_color_selected.emit(d))
		_color_buttons.append(cb)
		cbox.add_child(cb)
	# Zones spéciales (lot A, étape 5) : mêmes segments, valeurs 4 (Snowpark) et 5 (Stade), voir
	# BuildController.ZONE_CHOICE.
	var zone_icons: Array[BuildIcon.Kind] = [BuildIcon.Kind.DROP, BuildIcon.Kind.LENGTH]
	var zone_names: Array[String] = ["Park", "Stade"]
	for zk: int in 2:
		var zb: Button = _icon_button(zone_icons[zk], zone_names[zk], "KindButton",
				Vector2(0.0, btn_h - 6.0), 13.0 if compact else 16.0, compact)
		zb.toggle_mode = true
		zb.button_group = cgroup
		zb.tooltip_text = ["Snowpark (piste verte ou bleue)", "Stade de slalom géant (piste rouge)"][zk]
		var v: int = 4 + zk
		zb.pressed.connect(func() -> void: piste_color_selected.emit(v))
		_color_buttons.append(zb)
		cbox.add_child(zb)
	# Canons à neige (étape 6) : valeur 6, voir BuildController.SNOW_CHOICE.
	var sb: Button = _icon_button(BuildIcon.Kind.HINT, "Canons", "KindButton",
			Vector2(0.0, btn_h - 6.0), 13.0 if compact else 16.0, compact)
	sb.name = "SnowCannons"
	sb.toggle_mode = true
	sb.button_group = cgroup
	sb.tooltip_text = "Canons à neige : garantissent la neige sur une piste"
	sb.pressed.connect(func() -> void: piste_color_selected.emit(6))
	_color_buttons.append(sb)
	# Pilule à part : en portrait étroit, elle passe sous les couleurs (la barre ne déborde pas).
	var spanel: PanelContainer = PanelContainer.new()
	spanel.theme_type_variation = "KindPill"
	spanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spanel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	spanel.add_child(sb)
	cpanel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var cwrap: BoxContainer = VBoxContainer.new() if _narrow else _hbox(6)
	cwrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cwrap.add_theme_constant_override("separation", 4 if _narrow else 6)
	cwrap.add_child(cpanel)
	# Largeur du tronçon choisi (ou de toute la piste) : rétrécir · « 28 m » · élargir.
	var wrow: HBoxContainer = _hbox(6)
	wrow.alignment = BoxContainer.ALIGNMENT_BEGIN
	# Étape 15 : portrait, les canons passent sur la ligne d'actions (une ligne de moins, la carte reste visible).
	if not _narrow:
		wrow.add_child(spanel)
	_width_box = PanelContainer.new()
	_width_box.theme_type_variation = "KindPill"
	_width_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_width_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var wb: HBoxContainer = _hbox(2)
	_width_box.add_child(wb)
	_narrow_button = _icon_button(BuildIcon.Kind.NARROW, "", "KindButton", Vector2(btn_h - 6.0, btn_h - 6.0), 18.0 if compact else 20.0)
	_narrow_button.tooltip_text = "Rétrécir"
	_narrow_button.pressed.connect(func() -> void: width_step.emit(-1))
	wb.add_child(_narrow_button)
	_width_label = Label.new()
	_width_label.theme_type_variation = "StatLabel"
	_width_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_width_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wb.add_child(_width_label)
	_widen_button = _icon_button(BuildIcon.Kind.WIDEN, "", "KindButton", Vector2(btn_h - 6.0, btn_h - 6.0), 18.0 if compact else 20.0)
	_widen_button.tooltip_text = "Élargir"
	_widen_button.pressed.connect(func() -> void: width_step.emit(1))
	wb.add_child(_widen_button)
	wrow.add_child(_width_box)
	cwrap.add_child(wrow)
	if _narrow:
		cwrap.alignment = BoxContainer.ALIGNMENT_BEGIN
		narrow_info.add_child(cwrap)
	else:
		row.add_child(cwrap)
	_color_box = cwrap

	# Consigne + mesures.
	var info: VBoxContainer = VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 1 if compact else 3)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _narrow:
		narrow_info.add_child(info)
		_cannon_pill = spanel
		row.add_child(spanel)
		var fill: Control = Control.new()
		fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(fill)
	else:
		row.add_child(info)
	_title = Label.new()
	_title.theme_type_variation = "BuildTitle"
	# Jamais coupée : retour à la ligne calculé dans _place (AltitudeTheme.wrap_text).
	info.add_child(_title)
	_stats = _hbox(8 if compact else 12)
	_stats.alignment = BoxContainer.ALIGNMENT_BEGIN
	info.add_child(_stats)
	_chip = PanelContainer.new()
	_chip.theme_type_variation = "Chip"
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip_row: HBoxContainer = _hbox(4)
	_chip.add_child(chip_row)
	_chip_shape = BuildIcon.new(BuildIcon.Kind.SHAPE_CIRCLE, 11.0 if compact else 13.0)
	_chip_shape.color = AltitudeTheme.SNOW_WHITE
	chip_row.add_child(_chip_shape)
	_chip_label = Label.new()
	_chip_label.theme_type_variation = "ChipLabel"
	chip_row.add_child(_chip_label)
	_stats.add_child(_chip)
	var stat_icon: float = 13.0 if compact else 0.0
	_len_box = _hbox(3)
	if compact:
		_len_box.add_child(BuildIcon.new(BuildIcon.Kind.LENGTH, stat_icon))
	_len_label = _stat_label()
	_len_box.add_child(_len_label)
	_stats.add_child(_len_box)
	_drop_box = _hbox(3)
	if compact:
		_drop_box.add_child(BuildIcon.new(BuildIcon.Kind.DROP, stat_icon))
	_drop_label = _stat_label()
	_drop_box.add_child(_drop_label)
	_stats.add_child(_drop_box)
	var cost_box: HBoxContainer = _hbox(4)
	_coin = HudIcon.new(HudIcon.Kind.COIN, 15.0 if compact else 18.0)
	cost_box.add_child(_coin)
	_cost_label = _stat_label()
	_cost_label.theme_type_variation = "StatStrong"
	cost_box.add_child(_cost_label)
	_stats.add_child(cost_box)
	_goal_box = _hbox(5)
	_goal_icon = BuildIcon.new(BuildIcon.Kind.INFO, 15.0 if compact else 17.0)
	_goal_box.add_child(_goal_icon)
	_goal_label = Label.new()
	_goal_label.theme_type_variation = "GoalLabel"
	_goal_box.add_child(_goal_label)
	_goal_box.visible = false
	info.add_child(_goal_box)

	# Actions.
	_undo_button = _icon_button(BuildIcon.Kind.UNDO, "", "GhostButton", Vector2(btn_h, btn_h), 22.0 if compact else 24.0)
	_undo_button.tooltip_text = "Annuler le dernier point"
	_undo_button.pressed.connect(func() -> void: undo_pressed.emit())
	row.add_child(_undo_button)
	_redo_button = _icon_button(BuildIcon.Kind.REDO, "", "GhostButton", Vector2(btn_h, btn_h), 22.0 if compact else 24.0)
	_redo_button.tooltip_text = "Rétablir"
	_redo_button.pressed.connect(func() -> void: redo_pressed.emit())
	row.add_child(_redo_button)
	_rotate_button = _icon_button(BuildIcon.Kind.ROTATE, "Tourner", "GhostButton", Vector2(0.0, btn_h), 20.0 if compact else 22.0)
	_rotate_button.tooltip_text = "Tourner le bâtiment d'un quart de tour"
	_rotate_button.pressed.connect(func() -> void: rotate_pressed.emit())
	row.add_child(_rotate_button)
	# Compact : Annuler en icône seule (cible 44 pt), le libellé reste dans l'infobulle.
	_cancel_button = _icon_button(BuildIcon.Kind.CROSS, "" if compact else "Annuler", "GhostButton",
			Vector2(btn_h if compact else 0.0, btn_h), 20.0 if compact else 18.0)
	_cancel_button.tooltip_text = "Annuler"
	_cancel_button.pressed.connect(func() -> void: cancel_pressed.emit())
	row.add_child(_cancel_button)
	_build_button = _icon_button(BuildIcon.Kind.CHECK, "Construire", "PrimaryButton", Vector2(0.0, btn_h), 18.0 if compact else 20.0)
	_build_icon = _build_button.get_child(0).get_child(0) as BuildIcon
	_build_label = _build_button.get_child(0).get_child(1) as Label
	_build_button.pressed.connect(func() -> void: confirm_pressed.emit())
	row.add_child(_build_button)
	root.add_child(_bar)

	# Cartes des bâtiments (outil Village), au-dessus de la barre.
	picker = BuildingPicker.new(compact)
	picker.name = "BuildingPicker"
	picker.visible = false
	picker.type_selected.connect(func(t_id: String) -> void: building_type_selected.emit(t_id))
	root.add_child(picker)

	# Pastille de message au-dessus de la barre.
	_msg = PanelContainer.new()
	_msg.theme_type_variation = "MessagePill"
	_msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mh: HBoxContainer = _hbox(6 if compact else 8)
	_msg.add_child(mh)
	_msg_icon = BuildIcon.new(BuildIcon.Kind.WARNING, 16.0 if compact else 18.0)
	mh.add_child(_msg_icon)
	_msg_label = Label.new()
	_msg_label.theme_type_variation = "MessageLabel"
	_msg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_msg_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mh.add_child(_msg_label)
	_msg.gui_input.connect(_on_msg_input)
	root.add_child(_msg)
	_msg.visible = false

	_bar.visible = mode != ""
	_apply_mode()
	_msg_text = ""
	show_state(_state)


func _extend_theme(t: Theme, compact: bool) -> void:
	var semi: Font = t.get_font("font", "CaptionLabel")
	var panel: StyleBoxFlat = AltitudeTheme._glass(Color(AltitudeTheme.CREAM, 0.95), AltitudeTheme.BRASS, 1, 18, 10.0 if compact else 14.0)
	panel.content_margin_left = 8.0 if compact else 12.0
	panel.content_margin_right = 6.0 if compact else 10.0
	panel.content_margin_top = 4.0 if compact else 7.0
	panel.content_margin_bottom = 4.0 if compact else 7.0
	_variation(t, "BuildPanel", "PanelContainer")
	t.set_stylebox("panel", "BuildPanel", panel)

	_variation(t, "KindPill", "PanelContainer")
	var kp: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.CREAM_DEEP, 0.85), Color(AltitudeTheme.BRASS, 0.35), 1, 12)
	kp.set_content_margin_all(3.0)
	t.set_stylebox("panel", "KindPill", kp)

	# Titres de la barre : Caladea (police d'affichage du thème), encre alpine.
	_label_type(t, "BuildTitle", AltitudeTheme.display_font(), (15 if _narrow else 15) if compact else 19, AltitudeTheme.INK, 0)
	_label_type(t, "StatLabel", semi, 11 if compact else 13, AltitudeTheme.SLATE_SOFT, 0)
	_label_type(t, "StatStrong", semi, 12 if compact else 14, AltitudeTheme.SLATE, 1)
	_label_type(t, "GoalLabel", semi, 13 if compact else 14, AltitudeTheme.SLATE, 1)
	_label_type(t, "ChipLabel", semi, 10 if compact else 12, AltitudeTheme.SNOW_WHITE, 1)
	_label_type(t, "MessageLabel", semi, 13 if compact else 14, AltitudeTheme.SNOW_WHITE, 1)

	_variation(t, "Chip", "PanelContainer")
	var chip: StyleBoxFlat = AltitudeTheme._flat(DIFFICULTY_COLORS[1], Color(1, 1, 1, 0.6), 1, 8)
	chip.content_margin_left = 7.0 if compact else 9.0
	chip.content_margin_right = 7.0 if compact else 9.0
	chip.content_margin_top = 0.0 if compact else 1.0
	chip.content_margin_bottom = 1.0 if compact else 2.0
	t.set_stylebox("panel", "Chip", chip)

	_variation(t, "MessagePill", "PanelContainer")
	var mp: StyleBoxFlat = AltitudeTheme._glass(ERROR_BG, Color(1, 1, 1, 0.5), 1, 14, 6.0)
	mp.content_margin_left = 10.0 if compact else 12.0
	mp.content_margin_right = 12.0 if compact else 16.0
	mp.content_margin_top = 4.0 if compact else 6.0
	mp.content_margin_bottom = 5.0 if compact else 7.0
	t.set_stylebox("panel", "MessagePill", mp)

	var fs: int = 12 if compact else 14
	# Bouton secondaire : verre clair, liseré laiton.
	_variation(t, "GhostButton", "Button")
	var gn: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SNOW_WHITE, 0.75), Color(AltitudeTheme.BRASS, 0.7), 1, 12)
	var gh: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.SNOW_WHITE, AltitudeTheme.BRASS, 1, 12)
	var gp: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.GLASS_PRESSED, AltitudeTheme.BRASS, 1, 12)
	var gd: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.CREAM_DEEP, 0.5), Color(AltitudeTheme.BRASS, 0.3), 1, 12)
	for sb: StyleBoxFlat in [gn, gh, gp, gd]:
		sb.content_margin_left = 10.0 if compact else 14.0
		sb.content_margin_right = 12.0 if compact else 16.0
	_button_styles(t, "GhostButton", gn, gh, gp, gd, semi, fs, AltitudeTheme.SLATE, Color(AltitudeTheme.SLATE, 0.35))
	# Bouton principal : ardoise, liseré laiton, texte laiton clair.
	_variation(t, "PrimaryButton", "Button")
	var pn: StyleBoxFlat = AltitudeTheme._glass(AltitudeTheme.SELECTED, AltitudeTheme.BRASS, 1, 12, 4.0)
	var ph: StyleBoxFlat = AltitudeTheme._glass(Color("2B3945"), AltitudeTheme.BRASS_LIGHT, 1, 12, 6.0)
	var pp: StyleBoxFlat = AltitudeTheme._flat(Color("141C22"), AltitudeTheme.BRASS, 1, 12)
	var pd: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.CREAM_DEEP, 0.9), Color(AltitudeTheme.BRASS, 0.4), 1, 12)
	for sb: StyleBoxFlat in [pn, ph, pp, pd]:
		sb.content_margin_left = 10.0 if compact else 18.0
		sb.content_margin_right = 12.0 if compact else 20.0
	_button_styles(t, "PrimaryButton", pn, ph, pp, pd, semi, fs + 1, AltitudeTheme.BRASS_LIGHT, Color(AltitudeTheme.SLATE, 0.42))
	# Segment Téléski / Télésiège.
	_variation(t, "KindButton", "Button")
	var kn: StyleBoxFlat = AltitudeTheme._flat(Color(1, 1, 1, 0.0), Color(0, 0, 0, 0), 0, 10)
	var kh: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SNOW_WHITE, 0.8), Color(AltitudeTheme.BRASS, 0.6), 1, 10)
	var ks: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.SELECTED, AltitudeTheme.BRASS, 1, 10)
	for sb: StyleBoxFlat in [kn, kh, ks]:
		sb.content_margin_left = 4.0 if compact else 12.0
		sb.content_margin_right = 5.0 if compact else 14.0
	_button_styles(t, "KindButton", kn, kh, ks, kn, semi, fs, AltitudeTheme.SLATE, AltitudeTheme.SLATE)
	t.set_stylebox("hover_pressed", "KindButton", ks)
	t.set_color("font_pressed_color", "KindButton", AltitudeTheme.BRASS_LIGHT)
	t.set_color("font_hover_pressed_color", "KindButton", AltitudeTheme.BRASS_LIGHT)


func _variation(t: Theme, name: String, base: String) -> void:
	t.add_type(name)
	t.set_type_variation(name, base)


func _label_type(t: Theme, name: String, font: Font, fs: int, col: Color, weight: int) -> void:
	_variation(t, name, "Label")
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, fs)
	t.set_color("font_color", name, col)
	t.set_color("font_outline_color", name, col)
	t.set_constant("outline_size", name, weight)


func _button_styles(t: Theme, name: String, n: StyleBox, h: StyleBox, p: StyleBox, d: StyleBox,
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


## Bouton avec icône dessinée + libellé facultatif (les libellés suivent la couleur du thème).
## vertical : icône au-dessus du libellé (segments compacts sur téléphone).
func _icon_button(kind: BuildIcon.Kind, caption: String, variation: String, min_size: Vector2, icon_size: float,
		vertical: bool = false) -> Button:
	var b: Button = Button.new()
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = caption
	var icon: BuildIcon = BuildIcon.new(kind, icon_size)
	if caption == "":
		b.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		icon.position -= icon.custom_minimum_size * 0.5
		return _wire_bump(b)
	# Avec libellé : icône + texte dans une boîte centrée ; la largeur minimale du bouton suit le contenu.
	var h: BoxContainer
	if not vertical:
		h = _hbox(6)
	else:
		h = VBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", -1)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_child(icon)
	var l: Label = Label.new()
	l.text = caption
	l.theme_type_variation = "ButtonCaption" + variation
	h.add_child(l)
	var t: Theme = root.theme
	var fs: int = t.get_font_size("font_size", variation) - (2 if vertical else 0)
	if vertical:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var col: Color = t.get_color("font_color", variation)
	l.add_theme_font_override("font", t.get_font("font", variation))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", col)
	l.add_theme_constant_override("outline_size", 1)
	icon.color = col if variation != "PrimaryButton" else AltitudeTheme.BRASS_LIGHT
	var sb: StyleBox = t.get_stylebox("normal", variation)
	var inner: float = icon_size + 6.0 + l.get_minimum_size().x
	if vertical:
		inner = maxf(icon_size, l.get_minimum_size().x)
	b.custom_minimum_size.x = maxf(min_size.x, inner + sb.content_margin_left + sb.content_margin_right)
	return _wire_bump(b)


func _wire_bump(b: Button) -> Button:
	b.button_down.connect(func() -> void:
		var tw: Tween = b.create_tween()
		tw.tween_property(b, "scale", Vector2(0.94, 0.94), 0.06))
	b.button_up.connect(func() -> void:
		var tw: Tween = b.create_tween()
		tw.tween_property(b, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	return b


## Bouton de couleur : la forme garde la couleur de la piste (noire : blanche quand sélectionnée).
func _refresh_color_button(b: Button, d: int) -> void:
	_refresh_kind_button(b)
	if d >= DIFFICULTY_COLORS.size():
		return
	for c: Node in b.get_child(0).get_children():
		if c is BuildIcon:
			var col: Color = DIFFICULTY_COLORS[d]
			if d == Piste.Difficulty.BLACK and b.button_pressed:
				col = AltitudeTheme.SNOW_WHITE
			(c as BuildIcon).color = col


## Les libellés et icônes des segments suivent l'état sélectionné.
func _refresh_kind_button(b: Button) -> void:
	var col: Color = AltitudeTheme.BRASS_LIGHT if b.button_pressed else AltitudeTheme.SLATE
	var h: Node = b.get_child(0)
	for c: Node in h.get_children():
		if c is Label:
			(c as Label).add_theme_color_override("font_color", col)
			(c as Label).add_theme_color_override("font_outline_color", col)
		elif c is BuildIcon:
			(c as BuildIcon).color = AltitudeTheme.SNOW_WHITE if b.button_pressed else AltitudeTheme.SLATE
			(c as BuildIcon).accent = Color("E2BE77") if b.button_pressed else AltitudeTheme.BRASS


func _stat_label() -> Label:
	var l: Label = Label.new()
	l.theme_type_variation = "StatLabel"
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _hbox(sep: int) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _bump(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw: Tween = c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.07, 1.07), 0.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Messages -------------------------------------------------------------------------------------

func _show_message(text: String, tone: Tone) -> void:
	if _msg == null:
		return
	if text == _msg_text and tone == _msg_tone:
		return
	var was_visible: bool = _msg_text != ""
	if text != _msg_text:
		_msg_expanded = false
	_msg_text = text
	_msg_tone = tone
	if _msg_tween != null and _msg_tween.is_valid():
		_msg_tween.kill()
	if text == "" or mode == "":
		if not is_inside_tree():
			_msg.visible = false
			return
		_msg_tween = create_tween()
		_msg_tween.tween_property(_msg, "modulate:a", 0.0, 0.15)
		_msg_tween.tween_callback(func() -> void: _msg.visible = false)
		return
	_msg_label.text = _msg_shown()
	var sb: StyleBoxFlat = (root.theme.get_stylebox("panel", "MessagePill") as StyleBoxFlat).duplicate() as StyleBoxFlat
	match tone:
		Tone.ERROR:
			sb.bg_color = Color(ERROR_BG, 0.95)
			_msg_icon.kind = BuildIcon.Kind.WARNING
			_msg_icon.color = Color("7E2A22")
			_set_msg_color(AltitudeTheme.SNOW_WHITE)
		Tone.SUCCESS:
			sb.bg_color = Color(SUCCESS_BG, 0.95)
			_msg_icon.kind = BuildIcon.Kind.INFO
			_msg_icon.color = Color("1D5A3C")
			_set_msg_color(AltitudeTheme.SNOW_WHITE)
		_:
			sb.bg_color = Color(AltitudeTheme.CREAM, 0.95)
			sb.border_color = Color(AltitudeTheme.BRASS, 0.85)
			# Aimant seulement pour un point accroché à une gare ; sinon une simple info.
			_msg_icon.kind = BuildIcon.Kind.MAGNET if text.contains("ccroch") else (
					BuildIcon.Kind.HINT)
			_msg_icon.color = AltitudeTheme.SLATE
			_set_msg_color(AltitudeTheme.SLATE)
	_msg.add_theme_stylebox_override("panel", sb)
	_msg.mouse_filter = Control.MOUSE_FILTER_STOP if _msg_collapsible() else Control.MOUSE_FILTER_IGNORE
	_msg.visible = true
	_place()
	if not is_inside_tree():
		_msg.modulate.a = 1.0
		return
	if not was_visible:
		_msg.modulate.a = 0.0
		_msg_tween = create_tween()
		_msg_tween.tween_property(_msg, "modulate:a", 1.0, 0.2)
	else:
		_msg.modulate.a = 1.0
	if tone == Tone.ERROR:
		if _msg_tween == null or not _msg_tween.is_valid():
			_msg_tween = create_tween()
		# Petit « non » horizontal, discret.
		var x0: float = _msg.position.x
		_msg_tween.parallel().tween_property(_msg, "position:x", x0 + 5.0, 0.05)
		_msg_tween.tween_property(_msg, "position:x", x0 - 4.0, 0.07)
		_msg_tween.tween_property(_msg, "position:x", x0, 0.08)


## Première phrase d'une consigne (texte entier s'il n'y en a qu'une).
static func short_text(text: String) -> String:
	var i: int = text.find(". ")
	return text.substr(0, i + 1) if i > 0 else text


func _msg_collapsible() -> bool:
	return _msg_tone == Tone.INFO and short_text(_msg_text) != _msg_text


## Texte affiché par la pastille : la première phrase, ou tout le texte une fois dépliée.
func _msg_shown() -> String:
	return _msg_text if _msg_expanded or not _msg_collapsible() else short_text(_msg_text)


func is_message_expanded() -> bool:
	return _msg_expanded


func toggle_message() -> void:
	if not _msg_collapsible():
		return
	_msg_expanded = not _msg_expanded
	_msg_label.text = _msg_shown()
	_place()


func _on_msg_input(event: InputEvent) -> void:
	var released: bool = false
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		released = mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed
	elif event is InputEventScreenTouch:
		released = not (event as InputEventScreenTouch).pressed
	if released:
		toggle_message()
		_msg.accept_event()


func _set_msg_color(c: Color) -> void:
	_msg_label.add_theme_color_override("font_color", c)
	_msg_label.add_theme_color_override("font_outline_color", c)


# --- Animation d'ouverture ------------------------------------------------------------------------

func _animate_bar(show: bool) -> void:
	if _bar == null:
		return
	if _bar_tween != null and _bar_tween.is_valid():
		_bar_tween.kill()
	_place()
	var rest_y: float = _bar_rest_y()
	if not is_inside_tree():  # hors arbre (tests) : état final sans animation
		_bar.visible = show
		_bar.modulate.a = 1.0
		_bar.position.y = rest_y
		return
	_bar_tween = create_tween().set_parallel(true)
	if show:
		_bar.visible = true
		_bar.modulate.a = 0.0
		_bar.position.y = rest_y + 24.0
		_bar_tween.tween_property(_bar, "modulate:a", 1.0, 0.22)
		_bar_tween.tween_property(_bar, "position:y", rest_y, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_bar_tween.tween_property(_bar, "modulate:a", 0.0, 0.16)
		_bar_tween.tween_property(_bar, "position:y", rest_y + 18.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_bar_tween.chain().tween_callback(func() -> void:
			if mode == "":
				_bar.visible = false)


# --- Mise en page (mêmes règles que le HUD) -------------------------------------------------------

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
	_narrow = _compact and pt_size.x < pt_size.y
	var key: int = int(_compact) + 2 * int(_narrow)
	if _built_compact != key:
		_built_compact = key
		_build(_compact)
	root.position = vis.position
	root.scale = Vector2(u, u)
	root.size = pt_size
	_place.call_deferred()


## Zone horizontale libre (pt) : toute la largeur moins les marges et les zones sûres.
func _free_span() -> Vector2:
	var ins: Vector4 = _safe_insets_pt()
	var m: float = 10.0 if _compact else 16.0
	return Vector2(ins.x + m, root.size.x - ins.z - m)


## Bas de la zone utilisable (pt) : au-dessus de la barre d'outils du HUD.
func _bottom_limit() -> float:
	if _hud != null and is_instance_valid(_hud) and root.scale.y > 0.0:
		return root.size.y - _hud.bottom_reserved_px() / root.scale.y
	var ins: Vector4 = _safe_insets_pt()
	return root.size.y - ins.w - (6.0 + 56.0 + 6.0 + 6.0 if _compact else 12.0 + 72.0 + 6.0 + 6.0)


func _bar_rest_y() -> float:
	return _bottom_limit() - 4.0 - _bar.size.y


## Applique un retour à la ligne calculé au texte d'un Label pour qu'il tienne dans max_w (pt).
func _wrap_into(label: Label, text: String, max_w: float) -> void:
	label.text = AltitudeTheme.wrap_text(text, label.get_theme_font("font"),
			label.get_theme_font_size("font_size"), maxf(max_w, 40.0))


func _text_w(label: Label, text: String) -> float:
	return label.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			label.get_theme_font_size("font_size")).x + 2.0


func _place() -> void:
	if _bar == null:
		return
	var span: Vector2 = _free_span()
	var avail: float = span.y - span.x
	var sb: StyleBox = _bar.get_theme_stylebox("panel")
	var pad: float = sb.content_margin_left + sb.content_margin_right
	var w: float
	if _narrow:
		# Pleine largeur ; la consigne passe à la ligne si besoin.
		w = avail
		_wrap_into(_title, _title_text, w - pad)
		_wrap_into(_goal_label, _goal_text, w - pad - _goal_icon.custom_minimum_size.x - 5.0)
	else:
		# Une ligne : la consigne prend la place restante, et passe à la ligne plutôt que d'être coupée.
		_title.text = _title_text
		var info: Control = _title.get_parent() as Control
		var base: float = _bar.get_combined_minimum_size().x - info.get_combined_minimum_size().x
		var stats_w: float = _stats.get_combined_minimum_size().x if _stats.visible else 0.0
		var room: float = maxf(avail - base, stats_w)
		_wrap_into(_title, _title_text, room)
		_wrap_into(_goal_label, _goal_text, room - _goal_icon.custom_minimum_size.x - 5.0)
		var info_w: float = maxf(maxf(_title.get_minimum_size().x, stats_w),
				_goal_box.get_combined_minimum_size().x if _goal_box.visible else 0.0)
		var min_w: float = 560.0 if _compact else 760.0
		w = minf(maxf(base + info_w, min_w), avail)
	_bar.size = Vector2(w, 0.0)
	_bar.size = Vector2(w, _bar.get_combined_minimum_size().y)
	var cx: float = root.size.x * 0.5 - w * 0.5
	_bar.position.x = clampf(cx, span.x, maxf(span.x, span.y - w))
	if _bar_tween == null or not _bar_tween.is_running():
		_bar.position.y = _bar_rest_y()
	var top_y: float = _bar_rest_y()
	if picker != null and picker.visible:
		var ph: float = picker.wanted_height()
		picker.size = Vector2(w, ph)
		picker.position = Vector2(_bar.position.x, _bar_rest_y() - 6.0 - ph)
		top_y = _bar_rest_y() - 6.0 - ph
	if _msg != null and _msg.visible:
		var msb: StyleBox = _msg.get_theme_stylebox("panel")
		var icon_w: float = _msg_icon.custom_minimum_size.x + (6.0 if _compact else 8.0)
		var max_text: float = avail - msb.content_margin_left - msb.content_margin_right - icon_w
		_wrap_into(_msg_label, _msg_shown(), max_text)
		_msg.size = Vector2.ZERO
		_msg.size = _msg.get_combined_minimum_size()
		var mx: float = _bar.position.x + w * 0.5 - _msg.size.x * 0.5
		_msg.position = Vector2(clampf(mx, span.x, maxf(span.x, span.y - _msg.size.x)),
				top_y - _msg.size.y - (6.0 if _compact else 10.0))
	_place_undo()


## Rectangles de la barre et du message (pixels du viewport), pour les tests.
func panel_rects() -> Dictionary:
	var out: Dictionary = {}
	if _bar != null and _bar.visible:
		out["bar"] = _vp_rect(_bar)
	if _msg != null and _msg.visible:
		out["message"] = _vp_rect(_msg)
	if picker != null and picker.visible:
		out["picker"] = _vp_rect(picker)
	if undo_available():
		out["undo"] = _vp_rect(_undo_pill)
	return out


## Vrai si la consigne et le message s'affichent en entier : chaque ligne tient dans son panneau.
func texts_fit() -> bool:
	var ok: bool = _lines_fit(_title, _bar)
	if _goal_box.visible:
		ok = ok and _lines_fit(_goal_label, _bar)
	if _msg.visible:
		ok = ok and _lines_fit(_msg_label, _msg)
	return ok


func _lines_fit(label: Label, panel: Control) -> bool:
	var sb: StyleBox = panel.get_theme_stylebox("panel")
	var room: float = panel.size.x - sb.content_margin_left - sb.content_margin_right
	for line: String in label.text.split("\n"):
		if _text_w(label, line) - 2.0 > room + 0.5:
			return false
	var want: String = _title_text if label == _title else (_goal_text if label == _goal_label else _msg_shown())
	return label.text.replace("\n", " ").strip_edges() == want.strip_edges()


## Rectangle d'un enfant direct de root, en pixels du viewport (fonctionne aussi hors arbre).
func _vp_rect(c: Control) -> Rect2:
	return Rect2(root.position + c.position * root.scale, c.size * root.scale)
