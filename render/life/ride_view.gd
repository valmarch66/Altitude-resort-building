class_name RideView
extends Node3D
## Caméra embarquée « Monte avec tes clients » (étape 11, lot R) : depuis la fiche d'une remontée
## aérienne (télésiège, télécabine, téléphérique), la caméra prend place sur un siège ou dans une cabine
## et suit la ligne montante de LiftView jusqu'à la gare amont. Regard de côté, un peu vers l'aval et vers le bas
## (vers la station) : les pylônes défilent, la station et les pistes sont en dessous ; sur un télésiège, un
## skieur voisin est assis à côté. Toucher l'écran ou « Retour » ramène à la caméra normale.
## Rendu seul : lit la simulation et les vues, n'écrit jamais la simulation. L'interface du jeu est
## masquée pendant la montée (seul Retour reste), puis rétablie à l'identique.

signal ride_started(lift_id: int)
signal ride_finished

const FOV: float = 68.0
const MAX_RIDE_S: float = 55.0        ## durée réelle maximale d'une montée (accélérée au besoin)
const LOOK_YAW: float = 1.4           ## regard de côté, un peu vers l'aval (rad depuis l'avant)
const LOOK_PITCH: float = -0.48        ## et vers le bas (rad)
## Télésiège : vue « par-dessus l'épaule », juste derrière et au-dessus du siège, regard vers l'amont
## (câble, pylônes, sommet) et un peu vers le bas pour voir pistes et station défiler.
const CHAIR_YAW: float = 0.22
const CHAIR_PITCH: float = -0.14
const SEATED_JACKETS: Array[Color] = [Color(0.16, 0.36, 0.62), Color(0.86, 0.62, 0.16), Color(0.22, 0.48, 0.36),
	Color(0.48, 0.24, 0.52), Color(0.12, 0.14, 0.18)]

var sim: ResortSim
var rig: CameraRig
## Nœuds 3D d'aide à la lecture (lignes et étiquettes du domaine) masqués pendant la montée.
var hide_nodes: Array[Node3D] = []
var _hidden3d: Array[Node3D] = []
var _cam: Camera3D
var _carrier: Node3D
var _lv: LiftView
var _lift: Lift
var _s: float = 0.0
var _s_end: float = 0.0
var _last_phase: float = 0.0
var _own_speed: float = 0.0            ## téléphérique : avance propre (m/s), les cabines réelles sont masquées
var _ride_scale: float = 1.0
var _base_scale: float = 1.0
var _t: float = 0.0
var _eye: Vector3 = Vector3.ZERO
var _look: Quaternion = Quaternion.IDENTITY
var _hidden: Array[CanvasLayer] = []
var _saved_target: Vector3 = Vector3.ZERO
var _saved_distance: float = 0.0
var _ui: CanvasLayer
var _ui_root: Control
var _caption: Label
var _back: Button
var _fade: ColorRect


func setup(p_sim: ResortSim, p_rig: CameraRig) -> void:
	sim = p_sim
	rig = p_rig
	_cam = Camera3D.new()
	_cam.name = "RideCamera"
	_cam.fov = FOV
	_cam.near = 0.05
	_cam.far = 6000.0
	add_child(_cam)
	_build_ui()
	set_process(false)


func is_riding() -> bool:
	return _lift != null


## Vrai si la remontée se prête à la caméra embarquée (agrès suspendus au câble).
static func can_ride(kind: int) -> bool:
	return kind == Lift.Kind.CHAIR or kind == Lift.Kind.GONDOLA or kind == Lift.Kind.CABLE_CAR


## Lance la montée sur la remontée `lift_id`. Faux si impossible (remontée absente, au sol ou sans vue).
func start(lift_id: int) -> bool:
	if is_riding() or sim == null:
		return false
	var lift: Lift = sim.ski_area.get_lift(lift_id)
	if lift == null or not can_ride(lift.kind):
		return false
	var lv: LiftView = _find_view(lift_id)
	if lv == null:
		return false
	var span: Vector2 = lv.ride_span()
	if span.y - span.x < 10.0:
		return false
	_lift = lift
	_lv = lv
	_t = 0.0
	var up_len: float = span.y - span.x
	_s_end = span.y - 3.0
	# Vitesse : celle du câble, accélérée pour que la montée tienne en moins d'une minute.
	_base_scale = lv.time_scale
	_ride_scale = maxf(1.0, up_len / (maxf(lift.speed(), 0.5) * MAX_RIDE_S))
	if lift.kind == Lift.Kind.CABLE_CAR:
		_own_speed = lift.speed() * _ride_scale
		_s = span.x + 2.0
		lv.set_carriers_visible(false)
	else:
		_own_speed = 0.0
		lv.time_scale = _ride_scale
		# Place libre entre deux agrès réels (aucun siège ne traverse le nôtre : même vitesse).
		var sp: float = maxf(lv.ride_spacing(), 1.0)
		var slot: float = fposmod(lv.ride_phase() - span.x, sp)
		_s = span.x + 20.0 + slot + sp * 0.5
		if _s > span.x + 20.0 + sp:
			_s -= sp
	_last_phase = lv.ride_phase()
	_carrier = _build_carrier(lift)
	add_child(_carrier)
	# La caméra du jeu se rapproche (détail des agrès et du câble), et reviendra où elle était.
	_saved_target = rig.target
	_saved_distance = rig.distance
	rig.focus_on((lift.bottom + lift.top) * 0.5, minf(rig.distance, 420.0), 0.0)
	_place(0.0, true)
	_cam.make_current()
	_hide_ui()
	_caption.text = "%s · touchez l'écran pour revenir" % lift.name
	_ui.visible = true
	_fade.color.a = 1.0
	set_process(true)
	ride_started.emit(lift_id)
	return true


## Fin de la montée : caméra et interface du jeu rétablies.
func stop() -> void:
	if not is_riding():
		return
	if is_instance_valid(_lv):
		if _own_speed > 0.0:
			_lv.set_carriers_visible(true)
		elif is_equal_approx(_lv.time_scale, _ride_scale):
			_lv.time_scale = _base_scale
	_lift = null
	_lv = null
	if _carrier != null:
		_carrier.queue_free()
		_carrier = null
	set_process(false)
	_ui.visible = false
	for l: CanvasLayer in _hidden:
		if is_instance_valid(l):
			l.visible = true
	_hidden.clear()
	for n3: Node3D in _hidden3d:
		if is_instance_valid(n3):
			n3.visible = true
	_hidden3d.clear()
	rig.camera.make_current()
	rig.focus_on(_saved_target, _saved_distance, 0.5)
	ride_finished.emit()


func _process(delta: float) -> void:
	if not is_instance_valid(_lv) or sim.ski_area.get_lift(_lift.id) == null:
		stop()
		return
	_t += delta
	if _own_speed > 0.0:
		_s += _own_speed * delta
	else:
		var ph: float = _lv.ride_phase()
		var d: float = ph - _last_phase
		_last_phase = ph
		if d >= 0.0 and d < 200.0:
			_s += d
	_fade.color.a = maxf(0.0, _fade.color.a - delta * 2.2)
	if _s >= _s_end:
		stop()
		return
	_place(delta, false)


## Pose de l'agrès et de la caméra : balancement doux du siège sous le câble, regard lissé.
func _place(delta: float, snap: bool) -> void:
	var f: Transform3D = _lv.ride_frame(_s)
	# Balancement : pendule autour de la pince (avant-arrière et latéral), plus marqué près des pylônes.
	var bump: float = 0.0
	for p: Vector3 in _lift.pylons:
		var dxz: float = Vector2(p.x - f.origin.x, p.z - f.origin.z).length()
		bump = maxf(bump, exp(-dxz * dxz / 60.0))
	var swing: Basis = Basis(Vector3.RIGHT, sin(_t * 1.25) * 0.018 + bump * 0.05 * sin(_t * 3.1)) \
			* Basis(Vector3.BACK, sin(_t * 0.83 + 1.0) * 0.012)
	var cf: Transform3D = Transform3D(f.basis * swing, f.origin)
	_carrier.global_transform = Transform3D(cf.basis.scaled(_carrier_scale()), cf.origin)
	var eye: Vector3 = cf * _eye_local()
	var fwd: Vector3 = -f.basis.z
	var chair: bool = _lift.kind == Lift.Kind.CHAIR
	var dir: Vector3 = (fwd.rotated(Vector3.UP, (CHAIR_YAW if chair else LOOK_YAW) * _look_side())).normalized()
	dir = dir.rotated(dir.cross(Vector3.UP).normalized(), CHAIR_PITCH if chair else LOOK_PITCH)
	var goal: Quaternion = Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()
	if snap:
		_look = goal
	else:
		_look = _look.slerp(goal, 1.0 - exp(-3.0 * delta))
	_cam.global_transform = Transform3D(Basis(_look), eye)


## Côté du regard : vers l'intérieur de la ligne (le voisin et la descente) sur un télésiège.
func _look_side() -> float:
	return 1.0 if _lift.kind == Lift.Kind.CHAIR else -1.0


func _carrier_scale() -> Vector3:
	if _lift.kind == Lift.Kind.CHAIR:
		return Vector3(float(_lift.look()["seat_scale"]), 1.0, 1.0)
	return Vector3.ONE


## Œil dans le repère de l'agrès (non mis à l'échelle) : place extérieure du siège, un peu en retrait
## et au-dessus (on voit le dossier, le garde-corps et le voisin) ; en cabine, assis au fond.
func _eye_local() -> Vector3:
	match _lift.kind:
		Lift.Kind.CHAIR:
			var hw: float = (LiftView.SEAT_PITCH * 2.0 + 0.08) * _carrier_scale().x
			return Vector3(hw * 0.55, -LiftView.SEAT_DROP + 1.85, 1.6)
		Lift.Kind.GONDOLA:
			return Vector3(0.35, -LiftView.GONDOLA_DROP - 0.12 - 2.0 + 1.2, 0.55)
		_:
			return Vector3(1.0, -LiftView.TRAM_DROP - 0.12 - 2.6 + 1.6, 1.4)


func _find_view(lift_id: int) -> LiftView:
	var root: Node = get_parent()
	if root == null:
		return null
	for n: Node in root.find_children("Built*", "", true, false):
		if n is LiftView and (n as LiftView).lift_id == lift_id:
			return n as LiftView
	return null


# --- Agrès du joueur ------------------------------------------------------------------------------

func _build_carrier(lift: Lift) -> Node3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "RideCarrier"
	var mat: StandardMaterial3D = LifeKit.body_material()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var k: MeshKit = MeshKit.new()
	match lift.kind:
		Lift.Kind.CHAIR:
			LiftView._emit_chair(k)
			var seats: int = maxi(2, lift.seats())
			var h: int = SimRng.hash2(lift.id, sim.clock.day, 71)
			# Voisin : une place libre entre nous (on le voit en entier), parfois un second plus loin.
			var first: int = seats - 3 if seats >= 4 else seats - 2
			for seat: int in range(first, -1, -1):
				if seat < first and ((h >> seat) & 1) == 0:
					continue
				var x: float = (float(seat) - float(seats - 1) * 0.5) * LiftView.SEAT_PITCH * (4.0 / float(seats) if seats > 4 else 1.0)
				_seated_skier(k, Vector3(x, -LiftView.SEAT_DROP + 0.02, 0.06), SEATED_JACKETS[(h + seat) % SEATED_JACKETS.size()])
				if seat <= first - 1:
					break
		Lift.Kind.GONDOLA:
			_cabin_interior(k, LiftView.GONDOLA_DROP, Vector3(0.95, 1.0, 1.05))
		_:
			_cabin_interior(k, LiftView.TRAM_DROP, Vector3(1.8, 1.3, 2.4))
	mi.mesh = k.commit()
	return mi


## Skieur assis vu de dos et de trois quarts : jambes pendantes, skis, veste colorée, casque, bâtons.
static func _seated_skier(k: MeshKit, at: Vector3, jacket: Color) -> void:
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis.IDENTITY, at)
	LiftView._obox(k, Vector3(0.0, 0.1, -0.2), Basis(Vector3.RIGHT, 0.05), Vector3(0.17, 0.1, 0.3), LiftView.PANTS)
	LiftView._obox(k, Vector3(0.0, -0.35, -0.52), Basis(Vector3.RIGHT, -0.2), Vector3(0.15, 0.34, 0.1), LiftView.PANTS)
	for sx: float in [-0.09, 0.09]:
		LiftView._obox(k, Vector3(sx, -0.72, -0.95), Basis(Vector3.RIGHT, -0.12), Vector3(0.045, 0.02, 0.85), Color(0.75, 0.16, 0.14) if sx < 0.0 else Color(0.2, 0.21, 0.26), MeshKit.KIND_PLAIN, false)
	LiftView._obox(k, Vector3(0.0, 0.48, 0.08), Basis(Vector3.RIGHT, -0.08), Vector3(0.22, 0.3, 0.15), jacket)
	for sx2: float in [-1.0, 1.0]:
		LiftView._obox(k, Vector3(sx2 * 0.25, 0.32, -0.12), Basis(Vector3.RIGHT, 0.45), Vector3(0.06, 0.22, 0.06), jacket * 0.9)
	LiftView._obox(k, Vector3(0.0, 0.9, 0.06), Basis.IDENTITY, Vector3(0.11, 0.11, 0.11), LiftView.SKIN)
	LiftView._obox(k, Vector3(0.0, 1.02, 0.08), Basis.IDENTITY, Vector3(0.135, 0.08, 0.145), Color(0.92, 0.92, 0.9))
	LiftView._obox(k, Vector3(0.0, 0.95, -0.06), Basis.IDENTITY, Vector3(0.12, 0.035, 0.02), Color(0.85, 0.55, 0.15))
	LiftView._beam(k, Vector3(0.2, 0.3, -0.35), Vector3(0.24, -1.0, -0.6), 0.012, 0.012, LiftView.STEEL_DARK)
	k.xform = saved


## Intérieur de cabine vu de dedans : plancher, banquettes, montants d'angle, allège et bandeau de toit
## (les vitres restent transparentes). Origine sur le câble.
static func _cabin_interior(k: MeshKit, drop: float, half: Vector3) -> void:
	var top: float = -drop - 0.12
	var floor_y: float = top - half.y * 2.0
	var shell: Color = Color(0.80, 0.16, 0.15)
	var inner: Color = Color(0.32, 0.34, 0.38)
	k.box(Vector3(0.0, floor_y, 0.0), Vector3(half.x, 0.04, half.z), Color(0.22, 0.23, 0.26))
	k.box(Vector3(0.0, top, 0.0), Vector3(half.x, 0.05, half.z), inner)
	var sill: float = half.y * 0.62
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * half.x, floor_y + sill * 0.5, 0.0), Vector3(0.04, sill * 0.5, half.z), shell)
		k.box(Vector3(sx * half.x, top - 0.12, 0.0), Vector3(0.04, 0.12, half.z), shell)
		for sz: float in [-1.0, 1.0]:
			k.box(Vector3(sx * (half.x - 0.04), floor_y + half.y, sz * (half.z - 0.04)), Vector3(0.05, half.y, 0.05), inner)
	for sz2: float in [-1.0, 1.0]:
		k.box(Vector3(0.0, floor_y + sill * 0.5, sz2 * half.z), Vector3(half.x, sill * 0.5, 0.04), shell)
		k.box(Vector3(0.0, top - 0.12, sz2 * half.z), Vector3(half.x, 0.12, 0.04), shell)
		# Banquette le long de la paroi avant et arrière.
		k.box(Vector3(0.0, floor_y + 0.45, sz2 * (half.z - 0.28)), Vector3(half.x - 0.1, 0.05, 0.22), Color(0.18, 0.2, 0.26))
	k.box(Vector3(0.0, floor_y + sill + 0.02, 0.0), Vector3(half.x * 0.02 + 0.02, 0.02, half.z), inner)


# --- Interface pendant la montée ----------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "RideUI"
	_ui.layer = 30
	_ui.visible = false
	add_child(_ui)
	_ui_root = Control.new()
	_ui_root.theme = AltitudeTheme.build(true)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui_root.gui_input.connect(_on_tap)
	_ui.add_child(_ui_root)
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.07, 0.12, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_fade)
	_back = Button.new()
	_back.text = "‹  Retour"
	_back.focus_mode = Control.FOCUS_NONE
	_back.custom_minimum_size = Vector2(112.0, 46.0)
	_back.pressed.connect(stop)
	_ui_root.add_child(_back)
	_caption = Label.new()
	_caption.theme_type_variation = "CaptionLabel"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_theme_color_override("font_color", AltitudeTheme.CREAM)
	_caption.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.12, 0.8))
	_caption.add_theme_constant_override("outline_size", 6)
	_ui_root.add_child(_caption)
	get_viewport().size_changed.connect(_relayout)
	_relayout()


func _relayout() -> void:
	var u: float = AltitudeTheme.units_per_pt(get_viewport())
	var vis: Rect2 = get_viewport().get_visible_rect()
	_ui_root.position = vis.position
	_ui_root.scale = Vector2(u, u)
	_ui_root.size = vis.size / u
	var ins: Vector4 = AltitudeTheme.safe_insets_pt()
	_fade.position = Vector2.ZERO
	_fade.size = _ui_root.size
	_back.position = Vector2(ins.x + 12.0, ins.y + 12.0)
	_caption.position = Vector2(0.0, _ui_root.size.y - ins.w - 48.0)
	_caption.size = Vector2(_ui_root.size.x, 30.0)


## Un toucher (ou un clic) n'importe où ramène à la vue normale (après un court délai : le geste qui a
## lancé la montée ne la termine pas).
func _on_tap(event: InputEvent) -> void:
	if _t < 0.4:
		return
	var tap: bool = (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) \
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed)
	if tap:
		stop()


func _unhandled_input(event: InputEvent) -> void:
	if is_riding() and event.is_action_pressed("ui_cancel"):
		stop()
		get_viewport().set_input_as_handled()


func _hide_ui() -> void:
	_hidden.clear()
	_hidden3d.clear()
	for n3: Node3D in hide_nodes:
		if is_instance_valid(n3) and n3.visible:
			n3.visible = false
			_hidden3d.append(n3)
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var l: CanvasLayer = n as CanvasLayer
		if l == null or l == _ui or not l.visible:
			continue
		l.visible = false
		_hidden.append(l)
