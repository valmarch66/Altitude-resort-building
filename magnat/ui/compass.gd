class_name Compass
extends Control
## Boussole de la carte : glisser le doigt dessus tourne la vue à 360° et l'incline, la toucher la remet face à la montagne.

signal turned(yaw_delta: float, pitch_delta: float)
signal reset

const DEG_PER_PT: float = 1.1        ## un tour complet en un peu plus de 300 points de glissé
const TILT_PER_PT: float = 0.35
const TAP_SLOP: float = 7.0

var yaw: float = 0.0:
	set(v):
		if absf(wrapf(v - yaw, -180.0, 180.0)) > 0.2:
			yaw = v
			queue_redraw()
var _down: bool = false
var _moved: bool = false
var _from: Vector2 = Vector2.ZERO


func _init() -> void:
	custom_minimum_size = Vector2(56.0, 56.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Glisser pour tourner autour de la station"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb: InputEventMouseButton = event
		if mb.pressed:
			_down = true
			_moved = false
			_from = mb.position
		elif _down:
			_down = false
			if not _moved:
				reset.emit()
		queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion and _down:
		var mm: InputEventMouseMotion = event
		if not _moved and mm.position.distance_to(_from) > TAP_SLOP:
			_moved = true
		if _moved:
			turned.emit(-mm.relative.x * DEG_PER_PT, mm.relative.y * TILT_PER_PT)
		accept_event()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		accept_event()   # le doigt posé ici ne déplace pas la carte en même temps


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5
	draw_circle(c + Vector2(0, 2), r + 1.0, Color(0, 0, 0, 0.18), true, -1.0, true)
	draw_circle(c, r, Color(Kit.NIGHT, 0.95 if _down else 0.86), true, -1.0, true)
	draw_arc(c, r - 0.8, 0.0, TAU, 48, Color(1, 1, 1, 0.20), 1.2, true)
	var a0: float = deg_to_rad(yaw)
	for i: int in 24:
		var a: float = a0 + TAU * float(i) / 24.0 - PI * 0.5
		var d: Vector2 = Vector2(cos(a), sin(a))
		var big: bool = i % 6 == 0
		draw_line(c + d * (r - 4.0), c + d * (r - (9.0 if big else 6.5)), Color(1, 1, 1, 0.75 if big else 0.28), 1.4 if big else 1.0, true)
	# Aiguille : la pointe montre la montagne (nord).
	var n: Vector2 = Vector2(sin(a0), -cos(a0))
	var s: Vector2 = Vector2(-n.y, n.x)
	draw_colored_polygon(PackedVector2Array([c + n * (r * 0.60), c + s * 5.0, c - s * 5.0]), Kit.CORAL)
	draw_colored_polygon(PackedVector2Array([c - n * (r * 0.60), c - s * 5.0, c + s * 5.0]), Color(1, 1, 1, 0.85))
	draw_circle(c, 2.4, Kit.NIGHT, true, -1.0, true)
