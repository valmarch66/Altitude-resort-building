class_name SkiFilm
extends CanvasLayer
## Film du domaine : on monte en télésiège, on survole le sommet, on suit un skieur, puis la vallée se découvre.
## Les plans s'enchaînent tout seuls ; les boutons du bas en gardent un. Le doigt tourne la tête. Ne modifie pas la partie.

signal closed

const SHOTS: Array[Dictionary] = [
	{"id": "lift", "name": "Télésiège", "time": 15.0},
	{"id": "drone", "name": "Drone", "time": 9.0},
	{"id": "chase", "name": "Suivre", "time": 16.0},
	{"id": "side", "name": "Travelling", "time": 9.0},
	{"id": "crane", "name": "Vallée", "time": 11.0},
]

var ski: SkiView
var cam: Camera3D
var shot: int = 0
var hold: bool = false          ## un plan choisi au doigt ne s'enchaîne plus
var _t: float = 0.0
var _ride: float = 0.0
var _loop: Dictionary = {}
var _dir: Vector3 = Vector3.FORWARD
var _pos: Vector3 = Vector3.ZERO
var _aim: Vector3 = Vector3.ZERO
var _hero_at: Vector3 = Vector3.ZERO
var _look: Vector2 = Vector2.ZERO
var _drag: bool = false
var _root: Control
var _bars: Array[ColorRect] = []
var _btns: Array[Button] = []
var _veil: ColorRect
var _bottom: float = 0.0


static func available(v: StationView) -> String:
	if v == null or v.ski == null or v.ski.runs().is_empty() or v.ski.loops().is_empty():
		return "Ouvrez d'abord une remontée et une piste."
	if v.ski.summer >= 0.5:
		return "Les skieurs reviennent avec la neige, en novembre."
	return ""


func setup(v: SkiView, safe_bottom: float, skin: Theme) -> void:
	ski = v
	layer = 5
	_bottom = safe_bottom
	cam = Camera3D.new()
	cam.name = "SkiCam"
	cam.near = 0.25
	cam.far = 4000.0
	ski.add_child(cam)
	cam.make_current()
	ski.skiers.near_real = true
	for lp: Dictionary in ski.loops():
		if _loop.is_empty() or float(lp["up_len"]) > float(_loop["up_len"]):
			_loop = lp
	_root = Control.new()
	_root.theme = skin
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.gui_input.connect(_on_drag)
	add_child(_root)
	_veil = ColorRect.new()
	_veil.color = Color(0.03, 0.05, 0.09, 1.0)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_veil)
	for top: bool in [true, false]:
		var r: ColorRect = ColorRect.new()
		r.color = Color(0.02, 0.03, 0.05)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		_root.add_child(r)
		_bars.append(r)
	var bar: HFlowContainer = HFlowContainer.new()
	bar.alignment = FlowContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 6)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 10.0
	bar.offset_right = -10.0
	bar.offset_top = -112.0 - safe_bottom
	bar.offset_bottom = -10.0 - safe_bottom
	_root.add_child(bar)
	for i: int in SHOTS.size():
		var b: Button = Kit.button(String(SHOTS[i]["name"]), "Seg", func() -> void: pick(i))
		b.toggle_mode = true
		for c: String in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color(0.86, 0.90, 0.96))
		b.custom_minimum_size = Vector2(92, 44)
		bar.add_child(b)
		_btns.append(b)
	var out: Button = Kit.button("Quitter", "Primary", close)
	out.custom_minimum_size = Vector2(110, 44)
	bar.add_child(out)
	play(0)


func pick(i: int) -> void:
	hold = true
	play(i)


func play(i: int) -> void:
	shot = i
	_t = 0.0
	_look = Vector2.ZERO
	_veil.color.a = 1.0
	for q: int in _btns.size():
		_btns[q].set_pressed_no_signal(q == i)
	if String(SHOTS[i]["id"]) == "lift":
		_ride = float(_loop["up_len"]) * 0.10
	var h: SkierField.Skier = ski.skiers.hero()
	if h != null:
		_dir = Vector3(h.fwd.x, 0.0, h.fwd.z).normalized()
	_frame(0.0, true)


func close() -> void:
	ski.skiers.near_real = false
	cam.queue_free()
	closed.emit()
	queue_free()


func _on_drag(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		_drag = (e as InputEventMouseButton).pressed
	elif e is InputEventMouseMotion and _drag:
		_look += (e as InputEventMouseMotion).relative * Vector2(-0.0045, -0.0035)
		_look = _look.clamp(Vector2(-2.6, -0.6), Vector2(2.6, 0.7))


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		close()


func _process(delta: float) -> void:
	step(minf(delta, 0.1))


func step(delta: float) -> void:
	if ski.summer >= 0.5:
		close()
		return
	_t += delta
	if not _drag:
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-delta * 0.9))
	var total: float = float(SHOTS[shot]["time"])
	if hold:
		_veil.color.a = maxf(0.0, 1.0 - _t / 0.5)
	else:
		_veil.color.a = maxf(1.0 - _t / 0.6, clampf(1.0 - (total - _t) / 0.4, 0.0, 1.0))
	if _t >= total and not hold:
		play((shot + 1) % SHOTS.size())
		return
	_frame(delta, false)
	var view: Vector2 = _root.size
	var h: float = clampf(view.y * 0.055, 20.0, 60.0)
	_bars[0].offset_bottom = h
	_bars[1].offset_top = -maxf(h, 120.0 + _bottom)


## Hauteur minimale : l'œil ne passe jamais sous la neige.
func _above(p: Vector3, h: float) -> Vector3:
	return Vector3(p.x, maxf(p.y, ski.ground(p.x, p.z) + h), p.z)


func _frame(delta: float, cut: bool) -> void:
	var hero: SkierField.Skier = ski.skiers.hero()
	if hero == null:
		return
	var pos: Vector3 = _pos
	var aim: Vector3 = _aim
	var fov: float = 58.0
	var rate: float = 6.0
	var flat: Vector3 = Vector3(hero.fwd.x, 0.0, hero.fwd.z).normalized()
	match String(SHOTS[shot]["id"]):
		"lift":
			# Assis entre deux sièges, juste sous le câble : la remontée avance à sa vraie vitesse.
			_ride += delta * float(_loop["speed"])
			if _ride > float(_loop["up_len"]) * 0.93:
				_ride = float(_loop["up_len"]) * 0.10
				cut = true
			var r: Array[Vector3] = ski.loop_at(_loop, _ride)
			var r2: Array[Vector3] = ski.loop_at(_loop, minf(_ride + 34.0, float(_loop["up_len"])))
			var side: Vector3 = Vector3.UP.cross(r[1]).normalized()
			var turn: float = smoothstep(5.5, 9.0, _t) * (1.0 - smoothstep(12.0, 14.5, _t)) if not hold else 0.0
			if String(_loop["car"]) == "cabine":
				# Télécabine : à l'extérieur du câble, pour ne jamais traverser une cabine ni un pylône.
				var other: Array[Vector3] = ski.loop_at(_loop, float(_loop["len"]) - _ride)
				side *= -signf(side.dot(other[0] - r[0])) * 6.5
			pos = r[0] - Vector3.UP * 2.0 + side * 0.4 + Vector3.UP * 0.05 * sin(_t * 2.1)
			var ahead: Vector3 = (r2[0] - Vector3.UP * 5.5 - pos).normalized()
			# On tourne la tête vers les pistes à mi-parcours.
			var to_run: Vector3 = hero.pos - pos
			var sgn: float = signf(side.dot(to_run))
			aim = pos + ahead.rotated(Vector3.UP, sgn * 0.85 * turn) * 30.0 - Vector3.UP * 4.0 * turn
			fov = 64.0
			rate = 14.0
		"drone":
			var top: Vector3 = ski.loop_at(_loop, float(_loop["up_len"]))[0]
			var low: Vector3 = ski.loop_at(_loop, 0.0)[0]
			var away: Vector3 = Vector3(top.x - low.x, 0.0, top.z - low.z).normalized()
			var a: float = lerpf(-0.75, 0.55, _t / 9.0) if not hold else -0.75 + _t * 0.09
			pos = _above(top + away.rotated(Vector3.UP, a) * (34.0 + _t * 1.2) + Vector3.UP * (15.0 + _t * 0.8), 9.0)
			aim = top.lerp(low, 0.28)
			fov = 60.0
		"chase":
			_dir = _dir.slerp(flat, 1.0 - exp(-delta * 1.5)).normalized() if not cut and _dir.dot(flat) > -0.95 else flat
			var back: float = lerpf(8.0, 5.6, smoothstep(0.0, 6.0, _t))
			pos = _above(hero.pos - _dir * back + Vector3.UP * 2.7, 1.5)
			aim = hero.pos + _dir * 3.0 + Vector3.UP * 0.9
			fov = 62.0 + clampf(hero.v - 7.0, 0.0, 6.0)
			rate = 5.0
		"side":
			_dir = _dir.slerp(flat, 1.0 - exp(-delta * 0.9)).normalized() if not cut and _dir.dot(flat) > -0.95 else flat
			var s2: Vector3 = Vector3.UP.cross(_dir).normalized()
			pos = _above(hero.pos + s2 * 6.0 + _dir * lerpf(4.5, 1.0, clampf(_t / 9.0, 0.0, 1.0)) + Vector3.UP * 0.4, 0.75)
			aim = hero.pos + Vector3.UP * 0.95
			fov = 46.0
			rate = 6.0
		"crane":
			var base: Vector3 = ski.loop_at(_loop, 0.0)[0]
			var up: Vector3 = ski.loop_at(_loop, float(_loop["up_len"]))[0]
			var d: Vector3 = Vector3(up.x - base.x, 0.0, up.z - base.z).normalized()
			var u: float = smoothstep(0.0, 11.0, _t)
			pos = _above(base + d * lerpf(46.0, 62.0, u) + d.cross(Vector3.UP) * 16.0 + Vector3.UP * lerpf(-2.0, 34.0, u), 2.2)
			aim = base - d * lerpf(20.0, 120.0, u) - Vector3.UP * lerpf(0.0, 6.0, u)
			fov = 60.0
	# Plans qui accompagnent le skieur : on lisse la position par rapport à lui, il reste dans le cadre.
	var with_hero: bool = String(SHOTS[shot]["id"]) in ["chase", "side"]
	if with_hero and not cut and _hero_at != Vector3.ZERO:
		if _hero_at.distance_to(hero.pos) > 12.0:
			cut = true                       # il est reparti du sommet
			_t = minf(_t, 4.0)
		else:
			_pos += hero.pos - _hero_at
			_aim += hero.pos - _hero_at
	_hero_at = hero.pos if with_hero else Vector3.ZERO
	if cut:
		_pos = pos
		_aim = aim
	else:
		var k: float = 1.0 - exp(-delta * rate)
		_pos = _pos.lerp(pos, k)
		_aim = _aim.lerp(aim, k)
	cam.fov = fov
	var dir: Vector3 = (_aim - _pos).normalized()
	if dir.length_squared() < 0.5:
		return
	var right: Vector3 = dir.cross(Vector3.UP).normalized()
	dir = dir.rotated(right, _look.y).rotated(Vector3.UP, _look.x)
	if with_hero:
		_pos = _above(_pos, 0.7)
	cam.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), _pos)
