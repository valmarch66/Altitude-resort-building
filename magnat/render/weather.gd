class_name Weather
extends Node3D
## Temps qu'il fait, purement décoratif : tiré de la date et du village (jamais de la simulation), il passe en douceur
## d'un état à l'autre. L'hiver, un épisode de trois jours sur quatre environ apporte de la neige, parfois forte.

const FLAKES: int = 1500

static var forced: float = -1.0     ## captures : chute de neige imposée (0 à 1)
var fall: float = 0.0
var _target: float = 0.0
var _node: MultiMeshInstance3D
var _mat: ShaderMaterial


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://render/street/snowfall.gdshader") as Shader
	_mat.set_shader_parameter("box", Vector3(34.0, 30.0, 34.0))
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = FLAKES
	var rng: SimRng = SimRng.new(5)
	for i: int in FLAKES:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.next_float(), rng.next_float(), rng.next_float(), float(i) / float(FLAKES)))
	_node = MultiMeshInstance3D.new()
	_node.multimesh = mm
	_node.material_override = _mat
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.custom_aabb = AABB(Vector3(-900.0, -200.0, -900.0), Vector3(1800.0, 900.0, 1800.0))
	_node.visible = false
	add_child(_node)


## Neige du jour, de 0 (sec) à 1 (forte).
static func snow_on(day: int, place: int, summer: float) -> float:
	if summer > 0.35:
		return 0.0
	var r: int = SimRng.hash2(floori(float(day) / 3.0), 31 + place, 4242) % 100
	return 0.0 if r >= 26 else (0.85 if r < 7 else 0.45)


## Rend vrai si le ciel a changé et que la lumière est à recalculer.
func step(delta: float, day: int, place: int, summer: float, cam: Camera3D, quality: int) -> bool:
	_target = forced if forced >= 0.0 else snow_on(day, place, summer)
	var old: float = fall
	fall = _target if forced >= 0.0 else move_toward(fall, _target, delta * 0.12)
	_node.visible = fall > 0.02
	if _node.visible and cam != null:
		# Plus la caméra recule, plus le volume grandit : la neige reste visible en vue d'ensemble.
		var above: float = cam.global_position.y - Terrain.height(cam.global_position.x, cam.global_position.z)
		_mat.set_shader_parameter("reach", clampf(above / 26.0, 1.0, 4.5))
		_mat.set_shader_parameter("amount", fall)
		_node.multimesh.visible_instance_count = int(FLAKES * fall * [0.35, 0.6, 1.0][quality])
	return absf(fall - old) > 0.0001
