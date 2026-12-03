extends Node3D
## Scène principale (étape 3) : montagne, décor, village du joueur, domaine skiable, vie de la station
## (ResortSim : horloge, économie, skieurs), caméra tactile, interface portrait.
## Pour les captures : ALTITUDE_HOUR avance la simulation jusqu'à cette heure du jour 1 (ex. 12.5),
## ALTITUDE_VIEW = "near" | "village" | "far".
##
## Argent : ResortSim.economy est l'unique compteur. BuildController débite et rembourse via l'économie,
## le HUD l'affiche (compteur animé), les recettes font monter des « +30 » dorés (FloatingText).
## Temps : sim.step(delta × vitesse du HUD), vitesse 0 = pause. La nuit est courte (GameClock) : le ciel
## reste au crépuscule (fenêtres allumées), puis un court fondu « Jour N » ramène le matin.
##
## Points de branchement pour la progression (objectifs, tutoriel, bilan de journée) : voir
## _setup_progression() ; tout ce qu'il faut est exposé en variables (sim, village, build, hud…).

const WORLD_SEED: int = 7
const START_MONEY: int = 40000
const UI_REFRESH: float = 0.25          ## étoiles, visiteurs, remplissage des remontées : 4 fois/s

var heightfield: Heightfield
var rig: CameraRig
var atmosphere: Atmosphere
var hud: Hud
var decor: VillageView                  ## décor discret autour de la zone constructible
var village: Village                    ## village du joueur (simulation)
var village_view: PlayerVillageView
var ski_area: SkiArea
var sim: ResortSim
var skier_view: SkierView
var build: BuildController
var build_bar: BuildBar
var sheet: BuildingSheet
var floating: FloatingText
var forest: ForestView
var rocks: RockField
## Vitesse du jeu choisie au HUD (0 = pause, 1..3).
var speed: int = 1

var _ui_timer: float = 0.0
var _fade: ColorRect
var _fade_label: Label
var _fade_t: float = -1.0               ## temps écoulé depuis le début du jour (fondu de sortie), -1 = aucun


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
	village = Village.new(heightfield)
	var zone: Rect2 = village.buildable_rect()
	var clear: Array[Rect2] = [zone.grow(6.0), heightfield.ski_area_rect()]
	forest = ForestView.new()
	add_child(forest)
	forest.build(heightfield, WORLD_SEED * 31, 3000, clear)
	rocks = RockField.new()
	add_child(rocks)
	rocks.build(heightfield, WORLD_SEED * 53, 240, clear, forest.edge_points)
	loading.set_progress(0.85, "Construction du village…")
	await _next_frame()
	decor = VillageView.new()
	decor.reserved_rect = zone
	add_child(decor)
	decor.build(heightfield, heightfield.village_rect(), WORLD_SEED * 97)
	atmosphere.window_glow_changed.connect(decor.set_window_glow)
	village.add_starter_layout()
	village_view = PlayerVillageView.new()
	village_view.name = "PlayerVillage"
	add_child(village_view)
	village_view.setup(heightfield, village)
	atmosphere.window_glow_changed.connect(village_view.set_window_glow)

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
	_apply_start_view(heightfield.village_rect())
	atmosphere.attach_snowfall(rig.camera)

	hud = Hud.new()
	add_child(hud)
	_setup_resort()
	_setup_building()
	_setup_night_fade()
	_setup_progression()

	var h: String = OS.get_environment("ALTITUDE_HOUR")
	if h != "":
		fast_forward_to(float(h))
	_sync_atmosphere()
	decor.set_window_glow(atmosphere.window_glow)
	village_view.set_window_glow(atmosphere.window_glow)
	_refresh_ui()
	move_child(loading, -1)
	loading.finish()


## Vie de la station : simulation, skieurs, argent (étape 3).
func _setup_resort() -> void:
	ski_area = SkiArea.new(heightfield)
	sim = ResortSim.new()
	sim.setup(ski_area, village.totals, WORLD_SEED)
	sim.economy.set_money(START_MONEY)
	skier_view = SkierView.new()
	skier_view.name = "Skiers"
	add_child(skier_view)
	skier_view.setup(sim)
	floating = FloatingText.new()
	add_child(floating)
	floating.camera = rig.camera
	sim.money_gained.connect(floating.add_gain)
	hud.set_money(sim.economy.money)
	sim.money_changed.connect(hud.set_money_animated)


## Outils de construction : pistes, remontées, village, démolition.
func _setup_building() -> void:
	build_bar = BuildBar.new()
	add_child(build_bar)
	sheet = BuildingSheet.new()
	add_child(sheet)
	build = BuildController.new()
	add_child(build)
	build.setup(heightfield, ski_area, rig, self, build_bar)
	build.set_economy(sim.economy)
	build.setup_village(village, village_view)
	build.set_sheet(sheet)
	hud.tool_selected.connect(build.select_tool)
	hud.tool_selected.connect(_on_tool_for_camera)
	build.sheet_opened.connect(_on_sheet_for_camera)
	build.exit_requested.connect(hud.clear_tool)
	hud.speed_selected.connect(set_speed)
	build.window_glow = atmosphere.window_glow
	atmosphere.window_glow_changed.connect(func(t: float) -> void: build.window_glow = t)
	build.built.connect(_on_built)


## Outil Village : la caméra se rapproche du village et le cadre au-dessus des cartes et de la barre.
func _on_tool_for_camera(tool_id: String) -> void:
	if tool_id != BuildController.TOOL_VILLAGE or rig.distance < 300.0:
		return
	var c: Vector2 = village.buildable_rect().get_center()
	# Cible un peu en aval du centre : le village remonte dans la moitié haute de l'écran.
	var p: Vector2 = c + Vector2(0.0, 45.0)
	rig.focus_on(Vector3(p.x, heightfield.height_at(p.x, p.y), p.y), 260.0, 0.8)


## Fiche d'un bâtiment : le bâtiment remonte au-dessus de la fiche (cadrage doux, sans zoom si déjà proche).
func _on_sheet_for_camera(id: int) -> void:
	var b: Building = village.get_building(id)
	if b == null:
		return
	var d: float = minf(rig.distance, 300.0)
	var p: Vector2 = b.xz + Vector2(0.0, d * 0.22)
	rig.focus_on(Vector3(p.x, heightfield.height_at(p.x, p.y), p.y), d, 0.6)


## Branchement de la progression (objectifs, tutoriel, bilan de journée) : fait par l'agent
## « progression ». Ce qui est disponible ici :
## - sim.day_ended(report)   : bilan de la journée (Economy.current_report) → ui/day_report.gd ;
## - sim.day_started(day), sim.lifts_opened(day), sim.money_gained(amount, pos, kind) ;
## - build.built(id)         : piste ou remontée construite (id du SkiArea) ;
## - build.building_built(id), build.building_upgraded(id, level) : bâtiments (ids du Village) ;
## - build.demolished(kind, id, refund) ; build.state_changed (outil, brouillon) ;
## - hud.objectives_pressed, hud.set_objective_hint(text) ; set_speed(0) pour mettre en pause pendant
##   un panneau ; village.totals(), sim.stats(), sim.stars(), sim.visitors_today().
func _setup_progression() -> void:
	pass


## Vitesse du jeu (0 = pause, 1..3) : simulation et animations des remontées.
func set_speed(i: int) -> void:
	speed = clampi(i, 0, 3)
	build.time_scale = float(speed)
	hud.set_speed(speed)


## Avance la simulation (sans rendu) jusqu'à l'heure `hour` du jour en cours (captures, tests).
func fast_forward_to(hour: float) -> void:
	var guard: int = 0
	while sim.clock.hour() < hour and not sim.clock.is_night() and guard < 20000:
		sim.step(0.5)
		guard += 1


func _process(delta: float) -> void:
	if sim == null or hud == null:
		return
	sim.step(delta * float(speed))
	_sync_atmosphere()
	_update_fade(delta)
	hud.set_clock(sim.clock.day, sim.clock.minute_of_day())
	_ui_timer -= delta
	if _ui_timer <= 0.0:
		_ui_timer = UI_REFRESH
		_refresh_ui()


func _refresh_ui() -> void:
	hud.set_stars(sim.stars())
	hud.set_visitors(sim.present())
	hud.set_clock(sim.clock.day, sim.clock.minute_of_day())
	_update_lift_riders()


## Les agrès affichent autant de skieurs que la simulation en fait monter (remplissage 0..1).
func _update_lift_riders() -> void:
	var riders: Dictionary = {}
	for sk: ResortSkier in sim.skiers:
		if sk.state == ResortSkier.State.RIDE and not sk.ride_down:
			riders[sk.lift_id] = float(riders.get(sk.lift_id, 0.0)) + sk.weight
	for l: Lift in ski_area.lifts:
		var v: LiftView = build.view_for(l.id) as LiftView
		if v == null:
			continue
		var places: int = v.up_line_places()
		v.occupancy = clampf(float(riders.get(l.id, 0.0)) / float(maxi(places, 1)), 0.0, 1.0)


## Heure affichée par le ciel : celle de l'horloge le jour ; la nuit, le crépuscule s'installe
## (fenêtres allumées) puis reste jusqu'au fondu du matin.
func visual_hour() -> float:
	var c: GameClock = sim.clock
	if not c.is_night():
		return c.hour()
	var p: float = night_progress()
	return lerpf(GameClock.DAY_END / 60.0, 18.5, smoothstep(0.0, 0.4, p))


## Avancement de la nuit (0 à la fin de journée, 1 au matin suivant).
func night_progress() -> float:
	var c: GameClock = sim.clock
	if not c.is_night():
		return 0.0
	var span: float = 1440.0 + GameClock.DAY_START - GameClock.DAY_END
	return clampf((c.minutes - GameClock.DAY_END) / span, 0.0, 1.0)


func _sync_atmosphere() -> void:
	var vh: float = visual_hour()
	if not is_equal_approx(vh, atmosphere.hour):
		atmosphere.set_hour(vh)


func _setup_night_fade() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 8   # sous le HUD (10) : l'heure et l'argent restent lisibles
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.07, 0.10, 0.18, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	_fade_label = Label.new()
	_fade_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_label.add_theme_font_override("font", AltitudeTheme.base_font())
	_fade_label.add_theme_font_size_override("font_size", 56)
	_fade_label.add_theme_color_override("font_color", AltitudeTheme.BRASS_LIGHT)
	_fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fade_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_label.modulate.a = 0.0
	layer.add_child(_fade_label)
	sim.day_started.connect(func(_d: int) -> void: _fade_t = 0.0)


## Fondu de fin de nuit : le ciel s'assombrit, « Jour N » s'affiche, puis le matin apparaît.
func _update_fade(delta: float) -> void:
	var a: float = 0.0
	var p: float = night_progress()
	if p > 0.75:
		a = smoothstep(0.75, 1.0, p)
	if _fade_t >= 0.0:
		_fade_t += delta
		a = 1.0 - smoothstep(0.25, 1.0, _fade_t)
		if _fade_t > 1.0:
			_fade_t = -1.0
	_fade.color.a = a * 0.92
	_fade_label.text = "Jour %d" % (sim.clock.day + (1 if sim.clock.is_night() else 0))
	_fade_label.modulate.a = a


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
