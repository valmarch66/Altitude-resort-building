class_name GroomerDriveView
extends Node3D
## Dameuse pilotée (étape 13, lot U) : rendu seul d'une séance GroomerDrive.
## Caméra de poursuite derrière et au-dessus de la machine (elle suit le cap en douceur), dameuse
## animée (gyrophare, halo des phares), et cellules de la piste : bleutées tant qu'elles sont à damer,
## velours crème une fois damées. Lit la séance, ne l'écrit jamais (c'est GameplayHub qui la fait avancer).

const SCALE: float = 1.4
const CAM_BACK: float = 26.0
const CAM_UP: float = 15.0
const CAM_LOOK_AHEAD: float = 14.0
const TODO_COLOR: Color = Color(0.55, 0.64, 0.80, 0.55)
const DONE_COLOR: Color = Color(1.0, 0.98, 0.93, 0.95)

var drive: GroomerDrive
var heightfield: Heightfield
var camera: Camera3D
var _body: MeshInstance3D
var _lamps: MeshInstance3D
var _beacon: MeshInstance3D
var _halo: MeshInstance3D
var _cells: MultiMeshInstance3D
var _shown: PackedByteArray = PackedByteArray()
var _cam_heading: float = 0.0
var _time: float = 0.0


func setup(p_drive: GroomerDrive, hf: Heightfield) -> void:
	drive = p_drive
	heightfield = hf
	camera = Camera3D.new()
	camera.name = "DriveCamera"
	camera.fov = 62.0
	camera.near = 0.3
	camera.far = 6000.0
	add_child(camera)
	_body = MeshInstance3D.new()
	_body.mesh = GroomerView._body_mesh()
	_body.material_override = LifeKit.body_material()
	add_child(_body)
	_lamps = MeshInstance3D.new()
	_lamps.mesh = GroomerView._lamp_mesh()
	_lamps.material_override = LifeKit.lamp_material(false)
	_body.add_child(_lamps)
	_beacon = MeshInstance3D.new()
	_beacon.mesh = GroomerView._beacon_mesh()
	var bm: StandardMaterial3D = LifeKit.lamp_material(true)
	bm.albedo_color = Color(2.4, 1.3, 0.2)
	_beacon.material_override = bm
	_body.add_child(_beacon)
	_halo = MeshInstance3D.new()
	_halo.mesh = LifeKit.ground_quad(12.0, 26.0, Color(0.95, 0.86, 0.66))
	_halo.material_override = LifeKit.halo_material()
	add_child(_halo)
	_build_cells()
	_cam_heading = drive.heading
	_place(0.0, true)
	camera.make_current()


## Une cellule par (rangée, couloir) : quad posé sur la neige, aligné sur le tracé.
func _build_cells() -> void:
	var n: int = drive.cell_count()
	var lw: float = 1.0
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	mat.render_priority = 9
	mat.albedo_texture = _corduroy()
	_cells = LifeKit.multimesh(LifeKit.ground_quad(lw, GroomerDrive.ROW_STEP * 1.05, Color.WHITE), mat, n, true, false)
	_cells.multimesh.visible_instance_count = n
	add_child(_cells)
	_shown.resize(n)
	var path: PackedVector3Array = drive.path
	for row: int in path.size():
		var a: Vector3 = path[maxi(0, row - 1)]
		var b: Vector3 = path[mini(path.size() - 1, row + 1)]
		var t: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var side: Vector3 = Vector3(-t.z, 0.0, t.x)
		var hw: float = drive.half_width_at(row)
		var lane_w: float = 2.0 * hw / float(GroomerDrive.LANES)
		for lane: int in GroomerDrive.LANES:
			var off: float = -hw + lane_w * (float(lane) + 0.5)
			var p: Vector3 = path[row] + side * off
			p.y = LifeKit.ground(heightfield, p.x, p.z) + 0.35
			var basis: Basis = Basis.looking_at(t, Vector3.UP) * Basis.from_scale(Vector3(lane_w * 0.96, 1.0, 1.0))
			var k: int = row * GroomerDrive.LANES + lane
			_cells.multimesh.set_instance_transform(k, Transform3D(basis, p))
			_cells.multimesh.set_instance_color(k, TODO_COLOR)


## Texture « velours » : fines rayures dans le sens de la pente.
static func _corduroy() -> ImageTexture:
	var img: Image = Image.create(16, 4, false, Image.FORMAT_RGBA8)
	for x: int in 16:
		var v: float = 1.0 if x % 4 < 2 else 0.86
		for y: int in 4:
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	if drive == null:
		return
	_time += delta
	_place(delta, false)
	for k: int in _shown.size():
		if drive.groomed[k] != _shown[k]:
			_shown[k] = drive.groomed[k]
			_cells.multimesh.set_instance_color(k, DONE_COLOR if _shown[k] == 1 else TODO_COLOR)
	_beacon.visible = fmod(_time, 0.7) < 0.35


func _place(delta: float, snap: bool) -> void:
	var p: Vector3 = Vector3(drive.pos.x, 0.0, drive.pos.y)
	p.y = LifeKit.ground(heightfield, p.x, p.z)
	var fwd2: Vector2 = drive.direction()
	var ahead: Vector3 = Vector3(p.x + fwd2.x * 3.0, 0.0, p.z + fwd2.y * 3.0)
	ahead.y = LifeKit.ground(heightfield, ahead.x, ahead.z)
	_body.transform = LifeKit.pose(p + Vector3(0, 0.05, 0), ahead - p, SCALE)
	_halo.position = p + Vector3(fwd2.x, 0.0, fwd2.y) * 14.0 + Vector3(0, 0.4, 0)
	_halo.rotation.y = drive.heading
	# Caméra : derrière la machine, cap lissé (pas de secousse au braquage).
	_cam_heading = drive.heading if snap else lerp_angle(_cam_heading, drive.heading, clampf(delta * 2.5, 0.0, 1.0))
	var back: Vector3 = Vector3(sin(_cam_heading), 0.0, cos(_cam_heading))
	var eye: Vector3 = p - back * CAM_BACK
	eye.y = maxf(p.y + CAM_UP, LifeKit.ground(heightfield, eye.x, eye.z) + 6.0)
	var look: Vector3 = p + back * CAM_LOOK_AHEAD
	look.y = LifeKit.ground(heightfield, look.x, look.z) + 1.0
	if snap:
		camera.global_position = eye
	else:
		camera.global_position = camera.global_position.lerp(eye, clampf(delta * 4.0, 0.0, 1.0))
	camera.look_at(look, Vector3.UP)
