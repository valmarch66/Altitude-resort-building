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
	# Étape 13 (affiche) : ciels en dégradé francs, ombres bleu-gris plus froides (ambiance plus bleue,
	# un peu plus faible), brume réduite et repoussée (bleue, jamais grise). « glow » : lueur dorée de
	# l'horizon côté soleil ; « stars » : ciel étoilé (nuit).
	# Matin doré : horizon or pâle, haut du ciel bleu profond.
	{"h": 8.0, "elev": 11.0, "azim": 112.0, "sun": Color(1.0, 0.82, 0.58), "energy": 1.35,
		"top": Color(0.16, 0.33, 0.66), "horizon": Color(1.0, 0.84, 0.60), "fog": Color(0.93, 0.86, 0.74),
		"amb_col": Color(0.48, 0.60, 0.86), "amb": 0.50, "fog_begin": 2100.0, "exposure": 1.04,
		"glow": Color(1.0, 0.70, 0.40), "stars": 0.0},
	{"h": 9.0, "elev": 17.0, "azim": 106.0, "sun": Color(1.0, 0.86, 0.68), "energy": 1.4,
		"top": Color(0.14, 0.34, 0.70), "horizon": Color(0.98, 0.86, 0.66), "fog": Color(0.90, 0.86, 0.80),
		"amb_col": Color(0.44, 0.57, 0.86), "amb": 0.44, "fog_begin": 2300.0, "exposure": 1.04,
		"glow": Color(1.0, 0.74, 0.46), "stars": 0.0},
	{"h": 10.5, "elev": 27.0, "azim": 94.0, "sun": Color(1.0, 0.91, 0.76), "energy": 1.42,
		"top": Color(0.10, 0.33, 0.76), "horizon": Color(0.80, 0.85, 0.90), "fog": Color(0.70, 0.81, 0.95),
		"amb_col": Color(0.42, 0.56, 0.88), "amb": 0.38, "fog_begin": 2500.0, "exposure": 1.02,
		"glow": Color(0.92, 0.95, 1.0), "stars": 0.0},
	# Après-midi : bleu franc, contraste maximal.
	{"h": 12.0, "elev": 33.0, "azim": 78.0, "sun": Color(1.0, 0.93, 0.80), "energy": 1.42,
		"top": Color(0.07, 0.30, 0.78), "horizon": Color(0.62, 0.80, 0.98), "fog": Color(0.68, 0.80, 0.96),
		"amb_col": Color(0.41, 0.55, 0.90), "amb": 0.36, "fog_begin": 2600.0, "exposure": 1.0,
		"glow": Color(0.90, 0.95, 1.0), "stars": 0.0},
	{"h": 13.5, "elev": 32.0, "azim": 60.0, "sun": Color(1.0, 0.92, 0.79), "energy": 1.42,
		"top": Color(0.07, 0.30, 0.78), "horizon": Color(0.62, 0.80, 0.98), "fog": Color(0.68, 0.80, 0.96),
		"amb_col": Color(0.41, 0.55, 0.90), "amb": 0.36, "fog_begin": 2600.0, "exposure": 1.0,
		"glow": Color(0.90, 0.95, 1.0), "stars": 0.0},
	{"h": 15.0, "elev": 24.0, "azim": -70.0, "sun": Color(1.0, 0.86, 0.66), "energy": 1.42,
		"top": Color(0.10, 0.32, 0.74), "horizon": Color(0.74, 0.83, 0.94), "fog": Color(0.76, 0.82, 0.92),
		"amb_col": Color(0.43, 0.55, 0.86), "amb": 0.38, "fog_begin": 2400.0, "exposure": 1.02,
		"glow": Color(1.0, 0.90, 0.72), "stars": 0.0},
	# Fin d'après-midi dorée.
	# Étape 14 (réalisme) : heure dorée plus marquée, soleil rasant plus chaud et plus fort, ambiance plus
	# bleue et plus faible : faces au soleil dorées, longues ombres bleues (la vue de dessus montre peu le ciel).
	{"h": 16.5, "elev": 10.5, "azim": -90.0, "sun": Color(1.0, 0.80, 0.50), "energy": 1.5,
		"top": Color(0.17, 0.33, 0.64), "horizon": Color(1.0, 0.82, 0.58), "fog": Color(0.94, 0.85, 0.72),
		"amb_col": Color(0.40, 0.51, 0.90), "amb": 0.40, "fog_begin": 2100.0, "exposure": 1.03,
		"glow": Color(1.0, 0.66, 0.36), "stars": 0.0},
	{"h": 17.5, "elev": 4.5, "azim": -102.0, "sun": Color(1.0, 0.74, 0.40), "energy": 1.25,
		"top": Color(0.20, 0.24, 0.50), "horizon": Color(1.0, 0.62, 0.40), "fog": Color(0.90, 0.70, 0.58),
		"amb_col": Color(0.40, 0.48, 0.86), "amb": 0.40, "fog_begin": 1800.0, "exposure": 1.06,
		"glow": Color(1.0, 0.50, 0.30), "stars": 0.0},
	# Nuit bleue étoilée, lune pâle.
	{"h": 18.5, "elev": 18.0, "azim": -120.0, "sun": Color(0.56, 0.66, 0.98), "energy": 0.34,
		"top": Color(0.03, 0.05, 0.16), "horizon": Color(0.16, 0.22, 0.42), "fog": Color(0.14, 0.19, 0.36),
		"amb_col": Color(0.32, 0.42, 0.80), "amb": 0.40, "fog_begin": 1700.0, "exposure": 0.85,
		"glow": Color(0.30, 0.36, 0.62), "stars": 1.0},
]

## Fin du brouillard = début + FOG_SPAN (m) ; au-delà, crêtes lointaines fondues dans l'horizon.
const FOG_SPAN: float = 4200.0
## Part maximale de brouillard sur les crêtes les plus lointaines (jamais un mur opaque).
const FOG_MAX: float = 0.30

var hour: float = 16.4
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
## Couleurs du ciel affichées (après le couvert) : lues par la carte postale et les autres vues.
var sky_top: Color = Color(0.07, 0.30, 0.78)
var sky_horizon: Color = Color(0.62, 0.80, 0.98)
var _glow: Color = Color(1.0, 0.8, 0.6)
var snow: CPUParticles3D
var _snow_root: Node3D
var _snow_cam: Camera3D
var _snow_layers: Array[CPUParticles3D] = []
var _snow: float = 0.0
var _snow_target: float = 0.0
var _overcast: float = 0.0
var _overcast_target: float = 0.0
## Vitesse des transitions météo (part de l'écart franchie par seconde).
const WEATHER_RATE: float = 0.25
## Vrai : météo ignorée (écran d'accueil), ciel et neige reviennent au beau temps.
var weather_muted: bool = false
## Distance caméra → cible (CameraRig), pour placer la brume de mauvais temps derrière la station.
var _cam_distance: float = 600.0
var window_glow: float = 0.0
## Vue rapprochée (distance du CameraRig sous ce seuil) : ombres en deux tranches (nettes au premier plan).
## Au-delà (vue station, objets petits à l'écran), une seule tranche suffit : passe d'ombre deux fois
## moins chère (appels de dessin et triangles, budget iPhone), écart invisible à cette distance.
const SHADOW_SPLIT_DISTANCE: float = 380.0


func _ready() -> void:
	var sky_shader: Shader = Shader.new()
	sky_shader.code = SKY_SHADER
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = sky_shader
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
	env.fog_aerial_perspective = 0.15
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
	sun.shadow_blur = 1.3   # étape 13 : ombres plus franches
	sun.shadow_bias = 0.25
	sun.shadow_normal_bias = 3.0
	add_child(sun)
	set_hour(hour)


func _process(delta: float) -> void:
	_update_weather(delta)
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or sun == null:
		return
	var rig: Node = cam.get_parent()
	while rig != null and not (rig is CameraRig):
		rig = rig.get_parent()
	if rig == null:
		return
	var cd: float = (rig as CameraRig).distance
	if _overcast > 0.001 and absf(cd - _cam_distance) > _cam_distance * 0.1:
		_cam_distance = cd
		set_hour(hour)
	elif _overcast <= 0.001:
		_cam_distance = cd
	var mode: DirectionalLight3D.ShadowMode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if (rig as CameraRig).distance >= SHADOW_SPLIT_DISTANCE:
		mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	if sun.directional_shadow_mode != mode:
		sun.directional_shadow_mode = mode


## Neige qui tombe autour de la caméra (CPU : compatible Compatibility et web, un appel de dessin par couche).
## Trois couches de flocons en coordonnées locales d'un pivot qui suit la POSITION de la caméra (pas sa
## rotation) : la gravité reste verticale, les flocons ne traînent pas quand on fait glisser la vue, et la
## chute reste visible à tous les zooms (le volume est devant l'objectif, pas autour de la cible).
##   - « near » : gros flocons tout près (8-60 m), seulement par vraie chute de neige ;
##   - « far »  : flocons moyens plus loin, dès la neige légère ;
##   - « heavy » : renfort dense pour la neige forte.
## Aucune ombre portée (cast_shadow coupé : les flocons faisaient des taches sur la neige).
func attach_snowfall(cam: Camera3D, amount: int = 900) -> void:
	_snow_cam = cam
	_snow_root = Node3D.new()
	_snow_root.name = "Snowfall"
	_snow_root.top_level = true
	add_child(_snow_root)
	var k: float = float(amount) / 900.0
	_snow_layers.clear()
	# [nom, nombre, demi-boîte, avance devant l'objectif, taille du flocon, vitesse de chute, dérive]
	for spec: Array in [["near", 600, Vector3(22, 15, 18), 26.0, 0.2, 1.4, 0.9],
			["far", 1100, Vector3(90, 45, 70), 110.0, 0.7, 2.2, 1.5],
			["heavy", 1300, Vector3(70, 40, 60), 70.0, 0.45, 2.6, 2.2]]:
		var p: CPUParticles3D = CPUParticles3D.new()
		p.name = String(spec[0])
		p.amount = maxi(16, int(float(int(spec[1])) * k))
		p.lifetime = 9.0
		p.preprocess = 9.0
		p.local_coords = true
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = spec[2]
		p.direction = Vector3(0.25, -1.0, 0.1)
		p.spread = 18.0
		var fall: float = float(spec[5])
		p.initial_velocity_min = fall * 0.6
		p.initial_velocity_max = fall * 1.2
		p.gravity = Vector3(float(spec[6]) * 0.25, -0.35, float(spec[6]) * 0.08)
		p.damping_min = 0.0
		p.damping_max = 0.3
		# Flocons de tailles variées (le plus souvent petits, quelques gros).
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.6
		# Petit balancement : vitesse angulaire et orbite légères autour de l'axe vertical.
		p.orbit_velocity_min = -0.02
		p.orbit_velocity_max = 0.02
		var ramp: Gradient = Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0))
		ramp.set_color(1, Color(1, 1, 1, 0))
		ramp.add_point(0.12, Color(1, 1, 1, 1))
		ramp.add_point(0.85, Color(1, 1, 1, 1))
		p.color_ramp = ramp
		var quad: QuadMesh = QuadMesh.new()
		quad.size = Vector2(float(spec[4]), float(spec[4]) * 1.35)   # un peu étiré : flou de chute
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color(1.25, 1.27, 1.3, 0.0)   # plus clair que la neige au sol (ciel gris)
		mat.albedo_texture = _flake_texture()
		mat.disable_fog = false
		quad.material = mat
		p.mesh = quad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emitting = false
		p.visible = false
		p.set_meta("ahead", float(spec[3]))
		p.set_meta("mat", mat)
		_snow_root.add_child(p)
		_snow_layers.append(p)
	snow = _snow_layers[1]
	_apply_snow()


## Ancienne interface (0..1) : règle l'intensité de la chute ; le ciel suit à moitié.
func set_snowfall(intensity: float) -> void:
	set_weather(intensity, maxf(_overcast_target, intensity * 0.8))


## Météo visible : snow = chute de neige (0..1), overcast = ciel couvert (0..1 : ciel bas et gris, brume
## plus dense, lumière diffuse, ombres adoucies). Les valeurs affichées glissent vers la cible (≈ 4 s).
func set_weather(snow_amount: float, overcast: float) -> void:
	_snow_target = clampf(snow_amount, 0.0, 1.0)
	_overcast_target = clampf(overcast, 0.0, 1.0)


## Saute la transition (captures, chargement) : la météo affichée prend tout de suite sa cible.
func settle_weather() -> void:
	_snow = 0.0 if weather_muted else _snow_target
	_overcast = 0.0 if weather_muted else _overcast_target
	_apply_snow()
	if sun != null:
		set_hour(hour)


## Couvert du ciel actuellement affiché (0..1), pour les autres vues.
func overcast_now() -> float:
	return _overcast


## Fait glisser la météo affichée vers la cible et place les couches de flocons devant la caméra.
func _update_weather(delta: float) -> void:
	var changed: bool = false
	var st: float = 0.0 if weather_muted else _snow_target
	var ot: float = 0.0 if weather_muted else _overcast_target
	if not is_equal_approx(_snow, st):
		_snow = move_toward(_snow, st, delta * WEATHER_RATE)
		_apply_snow()
	if not is_equal_approx(_overcast, ot):
		_overcast = move_toward(_overcast, ot, delta * WEATHER_RATE)
		changed = true
	if changed and sun != null:
		set_hour(hour)
	if _snow_root != null and _snow_cam != null and is_instance_valid(_snow_cam) and _snow > 0.001:
		var cp: Vector3 = _snow_cam.global_position
		var fwd: Vector3 = -_snow_cam.global_transform.basis.z
		for p: CPUParticles3D in _snow_layers:
			if p.visible:
				p.position = cp + fwd * float(p.get_meta("ahead"))


func _apply_snow() -> void:
	# Opacité par couche : la neige légère n'allume que les flocons lointains, la forte ajoute tout.
	var alphas: Array[float] = [smoothstep(0.25, 0.75, _snow), smoothstep(0.0, 0.3, _snow), smoothstep(0.5, 1.0, _snow)]
	for i: int in _snow_layers.size():
		var p: CPUParticles3D = _snow_layers[i]
		var a: float = alphas[mini(i, alphas.size() - 1)]
		(p.get_meta("mat") as StandardMaterial3D).albedo_color.a = a * 0.9
		var on: bool = a > 0.01
		if on != p.visible:
			p.visible = on
			p.emitting = on
			if on:
				p.restart()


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
	sky_top = (a["top"] as Color).lerp(b["top"], t)
	sky_horizon = (a["horizon"] as Color).lerp(b["horizon"], t)
	_glow = (a["glow"] as Color).lerp(b["glow"], t)
	sky_mat.set_shader_parameter("stars", lerpf(a["stars"], b["stars"], t) * (1.0 - _overcast))
	# Disque : soleil blanc crème de jour, lune pâle la nuit (la lumière « soleil » devient la lune).
	var night: float = clampf(inverse_lerp(17.6, 18.4, hour), 0.0, 1.0)
	sky_mat.set_shader_parameter("disc_color", Color(1.0, 0.97, 0.88).lerp(Color(0.95, 0.94, 0.86), night))
	sky_mat.set_shader_parameter("disc_alpha", 1.0 - _overcast)
	sky_mat.set_shader_parameter("disc_size", lerpf(0.9997, 0.99955, night))
	env.fog_light_color = (a["fog"] as Color).lerp(b["fog"], t)
	var fb: float = lerpf(a["fog_begin"], b["fog_begin"], t)
	env.fog_depth_begin = fb
	env.fog_depth_end = fb + FOG_SPAN
	env.ambient_light_color = (a["amb_col"] as Color).lerp(b["amb_col"], t)
	env.ambient_light_energy = lerpf(a["amb"], b["amb"], t)
	env.tonemap_exposure = lerpf(a["exposure"], b["exposure"], t)
	_apply_overcast()
	# Neige : orientation au soleil et paillettes (éteintes au crépuscule et la nuit : lune ; ternes sous le gris).
	SnowSurface.set_sun(sun.transform.basis.z, sun.light_color,
			clampf(inverse_lerp(17.9, 17.0, hour), 0.0, 1.0) * (1.0 - 0.85 * _overcast))
	ForestView.set_sun(sun.transform.basis.z)
	# Étape 14 : brume de vallée, épaisse le matin, reprise au soir tombant, légère le reste du jour.
	var morning: float = 1.0 - smoothstep(9.2, 11.8, hour)
	var dusk: float = smoothstep(16.2, 17.6, hour) * 0.4
	var mist: float = maxf(0.10, maxf(morning * 0.5, dusk)) * (1.0 - 0.6 * _overcast)
	SnowSurface.set_mist(mist, env.fog_light_color.lerp(Color(0.95, 0.96, 1.0), 0.45))
	# Les fenêtres s'allument quand le soleil descend.
	var glow: float = clampf(inverse_lerp(16.6, 18.0, hour), 0.0, 1.0)
	if not is_equal_approx(glow, window_glow):
		window_glow = glow
		window_glow_changed.emit(glow)


## Ciel couvert : plafond gris et bas, brume plus proche et plus épaisse, soleil voilé (ombres douces),
## ambiance plus forte et neutre. La nuit, les gris restent sombres (facteur de jour).
func _apply_overcast() -> void:
	var o: float = _overcast
	sun.shadow_opacity = lerpf(1.0, 0.55, o)   # étape 15 : ombres gardées (relief lisible sous la neige)
	env.adjustment_saturation = lerpf(1.12, 0.92, o)
	env.fog_density = lerpf(FOG_MAX, 0.7, o)
	if o <= 0.001:
		_push_sky()
		return
	var day: float = clampf(inverse_lerp(18.5, 17.2, hour), 0.0, 1.0)
	var lit: float = lerpf(0.22, 1.0, day)
	sky_top = sky_top.lerp(Color(0.60, 0.64, 0.71) * lit, o)
	sky_horizon = sky_horizon.lerp(Color(0.80, 0.82, 0.85) * lit, o)
	_glow = _glow.lerp(sky_horizon, o)
	_push_sky()
	env.fog_light_color = env.fog_light_color.lerp(Color(0.82, 0.84, 0.88) * lit, o)
	# Brume qui commence juste derrière la cible de la caméra : la station reste lisible, le lointain s'efface.
	var near_fog: float = maxf(_cam_distance * 1.05, 450.0)
	env.fog_depth_begin = lerpf(env.fog_depth_begin, near_fog, o)
	env.fog_depth_end = lerpf(env.fog_depth_end, near_fog + 2400.0, o)
	env.tonemap_exposure *= lerpf(1.0, 0.86, o)
	sun.light_energy *= lerpf(1.0, 0.7, o)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.62, 0.68, 0.82), o * 0.6)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, env.ambient_light_energy + 0.14 * day + 0.04, o)


func _push_sky() -> void:
	sky_mat.set_shader_parameter("top_color", sky_top)
	sky_mat.set_shader_parameter("horizon_color", sky_horizon)
	sky_mat.set_shader_parameter("glow_color", _glow)


## Ciel d'affiche (étape 13) : dégradé franc horizon → zénith en trois tons (la bande intermédiaire
## resserre le dégradé près de l'horizon, comme un aplat sérigraphié), lueur chaude côté soleil, disque
## net (soleil ou lune avec halo doux) et étoiles la nuit (cellules sur la sphère, scintillement lent).
## Aucune texture ; quelques opérations par pixel de ciel (Compatibility / WebGL2).
const SKY_SHADER: String = """
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.07, 0.30, 0.78);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.80, 0.98);
uniform vec3 glow_color : source_color = vec3(1.0, 0.8, 0.6);
uniform vec3 disc_color : source_color = vec3(1.0, 0.97, 0.88);
uniform float disc_size = 0.9997;
uniform float disc_alpha = 1.0;
uniform float stars = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	// Trois tons : horizon, bande médiane (mélange), zénith ; courbe resserrée vers l'horizon.
	float t = pow(y, 0.55);
	vec3 mid = mix(horizon_color, top_color, 0.55);
	vec3 col = t < 0.35 ? mix(horizon_color, mid, smoothstep(0.0, 0.35, t)) : mix(mid, top_color, smoothstep(0.35, 1.0, t));
	// Lueur côté soleil, basse sur l'horizon.
	vec3 ld = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 0.3, 1.0);
	float side = max(dot(normalize(d.xz + vec2(1e-4)), normalize(ld.xz + vec2(1e-4))), 0.0);
	float g = pow(side, 3.0) * (1.0 - smoothstep(0.0, 0.45, y));
	col = mix(col, glow_color, g * 0.55);
	// Sous l'horizon : prolonge l'horizon (le relief lointain le cache).
	if (d.y < 0.0) {
		col = mix(horizon_color, horizon_color * 0.85, smoothstep(0.0, -0.3, d.y));
	}
	// Disque net (bord anticrénelé) et halo doux.
	float c = dot(d, ld);
	float fw = max(fwidth(c), 1e-5);
	float disc = smoothstep(disc_size - fw, disc_size + fw, c);
	float halo = pow(max(c, 0.0), 400.0) * 0.35 + pow(max(c, 0.0), 40.0) * 0.08;
	col = mix(col, disc_color, clamp(disc + halo, 0.0, 1.0) * disc_alpha);
	// Étoiles : grille en coordonnées sphériques, une cellule sur ~12 allumée, plus denses vers le haut.
	if (stars > 0.01 && d.y > 0.02) {
		vec2 sp = vec2(atan(d.x, d.z) * 70.0, asin(d.y) * 70.0);
		vec2 cell = floor(sp);
		float h = hash12(cell);
		if (h > 0.92) {
			vec2 o = fract(sp) - 0.5 - (vec2(hash12(cell + 1.7), hash12(cell + 5.3)) - 0.5) * 0.6;
			float sz = 0.06 + 0.12 * hash12(cell + 9.1);
			float s = 1.0 - smoothstep(sz * 0.4, sz, length(o));
			float tw = 0.7 + 0.3 * sin(TIME * (1.0 + 2.0 * hash12(cell + 3.3)) + h * 40.0);
			col += vec3(0.95, 0.95, 1.0) * s * tw * stars * smoothstep(0.02, 0.2, d.y) * (1.0 - disc);
		}
	}
	COLOR = col;
}
"""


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
