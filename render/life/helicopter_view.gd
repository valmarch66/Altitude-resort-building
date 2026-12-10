class_name HelicopterView
extends Node3D
## Hélicoptère de la station (étape 13, lot U) : rendu seul de HelicopterOps.
## L'appareil suit la position simulée (montée en croisière au milieu du vol, posé au départ et à
## l'arrivée), rotor animé ; l'héliport est une dalle claire marquée d'un « H » ; un blessé est signalé
## par un repère rouge (croix sur mât et anneau pulsé) visible de loin.

const SCALE: float = 2.4
const MARKER_H: float = 14.0

var ops: HelicopterOps
var heightfield: Heightfield
var _heli: MeshInstance3D
var _rotor: MeshInstance3D
var _pad: MeshInstance3D
var _marker: Node3D
var _ring: MeshInstance3D
var _time: float = 0.0
var _yaw: float = 0.0


func setup(p_ops: HelicopterOps, hf: Heightfield) -> void:
	ops = p_ops
	heightfield = hf
	_heli = MeshInstance3D.new()
	_heli.mesh = LifeExtras._heli_mesh()
	_heli.material_override = LifeKit.body_material()
	add_child(_heli)
	_rotor = MeshInstance3D.new()
	_rotor.mesh = LifeExtras._rotor_mesh()
	_rotor.material_override = LifeKit.body_material()
	_heli.add_child(_rotor)
	_pad = MeshInstance3D.new()
	_pad.mesh = _pad_mesh()
	_pad.material_override = LifeKit.body_material()
	_pad.visible = false
	add_child(_pad)
	_marker = Node3D.new()
	var pole: MeshInstance3D = MeshInstance3D.new()
	pole.mesh = _marker_mesh()
	pole.material_override = LifeKit.lamp_material(false)
	_marker.add_child(pole)
	_ring = MeshInstance3D.new()
	_ring.mesh = LifeKit.ground_quad(16.0, 16.0, Color(1.0, 0.25, 0.2))
	_ring.material_override = LifeKit.halo_material()
	_marker.add_child(_ring)
	_marker.visible = false
	add_child(_marker)


## Point du monde où poser le bouton d'alerte (au-dessus du repère), ou Vector3.INF sans blessé.
func marker_point() -> Vector3:
	if ops == null or ops.incident.is_empty() or bool(ops.incident.get("dispatched", false)):
		return Vector3.INF
	return _ground(ops.incident["pos"] as Vector3) + Vector3(0, MARKER_H + 4.0, 0)


func heli_point() -> Vector3:
	return _heli.global_position if _heli != null else Vector3.ZERO


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, LifeKit.ground(heightfield, p.x, p.z), p.z)


func _process(delta: float) -> void:
	if ops == null:
		return
	_time += delta
	_pad.visible = ops.has_pad
	if ops.has_pad:
		_pad.position = _ground(ops.pad) + Vector3(0, 0.1, 0)
	var inc: bool = not ops.incident.is_empty()
	_marker.visible = inc
	if inc:
		_marker.position = _ground(ops.incident["pos"] as Vector3)
		var pulse: float = 0.8 + 0.4 * sin(_time * 5.0)
		_ring.scale = Vector3(pulse, 1.0, pulse)
		_ring.position.y = 0.4
	var flying: bool = ops.is_busy()
	var p: Vector3 = _ground(ops.heli_pos)
	# Au repos, l'hélicoptère n'est visible que posé sur l'héliport (sinon il est à l'hôpital de la vallée).
	_heli.visible = flying or ops.has_pad
	if not _heli.visible:
		return
	var lift: float = ops.cruise_lift() * HelicopterOps.CRUISE_ALT
	if ops.flight == HelicopterOps.Flight.HOVER:
		lift = 3.0 + sin(_time * 2.0) * 0.6
	var dest: Vector3 = ops.target if ops.flight == HelicopterOps.Flight.OUTBOUND else ops.home()
	var d: Vector3 = dest - ops.heli_pos
	if flying and Vector2(d.x, d.z).length() > 2.0:
		_yaw = lerp_angle(_yaw, atan2(-d.x, -d.z), clampf(delta * 3.0, 0.0, 1.0))
	_heli.transform = Transform3D(Basis(Vector3.UP, _yaw).scaled(Vector3(SCALE, SCALE, SCALE)), p + Vector3(0, lift + 0.2, 0))
	_rotor.rotation.y = fmod(_time * (28.0 if flying else 0.0), TAU)


static func _pad_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, 0.15, 0), Vector3(9.0, 0.15, 9.0), Color(0.42, 0.45, 0.5))
	k.box(Vector3(0, 0.32, 0), Vector3(8.0, 0.03, 8.0), Color(0.86, 0.87, 0.84))
	var red: Color = Color(0.784, 0.196, 0.235)
	k.box(Vector3(-2.2, 0.38, 0), Vector3(0.6, 0.03, 3.2), red)
	k.box(Vector3(2.2, 0.38, 0), Vector3(0.6, 0.03, 3.2), red)
	k.box(Vector3(0, 0.38, 0), Vector3(1.8, 0.03, 0.55), red)
	for i: int in 4:
		var a: float = float(i) * PI * 0.5 + PI * 0.25
		k.box(Vector3(cos(a) * 8.3, 0.45, sin(a) * 8.3), Vector3(0.3, 0.3, 0.3), Color(1.0, 0.75, 0.2))
	return k.commit()


static func _marker_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var red: Color = Color(1.6, 0.25, 0.25)
	var white: Color = Color(1.8, 1.8, 1.75)
	k.box(Vector3(0, MARKER_H * 0.5, 0), Vector3(0.25, MARKER_H * 0.5, 0.25), Color(1.2, 1.2, 1.2))
	k.box(Vector3(0, MARKER_H + 1.6, 0), Vector3(2.2, 2.2, 0.3), white)
	k.box(Vector3(0, MARKER_H + 1.6, 0), Vector3(0.55, 1.7, 0.35), red)
	k.box(Vector3(0, MARKER_H + 1.6, 0), Vector3(1.7, 0.55, 0.35), red)
	return k.commit()
