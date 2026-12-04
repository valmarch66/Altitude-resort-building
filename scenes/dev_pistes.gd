extends Node3D
## Scène de mise au point des pistes (agent Pistes) : relief, décor et lumière comme scenes/main.gd,
## puis 4 pistes de difficultés différentes dans la combe (dont une rouge qui traverse la forêt du
## versant droit : dégagement des arbres et rochers) et 2 aperçus (valide / invalide) en mode « preview ».
## Vue choisie par l'argument utilisateur après le chemin de scène (tools/capture.gd) :
## over | game_far | game_near | near | forest | black | start | signs | finish | preview. Affiche le temps de build et les statistiques de rendu.

const WORLD_SEED: int = 7
## Points de passage (u, v normalisés sur la carte) : verte, bleue, rouge (forêt), noire.
const PISTES: Array[Array] = [
	[Vector2(0.44, 0.66), Vector2(0.40, 0.73), Vector2(0.43, 0.81)],
	[Vector2(0.48, 0.55), Vector2(0.54, 0.63), Vector2(0.46, 0.70), Vector2(0.52, 0.80)],
	[Vector2(0.70, 0.62), Vector2(0.68, 0.72), Vector2(0.62, 0.80)],
	[Vector2(0.49, 0.18), Vector2(0.51, 0.27), Vector2(0.49, 0.35), Vector2(0.50, 0.44)],
]
const CORRIDOR_MARGIN: float = 4.0   ## marge de dégagement au-delà du damé (m)

var heightfield: Heightfield
var atmosphere: Atmosphere
var forest: ForestView
var rocks: RockField
var camera: Camera3D
var views: Array[PisteView] = []
var pistes: Array[Piste] = []
var _frame: int = 0
var _probe_name: String = ""
var _stats_all: Vector2i = Vector2i.ZERO


func _ready() -> void:
	heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, WORLD_SEED)
	var view: String = _view_arg()
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var backdrop: BackdropView = BackdropView.new()
	add_child(backdrop)
	backdrop.build(heightfield)
	for child: Node in backdrop.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var village_area: Rect2 = heightfield.village_rect()
	var clear: Array[Rect2] = [village_area.grow(10.0), heightfield.ski_area_rect()]
	forest = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, clear)
	rocks = RockField.new()
	add_child(rocks)
	rocks.build(heightfield, WORLD_SEED * 53, 240, clear, forest.edge_points)
	var village: VillageView = VillageView.new()
	add_child(village)
	village.build(heightfield, village_area, WORLD_SEED * 97)
	atmosphere.window_glow_changed.connect(village.set_window_glow)

	var s: float = heightfield.world_size()
	for i: int in PISTES.size():
		var pts: PackedVector2Array = PackedVector2Array()
		for uv: Vector2 in PISTES[i]:
			pts.append(heightfield.from_v1_uv(uv.x, uv.y))   # repère de la carte v1, transposé
		var p: Piste = Piste.create(heightfield, pts)
		p.id = i + 1
		pistes.append(p)
		# Tracé point par point comme le joueur : build + set_preview à chaque point, puis commit.
		var pv: PisteView = PisteView.new()
		add_child(pv)
		var t0: int = Time.get_ticks_usec()
		pv.build(heightfield, p)
		var t1: int = Time.get_ticks_usec()
		pv.commit()
		var t2: int = Time.get_ticks_usec()
		var trees: int = forest.clear_corridor(p.path, Piste.WIDTH * 0.5 + CORRIDOR_MARGIN)
		var stones: int = rocks.clear_corridor(p.path, Piste.WIDTH * 0.5 + CORRIDOR_MARGIN)
		var t3: int = Time.get_ticks_usec()
		print("piste %d %s : %d m, %d %% | build %.2f ms, commit %.2f ms, %d triangles | %d arbres et %d rochers dégagés en %.1f ms" % [
				p.id, Piste.difficulty_name(p.difficulty), int(p.length), int(p.max_slope_pct),
				(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, pv.triangle_count(), trees, stones, (t3 - t2) / 1000.0])
		views.append(pv)
	if view == "preview":
		_add_previews(s)
	atmosphere.set_hour(16.4)
	village.set_window_glow(atmosphere.window_glow)
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 1.0
	camera.far = 9000.0
	add_child(camera)
	camera.current = true
	_apply_view(view)


## Aperçus en cours de tracé : une piste valide (translucide, couleur de difficulté), une invalide (rouge).
func _add_previews(s: float) -> void:
	var sets: Array[Array] = [
		[Vector2(0.56, 0.66), Vector2(0.59, 0.74), Vector2(0.55, 0.81)],
		[Vector2(0.58, 0.50), Vector2(0.57, 0.56), Vector2(0.58, 0.48)],
	]
	for pts_uv: Array in sets:
		var p: Piste = Piste.create(heightfield, PackedVector2Array())
		var pv: PisteView = PisteView.new()
		add_child(pv)
		var pts: PackedVector2Array = PackedVector2Array()
		for uv: Vector2 in pts_uv:
			pts.append(heightfield.from_v1_uv(uv.x, uv.y))
			p.waypoints = pts
			p.rebuild(heightfield)
			var t0: int = Time.get_ticks_usec()
			pv.build(heightfield, p)
			pv.set_preview(p.is_valid())
			print("aperçu %d points : %.2f ms, valide = %s %s" % [pts.size(), (Time.get_ticks_usec() - t0) / 1000.0, p.is_valid(), p.errors])
		print("nœuds enfants de l'aperçu : %d" % pv.get_child_count())


func _view_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	return args[3] if args.size() > 3 else "over"


func _look(target: Vector3, pitch: float, yaw: float, dist: float) -> void:
	var p: float = deg_to_rad(pitch)
	var dir: Vector3 = Vector3(0.0, sin(p), cos(p)).rotated(Vector3.UP, deg_to_rad(yaw))
	camera.global_position = target + dir * dist
	camera.look_at(target, Vector3.UP)


func _at(u: float, v: float, up: float = 0.0) -> Vector3:
	var p: Vector2 = heightfield.from_v1_uv(u, v)   # repère de la carte v1, transposé
	return Vector3(p.x, heightfield.height_at(p.x, p.y) + up, p.y)


func _apply_view(view: String) -> void:
	var s: float = heightfield.world_size()
	match view:
		"near":
			_look(_at(0.49, 0.68), 30.0, 10.0, 430.0)
		"forest":
			_look(_at(0.68, 0.71), 32.0, -18.0, 260.0)
		"start":
			_look(pistes[1].start() + Vector3(0.0, 4.0, 0.0), 24.0, 20.0, 80.0)
		"finish":
			_look(pistes[1].finish() + Vector3(0.0, 4.0, 0.0), 22.0, 10.0, 90.0)
		"game_far":  # cadrage de la vue d'ensemble de scenes/main.gd
			_look(_at(0.5, 0.6), 20.0, 16.0, 1500.0)
		"game_near":  # cadrage de la vue proche de scenes/main.gd
			_look(_at(0.5, 0.62), 26.0, 10.0, 420.0)
		"black":
			_look(_at(0.50, 0.30), 26.0, 25.0, 300.0)
		"signs":
			_look(pistes[2].start() + Vector3(0.0, 5.0, 0.0), 16.0, -10.0, 60.0)
		"preview":
			_look(_at(0.56, 0.64), 34.0, 8.0, 520.0)
		_:
			_look(_at(0.5, 0.52, 0.0), 30.0, 14.0, 1100.0)


func _process(_delta: float) -> void:
	_frame += 1
	# Mesure : passe visible seulement (hors ombres), avec puis sans pistes.
	if _frame == 8:
		_stats_all = _visible_stats()
		for pv: PisteView in views:
			pv.visible = false
	elif _frame == 11:
		var without: Vector2i = _visible_stats()
		print("rendu visible : %d primitives, %d appels | pistes : %d primitives, %d appels" % [_stats_all.x, _stats_all.y, _stats_all.x - without.x, _stats_all.y - without.y])
		_stats_all = without
		views[1].visible = true
	elif _frame == 14:
		var one: Vector2i = _visible_stats()
		print("piste bleue seule : %d primitives, %d appels" % [one.x - _stats_all.x, one.y - _stats_all.y])
		_only("Ribbon")
	elif _frame == 17 or _frame == 20 or _frame == 23:
		var st: Vector2i = _visible_stats()
		print("  %s seul : %d primitives, %d appels" % [_probe_name, st.x - _stats_all.x, st.y - _stats_all.y])
		_only("Markers" if _frame == 17 else ("Signs" if _frame == 20 else ""))


func _visible_stats() -> Vector2i:
	var vp: RID = get_viewport().get_viewport_rid()
	var prims: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var calls: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return Vector2i(prims, calls)


## Mesure : ne laisse visible qu'un composant de la piste bleue ("" = tout réafficher).
func _only(component: String) -> void:
	_probe_name = component
	for c: Node in views[1].get_children():
		(c as Node3D).visible = component == "" or c.name == component
	if component == "":
		for pv: PisteView in views:
			pv.visible = true
