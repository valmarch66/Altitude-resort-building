extends Node3D
## Scène de mise au point des skieurs (étape 3) : relief et décor comme scenes/main.gd, un téléski
## (verte) et un télésiège (rouge, noire), une ResortSim en accéléré et la SkierView.
## Vue choisie par l'argument utilisateur après le chemin de scène (tools/capture.gd) :
## piste | queue | queue_top | queue_close | far | station | walk | close | skier | skier2 | walker. Variables d'environnement :
## SKIERS_HOUR (heure atteinte en accéléré avant la capture, défaut 11), SKIERS_ATTR (attractivité
## du village, défaut 250), SKIERS_PORTRAIT=0 pour garder la fenêtre paysage.
## Affiche la fréquentation, le bilan provisoire et les statistiques de rendu (avec / sans skieurs).

const WORLD_SEED: int = 7
const GREEN: Array[Vector2] = [Vector2(807, 1266), Vector2(880, 1340), Vector2(870, 1460), Vector2(823, 1535)]
const RED: Array[Vector2] = [Vector2(982, 690), Vector2(900, 850), Vector2(880, 1100), Vector2(930, 1350), Vector2(947, 1535)]
const BLACK: Array[Vector2] = [Vector2(1030, 692), Vector2(1090, 900), Vector2(1080, 1200), Vector2(995, 1537)]

var heightfield: Heightfield
var atmosphere: Atmosphere
var camera: Camera3D
var area: SkiArea
var sim: ResortSim
var skier_view: SkierView
var lift_views: Array[LiftView] = []
var _frame: int = 0
var _stats_all: Vector2i = Vector2i.ZERO
var _gains: int = 0
var _frozen: bool = false   ## vues de détail : la simulation est figée pour cadrer un skieur


func _ready() -> void:
	if OS.get_environment("SKIERS_PORTRAIT") != "0":
		get_window().size = Vector2i(720, 1280)
	heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, WORLD_SEED)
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
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, [village_area.grow(10.0), heightfield.ski_area_rect()])
	var village: VillageView = VillageView.new()
	add_child(village)
	village.build(heightfield, village_area, WORLD_SEED * 97)

	area = SkiArea.new(heightfield)
	var ax: Callable = func(v: float, du: float) -> Vector2:
		return heightfield.from_v1_uv(0.5 + du, v)   # repère de la carte v1, transposé
	area.add_lift(Lift.create(heightfield, Lift.Kind.TBAR, ax.call(0.80, -0.07), ax.call(0.66, -0.07)))
	area.add_lift(Lift.create(heightfield, Lift.Kind.CHAIR, ax.call(0.80, 0.02), ax.call(0.36, 0.02)))
	for pts_v1: Array[Vector2] in [GREEN, RED, BLACK]:
		var pts: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in pts_v1:
			pts.append(heightfield.from_v1(q))   # tracés de la carte v1, transposés
		var p: Piste = Piste.create(heightfield, pts)
		print("piste %s : %d" % [Piste.difficulty_name(p.difficulty), area.add_piste(p)])
		forest.clear_corridor(p.path, Piste.WIDTH * 0.5 + 4.0)
		var pv: PisteView = PisteView.new()
		add_child(pv)
		pv.build(heightfield, p)
		pv.commit()
	for l: Lift in area.lifts:
		var lv: LiftView = LiftView.new()
		lv.heightfield = heightfield
		add_child(lv)
		lv.build(l)
		lv.commit()
		lift_views.append(lv)

	var attr: String = OS.get_environment("SKIERS_ATTR")
	var totals: Dictionary = {"beds": 200, "parking": 300, "ticket_capacity": 1000, "food_capacity": 400,
		"rental_capacity": 200, "school_capacity": 0, "attractiveness": float(attr) if attr != "" else 250.0,
		"upkeep_per_day": 300}
	sim = ResortSim.new()
	sim.setup(area, func() -> Dictionary: return totals, 11)
	sim.money_gained.connect(func(_a: int, _p: Vector3, _k: String) -> void: _gains += 1)
	var hour: String = OS.get_environment("SKIERS_HOUR")
	var until: float = (float(hour) if hour != "" else 11.0) * 60.0
	var t0: int = Time.get_ticks_usec()
	var steps: int = 0
	while sim.clock.minutes < until:
		sim.step(0.5)
		steps += 1
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("simulation : %.1f s de jeu en %.0f ms (%.3f ms par seconde de simulation)" % [steps * 0.5, ms, ms / maxf(steps * 0.5, 0.01)])
	print("stats : ", JSON.stringify(sim.stats()))
	print("bilan provisoire : ", JSON.stringify(sim.current_report()))
	atmosphere.set_hour(sim.clock.hour())

	skier_view = SkierView.new()
	add_child(skier_view)
	skier_view.setup(sim)
	print("triangles par skieur : descente %d, marche %d, lointain %d" % [SkierView.mesh_triangles("ski"),
		SkierView.mesh_triangles("walk"), SkierView.mesh_triangles("far")])

	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 0.5
	camera.far = 9000.0
	add_child(camera)
	camera.current = true
	_apply_view(_view_arg())


func _view_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	return args[3] if args.size() > 3 else "piste"


func _look(target: Vector3, pitch: float, yaw: float, dist: float) -> void:
	var p: float = deg_to_rad(pitch)
	var dir: Vector3 = Vector3(0.0, sin(p), cos(p)).rotated(Vector3.UP, deg_to_rad(yaw))
	camera.global_position = target + dir * dist
	camera.look_at(target, Vector3.UP)


func _ground(xz: Vector2) -> Vector3:
	return Vector3(xz.x, heightfield.height_at(xz.x, xz.y), xz.y)


func _apply_view(view: String) -> void:
	var tbar: Lift = area.lifts[0]
	match view:
		"skier", "skier2":
			_frozen = true
			var n: int = 0
			for sk: ResortSkier in sim.skiers:
				if sk.state == ResortSkier.State.SKI:
					n += 1
					if n == (1 if view == "skier" else 4):
						var yaw: float = rad_to_deg(atan2(sk.dir.x, sk.dir.z)) + 130.0
						_look(sk.pos + Vector3(0.0, 1.2, 0.0), 22.0, yaw, 9.0)
						return
		"walker":
			_frozen = true
			for sk: ResortSkier in sim.skiers:
				if sk.state == ResortSkier.State.WALK:
					var yaw: float = rad_to_deg(atan2(sk.dir.x, sk.dir.z)) + 100.0
					_look(sk.pos + Vector3(0.0, 1.2, 0.0), 15.0, yaw, 7.0)
					return
		"queue_close":
			_frozen = true
			var d: Vector2 = Vector2(tbar.top.x - tbar.bottom.x, tbar.top.z - tbar.bottom.z).normalized()
			var off: Vector2 = Vector2(-d.y, d.x) * 0.5 + d
			_look(sim.queue_slot(tbar, 8), 28.0, rad_to_deg(atan2(off.x, off.y)), 22.0)
		"queue":
			_look(sim.queue_slot(tbar, 6), 30.0, -150.0, 30.0)
		"queue_top":
			_look(tbar.bottom, 65.0, 180.0, 70.0)
		"walk":
			_look(sim.village_point() + Vector3(60.0, 0.0, -60.0), 30.0, 10.0, 160.0)
		"close":
			_look(_ground(Vector2(880, 1100)), 24.0, 20.0, 70.0)
		"station":
			_look(_ground(Vector2(900, 1250)), 34.0, 10.0, 560.0)
		"far":
			_look(_ground(Vector2(960, 1000)), 22.0, 12.0, 1500.0)
		_:
			_look(_ground(Vector2(890, 1150)), 30.0, 15.0, 190.0)


func _process(delta: float) -> void:
	if not _frozen:
		sim.step(delta)
	_frame += 1
	if _frame == 8:
		_stats_all = _visible_stats()
		skier_view.visible = false
	elif _frame == 11:
		var without: Vector2i = _visible_stats()
		skier_view.visible = true
		print("rendu visible : %d triangles, %d appels | skieurs : %d triangles, %d appels (%d affichés : %d skis, %d à pied, %d lointains ; estimation %d triangles)" % [
			_stats_all.x, _stats_all.y, _stats_all.x - without.x, _stats_all.y - without.y,
			skier_view.visible_count(), skier_view.near_count, skier_view.walk_count, skier_view.far_count,
			skier_view.triangle_count()])


func _visible_stats() -> Vector2i:
	var vp: RID = get_viewport().get_viewport_rid()
	var prims: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var calls: int = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return Vector2i(prims, calls)
