extends Node3D
## Scène de démonstration de l'étape 0 : relief, forêt, lumière dorée, caméra tactile.

const WORLD_SEED: int = 7

var heightfield: Heightfield
var rig: CameraRig
var sun: DirectionalLight3D


func _ready() -> void:
	heightfield = Heightfield.new(161, 12.0, WORLD_SEED)
	_build_environment()
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	var forest: ForestView = ForestView.new()
	add_child(forest)
	var count: int = forest.build(heightfield, WORLD_SEED * 31)
	print("arbres : ", count)
	var s: float = heightfield.world_size()
	rig = CameraRig.new()
	add_child(rig)
	rig.target = Vector3(s * 0.5, heightfield.height_at(s * 0.5, s * 0.5), s * 0.5)
	rig.bounds_min = Vector3(s * 0.25, -100.0, s * 0.25)
	rig.bounds_max = Vector3(s * 0.75, 900.0, s * 0.9)
	rig.distance = 1250.0
	rig.pitch_deg = 13.0
	rig.yaw_deg = 14.0


func _build_environment() -> void:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.47, 0.72)
	sky_mat.sky_horizon_color = Color(0.98, 0.80, 0.62)
	sky_mat.ground_horizon_color = Color(0.93, 0.82, 0.74)
	sky_mat.ground_bottom_color = Color(0.55, 0.6, 0.7)
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.08
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.82
	env.fog_enabled = true
	env.fog_light_color = Color(0.93, 0.80, 0.70)
	env.fog_density = 0.00010
	env.fog_aerial_perspective = 0.25
	env.fog_sky_affect = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.83, 0.62)
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 1400.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.5
	sun.shadow_bias = 0.25
	sun.shadow_normal_bias = 3.0
	sun.rotation_degrees = Vector3(-24.0, 38.0, 0.0)
	add_child(sun)
