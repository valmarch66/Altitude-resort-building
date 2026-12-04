extends Node3D
## Scène de mise au point de la progression guidée (portrait) : relief + village de départ + HUD, et au
## choix le tutoriel, le panneau d'objectifs, le bandeau de récompense ou le bilan du soir.
## Mode = 4e argument positionnel de tools/capture.gd :
##   tutorial (bulle d'accueil) | tutorial-tool (flèche vers « Remontées ») | tutorial-world (point du monde)
##   objectives | toast | report | report-loss
## Exemple :
##   xvfb-run -a -s "-screen 0 1600x1800x24" godot --path . --script res://tools/capture.gd -- \
##     out/objectives.png 40 res://scenes/dev_progression.tscn objectives --portrait
## Imprime « LAYOUT <mode> {…} » (rectangles en pt) pour vérifier qu'aucun panneau ne déborde.

const WORLD_SEED: int = 7

var heightfield: Heightfield
var rig: CameraRig
var hud: Hud
var progression: Progression
var objectives: ObjectivesPanel
var toast: RewardToast
var report: DayReport
var tutorial: Tutorial
var village: Village
var _mode: String = "objectives"
var _frames: int = 0


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var pos: Array[String] = []
	for a: String in args:
		if not a.begins_with("--"):
			pos.append(a)
	_mode = pos[3] if pos.size() > 3 else "objectives"
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	heightfield = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, WORLD_SEED)
	var atmosphere: Atmosphere = Atmosphere.new()
	add_child(atmosphere)
	var terrain: TerrainView = TerrainView.new()
	add_child(terrain)
	terrain.build(heightfield)
	village = Village.new(heightfield)
	var zone: Rect2 = village.buildable_rect()
	var forest: ForestView = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, [zone.grow(6.0), heightfield.ski_area_rect()])
	village.add_starter_layout()
	var vview: PlayerVillageView = PlayerVillageView.new()
	add_child(vview)
	vview.setup(heightfield, village)
	var s: float = heightfield.world_size()
	rig = CameraRig.new()
	add_child(rig)
	rig.set_height_sampler(heightfield.height_at)
	var dom: Rect2 = heightfield.ski_domain_rect()
	rig.bounds_min = Vector3(dom.position.x + 80.0, -100.0, dom.position.y + 60.0)
	rig.bounds_max = Vector3(dom.end.x - 80.0, 1400.0, minf(heightfield.village_rect().end.y + 60.0, s * 0.97))
	rig.yaw_deg = 14.0
	var vc: Vector2 = heightfield.village_rect().get_center()
	rig.focus_on(Vector3(vc.x, 0.0, vc.y - 120.0), 520.0, 0.0)
	atmosphere.set_hour(11.0)

	hud = Hud.new()
	add_child(hud)
	hud.set_money(14000)
	hud.set_clock(1, 8 * 60 + 40)
	hud.set_visitors(32)

	progression = Progression.new()
	var state: Dictionary = {
		"lifts_by_kind": {"tbar": 1, "chair": 0}, "linked_by_color": {"green": 0},
		"buildings_by_type": {"tickets": 1, "parking": 1, "hotel": 2}, "visitors_today": 32,
		"stars": 0, "lifts_open": false,
	}
	if _mode.begins_with("tutorial"):
		state["lifts_by_kind"] = {"tbar": 0}
	progression.evaluate(state)
	hud.set_stars(progression.tier())
	hud.set_objective_hint(progression.hint_text())

	objectives = ObjectivesPanel.new()
	objectives.bind(progression)
	add_child(objectives)
	hud.objectives_pressed.connect(objectives.toggle)
	toast = RewardToast.new()
	add_child(toast)
	progression.objective_completed.connect(toast.show_objective)
	progression.unlocked.connect(toast.show_unlock)
	progression.tier_completed.connect(toast.show_tier)
	report = DayReport.new()
	add_child(report)
	report.ticket_price_requested.connect(func(p: int) -> void: print("prix demandé ", p))
	tutorial = Tutorial.new()
	tutorial.save_path = ""
	add_child(tutorial)
	tutorial.set_target_provider(_target)
	_start.call_deferred()


func _start() -> void:
	match _mode:
		"objectives":
			objectives.open()
		"toast":
			toast.hold_time = 30.0
			toast.show_objective(ObjectiveCatalog.find("first_tbar"), 3000)
		"report", "report-loss":
			var r: Dictionary = {
				"day": 3, "visitors": 312,
				"revenue": {"tickets": 9360, "rental": 1215, "food": 2400, "lodging": 1500}, "revenue_total": 14475,
				"expenses": {"lifts": 700, "pistes": 300, "village": 420}, "expenses_total": 1420,
				"profit": 13055, "satisfaction": 64, "stars": 3,
				"complaints": ["Files d'attente trop longues au Téléski des Marmottes (14 min)",
					"Pas de magasin de location de skis", "Aucune piste verte pour les débutants"],
				"money": 41200, "ticket_price": 35,
			}
			if _mode == "report-loss":
				r["visitors"] = 46
				r["revenue"] = {"tickets": 1380, "rental": 0, "food": 0, "lodging": 540}
				r["revenue_total"] = 1920
				r["expenses"] = {"lifts": 900, "pistes": 300, "village": 1010}
				r["expenses_total"] = 2210
				r["profit"] = -290
				r["satisfaction"] = 31
				r["stars"] = 2
				r["complaints"] = ["Pas de restaurant", "Forfait trop cher (prix conseillé : 30 €)"]
			report.show_report(r, {"suggested_price": 35 if _mode == "report" else 30})
		"tutorial":
			tutorial.start()
		"tutorial-tool":
			tutorial.start()
			tutorial.notify("next")
		"tutorial-world":
			tutorial.start()
			tutorial.notify("tool_selected:lifts")


## Cibles du tutoriel : boutons du HUD (rectangles) et points du monde (projection caméra).
func _target(id: String) -> Variant:
	var rects: Dictionary = hud.panel_rects()
	match id:
		"tool:lifts", "tool:pistes":
			if not rects.has("tools"):
				return null
			# Approximation pour la scène de dev : 5 boutons égaux dans la barre d'outils.
			var r: Rect2 = rects["tools"]
			var w: float = r.size.x / 5.0
			var i: int = 1 if id == "tool:lifts" else 0
			return Rect2(r.position.x + w * i, r.position.y, w, r.size.y)
		"hud:speed":
			return rects.get("speed", null)
		"hud:objectives":
			return rects.get("objectives", null)
		"world:lift_spot", "world:lift_top":
			var c: Vector2 = heightfield.village_rect().get_center() + (Vector2(0, -90) if id == "world:lift_spot" else Vector2(0, -420))
			var p: Vector3 = Vector3(c.x, heightfield.height_at(c.x, c.y), c.y)
			if rig.camera.is_position_behind(p):
				return null
			return rig.camera.unproject_position(p)
	return null


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == 30:
		var out: Dictionary = {}
		for pair: Array in [["sheet_objectives", objectives], ["sheet_report", report]]:
			var sh: ProgressionSheet = pair[1]
			if sh.is_open():
				out[pair[0]] = [sh._sheet.position, sh._sheet.size, sh.root.size, sh._content.get_combined_minimum_size()]
		if toast.is_showing():
			out["toast"] = [toast._panel.position, toast._panel.size]
		if tutorial.is_running():
			out["bubble"] = [tutorial._bubble.position, tutorial._bubble.size]
		print("LAYOUT ", _mode, " ", out)
