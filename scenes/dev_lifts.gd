extends Node3D
## Scène de mise au point des remontées (agent « remontées ») : relief, ambiance et forêt comme
## scenes/main.gd, un téléski (v 0.80 → 0.64) et un télésiège (v 0.80 → 0.30).
## Vue choisie par l'argument utilisateur après le chemin de scène (tools/capture.gd) :
## over | chair | tbar | mid | tmid | rider | crider | top | preview. Affiche temps de construction et statistiques de rendu.

const WORLD_SEED: int = 7

var heightfield: Heightfield
var atmosphere: Atmosphere
var camera: Camera3D
var tbar: LiftView
var chair: LiftView
var tbar_lift: Lift
var chair_lift: Lift
var _frame: int = 0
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
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, clear)
	var village: VillageView = VillageView.new()
	add_child(village)
	village.build(heightfield, village_area, WORLD_SEED * 97)
	atmosphere.set_hour(16.4)

	tbar_lift = Lift.create(heightfield, Lift.Kind.TBAR, _axis(0.80) + Vector2(-70.0, 0.0), _axis(0.64) + Vector2(-70.0, 0.0))
	tbar_lift.id = 1
	chair_lift = Lift.create(heightfield, Lift.Kind.CHAIR, _axis(0.80) + Vector2(40.0, 0.0), _axis(0.30) + Vector2(40.0, 0.0))
	chair_lift.id = 2
	print("téléski : %d m, %d pylônes, erreurs %s" % [int(tbar_lift.length), tbar_lift.pylons.size(), str(tbar_lift.errors)])
	print("télésiège : %d m, %d pylônes, erreurs %s" % [int(chair_lift.length), chair_lift.pylons.size(), str(chair_lift.errors)])
	tbar = _make_view(tbar_lift)
	chair = _make_view(chair_lift)
	# Mesure : reconstruction répétée (cas du tracé en direct), caches déjà chauds.
	var t0: int = Time.get_ticks_usec()
	for i: int in 10:
		chair.build(chair_lift)
	var t1: int = Time.get_ticks_usec()
	for i: int in 10:
		tbar.build(tbar_lift)
	var t2: int = Time.get_ticks_usec()
	print("build télésiège %.2f ms, téléski %.2f ms (moyenne sur 10)" % [(t1 - t0) / 10000.0, (t2 - t1) / 10000.0])
	if view == "preview":
		chair.set_preview(true)
		var bad: Lift = Lift.create(heightfield, Lift.Kind.TBAR, _axis(0.62) + Vector2(60.0, 0.0), _axis(0.40) + Vector2(60.0, 0.0))
		var ghost: LiftView = LiftView.new()
		ghost.heightfield = heightfield
		add_child(ghost)
		ghost.build(bad)
		ghost.set_preview(bad.is_valid())
		print("aperçu invalide : %s" % str(bad.errors))
	else:
		chair.commit()
		tbar.commit()
	var ts: String = OS.get_environment("LIFT_TIME_SCALE")
	if ts != "":
		chair.time_scale = float(ts)
		tbar.time_scale = float(ts)
	for v: LiftView in [tbar, chair]:
		print("lift %d : %d agrès, %d tris structure, %d câble, %d/agrès, %d/skieur, %d skieurs, total %d" % [v.lift_id, v.carrier_count, v.static_triangles, v.cable_triangles, v.carrier_triangles, v.skier_triangles, v.riders_visible, v.triangle_count()])
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 0.5
	camera.far = 9000.0
	add_child(camera)
	camera.current = true
	_apply_view(view)


func _make_view(l: Lift) -> LiftView:
	var v: LiftView = LiftView.new()
	v.heightfield = heightfield
	add_child(v)
	v.build(l)
	return v


## Axe de l'ancienne combe (repère v1), transposé sur la carte actuelle.
func _axis(v: float) -> Vector2:
	return heightfield.from_v1_uv(0.5, v)


func _view_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	return args[3] if args.size() > 3 else "over"


func _look(target: Vector3, pitch: float, yaw: float, dist: float) -> void:
	var p: float = deg_to_rad(pitch)
	var dir: Vector3 = Vector3(0.0, sin(p), cos(p)).rotated(Vector3.UP, deg_to_rad(yaw))
	camera.global_position = target + dir * dist
	camera.look_at(target, Vector3.UP)


func _apply_view(view: String) -> void:
	match view:
		"chair":
			_look(chair_lift.bottom + Vector3(0.0, 3.0, -4.0), 28.0, 35.0, 34.0)
		"tbar":
			_look(tbar_lift.bottom + Vector3(0.0, 2.0, -6.0), 26.0, -30.0, 28.0)
		"mid":
			_look(chair_lift.point_on_cable(0.35) + Vector3(0.0, -6.0, 0.0), 22.0, 60.0, 55.0)
		"tmid":
			_look(tbar_lift.point_on_cable(0.45) + Vector3(0.0, -5.0, 0.0), 24.0, -55.0, 40.0)
		"rider":
			var mm: MultiMesh = (tbar.get_node("Skiers") as MultiMeshInstance3D).multimesh
			var at: Vector3 = mm.get_instance_transform(mini(3, mm.visible_instance_count - 1)).origin
			_look(at + Vector3(0.0, 1.5, 0.0), 22.0, -70.0, 9.0)
		"crider":
			_look(chair_lift.point_on_cable(0.12) + Vector3(0.0, -3.0, 0.0), 15.0, 50.0, 22.0)
		"top":
			_look(chair_lift.top + Vector3(0.0, 3.0, 0.0), 32.0, 200.0, 40.0)
		"preview":
			_look(chair_lift.point_on_cable(0.25), 38.0, 20.0, 520.0)
		_:
			_look(chair_lift.point_on_cable(0.22) + Vector3(-60.0, 0.0, 0.0), 36.0, 20.0, 640.0)


func _process(_delta: float) -> void:
	_frame += 1
	if _frame == 8:
		_stats_all = _visible_stats()
		tbar.visible = false
		chair.visible = false
	elif _frame == 11:
		var without: Vector2i = _visible_stats()
		tbar.visible = true
		chair.visible = true
		print("rendu visible : %d triangles, %d appels | remontées : %d triangles, %d appels" % [_stats_all.x, _stats_all.y, _stats_all.x - without.x, _stats_all.y - without.y])
	elif _frame >= 13 and _frame < 13 + 3 * 5 and OS.get_environment("LIFT_NODE_STATS") != "":
		# Détail par nœud du télésiège : on masque un enfant à la fois.
		var step: int = _frame - 13
		var nodes: Array[Node] = chair.get_children()
		var idx: int = step / 3
		if step % 3 == 0:
			_stats_all = _visible_stats()
			(nodes[idx] as Node3D).visible = false
		elif step % 3 == 2:
			var w: Vector2i = _visible_stats()
			(nodes[idx] as Node3D).visible = true
			print("  %s : %d triangles, %d appels" % [nodes[idx].name, _stats_all.x - w.x, _stats_all.y - w.y])


func _visible_stats() -> Vector2i:
	var vp: RID = get_viewport().get_viewport_rid()
	var prims: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var calls: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return Vector2i(prims, calls)
