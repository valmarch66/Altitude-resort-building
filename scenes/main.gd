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
## Progression (sim/progression) : objectifs par paliers (étoiles de la station = paliers terminés), tutoriel du premier lancement,
## bilan du soir (pause automatique à 17 h 30), bandeau de récompense, déblocages (télésiège, école,
## niveaux de bâtiment, prix du forfait). Voir _setup_progression() et progression_state().
## ALTITUDE_TUTORIAL=force relance le tutoriel même s'il a déjà été terminé (captures).
##
## Sauvegarde automatique (SaveGame, user://save.json) : chargée au démarrage si elle existe (les vues se
## recréent par les signaux du domaine et du village ; la forêt est dégagée sur les tracés), écrite à
## chaque fin de journée, après chaque construction / amélioration / démolition / prix (regroupées sur
## SAVE_DEBOUNCE s) et quand l'application passe en arrière-plan ou se ferme. new_game() efface tout.
## ALTITUDE_SAVE=off : ni chargement ni écriture (captures et contrôle qualité reproductibles).

const WORLD_SEED: int = 7
const START_MONEY: int = 40000
const UI_REFRESH: float = 0.25          ## étoiles, visiteurs, remplissage des remontées : 4 fois/s
const PROGRESSION_REFRESH: float = 0.5  ## évaluation des objectifs : 2 fois/s
const COLORS: Array[String] = ["green", "blue", "red", "black"]   ## index = Piste.Difficulty
const SAVE_DEBOUNCE: float = 1.5        ## constructions en rafale : une seule écriture

var heightfield: Heightfield
var site_id: String = SiteCatalog.ORIGIN  ## site de la partie (SiteCatalog) ; ALTITUDE_SITE pour tester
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
var domain: Domain                   ## secteurs achetables (sim/world/domain.gd)
var domain_overlay: DomainOverlay
var build_bar: BuildBar
var sheet: BuildingSheet
var hotel_panel: HotelPanel             ## étape 8 : Hébergement et Marketing
var city_panel: CityPanel               ## étape 12 : panneau Ville
var districts: DistrictOverlay          ## étape 12 : calque des quartiers et indications de la ville
var occupancy: OccupancyOverlay         ## étape 8 : pastilles d'occupation au-dessus des hébergements
var floating: FloatingText
var forest: ForestView
var rocks: RockField
var progression: Progression
var objectives: ObjectivesPanel
var day_report: DayReport
var toast: RewardToast
var event_banner: EventBanner
var tutorial: Tutorial
var tips: FeatureTips                     ## lot V : astuces à la première rencontre
var quality: QualitySettings              ## qualité d'image (Auto / Haute / Économie), adaptative
var game_audio: GameAudio                 ## ambiance sonore et sons d'interface (ui/game_audio.gd)
## Vitesse du jeu choisie au HUD (0 = pause, 1..3).
var speed: int = 1
## Journées terminées (bilans reçus) et prix déjà modifié : pour les objectifs.
var days_completed: int = 0
var ticket_price_changed: bool = false

var _prog_timer: float = 0.0
var _speed_before_report: int = 1
var _last_report: Dictionary = {}

## Fichier de sauvegarde ("" = pas de sauvegarde, voir ALTITUDE_SAVE).
var save_path: String = SaveGame.PATH
## Vrai quand la partie en cours vient d'une sauvegarde chargée au démarrage.
var loaded_from_save: bool = false
var _save_timer: float = -1.0           ## < 0 : aucune écriture en attente
var _pending_save: Dictionary = {}      ## sauvegarde lue au démarrage, appliquée en deux temps
var _restarting: bool = false
var _web_hidden_cb: JavaScriptObject     ## rappel JS gardé en vie (sinon libéré)
var _autosave: SaveGame.Autosave = SaveGame.Autosave.new()

var _ui_timer: float = 0.0
var _fade: ColorRect
var _fade_label: Label
var _migration_notice: String = ""      ## message de migration de sauvegarde à afficher une fois
var _fade_t: float = -1.0               ## temps écoulé depuis le début du jour (fondu de sortie), -1 = aucun
## Lot J : modes de jeu (GameSession). Scénario en cours (null en carrière et au bac à sable).
var mode_run: ScenarioRun
var mode_panel: ModePanel               ## feuille du scénario / bac à sable (null en carrière)
var title_screen: TitleScreen           ## écran d'accueil (null une fois fermé)
var group: ResortGroup                  ## étape 10 : groupe de stations (user://group.json)
var group_map: GroupMap                 ## carte du massif ouverte (null sinon)
var _title_time: float = 0.0
var _title_pitch: float = 44.0


func _ready() -> void:
	# Génération en plusieurs temps : l'écran de chargement s'affiche et avance entre chaque étape.
	var loading: LoadingScreen = LoadingScreen.new()
	add_child(loading)
	loading.set_progress(0.05, "Sculpture de la montagne…")
	await _next_frame()
	_choose_site()
	heightfield = GameSession.make_heightfield(WORLD_SEED)
	site_id = heightfield.site_id   # lot O : forêt, neige et rendu du site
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
	var clear: Array[Rect2] = [zone.grow(6.0)]
	clear.append_array(heightfield.open_rects())
	clear.append_array(village.roads.clear_rects())   # route d'accès et rues : sans arbres ni rochers
	forest = ForestView.new()
	add_child(forest)
	var site_forest: Dictionary = SiteCatalog.forest(site_id)
	forest.treeline = float(site_forest["treeline"]) * heightfield.scale()
	forest.build(heightfield, WORLD_SEED * 31, int(5000 * float(site_forest["density"])), clear)  # carte 2,25 × plus grande : forêt plus étendue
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
	# Plaine de la vallée : haies, prés, granges, ruisseau gelé, hameaux lointains (décor, hors zones de jeu).
	var valley: ValleyDecor = ValleyDecor.new()
	valley.name = "ValleyDecor"
	add_child(valley)
	var valley_keep: Array[Rect2] = [zone.grow(12.0)]
	valley_keep.append_array(heightfield.open_rects())
	# Étape 9 : décor urbain (congères, mobilier, guirlandes, fontaine, chapelle), hors zone constructible.
	var town_decor: TownDecor = TownDecor.new()
	town_decor.name = "TownDecor"
	add_child(town_decor)
	town_decor.build(heightfield, village.roads, zone)
	if town_decor.chapel_xz != Vector2.INF:
		var cp: Vector3 = Vector3(town_decor.chapel_xz.x, 0.0, town_decor.chapel_xz.y)
		var spot: PackedVector3Array = PackedVector3Array([cp, cp + Vector3(0.1, 0.0, 0.1)])
		forest.clear_corridor(spot, 22.0 * heightfield.scale())
		rocks.clear_corridor(spot, 22.0 * heightfield.scale())
		valley_keep.append(Rect2(town_decor.chapel_xz, Vector2.ZERO).grow(24.0 * heightfield.scale()))
	valley.build(heightfield, valley_keep, village.roads.distance_to_road, backdrop.mesh, WORLD_SEED * 113)
	atmosphere.window_glow_changed.connect(valley.set_window_glow)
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
	# Ensemble : tout le domaine (≈ 1 900 × 2 100 m) tient à l'écran au plus loin.
	rig.max_distance = 2900.0
	# Portrait : vue plongeante au loin (la combe se lit de bas en haut), un peu plus basse au plus près.
	# Le relief peut encore relever l'angle (CameraRig.view_is_clear) : jamais de facettes au premier plan.
	rig.pitch_far_deg = 24.0
	rig.pitch_near_deg = 14.0
	# Cible de caméra : le domaine skiable (trois secteurs) et le village, sans aller voir les bords.
	var dom: Rect2 = heightfield.ski_domain_rect()
	rig.bounds_min = Vector3(dom.position.x + 80.0, -100.0, dom.position.y + 60.0)
	# Étape 5 : jusqu'au bas de la carte (rond-point, parkings, route d'accès) et de quoi cadrer le village
	# au-dessus des cartes de construction en portrait.
	rig.bounds_max = Vector3(dom.end.x - 80.0, 1400.0, s - 8.0)
	_apply_start_view(heightfield.village_rect())
	atmosphere.attach_snowfall(rig.camera)

	quality = QualitySettings.new()
	add_child(quality)
	game_audio = GameAudio.new()
	game_audio.name = "GameAudio"
	add_child(game_audio)
	hud = Hud.new()
	add_child(hud)
	hud.quality = quality
	_setup_resort()
	_setup_building()
	_setup_domain()
	_setup_night_fade()
	# Lot J : chaque mode a son emplacement ; la carrière reste dans SaveGame.PATH (GameSession).
	# ALTITUDE_MODE=scenario:<id> | sandbox (captures, QA) : démarre directement dans ce mode.
	var env_mode: String = OS.get_environment("ALTITUDE_MODE")
	if env_mode != "" and GameSession.show_title:
		GameSession.show_title = false
		GameSession.mode = GameSession.SANDBOX if env_mode == "sandbox" else GameSession.SCENARIO
		GameSession.scenario_id = env_mode.trim_prefix("scenario:")
	if OS.get_environment("ALTITUDE_TITLE_PAGE") != "":
		GameSession.title_page = OS.get_environment("ALTITUDE_TITLE_PAGE")
	save_path = GameSession.current_save_path()
	if OS.get_environment("ALTITUDE_SAVE") == "off":
		save_path = ""
	_load_world_from_save()
	_apply_mode_start()
	_setup_progression()
	_setup_events()
	_setup_audio()
	_setup_hotel()
	_setup_city()
	_setup_gameplay()
	_setup_chains()
	if _migration_notice != "":
		# Sauvegarde d'une version précédente migrée (SaveGame.upgrade) : message unique au chargement.
		toast.show_message("MISE À JOUR", _migration_notice)
		save_now.call_deferred()
	_setup_web_save_hooks()

	var h: String = OS.get_environment("ALTITUDE_HOUR")
	if h != "":
		fast_forward_to(float(h))
	_sync_atmosphere()
	decor.set_window_glow(atmosphere.window_glow)
	village_view.set_window_glow(atmosphere.window_glow)
	_refresh_ui()
	_setup_title()
	move_child(loading, -1)
	loading.finish()


## Vie de la station : simulation, skieurs, argent (étape 3).
func _setup_resort() -> void:
	ski_area = SkiArea.new(heightfield)
	sim = ResortSim.new()
	sim.setup(ski_area, village.totals, WORLD_SEED)
	if site_id != SiteCatalog.ORIGIN:
		sim.snow.apply_site(site_id)
	sim.economy.set_money(START_MONEY)
	skier_view = SkierView.new()
	skier_view.name = "Skiers"
	add_child(skier_view)
	skier_view.setup(sim)
	var queue_view: QueueView = QueueView.new()   # étape 11 : chicanes et pastilles d'attente des gares
	queue_view.name = "LiftQueues"
	add_child(queue_view)
	queue_view.setup(sim)
	village_view.attach_traffic(sim)   # voitures : arrivées le matin, départs le soir
	transport_view = TransportView.new()   # étape 15 : gare de vallée, trains, navettes
	transport_view.name = "Transport"
	add_child(transport_view)
	transport_view.setup(heightfield, village, sim)
	atmosphere.window_glow_changed.connect(transport_view.set_window_glow)
	floating = FloatingText.new()
	add_child(floating)
	floating.camera = rig.camera
	sim.money_gained.connect(floating.add_gain)
	hud.set_money(sim.economy.money)
	sim.money_changed.connect(hud.set_money_animated)


## Ambiance sonore : sources lues à chaque image et sons des moments forts (ajout isolé, agent premium).
func _setup_audio() -> void:
	game_audio.camera = rig.camera
	game_audio.view_distance_source = func() -> float: return rig.camera.global_position.distance_to(rig.target)
	game_audio.visitors_source = func() -> int: return sim.present()
	game_audio.lifts_source = func() -> Array: return ski_area.lifts
	game_audio.lifts_running_source = func() -> bool: return sim.clock.is_open() and speed > 0
	build.built.connect(func(_id: int) -> void: game_audio.play("build"))
	build.building_built.connect(func(_id: int) -> void: game_audio.play("build"))
	build.building_upgraded.connect(func(_id: int, _l: int) -> void: game_audio.play("coins"))
	build.lift_upgraded.connect(func(_id: int, _t: String, _l: int) -> void: game_audio.play("coins"))
	progression.objective_completed.connect(func(_o: Dictionary, _r: int) -> void: game_audio.play("objective"))
	domain.sector_opened.connect(func(_s: int) -> void: game_audio.play("purchase"))
	sim.day_ended.connect(func(_r: Dictionary) -> void: game_audio.play("coins"))


## Étape 8 (lot hôtel, ajout isolé) : occupation par hébergement, pastilles, panneaux Hébergement et Marketing.
func _setup_hotel() -> void:
	sim.set_village(village)
	occupancy = OccupancyOverlay.new()
	occupancy.name = "Occupancy"
	occupancy.village = village
	occupancy.heightfield = heightfield
	occupancy.source = sim.lodging_overview
	add_child(occupancy)
	hotel_panel = HotelPanel.new()
	hotel_panel.sim = sim
	add_child(hotel_panel)
	hotel_panel.changed.connect(func() -> void:
		occupancy.refresh()
		request_save())
	hud.visitors_pressed.connect(func() -> void: hotel_panel.open_tab(HotelPanel.TAB_LODGING))
	hud.stats_provider = _hud_stats   # lot V : statistiques avancées derrière un toucher sur l'argent
	day_report.hotel_panel_requested.connect(func(t: String) -> void: hotel_panel.open_tab(t))
	sheet.lodging_line = func(id: int) -> String:
		for r: Dictionary in sim.lodging_overview()["rows"]:
			if int(r["id"]) == id:
				var stars: String = (" · %d étoile%s" % [int(r["stars"]), "s" if int(r["stars"]) > 1 else ""]) if int(r["stars"]) > 0 else ""
				return "Occupé à %d %% (%d/%d lits) · nuit %d%s%s" % [int(r["rate"]), int(r["occupied"]), int(r["beds"]),
					int(r["price"]), stars, "" if bool(r.get("known", false)) else " · prévision"]
		return ""
	sheet.manage_lodging_pressed.connect(func(id: int) -> void: hotel_panel.open_tab(HotelPanel.TAB_LODGING, id))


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
	# Tracé automatique étalé sur les images (web mono-thread : pas de gel de plusieurs secondes).
	build.route_budget_ms = 30.0
	build.setup_village(village, village_view)
	build.set_sheet(sheet)
	# Fiche des remontées et améliorations (étape 8, lot H).
	var lift_sheet: LiftSheet = LiftSheet.new()
	add_child(lift_sheet)
	build.set_lift_sheet(lift_sheet)
	lift_sheet.access_road_pressed.connect(func(lid: int) -> void:   # étape 15 : route + parking au pied
		if sim.transport_action("road:%d" % lid):
			toast.show_message("ACCÈS", "Route et parking construits : les voitures montent jusqu'au pied.")
			request_save())
	build.wait_provider = func(lid: int) -> float: return sim.queue_wait_minutes(lid)
	build.ops_provider = func(lid: int) -> Dictionary: return sim.lift_ops_info(lid)   # étape 11 : file, vent, confort
	build.tool_requested.connect(hud.press_tool)
	hud.tool_selected.connect(build.select_tool)
	hud.tool_selected.connect(_on_tool_for_camera)
	build.sheet_opened.connect(_on_sheet_for_camera)
	build.exit_requested.connect(hud.clear_tool)
	hud.speed_selected.connect(set_speed)
	build.window_glow = atmosphere.window_glow
	atmosphere.window_glow_changed.connect(func(t: float) -> void: build.window_glow = t)
	build.built.connect(_on_built)


## Outil Village : la caméra se rapproche du village et le cadre au-dessus des cartes et de la barre.
## Pistes / Remontées depuis la vue d'ensemble : la caméra descend au niveau « station ».
func _on_tool_for_camera(tool_id: String) -> void:
	if (tool_id == BuildController.TOOL_LIFTS or tool_id == BuildController.TOOL_PISTES) and rig.distance > 1100.0:
		# Vue d'ensemble trop lointaine pour tracer au doigt : on descend au niveau « station ».
		var zc: Rect2 = village.buildable_rect()
		var q: Vector2 = Vector2(zc.get_center().x, zc.position.y - 260.0)
		rig.focus_on(Vector3(q.x, heightfield.height_at(q.x, q.y), q.y), 820.0, 0.8)
		return
	if tool_id != BuildController.TOOL_VILLAGE:
		return
	# Les cartes et la barre se placent d'abord (une ou deux images) : on cadre ensuite le village et ses
	# quartiers colorés dans la zone libre entre le HUD du haut et le haut des panneaux.
	await get_tree().process_frame
	await get_tree().process_frame
	if build.tool != BuildController.TOOL_VILLAGE:
		return
	var vh: float = get_viewport().get_visible_rect().size.y
	var top: float = hud.top_reserved_px()
	var bottom: float = vh - hud.bottom_reserved_px()
	for key: String in ["picker", "bar"]:
		var r: Rect2 = build_bar.panel_rects().get(key, Rect2())
		if r.size.y > 0.0 and r.position.y > top:
			bottom = minf(bottom, r.position.y)
	var z: Rect2 = VillageZones.rect_of(heightfield, VillageZones.ALL[0])
	for zone: String in VillageZones.ALL:
		z = z.merge(VillageZones.rect_of(heightfield, zone))
	# Zone libre basse (téléphone en portrait) : un peu plus loin pour voir tous les quartiers.
	var free_frac: float = clampf((bottom - top) / vh, 0.2, 1.0)
	var dist: float = clampf(maxf(z.size.x, z.size.y) * 0.62 / maxf(free_frac, 0.35), 330.0, 620.0)
	if rig.distance < 300.0:
		dist = maxf(rig.distance, 220.0)
	_frame_point(z.get_center(), dist, 0.42, top, bottom)


## Fiche d'un bâtiment : le bâtiment remonte au-dessus de la fiche (cadrage doux, sans zoom si déjà proche).
func _on_sheet_for_camera(id: int) -> void:
	var b: Building = village.get_building(id)
	if b == null:
		return
	var d: float = minf(rig.distance, 300.0)
	var p: Vector2 = b.xz + Vector2(0.0, d * 0.22)
	rig.focus_on(Vector3(p.x, heightfield.height_at(p.x, p.y), p.y), d, 0.6)


## Événements et météo (étape 5) : décor du jour J, neige, bandeau, choix au bilan du soir.
func _setup_events() -> void:
	var ev_view: EventView = EventView.new()
	ev_view.name = "Events"
	add_child(ev_view)
	ev_view.setup(sim, atmosphere)
	_setup_life_views()
	event_banner = EventBanner.new()
	add_child(event_banner)
	event_banner.setup(sim, hud)
	day_report.event_accept_requested.connect(func() -> void:
		day_report.set_event_choice("accepted" if sim.accept_event() else "no_money")
		request_save())
	day_report.event_decline_requested.connect(func() -> void:
		sim.decline_event()
		day_report.set_event_choice("declined")
		request_save())
	# Étape 6 : personnel et damage de nuit réglés depuis le bilan ; canons à neige (outil Pistes).
	day_report.staff_change_requested.connect(func(what: String, value: int) -> void:
		sim.set_staff(what, value)
		day_report.set_staff_info(sim.staff_info())
		request_save())
	build.snow_provider = sim
	build.cannons_installed.connect(func(_id: int) -> void:
		_refresh_snow_views()
		request_save())
	if build.overlay != null:
		build.overlay.closed_of = sim.is_piste_closed
	sim.day_ended.connect(func(_r: Dictionary) -> void: _refresh_snow_views())
	build.built.connect(func(_id: int) -> void: _refresh_snow_views.call_deferred())
	_refresh_snow_views()


## Progression : objectifs, récompenses, déblocages, bilan du soir, tutoriel.
func _setup_progression() -> void:
	progression = Progression.new()
	if not _pending_save.is_empty():
		# Avant toute évaluation : les objectifs déjà remplis ne sont ni revalidés ni re-payés.
		progression.load_dict(_pending_save.get("progression", {}))
		_pending_save = {}
	objectives = ObjectivesPanel.new()
	objectives.quality = quality
	objectives.audio = game_audio
	objectives.career = GameSession.is_career()   # lot V : « Réinitialiser la carrière » (double confirmation)
	add_child(objectives)
	day_report = DayReport.new()
	add_child(day_report)
	toast = RewardToast.new()
	add_child(toast)
	tutorial = Tutorial.new()
	add_child(tutorial)
	objectives.bind(progression)
	progression.objective_completed.connect(_on_objective_completed)
	progression.unlocked.connect(func(f: String) -> void:
		toast.show_unlock(f)
		build.refresh())
	progression.tier_completed.connect(func(t: int) -> void: toast.show_tier(t))
	build.lock_reason = lock_reason
	build.goal_provider = func(d: int, linked: bool) -> Dictionary: return progression.piste_feedback(d, linked)
	hud.objectives_pressed.connect(func() -> void:
		if mode_panel != null:
			mode_panel.toggle()
			return
		objectives.toggle()
		tutorial.notify("objectives_opened"))
	hud.layout_changed.connect(func() -> void: toast.set_top_px(hud.top_reserved_px()))
	toast.set_top_px.call_deferred(hud.top_reserved_px())
	sim.day_ended.connect(_on_day_ended)
	day_report.next_day_pressed.connect(_on_next_day)
	day_report.ticket_price_requested.connect(func(p: int) -> void:
		sim.set_ticket_price(p)
		ticket_price_changed = true
		evaluate_progression()
		request_save())
	day_report.new_game_requested.connect(new_game)
	objectives.new_game_requested.connect(new_game)
	objectives.reset_career_requested.connect(reset_career)
	objectives.menu_requested.connect(go_to_menu.bind("home"))
	objectives.group_requested.connect(func() -> void:
		objectives.close()
		open_group_map())
	# Évaluation immédiate après chaque construction, amélioration ou démolition.
	build.built.connect(func(_id: int) -> void: evaluate_progression())
	build.building_built.connect(func(_id: int) -> void: evaluate_progression())
	build.building_upgraded.connect(func(_id: int, _l: int) -> void: evaluate_progression())
	build.demolished.connect(func(_k: String, _id: int, _r: int) -> void: evaluate_progression())
	# Sauvegarde (regroupée) après chaque changement du domaine ou du village.
	build.built.connect(func(_id: int) -> void: request_save())
	build.building_built.connect(func(_id: int) -> void: request_save())
	build.building_upgraded.connect(func(_id: int, _l: int) -> void: request_save())
	build.demolished.connect(func(_k: String, _id: int, _r: int) -> void: request_save())
	# Amélioration de remontée (vitesse, capacité) : argent dépensé, écrite tout de suite.
	build.lift_upgraded.connect(func(_id: int, _t: String, _l: int) -> void: save_now())
	# Tutoriel : événements et cibles.
	hud.tool_selected.connect(func(id: String) -> void: tutorial.notify("tool_selected:" + id))
	hud.speed_selected.connect(func(i: int) -> void: tutorial.notify("speed:%d" % i))
	build.built.connect(func(id: int) -> void:
		if ski_area.get_lift(id) != null:
			tutorial.notify("built:lift")
		else:
			var bp: Piste = ski_area.get_piste(id)
			tutorial.notify("built:piste" if bp == null or not ski_area.lifts_serving(bp).is_empty() else "built:piste_unlinked"))
	build.exit_requested.connect(func() -> void: tutorial.notify("tool_selected:"))
	tutorial.set_facts(not ski_area.lifts.is_empty(), not sim.linked_pistes().is_empty())  # partie rechargée
	tutorial.set_target_provider(tutorial_target)
	tutorial.set_zone_provider(tutorial_zone)
	# Le bandeau de récompense se range sous la bulle du tutoriel et sous le bandeau d'événement du jour.
	toast.set_avoid_provider(func() -> Rect2:
		var r: Rect2 = tutorial.bubble_rect_px() if tutorial.is_running() and tutorial.visible else Rect2()
		var e: Rect2 = event_banner.rect_px() if event_banner != null else Rect2()
		if e.size.y <= 0.0:
			return r
		return e if r.size.y <= 0.0 else r.merge(e))
	tutorial.step_changed.connect(_on_tutorial_step)
	# Pendant le tutoriel, la pastille d'objectif est masquée (la bulle dit la même chose) ; elle revient après.
	tutorial.finished.connect(func(_skipped: bool) -> void:
		toast.set_held(false, "tutorial")
		evaluate_progression())
	if GameSession.is_career():
		# Carrière rechargée qui a déjà une remontée et une piste reliée (tutoriel quitté avant « Compris »,
		# tutorial.cfg perdu, partie importée) : pas de « on commence par une remontée ».
		var veteran: bool = loaded_from_save and not sim.linked_pistes().is_empty()
		if not veteran or OS.get_environment("ALTITUDE_TUTORIAL") == "force":
			tutorial.start(OS.get_environment("ALTITUDE_TUTORIAL") == "force")
	else:
		# Scénario / bac à sable : tout est débloqué d'emblée, pas de tutoriel ni d'objectifs de carrière.
		tutorial.save_path = ""
		progression.unlock_all()
		build.refresh()
		_setup_mode_panel()
	_setup_tips()
	evaluate_progression()


## Raison du verrou d'une fonctionnalité ("" si débloquée) : « débloqué par l'objectif « … » ».
func lock_reason(feature: String) -> String:
	if progression == null or progression.is_unlocked(feature):
		return ""
	for o: Dictionary in ObjectiveCatalog.CHAIN:
		# Jamais un objectif déjà rempli (son déblocage serait déjà levé).
		if (o["unlocks"] as Array).has(feature) and not progression.is_done(String(o["id"])):
			return "débloqué par l'objectif « %s »" % String(o["title"])
	return "pas encore débloqué"


## État de la station pour Progression.evaluate (voir l'en-tête de sim/progression/progression.gd).
func progression_state() -> Dictionary:
	var lifts: Dictionary = {"tbar": 0, "chair": 0, "carpet": 0, "gondola": 0, "cable_car": 0}
	for l: Lift in ski_area.lifts:
		var k: String = Lift.kind_key(l.kind)
		lifts[k] = int(lifts.get(k, 0)) + 1
	var by_color: Dictionary = {"green": 0, "blue": 0, "red": 0, "black": 0}
	for p: Piste in ski_area.pistes:
		var c: String = COLORS[clampi(p.difficulty, 0, 3)]
		by_color[c] = int(by_color[c]) + 1
	var linked: Dictionary = {"green": 0, "blue": 0, "red": 0, "black": 0}
	var linked_list: Array[Piste] = sim.linked_pistes()
	for p2: Piste in linked_list:
		var c2: String = COLORS[clampi(p2.difficulty, 0, 3)]
		linked[c2] = int(linked[c2]) + 1
	var types: Dictionary = {}
	var max_level: int = 0
	for b: Building in village.buildings:
		types[b.type_id] = int(types.get(b.type_id, 0)) + 1
		max_level = maxi(max_level, b.level)
	var st: Dictionary = {
		"lifts_by_kind": lifts, "pistes_by_color": by_color, "linked_by_color": linked,
		"linked_pistes": linked_list.size(), "buildings_by_type": types, "max_building_level": max_level,
		"visitors_today": sim.visitors_today(), "money": sim.economy.money, "satisfaction": sim.satisfaction(),
		"day": sim.clock.day, "days_completed": days_completed,
		"ticket_price_changed": ticket_price_changed,
		"welcomed": tutorial == null or not tutorial.is_running() or tutorial.current_step() > 0,
		"lifts_open": sim.clock.phase == GameClock.Phase.OPEN and not ski_area.lifts.is_empty(),
		"sectors_owned": domain.owned_count() if domain != null else 0,
		"pistes_length_m": _linked_length(linked_list),
		"zones_by_kind": _zones_by_kind(),
	}
	if not _last_report.is_empty():
		st["profit_last_day"] = int(_last_report.get("profit", 0))
		st["last_day_visitors"] = int(_last_report.get("visitors", 0))
		st["last_day_satisfaction"] = int(_last_report.get("satisfaction", 0))
	return st


## Zones spéciales posées (paliers 6 à 10) : {"snowpark": n, "stadium": n}.
func _zones_by_kind() -> Dictionary:
	var out: Dictionary = {"snowpark": 0, "stadium": 0}
	for z: Dictionary in ski_area.special_zones():
		var k: String = "snowpark" if int(z["kind"]) == SpecialZone.Kind.SNOWPARK else "stadium"
		out[k] = int(out[k]) + 1
	return out


## Longueur cumulée (m, échelle de conception) des pistes desservies.
func _linked_length(list: Array[Piste]) -> int:
	var m: float = 0.0
	for p: Piste in list:
		m += p.length
	return int(m / heightfield.scale())


# --- Domaine : secteurs à acheter (agent « domaine ») ---------------------------------------------

func _setup_domain() -> void:
	domain = Domain.new(heightfield)
	sim.domain = domain   # étape 6 : secteur du bas de chaque piste pour l'enneigement
	if OS.get_environment("ALTITUDE_DOMAIN") == "open":
		domain.open_all()   # outils de QA / démonstration : tout le domaine constructible
	build.domain = domain
	if build.overlay != null:
		# Gares du haut : « TS 2 · 2 310 m » (altitude affichée, Domain.display_altitude).
		build.overlay.altitude_of = func(p: Vector3) -> int: return Domain.display_altitude(heightfield, p.y)
	domain_overlay = DomainOverlay.new()
	add_child(domain_overlay)
	domain_overlay.stars_source = func() -> int: return progression.tier() if progression != null else 0
	domain_overlay.money_source = func() -> int: return sim.economy.money
	domain_overlay.setup(heightfield, domain, rig, build)
	domain_overlay.buy_requested.connect(buy_sector)


## Achat d'un secteur : étoiles et argent vérifiés, prix débité, secteur ouvert, sauvegarde.
func buy_sector(s: int) -> bool:
	var stars: int = progression.tier() if progression != null else 0
	var why: String = domain.buy_block_reason(s, stars, sim.economy.money)
	if why != "" or not sim.economy.spend(domain.price_of(s)):
		domain_overlay.open_confirm(s)
		return false
	domain.open_sector(s)
	domain_overlay.close_confirm()
	if toast != null:
		toast.show_message("DOMAINE AGRANDI", "%s est ouvert : trace-y pistes et remontées." % domain.name_of(s))
	build.refresh()
	evaluate_progression()
	request_save()
	return true


func evaluate_progression() -> void:
	if progression == null:
		return
	if not GameSession.is_career():
		_evaluate_mode()
		return
	progression.evaluate(progression_state())
	if tutorial != null and tutorial.is_running():
		hud.set_objective("", "")
	else:
		hud.set_objective(progression.hint_title(), progression.hint_text(), String(progression.current().get("id", "")))


## Récompense d'objectif : versée dans l'économie (un seul compteur), annoncée par le bandeau.
func _on_objective_completed(obj: Dictionary, reward: int) -> void:
	if reward > 0:
		sim.economy.set_money(sim.economy.money + reward)
	toast.show_objective(obj, reward)


## Étape 6 : pistes fermées faute de neige estompées, étiquettes « fermée ».
func _refresh_snow_views() -> void:
	for p: Piste in ski_area.pistes:
		var pv: PisteView = build.view_for(p.id) as PisteView
		if pv != null:
			pv.set_closed(sim.is_piste_closed(p.id))
	if build.overlay != null:
		build.overlay.rebuild()


## 17 h 30 : pause et bilan du soir ; « Journée suivante » relance le temps.
func _on_day_ended(report: Dictionary) -> void:
	days_completed += 1
	_last_report = report
	_speed_before_report = maxi(speed, 1)
	set_speed(0)
	build.select_tool("")
	hud.clear_tool()
	tutorial.visible = false   # la bulle ne recouvre pas le bilan ; elle revient au matin
	tutorial.notify("tool_selected:")
	toast.set_held(true)       # aucun bandeau par-dessus le bilan : la file attend sa fermeture
	objectives.close()
	# Objectifs d'abord (première journée, skieurs contents…) : le bilan montre les étoiles à jour.
	evaluate_progression()
	var chains_day: Dictionary = _settle_chains(report)
	_sync_transport()   # étape 15 : vols du lendemain (week-end, vacances)
	day_report.show_report(report, {"suggested_price": sim.suggested_ticket_price(),
		"price_enabled": progression.is_unlocked("ticket_price"), "stars": progression.tier(), "chains": chains_day})
	_mode_day_ended(report)
	if GameSession.is_career() and group != null:
		group.record_day(GameSession.site_id, int(report.get("revenue_total", 0)))
		group.record_profit(GameSession.site_id, int(report.get("profit", 0)))
	save_now()


func _on_next_day() -> void:
	tutorial.visible = true
	toast.set_held(false)
	set_speed(_speed_before_report)


## Cibles du tutoriel, en pixels du viewport (Rect2 d'un bouton, Vector2 d'un point du monde) ou null.
func tutorial_target(id: String) -> Variant:
	match id:
		"tool:lifts":
			return hud.tool_button_rect("lifts")
		"tool:pistes":
			return hud.tool_button_rect("pistes")
		"hud:speed":
			return hud.speed_rect()
		"hud:objectives":
			return hud.objectives_rect()
		"world:lift_spot":
			# Pied de pente juste au-dessus (en amont) du village.
			var z: Rect2 = village.buildable_rect()
			return _screen_point(Vector2(z.get_center().x, z.position.y - 25.0))
		"world:lift_top":
			if ski_area.lifts.is_empty():
				return null
			var l: Lift = ski_area.lifts[0]
			return _screen_point(Vector2(l.top.x, l.top.z))
	return null


## Zone libre pour la bulle du tutoriel (pixels du viewport) : sous le HUD du haut, au-dessus de la barre
## d'outils, de la barre de construction et de ses messages. Le bandeau de récompense, lui, se range
## sous la bulle (toast.set_avoid_provider) : la bulle ne saute jamais sous le doigt.
func tutorial_zone() -> Dictionary:
	var vh: float = get_viewport().get_visible_rect().size.y
	var top: float = hud.top_reserved_px()
	var bottom: float = vh - hud.bottom_reserved_px()
	for r: Rect2 in build_bar.panel_rects().values():
		if r.size.y > 0.0 and r.position.y > vh * 0.3:
			bottom = minf(bottom, r.position.y)
	return {"top": top, "bottom": bottom}


## Hauteur (pt) sous le haut de la zone libre où poser le sommet du téléski à l'étape 5 (bulle + marge).
const TUTO_BUBBLE_CLEAR_PT: float = 290.0   ## bulle de 5 lignes (~215 pt) + cercle de départ entier visible


## Étapes « monde » du tutoriel : la caméra cadre la zone d'action dans la partie basse de la zone libre
## (la bulle se cale en haut), avec le village et la pente au-dessus visibles, même en 375×667.
func _on_tutorial_step(_index: int, id: String) -> void:
	if _index >= 1:
		evaluate_progression.call_deferred()   # étape 14 : « Billetterie prête » après l'accueil
	# Étapes « monde » : le bandeau déjà vu s'efface et les suivants attendent, pour laisser à la bulle
	# et à la zone d'action tout l'espace (petits écrans).
	var world: bool = id == "place_lift" or id == "draw_piste"
	if world:
		toast.hurry()
	toast.set_held(world, "tutorial")
	var vh_pt: float = get_viewport().get_visible_rect().size.y / AltitudeTheme.units_per_pt(get_viewport())
	match id:
		"place_lift":
			var z: Rect2 = village.buildable_rect()
			# Petit écran (375×667) : un peu plus loin, pour voir la pente au-dessus du pied.
			_frame_point(Vector2(z.get_center().x, z.position.y - 25.0), 520.0 if vh_pt >= 780.0 else 640.0, 0.74)
		"draw_piste":
			if ski_area.lifts.is_empty():
				return
			var l: Lift = ski_area.lifts[0]
			var span: float = Vector2(l.top.x - l.bottom.x, l.top.z - l.bottom.z).length()
			# Le sommet du téléski juste sous la bulle (calée en haut de la zone libre), le pied et le
			# village en dessous : le tracé descend vers une zone dégagée.
			var upp: float = AltitudeTheme.units_per_pt(get_viewport())
			var vh: float = get_viewport().get_visible_rect().size.y
			var top: float = hud.top_reserved_px()
			var bottom: float = vh - hud.bottom_reserved_px() - 150.0 * upp
			var frac: float = clampf((TUTO_BUBBLE_CLEAR_PT * upp) / maxf(bottom - top, 1.0), 0.3, 0.68)
			_frame_point(Vector2(l.top.x, l.top.z), clampf(span * 2.2, 420.0, 1000.0), frac)


## Cadre la caméra pour que le point du sol xz apparaisse à la fraction `frac` de la zone libre du
## tutoriel (0 = haut, 1 = bas). Approximation sol plat, suffisante pour un cadrage.
## top/bottom (pixels du viewport) remplacent au besoin la zone libre du tutoriel.
func _frame_point(xz: Vector2, dist: float, frac: float, top: float = -1.0, bottom: float = -1.0) -> void:
	var vh: float = get_viewport().get_visible_rect().size.y
	if top < 0.0:
		top = hud.top_reserved_px()
	if bottom < 0.0:
		bottom = vh - hud.bottom_reserved_px() - 150.0 * AltitudeTheme.units_per_pt(get_viewport())
	var y: float = lerpf(top, maxf(top + 1.0, bottom), frac)
	var f: float = clampf((y - vh * 0.5) / (vh * 0.5), -0.9, 0.9)   # > 0 : sous le centre de l'écran
	var pitch: float = deg_to_rad(CameraRig.pitch_for_distance(dist, rig.min_distance, rig.max_distance,
			rig.pitch_near_deg, rig.pitch_far_deg))
	var a: float = pitch + atan(f * tan(deg_to_rad(rig.vertical_fov()) * 0.5))
	var x: float = dist * cos(pitch) - dist * sin(pitch) / tan(clampf(a, 0.05, PI * 0.5))
	var yaw: float = deg_to_rad(rig.yaw_deg)
	var t: Vector2 = xz - Vector2(sin(yaw), cos(yaw)) * x
	rig.focus_on(Vector3(t.x, heightfield.height_at(t.x, t.y), t.y), dist, 0.8)


func _screen_point(xz: Vector2) -> Variant:
	var w: Vector3 = Vector3(xz.x, heightfield.height_at(xz.x, xz.y), xz.y)
	if rig.camera.is_position_behind(w):
		return null
	var p: Vector2 = rig.camera.unproject_position(w)
	if not get_viewport().get_visible_rect().has_point(p):
		return null
	return p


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
	if title_screen != null:
		_update_title_camera(delta)
	sim.step(delta * float(speed))
	_sync_atmosphere()
	_update_fade(delta)
	hud.set_clock(sim.clock.display_day(), sim.clock.minute_of_day())
	_ui_timer -= delta
	if _ui_timer <= 0.0:
		_ui_timer = UI_REFRESH
		_refresh_ui()
	_prog_timer -= delta
	if _prog_timer <= 0.0:
		_prog_timer = PROGRESSION_REFRESH
		evaluate_progression()
	if _save_timer >= 0.0:
		_save_timer -= delta
		if _save_timer < 0.0:
			save_now()
	elif _autosave.tick(delta, (sim.clock.day * 1440 + int(sim.clock.minutes)) / 60):
		autosave()


func _refresh_ui() -> void:
	# Étoiles de la station = paliers d'objectifs terminés (pas la satisfaction).
	hud.set_stars(progression.tier() if progression != null else 0)
	hud.set_visitors(sim.present())
	hud.set_clock(sim.clock.display_day(), sim.clock.minute_of_day())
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
	if title_screen != null:
		return TITLE_HOUR   # écran d'accueil : lumière dorée de fin d'après-midi, quelle que soit l'heure de jeu
	var c: GameClock = sim.clock
	if not c.is_night():
		return c.hour()
	var p: float = night_progress()
	return lerpf(GameClock.DAY_END / 60.0, 18.5, smoothstep(0.0, 0.12, p))   # nuit tombée vers 19 h 15 (étape 9)


## Avancement de la nuit (0 à la fin de journée, 1 au matin suivant).
func night_progress() -> float:
	var c: GameClock = sim.clock
	if not c.is_night():
		return 0.0
	var span: float = 1440.0 + GameClock.DAY_START - GameClock.DAY_END
	return clampf((c.minutes - GameClock.DAY_END) / span, 0.0, 1.0)


func _sync_atmosphere() -> void:
	atmosphere.weather_muted = title_screen != null   # écran d'accueil : pas de météo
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
	_fade_label.text = SeasonCalendar.date_label(sim.clock.day + (1 if sim.clock.is_night() else 0))
	_fade_label.modulate.a = a


## Une piste ou une remontée construite dégage définitivement la forêt et les rochers sur son tracé.
func _on_built(id: int) -> void:
	var p: Piste = ski_area.get_piste(id)
	if p != null:
		forest.clear_corridor(p.path, p.max_half_width() + 4.0)
		rocks.clear_corridor(p.path, p.max_half_width() + 4.0)
		_plant_piste_edges([p.path])
		return
	var l: Lift = ski_area.get_lift(id)
	if l != null:
		# Couloir de la ligne (câbles aller et retour + pylônes).
		var line: PackedVector3Array = Piste.resample(heightfield,
				PackedVector2Array([Vector2(l.bottom.x, l.bottom.z), Vector2(l.top.x, l.top.z)]), 10.0)
		forest.clear_corridor(line, 9.0)
		rocks.clear_corridor(line, 9.0)


## Étape 10 : lisières de sapins serrés le long des pistes `paths` (jamais sur une piste, sous un câble,
## près d'une gare ni dans le village et ses rues).
func _plant_piste_edges(paths: Array[PackedVector3Array]) -> void:
	if forest == null or village == null:
		return
	var blockers: Array[PackedVector3Array] = []
	var blocker_halfs: Array[PackedFloat32Array] = []
	var halfs: Array[PackedFloat32Array] = []
	for path: PackedVector3Array in paths:
		halfs.append(PackedFloat32Array([Piste.WIDTH * 0.5]))
	for pp: Piste in ski_area.pistes:
		blockers.append(pp.path)
		blocker_halfs.append(pp.half_widths)
		var at: int = paths.find(pp.path)
		if at >= 0:
			halfs[at] = pp.half_widths   # étape 12 : lisière à la largeur locale (passages étroits)
	var lines: Array[PackedVector3Array] = []
	for l: Lift in ski_area.lifts:
		lines.append(PackedVector3Array([l.bottom, l.top]))
	var no_rects: Array[Rect2] = [village.buildable_rect().grow(12.0)]
	no_rects.append_array(village.roads.clear_rects())
	forest.plant_edges(heightfield, paths, 7.0, blockers, lines, no_rects, WORLD_SEED * 37, halfs, blocker_halfs)


## Laisse le moteur dessiner une image (affiche l'écran de chargement) avant l'étape suivante.
func _next_frame() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## Vue de départ (portrait) : distance caméra (m) et hauteur du village à l'écran (fraction, 0 = haut).
const START_DISTANCE: float = 900.0
const START_VILLAGE_Y: float = 0.70


func _apply_start_view(village_area: Rect2) -> void:
	var view: String = OS.get_environment("ALTITUDE_VIEW")
	var c: Vector2 = village_area.get_center()
	match view:
		"village":
			rig.target = Vector3(c.x, heightfield.height_at(c.x, c.y), c.y)
			rig.distance = 190.0
			rig.yaw_deg = 24.0
		"near":
			var p: Vector2 = heightfield.suggest_zone(Piste.Difficulty.BLUE)
			rig.target = Vector3(p.x, heightfield.height_at(p.x, p.y), p.y)
			rig.distance = 420.0
			rig.yaw_deg = 10.0
		_:
			# Portrait : vue rapprochée sur le bas de la combe. Le village se lit (bâtiments, pas des
			# épingles) dans le tiers bas, au-dessus de la barre d'outils ; la pente à équiper au-dessus.
			var env_d: String = OS.get_environment("ALTITUDE_START_DIST")
			var dist: float = float(env_d) if env_d != "" else START_DISTANCE
			rig.yaw_deg = 8.0
			var pitch: float = deg_to_rad(CameraRig.pitch_for_distance(dist, rig.min_distance, rig.max_distance,
					rig.pitch_near_deg, rig.pitch_far_deg))
			# Le centre du village à START_VILLAGE_Y de la hauteur de l'écran (sol supposé plat).
			var vfov: float = deg_to_rad(rig.vertical_fov())
			var f: float = (START_VILLAGE_Y - 0.5) * 2.0
			var a: float = pitch + atan(f * tan(vfov * 0.5))
			var x: float = dist * cos(pitch) - dist * sin(pitch) / tan(clampf(a, 0.05, PI * 0.5))
			var yaw: float = deg_to_rad(8.0)
			var t: Vector2 = c - Vector2(sin(yaw), cos(yaw)) * x
			rig.target = Vector3(t.x, heightfield.height_at(t.x, t.y), t.y)
			rig.distance = dist


# --- Sauvegarde -----------------------------------------------------------------------------------

## Mise en arrière-plan (mobile), perte du focus ou fermeture : on écrit tout de suite.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST, \
				NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			save_now()


## Web : l'onglet masqué gèle la boucle du moteur, et la fermeture n'envoie aucune notification.
## On écoute donc directement visibilitychange (masqué, le plus tôt) et pagehide dans la page : le rappel
## s'exécute pendant l'événement et SaveGame.write recopie aussi la partie dans localStorage (synchrone).
## En jeu, une sauvegarde périodique (autosave) limite de toute façon la perte à quelques heures de jeu.
func _setup_web_save_hooks() -> void:
	if not OS.has_feature("web") or save_path == "":
		return
	_web_hidden_cb = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var ev: JavaScriptObject = args[0] as JavaScriptObject if args.size() > 0 else null
		var doc: JavaScriptObject = JavaScriptBridge.get_interface("document")
		var closing: bool = ev != null and String(ev.type) == "pagehide"
		if closing or doc == null or String(doc.visibilityState) == "hidden":
			save_now())
	var document: JavaScriptObject = JavaScriptBridge.get_interface("document")
	var window: JavaScriptObject = JavaScriptBridge.get_interface("window")
	if document != null:
		document.addEventListener("visibilitychange", _web_hidden_cb)
	if window != null:
		window.addEventListener("pagehide", _web_hidden_cb)
	SaveGame.web_prepare()
	if not SaveGame.is_persistent():
		push_warning("Stockage du navigateur non persistant : la partie ne survivra pas à la fermeture.")


func _exit_tree() -> void:
	if _web_hidden_cb == null:
		return
	var document: JavaScriptObject = JavaScriptBridge.get_interface("document")
	var window: JavaScriptObject = JavaScriptBridge.get_interface("window")
	if document != null:
		document.removeEventListener("visibilitychange", _web_hidden_cb)
	if window != null:
		window.removeEventListener("pagehide", _web_hidden_cb)
	_web_hidden_cb = null


## Sauvegarde périodique (toutes les heures de jeu, au plus toutes les ~20 s) : seulement si l'état a
## changé depuis la dernière écriture. Renvoie true si une écriture a eu lieu.
func autosave() -> bool:
	if save_path == "" or sim == null or progression == null or _restarting or title_screen != null:
		return false
	var text: String = JSON.stringify(save_data(), "", false, true)
	if not _autosave.changed(text):
		return false
	return save_now()


## Programme une écriture dans SAVE_DEBOUNCE s (les demandes rapprochées n'en font qu'une).
func request_save() -> void:
	if save_path != "" and not _restarting:
		_save_timer = SAVE_DEBOUNCE


## État complet de la partie, compatible JSON (voir SaveGame pour l'enveloppe format / version).
func save_data() -> Dictionary:
	return SaveGame.capture(ski_area, village, sim, progression, {
		"days_completed": days_completed, "ticket_price_changed": ticket_price_changed,
		"last_report": _last_report.duplicate(true),
		"domain": domain.to_dict() if domain != null else {},
		"gameplay": gameplay.to_dict() if gameplay != null else gameplay_save.duplicate(true),
	}.merged(_mode_save_data()))


## Écrit la sauvegarde maintenant. Renvoie true si elle est écrite.
func save_now() -> bool:
	_save_timer = -1.0
	# Écran d'accueil ouvert : rien n'a été joué, on ne réécrit pas la partie (la carrière reste intacte).
	if save_path == "" or sim == null or progression == null or _restarting or title_screen != null:
		return false
	var data: Dictionary = save_data()
	_autosave.mark(JSON.stringify(data, "", false, true))
	var ok: bool = SaveGame.write(data, save_path)
	if ok and GameSession.is_career() and group != null:
		_note_group()
		GameSession.save_group(group)
	return ok


## Premier temps du chargement (avant la progression) : village, domaine, station. Les vues se recréent
## par les signaux (building_added, piste_added, lift_added → BuildController.built → forêt dégagée).
func _load_world_from_save() -> void:
	if save_path == "":
		return
	var d: Dictionary = SaveGame.read(save_path)
	if d.is_empty():
		return
	apply_world(d)
	_migration_notice = String(d.get("migration_notice", ""))
	d.erase("migration_notice")
	d.erase("migration_refund")
	_pending_save = d
	loaded_from_save = true


## Recharge le monde d'une sauvegarde (village, domaine, station, compteurs) dans la scène en place.
func apply_world(d: Dictionary) -> void:
	SaveGame.restore_world(d, ski_area, village, sim)
	var edge_paths: Array[PackedVector3Array] = []
	for pp: Piste in ski_area.pistes:
		edge_paths.append(pp.path)
	_plant_piste_edges(edge_paths)
	if domain != null:
		# Champ facultatif ; tout secteur qui contient déjà une construction est ouvert (ADR-005).
		var dd: Variant = d.get("domain", {})
		domain.load_dict(dd if dd is Dictionary else {}, ski_area)
		domain_overlay.refresh()
	days_completed = int(d.get("days_completed", 0))
	gameplay_save = d.get("gameplay", {}) as Dictionary if d.get("gameplay", {}) is Dictionary else {}   # étape 13
	ticket_price_changed = bool(d.get("ticket_price_changed", false))
	var lr: Variant = d.get("last_report", {})
	_last_report = (lr as Dictionary).duplicate(true) if lr is Dictionary else {}
	hud.set_money(sim.economy.money)
	hud.set_clock(sim.clock.display_day(), sim.clock.minute_of_day())


## Nouvelle partie : efface la sauvegarde (et l'état « tutoriel fini ») puis recrée la scène principale.
## Web : on attend qu'IndexedDB ait réellement enregistré l'effacement (sinon un rechargement
## immédiat ressuscite l'ancienne partie).
func new_game() -> void:
	if _restarting:
		return
	_restarting = true
	_save_timer = -1.0
	GameSession.show_title = false
	if save_path != "":
		SaveGame.erase(save_path)
	if GameSession.is_career() and tutorial != null and tutorial.save_path != "":
		if FileAccess.file_exists(tutorial.save_path):
			DirAccess.remove_absolute(tutorial.save_path)
		SaveGame.web_idb_delete(tutorial.save_path)
	if OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()
		var tree0: SceneTree = get_tree()
		var waited: float = 0.0
		# Deux images au moins (la synchro du moteur part à l'image suivante), puis fin des écritures directes.
		for i: int in 3:
			await tree0.process_frame
		while SaveGame.web_idb_pending() > 0 and waited < 3.0:
			await tree0.create_timer(0.05).timeout
			waited += 0.05
	_reload_scene()


## Lot V : astuces courtes, la première fois que le joueur croise une fonctionnalité.
func _setup_tips() -> void:
	tips = FeatureTips.new()
	if save_path == "":
		tips.save_path = ""
	tips.can_show = func() -> bool: return tutorial == null or not tutorial.is_running()
	tips.zone_provider = tutorial_zone
	add_child(tips)
	hud.tool_selected.connect(func(id: String) -> void:
		if id == "pistes":
			tips.show_once("piste_editor"))
	hud.city_pressed.connect(func() -> void: tips.show_once("city"))
	build.sheet_opened.connect(func(_id: int) -> void: tips.show_once("customize"))
	build.built.connect(func(_id: int) -> void:
		tips.show_once("undo_build")
		if ski_area.pistes.size() >= 2:
			tips.show_once("piste_edit_existing"))
	build.building_built.connect(func(id: int) -> void:
		tips.show_once("undo_build")
		var b: Building = village.get_building(id) if village != null else null
		if b != null and BuildingCatalog.is_hotel(b.type_id):
			tips.show_once("hotel_stars"))
	tutorial.finished.connect(func(_s: bool) -> void: tips.show_once("money_stats"))


## Lot V : carte « En bref » du HUD (toucher l'argent).
func _hud_stats() -> Array:
	var f: Callable = Hud.format_thousands
	var rows: Array = [["Recettes du jour", "+" + f.call(sim.economy.income_total())],
			["Visiteurs du jour", f.call(sim.visitors_today())],
			["Satisfaction", "%d %%" % sim.satisfaction()],
			["Pistes · remontées", "%d · %d" % [ski_area.pistes.size(), ski_area.lifts.size()]],
			["Bâtiments", str(village.buildings.size()) if village != null else "0"],
			["Forfait", "%s / jour" % f.call(sim.economy.ticket_price)]]
	var last: Dictionary = sim.economy.last_report
	if not last.is_empty():
		var p: int = int(last.get("profit", 0))
		rows.append(["Bilan d'hier", ("+" if p >= 0 else "−") + f.call(absi(p))])
	return rows


## Lot V : réinitialise toute la carrière (station d'origine, autres sites, groupe, tutoriel), après la
## double confirmation des réglages. Seul chemin qui efface la carrière.
func reset_career() -> void:
	if save_path != "":
		for sid: String in ResortGroup.ORDER:
			if sid != ResortGroup.ORIGIN:
				SaveGame.erase(GameSession.site_path(sid))
		SaveGame.erase(GameSession.group_path())
		save_path = GameSession.career_path()
	GameSession.mode = GameSession.CAREER
	GameSession.site_id = ResortGroup.ORIGIN
	new_game()


## Recrée la scène principale (nouveau mode, partie effacée…) ; GameSession dit quoi charger.
func _reload_scene() -> void:
	var tree: SceneTree = get_tree()
	var parent: Node = get_parent()
	var packed: PackedScene = load(scene_file_path) as PackedScene if scene_file_path != "" else null
	if tree == null or parent == null or packed == null:
		return
	var was_current: bool = tree.current_scene == self
	var fresh: Node = packed.instantiate()
	parent.remove_child(self)
	queue_free()
	parent.add_child(fresh)
	if was_current:
		tree.current_scene = fresh


# --- Lot J : écran d'accueil, scénarios, bac à sable (GameSession) -----------------------------------

## Situation de départ d'un scénario ou du bac à sable (partie neuve), ou reprise de son état sauvegardé.
func _apply_mode_start() -> void:
	if GameSession.is_career():
		return
	var sandbox: bool = GameSession.mode == GameSession.SANDBOX
	if loaded_from_save:
		var md: Variant = _pending_save.get("mode", {})
		var rd: Variant = (md as Dictionary).get("run", {}) if md is Dictionary else {}
		if not sandbox and rd is Dictionary and not (rd as Dictionary).is_empty():
			mode_run = ScenarioRun.from_dict(rd as Dictionary)
	if sandbox:
		domain.open_all()
		_top_up_sandbox()
	elif mode_run == null:
		var sp: Dictionary = ScenarioRun.spec_of(GameSession.scenario_id)
		if sp.is_empty():
			return
		mode_run = ScenarioRun.create(GameSession.scenario_id)
		if not loaded_from_save:
			sim.economy.set_money(int(sp["money"]))
			sim.clock.day = int(sp["start_day"])
			for s: Variant in sp.get("sectors", [0]):
				domain.open_sector(int(s))
			var snow: Array = sp.get("snow", []) as Array
			if snow.size() == 2:
				for i: int in sim.snow.low.size():
					sim.snow.low[i] = float(snow[0])
					sim.snow.high[i] = float(snow[1])
			sim.snow.fall_factor = float(sp.get("fall", 1.0))
			sim.snow.melt_factor = float(sp.get("melt", 1.0))
	domain_overlay.refresh()
	hud.set_money(sim.economy.money)
	hud.set_clock(sim.clock.display_day(), sim.clock.minute_of_day())


func _top_up_sandbox() -> void:
	if sim.economy.money < GameSession.SANDBOX_MONEY / 2:
		sim.economy.set_money(GameSession.SANDBOX_MONEY)


## Champs propres au mode, ajoutés à la sauvegarde du mode seulement (la carrière garde son format).
func _mode_save_data() -> Dictionary:
	if GameSession.is_career():
		return {}
	return {"mode": {"mode": GameSession.mode, "id": GameSession.scenario_id,
		"run": mode_run.to_dict() if mode_run != null else {}}}


## État vivant de la station pour les objectifs du scénario (voir ScenarioRun).
func _mode_facts() -> Dictionary:
	return {"day": sim.clock.day, "stadiums": int(_zones_by_kind()["stadium"]),
		"beds": int(sim.lodging_overview().get("beds", 0))}


func _setup_mode_panel() -> void:
	mode_panel = ModePanel.new()
	mode_panel.quality = quality
	mode_panel.audio = game_audio
	mode_panel.run = mode_run
	mode_panel.facts_provider = _mode_facts
	add_child(mode_panel)
	mode_panel.finish_requested.connect(func() -> void:
		if mode_run != null and mode_run.finish_now():
			_end_scenario())
	mode_panel.restart_requested.connect(new_game)   # efface l'emplacement du mode seulement
	mode_panel.menu_requested.connect(go_to_menu)


func _evaluate_mode() -> void:
	if mode_run == null:
		hud.set_objective("", "")
		return
	var left: int = mode_run.days_left(sim.clock.day)
	var when: String = "dernier jour" if left == 0 else ("J-%d" % left)
	hud.set_objective(mode_run.title(), "%s · %s" % [mode_run.goal_text(), when] if not mode_run.is_over()
		else "Scénario terminé", "scenario_" + mode_run.id)


func _mode_day_ended(report: Dictionary) -> void:
	if GameSession.mode == GameSession.SANDBOX:
		_top_up_sandbox()
		return
	if mode_run != null and mode_run.record_day(report, _mode_facts()):
		_end_scenario()


func _end_scenario() -> void:
	var record: bool = GameSession.record_medals(mode_run.id, mode_run.medals)
	day_report.hide_report()
	toast.set_held(false)
	set_speed(0)
	mode_panel.show_end(record)
	game_audio.play("purchase" if mode_run.status == "won" else "error")
	_evaluate_mode()
	save_now()


## Retour à l'écran d'accueil (partie en cours sauvegardée dans son propre emplacement).
func go_to_menu(page: String = "home") -> void:
	if _restarting:
		return
	save_now()
	_restarting = true
	GameSession.mode = GameSession.CAREER
	GameSession.show_title = true
	GameSession.title_page = page
	_reload_scene()


## Choix de l'écran d'accueil : scénario ou bac à sable (restart : efface d'abord SON emplacement).
func switch_mode(m: String, sid: String, restart: bool) -> void:
	if _restarting:
		return
	_restarting = true
	GameSession.mode = m
	GameSession.scenario_id = sid
	GameSession.show_title = false
	if m == GameSession.SCENARIO and not bool(GameSession.scenario_card(sid)["saved"]):
		restart = true   # partie terminée (ou absente) : on rejoue depuis le début
	if restart and GameSession.erase_mode_save(m, sid) and OS.has_feature("web"):
		var waited: float = 0.0
		for i: int in 3:
			await get_tree().process_frame
		while SaveGame.web_idb_pending() > 0 and waited < 3.0:
			await get_tree().create_timer(0.05).timeout
			waited += 0.05
	_reload_scene()


## Écran d'accueil au lancement du jeu (une fois), par-dessus la station du joueur.
## ALTITUDE_TITLE=off le saute, =on le force (captures, même avec ALTITUDE_SAVE=off).
func _setup_title() -> void:
	var env: String = OS.get_environment("ALTITUDE_TITLE")
	if env == "off" or not GameSession.is_career() or not GameSession.show_title:
		return
	if env != "on" and OS.get_environment("ALTITUDE_SAVE") == "off":
		return
	GameSession.show_title = false
	title_screen = TitleScreen.new()
	title_screen.quality = quality
	title_screen.audio = game_audio
	for sid: String in ScenarioRun.ORDER:
		title_screen.cards[sid] = GameSession.scenario_card(sid)
	title_screen.page = GameSession.title_page
	GameSession.title_page = "home"
	var has: bool = loaded_from_save or env == "on"
	title_screen.set_career(has, "%s · %s · %s €" % [group.display_name(GameSession.site_id), SeasonCalendar.date_label(sim.clock.day),
		Hud.format_thousands(sim.economy.money)] if has else "")
	add_child(title_screen)
	hud.visible = false
	tutorial.visible = false
	domain_overlay.visible = false
	toast.set_held(true, "title")
	set_speed(0)
	# Vue rasante et lointaine (plan de « drone ») ; l'inclinaison de jeu revient à la fermeture.
	_title_pitch = rig.pitch_far_deg
	rig.pitch_far_deg = TITLE_PITCH
	build.overlay.visible = false   # étiquettes des pistes et remontées : la vue d'accueil reste un paysage
	rig.yaw_deg = TITLE_YAW
	var dom: Rect2 = heightfield.ski_domain_rect()
	var vil: Vector2 = heightfield.village_rect().get_center()
	var c: Vector2 = vil.lerp(dom.get_center(), 0.45)
	rig.focus_on(Vector3(c.x, heightfield.height_at(c.x, c.y), c.y), TITLE_DIST, 0.01)
	_sync_atmosphere()
	title_screen.continue_pressed.connect(_close_title)
	title_screen.stations_pressed.connect(open_group_map)
	title_screen.new_career_confirmed.connect(func() -> void:
		if GameSession.site_id != ResortGroup.ORIGIN:
			# « Nouvelle carrière » concerne la station d'origine : on ne touche pas au site affiché.
			GameSession.site_id = ResortGroup.ORIGIN
			save_path = GameSession.current_save_path()
			group.last_played = ResortGroup.ORIGIN
			GameSession.save_group(group)
			if SaveGame.exists(save_path):
				new_game()
			else:
				_reload_scene()
		elif loaded_from_save:
			new_game()   # efface la carrière : seulement après la confirmation explicite du joueur
		else:
			_close_title())
	title_screen.scenario_selected.connect(func(sid: String, restart: bool) -> void:
		switch_mode(GameSession.SCENARIO, sid, restart))
	title_screen.sandbox_selected.connect(func(restart: bool) -> void:
		switch_mode(GameSession.SANDBOX, "", restart))


# --- Étape 10 (lot N) : groupe de stations --------------------------------------------------------------

## Site joué, choisi avant de sculpter le relief : au lancement, la dernière station jouée (Continuer la
## reprend) ; ALTITUDE_SITE=<id> le force (captures, QA). Scénarios et bac à sable : relief d'origine.
func _choose_site() -> void:
	group = GameSession.load_group()
	var env_site: String = OS.get_environment("ALTITUDE_SITE")
	if env_site != "" and ResortGroup.is_site(env_site) and GameSession.show_title:
		GameSession.site_id = env_site
	elif GameSession.show_title and GameSession.mode == GameSession.CAREER and OS.get_environment("ALTITUDE_MODE") == "":
		GameSession.site_id = group.last_played
	if not group.is_open(GameSession.site_id) and env_site == "":
		GameSession.site_id = ResortGroup.ORIGIN


## Dernier état connu de la station jouée (note, trésorerie, jour) dans le groupe.
func _note_group() -> void:
	if group == null or not GameSession.is_career() or progression == null or sim == null:
		return
	var lr: Dictionary = _last_report
	group.note_station(GameSession.site_id, progression.tier(), sim.economy.money, sim.clock.day,
		int(lr.get("visitors", 0)), int(lr.get("satisfaction", 0)))


## Carte du massif, depuis l'accueil ou depuis le jeu (feuille Objectifs).
func open_group_map() -> void:
	if group_map != null or group == null:
		return
	if loaded_from_save or title_screen == null:
		_note_group()
	group_map = GroupMap.new()
	group_map.group = group
	var in_game: bool = title_screen == null and GameSession.is_career()
	group_map.current_site = GameSession.site_id if in_game else ""
	group_map.station_money = sim.economy.money
	add_child(group_map)
	group_map.select(GameSession.site_id)
	if in_game:
		_map_speed = speed
		set_speed(0)
	group_map.closed.connect(func() -> void:
		group_map = null
		if title_screen == null:
			set_speed(maxi(_map_speed, 1)))
	group_map.group_changed.connect(func() -> void:
		GameSession.save_group(group)
		if title_screen != null:
			title_screen.set_career(title_screen.has_career, "%s · %s · %s €" % [group.display_name(GameSession.site_id),
				SeasonCalendar.date_label(sim.clock.day), Hud.format_thousands(sim.economy.money)]))
	group_map.transfer_requested.connect(_group_transfer)
	group_map.play_requested.connect(play_site)
	group_map.chains_requested.connect(func() -> void:
		group_map.close()
		open_chains())
	group_map.transport_requested.connect(func() -> void:
		group_map.close()
		open_transport())


var _map_speed: int = 1


## Virement entre la station en cours et le groupe (amount > 0 : vers le groupe).
func _group_transfer(amount: int) -> void:
	if group_map == null or title_screen != null:
		return
	var sid: String = GameSession.site_id
	var done: int = 0
	if amount > 0:
		done = group.deposit(sid, amount, sim.economy.money)
		if done > 0:
			sim.economy.set_money(sim.economy.money - done)
	else:
		done = group.withdraw(sid, -amount)
		if done > 0:
			sim.economy.set_money(sim.economy.money + done)
	if done <= 0:
		game_audio.play("error")
		return
	game_audio.play("coins")
	hud.set_money(sim.economy.money)
	group_map.station_money = sim.economy.money
	save_now()   # station et groupe ensemble : le virement n'existe jamais à moitié
	group_map.refresh()


## Joue une autre station du groupe : la partie en cours est enregistrée, puis la scène se recrée sur ce site.
func play_site(sid: String) -> void:
	if _restarting or group == null or not group.is_open(sid):
		return
	if title_screen == null:
		save_now()
	group.last_played = sid
	GameSession.save_group(group)
	_restarting = true
	GameSession.mode = GameSession.CAREER
	GameSession.site_id = sid
	GameSession.show_title = false
	_reload_scene()


func _close_title() -> void:
	if title_screen == null:
		return
	title_screen.dismiss()
	title_screen = null
	hud.visible = true
	tutorial.visible = true
	domain_overlay.visible = true
	rig.pitch_far_deg = _title_pitch
	build.overlay.visible = true
	toast.set_held(false, "title")
	rig.yaw_deg = 0.0
	_apply_start_view(heightfield.village_rect())
	set_speed(1)


## Écran d'accueil : heure de la lumière (soleil bas mais latéral : relief modelé sans longues stries
## d'ombre), angle de vue et cap de la caméra (village au premier plan, pistes et sommets derrière).
const TITLE_HOUR: float = 15.4
const TITLE_PITCH: float = 27.0
const TITLE_DIST: float = 1450.0
const TITLE_YAW: float = -18.0

## Caméra de l'écran d'accueil : lent balancement autour du domaine.
func _update_title_camera(delta: float) -> void:
	_title_time += delta
	rig.yaw_deg = TITLE_YAW + sin(_title_time * 0.12) * 14.0


## Étape 9 (vie de station) : dameuses du soir, base motoneige, petits détails vivants (render/life).
var groomer_view: GroomerView
var snowmobile_view: SnowmobileView
var life_extras: LifeExtras


func _setup_life_views() -> void:
	groomer_view = GroomerView.new()
	groomer_view.name = "Groomers"
	add_child(groomer_view)
	groomer_view.setup(sim, atmosphere)
	snowmobile_view = SnowmobileView.new()
	snowmobile_view.name = "Snowmobiles"
	add_child(snowmobile_view)
	snowmobile_view.setup(sim, atmosphere)
	life_extras = LifeExtras.new()
	life_extras.name = "LifeExtras"
	add_child(life_extras)
	life_extras.setup(sim, atmosphere)
	_setup_immersion()


## Étape 11 (lot R) : caméra embarquée « Monter », piétons, lumières du soir, feu d'artifice.
var ride_view: RideView


func _setup_immersion() -> void:
	ride_view = RideView.new()
	ride_view.name = "Ride"
	add_child(ride_view)
	ride_view.setup(sim, rig)
	ride_view.hide_nodes = [build.overlay]
	var ls: LiftSheet = get_tree().get_first_node_in_group("altitude_lift_sheet") as LiftSheet
	if ls != null:
		ls.ride_filter = func(id: int) -> bool: return ski_area.get_lift(id) != null and RideView.can_ride(ski_area.get_lift(id).kind)
		ls.ride_pressed.connect(func(id: int) -> void:
			build.close_lift_sheet()
			ride_view.start(id))
	var walkers: PedestrianView = PedestrianView.new()
	walkers.name = "Pedestrians"
	add_child(walkers)
	walkers.setup(sim)
	var lights: NightLights = NightLights.new()
	lights.name = "NightLights"
	add_child(lights)
	lights.setup(sim, atmosphere)
	var fw: FireworksView = FireworksView.new()
	fw.name = "Fireworks"
	add_child(fw)
	fw.setup(sim)


## Étape 12 (ville, ajout isolé) : panneau Ville (bouton du HUD) et calque des quartiers sur la carte.
func _setup_city() -> void:
	districts = DistrictOverlay.new()
	districts.name = "Districts"
	districts.zones = village_view.zones_view
	add_child(districts)
	districts.setup(sim)
	city_panel = CityPanel.new()
	city_panel.sim = sim
	add_child(city_panel)
	city_panel.map_toggled.connect(func(on: bool) -> void: districts.force_on = on)
	hud.city_pressed.connect(city_panel.open_panel)
	transport_panel = TransportPanel.new()
	transport_panel.sim = sim
	add_child(transport_panel)
	transport_panel.action.connect(_on_transport_action)
	city_panel.transport_requested.connect(open_transport)
	day_report.transport_requested.connect(open_transport)


## Étape 13 (lot U, ajout isolé) : dameuse pilotée, hélicoptère, courses, missions, gains hors ligne.
var gameplay: GameplayHub
var gameplay_save: Dictionary = {}


func _setup_gameplay() -> void:
	gameplay = GameplayHub.new()
	gameplay.name = "Gameplay"
	add_child(gameplay)
	gameplay.setup({"sim": sim, "village": village, "rig": rig, "hud": hud, "toast": toast, "day_report": day_report,
		"build": build, "hide_nodes": [build.overlay], "career": GameSession.is_career(),
		"speed": func() -> int: return speed,
		"title_open": func() -> bool: return title_screen != null,
		"per_minute": func() -> float: return group.earnings_per_minute(GameSession.site_id) if group != null else 0.0,
		"world_sites": func() -> int: return group.world_open_count() if group != null else 0,
		"chains": func() -> Dictionary: return {"brands": group.chains.brands.size(), "outlets": group.chains.outlets.size(),
			"net": int(group.chains.last_day.get("net", 0))} if group != null else {}}, gameplay_save)
	gameplay.changed.connect(request_save)


# --- Étape 14 (lot W) : enseignes du groupe (salons de thé, restaurants) ---------------------------------

var chains_panel: ChainsPanel
var transport_view: TransportView
var transport_panel: TransportPanel
## Bâtiment de la station jouée → établissement (pour fermer celui que le joueur démolit).
var _chain_buildings: Dictionary = {}


func _setup_chains() -> void:
	_sync_transport()
	if group == null or not GameSession.is_career():
		return
	chains_panel = ChainsPanel.new()
	chains_panel.network = group.chains
	chains_panel.economy = sim.economy
	chains_panel.group = group
	chains_panel.site = GameSession.site_id
	chains_panel.inputs_source = _chain_inputs
	add_child(chains_panel)
	chains_panel.action.connect(_on_chain_action)
	gameplay.chains_requested.connect(open_chains)
	day_report.chains_requested.connect(open_chains)
	build.demolished.connect(func(kind: String, id: int, _r: int) -> void:
		if kind == "building" and _chain_buildings.has(id):
			group.chains.close_outlet(int(_chain_buildings[id]))
			_chain_buildings.erase(id)
			toast.show_message("ENSEIGNES", "Établissement fermé dans cette station.")
			GameSession.save_group(group))
	_sync_chain_buildings()


func open_chains() -> void:
	if chains_panel == null:
		return
	chains_panel.day = sim.clock.day
	chains_panel.site = GameSession.site_id
	chains_panel.open_panel()


## Conditions d'une station pour les enseignes : la station jouée d'après la simulation, les autres
## d'après leur dernier état connu (fréquentation supposée si jamais jouée).
func _chain_inputs(s: String) -> Dictionary:
	if s == GameSession.site_id:
		var v: int = maxi(sim.expected_visitors(), sim.visitors_today())
		v = int(round(float(v) * group.transport.chain_bonus(group.chains, s)))   # étape 15 : notoriété par les lignes
		return {"visitors": v, "guests": int(v * 0.45), "weather": sim.events.weather_today}
	var v2: int = int((group.stats.get(s, {}) as Dictionary).get("visitors", 0))
	v2 = int(round(float(v2 if v2 > 0 else ChainNetwork.DEFAULT_VISITORS) * group.transport.chain_bonus(group.chains, s)))
	return {"visitors": v2, "weather": ChainNetwork.pseudo_weather(s, sim.clock.day)}


## Pose / retire les bâtiments d'enseigne de la station jouée (près du centre du village).
func _sync_chain_buildings() -> Dictionary:
	var r: Rect2 = village.buildable_rect()
	var res: Dictionary = group.chains.sync_village(village, GameSession.site_id, r.get_center() + Vector2(0.0, r.size.y * 0.15))
	_chain_buildings.clear()
	for b: Building in village.buildings:
		var o: Dictionary = group.chains.outlet_of_building(b)
		if not o.is_empty():
			_chain_buildings[b.id] = int(o["id"])
	return res


func _on_chain_action(kind: String, outlet_id: int) -> void:
	match kind:
		"opened":
			var res: Dictionary = _sync_chain_buildings()
			var o: Dictionary = group.chains.get_outlet(outlet_id)
			var b: ChainBrand = group.chains.get_brand(int(o.get("brand", 0)))
			var added: Array = res.get("added", [])
			if not added.is_empty():
				var bd: Building = village.get_building(int(added[0]))
				chains_panel.close_sheet()
				rig.focus_on(Vector3(bd.xz.x, heightfield.height_at(bd.xz.x, bd.xz.y), bd.xz.y), minf(rig.distance, 260.0), 0.8)
			toast.show_message("ENSEIGNES", "%s ouvre à %s !" % [b.name if b != null else "L'enseigne", group.display_name(String(o.get("site", "")))])
			gameplay.note_chain("opened")
		"closed":
			_sync_chain_buildings()
		"upgraded":
			gameplay.note_chain("upgraded")
	GameSession.save_group(group)
	request_save()


## Fin de journée : toutes les enseignes servent leurs clients ; le bénéfice va dans la caisse de la station.
func _settle_chains(report: Dictionary) -> Dictionary:
	if chains_panel == null or group.chains.outlets.is_empty():
		return {}
	var day: int = int(report.get("day", sim.clock.day))
	var ld: Dictionary = group.chains.last_day
	if int(ld.get("day", -1)) == day and String(ld.get("site", "")) == GameSession.site_id:
		return {}   # déjà réglée (rechargement dans la même soirée)
	var inputs: Dictionary = {}
	for s: String in group.open:
		inputs[s] = _chain_inputs(s)
	var v: int = int(report.get("visitors", 0))
	var guests: int = int((report.get("lodging", {}) as Dictionary).get("occupied", int(v * 0.45)))
	inputs[GameSession.site_id] = {"visitors": v, "guests": guests, "weather": sim.events.weather_today}
	var sum: Dictionary = group.chains.simulate_day(inputs, day)
	sum["site"] = GameSession.site_id
	sim.economy.set_money(sim.economy.money + int(sum["net"]))
	var shown: Dictionary = sum.duplicate()
	var by: Dictionary = {}
	for k: Variant in (sum["by_site"] as Dictionary):
		by[group.display_name(String(k))] = (sum["by_site"] as Dictionary)[k]
	shown["by_site"] = by
	chains_panel.refresh()
	return shown



# --- Étape 15 : accès et transports ---------------------------------------------------------------------

## Recopie dans la station les liaisons du groupe (lignes du massif, aéroport).
func _sync_transport() -> void:
	if sim == null:
		return
	var career: bool = group != null and GameSession.is_career()
	sim.transport.rail_links = group.transport.links_of(GameSession.site_id).size() if career else 0
	sim.transport.link_upkeep = group.transport.link_upkeep(GameSession.site_id) if career else 0
	sim.transport.air = group.transport.air_for(GameSession.site_id, sim.clock.day) if career else {}


func open_transport() -> void:
	if transport_panel == null:
		return
	transport_panel.group = group if group != null and GameSession.is_career() else null
	transport_panel.site = GameSession.site_id
	transport_panel.open_panel()


func _on_transport_action(kind: String) -> void:
	_sync_transport()
	if kind == "build":
		toast.show_message("ACCÈS", "%s ouverte au bas de la vallée !" % StationTransport.LEVEL_NAMES[sim.transport.level])
		rig.focus_on(transport_view.station_point, minf(rig.distance, 320.0), 0.8)
		transport_panel.close_sheet()
	if group != null and GameSession.is_career():
		GameSession.save_group(group)
	request_save()
