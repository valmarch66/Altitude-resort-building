extends Node3D
## Scène principale (étape 2) : montagne, décor, lumière de la journée de ski, caméra tactile, interface.
## Pour les captures : ALTITUDE_HOUR fixe l'heure (ex. 17.6), ALTITUDE_VIEW = "near" | "village" | "far".

const WORLD_SEED: int = 7

var heightfield: Heightfield
var rig: CameraRig
var atmosphere: Atmosphere
var hud: Hud
var village: VillageView
var ski_area: SkiArea
var build: BuildController
var forest: ForestView
var rocks: RockField


func _ready() -> void:
	# Génération en plusieurs temps : l'écran de chargement s'affiche et avance entre chaque étape.
	var loading: LoadingScreen = LoadingScreen.new()
	add_child(loading)
	loading.set_progress(0.05, "Sculpture de la montagne…")
	await _next_frame()
	heightfield = Heightfield.new(161, 12.0, WORLD_SEED)
	loading.set_progress(0.35, "Lumière du jour…")
	await _next_frame()
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	# Le relief s'éclaire par ses facettes ; ses ombres portées géantes crénelaient (ADR-004).
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var backdrop: BackdropView = BackdropView.new()
	add_child(backdrop)
	backdrop.build(heightfield)
	for child: Node in backdrop.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	loading.set_progress(0.6, "Plantation des forêts…")
	await _next_frame()
	var village_area: Rect2 = heightfield.village_rect()
	var clear: Array[Rect2] = [village_area.grow(10.0), heightfield.ski_area_rect()]
	forest = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, clear)
	rocks = RockField.new()
	add_child(rocks)
	rocks.build(heightfield, WORLD_SEED * 53, 240, clear, forest.edge_points)
	loading.set_progress(0.85, "Construction du village…")
	await _next_frame()
	village = VillageView.new()
	add_child(village)
	village.build(heightfield, village_area, WORLD_SEED * 97)
	atmosphere.window_glow_changed.connect(village.set_window_glow)

	var s: float = heightfield.world_size()
	rig = CameraRig.new()
	add_child(rig)
	rig.set_height_sampler(heightfield.height_at)
	rig.max_distance = 1900.0
	# Portrait : vue plongeante au loin (la combe se lit de bas en haut), un peu plus basse au plus près.
	# Le relief peut encore relever l'angle (CameraRig.view_is_clear) : jamais de facettes au premier plan.
	rig.pitch_far_deg = 44.0
	rig.pitch_near_deg = 32.0
	rig.bounds_min = Vector3(s * 0.2, -100.0, s * 0.15)
	rig.bounds_max = Vector3(s * 0.8, 1200.0, s * 0.95)
	_apply_start_view(village_area)
	atmosphere.attach_snowfall(rig.camera)

	hud = Hud.new()
	add_child(hud)
	hud.set_stars(0)

	var h: String = OS.get_environment("ALTITUDE_HOUR")
	atmosphere.set_hour(float(h) if h != "" else 16.9)
	village.set_window_glow(atmosphere.window_glow)
	hud.set_clock(1, int(atmosphere.hour * 60.0))
	_setup_building()
	move_child(loading, -1)
	loading.finish()


## Domaine skiable et outils de construction (étape 2).
func _setup_building() -> void:
	ski_area = SkiArea.new(heightfield)
	var build_bar: BuildBar = BuildBar.new()
	add_child(build_bar)
	build = BuildController.new()
	add_child(build)
	build.setup(heightfield, ski_area, rig, self, build_bar)
	build.money_changed.connect(hud.set_money)
	hud.tool_selected.connect(build.select_tool)
	build.exit_requested.connect(hud.clear_tool)
	hud.speed_selected.connect(func(i: int) -> void: build.time_scale = float(i))
	build.window_glow = atmosphere.window_glow
	atmosphere.window_glow_changed.connect(func(t: float) -> void: build.window_glow = t)
	build.built.connect(_on_built)
	build.money = 100000  # démo de l'étape 2 ; l'équilibrage économique vient à l'étape 3


## Une piste ou une remontée construite dégage définitivement la forêt et les rochers sur son tracé.
func _on_built(id: int) -> void:
	var p: Piste = ski_area.get_piste(id)
	if p != null:
		forest.clear_corridor(p.path, Piste.WIDTH * 0.5 + 4.0)
		rocks.clear_corridor(p.path, Piste.WIDTH * 0.5 + 4.0)
		return
	var l: Lift = ski_area.get_lift(id)
	if l != null:
		# Couloir de la ligne (câbles aller et retour + pylônes).
		var line: PackedVector3Array = Piste.resample(heightfield,
				PackedVector2Array([Vector2(l.bottom.x, l.bottom.z), Vector2(l.top.x, l.top.z)]), 10.0)
		forest.clear_corridor(line, 9.0)
		rocks.clear_corridor(line, 9.0)


## Laisse le moteur dessiner une image (affiche l'écran de chargement) avant l'étape suivante.
func _next_frame() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _apply_start_view(village_area: Rect2) -> void:
	var s: float = heightfield.world_size()
	var view: String = OS.get_environment("ALTITUDE_VIEW")
	var c: Vector2 = village_area.get_center()
	match view:
		"village":
			rig.target = Vector3(c.x, heightfield.height_at(c.x, c.y), c.y)
			rig.distance = 190.0
			rig.yaw_deg = 24.0
		"near":
			var z: float = s * 0.62
			rig.target = Vector3(s * 0.5, heightfield.height_at(s * 0.5, z), z)
			rig.distance = 420.0
			rig.yaw_deg = 10.0
		_:
			# Portrait : la combe de bas en haut, le village au-dessus de la barre d'outils.
			var zf: float = s * 0.64
			rig.target = Vector3(s * 0.5, heightfield.height_at(s * 0.5, zf), zf)
			rig.distance = 1550.0
			rig.yaw_deg = 8.0
