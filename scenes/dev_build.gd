extends Node3D
## Scène de démonstration de l'étape 2 : la scène principale (relief, décor, caméra, HUD) + l'outil de
## construction des pistes et remontées (BuildController + BuildBar). Argent de départ : 60 000.
## Arguments utilisateur (après --), en plus de ceux de tools/capture.gd :
##   phone      → fenêtre 844×390 (iPhone paysage) ; notch → zones sûres simulées de l'iPhone
##   piste      → outil Pistes, piste valide en cours, départ aimanté sur un téléski déjà construit
##   piste_bad  → outil Pistes, tracé qui remonte (aperçu rouge + message)
##   lift       → outil Remontées, télésiège en cours (valide)
##   lift_bad   → outil Remontées, téléski trop raide / trop long (invalide)
##   poor       → peu d'argent (bouton Construire désactivé, message « Pas assez d'argent »)
##   built      → construit la piste en cours (message de succès)
##   tapcheck   → vérifie la chaîne tap écran → point (souris simulée) et qu'un tap sur la barre est ignoré
## Exemple : xvfb-run -a -s "-screen 0 1600x900x24" godot --script res://tools/capture.gd -- out/build_piste.png 40 res://scenes/dev_build.tscn piste

const WORLD_SEED: int = 7
const START_MONEY: int = 60000

var heightfield: Heightfield
var rig: CameraRig
var atmosphere: Atmosphere
var hud: Hud
var ski_area: SkiArea
var build: BuildController
var build_bar: BuildBar


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var win: Window = get_window()
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if args.has("phone"):
		win.size = Vector2i(844, 390)
	_build_world()

	# --- Ce que main.gd devra ajouter (voir le rapport) ---
	ski_area = SkiArea.new(heightfield)
	build_bar = BuildBar.new()
	add_child(build_bar)
	build = BuildController.new()
	add_child(build)
	build.setup(heightfield, ski_area, rig, self, build_bar)
	build.money_changed.connect(hud.set_money)
	hud.tool_selected.connect(build.select_tool)
	hud.speed_selected.connect(func(i: int) -> void: build.time_scale = float(i))
	build.exit_requested.connect(_deselect_hud_tool)
	build.money = START_MONEY
	# -------------------------------------------------------

	if args.has("notch"):
		hud.simulated_safe_insets = Vector4(47.0, 0.0, 47.0, 21.0)
		build_bar.simulated_safe_insets = hud.simulated_safe_insets
	_scenario(args)


func _build_world() -> void:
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
	var clear: Array[Rect2] = [village_area.grow(10.0), heightfield.ski_area_rect()]
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, clear)
	var rocks: RockField = RockField.new()
	add_child(rocks)
	rocks.build(heightfield, WORLD_SEED * 53, 240, clear, forest.edge_points)
	var village: VillageView = VillageView.new()
	add_child(village)
	village.build(heightfield, village_area, WORLD_SEED * 97)
	atmosphere.window_glow_changed.connect(village.set_window_glow)

	var s: float = heightfield.world_size()
	rig = CameraRig.new()
	add_child(rig)
	rig.set_height_sampler(heightfield.height_at)
	rig.max_distance = 1900.0
	rig.pitch_far_deg = 20.0
	rig.pitch_near_deg = 26.0
	var dom: Rect2 = heightfield.ski_domain_rect()
	rig.bounds_min = Vector3(dom.position.x + 80.0, -100.0, dom.position.y + 60.0)
	rig.bounds_max = Vector3(dom.end.x - 80.0, 1400.0, minf(heightfield.village_rect().end.y + 60.0, s * 0.97))
	atmosphere.attach_snowfall(rig.camera)
	hud = Hud.new()
	add_child(hud)
	hud.set_stars(0)
	var h: String = OS.get_environment("ALTITUDE_HOUR")
	atmosphere.set_hour(float(h) if h != "" else 15.2)
	village.set_window_glow(atmosphere.window_glow)
	hud.set_clock(1, int(atmosphere.hour * 60.0))
	_frame(0.62, 980.0)


## Cadre la caméra sur l'axe de la combe à la fraction v de la carte.
func _frame(v: float, dist: float, yaw: float = 8.0) -> void:
	var p: Vector2 = axis(v)
	rig.yaw_deg = yaw
	rig.focus_on(Vector3(p.x, heightfield.height_at(p.x, p.y), p.y), dist, 0.0)


## Point sur l'axe de l'ancienne combe (repère de la carte v1 : v = 0 au fond, 1 devant), transposé sur
## la carte actuelle (Heightfield.from_v1_uv), décalé latéralement de `side` mètres.
func axis(v: float, side: float = 0.0) -> Vector2:
	return heightfield.from_v1_uv(0.5, v) + Vector2(side, 0.0)


func _press_tool(index: int) -> void:
	hud._tool_buttons[index].button_pressed = true


func _deselect_hud_tool() -> void:
	# En attendant une API Hud.clear_tool() (demandée à l'orchestrateur).
	for b: HudButton in hud._tool_buttons:
		b.set_pressed_no_signal(false)
		b.queue_redraw()


func _scenario(args: PackedStringArray) -> void:
	if args.has("poor"):
		build.money = 3000
	if args.has("piste") or args.has("piste_bad") or args.has("built"):
		# Un téléski existe déjà : le départ de la piste s'accroche à sa gare d'arrivée.
		var tbar: Lift = Lift.create(heightfield, Lift.Kind.TBAR, axis(0.80, -90.0), axis(0.64, -90.0))
		_press_tool(1)
		build.set_lift_kind(Lift.Kind.TBAR)
		build.tap_ground(Vector2(tbar.bottom.x, tbar.bottom.z))
		build.tap_ground(Vector2(tbar.top.x, tbar.top.z))
		build.confirm()
		_press_tool(0)
		if args.has("piste_bad"):
			build.tap_ground(axis(0.75, 60.0))
			build.tap_ground(axis(0.66, 80.0))
		else:
			build.tap_ground(axis(0.64, -70.0))   # à ~20 m de la gare : aimanté
			build.tap_ground(axis(0.70, 30.0))
			build.tap_ground(axis(0.75, 60.0))
			build.tap_ground(axis(0.79, 10.0))
		_frame(0.70, 760.0, 6.0)
		if args.has("built"):
			build.confirm()
	elif args.has("lift"):
		_press_tool(1)
		build.set_lift_kind(Lift.Kind.CHAIR)
		build.tap_ground(axis(0.80, 70.0))
		build.tap_ground(axis(0.42, 70.0))
		_frame(0.62, 1050.0, 6.0)
	elif args.has("lift_bad"):
		_press_tool(1)
		build.set_lift_kind(Lift.Kind.TBAR)
		build.tap_ground(axis(0.80, 70.0))
		build.tap_ground(axis(0.30, 70.0))
		_frame(0.58, 1150.0, 6.0)
	elif args.has("pistes"):
		_press_tool(0)
	if args.has("tapcheck"):
		_tap_check.call_deferred()


## Vérification de bout en bout : clic simulé sur la carte → point ajouté ; clic sur la barre → rien.
func _tap_check() -> void:
	_press_tool(0)
	await get_tree().create_timer(0.5).timeout
	var vp: Viewport = get_viewport()
	var center: Vector2 = vp.get_visible_rect().size * Vector2(0.45, 0.45)
	_click(center)
	await get_tree().create_timer(0.1).timeout
	var early: int = build.waypoints.size()
	await get_tree().create_timer(0.4).timeout
	print("tapcheck carte : %d point(s) après 0,1 s, %d après 0,5 s" % [early, build.waypoints.size()])
	# Double clic : zoom, pas de point.
	_click(center + Vector2(200.0, 0.0))
	await get_tree().create_timer(0.08).timeout
	_click(center + Vector2(200.0, 0.0), true)
	await get_tree().create_timer(0.5).timeout
	print("tapcheck double clic : %d point(s) (attendu 1)" % build.waypoints.size())
	# Clic sur la barre (bouton Annuler) : la carte ne reçoit rien, le brouillon est effacé.
	var btn: Button = build_bar._cancel_button
	var pos: Vector2 = btn.get_global_transform() * (btn.size * 0.5)
	_click(pos)
	await get_tree().create_timer(0.5).timeout
	print("tapcheck barre : %d point(s) (attendu 0, Annuler a vidé le tracé)" % build.waypoints.size())


func _click(pos: Vector2, double: bool = false) -> void:
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	down.double_click = double
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(down)
	var up: InputEventMouseButton = down.duplicate() as InputEventMouseButton
	up.pressed = false
	up.double_click = false
	up.button_mask = 0
	Input.parse_input_event(up)
