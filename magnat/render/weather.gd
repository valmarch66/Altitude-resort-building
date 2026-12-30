class_name Weather
extends Node3D
## Temps qu'il fait, purement décoratif : tiré de la date et du village (jamais de la simulation), il passe en douceur
## d'un état à l'autre. Un épisode de trois jours sur quatre environ apporte de la neige l'hiver, de la pluie à la belle saison ;
## les autres sont clairs ou voilés, et certains matins une mer de nuages remplit la vallée.

const FLAKES: int = 1500

static var forced: float = -1.0     ## captures : chute de neige imposée (0 à 1)
static var forced_mist: float = -1.0
var fall: float = 0.0
var mist: float = 0.0              ## mer de nuages dans la vallée, le matin
var veil: float = 0.34             ## nuages d'un jour sans pluie : grand beau ou ciel pommelé
var rainy: bool = false            ## ce qui tombe est de la pluie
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


## Pluie du jour (les villages sont en herbe dès la mi-saison), de 0 à 1.
static func rain_on(day: int, place: int, summer: float) -> float:
	if summer <= 0.35:
		return 0.0
	var r: int = SimRng.hash2(floori(float(day) / 3.0), 57 + place, 991) % 100
	var often: int = 20 if summer > 0.8 else 30
	return 0.0 if r >= often else (0.9 if r < 6 else 0.5)


## Mer de nuages : trois matins sur dix, davantage à la mi-saison ; elle se lève vers dix heures.
static func mist_on(day: int, place: int, summer: float, hour: float) -> float:
	var often: int = 45 if summer > 0.35 and summer < 0.8 else 28
	if SimRng.hash2(floori(float(day) / 2.0), 83 + place, 1207) % 100 >= often:
		return 0.0
	return smoothstep(4.5, 6.5, hour) * (1.0 - smoothstep(9.2, 11.0, hour))


## Rend vrai si le ciel a changé et que la lumière est à recalculer.
func step(delta: float, day: int, place: int, summer: float, cam: Camera3D, quality: int, hour: float = 12.0) -> bool:
	rainy = summer > 0.35
	_target = forced if forced >= 0.0 else maxf(snow_on(day, place, summer), rain_on(day, place, summer))
	var old: float = fall + mist * 3.0 + veil * 5.0
	fall = _target if forced >= 0.0 else move_toward(fall, _target, delta * 0.12)
	var m: float = forced_mist if forced_mist >= 0.0 else mist_on(day, place, summer, hour) * (1.0 - fall)
	mist = m if forced_mist >= 0.0 else move_toward(mist, m, delta * 0.10)
	veil = move_toward(veil, 0.10 + 0.45 * float(SimRng.hash2(floori(float(day) / 3.0), 19 + place, 3301) % 100) / 100.0, delta * 0.04)
	_node.visible = fall > 0.02
	if _node.visible and cam != null:
		# Plus la caméra recule, plus le volume grandit : la neige reste visible en vue d'ensemble.
		var above: float = cam.global_position.y - Terrain.height(cam.global_position.x, cam.global_position.z)
		_mat.set_shader_parameter("reach", clampf(above / 26.0, 1.0, 4.5))
		_mat.set_shader_parameter("amount", fall)
		_mat.set_shader_parameter("rain", 1.0 if rainy else 0.0)
		_node.multimesh.visible_instance_count = int(FLAKES * fall * [0.35, 0.6, 1.0][quality])
	return absf(fall + mist * 3.0 + veil * 5.0 - old) > 0.0001
