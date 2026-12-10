class_name DriveHud
extends ProgressionSheet
## Interface de la dameuse pilotée (étape 13, lot U) : chrono, part damée, score, joystick tactile
## (bas de l'écran, sous le pouce) et carte de résultat à la fin. Clavier aussi : flèches ou ZQSD/WASD.
## GameplayHub lit `input_vector()` à chaque image et appelle `show_status` / `show_result`.

signal stop_requested
signal done_pressed

const JOY_R: float = 70.0

var _plate: PanelContainer
var _title: Label
var _timer: Label
var _cover: ProgressBar
var _score: Label
var _stop: Button
var _joy: Joystick
var _hint: Label
var _result: PanelContainer
var _result_box: VBoxContainer


func _ready() -> void:
	layer = 45
	close_on_outside = false
	super._ready()


func _build_content(_c: bool) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = PanelContainer.new()
	_plate.theme_type_variation = "CardPanel"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_plate)
	var v: VBoxContainer = make_vbox(2)
	_plate.add_child(v)
	_title = make_label("", "OverLabel", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_title)
	var row: HBoxContainer = make_hbox(14, BoxContainer.ALIGNMENT_CENTER)
	_timer = make_label("1:30", "SheetTitle")
	_timer.add_theme_font_override("font", AltitudeTheme.display_font())
	row.add_child(_timer)
	_score = make_label("0 pts", "StrongLabel")
	row.add_child(_score)
	v.add_child(row)
	_cover = ProgressBar.new()
	_cover.show_percentage = false
	_cover.max_value = 1.0
	_cover.custom_minimum_size = Vector2(200.0, 8.0)
	v.add_child(_cover)
	_hint = make_label("Damer : roule sur les bandes bleues", "SoftLabel", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_hint)
	_stop = make_button("Terminer", "GhostButton")
	_stop.name = "StopDrive"
	_stop.pressed.connect(func() -> void: stop_requested.emit())
	root.add_child(_stop)
	_joy = Joystick.new()
	_joy.name = "Joystick"
	root.add_child(_joy)
	_result = PanelContainer.new()
	_result.theme_type_variation = "SheetPanel"
	_result.mouse_filter = Control.MOUSE_FILTER_STOP
	_result.visible = false
	root.add_child(_result)
	_result_box = make_vbox(10)
	_result.add_child(_result_box)


func _place() -> void:
	if _plate == null:
		return
	var sr: Rect2 = safe_rect()
	var pw: float = minf(sr.size.x - 120.0, 300.0)
	_plate.size = Vector2(pw, 0.0)
	_plate.position = Vector2(sr.position.x + 10.0, sr.position.y + 8.0)
	_stop.size = _stop.get_combined_minimum_size()
	_stop.position = Vector2(sr.end.x - _stop.size.x - 10.0, sr.position.y + 10.0)
	var d: float = JOY_R * 2.0 + 40.0
	_joy.size = Vector2(d, d)
	_joy.position = Vector2(sr.position.x + (sr.size.x - d) * 0.5, sr.end.y - d - 18.0)
	var rw: float = minf(sr.size.x - 32.0, 360.0)
	_result.size = Vector2(rw, 0.0)
	_result.position = Vector2(sr.position.x + (sr.size.x - rw) * 0.5, sr.position.y + sr.size.y * 0.28)


## Direction demandée : x = braquage (-1 gauche, 1 droite), y = accélérateur (1 avant, -1 recul).
func input_vector() -> Vector2:
	var v: Vector2 = _joy.value if _joy != null else Vector2.ZERO
	var k: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_Q):
		k.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		k.x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z):
		k.y += 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		k.y -= 1.0
	return k if k != Vector2.ZERO else v


func show_status(piste: String, time_left: float, coverage: float, score: int, on_piste: bool) -> void:
	if _title == null:
		return
	_title.text = "DAMEUSE · %s" % piste.to_upper()
	_timer.text = "%d:%02d" % [int(time_left) / 60, int(time_left) % 60]
	_timer.add_theme_color_override("font_color", AltitudeTheme.ALPINE_RED if time_left < 10.0 else AltitudeTheme.INK)
	_cover.value = coverage
	_score.text = "%s pts · %d %%" % [Hud.format_thousands(score), int(round(coverage * 100.0))]
	_hint.text = "Roule sur les bandes bleues" if on_piste else "Reviens sur la piste !"


func show_result(r: Dictionary) -> void:
	_joy.visible = false
	_stop.visible = false
	_plate.visible = false
	for c: Node in _result_box.get_children():
		_result_box.remove_child(c)
		c.queue_free()
	var stars: int = int(r.get("stars", 0))
	_result_box.add_child(make_label("DAMEUSE · %s" % String(r.get("piste_name", "")).to_upper(), "OverLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var titles: Array[String] = ["Un début…", "Bon travail", "Belle piste !", "Velours parfait !"]
	var t: Label = make_label(titles[clampi(stars, 0, 3)], "SheetTitle", HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_font_override("font", AltitudeTheme.display_font())
	_result_box.add_child(t)
	var sr: HBoxContainer = make_stars(stars, 26.0)
	sr.alignment = BoxContainer.ALIGNMENT_CENTER
	# Trois étoiles au plus : on masque les deux dernières de la rangée de cinq.
	for i: int in range(3, sr.get_child_count()):
		(sr.get_child(i) as CanvasItem).visible = false
	_result_box.add_child(sr)
	var w: float = _result.size.x - 40.0
	_result_box.add_child(make_wrapped("%d %% de la piste damée · score %s" % [int(round(float(r.get("coverage", 0.0)) * 100.0)),
		Hud.format_thousands(int(r.get("score", 0)))], "BodyLabel", w, HORIZONTAL_ALIGNMENT_CENTER))
	_result_box.add_child(make_wrapped("Neige : %d → %d/100 (%s)" % [int(r.get("before", 0.0)), int(r.get("after", 0.0)),
		PisteGrooming.label(float(r.get("after", 0.0)))], "StrongLabel", w, HORIZONTAL_ALIGNMENT_CENTER))
	if bool(r.get("record", false)):
		_result_box.add_child(make_label("Nouveau record de damage !", "RewardLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var b: Button = make_button("Retour à la station", "BrassButton")
	b.name = "DriveDone"
	b.pressed.connect(func() -> void: done_pressed.emit())
	_result_box.add_child(b)
	_result.visible = true
	_result.reset_size()
	_place()


## Joystick tactile : on pose le pouce n'importe où dans le cercle, le bouton suit (rayon JOY_R).
class Joystick extends Control:
	var value: Vector2 = Vector2.ZERO
	var _touch: int = -2
	var _knob: Vector2 = Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var t: InputEventScreenTouch = event
			if t.pressed and _touch == -2:
				_touch = t.index
				_move(t.position)
			elif not t.pressed and t.index == _touch:
				_release()
			accept_event()
		elif event is InputEventScreenDrag:
			var d: InputEventScreenDrag = event
			if d.index == _touch:
				_move(d.position)
			accept_event()
		elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if (event as InputEventMouseButton).pressed:
				_touch = -1
				_move((event as InputEventMouseButton).position)
			elif _touch == -1:
				_release()
		elif event is InputEventMouseMotion and _touch == -1:
			_move((event as InputEventMouseMotion).position)

	func _move(p: Vector2) -> void:
		var r: float = DriveHud.JOY_R
		_knob = (p - size * 0.5).limit_length(r)
		value = Vector2(_knob.x / r, -_knob.y / r)
		queue_redraw()

	func _release() -> void:
		_touch = -2
		_knob = Vector2.ZERO
		value = Vector2.ZERO
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = DriveHud.JOY_R
		draw_circle(c + Vector2(0, 3), r + 4.0, Color(0.1, 0.07, 0.04, 0.22))
		draw_circle(c, r + 4.0, Color(AltitudeTheme.CREAM, 0.72))
		draw_arc(c, r + 4.0, 0.0, TAU, 48, AltitudeTheme.BRASS, 2.0, true)
		# Repères : flèches avant / arrière et virages.
		for a: float in [0.0, PI * 0.5, PI, PI * 1.5]:
			var dir: Vector2 = Vector2(sin(a), -cos(a))
			var tip: Vector2 = c + dir * (r - 6.0)
			var side: Vector2 = Vector2(-dir.y, dir.x) * 7.0
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 10.0 + side, tip - dir * 10.0 - side]),
				Color(AltitudeTheme.SLATE_SOFT, 0.7))
		draw_circle(c + _knob + Vector2(0, 2), 30.0, Color(0.1, 0.07, 0.04, 0.25))
		draw_circle(c + _knob, 30.0, AltitudeTheme.ALPINE_RED)
		draw_arc(c + _knob, 30.0, 0.0, TAU, 32, AltitudeTheme.CREAM, 2.5, true)
