class_name HudButton
extends Button
## Bouton du HUD : icône dessinée en code + légende optionnelle, états survol / appui / sélection,
## petite animation d'enfoncement. Cible tactile minimale garantie par custom_minimum_size.

var icon_node: HudIcon
var caption_label: Label
var _vbox: VBoxContainer


func _init(p_kind: HudIcon.Kind, p_caption: String, p_size: Vector2, icon_size: float, variation: String) -> void:
	theme_type_variation = variation
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = p_size
	tooltip_text = p_caption
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_vbox = VBoxContainer.new()
	_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_theme_constant_override("separation", 1)
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vbox)
	icon_node = HudIcon.new(p_kind, icon_size)
	icon_node.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_vbox.add_child(icon_node)
	if p_caption != "" and variation == "HudButton":
		caption_label = Label.new()
		caption_label.text = p_caption
		caption_label.theme_type_variation = "ToolLabel"
		caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vbox.add_child(caption_label)
	button_down.connect(_bump.bind(0.93))
	button_up.connect(_bump.bind(1.0))
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func _draw() -> void:
	# L'icône et la légende suivent l'état visuel du bouton.
	var selected: bool = get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]
	var col: Color = AltitudeTheme.SNOW_WHITE if selected else AltitudeTheme.SLATE
	if icon_node != null and icon_node.color != col:
		icon_node.color = col
		icon_node.accent = AltitudeTheme.BRASS if not selected else Color("E2BE77")
	if caption_label != null:
		var cc: Color = AltitudeTheme.BRASS_LIGHT if selected else AltitudeTheme.SLATE
		caption_label.add_theme_color_override("font_color", cc)
		caption_label.add_theme_color_override("font_outline_color", cc)


func _bump(to: float) -> void:
	var tw: Tween = create_tween()
	if to < 1.0:
		tw.tween_property(self, "scale", Vector2(to, to), 0.06).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
