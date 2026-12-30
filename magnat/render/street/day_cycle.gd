class_name DayCycle
extends Node3D
## Heure du jour : position et couleur du soleil, ciel, ambiance, brume, lampes et fenêtres. Une seule source
## directionnelle (soleil le jour, lune la nuit), pour ne payer qu'un seul jeu d'ombres sur téléphone.

## heure, soleil (couleur, énergie), ambiance (couleur, énergie), zénith, horizon, lueur (couleur, force), brume, exposition
const KEYS: Array[Array] = [
	[0.0, "b6c4e4", 0.36, "56698f", 0.34, "101b38", "2a3c62", "24345c", 0.0, "1c2c50", 1.15],
	[5.6, "b6c4e4", 0.32, "586b94", 0.36, "16264c", "3a5080", "4a4a70", 0.1, "24365c", 1.15],
	[6.9, "ffb08a", 0.02, "7684be", 0.52, "34508c", "e0a898", "ff8a5c", 0.7, "7f82a6", 1.10],
	[7.7, "ffbd80", 1.05, "8898d0", 0.58, "5a86c4", "f8cfae", "ffa267", 0.9, "bcb8cc", 1.04],
	[9.2, "ffdfb4", 1.22, "8aa8e2", 0.60, "4c88d2", "d6e4f0", "ffe2b8", 0.45, "bccde4", 1.0],
	[12.5, "fff1de", 1.12, "8fb2ec", 0.62, "3f80d0", "c8def2", "fff2da", 0.30, "bcd2ea", 0.98],
	[15.0, "ffe6c2", 1.30, "8caae4", 0.60, "4c84ca", "d8e4ee", "ffdcaa", 0.50, "c4d2e2", 1.0],
	[16.4, "ffce90", 1.70, "7f94d6", 0.52, "6088c4", "fbd6aa", "ffa050", 0.9, "b9bfd8", 1.04],
	[17.2, "ff9a4c", 1.25, "7486cc", 0.52, "4a76b8", "f2c0a0", "ff7038", 1.0, "9a98bc", 1.08],
	[17.9, "d58aa0", 0.03, "6478b4", 0.54, "2c5090", "9094c0", "e8604c", 0.5, "626a96", 1.12],
	[19.0, "b0bfe4", 0.26, "5a6c9a", 0.40, "182850", "465a8c", "5a4668", 0.12, "2e4068", 1.15],
	[24.0, "b6c4e4", 0.36, "56698f", 0.34, "101b38", "2a3c62", "24345c", 0.0, "1c2c50", 1.15],
]
const RISE: float = 7.1
const SET: float = 17.6

var hour: float = 16.4
var cover: float = 0.7
var fall: float = 0.0
var veil: float = 0.34              ## nuages d'un jour sec
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var night: float = 0.0
var _sky_hour: float = -10.0
var _sky_fall: float = -1.0


func _init() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://render/street/sky.gdshader") as Shader
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 4.5
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.10
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.28
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_fade_start = 0.8
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.3
	add_child(sun)


static func _mix(i: int, k: int, t: float) -> Color:
	return Color(String(KEYS[i][k])).lerp(Color(String(KEYS[i + 1][k])), t)


func _num(i: int, k: int, t: float) -> float:
	return lerpf(float(KEYS[i][k]), float(KEYS[i + 1][k]), t)


## Direction vers le soleil : levant à droite, couchant à gauche derrière la caméra, pour embraser façades et sommets.
static func sun_dir(h: float) -> Vector3:
	var f: float = clampf((h - RISE) / (SET - RISE), -0.06, 1.06)
	var az: float = lerpf(deg_to_rad(74.0), deg_to_rad(-30.0), f)
	var el: float = deg_to_rad(18.0 + 24.0 * sin(PI * clampf(f, 0.0, 1.0)))     # jamais rasant : les ombres restent à l'échelle des arbres
	return Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))


func apply() -> void:
	var i: int = 0
	while i < KEYS.size() - 2 and float(KEYS[i + 1][0]) <= hour:
		i += 1
	var t: float = clampf((hour - float(KEYS[i][0])) / (float(KEYS[i + 1][0]) - float(KEYS[i][0])), 0.0, 1.0)
	var day: bool = hour > 6.95 and hour < 17.85
	var dir: Vector3 = sun_dir(hour) if day else Vector3(0.46, 0.62, 0.40).normalized()
	var over: float = clampf(fall * 1.2, 0.0, 1.0)              # ciel couvert quand il neige
	sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP)
	sun.light_color = _mix(i, 1, t)
	sun.light_energy = _num(i, 2, t) * 0.80 * lerpf(1.0, 0.22, over)
	sun.shadow_opacity = lerpf(0.92, 0.45, over)
	var grey: Color = Color(0.62, 0.67, 0.75)
	var amb: Color = _mix(i, 3, t)
	# Le jour, la neige et les façades renvoient de la lumière dans les ombres : elles restent froides, mais ni noires ni bleu vif.
	var noon: float = clampf((dir.y - 0.20) * 3.6, 0.0, 1.0) if day else 0.0
	var soft: Color = Color(amb.get_luminance(), amb.get_luminance(), amb.get_luminance() * 1.08)
	env.ambient_light_color = amb.lerp(soft, maxf(over * 0.6, noon * 0.50))
	env.ambient_light_energy = _num(i, 4, t) * lerpf(0.80, 1.02, noon) * lerpf(1.0, 1.55 / lerpf(1.0, 1.24, noon), over)
	# Sans neige au sol, les ombres perdraient tout : le ciel et l'herbe les débouchent.
	env.ambient_light_energy *= lerpf(2.5 if day else 2.1, 1.0, clampf(cover * 1.4, 0.0, 1.0))
	if day:
		var bare: float = 1.0 - clampf(cover * 1.4, 0.0, 1.0)
		sun.light_color = sun.light_color.lerp(Color(1.0, 0.95, 0.88), 0.45 * bare)
		sun.light_energy *= lerpf(1.0, 0.88, bare)
	var hor: Color = _mix(i, 6, t)
	var top: Color = _mix(i, 5, t)
	var k: float = clampf(hor.get_luminance() * 1.1, 0.0, 1.0)
	hor = hor.lerp(grey * k, over * 0.85)
	top = top.lerp(grey * k * 0.86, over * 0.85)
	var fogc: Color = _mix(i, 9, t).lerp(grey * k, over * 0.8)
	env.fog_light_color = fogc
	env.fog_density = lerpf(0.00026, 0.0030, over)
	env.tonemap_exposure = _num(i, 10, t) * lerpf(0.92, 0.75, noon * (1.0 - over))
	night = 1.0 - smoothstep(6.4, 7.9, hour) if hour < 12.0 else smoothstep(16.5, 18.0, hour)
	night = maxf(night, over * 0.25)
	if absf(hour - _sky_hour) > 0.02 or absf(fall + veil - _sky_fall) > 0.02:
		_sky_hour = hour
		_sky_fall = fall + veil
		sky_mat.set_shader_parameter("top_col", _v(top))
		sky_mat.set_shader_parameter("hor_col", _v(hor))
		sky_mat.set_shader_parameter("glow_col", _v(_mix(i, 7, t)))
		sky_mat.set_shader_parameter("glow_k", _num(i, 8, t) * (1.0 - over))
		sky_mat.set_shader_parameter("sun_dir", sun_dir(hour))
		sky_mat.set_shader_parameter("stars", clampf((night - 0.6) * 2.5, 0.0, 1.0) * (1.0 - over))
		sky_mat.set_shader_parameter("clouds", lerpf(veil, 0.95, over))
		sky_mat.set_shader_parameter("drift", hour * 0.05)


## Lumière renvoyée par la neige (ou l'herbe) au soleil vers les façades et le dessous des toits.
func bounce() -> Color:
	var k: float = sun.light_energy * lerpf(0.10, 0.30, clampf(cover * 1.4, 0.0, 1.0)) * (1.0 - night)
	return Color(sun.light_color.r * k, sun.light_color.g * k, sun.light_color.b * k).linear_to_srgb()


## Part des pièces allumées : maximum en soirée, quelques lève-tôt à l'aube, presque rien de jour.
func lit_rooms() -> float:
	if hour < 5.0:
		return lerpf(0.30, 0.10, hour / 5.0)
	if hour < 7.2:
		return lerpf(0.10, 0.55, (hour - 5.0) / 2.2)
	if hour < 9.5:
		return lerpf(0.55, 0.10, (hour - 7.2) / 2.3)
	if hour < 15.0:
		return 0.10
	if hour < 18.5:
		return lerpf(0.10, 0.86, (hour - 15.0) / 3.5)
	if hour < 21.5:
		return 0.86
	return lerpf(0.86, 0.30, (hour - 21.5) / 2.5)


static func _v(c: Color) -> Vector3:
	var l: Color = c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)
