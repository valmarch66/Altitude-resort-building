class_name LiftSheet
extends CanvasLayer
## Fiche d'une remontée (étape 8), ouverte en touchant une remontée sans outil. Même panneau que la fiche
## d'un bâtiment (BuildingSheet), au-dessus de la barre d'outils du HUD :
##   Télésiège 2                                                [✕]
##   Débit 3 240 skieurs/h · montée 4 min · file 6 min · entretien 650 €/jour
##   Vitesse — Moteur renforcé (+25 %)              [ Améliorer 12 000 ]
##   Capacité — Sièges 4 places                     [ Améliorer 9 000 ]
## Étape 11 (lot Q), si info["ops"] est fourni :
##   File : 34 personnes · 6 min · 3 abandons
##   Vent 42 km/h · risque d'arrêt                  [ Lent ] [ Normal ]
##   Confort — toilettes : Proche · restauration : Éloigné
##   [ Nouvelle piste depuis le sommet ]
## La fiche ne décide rien : elle affiche BuildController.lift_info(id) et émet upgrade_pressed / close_pressed.

signal upgrade_pressed(lift_id: int, track: String)
signal close_pressed
signal wind_mode_pressed(lift_id: int, slow: bool)
signal new_piste_pressed(lift_id: int)
signal ride_pressed(lift_id: int)   ## étape 11 : « Monter » (caméra embarquée)
signal access_road_pressed(lift_id: int)   ## étape 15 : route d'accès + parking jusqu'au pied

const TRACKS: Array[String] = ["speed", "capacity"]

var lift_id: int = 0
var root: Control
var _panel: PanelContainer
var _name: Label
var _now: Label
var _rows: Dictionary = {}     ## track → {"label": Label, "button": Button, "text": Label}
var _info: Dictionary = {}
var _hud: Hud
var _queue: Label
var _wind: Label
var _wind_buttons: Array[Button] = []   ## [Lent, Normal]
var _comfort: Label
var _access: Label          ## étape 15 : accès depuis le front de neige et fréquentation
var _road: Button
var _new_piste: Button
var _ride: Button
## Étape 11 : func(lift_id) -> bool, vrai si « Monter » est proposé (remontées aériennes).
var ride_filter: Callable = Callable()


func _ready() -> void:
	layer = 12
	add_to_group("altitude_lift_sheet")
	root = Control.new()
	root.name = "LiftSheetRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build()
	get_viewport().size_changed.connect(_relayout)
	_relayout()
	visible = false
	_bind_hud.call_deferred()


func _bind_hud() -> void:
	_hud = get_tree().get_first_node_in_group("altitude_hud") as Hud
	if _hud != null:
		_hud.layout_changed.connect(_place)


## Clés : id, name, now (texte), et pour chaque piste d'amélioration ("speed", "capacity") un Dictionary
## {level, max, title (niveau actuel), next_title, cost (-1 = maximum), can_afford, missing}.
func show_info(info: Dictionary) -> void:
	_info = info
	lift_id = int(info.get("id", 0))
	_fill()
	visible = true
	_place.call_deferred()


func hide_sheet() -> void:
	visible = false
	lift_id = 0


func is_open() -> bool:
	return visible


## Texte du bouton d'une piste d'amélioration (tests).
func button_text(track: String) -> String:
	return (_rows[track]["text"] as Label).text if _rows.has(track) else ""


func _build() -> void:
	root.theme = AltitudeTheme.build(true)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBoxFlat = AltitudeTheme._glass(AltitudeTheme.CREAM, AltitudeTheme.BRASS, 2, 12, 12.0)
	sb.set_content_margin_all(12.0)
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_name = Label.new()
	_name.theme_type_variation = "ValueLabel"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	var close: Button = Button.new()
	var cc: CenterContainer = CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.add_child(BuildIcon.new(BuildIcon.Kind.CROSS, 20.0))
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(44.0, 44.0)
	close.pressed.connect(func() -> void: close_pressed.emit())
	head.add_child(close)
	_now = Label.new()
	_now.theme_type_variation = "CaptionLabel"
	_now.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_now)
	var pn: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.INK, AltitudeTheme.BRASS, 2, 7)
	var pp: StyleBoxFlat = AltitudeTheme._flat(Color("142636"), AltitudeTheme.BRASS, 2, 7)
	var pd: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SLATE_SOFT, 0.55), Color(AltitudeTheme.BRASS, 0.35), 1, 7)
	for track: String in TRACKS:
		var lbl: Label = Label.new()
		lbl.theme_type_variation = "ToolLabel"
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(lbl)
		var b: Button = Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0.0, 46.0)
		b.add_theme_stylebox_override("normal", pn)
		b.add_theme_stylebox_override("hover", pn)
		b.add_theme_stylebox_override("pressed", pp)
		b.add_theme_stylebox_override("disabled", pd)
		var t: String = track
		b.pressed.connect(func() -> void: upgrade_pressed.emit(lift_id, t))
		var txt: Label = Label.new()
		txt.theme_type_variation = "ToolLabel"
		txt.add_theme_font_size_override("font_size", 15)
		txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(txt)
		txt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.add_child(b)
		_rows[track] = {"label": lbl, "button": b, "text": txt}
	_build_ops(col, pn, pp)


## Lignes de l'étape 11 : file, vent et consigne, confort, nouvelle piste.
func _build_ops(col: VBoxContainer, pn: StyleBoxFlat, pp: StyleBoxFlat) -> void:
	_queue = Label.new()
	_queue.theme_type_variation = "CaptionLabel"
	_queue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_queue)
	var wrow: HBoxContainer = HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 6)
	wrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(wrow)
	_wind = Label.new()
	_wind.theme_type_variation = "ToolLabel"
	_wind.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrow.add_child(_wind)
	var on: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.BRASS, AltitudeTheme.BRASS_DARK, 2, 7)
	var off: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.CREAM_DEEP, AltitudeTheme.BRASS, 1, 7)
	for i: int in 2:
		var b: Button = Button.new()
		b.text = "Lent" if i == 0 else "Normal"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(76.0, 44.0)
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", off)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_color_override("font_color", AltitudeTheme.INK)
		b.add_theme_color_override("font_pressed_color", AltitudeTheme.INK)
		b.add_theme_color_override("font_hover_color", AltitudeTheme.INK)
		b.add_theme_color_override("font_hover_pressed_color", AltitudeTheme.INK)
		var slow: bool = i == 0
		b.pressed.connect(func() -> void: wind_mode_pressed.emit(lift_id, slow))
		wrow.add_child(b)
		_wind_buttons.append(b)
	_comfort = Label.new()
	_comfort.theme_type_variation = "CaptionLabel"
	_comfort.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_comfort)
	_access = Label.new()
	_access.name = "Access"
	_access.theme_type_variation = "CaptionLabel"
	_access.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_access)
	_road = Button.new()
	_road.name = "AccessRoad"
	_road.focus_mode = Control.FOCUS_NONE
	_road.custom_minimum_size = Vector2(0.0, 44.0)
	_road.pressed.connect(func() -> void: access_road_pressed.emit(lift_id))
	col.add_child(_road)
	_new_piste = Button.new()
	_new_piste.text = "Nouvelle piste depuis le sommet"
	_new_piste.focus_mode = Control.FOCUS_NONE
	_new_piste.custom_minimum_size = Vector2(0.0, 46.0)
	_new_piste.add_theme_stylebox_override("normal", pn)
	_new_piste.add_theme_stylebox_override("hover", pn)
	_new_piste.add_theme_stylebox_override("pressed", pp)
	_new_piste.add_theme_color_override("font_color", AltitudeTheme.CREAM)
	_new_piste.add_theme_color_override("font_hover_color", AltitudeTheme.CREAM)
	_new_piste.add_theme_color_override("font_pressed_color", AltitudeTheme.CREAM)
	_new_piste.pressed.connect(func() -> void: new_piste_pressed.emit(lift_id))
	_new_piste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Étape 11 : « Monter » (caméra embarquée) à côté de « Nouvelle piste », même style.
	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(actions)
	actions.add_child(_new_piste)
	_ride = Button.new()
	_ride.text = "Monter"
	_ride.focus_mode = Control.FOCUS_NONE
	_ride.custom_minimum_size = Vector2(104.0, 46.0)
	_ride.visible = false
	for st: String in ["normal", "hover", "pressed"]:
		_ride.add_theme_stylebox_override(st, _new_piste.get_theme_stylebox(st))
	for fc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_ride.add_theme_color_override(fc, AltitudeTheme.CREAM)
	_ride.pressed.connect(func() -> void: ride_pressed.emit(lift_id))
	actions.add_child(_ride)


## Remplit les lignes de l'étape 11 (masquées si info["ops"] est absent).
func _fill_ops() -> void:
	var o: Dictionary = _info.get("ops", {})
	var has: bool = not o.is_empty()
	for c: Control in [_queue, _wind.get_parent() as Control, _comfort, _access, _road]:
		c.visible = has
	if not has:
		return
	var people: int = int(o.get("people", 0))
	var ab: int = int(o.get("abandons", 0))
	_queue.text = "File : %d personne%s · %d min%s" % [people, "s" if people > 1 else "", int(round(float(o.get("wait_min", 0.0)))),
			(" · %d abandon%s aujourd'hui" % [ab, "s" if ab > 1 else ""]) if ab > 0 else ""]
	_wind.text = "Vent %d km/h : %s\nlent dès %d, fermé dès %d km/h" % [int(round(float(o.get("wind_kmh", 0.0)))),
			String(o.get("status_text", "")), int(o.get("slow_from", 0.0)), int(o.get("close_from", 0.0))]
	var red: bool = int(o.get("status", 0)) >= LiftOps.Status.STOPPED
	_wind.add_theme_color_override("font_color", AltitudeTheme.ALPINE_RED if red else AltitudeTheme.INK)
	var slow: bool = bool(o.get("slow", false))
	_wind_buttons[0].set_pressed_no_signal(slow)
	_wind_buttons[1].set_pressed_no_signal(not slow)
	var ac: Dictionary = o.get("access", {})
	_access.visible = not ac.is_empty()
	_road.visible = not ac.is_empty() and bool(ac.get("far", false)) and not bool(ac.get("road", false))
	if not ac.is_empty():
		_access.text = "%s\nAujourd'hui : %d passages · %d %% de la station" % [String(ac["text"]), int(ac["rides"]), int(round(float(ac["share"]) * 100.0))]
		_road.text = "Route d'accès et parking : %s €" % Hud.format_thousands(int(ac["road_cost"]))
		_road.disabled = not bool(ac.get("can_afford", false))
	var cf: Dictionary = o.get("comfort", {})
	_comfort.visible = not cf.is_empty()
	if not cf.is_empty():
		_comfort.text = "Confort — toilettes : %s · restauration : %s" % [_comfort_word(cf.get("toilets", {})), _comfort_word(cf.get("food", {}))]


static func _comfort_word(d: Dictionary) -> String:
	var dist: float = float(d.get("dist", INF))
	return String(d.get("word", "Aucune")) + ((" (%d m)" % int(round(dist / 10.0) * 10)) if dist < INF else "")


## Textes des lignes d'exploitation (tests).
func ops_texts() -> Dictionary:
	return {"queue": _queue.text, "wind": _wind.text, "comfort": _comfort.text, "slow": _wind_buttons[0].button_pressed,
		"access": _access.text, "road": _road.visible}


## Appuie sur un bouton de la fiche (tests) : "slow", "normal", "new_piste" ou "ride".
func press(what: String) -> void:
	match what:
		"slow":
			_wind_buttons[0].pressed.emit()
		"normal":
			_wind_buttons[1].pressed.emit()
		"new_piste":
			_new_piste.pressed.emit()
		"ride":
			_ride.pressed.emit()


func _fill() -> void:
	if _name == null or _info.is_empty():
		return
	_name.text = String(_info.get("name", ""))
	_now.text = String(_info.get("now", ""))
	_ride.visible = ride_filter.is_valid() and bool(ride_filter.call(lift_id))
	for track: String in TRACKS:
		var d: Dictionary = _info.get(track, {})
		var row: Dictionary = _rows[track]
		var lv: int = int(d.get("level", 0))
		var mx: int = int(d.get("max", 2))
		var nt: String = String(d.get("next_title", ""))
		(row["label"] as Label).text = "%s %d/%d · %s%s" % ["Vitesse" if track == "speed" else "Capacité", lv + 1, mx + 1,
				String(d.get("title", "")), (" ›  " + nt) if nt != "" else ""]
		var b: Button = row["button"]
		var txt: Label = row["text"]
		var cost: int = int(d.get("cost", -1))
		if cost < 0:
			b.disabled = true
			txt.text = "Niveau maximum"
		else:
			var ok: bool = bool(d.get("can_afford", false))
			b.disabled = not ok
			txt.text = ("Améliorer : %s" % Hud.format_thousands(cost)) if ok \
					else ("Améliorer : %s (il manque %s)" % [Hud.format_thousands(cost), Hud.format_thousands(int(d.get("missing", 0)))])
		var c: Color = AltitudeTheme.CREAM if not b.disabled else Color(AltitudeTheme.CREAM, 0.85)
		txt.add_theme_color_override("font_color", c)
	_fill_ops()
	_place.call_deferred()


func _relayout() -> void:
	var u: float = AltitudeTheme.units_per_pt(get_viewport())
	var vis: Rect2 = get_viewport().get_visible_rect()
	root.position = vis.position
	root.scale = Vector2(u, u)
	root.size = vis.size / u
	_place.call_deferred()


func _place() -> void:
	if _panel == null or root == null:
		return
	var ins: Vector4 = AltitudeTheme.safe_insets_pt()
	var m: float = 10.0
	var w: float = minf(root.size.x - ins.x - ins.z - 2.0 * m, 520.0)
	var bottom: float = root.size.y - ins.w - 90.0
	if _hud != null and is_instance_valid(_hud) and root.scale.y > 0.0:
		bottom = root.size.y - _hud.bottom_reserved_px() / root.scale.y
	_panel.size = Vector2(w, 0.0)
	_panel.size = Vector2(w, _panel.get_combined_minimum_size().y)
	_panel.position = Vector2((root.size.x - w) * 0.5, bottom - 6.0 - _panel.size.y)
