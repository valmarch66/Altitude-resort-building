extends Node3D
## Scène de mise au point du décor (agent Décor) : terrain, forêt, rochers, hameau, sous la même
## lumière que scenes/main.gd (Atmosphere). Vue choisie par l'argument utilisateur après le chemin de
## scène (tools/capture.gd) : over | mid | village | chalet | edge | dusk. Affiche les statistiques de rendu.

const WORLD_SEED: int = 7

var heightfield: Heightfield
var atmosphere: Atmosphere
var forest: ForestView
var rocks: RockField
var village: VillageView
var camera: Camera3D
var _frame: int = 0
var _stats_all: Vector2i = Vector2i.ZERO


func _ready() -> void:
	heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, WORLD_SEED)
	var s: float = heightfield.world_size()
	var view: String = _view_arg()
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	# Zones : API du relief si disponible (village_rect / ski_area_rect), sinon valeurs de repli.
	var village_area: Rect2 = Rect2(s * 0.5 - 125.0, s * 0.9 - 75.0, 250.0, 150.0)
	var ski: Rect2 = Rect2(s * 0.34, s * 0.1, s * 0.32, s * 0.73)
	if heightfield.has_method("village_rect"):
		village_area = heightfield.call("village_rect")
	if heightfield.has_method("ski_area_rect"):
		ski = heightfield.call("ski_area_rect")
	var clear: Array[Rect2] = [village_area.grow(10.0), ski]
	var t0: int = Time.get_ticks_msec()
	forest = ForestView.new()
	add_child(forest)
	var trees: int = forest.build(heightfield, WORLD_SEED * 31, 3000, clear)
	var t1: int = Time.get_ticks_msec()
	rocks = RockField.new()
	add_child(rocks)
	var rock_n: int = rocks.build(heightfield, WORLD_SEED * 53, 240, clear, forest.edge_points)
	village = VillageView.new()
	add_child(village)
	var houses: int = village.build(heightfield, village_area, WORLD_SEED * 97)
	atmosphere.window_glow_changed.connect(village.set_window_glow)
	var t2: int = Time.get_ticks_msec()
	print("décor : %d arbres (%d ms), %d rochers, %d chalets, %d tris hameau (%d ms)" % [trees, t1 - t0, rock_n, houses, village.triangle_count, t2 - t1])
	atmosphere.set_hour(17.75 if view == "dusk" else 16.4)
	village.set_window_glow(atmosphere.window_glow)
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 1.0
	camera.far = 9000.0
	add_child(camera)
	camera.current = true
	_apply_view(view, village_area)


func _view_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	return args[3] if args.size() > 3 else "over"


func _look(target: Vector3, pitch: float, yaw: float, dist: float) -> void:
	var p: float = deg_to_rad(pitch)
	var dir: Vector3 = Vector3(0.0, sin(p), cos(p)).rotated(Vector3.UP, deg_to_rad(yaw))
	camera.global_position = target + dir * dist
	camera.look_at(target, Vector3.UP)


func _apply_view(view: String, village_area: Rect2) -> void:
	var s: float = heightfield.world_size()
	var vc: Vector2 = village_area.get_center()
	var vt: Vector3 = Vector3(vc.x, heightfield.height_at(vc.x, vc.y) + 3.0, vc.y)
	match view:
		"village", "dusk":
			_look(vt, 32.0, 16.0, 125.0)
		"chalet":
			var t: Transform3D = village.chalet_transforms[0]
			_look(t.origin + Vector3(0.0, 4.0, 0.0), 20.0, rad_to_deg(t.basis.get_euler().y) + 28.0, 46.0)
		"mid":
			_look(Vector3(vc.x, 60.0, vc.y - 330.0), 30.0, 14.0, 650.0)
		"edge":
			_look(_edge_point() + Vector3(0.0, 6.0, 0.0), 26.0, 35.0, 150.0)
		_:
			_look(Vector3(s * 0.5, 180.0, s * 0.52), 30.0, 14.0, 1100.0)


## Point de lisière : arbre de bordure le plus proche du bord gauche du domaine skiable, aux 3/4 aval.
func _edge_point() -> Vector3:
	var s: float = heightfield.world_size()
	var ski: Rect2 = Rect2(s * 0.34, s * 0.1, s * 0.32, s * 0.73)
	if heightfield.has_method("ski_area_rect"):
		ski = heightfield.call("ski_area_rect")
	var goal: Vector2 = Vector2(ski.position.x - 30.0, ski.position.y + ski.size.y * 0.72)
	var best: Vector3 = Vector3(goal.x, heightfield.height_at(goal.x, goal.y), goal.y)
	var best_d: float = INF
	for p: Vector3 in forest.edge_points:
		var d: float = Vector2(p.x, p.z).distance_to(goal)
		if d < best_d:
			best_d = d
			best = p
	return best


func _process(_delta: float) -> void:
	_frame += 1
	# Mesure : passe visible seulement (hors ombres), avec puis sans forêt.
	if _frame == 5:
		var t0: int = Time.get_ticks_usec()
		forest.update_lod(camera.global_position, true)
		print("tri LOD forêt : %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	if _frame == 8:
		_stats_all = _visible_stats()
		forest.visible = false
	elif _frame == 11:
		var without: Vector2i = _visible_stats()
		forest.visible = true
		print("rendu visible : %d triangles, %d appels | forêt : %d triangles, %d appels, %d arbres détaillés" % [_stats_all.x, _stats_all.y, _stats_all.x - without.x, _stats_all.y - without.y, forest.near_count])


func _visible_stats() -> Vector2i:
	var vp: RID = get_viewport().get_viewport_rid()
	var prims: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var calls: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return Vector2i(prims, calls)
