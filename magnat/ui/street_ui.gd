class_name StreetUi
extends Control
## Interface de la rue témoin : heure, neige, façades, qualité, compteur d'images par seconde.

const HOURS: Array[Array] = [["Aube", 7.6], ["Midi", 12.5], ["Doré", 16.4], ["Crépuscule", 17.5], ["Nuit", 20.5]]

var view: StreetView
var _hour: HSlider
var _hour_lab: Label
var _fps: Label
var _low: Label
var _load: Control
var _bar: ProgressBar
var _panel: PanelContainer
var _auto: Button
var _chips: Array[Button] = []
var _styles: Array[Button] = []
var _quality: Array[Button] = []
var _playing: bool = false
var _acc: float = 0.0
var _n: int = 0
var _worst: float = 0.0
var _manual: bool = false      ## le joueur a choisi la qualité lui-même : on n'y touche plus
var _slow: int = 0             ## secondes de suite sous 28 images par seconde


func setup(v: StreetView) -> void:
	view = v
	theme = Kit.build_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_top()
	_build_panel()
	_build_loading()
	view.progress.connect(func(r: float) -> void: _bar.value = r * 100.0)


func _safe(name: String) -> float:
	if OS.has_feature("web"):
		var v: Variant = JavaScriptBridge.eval("parseFloat(getComputedStyle(document.documentElement).getPropertyValue('%s'))||0" % name, true)
		if v is float or v is int:
			return float(v)
	return 0.0


func _build_top() -> void:
	var m: MarginContainer = MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 10 + int(_safe("--sat")))
	var h: HBoxContainer = Kit.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	h.add_child(Kit.button("‹ Retour", "Primary", func() -> void: get_tree().change_scene_to_file("res://scenes/main.tscn")))
	var sp: Control = Kit.spacer()
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sp)
	var c: PanelContainer = PanelContainer.new()
	c.add_theme_stylebox_override("panel", Kit.flat(Color(Kit.INK, 0.82), 12, Color(Kit.BRASS, 0.7), 1, 9.0))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hv: VBoxContainer = Kit.vbox(0)
	_fps = Kit.label("-- images/s", "Light")
	_low = Kit.label("mesure en cours", "Caption")
	_low.add_theme_color_override("font_color", Color(Kit.CREAM, 0.7))
	hv.add_child(_fps)
	hv.add_child(_low)
	c.add_child(hv)
	h.add_child(c)


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Kit.flat(Color(Kit.PAPER, 0.96), 20, Kit.BRASS, 1, 14.0))
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = 10
	_panel.offset_right = -10
	_panel.offset_bottom = -10 - _safe("--sab")
	var body: VBoxContainer = Kit.vbox(8)
	_panel.add_child(body)
	var top: HBoxContainer = Kit.hbox(8)
	body.add_child(top)
	_hour_lab = Kit.label("16 h 24", "Title")
	_hour_lab.add_theme_font_size_override("font_size", 24)
	_hour_lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_hour_lab)
	_auto = Kit.button("Journée en continu", "Seg")
	_auto.pressed.connect(func() -> void:
		_playing = not _playing
		_auto.text = "Arrêter" if _playing else "Journée en continu")
	top.add_child(_auto)
	var hide: Button = Kit.button("Réglages", "Seg")
	top.add_child(hide)
	var always: VBoxContainer = Kit.vbox(8)
	body.add_child(always)
	var rest: VBoxContainer = Kit.vbox(8)
	rest.visible = false
	body.add_child(rest)
	hide.pressed.connect(func() -> void:
		rest.visible = not rest.visible
		hide.text = "Fermer" if rest.visible else "Réglages"
		if not rest.visible:
			_panel.reset_size())
	_hour = _slider(0.0, 24.0, 0.02, view_hour(), func(x: float) -> void: _set_hour(x, true))
	always.add_child(_hour)
	var chips: HBoxContainer = Kit.hbox(6)
	always.add_child(chips)
	for e: Array in HOURS:
		var b: Button = _seg(String(e[0]), func() -> void:
			_playing = false
			_auto.text = "Journée en continu"
			_glide(float(e[1])))
		_chips.append(b)
		chips.add_child(b)
	rest.add_child(_row("Neige au sol", _slider(0.0, 1.0, 0.01, 0.7, func(x: float) -> void:
		view.cycle.cover = x
		view.refresh())))
	rest.add_child(_row("Neige qui tombe", _slider(0.0, 1.0, 0.01, 0.0, func(x: float) -> void:
		view.cycle.fall = x
		view.refresh())))
	_styles = _choice(rest, "Façades", StreetView.STYLES, 0, func(i: int) -> void: view.set_style(i))
	_quality = _choice(rest, "Qualité", ["Économe", "Moyenne", "Complète"], 2, func(i: int) -> void:
		_manual = true
		view.set_quality(i)
		_worst = 0.0)


func view_hour() -> float:
	return 16.4


func _seg(t: String, cb: Callable) -> Button:
	var b: Button = Kit.button(t, "Seg", cb)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 13)
	b.clip_text = false
	for s: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(s, Kit.flat(Color(Kit.CREAM, 0.9), 11, Color(Kit.BRASS, 0.5), 1, 5.0))
	b.custom_minimum_size.y = 40
	return b


func _slider(a: float, b: float, st: float, v: float, cb: Callable) -> HSlider:
	var s: HSlider = HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = st
	s.value = v
	s.custom_minimum_size = Vector2(0, 34)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	return s


func _row(t: String, c: Control) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(10)
	var l: Label = Kit.label(t, "Caption")
	l.custom_minimum_size.x = 104
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	h.add_child(c)
	return h


func _choice(parent: Control, t: String, names: Array[String], cur: int, cb: Callable) -> Array[Button]:
	var h: HBoxContainer = Kit.hbox(6)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var out: Array[Button] = []
	for i: int in names.size():
		var b: Button = _seg(names[i], func() -> void: pass)
		out.append(b)
		h.add_child(b)
	for i2: int in out.size():
		out[i2].pressed.connect(func() -> void:
			_mark(out, i2)
			cb.call(i2))
	_mark(out, cur)
	parent.add_child(_row(t, h))
	return out


func _mark(bs: Array[Button], cur: int) -> void:
	for i: int in bs.size():
		var on: bool = i == cur
		for s: String in ["normal", "hover", "pressed", "focus"]:
			bs[i].add_theme_stylebox_override(s, Kit.flat(Kit.INK if on else Color(Kit.CREAM, 0.9), 11, Color(Kit.BRASS, 0.5), 1, 5.0))
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			bs[i].add_theme_color_override(c, Kit.PAPER if on else Kit.INK)


func _build_loading() -> void:
	_load = Control.new()
	add_child(_load)
	_load.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color("14202f")
	_load.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v: VBoxContainer = Kit.vbox(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_load.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 48
	v.offset_right = -48
	var t: Label = Kit.label("La rue témoin", "Title")
	t.add_theme_color_override("font_color", Kit.PAPER)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s: Label = Kit.label("On pose les pierres, on enneige les toits.", "Light", true)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	_bar = Kit.progress(0.0, Kit.BRASS)
	v.add_child(_bar)


func ready_to_play() -> void:
	_set_hour(view_hour(), false)
	var tw: Tween = create_tween()
	tw.tween_property(_load, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void:
		_load.queue_free()
		_load = null)
	_worst = 0.0


func _set_hour(h: float, from_user: bool) -> void:
	if view.cycle == null:
		return
	if from_user and _playing:
		_playing = false
		_auto.text = "Journée en continu"
	view.cycle.hour = clampf(h, 0.0, 24.0)
	_hour.set_value_no_signal(h)
	view.refresh()
	_hour_lab.text = "%d h %02d" % [int(h) % 24, int(fposmod(h, 1.0) * 60.0)]


func _glide(h: float) -> void:
	var tw: Tween = create_tween()
	tw.tween_method(func(x: float) -> void:
		_set_hour(x, false), view.cycle.hour, h, 1.6).set_trans(Tween.TRANS_SINE)


func _process(delta: float) -> void:
	_acc += delta
	_n += 1
	_worst = maxf(_worst, delta)
	if _acc >= 1.0:
		_fps.text = "%d images/s" % roundi(float(_n) / _acc)
		_low.text = "au pire %d" % roundi(1.0 / maxf(_worst, 0.001))
		if _load != null or _manual or view.quality == 0:
			_slow = 0
		else:
			_slow = _slow + 1 if float(_n) / _acc < 28.0 else 0
			if _slow >= 4:
				_slow = 0
				view.set_quality(view.quality - 1)
				_mark(_quality, view.quality)
		_acc = 0.0
		_n = 0
		_worst = 0.0
	if _playing and view.cycle != null:
		var h: float = fposmod(view.cycle.hour + delta * 0.55, 24.0)
		_set_hour(h, false)
