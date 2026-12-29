class_name CameraRig
extends Node3D
## Caméra « maquette » : orbite autour d'un point cible posé sur le relief.
## Tactile : 1 doigt = déplacer (inertie douce), 2 doigts = pincer pour zoomer + tourner (lissé),
## double tap = zoom vers le point touché. Souris : clic gauche = déplacer, clic droit = tourner
## (horizontal) / incliner (vertical), molette = zoom vers le curseur, double clic = zoom vers le point.
## L'inclinaison suit le zoom (voir pitch_for_distance) : par défaut loin = plongeant, proche = rasant ;
## une scène peut inverser la courbe (ex. vue panoramique basse au loin). Bornes : PITCH_MIN..PITCH_MAX.
## Les limites (bounds, distance) sont souples : on peut les dépasser un peu au doigt, puis ça revient.
## Réglages « téléphone » : déplacements doux (inertie courte, zoom progressif, transitions lentes).
## Dégagement : la caméra ne rase jamais le relief. On vérifie le sol sous la caméra, le segment
## caméra → cible et le bas du champ de vision ; si besoin, l'inclinaison se relève (vue plus plongeante).
## Portrait : objectif à angle horizontal constant (KEEP_WIDTH) pour ne pas « zoomer » en tenant le téléphone droit.

signal focus_finished
## Tap simple confirmé sur la carte (ni glisser, ni pincement, ni double tap), position écran du viewport.
## Émis peu après le relâcher : on attend juste assez pour savoir si un second tap (double tap = zoom) suit.
signal tapped(screen_pos: Vector2)

const PITCH_NEAR: float = 28.0      ## inclinaison (°) au zoom maximal (proche, rasant)
const PITCH_FAR: float = 55.0       ## inclinaison (°) au zoom minimal (loin, plongeant)
const PITCH_MIN: float = 12.0
const PITCH_MAX: float = 72.0
const PITCH_SAFE_MAX: float = 82.0  ## relèvement maximal pour dégager le relief (au-delà de PITCH_MAX)
const PITCH_BIAS_MIN: float = -16.0
const PITCH_BIAS_MAX: float = 46.0  ## ajustement manuel max (clic droit vertical) autour de la courbe
const ROOF_PITCH_MAX: float = 40.0
const GROUND_CLEARANCE: float = 14.0
## Marge de dégagement proportionnelle à la distance (fraction) : plus on est loin, plus la marge est large.
const CLEARANCE_RATIO: float = 0.12
## Le bas de l'écran ne doit pas toucher le sol à moins de cette fraction de la distance caméra → cible.
const BOTTOM_RAY_RATIO: float = 0.18
## Objectif : angle vertical en paysage, angle horizontal en portrait (KEEP_WIDTH).
const FOV_LANDSCAPE: float = 40.0
const FOV_PORTRAIT_H: float = 34.0
## Zoom molette par cran (< 1 = rapprocher). Pincement 1:1 (exposant 1) : la carte suit les doigts.
const WHEEL_STEP: float = 0.9
const PINCH_GAIN: float = 1.0
## Torsion à deux doigts : seuil (°) avant de tourner, relevé de TWIST_PER_ZOOM ° par unité de
## log(écart) déjà pincée ; au-delà, la carte tourne exactement avec les doigts.
const TWIST_DEADZONE: float = 8.0
const TWIST_PER_ZOOM: float = 22.0
const PINCH_ROTATE_GAIN: float = 1.0
## Double tap : facteur de distance (zoom avant) ; tap à deux doigts : l'inverse (zoom arrière).
const DOUBLE_TAP_ZOOM: float = 0.55
## Lissage pendant que les doigts sont posés (1/s) : quasi direct, la carte ne « flotte » pas.
const TOUCH_SMOOTHING: float = 26.0
## Tolérance d'un tap en points (≈ 1,5 mm) ; au-delà c'est un glisser, jamais une pose.
const TAP_SLOP_PT: float = 10.0
## Vitesse (px/s) au-dessus de laquelle un doigt posé arrête la glissade au lieu de taper.
const STOP_TAP_SPEED: float = 80.0
## Après un cran de molette ou un double tap, l'ancre tient encore ce temps (relèvement anti-relief).
const ANCHOR_HOLD_MS: int = 700
## Vitesse maximale de l'inertie (px/s) et part de la vitesse du doigt conservée au lâcher.
const FLING_MAX: float = 1300.0
const FLING_KEEP: float = 0.7
## Doigt immobile depuis plus longtemps que ça au moment du lâcher : aucune inertie.
const FLING_STILL_MS: int = 120
const TAP_MAX_MOVE: float = 14.0
const TAP_MAX_MS: int = 380  ## large : à faible cadence d'images, un tap rapide peut durer 280 ms
const DOUBLE_TAP_MS: int = 320
## Attente après un tap avant de le confirmer comme simple : si aucun nouvel appui n'a commencé dans ce
## délai, ce ne peut plus être un double tap (le second appui doit aussi se relâcher avant DOUBLE_TAP_MS).
const SINGLE_TAP_CONFIRM_MS: int = DOUBLE_TAP_MS - 90

@export var distance: float = 520.0:
	get:
		return _distance
	set(v):
		_distance = v
		_raw_distance = v
@export var min_distance: float = 60.0
@export var max_distance: float = 1100.0
## Si vrai, pitch_deg est recalculé à partir de la distance (+ biais manuel).
@export var auto_pitch: bool = true
## Courbe zoom → inclinaison : angle au plus près / au plus loin.
@export var pitch_near_deg: float = PITCH_NEAR
@export var pitch_far_deg: float = PITCH_FAR
@export var pitch_deg: float = 38.0
## Inclinaison réellement affichée : pitch_deg, relevée si le relief l'exige (voir view_is_clear).
var view_pitch_deg: float = 38.0
## Format d'écran forcé (largeur / hauteur), pour les tests hors arbre ; 0 = celui du viewport.
var aspect_override: float = 0.0
@export var yaw_deg: float = 0.0:
	get:
		return _yaw
	set(v):
		_yaw = v
		_goal_yaw = v
## Réactivité du lissage (1/s) : plus grand = plus vif.
@export var smoothing: float = 8.0
## Amortissement de l'inertie (1/s) : plus grand = glisse moins longtemps.
@export var inertia_damping: float = 7.5

var target: Vector3 = Vector3.ZERO:
	get:
		return _target
	set(v):
		_target = v
		_raw_target = v
var bounds_min: Vector3 = Vector3(-INF, -INF, -INF)
var bounds_max: Vector3 = Vector3(INF, INF, INF)
var camera: Camera3D

var _distance: float = 520.0
var _raw_distance: float = 520.0      ## distance « voulue », peut dépasser les limites (élastique)
var _yaw: float = 0.0
var _goal_yaw: float = 0.0
var _target: Vector3 = Vector3.ZERO
var _raw_target: Vector3 = Vector3.ZERO  ## cible voulue, peut dépasser les bounds (élastique)
var _pitch_bias: float = 0.0
var _height_sampler: Callable = Callable()
var obstacle_sampler: Callable = Callable()   ## f(x, z) -> hauteur du toit à cet endroit, ou -INF
var _velocity: Vector2 = Vector2.ZERO    ## vitesse de déplacement écran (px/s)
var _touches: Dictionary = {}
var _pinch_start_dist: float = 0.0
var _pinch_start_angle: float = 0.0
var _dragging_mouse: bool = false
var _tap_start_ms: int = 0
var _tap_start_pos: Vector2 = Vector2.ZERO
var _tap_moved: bool = false
var _last_tap_ms: int = -100000
var _last_tap_pos: Vector2 = Vector2.ZERO
var _tween: Tween
var _focus_from_target: Vector3
var _focus_to_target: Vector3
var _focus_from_dist: float
var _focus_to_dist: float
var _pending_tap: bool = false          ## tap simple en attente de confirmation (signal tapped)
var _pending_tap_pos: Vector2 = Vector2.ZERO
var _pending_tap_ms: int = 0
var _press_during_pending: bool = false ## un nouvel appui a commencé pendant l'attente
var _mouse_down_ms: int = 0
var _mouse_down_pos: Vector2 = Vector2.ZERO
var _mouse_moved: bool = false
var _pitch_floor: float = -INF          ## inclinaison minimale imposée par le relief (relâchée lentement)
var _pinch_rot_accum: float = 0.0       ## rotation cumulée du pincement en cours (zone morte)
var _fingers: Dictionary = {}           ## doigts posés (index → vrai), vus dans _input avant toute interface
var _last_finger_up_ms: int = -100000   ## dernier doigt levé (les navigateurs émettent ensuite des clics)
var _last_drag_ms: int = 0              ## dernier mouvement du doigt (pas d'inertie après un arrêt)
var _press_pos: Dictionary = {}         ## position d'appui de chaque doigt (tolérance du tap)
var _multi_ms: int = 0                  ## début du geste à deux doigts (tap à deux doigts = recul)
var _multi_moved: bool = false
var _two_tap_pos: Vector2 = Vector2.ZERO
var _pinch_first_dist: float = 0.0     ## écart des doigts au début du pincement
var _pinch_d0: float = 0.0              ## distance et cap au début du pincement
var _pinch_yaw0: float = 0.0
var _pinch_rotating: bool = false       ## la torsion a dépassé son seuil : la carte tourne
var _pinch_rot_offset: float = 0.0
var _zoom_from_dist: float = 0.0
var _zoom_factor: float = 1.0
var _anchor_world: Variant = null       ## point du sol tenu sous _anchor_screen (voir _set_anchor)
var _anchor_screen: Vector2 = Vector2.ZERO
var _anchor_until_ms: int = -1          ## -1 : tant que les doigts sont posés
## Taille du viewport forcée (tests hors écran) ; zéro = celle du viewport.
var viewport_override: Vector2 = Vector2.ZERO


# --- Logique pure (testée sans écran) -------------------------------------------------------------

## Délai après le dernier doigt levé pendant lequel la souris est encore tenue pour un écho du tactile
## (les navigateurs mobiles envoient mousedown / mouseup / mousemove « de compatibilité » après un tap).
const TOUCH_MOUSE_GRACE_MS: int = 700

## Vrai si un événement souris n'est qu'un écho du tactile et doit être ignoré : souris émulée par Godot
## (device -1), ou toute souris pendant qu'un doigt est posé et juste après (souris « de compatibilité »
## du navigateur). On ne peut pas trier par device : sur l'export web, la souris réelle d'un PC et les
## échos du doigt portent le même device (32) ; seul l'état des doigts les distingue. Sans ce filtre,
## sur l'export web, chaque glisser arrive deux fois (ScreenDrag + MouseMotion) : caméra 2× trop rapide.
static func is_touch_echo(event: InputEvent, fingers_down: int, ms_since_finger_up: int) -> bool:
	if not (event is InputEventMouse):
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return true
	return fingers_down > 0 or ms_since_finger_up < TOUCH_MOUSE_GRACE_MS


## Courbe zoom → inclinaison : loin = plongeant (pitch_far), proche = rasant (pitch_near).
## Interpolation douce (smoothstep) sur une échelle logarithmique de distance (perçue linéaire au pincement).
static func pitch_for_distance(d: float, dmin: float, dmax: float,
		pitch_near: float = PITCH_NEAR, pitch_far: float = PITCH_FAR) -> float:
	if dmax <= dmin:
		return pitch_far
	var t: float = (log(maxf(d, 0.001)) - log(dmin)) / (log(dmax) - log(dmin))
	t = clampf(t, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	return lerpf(pitch_near, pitch_far, t)


## Élastique : identité dans [lo, hi], au-delà le dépassement est compressé et ne dépasse jamais `give`.
static func rubber_band(x: float, lo: float, hi: float, give: float) -> float:
	if give <= 0.0:
		return clampf(x, lo, hi)
	if x < lo:
		var o: float = lo - x
		return lo - give * (1.0 - 1.0 / (1.0 + o / give))
	if x > hi:
		var o2: float = x - hi
		return hi + give * (1.0 - 1.0 / (1.0 + o2 / give))
	return x


## Applique rubber_band sur x et z (y libre : il suit le relief).
static func rubber_band_xz(p: Vector3, bmin: Vector3, bmax: Vector3, give: float) -> Vector3:
	return Vector3(rubber_band(p.x, bmin.x, bmax.x, give), p.y, rubber_band(p.z, bmin.z, bmax.z, give))


static func clamp_xz(p: Vector3, bmin: Vector3, bmax: Vector3) -> Vector3:
	return Vector3(clampf(p.x, bmin.x, bmax.x), p.y, clampf(p.z, bmin.z, bmax.z))


## Intersection d'un rayon avec le plan horizontal y = h. Renvoie null si parallèle ou derrière.
static func ray_plane_y(origin: Vector3, dir: Vector3, h: float) -> Variant:
	if absf(dir.y) < 0.0001:
		return null
	var t: float = (h - origin.y) / dir.y
	if t < 0.0:
		return null
	return origin + dir * t


## Facteur de mouvement exponentiel indépendant du framerate.
static func smooth_factor(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


# --- API publique ---------------------------------------------------------------------------------

## f(x: float, z: float) -> float : hauteur du sol. La cible suit le relief et la caméra reste au-dessus.
func set_height_sampler(f: Callable) -> void:
	_height_sampler = f


## Transition animée vers un point, à une distance donnée.
func focus_on(point: Vector3, dist: float, duration: float = 0.9) -> void:
	_kill_tween()
	_drop_anchor()
	_velocity = Vector2.ZERO
	var goal: Vector3 = clamp_xz(point, bounds_min, bounds_max)
	if _height_sampler.is_valid():
		goal.y = _sample(goal.x, goal.z)  # la cible est toujours posée sur le relief
	var gd: float = clampf(dist, min_distance, max_distance)
	if duration <= 0.0 or not is_inside_tree():
		_raw_target = goal
		_target = goal
		_raw_distance = gd
		_distance = gd
		_apply()
		focus_finished.emit()
		return
	_focus_from_target = _raw_target
	_focus_to_target = goal
	_focus_from_dist = _raw_distance
	_focus_to_dist = gd
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_focus_step, 0.0, 1.0, duration)
	_tween.finished.connect(func() -> void: focus_finished.emit())


## Point du sol sous une position écran (coordonnées du viewport), ou null.
func screen_to_ground(screen_pos: Vector2) -> Variant:
	if camera == null or not camera.is_inside_tree():
		return null
	return ray_to_ground(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))


## Intersection d'un rayon avec le relief : on avance le long du rayon jusqu'à passer sous le sol,
## puis on affine par dichotomie. Sans relief connu, plan horizontal à la hauteur de la cible.
func ray_to_ground(o: Vector3, d: Vector3) -> Variant:
	if not _height_sampler.is_valid():
		return ray_plane_y(o, d, _target.y)
	var step: float = 8.0
	var max_t: float = camera.far if camera != null else 9000.0
	var prev_t: float = 0.0
	var t: float = 0.0
	while t < max_t:
		var p: Vector3 = o + d * t
		if p.y <= _sample(p.x, p.z):
			# Le sol est entre prev_t et t : dichotomie.
			var lo: float = prev_t
			var hi: float = t
			for i: int in 24:
				var mid: float = (lo + hi) * 0.5
				var q: Vector3 = o + d * mid
				if q.y <= _sample(q.x, q.z):
					hi = mid
				else:
					lo = mid
			var hit: Vector3 = o + d * hi
			hit.y = _sample(hit.x, hit.z)
			return hit
		prev_t = t
		# Pas adaptatif : grands pas quand le rayon est haut au-dessus du sol.
		t += maxf(step, (p.y - _sample(p.x, p.z)) * 0.5)
	return null


## Tourne la vue autour de sa cible, sans limite (degrés), et l'incline.
func orbit(yaw_delta: float, pitch_delta: float) -> void:
	_kill_tween()
	_drop_anchor()
	_goal_yaw += yaw_delta
	_pitch_bias = clampf(_pitch_bias + pitch_delta, PITCH_BIAS_MIN, PITCH_BIAS_MAX)


## Remet la vue à plat vers un cap donné, par le plus court chemin.
func reset_orbit(yaw: float) -> void:
	_kill_tween()
	_drop_anchor()
	_goal_yaw = _goal_yaw + wrapf(yaw - _goal_yaw, -180.0, 180.0)
	var tw: Tween = create_tween()
	tw.tween_property(self, "_pitch_bias", 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Clavier (ordinateur) : flèches ou ZQSD / WASD pour avancer, A et E pour tourner, R et F pour incliner, + et - pour zoomer.
func _keys(delta: float) -> void:
	if not is_inside_tree() or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var move: Vector2 = Vector2.ZERO
	var k: Callable = func(code: Key) -> float: return 1.0 if Input.is_physical_key_pressed(code) else 0.0
	move.x = float(k.call(KEY_LEFT)) + float(k.call(KEY_A)) - float(k.call(KEY_RIGHT)) - float(k.call(KEY_D))
	move.y = float(k.call(KEY_UP)) + float(k.call(KEY_W)) - float(k.call(KEY_DOWN)) - float(k.call(KEY_S))
	if move != Vector2.ZERO:
		_kill_tween()
		_drop_anchor()
		_pan(move.normalized() * viewport_size().y * 0.7 * delta)
	var turn: float = float(k.call(KEY_Q)) - float(k.call(KEY_E))
	var tilt: float = float(k.call(KEY_R)) - float(k.call(KEY_F))
	if turn != 0.0 or tilt != 0.0:
		orbit(turn * 80.0 * delta, tilt * 40.0 * delta)
	var zoom: float = float(k.call(KEY_KP_SUBTRACT)) + float(k.call(KEY_PAGEDOWN)) - float(k.call(KEY_KP_ADD)) - float(k.call(KEY_PAGEUP))
	if zoom != 0.0:
		_raw_distance = clampf(_raw_distance * exp(zoom * 1.2 * delta), min_distance, max_distance)


func is_animating() -> bool:
	return _tween != null and _tween.is_running()


# --- Cycle de vie ---------------------------------------------------------------------------------

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = FOV_LANDSCAPE
	camera.near = 2.0
	camera.far = 9000.0
	add_child(camera)
	_update_lens()
	_apply()


func _process(delta: float) -> void:
	_keys(delta)
	_update_pending_tap()
	_update_lens()
	var touching: bool = not _touches.is_empty() or _dragging_mouse
	# Ancre tenue : la carte reste sous le doigt même si l'inclinaison bouge (relief).
	if _anchor_active() and (touching or _anchor_until_ms >= 0):
		_solve_anchor()
	elif _anchor_until_ms >= 0:
		_drop_anchor()
	# Inertie du déplacement au doigt.
	if not touching and not is_animating() and _velocity.length() > 2.0:
		_pan(_velocity * delta)
		_velocity *= exp(-inertia_damping * delta)
	elif not touching:
		_velocity = Vector2.ZERO
	# Retour élastique dans les limites quand on lâche.
	if not touching and not is_animating():
		var back: float = smooth_factor(6.0, delta)
		var c: Vector3 = clamp_xz(_raw_target, bounds_min, bounds_max)
		_raw_target = _raw_target.lerp(c, back)
		_raw_distance = lerpf(_raw_distance, clampf(_raw_distance, min_distance, max_distance), back)
	# La cible suit le relief.
	if _height_sampler.is_valid():
		_raw_target.y = _sample(_raw_target.x, _raw_target.z)
	_raw_target.y = clampf(_raw_target.y, bounds_min.y, bounds_max.y)
	# Lissage des valeurs affichées vers les valeurs voulues.
	var k: float = smooth_factor(TOUCH_SMOOTHING if touching else smoothing, delta)
	var give: float = maxf(40.0, _distance * 0.12)
	var goal_target: Vector3 = rubber_band_xz(_raw_target, bounds_min, bounds_max, give)
	_target = _target.lerp(goal_target, k)
	var dgive: float = (max_distance - min_distance) * 0.08
	_distance = lerpf(_distance, rubber_band(_raw_distance, min_distance, max_distance, dgive), k)
	_yaw = lerpf(_yaw, _goal_yaw, k)
	_apply(delta)


# --- Entrées --------------------------------------------------------------------------------------

## Suivi des doigts posés avant l'interface (un doigt posé sur un bouton compte aussi).
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed:
			_fingers[t.index] = true
		else:
			_fingers.erase(t.index)
			_last_finger_up_ms = Time.get_ticks_msec()
	elif event is InputEventScreenDrag:
		_fingers[(event as InputEventScreenDrag).index] = true


## Vrai si cet événement souris est un écho du tactile (voir is_touch_echo). Utilisé aussi par BuildController.
func ignores_mouse(event: InputEvent) -> bool:
	return is_touch_echo(event, _fingers.size(), Time.get_ticks_msec() - _last_finger_up_ms)


func _unhandled_input(event: InputEvent) -> void:
	# Les échos souris du tactile sont ignorés (le tactile est traité directement).
	if ignores_mouse(event):
		if event is InputEventMouseButton and _dragging_mouse:
			_dragging_mouse = false
		return
	if event is InputEventScreenTouch:
		_on_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_on_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventMagnifyGesture:
		var mg: InputEventMagnifyGesture = event
		_zoom_at(1.0 / maxf(mg.factor, 0.01), mg.position)
	elif event is InputEventPanGesture:
		var pg: InputEventPanGesture = event
		_pan(-pg.delta * 8.0)


func _on_touch(t: InputEventScreenTouch) -> void:
	if t.pressed:
		# Un doigt posé pendant une glissade ou une animation l'arrête : ce n'est pas un tap.
		var was_moving: bool = is_animating() or _velocity.length() > STOP_TAP_SPEED
		_kill_tween()
		if _pending_tap:
			_press_during_pending = true
		if _touches.is_empty():
			_catch_view()
		_touches[t.index] = t.position
		_press_pos[t.index] = t.position
		_velocity = Vector2.ZERO
		if _touches.size() == 1:
			_tap_start_ms = Time.get_ticks_msec()
			_tap_start_pos = t.position
			_tap_moved = was_moving
			_multi_ms = 0
		else:
			_tap_moved = true
			if _touches.size() == 2:
				_multi_ms = Time.get_ticks_msec()
				_multi_moved = false
	else:
		_touches.erase(t.index)
		_press_pos.erase(t.index)
		if _touches.is_empty() and Time.get_ticks_msec() - _last_drag_ms > FLING_STILL_MS:
			_velocity = Vector2.ZERO  # le doigt s'était arrêté avant de se lever : pas d'élan
		if _touches.size() == 1:
			_velocity = Vector2.ZERO  # fin de pincement : pas d'inertie parasite
			_two_tap_pos = (_touches.values()[0] as Vector2 + t.position) * 0.5
		if _touches.is_empty():
			if _multi_ms > 0:
				# Tap à deux doigts (posés et levés vite, sans bouger) : on recule d'un cran.
				if not _multi_moved and Time.get_ticks_msec() - _multi_ms <= TAP_MAX_MS:
					_animated_zoom(1.0 / DOUBLE_TAP_ZOOM, _two_tap_pos)
				_multi_ms = 0
				_flush_pending_tap()
			else:
				_register_tap(t.position)
	_reset_pinch()


func _on_drag(d: InputEventScreenDrag) -> void:
	var prev: Vector2 = _touches.get(d.index, d.position - d.relative)
	_touches[d.index] = d.position
	if d.position.distance_to(_press_pos.get(d.index, _tap_start_pos)) > _tap_slop():
		_tap_moved = true
		_multi_moved = true
	if _touches.size() == 1:
		_last_drag_ms = Time.get_ticks_msec()
		_anchor_screen = d.position
		if not _solve_anchor():
			_pan(d.position - prev)  # doigt dans le ciel : déplacement approché
		_track_velocity(d.relative, d.velocity)
	elif _touches.size() == 2:
		_pinch()


## Tolérance d'un tap (px du viewport) : TAP_SLOP_PT points, quelle que soit la densité de l'écran.
func _tap_slop() -> float:
	if not is_inside_tree():
		return TAP_MAX_MOVE
	return maxf(TAP_MAX_MOVE, TAP_SLOP_PT * 1.0)


## Un geste commence : la vue s'arrête là où elle est affichée (on « attrape » la carte en mouvement).
func _catch_view() -> void:
	if not _in_bounds(_raw_target) or _raw_distance < min_distance or _raw_distance > max_distance:
		return
	_raw_target = _target
	_raw_distance = _distance
	_goal_yaw = _yaw


func _in_bounds(p: Vector3) -> bool:
	return p.x >= bounds_min.x and p.x <= bounds_max.x and p.z >= bounds_min.z and p.z <= bounds_max.z


func _on_mouse_button(b: InputEventMouseButton) -> void:
	match b.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if b.pressed and not _over_ui():
				_zoom_at(pow(WHEEL_STEP, maxf(b.factor, 0.2) if b.factor > 0.0 else 1.0), b.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed and not _over_ui():
				_zoom_at(pow(1.0 / WHEEL_STEP, maxf(b.factor, 0.2) if b.factor > 0.0 else 1.0), b.position)
		MOUSE_BUTTON_LEFT:
			if b.pressed:
				var was_moving: bool = is_animating() or _velocity.length() > STOP_TAP_SPEED
				_kill_tween()
				_catch_view()
				_dragging_mouse = true
				_velocity = Vector2.ZERO
				_mouse_down_ms = Time.get_ticks_msec()
				_mouse_down_pos = b.position
				_mouse_moved = was_moving
				if b.double_click:
					_pending_tap = false  # le premier clic faisait partie d'un double clic
					_mouse_moved = true
					_double_tap(b.position)
				elif _pending_tap:
					_press_during_pending = true
			else:
				_dragging_mouse = false
				_drop_anchor()
				if not _mouse_moved and Time.get_ticks_msec() - _mouse_down_ms <= TAP_MAX_MS:
					_queue_single_tap(b.position)
				elif not b.double_click:
					_flush_pending_tap()
		MOUSE_BUTTON_RIGHT:
			if b.pressed:
				_kill_tween()


func _on_mouse_motion(m: InputEventMouseMotion) -> void:
	if m.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if m.position.distance_to(_mouse_down_pos) > TAP_MAX_MOVE:
			_mouse_moved = true
		if _anchor_world == null or _anchor_until_ms >= 0:
			_set_anchor(m.position - m.relative)
		_anchor_screen = m.position
		if not _solve_anchor():
			_pan(m.relative)
		_track_velocity(m.relative, m.velocity)
	elif m.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_goal_yaw -= m.relative.x * 0.3
		_pitch_bias = clampf(_pitch_bias + m.relative.y * 0.15, PITCH_BIAS_MIN, PITCH_BIAS_MAX)


func _track_velocity(rel: Vector2, vel: Vector2) -> void:
	# Vitesse fournie par Godot (px/s), lissée et bornée pour une inertie douce, jamais brutale.
	var v: Vector2 = (vel if vel.length() > 0.0 else rel * 60.0) * FLING_KEEP
	_velocity = _velocity.lerp(v, 0.35).limit_length(FLING_MAX)


func _register_tap(pos: Vector2) -> void:
	var now: int = Time.get_ticks_msec()
	if _tap_moved or now - _tap_start_ms > TAP_MAX_MS:
		_flush_pending_tap()  # le geste suivant était un glisser : le tap précédent était bien simple
		return
	if now - _last_tap_ms < DOUBLE_TAP_MS and pos.distance_to(_last_tap_pos) < 60.0:
		_last_tap_ms = -100000
		_pending_tap = false  # double tap : le premier tap n'est pas un tap simple
		_double_tap(pos)
	else:
		_last_tap_ms = now
		_last_tap_pos = pos
		_queue_single_tap(pos)


## Met un tap en attente ; s'il y en avait déjà un (second tap trop loin ou trop tard), il est confirmé.
func _queue_single_tap(pos: Vector2) -> void:
	if _pending_tap:
		tapped.emit(_pending_tap_pos)
	_pending_tap = true
	_pending_tap_pos = pos
	_pending_tap_ms = Time.get_ticks_msec()
	_press_during_pending = false


func _flush_pending_tap() -> void:
	if _pending_tap:
		_pending_tap = false
		tapped.emit(_pending_tap_pos)


## Confirme le tap en attente dès qu'un double tap n'est plus possible.
func _update_pending_tap() -> void:
	if not _pending_tap or _press_during_pending:
		return
	if Time.get_ticks_msec() - _pending_tap_ms >= SINGLE_TAP_CONFIRM_MS:
		_pending_tap = false
		tapped.emit(_pending_tap_pos)


## Double tap : zoom avant animé, le point touché reste sous le doigt.
func _double_tap(pos: Vector2) -> void:
	_animated_zoom(DOUBLE_TAP_ZOOM, pos)


# --- Mouvements -----------------------------------------------------------------------------------

## Mètres monde par pixel écran au niveau de la cible.
func _world_per_pixel() -> float:
	return 2.0 * _distance * tan(deg_to_rad(vertical_fov()) * 0.5) / maxf(viewport_size().y, 1.0)


## Déplacement approché (inertie, gestes du pavé tactile) : pixels écran → mètres au sol.
func _pan(rel: Vector2) -> void:
	var k: float = _world_per_pixel()
	var yaw: float = deg_to_rad(_goal_yaw)
	var right: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var fwd: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, yaw)
	# Un glissement vertical couvre plus de sol quand la vue est rasante.
	var vk: float = k / maxf(sin(deg_to_rad(view_pitch_deg)), 0.5)
	_shift_target(-right * rel.x * k + fwd * rel.y * vk)


## Déplace la cible voulue, avec résistance quand on dépasse déjà les limites (sensation d'élastique).
func _shift_target(move: Vector3) -> void:
	move.x *= _resistance(_raw_target.x, bounds_min.x, bounds_max.x, move.x)
	move.z *= _resistance(_raw_target.z, bounds_min.z, bounds_max.z, move.z)
	var give: float = maxf(40.0, _raw_distance * 0.12) * 2.0
	_raw_target.x = clampf(_raw_target.x + move.x, bounds_min.x - give, bounds_max.x + give)
	_raw_target.z = clampf(_raw_target.z + move.z, bounds_min.z - give, bounds_max.z + give)
	if _height_sampler.is_valid():
		_raw_target.y = _sample(_raw_target.x, _raw_target.z)


func _resistance(v: float, lo: float, hi: float, dir: float) -> float:
	var give: float = maxf(40.0, _distance * 0.12)
	var over: float = 0.0
	if v < lo and dir < 0.0:
		over = lo - v
	elif v > hi and dir > 0.0:
		over = v - hi
	return 1.0 / (1.0 + over / give)


## Ancrage (manipulation directe) : un point du sol, saisi sous le doigt, le curseur ou le milieu des
## doigts, doit rester sous `_anchor_screen`. On résout la cible de la vue « voulue » (non lissée) pour
## que ce point y soit exactement, à chaque mouvement et à chaque image tant que l'ancre tient : le
## relief, l'inclinaison qui suit le zoom et le relèvement anti-relief ne font donc pas glisser la carte.
## Formulation absolue (depuis le début du geste) : aucune erreur ne s'accumule.
func _set_anchor(screen_pos: Vector2, hold_ms: int = -1) -> void:
	_anchor_world = _raw_ground(screen_pos)
	_anchor_screen = screen_pos
	_anchor_until_ms = -1 if hold_ms < 0 else Time.get_ticks_msec() + hold_ms


func _drop_anchor() -> void:
	_anchor_world = null


func _anchor_active() -> bool:
	if _anchor_world == null:
		return false
	return _anchor_until_ms < 0 or Time.get_ticks_msec() <= _anchor_until_ms


## Place la cible pour que le point ancré soit sous `_anchor_screen` (quelques itérations : la cible
## suit le relief, ce qui décale un peu la vue à chaque pas). Renvoie faux sans ancre utilisable.
func _solve_anchor() -> bool:
	if _anchor_world == null:
		return false
	var p: Vector3 = _anchor_world
	for i: int in 6:
		var hit: Variant = _raw_ground(_anchor_screen)
		if hit == null:
			return i > 0
		var q: Vector3 = hit
		var move: Vector3 = Vector3(p.x - q.x, 0.0, p.z - q.z)
		if move.length() < 0.01:
			break
		# Point visé près de l'horizon : un tout petit geste vaudrait des kilomètres ; on borne.
		_shift_target(move.limit_length(_raw_distance * 1.5))
	return true


## Zoom multiplicatif ancré sur un point écran (molette, pavé tactile) : le point sous le curseur
## reste en place. Les crans successifs au même endroit gardent la même ancre (aucune dérive).
func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	_kill_tween()
	if not _anchor_active() or _anchor_until_ms < 0 or _anchor_screen.distance_to(screen_pos) > 2.0:
		_set_anchor(screen_pos, ANCHOR_HOLD_MS)
	else:
		_anchor_until_ms = Time.get_ticks_msec() + ANCHOR_HOLD_MS
	_raw_distance = clampf(_raw_distance * factor, min_distance * 0.85, max_distance * 1.12)
	_solve_anchor()


## Zoom animé (double tap) : distance interpolée en log, le point touché reste sous le doigt.
func _animated_zoom(factor: float, screen_pos: Vector2) -> void:
	_kill_tween()
	_velocity = Vector2.ZERO
	var goal: float = clampf(_raw_distance * factor, min_distance, max_distance)
	if absf(goal - _raw_distance) < 0.5:
		return
	_set_anchor(screen_pos, ANCHOR_HOLD_MS + 450)
	_zoom_from_dist = _raw_distance
	_zoom_factor = goal / _raw_distance
	if not is_inside_tree():
		_zoom_step(1.0)
		return
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_zoom_step, 0.0, 1.0, 0.45)


func _zoom_step(t: float) -> void:
	_raw_distance = _zoom_from_dist * pow(_zoom_factor, t)
	if not _solve_anchor():
		_drop_anchor()


## Vrai si le pointeur survole un élément d'interface (la molette ne doit alors pas zoomer la carte).
func _over_ui() -> bool:
	if not is_inside_tree():
		return false
	return get_viewport().gui_get_hovered_control() != null


## Les doigts posés changent : nouveau départ du geste (ancre sous le doigt seul ou le milieu des deux).
func _reset_pinch() -> void:
	_pinch_rot_accum = 0.0
	_pinch_rotating = false
	_drop_anchor()
	if _touches.size() == 1:
		_set_anchor(_touches.values()[0])
	elif _touches.size() == 2:
		var p: Array = _touches.values()
		_pinch_start_dist = (p[0] as Vector2).distance_to(p[1])
		_pinch_first_dist = _pinch_start_dist
		_pinch_start_angle = ((p[1] as Vector2) - (p[0] as Vector2)).angle()
		_pinch_d0 = _raw_distance
		_pinch_yaw0 = _goal_yaw
		_set_anchor(((p[0] as Vector2) + (p[1] as Vector2)) * 0.5)


## Seuil de rotation (°) : TWIST_DEADZONE, relevé quand on pince franchement (zoom et rotation ne se
## battent pas : un pincement qui tremble ne tourne pas, une vraie torsion tourne).
static func twist_threshold(scale_log: float) -> float:
	return TWIST_DEADZONE + TWIST_PER_ZOOM * absf(scale_log)


## Deux doigts : zoom (rapport des écarts, échelle log), rotation (angle) et déplacement (milieu),
## ancrés sur le milieu des doigts : la carte suit les doigts comme une feuille posée sur la table.
func _pinch() -> void:
	var p: Array = _touches.values()
	var a: Vector2 = p[0]
	var b: Vector2 = p[1]
	var dist: float = a.distance_to(b)
	var angle: float = (b - a).angle()
	if _pinch_first_dist > 1.0 and dist > 1.0:
		var scale_log: float = log(dist / _pinch_first_dist)
		_pinch_rot_accum += rad_to_deg(wrapf(angle - _pinch_start_angle, -PI, PI))
		if not _pinch_rotating and absf(_pinch_rot_accum) > twist_threshold(scale_log):
			_pinch_rotating = true
			_pinch_rot_offset = signf(_pinch_rot_accum) * twist_threshold(scale_log)  # pas de saut au déclic
		var rot: float = (_pinch_rot_accum - _pinch_rot_offset) if _pinch_rotating else 0.0
		_raw_distance = clampf(_pinch_d0 * pow(_pinch_first_dist / dist, PINCH_GAIN), min_distance * 0.85, max_distance * 1.12)
		_goal_yaw = _pinch_yaw0 + rot * PINCH_ROTATE_GAIN
		_anchor_screen = (a + b) * 0.5
		_solve_anchor()
	_pinch_start_dist = dist
	_pinch_start_angle = angle


func _focus_step(t: float) -> void:
	_raw_target = _focus_from_target.lerp(_focus_to_target, t)
	# Interpolation logarithmique de la distance : le zoom paraît régulier.
	_raw_distance = exp(lerpf(log(_focus_from_dist), log(_focus_to_dist), t))


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
		focus_finished.emit()  # un focus interrompu se termine aussi (les écouteurs ne restent pas en attente)
	_tween = null


## Angle vertical effectif de l'objectif (°), selon le mode KEEP_WIDTH/KEEP_HEIGHT et le format d'écran.
func vertical_fov() -> float:
	var fov: float = camera.fov if camera != null else FOV_LANDSCAPE
	if camera == null or camera.keep_aspect == Camera3D.KEEP_HEIGHT:
		return fov
	var aspect: float = _aspect()
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) / maxf(aspect, 0.1)))


## Format de l'écran (largeur / hauteur) ; 16/9 hors arbre.
func _aspect() -> float:
	if aspect_override > 0.0:
		return aspect_override
	var r: Vector2 = viewport_size()
	return r.x / maxf(r.y, 1.0)


## Taille du viewport en px (1600×900 hors arbre, sauf viewport_override).
func viewport_size() -> Vector2:
	if viewport_override != Vector2.ZERO:
		return viewport_override
	if not is_inside_tree():
		return Vector2(1600.0, 900.0)
	return get_viewport().get_visible_rect().size


## Repère d'une vue orbitale (cible, distance, cap, inclinaison).
static func orbit_transform(tgt: Vector3, dist: float, yaw: float, pitch: float) -> Transform3D:
	var pr: float = deg_to_rad(pitch)
	var pos: Vector3 = tgt + Vector3(0.0, sin(pr), cos(pr)).rotated(Vector3.UP, deg_to_rad(yaw)) * dist
	return Transform3D(Basis.looking_at(tgt - pos, Vector3.UP), pos)


## Inclinaison de la vue voulue (non lissée), relèvement du relief compris.
func _raw_pitch() -> float:
	var base: float = pitch_deg
	if auto_pitch:
		base = clampf(pitch_for_distance(_raw_distance, min_distance, max_distance, pitch_near_deg, pitch_far_deg) + _pitch_bias, PITCH_MIN, PITCH_MAX)
	return maxf(base, _pitch_floor) if _height_sampler.is_valid() else base


## Vue voulue (vers laquelle l'affichage converge).
func raw_view() -> Transform3D:
	return orbit_transform(_raw_target, _raw_distance, _goal_yaw, _raw_pitch())


## Vue affichée (celle de la caméra).
func shown_view() -> Transform3D:
	return orbit_transform(_target, _distance, _yaw, view_pitch_deg)


## Direction du rayon sous un point écran pour une vue donnée (même optique que la Camera3D).
func ray_dir(xf: Transform3D, screen_pos: Vector2) -> Vector3:
	var size: Vector2 = viewport_size()
	var tv: float = tan(deg_to_rad(vertical_fov()) * 0.5)
	var x: float = (2.0 * screen_pos.x / size.x - 1.0) * tv * _aspect()
	var y: float = (1.0 - 2.0 * screen_pos.y / size.y) * tv
	return (xf.basis * Vector3(x, y, -1.0)).normalized()


## Point écran d'un point monde pour une vue donnée (INF si derrière).
func project(xf: Transform3D, world: Vector3) -> Vector2:
	var l: Vector3 = xf.affine_inverse() * world
	if l.z >= -0.001:
		return Vector2(INF, INF)
	var size: Vector2 = viewport_size()
	var tv: float = tan(deg_to_rad(vertical_fov()) * 0.5)
	return Vector2((l.x / -l.z / (tv * _aspect()) + 1.0) * 0.5 * size.x, (1.0 - l.y / -l.z / tv) * 0.5 * size.y)


## Point du sol sous un point écran, dans la vue voulue (ancre des gestes), ou null.
func _raw_ground(screen_pos: Vector2) -> Variant:
	var xf: Transform3D = raw_view()
	var hit: Variant = ray_to_ground(xf.origin, ray_dir(xf, screen_pos))
	if hit == null or (hit as Vector3).distance_to(xf.origin) > _raw_distance * 6.0:
		return null  # trop près de l'horizon : ancre instable
	return hit


## Portrait : angle horizontal constant ; paysage : angle vertical constant.
func _update_lens() -> void:
	if camera == null:
		return
	if _aspect() < 1.0:
		camera.keep_aspect = Camera3D.KEEP_WIDTH
		camera.fov = FOV_PORTRAIT_H
	else:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.fov = FOV_LANDSCAPE


## Marge de dégagement voulue au-dessus du relief, en mètres, pour une distance donnée.
static func clearance_for(dist: float) -> float:
	return maxf(GROUND_CLEARANCE, dist * CLEARANCE_RATIO)


## Position de la caméra pour une inclinaison donnée (sans correction).
func _cam_pos(pitch: float) -> Vector3:
	var pr: float = deg_to_rad(pitch)
	var dir: Vector3 = Vector3(0.0, sin(pr), cos(pr)).rotated(Vector3.UP, deg_to_rad(_yaw))
	return _target + dir * _distance


## Vrai si la vue est dégagée depuis pos : sol sous la caméra, segment caméra → cible, bas de l'écran.
func view_is_clear(pos: Vector3) -> bool:
	if not _height_sampler.is_valid():
		return true
	var margin: float = clearance_for(_distance)
	if pos.y < _sample(pos.x, pos.z) + margin:
		return false
	# Segment : marge nulle près de la cible, pleine près de la caméra.
	for i: int in range(1, 16):
		var t: float = float(i) / 16.0
		var p: Vector3 = _target.lerp(pos, t)
		if p.y < _sample(p.x, p.z) + margin * t:
			return false
	# Bas de l'écran (centre et coins) : le sol ne doit pas surgir juste devant l'objectif.
	var fwd: Vector3 = (_target - pos).normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.5:
		return true
	var up: Vector3 = right.cross(fwd).normalized()
	var half_v: float = tan(deg_to_rad(vertical_fov()) * 0.5)
	var half_h: float = half_v * _aspect()
	var reach: float = _distance * BOTTOM_RAY_RATIO
	for sx: float in [0.0, -0.9, 0.9]:
		var d: Vector3 = (fwd - up * half_v + right * half_h * sx).normalized()
		for j: int in range(1, 9):
			var q: Vector3 = pos + d * (reach * float(j) / 8.0)
			if q.y < _sample(q.x, q.z) + margin * 0.35:
				return false
	return true


## Plus petite inclinaison ≥ base qui dégage la vue (dichotomie), bornée à PITCH_SAFE_MAX.
func _clear_pitch(base: float) -> float:
	if view_is_clear(_cam_pos(base)):
		return base
	var hi: float = PITCH_SAFE_MAX
	if not view_is_clear(_cam_pos(hi)):
		return hi
	var lo: float = base
	for i: int in 7:
		var mid: float = (lo + hi) * 0.5
		if view_is_clear(_cam_pos(mid)):
			hi = mid
		else:
			lo = mid
	return hi


## Toits : la caméra passe au-dessus des maisons au lieu d'y entrer, quel que soit le cap. On s'en tient à
## ROOF_PITCH_MAX pour garder une vue de rue, puis _apply la soulève juste assez.
func _clear_roofs(base: float) -> float:
	if not obstacle_sampler.is_valid():
		return base
	var p: float = base
	while p < ROOF_PITCH_MAX:
		var pos: Vector3 = _cam_pos(p)
		var ok: bool = true
		for i: int in range(11, 17):
			var o: Vector3 = _target.lerp(pos, float(i) / 16.0)
			if o.y < float(obstacle_sampler.call(o.x, o.z)) + 1.5:
				ok = false
				break
		if ok:
			return p
		p += 3.0
	return maxf(base, ROOF_PITCH_MAX)


func _sample(x: float, z: float) -> float:
	return float(_height_sampler.call(x, z))


## delta < 0 : application immédiate (pas de relâchement progressif du relèvement).
func _apply(delta: float = -1.0) -> void:
	if auto_pitch:
		pitch_deg = clampf(pitch_for_distance(_distance, min_distance, max_distance, pitch_near_deg, pitch_far_deg) + _pitch_bias, PITCH_MIN, PITCH_MAX)
	if camera == null:
		return
	var base: float = pitch_deg
	view_pitch_deg = base
	if _height_sampler.is_valid():
		# Le relèvement s'applique tout de suite, mais se relâche doucement (pas de va-et-vient).
		var need: float = _clear_roofs(_clear_pitch(base))
		if delta < 0.0 or need >= _pitch_floor:
			_pitch_floor = need
		elif not _touches.is_empty():
			pass  # doigts posés : pas de relâchement (la carte ne bascule pas sous les doigts)
		else:
			_pitch_floor = lerpf(_pitch_floor, need, smooth_factor(1.5, delta))
		view_pitch_deg = maxf(base, _pitch_floor)
	var pos: Vector3 = _cam_pos(view_pitch_deg)
	# Filet de sécurité : jamais sous le relief, même au relèvement maximal.
	if _height_sampler.is_valid():
		pos.y = maxf(pos.y, _sample(pos.x, pos.z) + GROUND_CLEARANCE)
	var xf: Transform3D = Transform3D(Basis.IDENTITY, pos)
	if not pos.is_equal_approx(_target):
		xf.basis = Basis.looking_at(_target - pos, Vector3.UP)
	# Le rig est censé rester à l'origine ; hors arbre (tests), on écrit la transformation locale.
	if camera.is_inside_tree():
		camera.global_transform = xf
	else:
		camera.transform = xf
