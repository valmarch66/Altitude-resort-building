extends Node3D
## Scène de mise au point du village du joueur : relief, forêt, décor discret (VillageView en mode
## réservé), village de départ + un exemplaire de chaque type à chaque niveau (PlayerVillageView),
## sous la lumière du jeu (Atmosphere). Fenêtre en portrait (720 × 1280).
## Arguments utilisateur après le chemin de scène (tools/capture.gd) :
##   [3] vue : near | station | far | row1 | row2 | row3 [5] left/right | starter | ghost | focus [5] type [6] niveau
##   [4] heure (ex. 17.8 pour le crépuscule)
## Affiche les statistiques de rendu (passe visible et ombres, avec puis sans le village).

const WORLD_SEED: int = 7

var heightfield: Heightfield
var atmosphere: Atmosphere
var village: Village
var view: PlayerVillageView
var decor: VillageView
var camera: Camera3D
var _frame: int = 0
var _with: Vector4i = Vector4i.ZERO
var _rows: Array[float] = []   ## z des rangées de démonstration (niveaux 1, 2, 3)


func _ready() -> void:
	if OS.get_environment("ALTITUDE_SCREEN_SCALE") == "":
		get_window().size = Vector2i(720, 1280)   # sinon : taille imposée par tools/capture.gd (--portrait)
	heightfield = Heightfield.new(161, 12.0, WORLD_SEED)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = args[3] if args.size() > 3 else "near"
	var hour: float = float(args[4]) if args.size() > 4 else 15.2
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	village = Village.new(heightfield)
	var zone: Rect2 = village.buildable_rect()
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, [zone.grow(6.0), heightfield.ski_area_rect()])
	decor = VillageView.new()
	decor.reserved_rect = zone
	add_child(decor)
	decor.build(heightfield, heightfield.village_rect(), WORLD_SEED * 97)
	var t0: int = Time.get_ticks_usec()
	if mode != "focus":
		village.add_starter_layout()
	if mode == "rich":
		_add_rich_village()
	elif mode == "focus":
		_add_focus(args)
	else:
		_add_showcase()
	view = PlayerVillageView.new()
	add_child(view)
	view.setup(heightfield, village)
	var t1: int = Time.get_ticks_usec()
	print("village : %d bâtiments, %d triangles, construction des vues %.1f ms" % [village.buildings.size(), view.triangle_count(), (t1 - t0) / 1000.0])
	print("totaux : ", village.totals())
	for b: Building in village.buildings:
		var v: BuildingView = view.view_for(b.id)
		print("  %-11s niv %d  %5d tris  %s" % [b.type_id, b.level, v.triangle_count(), str(b.xz)])
	atmosphere.window_glow_changed.connect(view.set_window_glow)
	atmosphere.window_glow_changed.connect(decor.set_window_glow)
	atmosphere.set_hour(hour)
	view.set_window_glow(atmosphere.window_glow)
	decor.set_window_glow(atmosphere.window_glow)
	camera = Camera3D.new()
	camera.fov = 50.0
	camera.near = 1.0
	camera.far = 9000.0
	add_child(camera)
	camera.current = true
	_apply_view(mode)


## Un exemplaire de chaque type à chaque niveau : une rangée par niveau, à l'arrière de la zone.
func _add_showcase() -> void:
	var zone: Rect2 = village.buildable_rect()
	var types: Array[String] = BuildingCatalog.ORDER
	_rows = [zone.position.y + 24.0, zone.position.y + 66.0, zone.position.y + 108.0]
	for lv: int in 3:
		var x: float = zone.position.x + 14.0
		for i: int in types.size():
			var sz: Vector2 = BuildingCatalog.size_of(types[i])
			var target: Vector2 = Vector2(x + sz.x * 0.5, _rows[lv])
			x += sz.x + 6.0
			var b: Building = village.find_spot(types[i], target, 0)
			if b == null:
				push_warning("pas de place pour %s niv %d" % [types[i], lv + 1])
				continue
			b.level = lv + 1
			village.add_building(b)


## Vue « focus » : un seul bâtiment (ou un hameau de 3 chalets) isolé devant le village de départ.
func _add_focus(a: PackedStringArray) -> void:
	var t: String = a[5] if a.size() > 5 else BuildingCatalog.HOTEL
	var lv: int = int(a[6]) if a.size() > 6 else 3
	var zone: Rect2 = village.buildable_rect()
	var target: Vector2 = Vector2(zone.get_center().x - 90.0, zone.position.y + 180.0)
	var offsets: Array[Vector2] = [Vector2.ZERO]
	if t == BuildingCatalog.CHALET:
		offsets = [Vector2(-12.0, 6.0), Vector2(0.0, 0.0), Vector2(12.0, 6.0)]
	for i: int in offsets.size():
		var b: Building = village.find_spot(t, target + offsets[i], 0)
		if b != null:
			b.level = lv
			village.add_building(b)


## Village touristique « riche » autour du village de départ : rue commerçante, place, patinoire, spa,
## luge, hameau de chalets, décor (vue « rich »).
func _add_rich_village() -> void:
	var c: Vector2 = heightfield.village_rect().get_center()
	var plan: Array[Array] = [
		[BuildingCatalog.PLAZA, Vector2(-12.0, -6.0), 0, 3],
		[BuildingCatalog.SHOPS, Vector2(-36.0, -12.0), 0, 3],
		[BuildingCatalog.RESTAURANT, Vector2(-36.0, -30.0), 0, 2],
		[BuildingCatalog.RENTAL, Vector2(-18.0, -30.0), 0, 2],
		[BuildingCatalog.SKATING, Vector2(-18.0, 24.0), 0, 3],
		[BuildingCatalog.SPA, Vector2(54.0, -24.0), 0, 3],
		[BuildingCatalog.HOTEL, Vector2(60.0, 0.0), 0, 2],
		[BuildingCatalog.SLEDGE, Vector2(-60.0, 18.0), 0, 2],
		[BuildingCatalog.CHALET, Vector2(66.0, 24.0), 0, 1],
		[BuildingCatalog.CHALET, Vector2(78.0, 24.0), 0, 2],
		[BuildingCatalog.CHALET, Vector2(90.0, 24.0), 0, 3],
		[BuildingCatalog.CHALET, Vector2(72.0, 42.0), 0, 2],
		[BuildingCatalog.CHALET, Vector2(84.0, 42.0), 0, 1],
		[BuildingCatalog.SCHOOL, Vector2(18.0, 36.0), 0, 2],
		[BuildingCatalog.DECOR_TREES, Vector2(3.0, -9.0), 0, 3],
		[BuildingCatalog.DECOR_ARCH, Vector2(-12.0, 9.0), 0, 3],
		[BuildingCatalog.DECOR_LAMPS, Vector2(-27.0, 3.0), 0, 2],
		[BuildingCatalog.DECOR_LAMPS, Vector2(15.0, 9.0), 0, 3],
		[BuildingCatalog.DECOR_TREES, Vector2(-51.0, -3.0), 0, 2],
		[BuildingCatalog.DECOR_TREES, Vector2(39.0, 15.0), 0, 1],
	]
	for p: Array in plan:
		var b: Building = village.find_spot(str(p[0]), c + (p[1] as Vector2), int(p[2]))
		if b == null:
			push_warning("pas de place pour " + str(p[0]))
			continue
		b.level = int(p[3])
		village.add_building(b)


func _look(target: Vector3, pitch: float, yaw: float, dist: float) -> void:
	var p: float = deg_to_rad(pitch)
	var dir: Vector3 = Vector3(0.0, sin(p), cos(p)).rotated(Vector3.UP, deg_to_rad(yaw))
	camera.global_position = target + dir * dist
	camera.look_at(target, Vector3.UP)


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, heightfield.height_at(x, z), z)


func _apply_view(mode: String) -> void:
	var zone: Rect2 = village.buildable_rect()
	var c: Vector2 = zone.get_center()
	match mode:
		"far":
			_look(_ground(c.x, c.y - 120.0), 24.0, 14.0, 1300.0)
		"station":
			_look(_ground(c.x, c.y), 34.0, 14.0, 520.0)
		"row1", "row2", "row3":
			var lv: int = int(mode.substr(3)) - 1
			var left: bool = OS.get_cmdline_user_args().size() > 5 and OS.get_cmdline_user_args()[5] == "right"
			var x: float = c.x - 128.0 if not left else c.x + 132.0
			_look(_ground(x, _rows[lv] - 22.0) + Vector3(0, 3, 0), 26.0, 0.0, 105.0)
		"focus":
			# focus <heure> <type> <niveau> : gros plan sur un bâtiment de la vitrine.
			var a: PackedStringArray = OS.get_cmdline_user_args()
			var want_t: String = a[5] if a.size() > 5 else BuildingCatalog.HOTEL
			var want_l: int = int(a[6]) if a.size() > 6 else 3
			var sum: Vector3 = Vector3.ZERO
			var n: int = 0
			for b: Building in village.buildings:
				if b.type_id == want_t and b.level == want_l:
					sum += view.view_for(b.id).position
					n += 1
			if n > 0:
				var span: float = maxf(BuildingCatalog.size_of(want_t).x, BuildingCatalog.size_of(want_t).y)
				if n > 1:
					span = 34.0
				if want_t == BuildingCatalog.HOTEL:
					span = 30.0
				_look(sum / n + Vector3(0, span * 0.2, 0), 24.0, 28.0, maxf(20.0, span * 2.15))
		"rich":
			_look(_ground(c.x - 4.0, c.y + 10.0) + Vector3(0, 3, 0), 36.0, 10.0, 215.0)
		"starter":
			_look(_ground(955.0, 1722.0) + Vector3(0, 3, 0), 34.0, 8.0, 175.0)
		"ghost":
			var b: Building = Building.create(BuildingCatalog.RESTAURANT, Vector2(c.x - 20.0, c.y + 60.0))
			village.check_building(b)
			view.show_preview(b, b.is_valid())
			var bad: Building = Building.create(BuildingCatalog.HOTEL, village.buildings[0].xz + Vector2(6.0, 0.0))
			village.check_building(bad)
			var pv2: BuildingView = BuildingView.new()
			add_child(pv2)
			pv2.build(heightfield, bad)
			pv2.set_preview(bad.is_valid())
			_look(_ground(c.x - 10.0, c.y + 30.0) + Vector3(0, 3, 0), 34.0, 4.0, 230.0)
		_:
			_look(_ground(c.x, c.y - 20.0) + Vector3(0, 3, 0), 32.0, 12.0, 300.0)


func _process(_delta: float) -> void:
	_frame += 1
	if _frame == 8:
		_with = _stats()
		view.visible = false
	elif _frame == 11:
		var without: Vector4i = _stats()
		view.visible = true
		print("rendu total : %d appels, %d primitives (visible) + %d appels, %d primitives (ombres)" % [_with.y, _with.x, _with.w, _with.z])
		print("village joueur : %d appels, %d primitives (visible) ; ombres : %d appels, %d primitives" % [_with.y - without.y, _with.x - without.x, _with.w - without.w, _with.z - without.z])


func _stats() -> Vector4i:
	var vp: RID = get_viewport().get_viewport_rid()
	var v_prims: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var v_calls: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var s_prims: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var s_calls: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return Vector4i(v_prims, v_calls, s_prims, s_calls)
