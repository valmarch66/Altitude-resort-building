class_name Atmosphere
extends Node3D
## Ciel, soleil, brouillard et neige qui tombe, pilotés par l'heure de la journée de ski.
## Heure en heures décimales : 8.0 (matin doré) → 12.0 (plein jour) → 16.5 (heure dorée) → 17.5 (crépuscule)
## → 18.5 (nuit bleue, lune). La nuit de jeu reste sur la dernière image clé (voir scenes/main.gd).
## Le rendu ne lit que l'heure : c'est la simulation qui fera avancer le temps plus tard.

signal window_glow_changed(value: float)

## Images clés (bible : ciel bleu franc, neige crème, ombres bleutées jamais noires, brouillard au loin
## seulement). Champs : heure, élévation (°) et azimut (°) du soleil (azimut 0 = soleil derrière la caméra
## de départ, + = à droite), couleur et énergie du soleil, ciel haut, horizon, brouillard, couleur et
## énergie de l'ambiance (le côté à l'ombre : bleu ciel), début du brouillard (m), exposition.
## La journée garde le soleil de côté (contraste des faces) et une ambiance faible et bleue : les faces
## à l'ombre restent nettement plus bleues et plus sombres que les faces au soleil à toute heure.
const KEYS: Array[Dictionary] = [
	# Matin doré : soleil chaud mais pas rouge, ambiance bleu ciel (pas lavande) un peu plus forte, brouillard
	# crème : la neige à l'ombre reste blanche bleutée au lieu de tirer sur le mauve (retour v8).
	{"h": 8.0, "elev": 11.0, "azim": 112.0, "sun": Color(1.0, 0.83, 0.60), "energy": 1.3,
		"top": Color(0.22, 0.41, 0.72), "horizon": Color(0.98, 0.86, 0.68), "fog": Color(0.90, 0.87, 0.80),
		"amb_col": Color(0.54, 0.65, 0.88), "amb": 0.54, "fog_begin": 1750.0, "exposure": 1.04},
	{"h": 9.0, "elev": 17.0, "azim": 106.0, "sun": Color(1.0, 0.86, 0.70), "energy": 1.35,
		"top": Color(0.20, 0.40, 0.75), "horizon": Color(0.76, 0.84, 0.94), "fog": Color(0.76, 0.82, 0.92),
		"amb_col": Color(0.48, 0.60, 0.88), "amb": 0.48, "fog_begin": 1900.0, "exposure": 1.04},
	{"h": 10.5, "elev": 27.0, "azim": 94.0, "sun": Color(1.0, 0.90, 0.75), "energy": 1.35,
		"top": Color(0.15, 0.38, 0.78), "horizon": Color(0.66, 0.80, 0.95), "fog": Color(0.70, 0.80, 0.93),
		"amb_col": Color(0.46, 0.60, 0.90), "amb": 0.42, "fog_begin": 2100.0, "exposure": 1.02},
	{"h": 12.0, "elev": 33.0, "azim": 78.0, "sun": Color(1.0, 0.91, 0.76), "energy": 1.35,
		"top": Color(0.13, 0.37, 0.80), "horizon": Color(0.64, 0.79, 0.95), "fog": Color(0.68, 0.79, 0.94),
		"amb_col": Color(0.45, 0.60, 0.92), "amb": 0.40, "fog_begin": 2200.0, "exposure": 1.0},
	{"h": 13.5, "elev": 32.0, "azim": 60.0, "sun": Color(1.0, 0.90, 0.75), "energy": 1.35,
		"top": Color(0.13, 0.37, 0.80), "horizon": Color(0.64, 0.79, 0.95), "fog": Color(0.68, 0.79, 0.94),
		"amb_col": Color(0.45, 0.60, 0.92), "amb": 0.40, "fog_begin": 2200.0, "exposure": 1.0},
	{"h": 15.0, "elev": 25.0, "azim": -70.0, "sun": Color(1.0, 0.88, 0.72), "energy": 1.35,
		"top": Color(0.16, 0.38, 0.76), "horizon": Color(0.72, 0.81, 0.93), "fog": Color(0.74, 0.80, 0.91),
		"amb_col": Color(0.46, 0.58, 0.88), "amb": 0.42, "fog_begin": 2000.0, "exposure": 1.02},
	{"h": 16.5, "elev": 13.0, "azim": -90.0, "sun": Color(1.0, 0.82, 0.60), "energy": 1.28,
		"top": Color(0.22, 0.39, 0.70), "horizon": Color(0.97, 0.83, 0.64), "fog": Color(0.90, 0.86, 0.80),
		"amb_col": Color(0.55, 0.63, 0.86), "amb": 0.52, "fog_begin": 1800.0, "exposure": 1.04},
	{"h": 17.5, "elev": 5.0, "azim": -102.0, "sun": Color(1.0, 0.68, 0.42), "energy": 0.85,
		"top": Color(0.28, 0.32, 0.56), "horizon": Color(1.0, 0.64, 0.42), "fog": Color(0.88, 0.72, 0.62),
		"amb_col": Color(0.64, 0.64, 0.84), "amb": 0.58, "fog_begin": 1500.0, "exposure": 1.08},
	{"h": 18.5, "elev": 18.0, "azim": -120.0, "sun": Color(0.56, 0.64, 0.95), "energy": 0.32,
		"top": Color(0.07, 0.10, 0.24), "horizon": Color(0.26, 0.28, 0.46), "fog": Color(0.20, 0.23, 0.38),
		"amb_col": Color(0.36, 0.44, 0.78), "amb": 0.40, "fog_begin": 1400.0, "exposure": 0.85},
]

## Fin du brouillard = début + FOG_SPAN (m) ; au-delà, crêtes lointaines fondues dans l'horizon.
const FOG_SPAN: float = 4200.0
## Part maximale de brouillard sur les crêtes les plus lointaines (jamais un mur opaque).
const FOG_MAX: float = 0.55

var hour: float = 16.4
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var snow: CPUParticles3D
var window_glow: float = 0.0
## Vue rapprochée (distance du CameraRig sous ce seuil) : ombres en deux tranches (nettes au premier plan).
## Au-delà (vue station, objets petits à l'écran), une seule tranche suffit : passe d'ombre deux fois
## moins chère (appels de dessin et triangles, budget iPhone), écart invisible à cette distance.
const SHADOW_SPLIT_DISTANCE: float = 380.0


func _ready() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 6.0
	sky_mat.sun_curve = 0.06
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Ambiance en couleur explicite (bleu ciel) plutôt que tirée du ciel : l'horizon pâle du ciel
	# procédural donnait une ambiance presque blanche qui écrasait le contraste des faces.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 3.0
	# Brouillard en profondeur : nul sur le premier plan, perspective atmosphérique au loin seulement.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.6
	env.fog_density = FOG_MAX
	env.fog_aerial_perspective = 0.25
	env.fog_sky_affect = 0.0
	# Lueur légère, réservée aux vraies hautes lumières (fenêtres le soir, reflets) : pas sur la neige.
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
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


func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or sun == null:
		return
	var rig: Node = cam.get_parent()
	while rig != null and not (rig is CameraRig):
		rig = rig.get_parent()
	if rig == null:
		return
	var mode: DirectionalLight3D.ShadowMode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if (rig as CameraRig).distance >= SHADOW_SPLIT_DISTANCE:
		mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	if sun.directional_shadow_mode != mode:
		sun.directional_shadow_mode = mode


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
	snow.scale_amount_min = 0.3
	snow.scale_amount_max = 0.75
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.8)
	mat.albedo_texture = _flake_texture()
	quad.material = mat
	snow.mesh = quad
	# Le volume suit la caméra, légèrement devant elle.
	snow.position = Vector3(0.0, 30.0, -190.0)
	cam.add_child(snow)


func set_snowfall(intensity: float) -> void:
	if snow:
		# CPUParticles3D n'a pas amount_ratio : on règle le nombre de flocons (relance l'émetteur).
		if not snow.has_meta("base_amount"):
			snow.set_meta("base_amount", snow.amount)
		var n: int = maxi(1, int(round(float(int(snow.get_meta("base_amount"))) * clampf(intensity, 0.0, 1.0))))
		if n != snow.amount:
			snow.amount = n
		snow.emitting = intensity > 0.01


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
	var fb: float = lerpf(a["fog_begin"], b["fog_begin"], t)
	env.fog_depth_begin = fb
	env.fog_depth_end = fb + FOG_SPAN
	env.ambient_light_color = (a["amb_col"] as Color).lerp(b["amb_col"], t)
	env.ambient_light_energy = lerpf(a["amb"], b["amb"], t)
	env.tonemap_exposure = lerpf(a["exposure"], b["exposure"], t)
	# Neige : orientation au soleil et paillettes (éteintes au crépuscule et la nuit : lune).
	SnowSurface.set_sun(sun.transform.basis.z, sun.light_color, clampf(inverse_lerp(17.9, 17.0, hour), 0.0, 1.0))
	ForestView.set_sun(sun.transform.basis.z)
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
