class_name BuildMarkers
extends Node3D
## Repères 3D de l'outil de construction : épingles sur les points touchés (départ en laiton, suivants
## en blanc neige) et anneaux d'aimantation autour des gares existantes (rayon réel SkiArea.LINK_RADIUS ;
## l'anneau d'une gare sur laquelle un point s'est aimanté devient laiton et pulse).
## Matériaux non éclairés, toujours visibles (pas de test de profondeur) : ce sont des indications d'interface.
## La taille des épingles suit la distance de la caméra (marker_scale) pour rester lisible au doigt.

const PIN_HEAD_COLOR: Color = Color("FBFAF7")
const PIN_START_COLOR: Color = Color("C8A15A")
const PIN_STICK_COLOR: Color = Color("1F2A33")
const PIN_OUTLINE_COLOR: Color = Color("1F2A33")
const RING_IDLE: Color = Color(1.0, 1.0, 1.0, 0.55)
const RING_SNAP: Color = Color("E2BE77")

## Échelle des épingles (m par unité) : réglée chaque image par le contrôleur selon le zoom.
var marker_scale: float = 6.0:
	set(v):
		marker_scale = v
		for p: Node3D in _pins:
			p.scale = Vector3.ONE * v
		for st: Node3D in _starts:
			st.scale = Vector3.ONE * v

var _pins: Array[Node3D] = []
## Pastilles numérotées des points de départ (outil Pistes) : laiton = libre, gris = déjà utilisé.
var _starts: Array[Node3D] = []
var _mat_used: StandardMaterial3D
var _rings: Array[MeshInstance3D] = []
var _snapped_rings: Array[MeshInstance3D] = []
var _time: float = 0.0
var _head_mesh: SphereMesh
var _stick_mesh: CylinderMesh
var _ring_mesh: TorusMesh
var _mat_head: StandardMaterial3D
var _mat_start: StandardMaterial3D
var _mat_stick: StandardMaterial3D
var _mat_outline: StandardMaterial3D
var _mat_ring: StandardMaterial3D
var _mat_ring_snap: StandardMaterial3D
var _areas: Array[Node3D] = []
var _area_disc: CylinderMesh
var _area_ring: TorusMesh
var _mat_area: StandardMaterial3D
var _mat_area_on: StandardMaterial3D
var _mat_area_ring: StandardMaterial3D


func _init() -> void:
	_head_mesh = SphereMesh.new()
	_head_mesh.radius = 1.0
	_head_mesh.height = 2.0
	_head_mesh.radial_segments = 14
	_head_mesh.rings = 7
	_stick_mesh = CylinderMesh.new()
	_stick_mesh.top_radius = 0.16
	_stick_mesh.bottom_radius = 0.05
	_stick_mesh.height = 3.0
	_stick_mesh.radial_segments = 6
	_stick_mesh.rings = 1
	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = SkiArea.LINK_RADIUS - 2.5
	_ring_mesh.outer_radius = SkiArea.LINK_RADIUS
	_ring_mesh.rings = 48
	_ring_mesh.ring_segments = 4
	_mat_head = _mat(PIN_HEAD_COLOR)
	_mat_start = _mat(PIN_START_COLOR)
	_mat_stick = _mat(PIN_STICK_COLOR)
	_mat_outline = _mat(PIN_OUTLINE_COLOR)
	_mat_outline.render_priority = 9  # dessinée avant la tête : liseré ardoise lisible sur la neige
	_mat_ring = _mat(RING_IDLE)
	_mat_ring_snap = _mat(RING_SNAP)
	_mat_used = _mat(Color("8C979F"))


func _mat(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.no_depth_test = true
	m.render_priority = 10
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Épingles sur les points touchés (positions sur le relief). Le premier est le départ (laiton).
func set_pins(points: PackedVector3Array) -> void:
	while _pins.size() > points.size():
		_pins.pop_back().queue_free()
	while _pins.size() < points.size():
		_pins.append(_make_pin())
	for i: int in points.size():
		var pin: Node3D = _pins[i]
		pin.position = points[i]
		pin.scale = Vector3.ONE * marker_scale
		(pin.get_child(1) as MeshInstance3D).material_override = _mat_start if i == 0 else _mat_head


## Aires de départ (étape 8) : disque laiton translucide cerclé autour de chaque gare amont (rayon
## SkiArea.START_AREA) ; une piste part de n'importe où dedans. `active` : indice de l'aire où le départ
## du tracé en cours s'est aimanté (-1 = aucune), plus marquée.
func set_start_areas(centers: PackedVector3Array, active: int = -1) -> void:
	if _area_disc == null:
		_area_disc = CylinderMesh.new()
		_area_disc.top_radius = SkiArea.START_AREA
		_area_disc.bottom_radius = SkiArea.START_AREA
		_area_disc.height = 0.1
		_area_disc.radial_segments = 40
		_area_disc.rings = 1
		_area_ring = TorusMesh.new()
		_area_ring.inner_radius = SkiArea.START_AREA - 2.0
		_area_ring.outer_radius = SkiArea.START_AREA
		_area_ring.rings = 56
		_area_ring.ring_segments = 4
		_mat_area = _mat(Color(PIN_START_COLOR, 0.16))
		_mat_area_on = _mat(Color(PIN_START_COLOR, 0.3))
		_mat_area_ring = _mat(Color(PIN_START_COLOR, 0.85))
	while _areas.size() > centers.size():
		_areas.pop_back().queue_free()
	while _areas.size() < centers.size():
		var n: Node3D = Node3D.new()
		var d: MeshInstance3D = MeshInstance3D.new()
		d.mesh = _area_disc
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(d)
		var r: MeshInstance3D = MeshInstance3D.new()
		r.mesh = _area_ring
		r.material_override = _mat_area_ring
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(r)
		add_child(n)
		_areas.append(n)
	for i: int in centers.size():
		_areas[i].position = centers[i] + Vector3(0.0, 1.0, 0.0)
		(_areas[i].get_child(0) as MeshInstance3D).material_override = _mat_area_on if i == active else _mat_area


func area_count() -> int:
	return _areas.size()


## Points de départ numérotés (positions sur le relief), `used[i]` vrai si une piste en part déjà.
func set_start_points(points: PackedVector3Array, used: Array[bool]) -> void:
	while _starts.size() > points.size():
		_starts.pop_back().queue_free()
	while _starts.size() < points.size():
		_starts.append(_make_start())
	for i: int in points.size():
		var n: Node3D = _starts[i]
		n.position = points[i]
		n.scale = Vector3.ONE * marker_scale
		var busy: bool = i < used.size() and used[i]
		(n.get_child(0) as MeshInstance3D).material_override = _mat_used if busy else _mat_start
		var lbl: Label3D = n.get_child(1) as Label3D
		lbl.text = str(_start_number(points, i))


## Numéro affiché : rang du point parmi ceux de sa remontée (les points arrivent groupés par remontée,
## dans l'ordre de l'éventail) ; on renumérote dès que l'écart au point précédent dépasse 120 m.
func _start_number(points: PackedVector3Array, i: int) -> int:
	var n: int = 1
	for k: int in range(i, 0, -1):
		if points[k].distance_to(points[k - 1]) > 120.0:
			break
		n += 1
	return n


func start_count() -> int:
	return _starts.size()


func _make_start() -> Node3D:
	var n: Node3D = Node3D.new()
	var disc: MeshInstance3D = MeshInstance3D.new()
	disc.mesh = _head_mesh
	disc.position = Vector3(0.0, 2.2, 0.0)
	disc.scale = Vector3.ONE * 1.6
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(disc)
	var lbl: Label3D = Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 12
	lbl.outline_render_priority = 11
	lbl.font_size = 48
	lbl.outline_size = 10
	lbl.pixel_size = 0.05
	lbl.modulate = Color("1F2A33")
	lbl.outline_modulate = Color("FBFAF7")
	lbl.position = Vector3(0.0, 2.2, 0.0)
	n.add_child(lbl)
	add_child(n)
	return n


## Anneaux autour des gares (positions sur le relief) ; `snapped` = gares utilisées par le tracé.
func set_stations(stations: PackedVector3Array, snapped: PackedVector3Array) -> void:
	while _rings.size() > stations.size():
		_rings.pop_back().queue_free()
	while _rings.size() < stations.size():
		var r: MeshInstance3D = MeshInstance3D.new()
		r.mesh = _ring_mesh
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(r)
		_rings.append(r)
	_snapped_rings.clear()
	for i: int in stations.size():
		var r: MeshInstance3D = _rings[i]
		r.position = stations[i] + Vector3(0.0, 1.5, 0.0)
		r.scale = Vector3.ONE
		var is_snapped: bool = false
		for s: Vector3 in snapped:
			if Vector2(s.x, s.z).distance_to(Vector2(stations[i].x, stations[i].z)) < 0.5:
				is_snapped = true
		r.material_override = _mat_ring_snap if is_snapped else _mat_ring
		if is_snapped:
			_snapped_rings.append(r)


func clear() -> void:
	set_pins(PackedVector3Array())
	set_start_points(PackedVector3Array(), [] as Array[bool])
	set_start_areas(PackedVector3Array())
	set_stations(PackedVector3Array(), PackedVector3Array())


func _process(delta: float) -> void:
	if _snapped_rings.is_empty():
		return
	_time += delta
	# Pulsation douce de l'anneau aimanté : il « attire » le regard.
	var k: float = 1.0 + 0.06 * sin(_time * 5.0)
	for r: MeshInstance3D in _snapped_rings:
		r.scale = Vector3(k, 1.0, k)


func _make_pin() -> Node3D:
	var pin: Node3D = Node3D.new()
	var stick: MeshInstance3D = MeshInstance3D.new()
	stick.mesh = _stick_mesh
	stick.position = Vector3(0.0, 1.5, 0.0)
	stick.material_override = _mat_stick
	stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pin.add_child(stick)
	var head: MeshInstance3D = MeshInstance3D.new()
	head.mesh = _head_mesh
	head.position = Vector3(0.0, 3.6, 0.0)
	head.material_override = _mat_head
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pin.add_child(head)
	var outline: MeshInstance3D = MeshInstance3D.new()
	outline.mesh = _head_mesh
	outline.position = head.position
	outline.scale = Vector3.ONE * 1.28
	outline.material_override = _mat_outline
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pin.add_child(outline)
	add_child(pin)
	return pin
