extends Node3D
## Scène de test « caméra + interface » : relief, caméra tactile, HUD, panneau de performance visible.
## Arguments utilisateur (après --) reconnus en plus de ceux de tools/capture.gd :
##   phone   → fenêtre 844×390 (iPhone paysage, en points), étirement « expand »
##   notch   → simule les zones sûres de l'iPhone (47 pt à gauche/droite, 21 pt en bas)
##   near / far → position de caméra proche (vue rasante) ou lointaine (plongeante)
##   noperf  → panneau de performance masqué
##   tool    → un outil de construction sélectionné (vérifie l'état « sélectionné »)
## Exemple : xvfb-run -a -s "-screen 0 1600x900x24" godot --script res://tools/capture.gd -- out/ui_phone.png 30 res://scenes/dev_ui.tscn phone notch

const WORLD_SEED: int = 7

var heightfield: Heightfield
var rig: CameraRig
var hud: Hud


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var win: Window = get_window()
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if args.has("phone"):
		win.size = Vector2i(844, 390)
	heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, WORLD_SEED)
	# Décor partagé (lecture seule) : même ambiance que la scène principale.
	var atmosphere: Atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31)
	var s: float = heightfield.world_size()
	rig = CameraRig.new()
	add_child(rig)
	rig.set_height_sampler(heightfield.height_at)
	var dom: Rect2 = heightfield.ski_domain_rect()
	rig.bounds_min = Vector3(dom.position.x + 80.0, -100.0, dom.position.y + 60.0)
	rig.bounds_max = Vector3(dom.end.x - 80.0, 1400.0, minf(heightfield.village_rect().end.y + 60.0, s * 0.97))
	rig.yaw_deg = 14.0
	var fz: Vector2 = heightfield.suggest_zone(Piste.Difficulty.GREEN)
	var focus: Vector3 = Vector3(fz.x, 0.0, fz.y)
	var dist: float = 560.0
	if args.has("near"):
		var vc: Vector2 = heightfield.village_rect().get_center()
		focus = Vector3(vc.x, 0.0, vc.y)
		dist = 300.0
	elif args.has("far"):
		dist = 1100.0
	rig.focus_on(focus, dist, 0.0)
	atmosphere.attach_snowfall(rig.camera)
	atmosphere.set_hour(16.4)
	hud = Hud.new()
	if args.has("notch"):
		hud.simulated_safe_insets = Vector4(47.0, 0.0, 47.0, 21.0)
	add_child(hud)
	hud.set_money(12500)
	hud.set_clock(3, 9 * 60 + 40)
	hud.set_stars(2)
	hud.set_speed(1)
	if not args.has("noperf"):
		hud.perf_overlay.visible = true
	if args.has("tool"):
		hud._tool_buttons[0].button_pressed = true
	hud.speed_selected.connect(func(i: int) -> void: print("vitesse ", i))
	hud.tool_selected.connect(func(id: String) -> void: print("outil ", id))

