extends Node3D
## Scène de test de l'agent Monde : relief jouable + décor lointain, sous la lumière de main.gd.
## Arguments : `-- out.png 20 res://scenes/dev_world.tscn <vue> [options]`
## vue = over (30°) | low (20°, horizon) | top (55°) | side | back ; options : noforest, sidesun, legacy (lumière
## de l'étape 0 copiée ici), hour=16.4 (heure de la journée pour Atmosphere, comme scenes/main.gd).

const WORLD_SEED: int = 7

## Vues de contrôle : tangage (°), lacet (°), distance (m), relèvement du regard (°).
const VIEWS: Dictionary = {
	"over": [30.0, 14.0, 1100.0, 0.0],
	"low": [20.0, 10.0, 1100.0, 15.0],
	"top": [55.0, 0.0, 1100.0, 0.0],
	"side": [22.0, 70.0, 1100.0, 8.0],
	"back": [22.0, 195.0, 1100.0, 8.0],
	"wide": [24.0, 14.0, 2000.0, 4.0],
}

var heightfield: Heightfield


func _ready() -> void:
	heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, WORLD_SEED)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var view: String = args[3] if args.size() > 3 else "over"
	var opts: PackedStringArray = args.slice(4) if args.size() > 4 else PackedStringArray()
	if opts.has("legacy"):
		_build_environment()
	else:
		var atmo: Atmosphere = Atmosphere.new()
		add_child(atmo)
		var hour: float = 16.4
		for o: String in opts:
			if o.begins_with("hour="):
				hour = float(o.substr(5))
		atmo.set_hour(hour)
		if opts.has("sidesun"):
			# Diagnostic : soleil rasant de côté pour juger le modelé du relief.
			atmo.sun.rotation_degrees = Vector3(-20.0, 110.0, 0.0)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	var backdrop: BackdropView = BackdropView.new()
	add_child(backdrop)
	backdrop.build(heightfield)
	if not opts.has("noforest"):
		var forest: ForestView = ForestView.new()
		add_child(forest)
		forest.build(heightfield, WORLD_SEED * 31)
	var tm: int = (terrain.mesh as ArrayMesh).surface_get_array_len(0) / 3
	var bm: int = backdrop.triangle_count()
	print("triangles terrain=", tm, " backdrop=", bm, " sommet=", heightfield.summit_position())
	_place_camera(view)


func _place_camera(view: String) -> void:
	var p: Array = VIEWS.get(view, VIEWS["over"])
	var s: float = heightfield.world_size()
	var c: Vector2 = heightfield.suggest_zone(Piste.Difficulty.BLUE)
	var target: Vector3 = Vector3(c.x, heightfield.height_at(c.x, c.y), c.y)
	var pitch: float = deg_to_rad(float(p[0]))
	var dir: Vector3 = Vector3(0.0, sin(pitch), cos(pitch)).rotated(Vector3.UP, deg_to_rad(float(p[1])))
	var cam: Camera3D = Camera3D.new()
	cam.fov = 40.0
	cam.near = 2.0
	cam.far = 9000.0
	add_child(cam)
	cam.global_position = target + dir * float(p[2])
	cam.look_at(target, Vector3.UP)
	cam.rotate_object_local(Vector3.RIGHT, deg_to_rad(float(p[3])))
	cam.current = true


## Copie de l'environnement de l'étape 0 (option legacy) ; par défaut on utilise Atmosphere comme main.gd.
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
	var sun: DirectionalLight3D = DirectionalLight3D.new()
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
