class_name StreetCam
extends Camera3D
## Caméra de la rue témoin. Un doigt : se déplacer ; deux doigts : zoomer, tourner, incliner. Souris : glisser,
## clic droit pour tourner, molette pour zoomer. Mouvements amortis et bornés à la rue.

var target: Vector3 = Vector3(0.4, 3.2, -6.0)
var yaw: float = 9.0
var pitch: float = 13.0
var dist: float = 40.0
var _g_target: Vector3 = target
var _g_yaw: float = yaw
var _g_pitch: float = pitch
var _g_dist: float = dist
var _touch: Dictionary = {}


func _ready() -> void:
	fov = 53.0
	near = 0.3
	far = 5200.0
	_place()


func view(t: Vector3, y: float, p: float, d: float, instant: bool = false) -> void:
	_g_target = t
	_g_yaw = y
	_g_pitch = p
	_g_dist = d
	if instant:
		target = t
		yaw = y
		pitch = p
		dist = d
		_place()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var st: InputEventScreenTouch = e
		if st.pressed:
			_touch[st.index] = st.position
		else:
			_touch.erase(st.index)
	elif e is InputEventScreenDrag:
		var sd: InputEventScreenDrag = e
		if _touch.size() >= 2:
			_two(sd)
		elif _touch.size() == 1:
			_pan(sd.relative)
		_touch[sd.index] = sd.position
	elif e is InputEventMouseMotion and _touch.is_empty():
		var mm: InputEventMouseMotion = e
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_pan(mm.relative)
		elif mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_turn(mm.relative)
	elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		var mb: InputEventMouseButton = e
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(0.92)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.09)


func _two(sd: InputEventScreenDrag) -> void:
	var other: Vector2 = Vector2.ZERO
	for k: Variant in _touch:
		if int(k) != sd.index:
			other = _touch[k]
	var a: Vector2 = _touch[sd.index] - other
	var b: Vector2 = sd.position - other
	if a.length() > 12.0 and b.length() > 12.0:
		_zoom(a.length() / b.length())
		_g_yaw += rad_to_deg(a.angle_to(b))
	_g_pitch = clampf(_g_pitch + sd.relative.y * 0.07, 3.0, 62.0)


func _pan(r: Vector2) -> void:
	var k: float = _g_dist * 0.0021
	var f: Vector3 = Vector3(sin(deg_to_rad(_g_yaw)), 0.0, cos(deg_to_rad(_g_yaw)))
	var s: Vector3 = Vector3(f.z, 0.0, -f.x)
	_g_target -= s * r.x * k + f * r.y * k * 1.5
	_g_target.z = clampf(_g_target.z, -52.0, 20.0)
	var mid: float = StreetView.center(_g_target.z)
	_g_target.x = clampf(_g_target.x, mid - 5.6, mid + 5.6)


func _turn(r: Vector2) -> void:
	_g_yaw -= r.x * 0.3
	_g_pitch = clampf(_g_pitch + r.y * 0.2, 3.0, 62.0)


func _zoom(k: float) -> void:
	_g_dist = clampf(_g_dist * k, 9.0, 78.0)


func _process(delta: float) -> void:
	var k: float = 1.0 - exp(-delta * 9.0)
	_g_yaw = clampf(_g_yaw, -75.0, 75.0)
	target = target.lerp(_g_target, k)
	yaw = lerpf(yaw, _g_yaw, k)
	pitch = lerpf(pitch, _g_pitch, k)
	dist = lerpf(dist, _g_dist, k)
	_place()


func _place() -> void:
	var y: float = deg_to_rad(yaw)
	var p: float = deg_to_rad(pitch)
	var o: Vector3 = Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * dist
	# Jamais dans une maison ni derrière un toit : la caméra recule tant qu'elle reste dans la rue ou bien au-dessus.
	var t: float = 1.0
	if not _free(target + o):
		var lo: float = 0.0
		for i: int in 40:
			if not _free(target + o * (float(i + 1) / 40.0)):
				break
			lo = float(i + 1) / 40.0
		var hi: float = lo + 0.025
		for j: int in 6:
			var m: float = (lo + hi) * 0.5
			if _free(target + o * m):
				lo = m
			else:
				hi = m
		t = maxf(lo, 0.05)
	position = target + o * t
	position.y = maxf(position.y, 1.5)
	look_at(target + Vector3(0.0, dist * t * 0.09, 0.0), Vector3.UP)


func _free(q: Vector3) -> bool:
	return q.y > 24.0 or q.z > 21.0 or absf(q.x - StreetView.center(q.z)) < 6.2
