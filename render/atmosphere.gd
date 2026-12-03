class_name Atmosphere
extends Node3D
## Ciel, soleil, brouillard et neige qui tombe, pilotés par l'heure de la journée de ski.
## Heure en heures décimales : 8.0 (matin doré) → 13.0 (plein jour) → 17.0 (heure dorée) → 18.5 (crépuscule).
## Le rendu ne lit que l'heure : c'est la simulation qui fera avancer le temps plus tard.

signal window_glow_changed(value: float)

## Images clés : heure, élévation soleil (°), azimut (°), couleur soleil, énergie, ciel haut, horizon, brouillard, ambiance
const KEYS: Array[Dictionary] = [
	{"h": 8.0, "elev": 9.0, "azim": 112.0, "sun": Color(1.0, 0.72, 0.48), "energy": 0.75,
		"top": Color(0.30, 0.42, 0.66), "horizon": Color(0.99, 0.78, 0.60), "fog": Color(0.90, 0.84, 0.80), "amb": 0.46},
	{"h": 10.5, "elev": 27.0, "azim": 96.0, "sun": Color(1.0, 0.90, 0.76), "energy": 0.74,
		"top": Color(0.24, 0.46, 0.78), "horizon": Color(0.80, 0.87, 0.95), "fog": Color(0.82, 0.87, 0.95), "amb": 0.30},
	{"h": 13.0, "elev": 32.0, "azim": 72.0, "sun": Color(1.0, 0.95, 0.88), "energy": 0.76,
		"top": Color(0.22, 0.47, 0.82), "horizon": Color(0.78, 0.87, 0.96), "fog": Color(0.80, 0.86, 0.96), "amb": 0.30},
	{"h": 16.0, "elev": 25.0, "azim": -88.0, "sun": Color(1.0, 0.84, 0.62), "energy": 0.86,
		"top": Color(0.30, 0.45, 0.72), "horizon": Color(0.98, 0.82, 0.64), "fog": Color(0.90, 0.86, 0.82), "amb": 0.40},
	{"h": 17.3, "elev": 6.0, "azim": -102.0, "sun": Color(1.0, 0.62, 0.38), "energy": 0.62,
		"top": Color(0.30, 0.34, 0.58), "horizon": Color(1.0, 0.62, 0.42), "fog": Color(0.86, 0.66, 0.62), "amb": 0.26},
	{"h": 18.5, "elev": -2.0, "azim": -112.0, "sun": Color(0.55, 0.50, 0.75), "energy": 0.12,
		"top": Color(0.10, 0.13, 0.28), "horizon": Color(0.42, 0.34, 0.52), "fog": Color(0.30, 0.30, 0.45), "amb": 0.22},
]

var hour: float = 16.4
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var snow: CPUParticles3D
var window_glow: float = 0.0


func _ready() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 6.0
	sky_mat.sun_curve = 0.06
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.82
	env.fog_enabled = true
	env.fog_density = 0.00007
	env.fog_aerial_perspective = 0.3
	env.fog_sky_affect = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 700.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 2.0
	sun.shadow_bias = 0.25
	sun.shadow_normal_bias = 3.0
	add_child(sun)
	set_hour(hour)


## Neige qui tombe autour de la caméra (CPU : léger et compatible avec tous les renderers).
func attach_snowfall(cam: Camera3D, amount: int = 900) -> void:
	snow = CPUParticles3D.new()
	snow.amount = amount
	snow.lifetime = 7.0
	snow.preprocess = 7.0
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(140.0, 10.0, 140.0)
	snow.direction = Vector3(0.15, -1.0, 0.05)
	snow.spread = 12.0
	snow.gravity = Vector3(0.6, -2.2, 0.0)
	snow.initial_velocity_min = 3.0
	snow.initial_velocity_max = 5.0
	snow.scale_amount_min = 0.35
	snow.scale_amount_max = 0.8
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.85)
	mat.albedo_texture = _flake_texture()
	quad.material = mat
	snow.mesh = quad
	# Le volume suit la caméra, légèrement devant elle.
	snow.position = Vector3(0.0, 30.0, -190.0)
	cam.add_child(snow)


func set_snowfall(intensity: float) -> void:
	if snow:
		snow.emitting = intensity > 0.01
		snow.amount_ratio = clampf(intensity, 0.0, 1.0)


func set_hour(h: float) -> void:
	hour = clampf(h, KEYS[0]["h"], KEYS[KEYS.size() - 1]["h"])
	var i: int = 0
	while i < KEYS.size() - 2 and hour > float(KEYS[i + 1]["h"]):
		i += 1
	var a: Dictionary = KEYS[i]
	var b: Dictionary = KEYS[i + 1]
	var t: float = clampf((hour - float(a["h"])) / (float(b["h"]) - float(a["h"])), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var elev: float = lerpf(a["elev"], b["elev"], t)
	var azim: float = lerpf(a["azim"], b["azim"], t)
	sun.rotation_degrees = Vector3(-maxf(elev, 2.0), azim, 0.0)
	sun.light_color = (a["sun"] as Color).lerp(b["sun"], t)
	sun.light_energy = lerpf(a["energy"], b["energy"], t)
	sky_mat.sky_top_color = (a["top"] as Color).lerp(b["top"], t)
	sky_mat.sky_horizon_color = (a["horizon"] as Color).lerp(b["horizon"], t)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.darkened(0.05)
	sky_mat.ground_bottom_color = sky_mat.sky_top_color.darkened(0.3)
	env.fog_light_color = (a["fog"] as Color).lerp(b["fog"], t)
	env.ambient_light_energy = lerpf(a["amb"], b["amb"], t)
	# Les fenêtres s'allument quand le soleil descend.
	var glow: float = clampf(inverse_lerp(16.6, 18.0, hour), 0.0, 1.0)
	if not is_equal_approx(glow, window_glow):
		window_glow = glow
		window_glow_changed.emit(glow)


func _flake_texture() -> GradientTexture2D:
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 32
	tex.height = 32
	return tex
