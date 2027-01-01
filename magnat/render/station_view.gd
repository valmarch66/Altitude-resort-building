class_name StationView
extends Node3D
## Carte 3D de Val Sorbier, esprit carte postale : relief enneigé à facettes, forêts en strates, pistes
## damées, télécabine rouge animée, routes, chapelle, et les bâtiments du jeu (un maillage par bâtiment,
## reconstruit quand son état change). Lit la simulation, ne l'écrit jamais.

const CAR_MODELS: Array[String] = ["citadine", "suv", "break", "fourgon", "citadine", "suv", "break"]
const CAR_HALF: Array[float] = [2.05, 2.35, 2.4, 2.65, 2.05, 2.35, 2.4]
const CAR_COUNT: int = 18
const FIR: Dictionary = {"foliage": [KitMesh.L_PLAIN, KitMesh.K_FOLIAGE, Color("40603c")]}
const TREE_CHUNK: float = 240.0
## Neige posée au sol (pistes, bas-côtés des routes) : prairie l'été.
const KIND_GROUND_SNOW: float = 2.25

const PISTES: Array[Dictionary] = [
	{"col": Color(0.25, 0.62, 0.30), "w": 30.0, "pts": [Vector2(-60, -960), Vector2(110, -830), Vector2(215, -650), Vector2(175, -460), Vector2(90, -310), Vector2(38, -228)]},
	{"col": Color(0.20, 0.42, 0.78), "w": 34.0, "pts": [Vector2(-82, -955), Vector2(-40, -770), Vector2(-118, -570), Vector2(-62, -390), Vector2(-28, -232)]},
	{"col": Color(0.80, 0.18, 0.18), "w": 30.0, "pts": [Vector2(-120, -940), Vector2(-262, -770), Vector2(-226, -545), Vector2(-160, -365), Vector2(-112, -238)]},
	{"col": Color(0.10, 0.10, 0.12), "w": 26.0, "pts": [Vector2(-30, -985), Vector2(30, -760), Vector2(64, -540), Vector2(70, -380), Vector2(66, -236)]},
]

const ROADS: Array[Array] = [
	[Vector2(60, 1150), Vector2(30, 700), Vector2(6, 360), Vector2(0, 150), Vector2(0, 30)],
	[Vector2(-150, -128), Vector2(150, -128), Vector2(150, 30), Vector2(-150, 30), Vector2(-150, -128)],
	[Vector2(150, -40), Vector2(232, -88), Vector2(282, -6), Vector2(270, 96)],
	[Vector2(-150, 30), Vector2(-218, 96), Vector2(-246, 170), Vector2(-228, 262)],
	[Vector2(0, 100), Vector2(120, 140), Vector2(200, 200), Vector2(272, 132)],
	[Vector2(0, -128), Vector2(0, -212)],
	[Vector2(0, 30), Vector2(0, -128)],
]

const GONDOLA_BOTTOM: Vector2 = Vector2(-8.0, -236.0)
const GONDOLA_TOP: Vector2 = Vector2(-70.0, -965.0)
const PLAZA: Vector2 = Vector2(0.0, -48.0)

var game: Game
var building_mat: ShaderMaterial   ## maillages faits en code
var kit_mat: ShaderMaterial        ## modèles du kit alpin instanciés
var tree_mat: ShaderMaterial
var road_mat: ShaderMaterial
var shafts: SunShafts
var houses: KitField
var traffic: KitField              ## voitures qui roulent
var parked: KitField
var _lamps: MultiMeshInstance3D
var cycle: DayCycle
var terrain_mat: ShaderMaterial
var _nodes: Dictionary = {}        ## id bâtiment -> MeshInstance3D
var _sig: Dictionary = {}          ## id bâtiment -> signature de l'état affiché
var _ring: MeshInstance3D
var _ring_t: float = 0.0
## Domaine skiable (pistes, remontées, skieurs) : render/ski_view.gd.
var ski: SkiView
var _ski_ver: int = -1
var _txs: PackedFloat32Array = PackedFloat32Array()   ## axes de la maille du relief (hauteur exacte des facettes)
var _tzs: PackedFloat32Array = PackedFloat32Array()
var _forest: Array[Forest] = []
var _forest_xf: Array[Array] = []
var net: Traffic                   ## réseau de voies et véhicules (render/traffic.gd)
var rail: RailView
var selected: int = -1
var _decor: PackedVector2Array = PackedVector2Array()
var summer: float = 0.0
var sun: DirectionalLight3D
var env: Environment
## Mode « Hameau » : routes de la ville, éléments posés (chapelle, places), calque des parcelles, fantôme du
## bâtiment à construire.
var _road_paths: Array[PackedVector2Array] = []
var _city_roads: MeshInstance3D
var _city_feats: MeshInstance3D
var _overlay: MeshInstance3D
var signs: Signs                               ## enseignes du village (render/signs.gd)
var _civic_signs: Array[Array] = []
var _ghost: MeshInstance3D
var _preview: MeshInstance3D
var _road_ver: int = -1
var _line_ver: int = -1
var _bus_road_ver: int = -1
var _city_ver: int = -1
var overlay_on: bool = false
var _grid_trees: Array[Transform3D] = []   ## sapins candidats dans la vallée constructible
var _grid_forest: Forest
var _meadow: Array[Array] = []               ## décor des prés (render/village_life.gd), filtré comme les sapins
var _meadow_mm: Array[MultiMeshInstance3D] = []
const CHUNK: float = 144.0
var _bmesh: Dictionary = {}        ## id bâtiment -> maillage (Hameau, bâtiments fusionnés)
var _chunks: Dictionary = {}       ## carré de 144 m -> MeshInstance3D fusionné
var _dirty_chunks: Dictionary = {}
var _ymesh: Dictionary = {}        ## id bâtiment -> abords (render/village_life.gd), fusionnés avec le quartier
var _park: Dictionary = {}         ## id bâtiment -> voitures garées (transformations monde)
var _chim: Dictionary = {}         ## id bâtiment -> sorties de fumée (monde)
var _life_dirty: bool = false
var _smoke: MultiMeshInstance3D
var _walkers: Node3D


func setup(g: Game) -> void:
	game = g
	building_mat = ShaderMaterial.new()
	building_mat.shader = load("res://render/building.gdshader") as Shader
	building_mat.set_shader_parameter("mat_a", KitLook.albedo())
	building_mat.set_shader_parameter("mat_n", KitLook.normals())
	kit_mat = KitLook.instanced_material()
	tree_mat = KitLook.tree_material()
	road_mat = ShaderMaterial.new()
	road_mat.shader = load("res://render/street/street.gdshader") as Shader
	road_mat.set_shader_parameter("mat_a", KitLook.albedo())
	road_mat.set_shader_parameter("mat_n", KitLook.normals())
	road_mat.set_shader_parameter("world", 1.0)
	road_mat.set_shader_parameter("cell", City.CELL)
	road_mat.set_shader_parameter("origin", Vector2(City.X0, City.Z0))
	traffic = KitField.new()
	parked = KitField.new()
	for f: KitField in [traffic, parked]:
		f.mat = kit_mat
		f.near_dist = 70.0
		f.near_triangles = 40000
		add_child(f)
	houses = KitField.new()
	houses.mat = kit_mat
	add_child(houses)
	_build_environment()
	City.place = g.place
	Terrain.bare = g.city == null
	_build_terrain()
	if g.city != null:
		_build_lake()
		_road_paths = _city_runs()
		_build_ski(g.city.domain, 0)
		_build_forest()
	else:
		for r: Array in ROADS:
			_road_paths.append(catmull(r, 6.0) if r.size() > 2 else _densify(PackedVector2Array([r[0], r[1]]), 6.0))
		_build_roads()
		_build_ski(_val_sorbier_domain(), 110)
		_build_decor_chalets()
		_build_forest()
		_build_plaza()
	_build_cars()
	_ring = MeshInstance3D.new()
	_ring.mesh = _ring_mesh()
	var rm: StandardMaterial3D = StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.95, 0.76, 0.36, 0.9)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.no_depth_test = false
	_ring.material_override = rm
	_ring.visible = false
	add_child(_ring)
	refresh()
	# Chaque vue reçoit les réglages de l'appareil dès sa construction, avant la première image.
	set_quality_mode(PagesSettings.quality() if quality_mode == "" else quality_mode)


func ground(x: float, z: float) -> float:
	return Terrain.height(x, z)


# =============================================================================================
# Lumière et ciel
# =============================================================================================

func _build_environment() -> void:
	cycle = DayCycle.new()
	cycle.cover = 0.75
	add_child(cycle)
	sun = cycle.sun
	env = cycle.env
	sun.directional_shadow_split_1 = 0.22
	sun.shadow_normal_bias = 3.2
	shafts = SunShafts.new()
	add_child(shafts)
	cycle.hour = _clock_hour()
	refresh_light()


## Heure du décor. Purement visuelle : la partie compte en jours et n'en dépend jamais.
const LIGHTS: Array[Array] = [["auto", "Au fil du jour"], ["day", "Matinée"], ["gold", "Soir doré"], ["night", "Nuit"]]
const FIXED_HOURS: Dictionary = {"day": 10.4, "gold": 16.5, "night": 19.4}
static var light_mode: String = ""
static var _hour_now: float = 9.4
var _light_wait: float = 0.0
var weather: Weather


static func load_light() -> void:
	var cf: ConfigFile = ConfigFile.new()
	light_mode = "auto"
	if OS.get_environment("MAGNAT_SAVE") != "off" and cf.load(Sound.SETTINGS) == OK:
		light_mode = String(cf.get_value("view", "light", "auto"))


func set_light_mode(m: String) -> void:
	light_mode = m
	if OS.get_environment("MAGNAT_SAVE") != "off":
		var cf: ConfigFile = ConfigFile.new()
		cf.load(Sound.SETTINGS)
		cf.set_value("view", "light", m)
		cf.save(Sound.SETTINGS)
	set_hour(_clock_hour())


func _clock_hour() -> float:
	if light_mode == "":
		load_light()
	return float(FIXED_HOURS.get(light_mode, _hour_now))


func set_hour(h: float) -> void:
	cycle.hour = fposmod(h, 24.0)
	refresh_light()


## Une journée de décor dure environ huit minutes, la nuit passe plus vite.
func _step_light(delta: float) -> void:
	if weather == null:
		weather = Weather.new()
		add_child(weather)
	if game != null and weather.step(delta, game.day, City.place, summer, get_viewport().get_camera_3d(), quality, cycle.hour):
		cycle.fall = weather.fall
		cycle.veil = weather.veil
		if light_mode != "auto":
			refresh_light()
	if light_mode != "auto":
		return
	var rate: float = 0.026 if _hour_now > 7.4 and _hour_now < 18.6 else 0.16
	_hour_now = fposmod(_hour_now + delta * rate, 24.0)
	_light_wait -= delta
	if _light_wait <= 0.0:
		_light_wait = 0.1
		set_hour(_hour_now)


## Applique l'heure au ciel, au soleil, aux fenêtres et aux lampes. Purement décoratif : la partie n'en dépend pas.
func refresh_light() -> void:
	cycle.apply()
	# Vallée vue de loin : l'air est plus présent que dans une rue.
	env.fog_density *= lerpf(1.25, 0.62, clampf(cycle.fall * 1.2, 0.0, 1.0))   # la neige voile les sommets, pas le village
	var mist: float = weather.mist if weather != null else 0.0
	env.fog_height = lerpf(-60.0, -9.0, mist)
	env.fog_height_density = 0.042 * mist
	if mist > 0.0:
		env.fog_light_color = env.fog_light_color.lerp(Color(0.86, 0.90, 0.97) * (1.0 - cycle.night * 0.8), mist * 0.6)
	env.tonemap_exposure *= lerpf(0.80, 1.12, summer)
	var n: float = cycle.night
	var rooms: float = cycle.lit_rooms()
	RenderingServer.global_shader_parameter_set("near_night", n)
	RenderingServer.global_shader_parameter_set("bounce", cycle.bounce())
	kit_mat.set_shader_parameter("night", n)
	kit_mat.set_shader_parameter("lit", rooms)
	kit_mat.set_shader_parameter("cover", cycle.cover)
	tree_mat.set_shader_parameter("cover", cycle.cover)
	var sd: Vector3 = DayCycle.sun_dir(cycle.hour)
	if terrain_mat != null:
		terrain_mat.set_shader_parameter("graze", clampf(maxf(sd.y, 0.25 if n > 0.5 else 0.0) * 3.0, 0.54, 1.10))
	Forest.season(cycle.cover, sd, lerpf(0.55, 0.78, clampf(cycle.cover * 1.4, 0.0, 1.0)) * clampf(sd.y * 6.0, 0.0, 1.0) * (1.0 - n) * (1.0 - clampf(cycle.fall * 1.2, 0.0, 1.0) * 0.8))
	building_mat.set_shader_parameter("night", n)
	building_mat.set_shader_parameter("lit", rooms)
	road_mat.set_shader_parameter("night", n)
	road_mat.set_shader_parameter("cover", cycle.cover)
	road_mat.set_shader_parameter("rainy", clampf(cycle.fall * 1.5, 0.0, 1.0) * smoothstep(0.35, 0.5, summer))
	if _smoke != null:
		_tint_smoke()
	shafts.set_light(cycle, lerpf(0.85, 0.22, summer))
	_place_shafts()


func _tint_smoke() -> void:
	((_smoke.multimesh.mesh as QuadMesh).material as ShaderMaterial).set_shader_parameter("smoke_col", Color("aab2c4").lerp(Color("6a7599"), cycle.night))


var _block_ver: int = 0


## Les rayons passent entre les bâtiments du jeu : obstacles et points candidats le long des rues.
func _place_shafts() -> void:
	if not shafts.visible or _road_paths.is_empty() or game.buildings.is_empty():
		return
	var blocks: Array[Vector4] = []
	for b: Building in game.buildings:
		if not b.kind in ["plot", "site", "gone"]:
			blocks.append(Vector4(b.x, b.z, maxf(b.w, b.d) * 0.5, top_of(b).y - _pad_height(b) - 2.0))
	var spots: PackedVector3Array = PackedVector3Array()
	for path: PackedVector2Array in _road_paths:
		var run: PackedVector2Array = _densify(path, 5.0)
		for i: int in range(1, run.size()):
			var d: Vector2 = (run[i] - run[i - 1]).normalized()
			for off: float in [0.0, 11.0, -11.0]:
				var p: Vector2 = run[i] + Vector2(-d.y, d.x) * off
				spots.append(Vector3(p.x, Terrain.height(p.x, p.y), p.y))
	shafts.place(DayCycle.sun_dir(cycle.hour), blocks, spots, _block_ver * 100 + blocks.size(), 2.0, 52.0, 90)


## Portée des ombres ajustée à la hauteur de la caméra : de près, toute la résolution sert au village
## (bords nets, pas de crénelage) ; de loin, elles couvrent la vue.
func _fit_shadows() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or sun == null:
		return
	var cp: Vector3 = cam.global_position
	var above: float = cp.y - Terrain.height(cp.x, cp.z)
	var want: float = clampf(above * 3.4, 150.0, 820.0) * (0.6 if quality == 0 else 1.0)
	if absf(want - sun.directional_shadow_max_distance) > 12.0:
		sun.directional_shadow_max_distance = want


## Niveau de détail : 2 complet, 1 équilibré, 0 économe. Baissé tout seul si l'appareil n'arrive pas à suivre.
var quality: int = 2
var _frames: int = 0
var _span: float = 0.0
var _slow: int = 0


func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	houses.near_triangles = [70000, 150000, 240000][quality]
	houses.near_dist = [75.0, 120.0, 150.0][quality]
	# Les modèles « _x » sont faits pour les ombres et l'horizon : vus de plus près, volets et fenêtres s'y déforment.
	houses.far_dist = [420.0, 650.0, 900.0][quality]
	parked.far_dist = [110.0, 170.0, 240.0][quality]
	traffic.far_dist = parked.far_dist
	shafts.multimesh.visible_instance_count = -1 if quality == 2 else 0
	var vp: Viewport = get_viewport()
	vp.msaa_3d = [Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	if OS.has_feature("web") or as_phone:
		RenderingServer.directional_shadow_atlas_set_size([1536, 2048, 2048][quality], true)
	_apply_scale()
	houses.touch()


var _scale0: float = 1.0
var _fine: float = 1.0      ## réglage fin de la netteté, ajusté en continu selon la vitesse


## Netteté de la scène 3D : un nombre de points à calculer, pas une fraction de l'écran (un iPhone en affiche trois millions).
## Jamais sous 62 % de l'écran : en dessous, l'image devient pixelisée et le gain de vitesse ne le vaut pas.
func _apply_scale() -> void:
	var vp: Viewport = get_viewport()
	var px: float = maxf(1.0, float(vp.get_visible_rect().size.x * vp.get_visible_rect().size.y))
	if vp is Window:
		px = maxf(1.0, float((vp as Window).size.x) * float((vp as Window).size.y))
	var want: float = [1500000.0, 2200000.0, 3400000.0][quality] * _fine
	vp.scaling_3d_scale = clampf(sqrt(want / px), 0.62, 1.0) * _scale0


static var as_phone: bool = false    ## captures aux réglages d'un téléphone (tools/capture.gd)


static func on_phone() -> bool:
	return as_phone or OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile")


## La vue affichée. Au lancement et en voyage, la nouvelle vue arrive avant que l'ancienne ne parte : seule la dernière
## rend son réglage d'origine à la fenêtre, sinon le téléphone repassait en pleine définition.
static var _live: StationView
static var _scale_home: float = -1.0


func _enter_tree() -> void:
	if _live == null or not is_instance_valid(_live):
		_scale_home = get_viewport().scaling_3d_scale
	_scale0 = _scale_home
	_live = self


func _exit_tree() -> void:
	if _live == self:
		get_viewport().scaling_3d_scale = _scale0
		_live = null


static var quality_mode: String = ""
static var _learnt: int = -1      ## palier trouvé pour cet appareil, gardé d'une ouverture à l'autre


## Paliers du mode automatique : niveau de détail, part de netteté.
const STEPS: Array[Array] = [[2, 1.0], [1, 1.0], [1, 0.8], [0, 1.0], [0, 0.82]]
var _step: int = 0
var _tries: int = 0


## « auto » : équilibrée sur téléphone, complète sur ordinateur, puis ajustée à la vitesse ; sinon le choix du joueur est tenu.
func set_quality_mode(m: String) -> void:
	quality_mode = m
	_fine = 1.0
	if m != "auto":
		set_quality(int(m))
		return
	if _learnt < 0:
		var cf: ConfigFile = ConfigFile.new()
		_learnt = 1 if on_phone() else 0
		if OS.has_feature("web") and OS.get_environment("MAGNAT_SAVE") != "off" and cf.load(Sound.SETTINGS) == OK:
			_learnt = clampi(int(cf.get_value("view", "step", _learnt)), _learnt, STEPS.size() - 1)
	_go_step(_learnt)


func _go_step(k: int) -> void:
	_step = clampi(k, 0, STEPS.size() - 1)
	_fine = float(STEPS[_step][1])
	set_quality(int(STEPS[_step][0]))


func _keep_step() -> void:
	_learnt = _step
	if OS.get_environment("MAGNAT_SAVE") == "off":
		return
	var cf: ConfigFile = ConfigFile.new()
	cf.load(Sound.SETTINGS)
	cf.set_value("view", "step", _step)
	cf.save(Sound.SETTINGS)


## Vitesse mesurée toutes les deux secondes. Les huit premières secondes ne comptent pas (chargement), ni les images de plus
## de 120 ms. iOS bride lui-même l'affichage à 30 images par seconde (économie d'énergie, page intégrée avant le premier
## toucher) : 30 images régulières ne sont donc PAS une lenteur, et ne coûtent plus de netteté.
func _watch_speed(delta: float) -> void:
	if not OS.has_feature("web") or quality_mode != "auto" or not is_visible_in_tree():
		return
	_age += delta
	if _age < 8.0:
		return
	if delta < 0.12:
		_frames += 1
		_span += delta
	if _span < 2.0:
		return
	var fps: float = float(_frames) / _span
	_frames = 0
	_span = 0.0
	if fps < 27.0:
		_slow += 1
		_good = 0
	else:
		_slow = 0
		_good += 1
	if _slow >= 3 and _step < STEPS.size() - 1:
		_slow = 0
		_go_step(_step + 1)
		_keep_step()
	elif _good >= 15 and _step > (1 if on_phone() else 0) and _tries < 1 and fps > 50.0:
		_good = 0
		_tries += 1
		_go_step(_step - 1)
		_keep_step()


var _good: int = 0
var _age: float = 0.0


## Prépare les matières derrière l'écran de chargement : tout ce qui existe est dessiné une fois, visible ou non.
## Sans cela, le téléphone les prépare une par une pendant la descente vers le village, et l'image s'arrête à chaque fois.
func warm(on: bool) -> void:
	if on:
		_warmed.clear()
		var todo: Array[Node] = [self]
		while not todo.is_empty():
			var n: Node = todo.pop_back()
			todo.append_array(n.get_children())
			var v: Node3D = n as Node3D
			if v == null or v == self:
				continue
			var g: GeometryInstance3D = v as GeometryInstance3D
			_warmed.append([v, v.visible, g.extra_cull_margin if g != null else 0.0])
			v.visible = true
			if g != null:
				g.extra_cull_margin = 9000.0
		return
	for e: Array in _warmed:
		if is_instance_valid(e[0]):
			(e[0] as Node3D).visible = bool(e[1])
			if e[0] is GeometryInstance3D:
				(e[0] as GeometryInstance3D).extra_cull_margin = float(e[2])
	_warmed.clear()


var _warmed: Array[Array] = []


## Couleurs du mois (0 = janvier) : automne roux de septembre à novembre, printemps tendre d'avril à juin.
const AUTUMN: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.10, 0.55, 1.0, 0.8, 0.0]
const SPRING: Array[float] = [0.0, 0.0, 0.0, 0.4, 1.0, 0.45, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var month: int = -1


func set_month(m: int) -> void:
	if m == month:
		return
	month = m
	Forest.month(m)
	terrain_mat.set_shader_parameter("autumn", AUTUMN[m])
	terrain_mat.set_shader_parameter("spring", SPRING[m])


## 0 : neige partout ; vers 0,55 (mai et octobre) : village vert ou roux sous des versants blancs ; 1 : alpage, neige aux sommets.
func set_summer(v: float) -> void:
	summer = clampf(v, 0.0, 1.0)
	building_mat.set_shader_parameter("summer", summer)
	road_mat.set_shader_parameter("summer", smoothstep(0.30, 0.55, summer))
	cycle.cover = 0.75 * (1.0 - smoothstep(0.25, 0.55, summer))
	refresh_light()
	terrain_mat.set_shader_parameter("snowline", lerpf(-420.0, 95.0, summer / 0.55) if summer < 0.55 and summer > 0.0 else (-9999.0 if summer <= 0.0 else lerpf(95.0, 260.0, (summer - 0.55) / 0.45)))
	if _water != null:
		(_water.material_override as ShaderMaterial).set_shader_parameter("summer", smoothstep(0.05, 0.50, summer))
	if _walkers != null:
		VillageLife.walkers_season(_walkers, summer)
		if street_props != null:
			street_props.season(summer)
	if ski != null:
		ski.set_summer(summer)


# =============================================================================================
# Relief
# =============================================================================================

func _build_terrain() -> void:
	var x0: float = -1500.0
	var z0: float = -1600.0
	var x1: float = 1500.0
	var z1: float = 1300.0
	# Maille fine au village, plus large au loin ; maillage indexé à normales lissées (plus de facettes) :
	# le détail fin vient du shader (bosses de neige), pas de la géométrie.
	var xs: PackedFloat32Array = _axis(x0, x1, 420.0, 10.0, 34.0)
	var zs: PackedFloat32Array = _axis(z0, z1, 420.0, 10.0, 34.0, -60.0)
	_txs = xs
	_tzs = zs
	var nx: int = xs.size()
	var nz: int = zs.size()
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	for zi: int in nz:
		for xi: int in nx:
			var x: float = xs[xi]
			var z: float = zs[zi]
			var h: float = Terrain.height(x, z)
			verts[zi * nx + xi] = Vector3(x, h, z)
			# Normale analytique lissée : écart proportionnel à la maille pour gommer le bruit des facettes.
			var e: float = clampf(_cell(xs, xi) * 0.75, 3.0, 18.0)
			var hx: float = Terrain.height(x + e, z) - Terrain.height(x - e, z)
			var hz: float = Terrain.height(x, z + e) - Terrain.height(x, z - e)
			norms[zi * nx + xi] = Vector3(-hx, 2.0 * e, -hz).normalized()
			# Creux plus sombres, crêtes plus claires (occlusion douce peinte dans les sommets).
			var r: float = 26.0
			var lap: float = (Terrain.height(x + r, z) + Terrain.height(x - r, z) + Terrain.height(x, z + r) + Terrain.height(x, z - r)) * 0.25 - h
			var cav: float = clampf(1.0 - lap * 0.010, 0.86, 1.0)
			cols[zi * nx + xi] = Color(cav, cav, cav)
	var idx: PackedInt32Array = PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var w: int = 0
	for zi: int in nz - 1:
		for xi: int in nx - 1:
			var a: int = zi * nx + xi
			var b: int = a + 1
			var c: int = a + nx + 1
			var d: int = a + nx
			# Diagonale choisie selon le relief (la plus courte en hauteur) : arêtes moins visibles.
			if absf(verts[a].y - verts[c].y) <= absf(verts[b].y - verts[d].y):
				idx[w] = a; idx[w + 1] = b; idx[w + 2] = c
				idx[w + 3] = a; idx[w + 4] = c; idx[w + 5] = d
			else:
				idx[w] = a; idx[w + 1] = b; idx[w + 2] = d
				idx[w + 3] = b; idx[w + 4] = c; idx[w + 5] = d
			w += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://render/terrain.gdshader") as Shader
	terrain_mat.set_shader_parameter("mat_n", KitLook.normals())
	terrain_mat.set_shader_parameter("snow_tex", load("res://assets/street/neige.webp") as Texture2D)
	terrain_mat.set_shader_parameter("rock_tex", load("res://assets/street/rock.webp") as Texture2D)
	mesh.surface_set_material(0, terrain_mat)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Eau du lac : bleue l'été, prise par la glace et la neige en hiver.
var _water: MeshInstance3D


func _build_lake() -> void:
	var l: Vector4 = City.LAKES[game.place]
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y: float = Terrain.lake_level()
	for i: int in 48:
		var a: float = TAU * float(i) / 48.0
		var b: float = TAU * float(i + 1) / 48.0
		for q: Vector2 in [Vector2.ZERO, Vector2(cos(a), sin(a)), Vector2(cos(b), sin(b))]:
			st.set_normal(Vector3.UP)
			st.set_uv(q)
			st.add_vertex(Vector3(l.x + q.x * l.z * 1.08, y, l.y + q.y * l.w * 1.08))
	_water = MeshInstance3D.new()
	_water.mesh = st.commit()
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://render/lake.gdshader") as Shader
	_water.material_override = m
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)


## Hauteur exacte de la surface affichée du relief (mêmes facettes et même choix de diagonale que le maillage) :
## pistes, gares et pylônes s'y posent sans flotter ni s'enfoncer.
func surface_height(x: float, z: float) -> float:
	if _txs.size() < 2:
		return Terrain.height(x, z)
	var xi: int = clampi(_txs.bsearch(x) - 1, 0, _txs.size() - 2)
	var zi: int = clampi(_tzs.bsearch(z) - 1, 0, _tzs.size() - 2)
	var x0: float = _txs[xi]
	var x1: float = _txs[xi + 1]
	var z0: float = _tzs[zi]
	var z1: float = _tzs[zi + 1]
	var tx: float = clampf((x - x0) / (x1 - x0), 0.0, 1.0)
	var tz: float = clampf((z - z0) / (z1 - z0), 0.0, 1.0)
	var ha: float = Terrain.height(x0, z0)
	var hb: float = Terrain.height(x1, z0)
	var hc: float = Terrain.height(x1, z1)
	var hd: float = Terrain.height(x0, z1)
	if absf(ha - hc) <= absf(hb - hd):
		if tx >= tz:
			return ha + (hb - ha) * tx + (hc - hb) * tz
		return ha + (hd - ha) * tz + (hc - hd) * tx
	if tx + tz <= 1.0:
		return ha + (hb - ha) * tx + (hd - ha) * tz
	return hc + (hd - hc) * (1.0 - tx) + (hb - hc) * (1.0 - tz)


static func _cell(xs: PackedFloat32Array, i: int) -> float:
	return xs[mini(i + 1, xs.size() - 1)] - xs[maxi(i - 1, 0)]


func _axis(a: float, b: float, near: float, fine: float, coarse: float, centre: float = 0.0) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var v: float = a
	while v < b:
		out.append(v)
		var dd: float = absf(v - centre)
		v += fine if dd < near else lerpf(fine, coarse, clampf((dd - near) / 500.0, 0.0, 1.0))
	out.append(b)
	return out


# =============================================================================================
# Routes, pistes, place
# =============================================================================================

static func catmull(pts: Array, step: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var n: int = pts.size()
	for i: int in n - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, n - 1)]
		var seg: int = maxi(1, int(p1.distance_to(p2) / step))
		for s: int in seg:
			var t: float = float(s) / float(seg)
			var t2: float = t * t
			var t3: float = t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[n - 1])
	return out


func _ribbon(k: MeshKit, path: PackedVector2Array, width: float, lift: float, col: Color, kind: float, edge: Color = Color(0, 0, 0, 0)) -> void:
	var prev_l: Vector3
	var prev_r: Vector3
	for i: int in path.size():
		var p: Vector2 = path[i]
		var dir: Vector2 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var nrm: Vector2 = Vector2(-dir.y, dir.x)
		var lp: Vector2 = p + nrm * width * 0.5
		var rp: Vector2 = p - nrm * width * 0.5
		var l: Vector3 = Vector3(lp.x, Terrain.height(lp.x, lp.y) + lift, lp.y)
		var r: Vector3 = Vector3(rp.x, Terrain.height(rp.x, rp.y) + lift, rp.y)
		if i > 0:
			k.quad(prev_l, l, r, prev_r, col, kind, Vector3.UP)
			if edge.a > 0.0:
				var el0: Vector3 = prev_l.lerp(prev_r, 0.04)
				var el1: Vector3 = l.lerp(r, 0.04)
				k.quad(prev_l + Vector3.UP * 0.05, l + Vector3.UP * 0.05, el1 + Vector3.UP * 0.05, el0 + Vector3.UP * 0.05, edge, MeshKit.KIND_PLAIN, Vector3.UP)
				var er0: Vector3 = prev_r.lerp(prev_l, 0.04)
				var er1: Vector3 = r.lerp(l, 0.04)
				k.quad(er0 + Vector3.UP * 0.05, er1 + Vector3.UP * 0.05, r + Vector3.UP * 0.05, prev_r + Vector3.UP * 0.05, edge, MeshKit.KIND_PLAIN, Vector3.UP)
		prev_l = l
		prev_r = r


func _add_mesh(k: MeshKit, shadows: bool) -> MeshInstance3D:
	var mesh: ArrayMesh = k.commit()
	if mesh.get_surface_count() > 0:       # rien à dessiner : aucun chantier public, aucun arrêt
		mesh.surface_set_material(0, building_mat)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_roads() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts: Array[Transform3D] = []
	for n: int in ROADS.size():
		var r: Array = ROADS[n]
		var path: PackedVector2Array = catmull(r, 6.0) if r.size() > 2 else _densify(PackedVector2Array([r[0], r[1]]), 6.0)
		_street_strip(st, path, 0.36 + 0.025 * float(n))
		var acc: float = 0.0
		for i: int in range(1, path.size()):
			acc += path[i].distance_to(path[i - 1])
			if acc > 46.0:
				acc = 0.0
				var dir: Vector2 = (path[i] - path[i - 1]).normalized()
				var p: Vector2 = path[i] + Vector2(-dir.y, dir.x) * 5.0
				posts.append(Transform3D(Basis.from_scale(Vector3.ONE * 1.15), Vector3(p.x, Terrain.height(p.x, p.y) + 0.4, p.y)))
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	road_mat.set_shader_parameter("world", 0.0)
	road_mat.set_shader_parameter("cell", 46.0)
	mi.material_override = road_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_set_lamps(posts)


## Chaussée, bordures, trottoirs et bourrelets de neige le long d'un tracé courbe (matière de la rue témoin).
func _street_strip(st: SurfaceTool, path: PackedVector2Array, lift: float) -> void:
	var prof: Array[Vector2] = [Vector2(-7.9, -0.5), Vector2(-7.1, 0.42), Vector2(-6.5, 0.62), Vector2(-5.85, 0.14), Vector2(-5.7, 0.10), Vector2(-3.51, 0.10), Vector2(-3.24, 0.0), Vector2(0.0, 0.0),
		Vector2(3.24, 0.0), Vector2(3.51, 0.10), Vector2(5.7, 0.10), Vector2(5.85, 0.14), Vector2(6.5, 0.62), Vector2(7.1, 0.42), Vector2(7.9, -0.5)]
	var along: float = 0.0
	var rows: Array[PackedVector3Array] = []
	var dists: PackedFloat32Array = PackedFloat32Array()
	for i: int in path.size():
		var dir: Vector2 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var nrm: Vector2 = Vector2(-dir.y, dir.x)
		if i > 0:
			along += path[i].distance_to(path[i - 1])
		var row: PackedVector3Array = PackedVector3Array()
		var swell: float = 0.75 + 0.35 * sin(along * 0.31) + 0.2 * sin(along * 0.83)
		for e: Vector2 in prof:
			var q: Vector2 = path[i] + nrm * e.x
			row.append(Vector3(q.x, Terrain.height(q.x, q.y) + lift + (e.y * swell if absf(e.x) > 6.0 and absf(e.x) < 7.5 else e.y), q.y))
		rows.append(row)
		dists.append(along)
	for i: int in range(1, rows.size()):
		for j: int in prof.size() - 1:
			var quad: Array[Vector2i] = [Vector2i(i - 1, j), Vector2i(i, j), Vector2i(i, j + 1), Vector2i(i - 1, j), Vector2i(i, j + 1), Vector2i(i - 1, j + 1)]
			for v: Vector2i in quad:
				var across: Vector3 = rows[v.x][mini(v.y + 1, prof.size() - 1)] - rows[v.x][maxi(v.y - 1, 0)]
				var ahead: Vector3 = rows[mini(v.x + 1, rows.size() - 1)][v.y] - rows[maxi(v.x - 1, 0)][v.y]
				var nn: Vector3 = ahead.cross(across).normalized()
				st.set_normal(nn if nn.y > 0.0 else -nn)
				st.set_uv(Vector2(prof[v.y].x, dists[v.x]))
				st.add_vertex(rows[v.x][v.y])


func _densify(path: PackedVector2Array, step: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in path.size() - 1:
		var n: int = maxi(1, int(path[i].distance_to(path[i + 1]) / step))
		for s: int in n:
			out.append(path[i].lerp(path[i + 1], float(s) / float(n)))
	out.append(path[path.size() - 1])
	return out



func _build_plaza() -> void:
	var k: MeshKit = MeshKit.new()
	var y: float = Terrain.height(PLAZA.x, PLAZA.y)
	# Place pavée enneigée.
	var n: int = 24
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var c: Vector3 = Vector3(PLAZA.x, y + 0.4, PLAZA.y)
		k.tri(c, c + Vector3(cos(a0), 0.0, sin(a0)) * 24.0, c + Vector3(cos(a1), 0.0, sin(a1)) * 24.0, Color(0.80, 0.77, 0.73), MeshKit.KIND_PLAIN, Vector3.UP)
	# Chapelle : nef crépie sur soubassement de pierre, toit épais enneigé, baies cintrées éclairées, clocher à bulbe.
	var base: Vector3 = Vector3(PLAZA.x - 6.0, y, PLAZA.y - 6.0)
	var wall_c: Color = Color(0.93, 0.90, 0.84)
	k.box(base + Vector3(0.0, 2.0, 0.0), Vector3(4.5, 5.0, 8.0), wall_c)
	k.box(base + Vector3(0.0, 0.1, 0.0), Vector3(4.62, 1.2, 8.12), BuildingMesh.STONE)
	k.tri(base + Vector3(-4.5, 7.0, 8.0), base + Vector3(4.5, 7.0, 8.0), base + Vector3(0.0, 10.5, 8.0), wall_c, MeshKit.KIND_PLAIN, Vector3.BACK)
	k.tri(base + Vector3(-4.5, 7.0, -8.0), base + Vector3(4.5, 7.0, -8.0), base + Vector3(0.0, 10.5, -8.0), wall_c, MeshKit.KIND_PLAIN, Vector3.FORWARD)
	var saved: Transform3D = k.xform
	k.xform = Transform3D(Basis.IDENTITY, base)
	Chalet.snow_roof(k, 5.3, 8.7, 10.5, 3.5 / 4.5, 0.25, 0.7, BuildingMesh.ROOF, 51, BuildingMesh.WOOD_DARK)
	for sx: float in [-1.0, 1.0]:
		for wz: float in [-4.5, 0.0, 4.5]:
			var wp: Vector3 = Vector3(sx * 4.55, 3.4, wz)
			k.box(wp, Vector3(0.05, 1.1, 0.55), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
			k.tri(wp + Vector3(sx * 0.0, 1.1, -0.55), wp + Vector3(0.0, 1.1, 0.55), wp + Vector3(0.0, 1.65, 0.0), BuildingMesh.GLASS, MeshKit.KIND_GLOW, Vector3(sx, 0, 0))
			k.box(wp + Vector3(sx * 0.03, -1.2, 0.0), Vector3(0.08, 0.08, 0.7), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	k.xform = saved
	var tower: Vector3 = base + Vector3(0.0, 0.0, 10.5)
	k.box(tower + Vector3(0.0, 7.0, 0.0), Vector3(2.4, 7.0, 2.4), wall_c)
	k.box(tower + Vector3(0.0, 0.6, 0.0), Vector3(2.52, 1.6, 2.52), BuildingMesh.STONE)
	k.box(tower + Vector3(0.0, 1.5, 2.45), Vector3(0.8, 1.5, 0.05), Color(0.36, 0.22, 0.14))
	k.box(tower + Vector3(0.0, 3.2, 2.47), Vector3(0.9, 0.12, 0.08), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	# Cadran éclairé et abat-sons.
	k.box(tower + Vector3(0.0, 10.4, 2.42), Vector3(0.95, 0.95, 0.04), Color(0.95, 0.85, 0.6), MeshKit.KIND_GLOW)
	k.box(tower + Vector3(0.0, 10.4, 2.46), Vector3(0.06, 0.6, 0.02), Color(0.15, 0.13, 0.12))
	for f: Vector3 in [Vector3(0, 0, 2.43), Vector3(0, 0, -2.43), Vector3(2.43, 0, 0), Vector3(-2.43, 0, 0)]:
		var sz: Vector3 = Vector3(0.6, 0.9, 0.04) if f.x == 0.0 else Vector3(0.04, 0.9, 0.6)
		k.box(tower + Vector3(0.0, 12.6, 0.0) + f, sz, Color(0.22, 0.19, 0.17))
	k.box(tower + Vector3(0.0, 14.1, 0.0), Vector3(2.75, 0.15, 2.75), BuildingMesh.STONE_DARK)
	k.box(tower + Vector3(0.0, 14.6, 0.0), Vector3(2.7, 0.4, 2.7), Color(0.30, 0.38, 0.32))
	k.box(tower + Vector3(0.0, 15.05, 0.0), Vector3(2.75, 0.1, 2.75), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	k.box(tower + Vector3(0.0, 16.0, 0.0), Vector3(1.4, 0.9, 1.4), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 16.6, 0.0), Vector3(1.75, 0.5, 1.75), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 17.15, 0.0), Vector3(1.8, 0.1, 1.8), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	k.box(tower + Vector3(0.0, 17.8, 0.0), Vector3(1.1, 0.6, 1.1), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 18.8, 0.0), Vector3(0.45, 0.5, 0.45), Color(0.32, 0.42, 0.36))
	k.box(tower + Vector3(0.0, 19.4, 0.0), Vector3(0.22, 0.22, 0.22), BuildingMesh.BRASS)
	k.box(tower + Vector3(0.0, 20.4, 0.0), Vector3(0.06, 0.9, 0.06), BuildingMesh.BRASS)
	k.box(tower + Vector3(0.0, 20.6, 0.0), Vector3(0.4, 0.05, 0.05), BuildingMesh.BRASS)
	k.box(base + Vector3(0.0, 1.6, 8.05), Vector3(1.0, 1.6, 0.05), Color(0.36, 0.22, 0.14))
	# Grand sapin de Noël décoré.
	var tree: Vector3 = Vector3(PLAZA.x + 9.0, y + 0.4, PLAZA.y + 6.0)
	_small_tree(k, tree, 3.0, true)
	for j: int in 14:
		var a: float = float(j) * 2.4
		var hh: float = 1.8 + float(j) * 0.42
		var rr: float = 3.2 * (1.0 - (hh - 1.5) / 8.5)
		k.box(tree + Vector3(cos(a) * rr, hh, sin(a) * rr), Vector3(0.16, 0.16, 0.16), Color(1.0, 0.5, 0.3) if j % 3 == 0 else BuildingMesh.GLASS, MeshKit.KIND_GLOW)
	_plaza_market(k, y)
	_add_mesh(k, true)


## Place du village façon marché de Noël : mâts à lanternes reliés par des guirlandes, chalets d'échoppes,
## bancs, tas de bois.
func _plaza_market(k: MeshKit, y: float) -> void:
	var c: Vector3 = Vector3(PLAZA.x, y + 0.4, PLAZA.y)
	var posts: Array[Vector3] = []
	for i: int in 12:
		var a: float = TAU * (float(i) + 0.5) / 12.0
		var p: Vector3 = c + Vector3(cos(a), 0.0, sin(a)) * 22.5
		if absf(p.x - PLAZA.x) < 6.0:
			continue   # passage de la route
		if p.x < PLAZA.x - 1.0 and p.z < PLAZA.y + 2.0 and p.z > PLAZA.y - 20.0:
			continue   # chapelle
		posts.append(p)
		k.box(p + Vector3(0.0, 2.2, 0.0), Vector3(0.1, 2.4, 0.1), Color(0.18, 0.20, 0.22))
		k.box(p + Vector3(0.0, 4.7, 0.0), Vector3(0.2, 0.26, 0.2), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
		k.box(p + Vector3(0.0, 5.02, 0.0), Vector3(0.28, 0.07, 0.28), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	var tree_top: Vector3 = Vector3(PLAZA.x + 9.0, y + 8.0, PLAZA.y + 6.0)
	for i2: int in posts.size():
		var a0: Vector3 = posts[i2] + Vector3(0.0, 4.3, 0.0)
		var nxt: Vector3 = posts[(i2 + 1) % posts.size()] + Vector3(0.0, 4.3, 0.0)
		if a0.distance_to(nxt) < 14.0:
			_festoon(k, a0, nxt, 0.9)
		if posts[i2].x > PLAZA.x and i2 % 2 == 0:
			_festoon(k, a0, tree_top, 0.6)
	# Échoppes du marché (petits chalets de bois au comptoir éclairé).
	for st: Vector3 in [Vector3(17.0, 0.0, -2.0), Vector3(15.5, 0.0, -13.0), Vector3(-15.0, 0.0, 12.0), Vector3(8.0, 0.0, 17.0)]:
		var p2: Vector3 = c + st
		var rot: float = atan2(-st.x, -st.z)
		var saved: Transform3D = k.xform
		k.xform = Transform3D(Basis(Vector3.UP, rot), p2)
		k.box(Vector3(0.0, 1.2, 0.0), Vector3(1.6, 1.2, 1.1), Color(0.50, 0.33, 0.20))
		k.box(Vector3(0.0, 1.15, 1.12), Vector3(1.3, 0.45, 0.04), BuildingMesh.GLASS, MeshKit.KIND_GLOW)
		k.box(Vector3(0.0, 0.72, 1.3), Vector3(1.4, 0.06, 0.25), BuildingMesh.WOOD_DARK)
		k.quad(Vector3(-1.9, 2.4, -1.4), Vector3(1.9, 2.4, -1.4), Vector3(1.9, 3.2, 0.0), Vector3(-1.9, 3.2, 0.0), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, -1))
		k.quad(Vector3(-1.9, 2.4, 1.5), Vector3(1.9, 2.4, 1.5), Vector3(1.9, 3.2, 0.0), Vector3(-1.9, 3.2, 0.0), BuildingMesh.SNOW, MeshKit.KIND_SNOW, Vector3(0, 1, 1))
		k.tri(Vector3(-1.6, 2.4, -1.1), Vector3(-1.6, 2.4, 1.1), Vector3(-1.6, 3.1, 0.0), Color(0.50, 0.33, 0.20), MeshKit.KIND_PLAIN, Vector3.LEFT)
		k.tri(Vector3(1.6, 2.4, -1.1), Vector3(1.6, 2.4, 1.1), Vector3(1.6, 3.1, 0.0), Color(0.50, 0.33, 0.20), MeshKit.KIND_PLAIN, Vector3.RIGHT)
		BuildingMesh._garland(k, Vector3(-1.8, 2.3, 1.55), Vector3(1.8, 2.3, 1.55), 0.2, Vector3.BACK)
		k.xform = saved
	# Bancs autour du sapin.
	var tree: Vector3 = Vector3(PLAZA.x + 9.0, y + 0.4, PLAZA.y + 6.0)
	for bi: int in 3:
		var a2: float = PI * 0.25 + TAU * float(bi) / 3.0
		var bp: Vector3 = tree + Vector3(cos(a2), 0.0, sin(a2)) * 5.2
		var saved2: Transform3D = k.xform
		k.xform = Transform3D(Basis(Vector3.UP, -a2 + PI * 0.5), bp)
		k.box(Vector3(0.0, 0.45, 0.0), Vector3(0.9, 0.05, 0.22), BuildingMesh.WOOD)
		k.box(Vector3(0.0, 0.8, -0.22), Vector3(0.9, 0.18, 0.03), BuildingMesh.WOOD)
		k.box(Vector3(0.0, 0.52, 0.0), Vector3(0.85, 0.03, 0.2), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
		for lx: float in [-0.75, 0.75]:
			k.box(Vector3(lx, 0.22, 0.0), Vector3(0.05, 0.22, 0.2), Color(0.18, 0.20, 0.22))
		k.xform = saved2


## Guirlande d'ampoules entre deux points (feston), ampoules en petits cubes visibles de partout.
static func _festoon(k: MeshKit, a: Vector3, b: Vector3, sag: float) -> void:
	var n: int = maxi(3, int(a.distance_to(b) / 0.9))
	for i: int in n + 1:
		var t: float = float(i) / float(n)
		var p: Vector3 = a.lerp(b, t) - Vector3(0.0, sin(t * PI) * sag, 0.0)
		k.box(p, Vector3(0.08, 0.08, 0.08), BuildingMesh.GLASS, MeshKit.KIND_GLOW)


# =============================================================================================
# Chalets d'ambiance (non achetables) qui remplissent le village
# =============================================================================================

func _build_decor_chalets() -> void:
	var rng: SimRng = SimRng.new(9090)
	var k: MeshKit = MeshKit.new()
	var road_paths: Array[PackedVector2Array] = []
	for r: Array in ROADS:
		road_paths.append(_densify(catmull(r, 12.0) if r.size() > 2 else PackedVector2Array([r[0], r[1]]), 8.0))
	var tries: int = 0
	while _decor.size() < 62 and tries < 5000:
		tries += 1
		var p: Vector2 = Vector2(rng.range_float(-340.0, 330.0), rng.range_float(-200.0, 300.0))
		if p.x > 100.0 and p.y > 110.0 and p.x < 300.0:
			continue  # clairières constructibles des Bois
		if _near_roads(p, road_paths, 13.0) or p.distance_to(PLAZA) < 36.0:
			continue
		var bad: bool = false
		for b: Building in game.buildings:
			var r2: float = maxf(b.w, b.d) * 0.6 + 16.0
			if b.kind in ["chalet", "chalet_luxe", "ferme"]:
				r2 = 26.0
			if Vector2(b.x, b.z).distance_to(p) < r2:
				bad = true
				break
		for q: Vector2 in _decor:
			if q.distance_to(p) < 26.0:
				bad = true
				break
		if bad:
			continue
		# Proche d'une route : les chalets se serrent le long des rues.
		if not _near_roads(p, road_paths, 48.0):
			continue
		_decor.append(p)
		var c: Chalet = Chalet.random(rng, rng.range_int(0, 1))
		c.foundation = 3.0
		var y: float = Terrain.height(p.x, p.y)
		for o: Vector2 in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
			y = minf(y, Terrain.height(p.x + o.x, p.y + o.y))
		var face: float = _face_road(p, road_paths)
		var at: Transform3D = Transform3D(Basis(Vector3.UP, face), Vector3(p.x, y + 0.3, p.y))
		c.emit(k, at)
		_yard(k, c, at, _decor.size())
	_add_mesh(k, true)


## Abords d'un chalet : clôture de bois devant (avec portillon ouvert), petit sapin décoré, banc.
func _yard(k: MeshKit, c: Chalet, at: Transform3D, key: int) -> void:
	var h: float = float(SimRng.hash2(key, 17, 4040)) / 4294967295.0
	var saved: Transform3D = k.xform
	k.xform = at
	var hx: float = c.width * 0.5 + 2.5
	var zf: float = c.depth * 0.5 + 4.6
	var post: Color = Color(0.40, 0.27, 0.18)
	var rail: Color = Color(0.52, 0.36, 0.23)
	if h < 0.6:
		# Clôture : piquets tous les 2 m, deux lisses, coiffes de neige ; ouverture devant la porte.
		var x: float = -hx
		while x <= hx + 0.01:
			if absf(x) > 1.4:
				k.box(Vector3(x, 0.1, zf), Vector3(0.09, 1.0, 0.09), post)
				k.box(Vector3(x, 1.14, zf), Vector3(0.12, 0.05, 0.12), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
			x += 2.0
		for sx: float in [-1.0, 1.0]:
			var mid: float = sx * (hx + 1.4) * 0.5
			var half: float = (hx - 1.4) * 0.5
			for ry: float in [0.45, 0.88]:
				k.box(Vector3(mid, ry, zf), Vector3(half, 0.05, 0.035), rail)
			k.box(Vector3(mid, 0.96, zf), Vector3(half, 0.03, 0.07), BuildingMesh.SNOW, MeshKit.KIND_SNOW)
	if h > 0.35:
		# Petit sapin décoré d'ampoules, sur le côté.
		var tp: Vector3 = Vector3((hx - 0.8) * (1.0 if h > 0.67 else -1.0), 0.0, zf - 2.2)
		_small_tree(k, tp, 1.0 + h * 0.6, true)
	k.xform = saved


## Petit sapin de jardin, décoré ou non d'ampoules.
static func _small_tree(k: MeshKit, at: Vector3, sc: float, lights: bool) -> void:
	CivicMesh.fir(k, at, 3.3 * sc)
	if lights:
		for i: int in 14:
			var f: float = float(i) / 14.0
			var a: float = f * TAU * 3.2
			var r: float = sc * 0.98 * (1.0 - f * 0.86)
			k.box(at + Vector3(cos(a) * r, (0.55 + 2.35 * f) * sc, sin(a) * r), Vector3(0.05, 0.05, 0.05), Color(1.0, 0.82, 0.5), MeshKit.KIND_GLOW)
		k.box(at + Vector3(0.0, 3.35 * sc, 0.0), Vector3(0.12, 0.12, 0.12), BuildingMesh.BRASS, MeshKit.KIND_GLOW)


func _face_road(p: Vector2, paths: Array[PackedVector2Array]) -> float:
	var best: Vector2 = p + Vector2(0, 1)
	var bd: float = INF
	for path: PackedVector2Array in paths:
		for j: int in path.size() - 1:
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, path[j], path[j + 1])
			var dd: float = q.distance_to(p)
			if dd < bd:
				bd = dd
				best = q
	var dir: Vector2 = best - p
	return atan2(dir.x, dir.y)


# =============================================================================================
# Forêt
# =============================================================================================

## Forêts par territoire : densité ajoutée, altitude de la lisière. Aulneval est presque toute boisée, Hautecime au-dessus des arbres.
const WOODS: Array[Vector2] = [Vector2(0.0, 470.0), Vector2(-0.10, 430.0), Vector2(-0.03, 470.0), Vector2(-0.15, 330.0), Vector2(0.20, 470.0), Vector2(-0.12, 165.0)]


func _build_forest() -> void:
	var rng: SimRng = SimRng.new(4242)
	var xf: Array[Transform3D] = []
	var road_paths: Array[PackedVector2Array] = []
	for r: Array in ROADS:
		road_paths.append(_densify(catmull(r, 12.0) if r.size() > 2 else PackedVector2Array([r[0], r[1]]), 12.0))
	var spacing: float = 15.0
	var place: int = clampi(game.place, 0, WOODS.size() - 1) if game.city != null else 0
	var wood: int = place * 40
	var z: float = -1250.0
	while z < 1000.0:
		var x: float = -1250.0
		while x < 1250.0:
			var px: float = x + rng.range_float(-6.0, 6.0)
			var pz: float = z + rng.range_float(-6.0, 6.0)
			x += spacing
			var dens: float = 0.5 + Terrain.noise(px, pz, 140.0, 21 + wood) * 0.6 + Terrain.noise(px, pz, 45.0, 22 + wood) * 0.25 + WOODS[place].x
			var in_village: bool = px > -350.0 and px < 345.0 and pz > -222.0 and pz < 290.0
			if in_village:
				var bois: bool = px > 90.0 and pz > 105.0
				var lisiere: bool = px < -300.0 or px > 320.0 or pz > 270.0
				var core: bool = absf(px) < 175.0 and pz < 70.0
				# Hameau : bosquets serrés entre les prés (ils disparaissent quand la parcelle est zonée ou bâtie).
				var hameau: bool = game.city != null
				if core:
					dens -= 0.34 if hameau else 0.42
				if not bois and not lisiere:
					dens -= 0.18 if hameau else 0.28
			if dens < 0.42:
				continue
			var h: float = Terrain.height(px, pz)
			if h > WOODS[place].y + Terrain.noise(px, pz, 80.0, 23) * 60.0:
				continue
			var n: Vector3 = Terrain.normal(px, pz)
			if n.y < 0.64:
				continue
			var p2: Vector2 = Vector2(px, pz)
			if ski.near_corridor(p2, 7.0):
				continue
			if game.city != null and game.place == 3 and p2.distance_to(SectorLook.FORGE) < 38.0:
				continue
			if game.city != null and (City.lake_d(px, pz) < 1.16 or Sectors.near(game.place, p2) >= 0):
				continue
			if _near_roads(p2, road_paths, 9.0):
				continue
			if _near_buildings(p2):
				continue
			var in_grid: bool = false
			if game.city != null:
				in_grid = City.parcel_at(p2.x, p2.y) >= 0
			elif p2.distance_to(PLAZA) < 34.0:
				continue
			var s: float = rng.range_float(1.15, 2.35) * (1.1 if h > 200.0 else 1.0)
			var basis: Basis = Basis(Vector3.UP, rng.range_float(0.0, TAU)).scaled(Vector3(s, s * rng.range_float(0.95, 1.2), s))
			if in_grid:
				_grid_trees.append(Transform3D(basis, Vector3(px, h - 0.3, pz)))
			else:
				xf.append(Transform3D(basis, Vector3(px, h - 0.3, pz)))
		z += spacing
	# Forêt découpée en carrés, écartés d'un bloc hors du champ.
	var chunks: Dictionary = {}
	for x: Transform3D in xf:
		var key: Vector2i = Vector2i(floori(x.origin.x / TREE_CHUNK), floori(x.origin.z / TREE_CHUNK))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(x)
	for key2: Vector2i in chunks:
		var f: Forest = Forest.new()
		add_child(f)
		f.plant(chunks[key2] as Array)
		_forest.append(f)
		_forest_xf.append(chunks[key2] as Array)


func _near_roads(p: Vector2, paths: Array[PackedVector2Array], lim: float) -> bool:
	for path: PackedVector2Array in paths:
		for j: int in path.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, path[j], path[j + 1]).distance_to(p) < lim:
				return true
	return false


func _near_buildings(p: Vector2) -> bool:
	for dc: Vector2 in _decor:
		if dc.distance_to(p) < 16.0:
			return true
	for b: Building in game.buildings:
		if b.kind == "gone":
			continue
		var r: float = maxf(b.w, b.d) * 0.5 + 12.0
		if b.kind in ["chalet", "chalet_luxe", "ferme"]:
			r = 22.0
		if Vector2(b.x, b.z).distance_to(p) < r:
			return true
	return false


# =============================================================================================
# Domaine skiable (render/ski_view.gd)
# =============================================================================================

## Domaine fixe de Val Sorbier : la télécabine du Sorbier et ses quatre pistes.
func _val_sorbier_domain() -> SkiDomain:
	var d: SkiDomain = SkiDomain.new()
	d.lifts.append({"kind": "telecabine", "a": GONDOLA_BOTTOM, "b": GONDOLA_TOP, "left": 0, "days": 1, "name": "Télécabine du Sorbier", "orig": true})
	var names: Array[String] = ["Les Gentianes", "Le Chamois", "La Combe Rouge", "Le Mur"]
	for i: int in PISTES.size():
		var pts: PackedVector2Array = PackedVector2Array()
		for q: Variant in (PISTES[i]["pts"] as Array):
			pts.append(q as Vector2)
		d.pistes.append({"lift": 0, "color": i, "pts": pts, "w": float(PISTES[i]["w"]), "left": 0, "days": 1, "name": names[i], "orig": true})
	return d


func _build_ski(dom: SkiDomain, skiers: int) -> void:
	ski = SkiView.new()
	add_child(ski)
	ski.setup(self, dom, building_mat, skiers)
	_ski_ver = dom.version


## Nouvelle piste ou remontée dans le Hameau : les sapins de son couloir sont abattus.
func _clear_forest_for_ski() -> void:
	for i: int in _forest.size():
		var arr: Array = _forest_xf[i]
		var keep: Array = arr.filter(func(t: Transform3D) -> bool: return not ski.near_corridor(Vector2(t.origin.x, t.origin.z), 7.0) and (links == null or not links.blocks_tree(Vector2(t.origin.x, t.origin.z))))
		if keep.size() < arr.size():
			_forest_xf[i] = keep
			_forest[i].plant(keep)


## Voitures : petites berlines qui circulent sur les routes du village, dans les deux sens.
func _build_cars() -> void:
	if game.city == null:
		var paths3: Array[PackedVector3Array] = []
		for src: PackedVector2Array in _road_paths:
			var path3: PackedVector3Array = PackedVector3Array()
			for q: Vector2 in src:
				path3.append(Vector3(q.x, Terrain.height(q.x, q.y), q.y))
			paths3.append(path3)
		Props.add_lamps(self, paths3, building_mat, Rect2(-350.0, -222.0, 695.0, 512.0))
	_reset_traffic()


## Réseau et véhicules refaits quand les rues, les lignes ou la voie ferrée changent.
func _reset_traffic() -> void:
	var c: City = game.city
	var count: int = CAR_COUNT
	if c == null:
		net = Traffic.from_paths(_road_paths, [] as Array[Vector2], 0.0, 1.75)
	else:
		net = Traffic.from_city(c)
		count = clampi(5 + int(float(c.roads.size()) / 7.0) + int(float(c.pop + c.tourists) / 40.0), 0, 30)
	traffic.items.clear()
	traffic.touch()
	if net.lane_count == 0:
		return
	if c != null:
		for l: Array in c.lines:
			var goals: Array[int] = []
			for n: Variant in l:
				goals.append(Traffic.key(n as Vector2i))
			for back: int in range(l.size() - 2, 0, -1):
				goals.append(Traffic.key(l[back] as Vector2i))
			for j: int in 2 if l.size() > 2 else 1:
				var b: Traffic.Car = Traffic.Car.new()
				b.half = 3.8
				b.top = 8.5
				b.model = -1
				b.paint = 1
				b.goals = goals
				b.goal = j * int(float(goals.size()) / 2.0)
				net.spawn(b)
	if c != null and links != null and links.coaches > 0 and links.bus_stop.x >= 0:
		for co: int in mini(links.coaches, 3):
			var coach: Traffic.Car = Traffic.Car.new()
			coach.half = 3.8
			coach.top = 9.0
			coach.model = -1
			coach.paint = 3 + co
			coach.goals = [Traffic.key(links.bus_stop), Traffic.key(City.node_at(City.CENTER.x, City.CENTER.y))]
			coach.goal = co % 2
			net.spawn(coach)
	var rng: SimRng = SimRng.new(515)
	for i: int in count:
		var car: Traffic.Car = Traffic.Car.new()
		car.model = i % CAR_MODELS.size()
		car.half = CAR_HALF[car.model]
		car.top = rng.range_float(7.5, 10.5)
		car.paint = rng.range_int(0, KitLook.PAINTS.size() - 1)
		if not net.spawn(car):
			break
	net.step(0.01)


func _step_cars(delta: float) -> void:
	if net == null or net.cars.is_empty():
		traffic.visible = false
		return
	traffic.visible = true
	if rail != null:
		net.closed = rail.closed
	net.step(delta)
	for i: int in net.cars.size():
		var car: Traffic.Car = net.cars[i]
		var a: Vector2 = car.pos + car.dir * car.half * 0.62
		var b: Vector2 = car.pos - car.dir * car.half * 0.62
		var pa: Vector3 = Vector3(a.x, Terrain.height(a.x, a.y), a.y)
		var pb: Vector3 = Vector3(b.x, Terrain.height(b.x, b.y), b.y)
		traffic.put(i, "bus" if car.model < 0 else CAR_MODELS[car.model], Transform3D(Basis.looking_at(pb - pa, Vector3.UP), (pa + pb) * 0.5 + Vector3.UP * 0.50),
			Color(float(KitLook.PAINT_ROW + car.paint), 0.0, 0.2, 0.0), car.half + 0.6)


func _process(delta: float) -> void:
	smooth = true
	if game != null:
		set_month(game.month_index())
	if not _jobs.is_empty():
		_next_job()
	_step_light(delta)
	_watch_speed(delta)
	_fit_shadows()
	var cam: Camera3D = get_viewport().get_camera_3d()
	houses.update(cam, delta)
	# Ombres et halos au pied des bâtiments : refaits quand le village a changé.
	if _jobs.is_empty() and houses.version != _near_key:
		_near_key = houses.version
		var lights: Array[Transform3D] = _posts.duplicate()
		if party != null:
			lights.append_array(party.posts)
		NearLight.bake(houses, lights)
	parked.update(cam, delta)
	_step_cars(delta)
	traffic.update(cam, delta, true)
	if _walkers != null and cam != null:
		var high: float = cam.global_position.y - Terrain.height(cam.global_position.x, cam.global_position.z)
		VillageLife.walkers_detail(_walkers, "_x" if high > 95.0 else ("" if high < 26.0 and quality == 2 else "_l"), summer)
		_walkers.visible = high < 420.0
	if party != null and cam != null:
		party.step(cycle.night, cam.global_position.y - Terrain.height(cam.global_position.x, cam.global_position.z), summer)
	if _ghost != null and _ghost.visible:
		var a: float = 0.68 + 0.14 * sin(Time.get_ticks_msec() * 0.006)
		var gm: StandardMaterial3D = _ghost.material_override as StandardMaterial3D
		gm.albedo_color.a = a
	# Anneau de sélection.
	if _ring.visible:
		_ring_t += delta
		var s: float = 1.0 + 0.04 * sin(_ring_t * 4.0)
		_ring.scale = Vector3(s, 1.0, s) * _ring.get_meta("r", 10.0)


# =============================================================================================
# Bâtiments du jeu
# =============================================================================================

func _signature(b: Building) -> String:
	var s: String = "%s|%d|%s|%d" % [b.kind, b.floors, b.phase, int(b.progress() * 6.0)]
	if game.city != null and b.kind != "gone":
		for p: int in PlotFit.parcels(b):
			if p >= 0:
				for m: float in PlotFit.margins(game.city, p):
					s += "%.1f/" % m
	for id: int in b.lots:
		var l: Lot = game.lots[id]
		s += "|%d,%d,%d" % [l.standing, int(l.condition / 20.0), 1 if l.in_works() else 0]
	if game.city != null and game.city.raises.has(str(b.id)):
		s += "|haut"
	return s


## Met à jour les maillages des bâtiments dont l'état visible a changé.
func refresh() -> void:
	if game.city != null:
		_refresh_city()
	for b: Building in game.buildings:
		var sig: String = _signature(b)
		if _sig.get(b.id, "") == sig:
			continue
		_sig[b.id] = sig
		_fits[b.id] = _place(b)
		if b.kind == "gone":
			_forget(b)
			continue
		var st: float = 0.0
		var cond: float = 0.0
		var works: bool = false
		for id: int in b.lots:
			var l: Lot = game.lots[id]
			st += float(l.standing)
			cond += l.condition
			works = works or l.in_works()
		if game.city != null and game.city.raises.has(str(b.id)):
			works = true
		var n: float = maxf(1.0, float(b.lots.size()))
		var model: String = KitLook.model_for(b)
		if model != "":
			_kit_house(b, model, st / n if not b.lots.is_empty() else 3.0, cond / n if not b.lots.is_empty() else 80.0, works)
			continue
		var mesh: ArrayMesh = BuildingMesh.build(b, st / n if not b.lots.is_empty() else 3.0, cond / n if not b.lots.is_empty() else 80.0, works)
		mesh.surface_set_material(0, building_mat)
		if game.city != null and b.kind != "site":
			# Ville du Hameau : les bâtiments terminés sont fusionnés par quartier (peu d'appels de dessin).
			_bmesh[b.id] = mesh
			_life_for(b, st / n if not b.lots.is_empty() else 3.0)
			var old: MeshInstance3D = _nodes.get(b.id, null) as MeshInstance3D
			if old != null:
				old.queue_free()
				_nodes.erase(b.id)
			_dirty_chunks[_chunk_key(b)] = true
			continue
		var mi: MeshInstance3D = _nodes.get(b.id, null) as MeshInstance3D
		if mi == null:
			mi = MeshInstance3D.new()
			add_child(mi)
			_nodes[b.id] = mi
		mi.mesh = mesh
		mi.transform = _base(b) * Transform3D(Basis.from_scale(_fit(b).scale), Vector3.ZERO)
	if not _dirty_chunks.is_empty():
		_rebuild_chunks()
	if _life_dirty:
		_rebuild_life()
	_refresh_signs()
	_place_ring()


## Bâtiment démoli : plus rien à l'écran.
func _forget(b: Building) -> void:
	_drop_parts(b.id)
	_park.erase(b.id)
	_chim.erase(b.id)
	_life_dirty = true
	if _bmesh.erase(b.id):
		_dirty_chunks[_chunk_key(b)] = true
	var old: MeshInstance3D = _nodes.get(b.id, null) as MeshInstance3D
	if old != null:
		old.queue_free()
		_nodes.erase(b.id)


## Pièces du kit d'un bâtiment (une seule, ou trois pour un grand programme) : clés id, "id#1", "id#2".
func _put_parts(id: Variant, b: Building, data: Color) -> void:
	var f: PlotFit.Fit = PlotFit.of(game.city, b) if id is String else _fit(b)
	var base: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(f.rot)), Vector3(f.at.x, _pad_at(f), f.at.y))
	_drop_parts(id)
	var parts: Array[Array] = f.parts
	for i: int in parts.size():
		houses.put(id if i == 0 else "%s#%d" % [str(id), i], String(parts[i][0]), base * (parts[i][1] as Transform3D), data, 15.0)


func _drop_parts(id: Variant) -> void:
	houses.remove(id)
	for i: int in [1, 2]:
		houses.remove("%s#%d" % [str(id), i])


## Bâtiment dessiné avec un modèle du kit ; seul un échafaudage éventuel reste fait en code.
func _kit_house(b: Building, model: String, standing: float, cond: float, works: bool) -> void:
	var wear: float = clampf(1.15 - cond / 80.0, 0.0, 1.0)
	_put_parts(b.id, b, Color(float(KitLook.row_for(b, standing)), wear, float(SimRng.hash2(b.id, b.style_seed, 41) % 1000) / 1000.0, 0.0))
	var old: MeshInstance3D = _nodes.get(b.id, null) as MeshInstance3D
	if old != null:
		old.queue_free()
		_nodes.erase(b.id)
	var k: MeshKit = MeshKit.new()
	if works:
		BuildingMesh.scaffold(k, b)
	if game.city != null:
		_bmesh[b.id] = k.commit()
		_dirty_chunks[_chunk_key(b)] = true
	elif works:
		var mi: MeshInstance3D = _add_mesh(k, true)
		mi.transform = _base(b)
		_nodes[b.id] = mi
	_life_for(b, standing)


## Abords, voitures garées et cheminées d'un bâtiment du Hameau (render/village_life.gd).
func _life_for(b: Building, standing: float) -> void:
	var f: PlotFit.Fit = _fit(b)
	var pad: float = _pad_height(b)
	var bxf: Transform3D = _base(b)
	if VillageLife.has_yard(b):
		var yk: MeshKit = MeshKit.new()
		var cars: Array[Transform3D] = []
		VillageLife.yard(yk, b, pad, f, cars)
		_ymesh[b.id] = yk.commit()
		_park[b.id] = cars
	else:
		_ymesh.erase(b.id)
		_park.erase(b.id)
	var pts: PackedVector3Array = PackedVector3Array()
	var model: String = KitLook.model_for(b)
	for cp: Vector3 in (KitLook.smoke_points(f.parts) if model != "" else BuildingMesh.chimney_points(b, standing)):
		pts.append(bxf * cp)
	_chim[b.id] = pts
	_life_dirty = true


## Voitures garées (un MultiMesh) et fumées (un MultiMesh animé par le shader) de tout le village.
func _rebuild_life() -> void:
	_life_dirty = false
	var cars: Array[Transform3D] = []
	var chim: PackedVector3Array = PackedVector3Array()
	for b: Building in game.buildings:
		if _park.has(b.id):
			for t: Transform3D in (_park[b.id] as Array[Transform3D]):
				cars.append(t)
		if _chim.has(b.id):
			chim.append_array(_chim[b.id] as PackedVector3Array)
	if game.city != null:
		chim.append_array(SectorLook.smoke_of(game.place))
	parked.items.clear()
	for i: int in cars.size():
		var h: int = SimRng.hash2(i, int(cars[i].origin.x), 919)
		parked.put(i, CAR_MODELS[h % CAR_MODELS.size()], cars[i], Color(float(KitLook.PAINT_ROW + int(h / 7.0) % KitLook.PAINTS.size()), 0.0, 0.0, 0.0), 3.0)
	if _smoke != null:
		_smoke.queue_free()
		_smoke = null
	if not chim.is_empty():
		_smoke = VillageLife.smoke(chim)
		add_child(_smoke)
		_tint_smoke()


func _chunk_key(b: Building) -> Vector2i:
	return Vector2i(floori(b.x / CHUNK), floori(b.z / CHUNK))


func _rebuild_chunks() -> void:
	var members: Dictionary = {}
	for b: Building in game.buildings:
		if _bmesh.has(b.id):
			var key: Vector2i = _chunk_key(b)
			if _dirty_chunks.has(key):
				if not members.has(key):
					members[key] = []
				(members[key] as Array).append(b)
	for key2: Vector2i in _dirty_chunks:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for b2: Building in (members.get(key2, []) as Array):
			var xf: Transform3D = _base(b2)
			if (_bmesh[b2.id] as ArrayMesh).get_surface_count() > 0:
				st.append_from(_bmesh[b2.id] as ArrayMesh, 0, xf * Transform3D(Basis.from_scale(_fit(b2).scale), Vector3.ZERO))
			var ym: ArrayMesh = _ymesh.get(b2.id, null) as ArrayMesh
			if ym != null and ym.get_surface_count() > 0:
				st.append_from(ym, 0, xf)
		var mi: MeshInstance3D = _chunks.get(key2, null) as MeshInstance3D
		if mi == null:
			mi = MeshInstance3D.new()
			add_child(mi)
			_chunks[key2] = mi
		var mesh: ArrayMesh = st.commit()
		if mesh.get_surface_count() > 0:
			mesh.surface_set_material(0, building_mat)
		mi.mesh = mesh
	_dirty_chunks.clear()


## Place réelle du bâtiment à l'écran (derrière les trottoirs), calculée quand son état ou ses rues changent.
var _fits: Dictionary = {}


func _fit(b: Building) -> PlotFit.Fit:
	if b.id < game.buildings.size() and game.buildings[b.id] == b:
		if not _fits.has(b.id):
			_fits[b.id] = _place(b)
		return _fits[b.id] as PlotFit.Fit
	return PlotFit.of(game.city, b)


func _place(b: Building) -> PlotFit.Fit:
	var f: PlotFit.Fit = PlotFit.of(game.city, b)
	if game.city == null and b.kind != "plot" and b.kind != "gone":
		if _free_paths.is_empty():
			for r: Array in ROADS:
				_free_paths.append(catmull(r, 4.0) if r.size() > 2 else PackedVector2Array([r[0], r[1]]))
		f.at = PlotFit.clear_roads(b, game.buildings, _free_paths, 5.8)
	return f


var _free_paths: Array[PackedVector2Array] = []


func _base(b: Building) -> Transform3D:
	var f: PlotFit.Fit = _fit(b)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(f.rot)), Vector3(f.at.x, _pad_at(f), f.at.y))


func _pad_at(f: PlotFit.Fit) -> float:
	var r: float = maxf(f.foot.size.x, f.foot.size.y) * 0.4
	var lo: float = Terrain.height(f.at.x, f.at.y)
	for o: Vector2 in [Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		lo = minf(lo, Terrain.height(f.at.x + o.x, f.at.y + o.y))
	return lo + 0.3


func _pad_height(b: Building) -> float:
	return _pad_at(_fit(b))


## Point haut d'un bâtiment (pour poser les étiquettes à l'écran).
## Sommet du bâtiment à cet endroit, ou -INF : sert à la caméra pour passer au-dessus des toits.
var _roofs: Dictionary = {}
var _roofs_n: int = -1
var _civic_keys: Array[String] = []            ## clés posées dans `houses` par les équipements publics
var _civic_firs: Array[Transform3D] = []       ## sapins de leurs parvis
var _church_at: Vector2 = Vector2(9999.0, 9999.0)


func roof_at(x: float, z: float) -> float:
	var n: int = game.buildings.size() * 100000 + (game.city.version % 100000 if game.city != null else 0)
	if n != _roofs_n:
		_roofs_n = n
		_roofs.clear()
		for b: Building in game.buildings:
			if b.kind != "plot" and b.kind != "gone":
				_add_roof(Vector2(b.x, b.z), maxf(minf(maxf(b.w, b.d), 30.0), 12.0) * 0.5 + 2.0, top_of(b).y)
		if game.city != null:
			for key: Variant in game.city.civic:
				var at: Vector2 = City.center(int(String(key)))
				_add_roof(at, 11.0, Terrain.height(at.x, at.y) + 14.0)
			_add_roof(_church_at, 13.0, Terrain.height(_church_at.x, _church_at.y) + 26.0)
	return float(_roofs.get(Vector2i(floori(x / 4.0), floori(z / 4.0)), -INF))


func _add_roof(at: Vector2, r: float, top: float) -> void:
	for cx: int in range(floori((at.x - r) / 4.0), floori((at.x + r) / 4.0) + 1):
		for cz: int in range(floori((at.y - r) / 4.0), floori((at.y + r) / 4.0) + 1):
			var key: Vector2i = Vector2i(cx, cz)
			_roofs[key] = maxf(float(_roofs.get(key, -INF)), top)


func top_of(b: Building) -> Vector3:
	var h: float = 12.0
	match b.kind:
		"plot":
			h = 4.0
		"site":
			h = 10.0 if b.phase == "sale" else 30.0
		"chalet", "ferme":
			h = 13.0
		"chalet_luxe":
			h = 16.0
		_:
			h = 3.8 + 3.0 * float(b.floors) + 6.0
	var f: PlotFit.Fit = _fit(b)
	return Vector3(f.at.x, _pad_at(f) + h * f.scale.y, f.at.y)


func select(id: int) -> void:
	selected = id
	_place_ring()


func _place_ring() -> void:
	if selected < 0 or selected >= game.buildings.size():
		_ring.visible = false
		return
	var b: Building = game.buildings[selected]
	var r: float = maxf(b.w, b.d) * 0.62 + 4.0
	if b.kind in ["chalet", "chalet_luxe", "ferme"]:
		r = 15.0
	_ring.set_meta("r", r)
	var at: Vector2 = _fit(b).at
	_ring.position = Vector3(at.x, Terrain.height(at.x, at.y) + 0.9, at.y)
	_ring.visible = true


func _ring_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 48
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var i0: Vector3 = Vector3(cos(a0), 0.0, sin(a0)) * 0.9
		var o0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var i1: Vector3 = Vector3(cos(a1), 0.0, sin(a1)) * 0.9
		var o1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		for v: Vector3 in [i0, o1, o0, i0, i1, o1]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()


# =============================================================================================
# Mode « Hameau » : routes de la ville, chapelle, places, téléski, calque des parcelles, fantôme
# =============================================================================================

## Rues droites de la ville (suites de tronçons alignés), en points tous les 6 m.
func _city_runs() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var c: City = game.city
	for dir: int in 2:
		var outer: int = (City.NZ + 1) if dir == 0 else (City.NX + 1)
		var inner: int = City.NX if dir == 0 else City.NZ
		for a: int in outer:
			var start: int = -1
			for b: int in inner + 1:
				var on: bool = false
				if b < inner:
					on = c.roads.has(City.edge_key(b, a, 0) if dir == 0 else City.edge_key(a, b, 1))
				if on and start < 0:
					start = b
				elif not on and start >= 0:
					var p0: Vector2 = City.node_pos(start, a) if dir == 0 else City.node_pos(a, start)
					var p1: Vector2 = City.node_pos(b, a) if dir == 0 else City.node_pos(a, b)
					out.append(_densify(PackedVector2Array([p0, p1]), 6.0))
					start = -1
	return out


## Un sapin de la vallée reste debout tant que sa parcelle est communale, vide, non zonée (ou en zone nature)
## et qu'il n'est pas au bord d'une route.
func _tree_allowed(p: Vector2) -> bool:
	var c: City = game.city
	if ski != null and ski.near_corridor(p, 7.0):
		return false
	if City.lake_d(p.x, p.y) < 1.14:
		return false
	var q: int = City.parcel_at(p.x, p.y)
	if q < 0:
		return true
	if not c.is_empty(q) or (c.owner[q] != City.COMMUNE and c.zone[q] != City.Z_NATURE):
		return false
	if c.zone[q] != City.Z_NONE and c.zone[q] != City.Z_NATURE:
		return false
	var ctr: Vector2 = City.center(q)
	var e: Array[int] = City.parcel_edges(q)
	var h: float = City.CELL * 0.5 - 8.0
	if c.roads.has(e[0]) and p.y < ctr.y - h:
		return false
	if c.roads.has(e[1]) and p.y > ctr.y + h:
		return false
	if c.roads.has(e[2]) and p.x < ctr.x - h:
		return false
	if c.roads.has(e[3]) and p.x > ctr.x + h:
		return false
	# Coins : routes des parcelles voisines.
	var n: Vector2i = City.node_at(p.x, p.y)
	var np: Vector2 = City.node_pos(n.x, n.y)
	if np.distance_to(p) < 8.0:
		for d: int in 2:
			for o: int in [-1, 0]:
				var k: int = City.edge_key(n.x + (o if d == 0 else 0), n.y + (o if d == 1 else 0), d)
				if k >= 0 and c.roads.has(k):
					return false
	return true


func _rebuild_meadow() -> void:
	if _meadow_mm.is_empty():
		_meadow = VillageLife.meadow_candidates()
		for m: ArrayMesh in [VillageLife.mazot_mesh(), VillageLife.meadow_fence_mesh(), VillageLife.boulders_mesh()]:
			m.surface_set_material(0, building_mat)
			var mm0: MultiMesh = MultiMesh.new()
			mm0.transform_format = MultiMesh.TRANSFORM_3D
			mm0.mesh = m
			var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mi.multimesh = mm0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_meadow_mm.append(mi)
	var keep: Array[Array] = [[], [], []]
	for e: Array in _meadow:
		var t: Transform3D = e[1]
		var ok: bool = true
		var ax: Vector3 = t.basis.x * (8.0 if int(e[0]) == 1 else 3.0)
		for q: Vector3 in [t.origin, t.origin + ax, t.origin - ax]:
			if not _tree_allowed(Vector2(q.x, q.z)) or _near_buildings(Vector2(q.x, q.z)):
				ok = false
				break
		if ok:
			(keep[int(e[0])] as Array).append(t)
	for i: int in _meadow_mm.size():
		var mm: MultiMesh = _meadow_mm[i].multimesh
		var arr: Array = keep[i]
		mm.instance_count = arr.size()
		for j: int in arr.size():
			mm.set_instance_transform(j, arr[j] as Transform3D)


var _trees_key: int = 0
var _meadow_key: int = 0


func _rebuild_grid_trees() -> bool:
	var c: City = game.city
	var key: int = hash([c.owner, c.zone, c.feature, c.roads.keys(), c.rounds.keys(), CityRoads.built_key(c), c.domain.version, game.buildings.size(), _civic_firs])
	if key == _trees_key:
		return false
	if _grid_forest != null and _meadow_key != key:
		_meadow_key = key
		_rebuild_meadow()
		return true
	_trees_key = key
	if _grid_forest == null:
		_rebuild_meadow()
	var keep: Array[Transform3D] = []
	for t: Transform3D in _grid_trees:
		if _tree_allowed(Vector2(t.origin.x, t.origin.z)):
			keep.append(t)
	if _grid_forest == null:
		_grid_forest = Forest.new()
		add_child(_grid_forest)
	keep.append_array(_civic_firs)
	# Un épicéa sur l'îlot de chaque rond-point.
	for rk: Variant in game.city.rounds:
		var n: Vector2i = Vector2i(int(rk) % (City.NX + 1), int(float(int(rk)) / float(City.NX + 1)))
		if game.city.is_round(n):
			var np: Vector2 = City.node_pos(n.x, n.y)
			keep.append(Transform3D(Basis(Vector3.UP, float(n.x)).scaled(Vector3.ONE * 0.72), Vector3(np.x, Terrain.height(np.x, np.y) + 1.1, np.y)))
	_grid_forest.plant(keep)
	return false


func _flat_material(alpha: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


var _posts: Array[Transform3D] = []
var _near_key: int = -1


func _set_lamps(posts: Array[Transform3D]) -> void:
	if _lamps == null:
		_lamps = MultiMeshInstance3D.new()
		var mm0: MultiMesh = MultiMesh.new()
		mm0.transform_format = MultiMesh.TRANSFORM_3D
		mm0.use_colors = true
		mm0.use_custom_data = true
		mm0.mesh = KitField.mesh_of("lampadaire")
		_lamps.multimesh = mm0
		_lamps.material_override = kit_mat
		add_child(_lamps)
	var mm: MultiMesh = _lamps.multimesh
	_posts = posts
	_near_key = -1
	mm.instance_count = posts.size()
	for i: int in posts.size():
		mm.set_instance_transform(i, posts[i])
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))


## Trottoir interrompu : anneau d'un rond-point ou voie ferrée.
func _walk_blocked(p: Vector2) -> bool:
	for key: Variant in game.city.rounds:
		var k: int = int(key)
		if City.node_pos(k % (City.NX + 1), int(float(k) / float(City.NX + 1))).distance_to(p) < CityRoads.RING_SIDE + 1.0:
			return true
	return false


## Demi-chaussée de la rue sous ce point : les passants restent sur le trottoir, avenue comprise.
func _paved_at(p: Vector2) -> float:
	var c: City = game.city
	var n: Vector2i = Vector2i(floori((p.x - City.X0) / City.CELL + 0.02), floori((p.y - City.Z0) / City.CELL + 0.02))
	for k: int in 2:
		var e: int = City.edge_key(n.x, n.y, k)
		if e >= 0 and c.roads.has(e) and (absf(p.y - City.node_pos(n.x, n.y).y) < 1.0) == (k == 0):
			return CityRoads._hw(c, e).x
	return CityRoads.STREET_PAVED


var street_props: StreetProps
var _built_key: int = 0


## Le réseau est redessiné par lots de tronçons (vrai tant qu'il en reste) puis remplacé d'un coup : l'ancien reste à l'écran.
var _lay: Dictionary = {}
const LAY_RUNS: int = 4


func _lay_roads() -> bool:
	var c: City = game.city
	if _lay.is_empty():
		var posts0: Array[Transform3D] = []
		_lay = {"k": MeshKit.new(), "keys": c.roads.keys(), "at": 0, "posts": posts0}
	var k: MeshKit = _lay["k"]
	var keys: Array = _lay["keys"]
	var posts: Array[Transform3D] = _lay["posts"]
	if int(_lay["at"]) < keys.size():
		CityRoads.build_runs(k, c, keys.slice(int(_lay["at"]), int(_lay["at"]) + LAY_RUNS).filter(func(e: Variant) -> bool: return c.roads.has(e)), posts)
		_lay["at"] = int(_lay["at"]) + LAY_RUNS
		return true
	CityRoads.build_nodes(k, c)
	_lay = {}
	if _city_roads != null:
		_city_roads.queue_free()
	_city_roads = _add_mesh(k, false)
	if _city_roads.mesh != null and _city_roads.mesh.get_surface_count() > 0:
		_city_roads.mesh.surface_set_material(0, road_mat)
	_set_lamps(posts)
	return false


## En cours de partie, chaque reconstruction passe à son tour, une par image, pour ne jamais figer l'écran ;
## à l'ouverture du village, tout est fait d'un coup derrière l'écran de chargement.
func _refresh_city() -> void:
	var c: City = game.city
	var first: bool = _city_roads == null
	var built: int = CityRoads.built_key(c)
	if c.road_version != _road_ver or built != _built_key:
		_road_ver = c.road_version
		_built_key = built
		_lay = {}
		_road_paths = _city_runs()
		_later(&"routes", _lay_roads)
		_later(&"mobilier", _rebuild_props)
		_later(&"passants", _rebuild_walkers)
		_later(&"rail", _rebuild_rail)
	if c.line_version != _line_ver or c.road_version != _bus_road_ver:
		_line_ver = c.line_version
		_bus_road_ver = c.road_version
		_later(&"trafic", _reset_traffic)
	if c.domain.version != _ski_ver:
		_ski_ver = c.domain.version
		_later(&"ski", _rebuild_ski)
		_later(&"arbres", _rebuild_grid_trees)
	if c.version != _city_ver:
		_city_ver = c.version
		_later(&"equipements", _rebuild_feats)
		_later(&"arbres", _rebuild_grid_trees)
		if overlay_on:
			_rebuild_overlay()
	var vk: String = LifeView.state_key(game)
	if vk != _life_key:
		_life_key = vk
		_later(&"fete", _rebuild_party)
	var lk: String = LinksView.state_key(game)
	if lk != _links_key:
		_links_key = lk
		_later(&"liaisons", _rebuild_links)
	if first or not smooth:
		while not _jobs.is_empty():
			_next_job()


var party: LifeView          ## fête ou course en cours (render/life_view.gd)
var _life_key: String = ""


func _rebuild_party() -> void:
	if party == null:
		party = LifeView.new()
		add_child(party)
	party.rebuild(game, building_mat, ski.runs() if ski != null else [] as Array[Dictionary], _taken)
	_near_key = -1


## Vrai si un bâtiment ou un sapin occupe déjà cette parcelle.
func _taken(q: Vector2) -> bool:
	for b: Building in game.buildings:
		if b.kind != "gone" and Vector2(b.x, b.z).distance_to(q) < 21.0:
			return true
	for t: Transform3D in _grid_trees:
		if Vector2(t.origin.x, t.origin.z).distance_to(q) < 11.0:
			return true
	return false


## Fait venir le soir (réglage « Au fil du jour » seulement) pour admirer une fête.
func go_evening() -> void:
	_hour_now = 18.4
	set_hour(18.4)


var links: LinksView
var _links_key: String = ""


func _rebuild_links() -> void:
	if links == null:
		links = LinksView.new()
		add_child(links)
		links.setup(kit_mat, building_mat)
	var had: int = links.coaches
	links.rebuild(game)
	_clear_forest_for_ski()
	if had != links.coaches:
		_later(&"trafic", _reset_traffic)


var smooth: bool = false        ## vrai pendant la partie : reconstructions étalées
var trace: bool = false
var _jobs: Array[Array] = []


func _later(what: StringName, f: Callable) -> void:
	for k: int in _jobs.size():
		if _jobs[k][0] == what:
			_jobs.remove_at(k)
			break
	_jobs.append([what, f])


func _next_job() -> void:
	var e: Array = _jobs[0]
	var t: int = Time.get_ticks_usec()
	var more: Variant = (e[1] as Callable).call()   # vrai : le travail continue à l'image suivante
	if more != true:
		_jobs.erase(e)
	if trace:
		print("travail %s %.1f ms" % [e[0], float(Time.get_ticks_usec() - t) / 1000.0])


func _rebuild_ski() -> void:
	ski.refresh()
	_clear_forest_for_ski()


func _rebuild_props() -> void:
	if street_props == null:
		street_props = StreetProps.new()
		add_child(street_props)
	street_props.rebuild(game.city, kit_mat, tree_mat, game.buildings)
	street_props.season(summer)


func _rebuild_walkers() -> void:
	if _walkers != null:
		_walkers.queue_free()
	_walkers = VillageLife.walkers(_road_paths, 150, _walk_blocked, _paved_at, street_props.idle, quality == 2)
	add_child(_walkers)
	VillageLife.walkers_season(_walkers, summer)


func _rebuild_rail() -> void:
	if rail == null:
		rail = RailView.new()
		add_child(rail)
		rail.setup(kit_mat, building_mat, houses)
	rail.rebuild(game.city)


## Église, places et équipements publics : modèles du kit une fois achevés, chantier et abris de navette faits en code.
func _rebuild_feats() -> void:
	if _city_feats != null:
		_city_feats.queue_free()
	for old: String in _civic_keys:
		houses.remove(old)
	_civic_keys.clear()
	_civic_firs.clear()
	_civic_signs.clear()
	var k: MeshKit = MeshKit.new()
	var c: City = game.city
	for p: int in City.parcel_count():
		var f: int = c.feature[p]
		var at: Vector2 = City.center(p)
		if f == City.F_CHAPEL:
			_church_at = at
			_roofs_n = -1
			_put_civic("eglise", p, c.facing(p))
		elif f == City.F_PLACE:
			_put_civic("place", p, c.facing(p))
		elif f == City.F_CIVIC:
			var e: Dictionary = c.civic_at(p)
			if e.is_empty():
				continue
			if c.civic_progress(p) < 1.0:
				CivicMesh.site(k, City.item(String(e["id"])), Transform3D(Basis(Vector3.UP, deg_to_rad(float(e["rot"]))), Vector3(at.x, Terrain.height(at.x, at.y), at.y)),
					c.civic_progress(p), p)
			else:
				_put_civic(String(e["id"]), p, float(e["rot"]))
	# Abris des arrêts de navette, posés à l'angle du carrefour le plus dégagé.
	for n: Vector2i in c.all_stops():
		var sp: Vector3 = CityRoads.stop_spot(c, n)
		CivicMesh.shelter(k, Vector3(sp.x, Terrain.height(sp.x, sp.z), sp.z), sp.y)
	SectorLook.build(self, k, c, _civic_keys, _civic_firs)
	_city_feats = _add_mesh(k, true)


func _civic_at(p: int, rot_deg: float, id: String) -> Transform3D:
	var t: Transform3D = PlotFit.civic(game.city, p, rot_deg, PlotFit.box_of(CivicLook.model(id)))
	t.origin.y = Terrain.height(t.origin.x, t.origin.z) + 0.12
	return t


func _put_civic(id: String, p: int, rot_deg: float) -> void:
	var at: Transform3D = _civic_at(p, rot_deg, id)
	_civic_keys.append_array(CivicLook.put(houses, _civic_firs, id, p, at))
	Signs.civic(id, at, _civic_signs)


## Noms sur les façades : refaits seulement quand l'un d'eux change (voir Signs.show_all).
func _refresh_signs() -> void:
	if game.city == null:
		return
	if signs == null:
		signs = Signs.new()
		add_child(signs)
	var out: Array[Array] = _civic_signs.duplicate()
	for b: Building in game.buildings:
		if b.lots.is_empty() or b.kind == "gone":
			continue
		var f: PlotFit.Fit = _fit(b)
		if f == null or f.parts.is_empty() or Promo.is_wide(b):
			continue
		var t: Transform3D = f.parts[0][1] as Transform3D
		Signs.building(game, b, Transform3D(Basis(Vector3.UP, deg_to_rad(f.rot)), Vector3(f.at.x, _pad_at(f), f.at.y)) * Transform3D(Basis.IDENTITY, t.origin), String(f.parts[0][0]), t.basis.get_scale(), out)
	signs.show_all(out)


## Calque des parcelles (mode Construire) : couleur de zone, parcelles à vous cerclées de laiton.
func set_overlay(on: bool) -> void:
	overlay_on = on
	if on:
		_rebuild_overlay()
	elif _overlay != null:
		_overlay.visible = false


const ZONE_COLORS: Array[Color] = [Color(1, 1, 1, 0.10), Color(0.33, 0.70, 0.36, 0.42), Color(0.25, 0.48, 0.85, 0.42),
	Color(0.90, 0.55, 0.20, 0.45), Color(0.62, 0.50, 0.38, 0.45), Color(0.16, 0.42, 0.24, 0.45)]


func _rebuild_overlay() -> void:
	if _overlay == null:
		_overlay = MeshInstance3D.new()
		_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_overlay.material_override = _flat_material(true)
		add_child(_overlay)
	_overlay.visible = true
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: City = game.city
	var any: bool = false
	for p: int in City.parcel_count():
		if not c.buildable[p] and c.zone[p] == City.Z_NONE:
			continue
		var col: Color = ZONE_COLORS[c.zone[p]]
		if c.owner[p] == City.PRIVATE or c.owner[p] > 0:
			col = Color(0.55, 0.55, 0.58, 0.18) if c.zone[p] == City.Z_NONE else Color(col, 0.22)
		elif c.zone[p] == City.Z_NONE and c.owner[p] == City.COMMUNE and not c.road_access(p):
			col = Color(1, 1, 1, 0.05)
		var ctr: Vector2 = City.center(p)
		_ov_rect(st, ctr, 9.6, col, 0.9)
		if c.owner[p] == City.PLAYER:
			_ov_frame(st, ctr, 10.6, 1.0, Color(0.95, 0.78, 0.36, 0.95))
		any = true
	if any:
		_overlay.mesh = st.commit()


func _ov_rect(st: SurfaceTool, ctr: Vector2, h: float, col: Color, lift: float) -> void:
	var pts: Array[Vector2] = [ctr + Vector2(-h, -h), ctr + Vector2(h, -h), ctr + Vector2(h, h), ctr + Vector2(-h, h)]
	var v: Array[Vector3] = []
	for q: Vector2 in pts:
		v.append(Vector3(q.x, Terrain.height(q.x, q.y) + lift, q.y))
	var mid: Vector3 = Vector3(ctr.x, Terrain.height(ctr.x, ctr.y) + lift, ctr.y)
	for i: int in 4:
		for w: Vector3 in [v[i], v[(i + 1) % 4], mid]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(w)


func _ov_frame(st: SurfaceTool, ctr: Vector2, h: float, t: float, col: Color) -> void:
	for side: Array in [[Vector2(-h, -h), Vector2(h, -h + t)], [Vector2(-h, h - t), Vector2(h, h)], [Vector2(-h, -h), Vector2(-h + t, h)], [Vector2(h - t, -h), Vector2(h, h)]]:
		var a: Vector2 = ctr + (side[0] as Vector2)
		var b: Vector2 = ctr + (side[1] as Vector2)
		var corners: Array[Vector2] = [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
		var v: Array[Vector3] = []
		for q: Vector2 in corners:
			v.append(Vector3(q.x, Terrain.height(q.x, q.y) + 1.0, q.y))
		for w: Vector3 in [v[0], v[1], v[2], v[0], v[2], v[3]]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(w)


## Aperçu fidèle d'un projet composé : le vrai modèle, avec sa façade et sa hauteur. it vide : on l'efface.
func set_project(it: Dictionary, ctr: Vector2, rot_deg: float) -> void:
	if it.is_empty():
		_drop_parts("project")
		return
	var spec: Dictionary = it["spec"] as Dictionary
	var b: Building = Building.new()
	b.kind = String(it["kind"])
	b.floors = int(it["floors"])
	b.w = float(it["w"])
	b.d = float(it["d"])
	b.x = ctr.x
	b.z = ctr.y
	b.rot = rot_deg
	b.style_seed = 0
	b.facade = int(spec.get("facade", 0))
	_put_parts("project", b, Color(float(KitLook.row_for(b, float(int(spec.get("standing", 3))))), 0.0, 0.4, 0.0))


var _ghost_xf: Transform3D = Transform3D.IDENTITY


## Fantôme translucide du bâtiment à construire (vert si possible, rouge sinon). id vide : on l'efface.
func set_ghost(item_id: String, p: int, rot_deg: float, ok: bool) -> void:
	if item_id == "" or p < 0:
		if _ghost != null:
			_ghost.visible = false
		return
	if _ghost == null:
		_ghost = MeshInstance3D.new()
		_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost.material_override = m
		add_child(_ghost)
	var it: Dictionary = City.item(item_id)
	var ctr: Vector2 = City.center(p)
	var key: String = "%s|%d|%.0f" % [item_id, p, rot_deg]
	if String(_ghost.get_meta("key", "")) != key:
		_ghost.set_meta("key", key)
		if String(it["kind"]) in ["civic", "place"]:
			_ghost.mesh = KitMesh.build(CivicLook.model(item_id if String(it["kind"]) == "civic" else "place") + "_l")
			_ghost_xf = _civic_at(p, rot_deg, item_id if String(it["kind"]) == "civic" else "place")
			if String(it["kind"]) == "civic" and float(it.get("radius", 0.0)) > 0.0:
				var kc: MeshKit = MeshKit.new()
				CityRoads.radius_ring(kc, float(it["radius"]))
				kc.st.commit(_ghost.mesh as ArrayMesh)
		else:
			var b: Building = Building.new()
			b.kind = String(it["kind"])
			b.floors = int(it["floors"])
			b.w = float(it["w"])
			b.d = float(it["d"])
			b.x = ctr.x
			b.z = ctr.y
			b.style_seed = 4242
			var model: String = KitLook.model_for(b)
			_ghost.mesh = KitMesh.build(model + "_l") if model != "" else BuildingMesh.build(b, 3.0, 100.0, false)
			b.rot = rot_deg
			var gf: PlotFit.Fit = PlotFit.of(game.city, b)
			if not gf.parts.is_empty():
				_ghost.mesh = KitMesh.build(String(gf.parts[0][0]) + "_l")
			_ghost_xf = Transform3D(Basis(Vector3.UP, deg_to_rad(gf.rot)), Vector3(gf.at.x, _pad_at(gf), gf.at.y)) * (gf.parts[0][1] as Transform3D if not gf.parts.is_empty() else Transform3D(Basis.from_scale(gf.scale), Vector3.ZERO))
	_ghost.transform = _ghost_xf
	(_ghost.material_override as StandardMaterial3D).albedo_color = Color(0.55, 0.95, 0.62, 0.7) if ok else Color(1.0, 0.38, 0.32, 0.7)
	_ghost.visible = true


## Aperçu d'une route à tracer (tronçons) et des parcelles touchées. Liste vide : on l'efface.
func set_preview(edges: Array[int], parcels: Array[int], ok: bool, node: Vector2i = Vector2i(-1, -1)) -> void:
	if _preview == null:
		_preview = MeshInstance3D.new()
		_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_preview.material_override = _flat_material(true)
		add_child(_preview)
	if edges.is_empty() and parcels.is_empty() and node.x < 0:
		_preview.visible = false
		return
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col: Color = Color(0.98, 0.82, 0.40, 0.85) if ok else Color(0.95, 0.35, 0.3, 0.85)
	for e: int in edges:
		var ends: Array[Vector2i] = City.edge_ends(e)
		var a: Vector2 = City.node_pos(ends[0].x, ends[0].y)
		var b: Vector2 = City.node_pos(ends[1].x, ends[1].y)
		var m: Vector2 = (a + b) * 0.5
		var half: Vector2 = Vector2(absf(b.x - a.x) * 0.5 + 3.5, absf(b.y - a.y) * 0.5 + 3.5)
		var pts: Array[Vector2] = [m + Vector2(-half.x, -half.y), m + Vector2(half.x, -half.y), m + Vector2(half.x, half.y), m + Vector2(-half.x, half.y)]
		var v: Array[Vector3] = []
		for q: Vector2 in pts:
			v.append(Vector3(q.x, Terrain.height(q.x, q.y) + 1.1, q.y))
		for w: Vector3 in [v[0], v[1], v[2], v[0], v[2], v[3]]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(w)
	for p: int in parcels:
		_ov_frame(st, City.center(p), 11.4, 1.6, col)
	if node.x >= 0:
		var np: Vector2 = City.node_pos(node.x, node.y)
		_ov_rect(st, np, 4.5, Color(0.98, 0.82, 0.40, 0.95), 1.3)
	_preview.mesh = st.commit()
	_preview.visible = true
