class_name CameraRig
extends Node3D
## Caméra « maquette » : orbite autour d'un point cible.
## Tactile : 1 doigt = déplacer, 2 doigts = pincer pour zoomer + tourner. Souris : clic gauche = déplacer,
## clic droit = tourner, molette = zoom. Inertie douce.

@export var distance: float = 520.0
@export var min_distance: float = 60.0
@export var max_distance: float = 1100.0
@export var pitch_deg: float = 38.0
@export var yaw_deg: float = 0.0

var target: Vector3 = Vector3.ZERO
var bounds_min: Vector3 = Vector3(-INF, -INF, -INF)
var bounds_max: Vector3 = Vector3(INF, INF, INF)
var camera: Camera3D
var _velocity: Vector2 = Vector2.ZERO
var _touches: Dictionary = {}
var _pinch_start_dist: float = 0.0
var _pinch_start_angle: float = 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 1.0
	camera.far = 6000.0
	add_child(camera)
	_apply()


func _process(delta: float) -> void:
	if _touches.is_empty() and _velocity.length() > 0.01:
		_pan(_velocity * delta * 60.0)
		_velocity = _velocity.lerp(Vector2.ZERO, clampf(delta * 6.0, 0.0, 1.0))
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		_reset_pinch()
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event
		_touches[d.index] = d.position
		if _touches.size() == 1:
			_pan(d.relative)
			_velocity = d.relative
		elif _touches.size() == 2:
			_pinch()
	elif event is InputEventMouseMotion:
		var m: InputEventMouseMotion = event
		if m.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_pan(m.relative)
			_velocity = m.relative
		elif m.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw_deg -= m.relative.x * 0.3
			pitch_deg = clampf(pitch_deg + m.relative.y * 0.2, 22.0, 70.0)
	elif event is InputEventMouseButton:
		var b: InputEventMouseButton = event
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance * 0.9, min_distance, max_distance)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance * 1.1, min_distance, max_distance)


func _pan(rel: Vector2) -> void:
	var k: float = distance / 900.0
	var right: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(yaw_deg))
	var fwd: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw_deg))
	target += (-right * rel.x + fwd * rel.y) * k
	target = target.clamp(bounds_min, bounds_max)


func _reset_pinch() -> void:
	if _touches.size() == 2:
		var p: Array = _touches.values()
		_pinch_start_dist = (p[0] as Vector2).distance_to(p[1])
		_pinch_start_angle = ((p[1] as Vector2) - (p[0] as Vector2)).angle()


func _pinch() -> void:
	var p: Array = _touches.values()
	var dist: float = (p[0] as Vector2).distance_to(p[1])
	var angle: float = ((p[1] as Vector2) - (p[0] as Vector2)).angle()
	if _pinch_start_dist > 0.0:
		distance = clampf(distance * _pinch_start_dist / dist, min_distance, max_distance)
		yaw_deg += rad_to_deg(angle - _pinch_start_angle)
	_pinch_start_dist = dist
	_pinch_start_angle = angle


func _apply() -> void:
	if camera == null:
		return
	var dir: Vector3 = Vector3(0.0, sin(deg_to_rad(pitch_deg)), cos(deg_to_rad(pitch_deg)))
	dir = dir.rotated(Vector3.UP, deg_to_rad(yaw_deg))
	camera.global_position = target + dir * distance
	camera.look_at(target, Vector3.UP)
