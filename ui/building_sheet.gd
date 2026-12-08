class_name BuildingSheet
extends CanvasLayer
## Fiche d'un bâtiment du village, ouverte en touchant un bâtiment (outil Village ou sans outil).
## Panneau en bas de l'écran, au-dessus de la barre d'outils du HUD (même règle d'échelle en points) :
##   [pastille] Chalet-hôtel                                   [✕]
##              Niveau 2 sur 3
##   Maintenant : 90 lits · attrait +4 · satisfaction +2
##   Niveau 3 : Quatre étages, lucarnes, drapeaux et guirlandes.
##              Effet : 160 lits · attrait +7 · satisfaction +4
##   [ Améliorer   (pièce) 24 000 ]       (grisé + « il manque … » si l'argent manque)
## La fiche ne décide rien : elle affiche le Dictionary de BuildController.building_info(id) et émet
## upgrade_pressed / close_pressed.
## Étape 12 : bouton « Personnaliser » (replié par défaut) : une ligne de pastilles par option
## (BuildingStyle : style, façade, teinte, volets, toit, étages, balcons, terrasse, standing). Toucher une
## pastille l'essaie (coût et effet affichés), « Appliquer » la paie : signal customize_pressed.

signal upgrade_pressed(building_id: int)
signal close_pressed
## Étape 8 : « Gérer » sur un hébergement (prix de la nuit, services) → panneau Hébergement.
signal manage_lodging_pressed(building_id: int)
## Étape 12 : personnalisation confirmée (clé BuildingStyle, valeur).
signal customize_pressed(building_id: int, key: String, value: Variant)

const OPTION_LABELS: Dictionary = {
	"style": "Style", "facade": "Façade", "fcolor": "Teinte", "shutter": "Volets", "roof": "Toit",
	"floors": "Étages en plus", "balcony": "Balcons", "terrace": "Terrasse", "standing": "Standing",
}

const EFFECT_WORDS: Array[Array] = [
	["beds", "%d lits"], ["parking", "%d places"], ["ticket_capacity", "%d forfaits/jour"],
	["food_capacity", "%d repas/jour"], ["rental_capacity", "%d locations/jour"],
	["school_capacity", "%d élèves"], ["shuttle", "%d visiteurs en navette"], ["leisure_capacity", "%d clients/jour"],
	["attractiveness", "attrait +%d"], ["satisfaction", "satisfaction +%d"],
]

var ui_scale: float = 1.0
var building_id: int = 0
var root: Control
var _panel: PanelContainer
var _badge_holder: HBoxContainer
var _name: Label
var _level: Label
var _now: Label
var _zone: Label
var _next: Label
var _upgrade: Button
var _upgrade_label: Label
var _close: Button
var _info: Dictionary = {}
var _hud: Hud
var _compact: bool = true
## Étape 8 (lot hôtel) : Callable(id) -> String, ligne d'occupation d'un hébergement ("" sinon).
var lodging_line: Callable = Callable()
var _manage: Button
var _custom_toggle: Button
var _custom_box: VBoxContainer
var _custom_scroll: ScrollContainer
var _custom_footer: VBoxContainer   ## essai en cours et bouton Appliquer (hors du défilement)
var _custom_open: bool = false
var _pending: Array = []        ## [clé, valeur] essayée, pas encore payée


func _ready() -> void:
	layer = 12
	root = Control.new()
	root.name = "BuildingSheetRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	get_viewport().size_changed.connect(_relayout)
	_relayout()
	visible = false
	_bind_hud.call_deferred()


func _bind_hud() -> void:
	_hud = get_tree().get_first_node_in_group("altitude_hud") as Hud
	if _hud != null:
		_hud.layout_changed.connect(_place)


## Clés : id, type_id, name, level, max_level, now (texte), next_title, next (texte), upgrade_cost
## (-1 = niveau max), can_afford, missing (argent manquant).
func show_info(info: Dictionary) -> void:
	if int(info.get("id", 0)) != building_id:
		_custom_open = false
		_pending = []
	_info = info
	building_id = int(info.get("id", 0))
	_fill()
	if not visible:
		visible = true
		_panel.modulate.a = 0.0
		var tw: Tween = create_tween()
		tw.tween_property(_panel, "modulate:a", 1.0, 0.18)
	_place.call_deferred()


func hide_sheet() -> void:
	visible = false
	building_id = 0


func is_open() -> bool:
	return visible


## Texte de l'étiquette du bouton Améliorer (tests).
func upgrade_text() -> String:
	return _upgrade_label.text if _upgrade_label != null else ""


## Résumé lisible des effets d'un type à un niveau (« 90 lits · attrait +4 »).
static func effects_summary(type_id: String, level: int) -> String:
	var e: Dictionary = BuildingCatalog.effects(type_id, level)
	var parts: PackedStringArray = PackedStringArray()
	for pair: Array in EFFECT_WORDS:
		var v: int = int(e.get(pair[0], 0))
		if v > 0:
			parts.append(String(pair[1]) % v)
	return " · ".join(parts)


func _build() -> void:
	for c: Node in root.get_children():
		root.remove_child(c)
		c.queue_free()
	var t: Theme = AltitudeTheme.build(_compact)
	root.theme = t
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# Fiche : plaque crème à liseré laiton, titre en Caladea, niveau en capitales rouges.
	var sb: StyleBoxFlat = AltitudeTheme._glass(AltitudeTheme.CREAM, AltitudeTheme.BRASS, 2, 12, 12.0)
	sb.border_color = AltitudeTheme.BRASS
	sb.set_content_margin_all(12.0)
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_badge_holder = HBoxContainer.new()
	_badge_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_badge_holder)
	var names: VBoxContainer = VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(names)
	_name = Label.new()
	_name.theme_type_variation = "ValueLabel"
	var title_font: FontVariation = FontVariation.new()
	title_font.base_font = AltitudeTheme.display_font()
	_name.add_theme_font_override("font", title_font)
	_name.add_theme_font_size_override("font_size", 21)
	_name.add_theme_color_override("font_color", AltitudeTheme.INK)
	_name.add_theme_constant_override("outline_size", 0)
	names.add_child(_name)
	_level = Label.new()
	_level.theme_type_variation = "ToolLabel"
	var caps: FontVariation = FontVariation.new()
	caps.base_font = AltitudeTheme.display_font()
	caps.spacing_glyph = 2
	_level.add_theme_font_override("font", caps)
	_level.add_theme_font_size_override("font_size", 12)
	_level.add_theme_color_override("font_color", AltitudeTheme.ALPINE_RED)
	_level.add_theme_constant_override("outline_size", 0)
	names.add_child(_level)
	_close = Button.new()
	var cc: CenterContainer = CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.add_child(BuildIcon.new(BuildIcon.Kind.CROSS, 20.0))
	_close.tooltip_text = "Fermer"
	_close.focus_mode = Control.FOCUS_NONE
	_close.custom_minimum_size = Vector2(44.0, 44.0)
	_close.pressed.connect(func() -> void: close_pressed.emit())
	head.add_child(_close)
	_zone = Label.new()
	_zone.theme_type_variation = "CaptionLabel"
	col.add_child(_zone)
	_now = Label.new()
	_now.theme_type_variation = "ToolLabel"
	col.add_child(_now)
	_next = Label.new()
	_next.theme_type_variation = "CaptionLabel"
	col.add_child(_next)
	_upgrade = Button.new()
	_upgrade.focus_mode = Control.FOCUS_NONE
	_upgrade.custom_minimum_size = Vector2(0.0, 48.0)
	# Plaque émaillée bleu nuit à liseré laiton.
	var pn: StyleBoxFlat = AltitudeTheme._flat(AltitudeTheme.INK, AltitudeTheme.BRASS, 2, 7)
	var pp: StyleBoxFlat = AltitudeTheme._flat(Color("142636"), AltitudeTheme.BRASS, 2, 7)
	var pd: StyleBoxFlat = AltitudeTheme._flat(Color(AltitudeTheme.SLATE_SOFT, 0.55), Color(AltitudeTheme.BRASS, 0.35), 1, 7)
	_upgrade.add_theme_stylebox_override("normal", pn)
	_upgrade.add_theme_stylebox_override("hover", pn)
	_upgrade.add_theme_stylebox_override("pressed", pp)
	_upgrade.add_theme_stylebox_override("disabled", pd)
	_upgrade.pressed.connect(func() -> void: upgrade_pressed.emit(building_id))
	var uh: HBoxContainer = HBoxContainer.new()
	uh.alignment = BoxContainer.ALIGNMENT_CENTER
	uh.add_theme_constant_override("separation", 8)
	uh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_upgrade.add_child(uh)
	uh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_upgrade_label = Label.new()
	_upgrade_label.theme_type_variation = "ToolLabel"
	_upgrade_label.add_theme_font_size_override("font_size", 15)
	for k: String in ["font_color", "font_outline_color"]:
		_upgrade_label.add_theme_color_override(k, AltitudeTheme.CREAM)
	uh.add_child(_upgrade_label)
	col.add_child(_upgrade)
	_manage = Button.new()
	_manage.name = "ManageLodging"
	_manage.text = "Gérer : prix de la nuit, services"
	_manage.theme_type_variation = "GhostButton"
	_manage.focus_mode = Control.FOCUS_NONE
	_manage.custom_minimum_size = Vector2(0.0, 44.0)
	_manage.visible = false
	_manage.pressed.connect(func() -> void: manage_lodging_pressed.emit(building_id))
	col.add_child(_manage)
	_custom_toggle = Button.new()
	_custom_toggle.name = "CustomizeToggle"
	_custom_toggle.focus_mode = Control.FOCUS_NONE
	_custom_toggle.custom_minimum_size = Vector2(0.0, 44.0)
	_style_chip(_custom_toggle, false)
	_custom_toggle.pressed.connect(func() -> void:
		_custom_open = not _custom_open
		_pending = []
		_fill()
		_place.call_deferred())
	col.add_child(_custom_toggle)
	_custom_scroll = ScrollContainer.new()
	_custom_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_custom_scroll)
	_custom_box = VBoxContainer.new()
	_custom_box.name = "CustomizeBox"
	_custom_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_box.add_theme_constant_override("separation", 4)
	_custom_scroll.add_child(_custom_box)
	_custom_footer = VBoxContainer.new()
	_custom_footer.add_theme_constant_override("separation", 4)
	col.add_child(_custom_footer)
	if not _info.is_empty():
		_fill()


func _fill() -> void:
	if _name == null:
		return
	for c: Node in _badge_holder.get_children():
		c.queue_free()
	var type_id: String = String(_info.get("type_id", ""))
	_badge_holder.add_child(BuildingPicker.Badge.new(type_id, 44.0))
	_name.text = String(_info.get("name", ""))
	var lv: int = int(_info.get("level", 1))
	var mx: int = int(_info.get("max_level", 1))
	_level.text = "NIVEAU %d / %d" % [lv, mx]
	var w: float = _text_room()
	# Quartier et rôle en une ligne (pastille de la couleur du quartier), occupation d'un parking.
	var zline: String = String(_info.get("role", VillageZones.role_line(type_id)))
	if _info.has("occupancy"):
		zline += "\n" + String(_info["occupancy"])
	var lodging: String = String(lodging_line.call(building_id)) if lodging_line.is_valid() else ""
	if lodging != "":
		zline += "\n" + lodging
	if _manage != null:
		_manage.visible = lodging != ""
		_manage.text = "Gérer l'hôtel : étoiles, équipements, prix" if BuildingCatalog.is_hotel(type_id) else "Gérer : prix de la nuit, services"
	var zf: Font = _zone.get_theme_font("font")
	_zone.text = AltitudeTheme.wrap_text("● " + zline, zf, _zone.get_theme_font_size("font_size"), w)
	var zc: Color = VillageZones.zone_color(VillageZones.zone_for_type(type_id)).darkened(0.35)
	_zone.add_theme_color_override("font_color", zc)
	var f: Font = _now.get_theme_font("font")
	_now.text = AltitudeTheme.wrap_text("Maintenant : " + String(_info.get("now", "")), f, _now.get_theme_font_size("font_size"), w)
	var cost: int = int(_info.get("upgrade_cost", -1))
	var nf: Font = _next.get_theme_font("font")
	if cost < 0:
		_next.text = "Niveau maximum."
		_upgrade.visible = false
	else:
		_next.text = AltitudeTheme.wrap_text("Niveau %d : %s\nEffet : %s" % [lv + 1, String(_info.get("next_title", "")), String(_info.get("next", ""))],
				nf, _next.get_theme_font_size("font_size"), w)
		_upgrade.visible = true
		var lock: String = String(_info.get("locked", ""))
		var ok: bool = bool(_info.get("can_afford", false)) and lock == ""
		_upgrade.disabled = not ok
		var lc: Color = AltitudeTheme.CREAM if ok else Color(AltitudeTheme.CREAM, 0.85)
		_upgrade_label.add_theme_color_override("font_color", lc)
		_upgrade_label.add_theme_color_override("font_outline_color", lc)
		if lock != "":
			_upgrade_label.text = AltitudeTheme.wrap_text("Verrouillé : %s" % lock, _upgrade_label.get_theme_font("font"), 15, w - 20.0)
		elif ok:
			_upgrade_label.text = "Améliorer : %s" % Hud.format_thousands(cost)
		else:
			_upgrade_label.text = "Améliorer : %s (il manque %s)" % [Hud.format_thousands(cost), Hud.format_thousands(int(_info.get("missing", 0)))]
		_upgrade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_upgrade.custom_minimum_size.y = maxf(48.0, _upgrade_label.get_minimum_size().y + 14.0)
	_fill_custom(type_id, w)


## Section « Personnaliser » : repliée, une ligne de pastilles par option, puis l'essai en cours.
func _fill_custom(type_id: String, w: float) -> void:
	if _custom_box == null:
		return
	for box: Node in [_custom_box, _custom_footer]:
		for c: Node in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var opts: Array[String] = BuildingStyle.options_for(type_id)
	_custom_toggle.visible = not opts.is_empty()
	_custom_box.visible = _custom_open and not opts.is_empty()
	_custom_scroll.visible = _custom_box.visible
	_custom_footer.visible = _custom_box.visible
	# Section ouverte : la fiche se resserre (le niveau suivant reste accessible une fois refermée).
	_next.visible = not _custom_box.visible
	if _custom_box.visible:
		_upgrade.visible = false
	_custom_toggle.text = ("Personnaliser  ▴" if _custom_open else "Personnaliser : style, façade, toit…  ▾")
	if not _custom_box.visible:
		return
	var custom: Dictionary = _info.get("custom", {})
	for key: String in opts:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var l: Label = Label.new()
		l.text = String(OPTION_LABELS.get(key, key))
		l.theme_type_variation = "CaptionLabel"
		l.custom_minimum_size.x = 84.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		var chs: Array = _choices(type_id, key, custom)
		for ch0: Array in chs:
			if bool(ch0[3]) and (ch0[2] as Color).a > 0.0:
				l.text += "\n" + String(ch0[1])   # teinte actuelle en toutes lettres (couleur doublée d'un mot)
		var flow: HFlowContainer = HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		row.add_child(flow)
		for ch: Array in chs:
			var b: Button = Button.new()
			b.name = "Opt_%s_%s" % [key, str(ch[0])]
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(44.0, 44.0)
			var current: bool = bool(ch[3])
			var trying: bool = not _pending.is_empty() and String(_pending[0]) == key and str(_pending[1]) == str(ch[0])
			var swatch: Color = ch[2] as Color
			_style_chip(b, current or trying, swatch)
			# Teintes : pastille de couleur seule (le nom s'affiche à gauche et à l'essai) ; sinon le mot.
			var word: String = String(ch[1])
			b.text = "" if swatch.a > 0.0 else (word.split(" ")[0] if word.length() > 12 else word)
			if key == BuildingStyle.SHUTTER and swatch.a <= 0.0:
				b.text = "—"
			b.tooltip_text = word
			if not current:
				var value: Variant = ch[0]
				b.pressed.connect(func() -> void:
					_pending = [key, value]
					_fill()
					_place.call_deferred())
			flow.add_child(b)
		_custom_box.add_child(row)
	if _pending.is_empty():
		var hint: Label = Label.new()
		hint.theme_type_variation = "CaptionLabel"
		hint.text = AltitudeTheme.wrap_text("Touchez un choix : son prix et son effet s'affichent ici.", hint.get_theme_font("font"), hint.get_theme_font_size("font_size"), w)
		_custom_footer.add_child(hint)
		return
	var key2: String = String(_pending[0])
	var cost: int = BuildingStyle.change_cost(type_id, custom, key2, _pending[1])
	var trial: Building = Building.new()
	trial.type_id = type_id
	trial.level = int(_info.get("level", 1))
	trial.custom = custom.duplicate(true)
	var before: Dictionary = trial.effects()
	var up0: int = trial.upkeep()
	BuildingStyle.set_option(trial, key2, _pending[1])
	var after: Dictionary = trial.effects()
	var diff: PackedStringArray = PackedStringArray()
	for pair: Array in [["night_price", "nuit %+d"], ["revenue_per_visitor", "recette/client %+d"], ["beds", "lits %+d"],
			["attractiveness", "attrait %+d"], ["satisfaction", "satisfaction %+d"]]:
		var dv: int = int(after[pair[0]]) - int(before[pair[0]])
		if dv != 0:
			diff.append(String(pair[1]) % dv)
	var du: int = trial.upkeep() - up0
	if du != 0:
		diff.append("entretien %+d/jour" % du)
	var info: Label = Label.new()
	info.theme_type_variation = "ToolLabel"
	var pname: String = ""
	for ch2: Array in _choices(type_id, key2, custom):
		if str(ch2[0]) == str(_pending[1]):
			pname = String(ch2[1])
	info.text = AltitudeTheme.wrap_text("%s : %s" % [pname, " · ".join(diff) if not diff.is_empty() else "effet visuel"], info.get_theme_font("font"), info.get_theme_font_size("font_size"), w)
	_custom_footer.add_child(info)
	var apply: Button = Button.new()
	apply.name = "ApplyCustom"
	apply.focus_mode = Control.FOCUS_NONE
	apply.custom_minimum_size = Vector2(0.0, 48.0)
	var money: int = int(_info.get("money", 1 << 30))
	apply.disabled = cost > money
	apply.text = ("Appliquer : %s" % Hud.format_thousands(cost)) if cost > 0 else "Appliquer (gratuit)"
	if cost > money:
		apply.text += " (il manque %s)" % Hud.format_thousands(cost - money)
	_style_chip(apply, true)
	apply.pressed.connect(func() -> void:
		var p: Array = _pending
		_pending = []
		customize_pressed.emit(building_id, String(p[0]), p[1]))
	_custom_footer.add_child(apply)


## Choix d'une option : [valeur, libellé, couleur de pastille (alpha 0 = aucune), actuel ?].
static func _choices(type_id: String, key: String, custom: Dictionary) -> Array:
	var out: Array = []
	match key:
		BuildingStyle.STYLE, BuildingStyle.FACADE, BuildingStyle.ROOF, BuildingStyle.STANDING:
			var cur: int = BuildingStyle.choice_index(custom, key)
			var list: Array = BuildingStyle.CHOICES[key]
			for i: int in list.size():
				out.append([String(list[i]["id"]), String(list[i]["name"]), Color(0, 0, 0, 0), i == cur])
		BuildingStyle.FACADE_COLOR:
			var tones: Array = BuildingStyle.tones_for(custom)
			var cur2: int = int(custom.get(key, -1))
			for i: int in tones.size():
				out.append([i, String(tones[i][0]), tones[i][1], i == cur2])
		BuildingStyle.SHUTTER:
			var cur3: int = int(custom.get(key, 0))
			for i: int in BuildingStyle.SHUTTER_TONES.size():
				var t: Array = BuildingStyle.SHUTTER_TONES[i]
				out.append([i, String(t[0]), t[1], i == cur3])
		BuildingStyle.FLOORS:
			var cur4: int = BuildingStyle.floors(custom)
			for i: int in BuildingStyle.max_floors(type_id) + 1:
				out.append([i, "+%d" % i if i > 0 else "Aucun", Color(0, 0, 0, 0), i == cur4])
		BuildingStyle.BALCONY, BuildingStyle.TERRACE:
			var on: bool = BuildingStyle.has_flag(custom, key)
			out.append([false, "Non", Color(0, 0, 0, 0), not on])
			out.append([true, "Oui", Color(0, 0, 0, 0), on])
	return out


## Pastille : plaque crème (ou bleu nuit si choisie), liseré laiton, carré de couleur à gauche si teinte.
func _style_chip(b: Button, on: bool, swatch: Color = Color(0, 0, 0, 0)) -> void:
	var bg: Color = AltitudeTheme.INK if on else Color(AltitudeTheme.CREAM, 0.6)
	var n: StyleBoxFlat = AltitudeTheme._flat(bg, AltitudeTheme.BRASS if on else Color(AltitudeTheme.SLATE_SOFT, 0.4), 2 if on else 1, 7)
	n.content_margin_left = 8.0
	n.content_margin_right = 8.0
	n.content_margin_top = 4.0
	n.content_margin_bottom = 4.0
	for st: String in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, n)
	var fc: Color = AltitudeTheme.CREAM if on else AltitudeTheme.INK
	for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, fc)
	b.add_theme_color_override("font_disabled_color", Color(fc, 0.6))
	b.add_theme_font_size_override("font_size", 13)
	if swatch.a > 0.0:
		var sw: ColorRect = ColorRect.new()
		sw.color = swatch
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sw.offset_left = 7.0
		sw.offset_top = 7.0
		sw.offset_right = -7.0
		sw.offset_bottom = -7.0
		b.add_child(sw)


func _text_room() -> float:
	return maxf(root.size.x - 2.0 * 10.0 - 24.0, 120.0) if root != null else 300.0


func _relayout() -> void:
	if root == null:
		return
	var u: float = AltitudeTheme.units_per_pt(get_viewport()) * ui_scale
	var vis: Rect2 = get_viewport().get_visible_rect()
	var pt: Vector2 = vis.size / u
	var compact: bool = AltitudeTheme.is_phone(pt)
	if _panel == null or compact != _compact:
		_compact = compact
		_build()
	root.position = vis.position
	root.scale = Vector2(u, u)
	root.size = pt
	_fill()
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
	if _custom_scroll != null and _custom_scroll.visible:
		_custom_scroll.custom_minimum_size.y = minf(_custom_box.get_combined_minimum_size().y, root.size.y * 0.30)
	_panel.size = Vector2(w, 0.0)
	_panel.size = Vector2(w, _panel.get_combined_minimum_size().y)
	_panel.position = Vector2((root.size.x - w) * 0.5, bottom - 6.0 - _panel.size.y)
