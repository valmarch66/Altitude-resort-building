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

signal upgrade_pressed(building_id: int)
signal close_pressed
## Étape 8 : « Gérer » sur un hébergement (prix de la nuit, services) → panneau Hébergement.
signal manage_lodging_pressed(building_id: int)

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
	_panel.size = Vector2(w, 0.0)
	_panel.size = Vector2(w, _panel.get_combined_minimum_size().y)
	_panel.position = Vector2((root.size.x - w) * 0.5, bottom - 6.0 - _panel.size.y)
