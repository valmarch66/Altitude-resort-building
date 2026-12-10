class_name BuildController
extends Node
## Outils de construction : pistes, remontées, bâtiments du village, démolition.
## - Branché sur Hud.tool_selected (« pistes », « lifts », « village », « demolish », « » = aucun) et sur
##   CameraRig.tapped. Les outils « village » et « demolish » des bâtiments demandent setup_village().
## - Chaque tap sur la carte devient un point du sol (CameraRig.screen_to_ground), aimanté sur les gares
##   existantes (SkiArea.snap_point) ; le brouillon (Piste / Lift) est recalculé en direct avec son aperçu
##   (PisteView / LiftView) et la barre contextuelle (BuildBar) affiche consigne, mesures, coût, erreurs.
## - confirm() : ajout au domaine, débit de l'argent (refus clair s'il manque de l'argent), vue définitive.
## - Pistes : touches successives OU glisser du doigt depuis la dernière épingle (un point tous les
##   DRAG_STEP m) ; tracé vide : un glisser qui part d'une gare (point d'aimantation) commence la piste.
##   Ailleurs, le glisser déplace la caméra.
## - Village : carte choisie dans BuildingPicker (BuildBar) → toucher le sol → fantôme vert/rouge aimanté
##   à la grille → Tourner / Construire. Toucher un bâtiment (outil Village ou aucun outil) ouvre sa fiche
##   (BuildingSheet) : niveau, effets, Améliorer.
## - Démolir : toucher une piste, une remontée ou un bâtiment → confirmation → suppression et
##   remboursement de REFUND_RATE (50 %). La dernière billetterie est protégée.
## Argent : si set_economy() a été appelé, Economy est la seule source de vérité (money lit et écrit
## economy.money) ; sinon un compteur interne (tests de l'étape 2).
## Toute la logique est accessible par des méthodes publiques (testable sans écran : tap_ground, confirm…).

signal money_changed(amount: int)
signal built(id: int)
signal state_changed
## ✕ Annuler sur un brouillon vide : l'outil doit se fermer (la scène désélectionne le bouton du HUD).
signal exit_requested
## Bâtiment du village construit (id du Village, distinct des ids du domaine skiable).
signal building_built(id: int)
## Bâtiment amélioré (nouveau niveau).
signal building_upgraded(id: int, level: int)
## Fiche d'un bâtiment ouverte (la scène peut cadrer la caméra dessus).
signal sheet_opened(id: int)
## Démolition effectuée : kind = "piste" | "lift" | "building", remboursement crédité.
signal demolished(kind: String, id: int, refund: int)
## Lot V : un fantôme rouge (placement refusé) vient de s'afficher avec sa raison.
signal placement_blocked

const TOOL_PISTES: String = "pistes"
const TOOL_LIFTS: String = "lifts"
const TOOL_VILLAGE: String = "village"
const TOOL_DEMOLISH: String = "demolish"
const REFUND_RATE: float = 0.5

## Secteurs achetables (sim/world/domain.gd) : null = tout est constructible (tests, scènes de dev).
## Sinon pistes et remontées ne se tracent que dans un secteur ouvert (Domain.is_open).
var domain: Domain = null
const DRAG_STEP: float = 40.0        ## glisser : un point de passage tous les 40 m
const DRAG_GRAB_PT: float = 40.0     ## rayon (pt) autour de la dernière épingle pour commencer à glisser

var heightfield: Heightfield
var ski_area: SkiArea
var rig: CameraRig
var bar: BuildBar
var markers: BuildMarkers
## Lignes de remontée lisibles à tout zoom, étiquettes de noms, mise en avant d'une chaîne.
var overlay: SkiOverlay
## Chaîne mise en avant (toucher une remontée ou une piste sans outil) : {} ou SkiArea.chain_of.
var focus_chain: Dictionary = {}
## Outil Pistes, mode zone spéciale : SpecialZone.Kind choisi (-1 = tracé de piste). Choisi par la barre
## avec les valeurs ZONE_CHOICE + kind (après les 4 couleurs).
var zone_kind: int = -1
var draft_zone: SpecialZone
var _zone_preview: ZoneView
const ZONE_CHOICE: int = 4
## Outil Pistes, mode canons à neige (étape 6) : valeur de la barre après les zones spéciales.
const SNOW_CHOICE: int = 6
## Simulation qui pose les canons (ResortSim.install_cannons) ; null = bouton sans effet.
var snow_provider: ResortSim
var snow_mode: bool = false
var snow_target: int = 0            ## piste touchée en mode canons (0 = aucune)
signal cannons_installed(piste_id: int)
## Nœud 3D qui reçoit les vues (aperçu puis vues construites).
var world: Node3D

## Économie de la station (source de vérité de l'argent) ; null = compteur interne.
var economy: Economy
var village: Village
var village_view: PlayerVillageView
var sheet: BuildingSheet

var money: int:
	get:
		return economy.money if economy != null else _money
	set(v):
		if economy != null:
			economy.set_money(v)   # émet money_changed → _on_economy_money
		else:
			_money = v
			money_changed.emit(v)
			_refresh()
## Vitesse du jeu transmise aux LiftView (0 = pause, 1..3).
var time_scale: float = 1.0:
	set(v):
		time_scale = v
		for view: Node3D in _views.values():
			if view is LiftView:
				(view as LiftView).time_scale = v
		if _preview is LiftView:
			(_preview as LiftView).time_scale = v

## Lueur des fenêtres des gares (0..1), relayée depuis Atmosphere.window_glow_changed.
var window_glow: float = 0.0:
	set(v):
		window_glow = v
		for view: Node3D in _views.values():
			if view is LiftView:
				(view as LiftView).set_window_glow(v)

var tool: String = ""
var lift_kind: int = Lift.Kind.TBAR
var waypoints: PackedVector2Array = PackedVector2Array()   ## points de la piste en cours (haut → bas)
var lift_bottom: Variant = null                            ## Vector2 ou null
var lift_top: Variant = null
var draft_piste: Piste
var draft_lift: Lift
var last_error: String = ""                                ## message affiché (français), "" si aucun
var building_type: String = ""                             ## carte choisie (outil Village)
var building_rotation: int = 0
var building_pos: Variant = null                           ## Vector2 ou null : emplacement touché
var draft_building: Building
## Cible de démolition : {} ou {kind, id, name, refund, pos: Vector3, blocked: String}.
var demolish_target: Dictionary = {}
## Déblocages de la progression : func(feature: String) -> String, "" si débloqué, sinon la phrase à
## afficher (« Débloqué par l'objectif « Premier téléski » »). Invalide = tout est débloqué.
## Fonctionnalités : lift_chair, building_school, building_level_2, building_level_3.
var lock_reason: Callable = Callable()
## Objectifs : func(difficulty: int, linked: bool) -> Dictionary ({} ou {ok, text}) : ce que la piste en
## cours de tracé apporte aux objectifs actifs (Progression.piste_feedback). Invalide = rien d'affiché.
var goal_provider: Callable = Callable()
var sheet_id: int = 0                                      ## bâtiment dont la fiche est ouverte (0 = aucune)
var dragging: bool = false                                 ## glisser de tracé de piste en cours
## Couleur choisie pour la prochaine piste (Piste.Difficulty) : le tracé automatique la respecte.
var piste_color: int = Piste.Difficulty.GREEN
## Tracé automatique en cours : {"from": Vector2 (départ), "to": Vector2 (arrivée)} ; {} = tracé à la main.
var auto_route: Dictionary = {}
var route_error: String = ""                               ## pourquoi le tracé automatique a échoué
## Temps de calcul du tracé automatique par image (ms) ; 0 = d'un seul tenant (tests). Le jeu met 30.
var route_budget_ms: float = 0.0
var _route_job: PisteRouteJob = null
var _route_kind: String = ""
var _route_start: Dictionary = {}
var _route_from: Vector2 = Vector2.ZERO
var _route_to: Vector2 = Vector2.ZERO

var _preview: Node3D
var _views: Dictionary = {}           ## id → vue construite
var _snapped: PackedVector2Array = PackedVector2Array()  ## points aimantés du brouillon
var _committing: bool = false          ## vrai pendant confirm() : la vue d'aperçu devient la vue définitive
var _money: int = 0
var _refresh_due: bool = false         ## argent changé : barre et fiche à rafraîchir (au plus 4 fois/s)
var _refresh_timer: float = 0.0
var _drag_touch: int = -1
# --- Éditeur de piste (étape 12) ---
var seg_widths: PackedFloat32Array = PackedFloat32Array()  ## largeur de chaque tronçon du brouillon (points - 1)
var editing_id: int = 0                ## piste existante en cours de modification (0 = nouvelle piste)
var selected_pin: int = -1             ## épingle choisie : élargir/rétrécir agit sur ses deux tronçons
var _undo: Array[Dictionary] = []      ## états précédents du brouillon (annuler)
var _redo: Array[Dictionary] = []      ## états annulés (rétablir)
var _move_pin: int = -1                ## épingle déplacée au doigt (-1 = aucune)
var _move_from: Vector2 = Vector2.ZERO
var _lift_link: String = ""            ## remontée : « départ raccordé à l'arrivée de la piste … » ("" = aucun)
const HISTORY_MAX: int = 40
## Annuler une construction : possible pendant 10 s, remboursement complet.
const UNDO_BUILD_S: float = 10.0
## Dernière construction annulable : {kind: "building"|"piste"|"lift"|"zone", id, cost, until_ms} ; {} = aucune.
var last_build: Dictionary = {}
var last_build_before: Piste = null     ## piste d'avant une modification, le temps d'annuler
var _reason_label: Label3D             ## raison du refus, écrite au-dessus du fantôme rouge
const EDIT_GRAB: float = 35.0          ## toucher à moins de 35 m de l'arrivée d'une piste : la modifier


## hf/area : simulation ; p_rig : caméra (taps) ; p_world : parent des vues ; p_bar : barre (facultative,
## absente en test headless).
func setup(hf: Heightfield, area: SkiArea, p_rig: CameraRig, p_world: Node3D, p_bar: BuildBar = null) -> void:
	heightfield = hf
	ski_area = area
	rig = p_rig
	world = p_world
	bar = p_bar
	markers = BuildMarkers.new()
	markers.name = "BuildMarkers"
	world.add_child(markers)
	overlay = SkiOverlay.new()
	world.add_child(overlay)
	overlay.setup(area, hf)
	if rig != null:
		rig.tapped.connect(tap_screen)
	if bar != null:
		bar.confirm_pressed.connect(func() -> void: confirm())
		bar.cancel_pressed.connect(_on_cancel_pressed)
		bar.undo_pressed.connect(undo_point)
		bar.undo_build_pressed.connect(undo_last_build)
		bar.redo_pressed.connect(redo_point)
		bar.width_step.connect(change_width)
		bar.kind_selected.connect(set_lift_kind)
		bar.piste_color_selected.connect(set_piste_color)
		bar.rotate_pressed.connect(rotate_building)
		bar.building_type_selected.connect(select_building_type)
	area.piste_removed.connect(_on_removed)
	area.lift_removed.connect(_on_removed)
	area.piste_added.connect(_on_piste_added)
	area.lift_added.connect(_on_lift_added)
	area.zone_added.connect(_on_zone_added)
	area.zone_removed.connect(_on_removed)
	area.lift_changed.connect(_on_lift_changed)


## L'argent devient celui de l'économie (un seul compteur dans tout le jeu).
func set_economy(e: Economy) -> void:
	economy = e
	e.money_changed.connect(_on_economy_money)
	money_changed.emit(e.money)
	_refresh()


## Branche le village : outil Village, fiches, démolition des bâtiments, et règles d'emprise croisées
## (les bâtiments évitent pistes, gares et lignes ; les pistes et gares évitent les bâtiments).
func setup_village(v: Village, view: PlayerVillageView = null) -> void:
	village = v
	village_view = view
	v.set_blockers(ski_area.blockers)
	v.set_summit_sites(func() -> Array:
		var tops: Array = []
		for l: Lift in ski_area.lifts:
			tops.append(Vector2(l.top.x, l.top.z))
		return tops)
	ski_area.obstacle_provider = _building_obstacles
	v.building_removed.connect(func(id: int) -> void:
		if id == sheet_id:
			close_sheet())


func set_sheet(s: BuildingSheet) -> void:
	sheet = s
	s.upgrade_pressed.connect(func(id: int) -> void: upgrade_building(id))
	s.customize_pressed.connect(func(id: int, key: String, value: Variant) -> void: customize_building(id, key, value))
	s.close_pressed.connect(close_sheet)


# --- Fiche d'une remontée et améliorations (étape 8) ----------------------------------------------

## Fiche des remontées (facultative : absente en test headless).
var lift_sheet: LiftSheet
var lift_sheet_id: int = 0
## Remontée améliorée : (id, track "speed"/"capacity", nouveau niveau).
signal lift_upgraded(id: int, track: String, level: int)


func set_lift_sheet(s: LiftSheet) -> void:
	lift_sheet = s
	s.upgrade_pressed.connect(func(id: int, track: String) -> void: upgrade_lift(id, track))
	s.close_pressed.connect(close_lift_sheet)
	s.wind_mode_pressed.connect(set_lift_wind_slow)
	s.new_piste_pressed.connect(start_piste_from_lift)


func open_lift_sheet(id: int) -> void:
	if ski_area.get_lift(id) == null:
		return
	close_sheet()
	lift_sheet_id = id
	if lift_sheet != null:
		lift_sheet.show_info(lift_info(id))
	state_changed.emit()


func close_lift_sheet() -> void:
	if lift_sheet_id == 0:
		return
	lift_sheet_id = 0
	if lift_sheet != null:
		lift_sheet.hide_sheet()
	state_changed.emit()


## Contenu de la fiche d'une remontée (voir LiftSheet.show_info).
func lift_info(id: int) -> Dictionary:
	var l: Lift = ski_area.get_lift(id)
	if l == null:
		return {}
	var upkeep: int = int(round(float(Economy.LIFT_UPKEEP.get(l.kind, 200)) * l.upkeep_factor()))
	var now: String = "Débit %s skieurs/h · montée %s · %d place%s par %s · entretien %s €/jour" % [
		Hud.format_thousands(int(round(l.capacity()))), _minutes(l.ride_seconds()), l.seats(), "s" if l.seats() > 1 else "",
		"perche" if l.kind == Lift.Kind.TBAR else ("siège" if l.kind == Lift.Kind.CHAIR else ("tapis" if l.kind == Lift.Kind.CARPET else "cabine")),
		Hud.format_thousands(upkeep)]
	if wait_provider.is_valid() and not ops_provider.is_valid():   # sinon : ligne « File » de la fiche
		var w: Variant = wait_provider.call(id)
		if w is float or w is int:
			now += " · file %d min" % int(round(float(w)))
	var info: Dictionary = {"id": id, "name": l.name, "now": now}
	if ops_provider.is_valid():
		info["ops"] = ops_provider.call(id)
	for track: String in LiftSheet.TRACKS:
		var lv: int = l.upgrade_level(track)
		var c: int = l.upgrade_cost(track)
		info[track] = {"level": lv, "max": Lift.MAX_UPGRADE, "title": l.upgrade_title(track, lv),
			"next_title": l.upgrade_title(track, lv + 1) if c >= 0 else "", "cost": c,
			"can_afford": c >= 0 and c <= money, "missing": maxi(c - money, 0)}
	return info


## Attente actuelle d'une remontée en minutes de jeu : func(lift_id: int) -> float (ResortSim). Invalide = non affichée.
var wait_provider: Callable = Callable()
## Exploitation d'une remontée (étape 11) : func(lift_id: int) -> Dictionary (ResortSim.lift_ops_info).
var ops_provider: Callable = Callable()
var _ops_timer: float = 0.0
## Demande au HUD d'enfoncer le bouton d'un outil (garde la barre d'outils synchronisée).
signal tool_requested(tool_id: String)


## Consigne de vent « Lent » (vrai) ou « Normal » d'une remontée ; la fiche se met à jour.
func set_lift_wind_slow(id: int, slow: bool) -> void:
	var l: Lift = ski_area.get_lift(id)
	if l == null:
		return
	l.wind_slow = slow
	if lift_sheet_id == id and lift_sheet != null:
		lift_sheet.show_info(lift_info(id))
	state_changed.emit()


## « Nouvelle piste depuis le sommet » : outil Pistes, tracé automatique posé au départ de la gare amont.
func start_piste_from_lift(id: int) -> void:
	var l: Lift = ski_area.get_lift(id)
	if l == null:
		return
	close_lift_sheet()
	if tool != TOOL_PISTES:
		tool_requested.emit(TOOL_PISTES)
	if tool != TOOL_PISTES:
		select_tool(TOOL_PISTES)   # aucun HUD branché (tests)
	cancel()
	var st: Dictionary = ski_area.start_at(Vector2(l.top.x, l.top.z))
	if st.is_empty():
		return
	if rig != null:
		# Cadre la remontée entière (gare amont en haut de l'écran, tracé qui descend vers le pied).
		var mid: Vector3 = l.bottom.lerp(l.top, 0.4)
		rig.focus_on(mid, clampf(l.length * 0.9, 260.0, 900.0))
	_auto_start(st)


static func _minutes(sec: float) -> String:
	return "%d min %02d s" % [int(sec) / 60, int(sec) % 60] if sec >= 60.0 else "%d s" % int(sec)


## Améliore une remontée (vitesse ou capacité) : débite, monte le niveau, reconstruit la vue.
## Renvoie le coût payé, ou -1 (last_error explique pourquoi).
func upgrade_lift(id: int, track: String) -> int:
	var l: Lift = ski_area.get_lift(id)
	if l == null:
		last_error = "Remontée introuvable."
		return -1
	var c: int = l.upgrade_cost(track)
	if c < 0:
		last_error = "%s : déjà au niveau maximum." % l.name
		return -1
	if c > money:
		last_error = "Pas assez d'argent : il manque %s." % Hud.format_thousands(c - money)
		return -1
	if not _spend(c):
		return -1
	if not ski_area.upgrade_lift(id, track):
		_credit(c)
		return -1
	last_error = ""
	lift_upgraded.emit(id, track, l.upgrade_level(track))
	if bar != null and bar.is_open():
		bar.flash_success("%s : %s · −%s" % [l.name, l.upgrade_title(track, l.upgrade_level(track)), Hud.format_thousands(c)])
	if lift_sheet_id == id and lift_sheet != null:
		lift_sheet.show_info(lift_info(id))
	return c


func _on_lift_changed(l: Lift) -> void:
	var v: Variant = _views.get(l.id)
	if v is LiftView:
		(v as LiftView).build(l)


# --- API publique ---------------------------------------------------------------------------------

## Branché sur Hud.tool_selected. Outils inconnus (routes…) : aucun outil.
func select_tool(tool_id: String) -> void:
	var allowed: Array[String] = [TOOL_PISTES, TOOL_LIFTS]
	if village != null:
		allowed.append_array([TOOL_VILLAGE, TOOL_DEMOLISH])
	elif tool_id == TOOL_DEMOLISH:
		allowed.append(TOOL_DEMOLISH)   # pistes et remontées seulement
	var t: String = tool_id if tool_id in allowed else ""
	if t == tool:
		return
	cancel()
	close_sheet()
	close_lift_sheet()
	if not focus_chain.is_empty():
		set_focus({})
	building_type = ""
	building_rotation = 0
	tool = t
	zone_kind = -1
	snow_mode = false
	_update_zones()
	if bar != null:
		bar.open(tool)
	_update_markers()  # affiche ou retire les anneaux des gares selon l'outil
	_refresh()


## Branché sur CameraRig.tapped : position écran → point du sol.
func tap_screen(screen_pos: Vector2) -> void:
	if rig == null:
		return
	var hit: Variant = rig.screen_to_ground(screen_pos)
	if hit == null:
		return
	var p: Vector3 = hit
	tap_ground(Vector2(p.x, p.z))


## Ajoute un point (plan xz, mètres monde) au tracé en cours, aimanté sur une gare proche.
func tap_ground(xz: Vector2) -> void:
	if tool == "":
		_open_sheet_at(xz)
		return
	if tool == TOOL_VILLAGE:
		var hit: Building = village.building_at(xz, 0.0)
		if hit != null and (draft_building == null or not draft_building.rect().has_point(xz)):
			cancel()
			open_sheet(hit.id)
			return
		close_sheet()
		if building_type == "":
			_refresh()
			return
		building_pos = village.fit_inside(building_type, xz, building_rotation)
		_rebuild_draft()
		return
	if tool == TOOL_DEMOLISH:
		pick_demolish(xz)
		return
	if tool == TOOL_PISTES:
		_tap_piste(xz)
		return
	var snapped: Variant = ski_area.snap_point(xz)
	var pt: Vector2 = xz
	if snapped != null:
		pt = snapped
	if lift_bottom == null:
		_lift_link = ""
		if snapped == null:
			var fin: Variant = _lift_bottom_for_piste(xz)
			if fin != null:
				pt = fin
		lift_bottom = pt
	else:
		lift_top = pt   # un nouveau tap déplace l'arrivée
	_rebuild_draft()


## Outil Pistes : un toucher. Tracé vide : il faut un point de départ numéroté (sommet d'une remontée),
## puis le tracé automatique descend au pied de la remontée dans la couleur choisie. Tracé automatique
## posé : le toucher devient la nouvelle arrivée (aimantée au pied d'une remontée). Tracé à la main
## (après un glisser ou « annuler le point ») : le toucher ajoute un point.
func _tap_piste(xz: Vector2) -> void:
	if snow_mode:
		var sp: Piste = ski_area.piste_at(xz, 6.0)
		snow_target = sp.id if sp != null else 0
		if sp == null and bar != null:
			bar.flash_error("Touche une piste pour l'équiper de canons à neige.")
		_refresh()
		return
	if zone_kind >= 0:
		draft_zone = SpecialZone.create(zone_kind, ski_area.piste_at(xz, 6.0), xz)
		ski_area.check_zone(draft_zone)
		_update_zone_preview()
		_refresh()
		return
	if waypoints.is_empty():
		var ep: Piste = edit_target_at(xz)
		if ep != null:
			start_edit(ep.id)
			return
		var st: Dictionary = ski_area.start_at(xz)
		if st.is_empty():
			if bar != null:
				bar.flash_error("Construis d'abord une remontée : les pistes partent de son sommet." if ski_area.lifts.is_empty()
						else "Touche le cercle de départ d'une gare du haut, ou une piste pour un embranchement.")
			return
		_auto_start(st)
		return
	if not auto_route.is_empty():
		var end: Variant = ski_area.snap_point(xz, "finish")
		_push_history()
		_auto_route(auto_route["from"] as Vector2, (end if end != null else xz) as Vector2)
		return
	_push_history()
	var snapped: Variant = ski_area.snap_point(xz, "finish")
	waypoints.append((snapped if snapped != null else xz) as Vector2)
	selected_pin = -1
	route_error = ""
	_rebuild_draft()


## Tracé automatique depuis un départ (SkiArea.start_at : aire de gare ou piste) dans la couleur choisie :
## arrivée au pied de remontée le plus proche en aval, ou jonction avec une piste. En cas d'échec, le
## départ reste posé et la barre dit pourquoi et où aller.
func _auto_start(st: Dictionary) -> void:
	if not waypoints.is_empty():
		_push_history()
	editing_id = 0
	selected_pin = -1
	_route_kind = "start"
	_route_start = st
	route_error = ""
	auto_route = {"from": st["xz"] as Vector2, "to": st["xz"] as Vector2, "start": st}
	waypoints = PackedVector2Array([st["xz"] as Vector2])
	_launch_route(ski_area.auto_piste_job(st, piste_color))


## Tracé automatique de `from` vers une arrivée choisie au doigt (`to`), dans la couleur choisie.
func _auto_route(from: Vector2, to: Vector2) -> void:
	var st: Dictionary = auto_route.get("start", {})
	var parent_id: int = (st.get("parent") as Piste).id if st.get("parent") is Piste else 0
	_route_kind = "route"
	_route_from = from
	_route_to = to
	_launch_route(ski_area.route_piste_job(from, to, piste_color, parent_id))


## Recherche de tracé non bloquante (PisteRouteJob) : une tranche tout de suite (les cas simples finissent
## là), puis ROUTE_BUDGET_MS par image dans _process ; la barre affiche « Tracé… » en attendant.
func _launch_route(job: PisteRouteJob) -> void:
	_route_job = job
	_advance_route()
	if _route_job != null:
		_rebuild_draft()


## Fait avancer la recherche en cours pendant au plus route_budget_ms (0 = jusqu'au bout).
func _advance_route() -> void:
	if _route_job == null:
		return
	var t0: int = Time.get_ticks_usec()
	while not _route_job.done:
		_route_job.step(1)
		if route_budget_ms > 0.0 and float(Time.get_ticks_usec() - t0) >= route_budget_ms * 1000.0:
			break
	if _route_job.done:
		var r: Dictionary = _route_job.result()
		_route_job = null
		_apply_route(r)


func _apply_route(r: Dictionary) -> void:
	if _route_kind == "start":
		if r.has("points"):
			var pts: PackedVector2Array = r["points"] as PackedVector2Array
			auto_route = {"from": r["from"] as Vector2, "to": pts[pts.size() - 1], "start": _route_start}
			route_error = ""
			waypoints = pts
		else:
			route_error = String(r.get("error", ""))
	elif r.has("points"):
		auto_route["from"] = _route_from
		auto_route["to"] = _route_to
		route_error = ""
		waypoints = r["points"] as PackedVector2Array
	else:
		route_error = String(r.get("error", ""))
	_rebuild_draft()


## Un tracé automatique est-il en cours de calcul ?
func is_routing() -> bool:
	return _route_job != null


## Choix de la couleur (barre) : un tracé automatique en cours est refait dans la nouvelle couleur.
func set_piste_color(d: int) -> void:
	if d == SNOW_CHOICE:
		cancel()
		zone_kind = -1
		snow_mode = true
		_refresh()
		return
	snow_mode = false
	if d >= ZONE_CHOICE:
		cancel()
		zone_kind = clampi(d - ZONE_CHOICE, 0, SpecialZone.Kind.size() - 1)
		_refresh()
		return
	if zone_kind >= 0:
		zone_kind = -1
		cancel()
	piste_color = clampi(d, 0, 3)
	if tool == TOOL_PISTES and not auto_route.is_empty() and auto_route.has("start"):
		_auto_start(auto_route["start"] as Dictionary)
	else:
		_refresh()


## Raccord remontée → piste : départ touché près de l'arrivée d'une piste (≤ 40 m) qui n'a pas encore de
## remontée au pied : la gare se pose juste en aval, dans l'axe de la piste, pour que la piste y ramène.
func _lift_bottom_for_piste(xz: Vector2) -> Variant:
	for p: Piste in ski_area.pistes:
		if p.path.size() < 3 or p.join_id != 0:
			continue
		var f: Vector2 = Vector2(p.finish().x, p.finish().z)
		if f.distance_to(xz) > 40.0:
			continue
		var linked: bool = false
		for l: Lift in ski_area.lifts:
			if Vector2(l.bottom.x, l.bottom.z).distance_to(f) <= SkiArea.LINK_RADIUS:
				linked = true
		if linked:
			continue
		var prev: Vector3 = p.path[p.path.size() - 3]
		var d: Vector2 = (f - Vector2(prev.x, prev.z)).normalized()
		_lift_link = "départ raccordé à l'arrivée de la piste %s" % p.name
		return f + d * (SkiArea.STATION_CLEAR + 10.0)
	return null


## Annule la dernière action du tracé (piste : historique complet ; remontée : l'arrivée puis le départ).
func undo_point() -> void:
	_route_job = null
	if tool == TOOL_PISTES and not _undo.is_empty():
		_redo.append(_snapshot())
		_restore(_undo.pop_back())
		return
	if tool == TOOL_PISTES and not waypoints.is_empty():
		waypoints.remove_at(waypoints.size() - 1)
		auto_route = {}   # on ajuste à la main
		route_error = ""
	elif tool == TOOL_LIFTS:
		if lift_top != null:
			lift_top = null
		elif lift_bottom != null:
			lift_bottom = null
	_rebuild_draft()


## Abandonne le brouillon (supprime l'aperçu) ; l'outil reste actif.
func cancel() -> void:
	_route_job = null
	if editing_id != 0 and _views.has(editing_id) and is_instance_valid(_views[editing_id]):
		(_views[editing_id] as Node3D).visible = true
	waypoints = PackedVector2Array()
	seg_widths = PackedFloat32Array()
	editing_id = 0
	selected_pin = -1
	_move_pin = -1
	_undo.clear()
	_redo.clear()
	_lift_link = ""
	lift_bottom = null
	lift_top = null
	building_pos = null
	demolish_target = {}
	dragging = false
	auto_route = {}
	route_error = ""
	draft_zone = null
	snow_target = 0
	_update_zone_preview()
	_rebuild_draft()


# --- Glisser pour tracer une piste ------------------------------------------------------------------

## Début d'un glisser depuis la dernière épingle (outil Pistes, au moins un point posé), ou, tracé
## vide, depuis `start` (point d'accès d'une gare) qui devient le premier point.
func drag_begin(start: Variant = null) -> bool:
	_route_job = null
	if tool != TOOL_PISTES:
		return false
	if waypoints.is_empty():
		if not start is Vector2:
			return false
		_undo.clear()
		_redo.clear()
		waypoints.append(start as Vector2)
		_rebuild_draft()
	else:
		_push_history()
	# Glisser depuis la dernière épingle d'un tracé automatique : on le prolonge à la main.
	selected_pin = -1
	auto_route = {}
	route_error = ""
	dragging = true
	return true


## Le doigt passe sur le sol en xz : un point de passage tous les DRAG_STEP m.
func drag_ground(xz: Vector2) -> void:
	if not dragging:
		return
	if xz.distance_to(waypoints[waypoints.size() - 1]) >= DRAG_STEP:
		waypoints.append(xz)
		_rebuild_draft()


## Fin du glisser : dernier point posé (aimanté sur une gare proche).
func drag_end_ground(xz: Variant) -> void:
	if not dragging:
		return
	dragging = false
	# Doigt posé puis levé sur un départ sans vraiment glisser : c'est un toucher → tracé automatique.
	if waypoints.size() == 1 and (not xz is Vector2 or (xz as Vector2).distance_to(waypoints[0]) < DRAG_STEP):
		var start: Vector2 = waypoints[0]
		waypoints = PackedVector2Array()
		_tap_piste(start)
		return
	if xz is Vector2:
		var p: Vector2 = xz
		if p.distance_to(waypoints[waypoints.size() - 1]) >= 12.0:
			waypoints.append(p)
	# Arrivée automatique : pied de remontée proche, piste touchée (la piste s'y jette), ou prolongée
	# jusqu'au pied de remontée le plus proche en aval ; sinon un message clair.
	var last: Vector2 = waypoints[waypoints.size() - 1]
	var fin: Dictionary = ski_area.auto_finish(last)
	if fin.has("points"):
		var add: PackedVector2Array = fin["points"] as PackedVector2Array
		if waypoints.size() > 1 and add.size() > 0 and String(fin["how"]) == "lift" and add.size() == 1:
			waypoints[waypoints.size() - 1] = add[0]   # aimantée : la dernière épingle saute sur l'arrivée
		else:
			for q: Vector2 in add:
				if q.distance_to(waypoints[waypoints.size() - 1]) >= 6.0:
					waypoints.append(q)
	else:
		route_error = String(fin.get("error", ""))
	if not _undo.is_empty() and (_undo.back()["wp"] as PackedVector2Array) == waypoints:
		_undo.pop_back()   # simple toucher sur la dernière épingle : rien n'a changé
	_rebuild_draft()


func _unhandled_input(event: InputEvent) -> void:
	if tool != TOOL_PISTES or rig == null or rig.camera == null:
		return
	if rig.ignores_mouse(event):
		return   # écho souris du tactile (export web) : seul le ScreenDrag trace
	if _pin_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed and not dragging and _edit_drag_start(t.position):
			_drag_touch = t.index
			get_viewport().set_input_as_handled()
		elif t.pressed and not dragging and _drag_start_ok(t.position) and drag_begin(_drag_start_at(t.position)):
			_drag_touch = t.index
			get_viewport().set_input_as_handled()
		elif not t.pressed and dragging and t.index == _drag_touch:
			drag_end_ground(_ground_at(t.position))
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event
		if dragging and d.index == _drag_touch:
			var g: Variant = _ground_at(d.position)
			if g != null:
				drag_ground(g)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var b: InputEventMouseButton = event
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		if b.pressed and not dragging and _edit_drag_start(b.position):
			_drag_touch = -2
			get_viewport().set_input_as_handled()
		elif b.pressed and not dragging and _drag_start_ok(b.position) and drag_begin(_drag_start_at(b.position)):
			_drag_touch = -2
			get_viewport().set_input_as_handled()
		elif not b.pressed and dragging and _drag_touch == -2:
			drag_end_ground(_ground_at(b.position))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and dragging and _drag_touch == -2:
		var g2: Variant = _ground_at((event as InputEventMouseMotion).position)
		if g2 != null:
			drag_ground(g2)
		get_viewport().set_input_as_handled()


## Un glisser qui part d'ici trace-t-il ? Oui près de la dernière épingle, ou (tracé vide) sur un
## point d'aimantation (gare). Sinon le glisser déplace la caméra.
func _drag_start_ok(screen_pos: Vector2) -> bool:
	return _near_last_pin(screen_pos) if not waypoints.is_empty() else _drag_start_at(screen_pos) != null


## Tracé vide : point d'accès de gare sous le doigt (à DRAG_GRAB_PT à l'écran, ou aimanté au sol), ou null.
func _drag_start_at(screen_pos: Vector2) -> Variant:
	if not waypoints.is_empty() or ski_area == null:
		return null
	return drag_start_for_ground(_ground_at(screen_pos))


## Tracé vide, doigt posé au sol en `xz` : point d'aimantation (gare) sous le doigt, ou null.
func drag_start_for_ground(xz: Variant) -> Variant:
	if tool != TOOL_PISTES or not waypoints.is_empty() or not xz is Vector2 or ski_area == null \
			or zone_kind >= 0 or snow_mode:
		return null
	var st: Dictionary = ski_area.start_at(xz as Vector2, 10.0)
	return st["xz"] if not st.is_empty() else null


# --- Éditeur : épingles déplaçables, largeur, prolonger, annuler/rétablir ------------------------------

## Épingles déplaçables (toutes sauf le départ, accroché à sa gare) : appui près d'une épingle autre que
## la dernière → on la déplace au doigt ; appui bref sans bouger → l'épingle est choisie (largeur).
## Vrai si l'évènement est consommé.
func _pin_input(event: InputEvent) -> bool:
	if zone_kind >= 0 or snow_mode:
		return false
	var pos: Variant = null
	var pressed: int = 0   # 1 appui, -1 relâché, 0 mouvement
	var idx: int = -3
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		pos = t.position
		pressed = 1 if t.pressed else -1
		idx = t.index
	elif event is InputEventScreenDrag:
		pos = (event as InputEventScreenDrag).position
		idx = (event as InputEventScreenDrag).index
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		pressed = 1 if (event as InputEventMouseButton).pressed else -1
		idx = -2
	elif event is InputEventMouseMotion:
		pos = (event as InputEventMouseMotion).position
		idx = -2
	if pos == null:
		return false
	if _move_pin < 0:
		if pressed != 1 or dragging or waypoints.size() < 3:
			return false
		var i: int = pin_at_screen(pos as Vector2)
		if i < 1 or i >= waypoints.size() - 1:
			return false
		_push_history()
		_move_pin = i
		_move_from = waypoints[i]
		_drag_touch = idx
		return true
	if idx != _drag_touch:
		return false
	var g: Variant = _ground_at(pos as Vector2)
	if pressed == 0:
		if g != null:
			move_pin(_move_pin, g as Vector2, false)
		return true
	if pressed == -1:
		var i2: int = _move_pin
		_move_pin = -1
		if g != null and (g as Vector2).distance_to(_move_from) >= 4.0:
			move_pin(i2, g as Vector2, true)
		else:
			_undo.pop_back()   # simple toucher : l'épingle est choisie, le tracé ne change pas
			waypoints[i2] = _move_from
			select_pin(i2)
		return true
	return true


## Indice de l'épingle sous le doigt (à DRAG_GRAB_PT à l'écran), ou -1.
func pin_at_screen(screen_pos: Vector2) -> int:
	if rig == null or rig.camera == null or waypoints.is_empty():
		return -1
	var px: float = DRAG_GRAB_PT * AltitudeTheme.units_per_pt(get_viewport())
	var best: int = -1
	var best_d: float = px
	for i: int in waypoints.size():
		var w: Vector3 = _ground(waypoints[i])
		if rig.camera.is_position_behind(w):
			continue
		var d: float = rig.camera.unproject_position(w).distance_to(screen_pos)
		if d <= best_d:
			best_d = d
			best = i
	return best


## Déplace l'épingle i (xz). `final` : fin du geste (l'historique a déjà l'état d'avant).
func move_pin(i: int, xz: Vector2, final: bool) -> void:
	if i < 1 or i >= waypoints.size():
		return
	if not final and xz.distance_to(waypoints[i]) < 3.0:
		return
	waypoints[i] = xz
	auto_route = {}
	route_error = ""
	selected_pin = i
	_rebuild_draft()


## Choisit l'épingle i : élargir/rétrécir agit sur les tronçons qui la touchent (-1 = toute la piste).
func select_pin(i: int) -> void:
	selected_pin = i if i >= 0 and i < waypoints.size() else -1
	_refresh()


## Tronçons visés par élargir/rétrécir : ceux qui touchent l'épingle choisie, sinon tous.
func _width_targets() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if selected_pin >= 0:
		for sgi: int in [selected_pin - 1, selected_pin]:
			if sgi >= 0 and sgi < seg_widths.size():
				out.append(sgi)
	else:
		for sgi: int in seg_widths.size():
			out.append(sgi)
	return out


## Élargit (+1) ou rétrécit (-1) d'un cran (Piste.WIDTH_STEP) le tronçon choisi, ou toute la piste.
func change_width(delta: int) -> void:
	if tool != TOOL_PISTES or waypoints.size() < 2:
		return
	_sync_widths()
	var targets: PackedInt32Array = _width_targets()
	var changed: bool = false
	for sgi: int in targets:
		var nw: float = clampf(seg_widths[sgi] + Piste.WIDTH_STEP * signf(delta), Piste.MIN_WIDTH, Piste.MAX_WIDTH)
		if not is_equal_approx(nw, seg_widths[sgi]):
			if not changed:
				_push_history()
				changed = true
			seg_widths[sgi] = nw
	if not changed:
		_flash_error("Largeur minimale : %d m." % int(Piste.MIN_WIDTH) if delta < 0 else "Largeur maximale : %d m." % int(Piste.MAX_WIDTH))
		return
	_rebuild_draft()


## Largeur affichée par la barre : celle du tronçon choisi, ou la moyenne de la piste.
func current_width() -> float:
	var targets: PackedInt32Array = _width_targets()
	if targets.is_empty():
		return -1.0
	var t: float = 0.0
	for sgi: int in targets:
		t += seg_widths[sgi]
	return t / float(targets.size())


## Rétablit la dernière action annulée.
func redo_point() -> void:
	if tool != TOOL_PISTES or _redo.is_empty():
		return
	_route_job = null
	_undo.append(_snapshot())
	_restore(_redo.pop_back())


func can_redo() -> bool:
	return tool == TOOL_PISTES and not _redo.is_empty()


func _snapshot() -> Dictionary:
	return {"wp": waypoints.duplicate(), "w": seg_widths.duplicate(), "auto": auto_route.duplicate(),
		"edit": editing_id, "sel": selected_pin}


func _restore(snap: Dictionary) -> void:
	waypoints = (snap["wp"] as PackedVector2Array).duplicate()
	seg_widths = (snap["w"] as PackedFloat32Array).duplicate()
	auto_route = (snap["auto"] as Dictionary).duplicate()
	editing_id = int(snap["edit"])
	selected_pin = int(snap["sel"])
	route_error = ""
	_rebuild_draft()


## Mémorise l'état actuel avant une modification du tracé (annuler) ; rétablir repart de zéro.
func _push_history() -> void:
	_undo.append(_snapshot())
	if _undo.size() > HISTORY_MAX:
		_undo.pop_front()
	_redo.clear()


## Une largeur par tronçon : complète avec la largeur de la couleur choisie (ou du tronçon précédent).
func _sync_widths() -> void:
	var n: int = maxi(waypoints.size() - 1, 0)
	if seg_widths.size() > n:
		seg_widths.resize(n)
	while seg_widths.size() < n:
		seg_widths.append(seg_widths[seg_widths.size() - 1] if not seg_widths.is_empty() else Piste.default_width(piste_color))


## Piste dont l'arrivée est à moins de EDIT_GRAB m de `xz` (toucher pour la prolonger), ou null.
func edit_target_at(xz: Vector2) -> Piste:
	if tool != TOOL_PISTES or zone_kind >= 0 or snow_mode:
		return null
	var best: Piste = null
	var best_d: float = EDIT_GRAB
	for p: Piste in ski_area.pistes:
		var d: float = Vector2(p.finish().x, p.finish().z).distance_to(xz)
		if d < best_d:
			best_d = d
			best = p
	return best


## Ouvre une piste existante dans l'éditeur : épingles déplaçables, largeurs, prolongement depuis
## l'arrivée. Construire remplace son tracé (on ne paie que le surplus).
func start_edit(id: int) -> void:
	var p: Piste = ski_area.get_piste(id)
	if p == null:
		return
	var why: String = ski_area.edit_blocked(id)
	if why != "":
		_flash_error(why)
		return
	cancel()
	editing_id = id
	waypoints = p.waypoints.duplicate()
	seg_widths = p.widths.duplicate()
	if seg_widths.is_empty():
		for i: int in maxi(waypoints.size() - 1, 0):
			seg_widths.append(Piste.WIDTH)
	piste_color = p.difficulty
	if _views.has(id):
		(_views[id] as Node3D).visible = false   # l'aperçu remplace la piste pendant la modification
	_rebuild_draft()


## Glisser depuis l'arrivée d'une piste (tracé vide) : on la modifie et on la prolonge au doigt.
func _edit_drag_start(screen_pos: Vector2) -> bool:
	if not waypoints.is_empty() or tool != TOOL_PISTES:
		return false
	var g: Variant = _ground_at(screen_pos)
	if g == null:
		return false
	var p: Piste = edit_target_at(g as Vector2)
	if p == null or ski_area.edit_blocked(p.id) != "":
		return false
	start_edit(p.id)
	return drag_begin()


func _near_last_pin(screen_pos: Vector2) -> bool:
	if waypoints.is_empty():
		return false
	var w: Vector3 = _ground(waypoints[waypoints.size() - 1])
	if rig.camera.is_position_behind(w):
		return false
	var px: float = DRAG_GRAB_PT * AltitudeTheme.units_per_pt(get_viewport())
	return rig.camera.unproject_position(w).distance_to(screen_pos) <= px


func _ground_at(screen_pos: Vector2) -> Variant:
	var hit: Variant = rig.screen_to_ground(screen_pos)
	if hit == null:
		return null
	var p: Vector3 = hit
	return Vector2(p.x, p.z)


# --- Village -----------------------------------------------------------------------------------------

## Calque des quartiers : visible avec l'outil Village, quartier du bâtiment choisi mis en avant.
func _update_zones() -> void:
	if village_view != null:
		village_view.show_zones(tool == TOOL_VILLAGE, VillageZones.zone_for_type(building_type) if building_type != "" else "")


## Carte touchée dans le sélecteur : le fantôme (s'il est posé) change de type.
func select_building_type(type_id: String) -> void:
	if not BuildingCatalog.has_type(type_id):
		return
	var why: String = locked(type_feature(type_id))
	if why != "":
		_refresh()
		_flash_error("%s verrouillé : %s." % [BuildingCatalog.display_name(type_id), why])
		return
	building_type = type_id
	close_sheet()
	_update_zones()
	_rebuild_draft()


## Tourne le bâtiment en cours de pose d'un quart de tour.
func rotate_building() -> void:
	building_rotation = (building_rotation + 90) % 360
	_rebuild_draft()


## Fiche du bâtiment : ouverte (si une BuildingSheet est branchée), sheet_id mémorisé dans tous les cas.
func open_sheet(id: int) -> void:
	if village == null or village.get_building(id) == null:
		return
	sheet_id = id
	if sheet != null:
		sheet.show_info(building_info(id))
	sheet_opened.emit(id)
	state_changed.emit()


func close_sheet() -> void:
	if sheet_id == 0:
		return
	sheet_id = 0
	if sheet != null:
		sheet.hide_sheet()
	state_changed.emit()


## Contenu de la fiche (voir BuildingSheet.show_info).
func building_info(id: int) -> Dictionary:
	var b: Building = village.get_building(id) if village != null else null
	if b == null:
		return {}
	var cost: int = b.upgrade_cost()
	var extra: Dictionary = {"role": VillageZones.role_line(b.type_id)}
	if b.type_id == BuildingCatalog.PARKING and village_view != null and village_view.traffic_view != null:
		var tr: TrafficSim = village_view.traffic_view.traffic
		extra["occupancy"] = "Occupé : %d / %d places" % [tr.occupied_in(b.id), ParkingLot.capacity(b)]
	elif b.type_id == BuildingCatalog.PARKING:
		extra["occupancy"] = "%d places, %d emplacements tracés" % [ParkingLot.capacity(b), ParkingLot.STALLS]
	var info: Dictionary = {
		"id": b.id, "type_id": b.type_id, "name": b.display_name(), "level": b.level, "max_level": b.max_level(),
		"now": BuildingSheet.effects_summary(b.type_id, b.level),
		"next_title": BuildingCatalog.level_text(b.type_id, b.level + 1) if cost >= 0 else "",
		"next": BuildingSheet.effects_summary(b.type_id, b.level + 1) if cost >= 0 else "",
		"upgrade_cost": cost, "can_afford": cost >= 0 and cost <= money, "missing": maxi(cost - money, 0),
		"locked": locked("building_level_%d" % (b.level + 1)) if cost >= 0 else "",
		"custom": b.custom.duplicate(true), "money": money,
	}
	info.merge(extra)
	return info


## "" si la fonctionnalité est débloquée, sinon la raison (voir lock_reason).
func locked(feature: String) -> String:
	if feature == "" or not lock_reason.is_valid():
		return ""
	return String(lock_reason.call(feature))


static func kind_feature(kind: int) -> String:
	match kind:
		Lift.Kind.CHAIR:
			return "lift_chair"
		Lift.Kind.CARPET:
			return "lift_carpet"
		Lift.Kind.GONDOLA:
			return "lift_gondola"
		Lift.Kind.CABLE_CAR:
			return "lift_cable_car"
	return ""


static func type_feature(type_id: String) -> String:
	return BuildingCatalog.lock_feature(type_id)


## Remontées et bâtiments verrouillés : {Lift.Kind ou type_id: raison}.
func locked_items() -> Dictionary:
	var out: Dictionary = {}
	for k: int in Lift.SPECS:
		var r: String = locked(kind_feature(k))
		if r != "":
			out[k] = r
	for t: String in BuildingCatalog.ORDER:
		var r2: String = locked(type_feature(t))
		if r2 != "":
			out[t] = r2
	return out


func _flash_error(text: String) -> void:
	last_error = text
	if bar != null:
		bar.flash_error(text)


## Améliore un bâtiment : débite le prix et renvoie le coût, ou -1 (last_error explique pourquoi).
func upgrade_building(id: int) -> int:
	if village == null:
		return -1
	var cost: int = village.upgrade_cost(id)
	if cost < 0:
		var b: Building = village.get_building(id)
		last_error = "%s est déjà au niveau maximum." % b.display_name() if b != null else "Bâtiment introuvable."
		return -1
	var cur: Building = village.get_building(id)
	var why: String = locked("building_level_%d" % (cur.level + 1))
	if why != "":
		last_error = "Niveau %d verrouillé : %s." % [cur.level + 1, why]
		return -1
	if cost > money:
		last_error = "Pas assez d'argent : il manque %s." % Hud.format_thousands(cost - money)
		return -1
	if not _spend(cost):
		return -1
	if village.upgrade(id) < 0:
		_credit(cost)
		last_error = village.last_error
		return -1
	last_error = ""
	var nb: Building = village.get_building(id)
	if bar != null and bar.is_open():
		bar.flash_success("%s niveau %d : −%s" % [nb.display_name(), nb.level, Hud.format_thousands(cost)])
	building_upgraded.emit(id, nb.level)
	if sheet_id == id and sheet != null:
		sheet.show_info(building_info(id))
	return cost


## Étape 12 : personnalise un bâtiment (BuildingStyle) : débite le coût, applique, redessine.
## Renvoie le coût, ou -1 (last_error explique pourquoi).
func customize_building(id: int, key: String, value: Variant) -> int:
	var b: Building = village.get_building(id) if village != null else null
	if b == null:
		return -1
	var cost: int = BuildingStyle.change_cost(b.type_id, b.custom, key, value)
	if cost < 0:
		last_error = "Choix impossible pour ce bâtiment."
		return -1
	if cost > money:
		last_error = "Pas assez d'argent : il manque %s." % Hud.format_thousands(cost - money)
		return -1
	if cost > 0 and not _spend(cost):
		return -1
	BuildingStyle.set_option(b, key, value)
	last_error = ""
	village.building_upgraded.emit(b)   # la vue se redessine, la scène sauvegarde
	building_upgraded.emit(id, b.level)
	if sheet_id == id and sheet != null:
		sheet.show_info(building_info(id))
	return cost


func _open_sheet_at(xz: Vector2) -> void:
	var b: Building = village.building_at(xz, 2.0) if village != null else null
	if b != null:
		set_focus({})
		open_sheet(b.id)
		return
	close_sheet()
	focus_at(xz)


## Toucher sans outil : une remontée (gare ou ligne) ou une piste met sa chaîne en avant et estompe le
## reste ; toucher ailleurs (ou le même élément) rend la vue normale.
func focus_at(xz: Vector2) -> void:
	var l: Lift = ski_area.lift_at(xz, 22.0, 12.0)
	var chain: Dictionary = {}
	if l != null and lift_sheet_id != l.id:
		open_lift_sheet(l.id)
	elif l == null or lift_sheet_id == l.id:
		close_lift_sheet()
	if l != null:
		chain = ski_area.chain_of("lift", l.id)
		chain["kind"] = "lift"
		chain["id"] = l.id
	else:
		var p: Piste = ski_area.piste_at(xz)
		if p != null:
			chain = ski_area.chain_of("piste", p.id)
			chain["kind"] = "piste"
			chain["id"] = p.id
	if not chain.is_empty() and not focus_chain.is_empty() and focus_chain.get("id") == chain["id"] \
			and focus_chain.get("kind") == chain["kind"]:
		chain = {}
	set_focus(chain)


func set_focus(chain: Dictionary) -> void:
	focus_chain = chain
	if overlay != null:
		overlay.set_focus(chain)
	var ls: Array = chain.get("lifts", [])
	var ps: Array = chain.get("pistes", [])
	for id: int in _views:
		var v: Node3D = _views[id]
		var st: int = 0
		if not chain.is_empty():
			st = 1 if (ls.has(id) or ps.has(id)) else -1
		if v is PisteView:
			(v as PisteView).set_focus(st)
		elif v is LiftView:
			(v as LiftView).set_focus(st)


## « la Billetterie », « l'École de ski »… (messages d'erreur).
static func building_label(type_id: String) -> String:
	return BuildingCatalog.with_article(type_id)


## Emprises des bâtiments pour SkiArea.obstacle_provider.
func _building_obstacles() -> Array:
	var out: Array = []
	if village == null:
		return out
	for b: Building in village.buildings:
		out.append({"rect": b.rect(), "label": building_label(b.type_id)})
	return out


# --- Démolition ---------------------------------------------------------------------------------------

## Choisit ce qui sera démoli au point touché (bâtiment, puis remontée, puis piste).
func pick_demolish(xz: Vector2) -> void:
	demolish_target = {}
	var b: Building = village.building_at(xz, 2.0) if village != null else null
	if b != null:
		var blocked: String = ""
		if b.type_id == BuildingCatalog.TICKETS and village.count_type(BuildingCatalog.TICKETS) <= 1:
			blocked = "La station a besoin d'au moins une billetterie : construis-en une autre d'abord."
		demolish_target = {"kind": "building", "id": b.id, "name": building_label(b.type_id),
			"refund": int(round(b.invested() * REFUND_RATE)), "pos": _ground(b.xz), "blocked": blocked}
	else:
		var l: Lift = ski_area.lift_at(xz)
		if l != null:
			demolish_target = {"kind": "lift", "id": l.id, "name": "le %s" % l.name,
				"refund": int(round((l.cost() + l.upgrades_spent()) * REFUND_RATE)), "pos": l.bottom.lerp(l.top, 0.5), "blocked": ""}
		else:
			var p: Piste = ski_area.piste_at(xz)
			if p != null:
				demolish_target = {"kind": "piste", "id": p.id, "name": "la piste %s" % p.name,
					"refund": int(round(p.cost() * REFUND_RATE)), "pos": p.path[p.path.size() / 2], "blocked": ""}
	_update_markers()
	_refresh()


## Démolit la cible choisie : renvoie le remboursement crédité, ou -1.
func confirm_demolish() -> int:
	if demolish_target.is_empty() or String(demolish_target.get("blocked", "")) != "":
		_refresh()
		return -1
	var kind: String = demolish_target["kind"]
	var id: int = demolish_target["id"]
	var refund: int = demolish_target["refund"]
	var name_txt: String = demolish_target["name"]
	var ok: bool = false
	if kind == "building":
		ok = village.remove(id)
		if not ok:
			last_error = village.last_error
	else:
		ok = ski_area.remove(id)
	if not ok:
		_refresh()
		return -1
	_credit(refund)
	demolish_target = {}
	_update_markers()
	_refresh()
	if bar != null:
		bar.flash_success("Démolition de %s : +%s remboursés" % [name_txt, Hud.format_thousands(refund)])
	demolished.emit(kind, id, refund)
	return refund


func set_lift_kind(kind: int) -> void:
	if not Lift.SPECS.has(kind):
		return  # type inconnu : ignoré
	var why: String = locked(kind_feature(kind))
	if why != "":
		_refresh()
		_flash_error("%s verrouillé : %s." % [String(Lift.SPECS[kind]["name"]), why])
		return
	lift_kind = kind
	_rebuild_draft()


func has_draft() -> bool:
	return not waypoints.is_empty() or lift_bottom != null or building_pos != null or not demolish_target.is_empty() \
			or draft_zone != null or snow_target != 0


## Coût du brouillon (0 s'il n'y a rien à construire).
func current_cost() -> int:
	if tool == TOOL_PISTES and snow_mode:
		var cp: Piste = ski_area.get_piste(snow_target)
		return SnowCover.cannon_cost(cp) if cp != null else 0
	if tool == TOOL_PISTES and draft_zone != null:
		return draft_zone.cost()
	if tool == TOOL_PISTES and draft_piste != null and waypoints.size() >= 2:
		var old: Piste = ski_area.get_piste(editing_id) if editing_id != 0 else null
		# Modification : on ne paie que le surplus (longueur, largeur) ; raccourcir ne rembourse rien.
		return maxi(0, draft_piste.cost() - old.cost()) if old != null else draft_piste.cost()
	if tool == TOOL_LIFTS and draft_lift != null:
		return draft_lift.cost()
	if tool == TOOL_VILLAGE and building_type != "":
		return BuildingCatalog.build_cost(building_type)
	return 0


## Vrai si le brouillon est valide et payable.
## kind : "building", "piste", "lift", "zone", "piste_edit" (before = piste d'avant) ou "cannons".
func _remember_build(kind: String, id: int, cost: int, before: Piste = null) -> void:
	last_build = {"kind": kind, "id": id, "cost": cost,
			"until_ms": Time.get_ticks_msec() + int(UNDO_BUILD_S * 1000.0)}
	if before != null:
		last_build["before"] = before
	if bar != null:
		bar.offer_undo(UNDO_BUILD_S)


func can_undo_build() -> bool:
	return not last_build.is_empty() and Time.get_ticks_msec() < int(last_build["until_ms"])


## Annule la dernière construction (dans les 10 s) : elle disparaît et son prix est rendu en entier.
## Renvoie le montant remboursé, ou -1.
func undo_last_build() -> int:
	if not can_undo_build():
		last_build = {}
		return -1
	var kind: String = last_build["kind"]
	var id: int = last_build["id"]
	var cost: int = last_build["cost"]
	last_build_before = last_build.get("before", null) as Piste
	last_build = {}
	if bar != null:
		bar.clear_undo()
	var ok: bool = false
	match kind:
		"building":
			ok = village.remove(id)
		"piste_edit":
			# Retour au tracé d'avant (remplacement : la vue est reconstruite par les signaux de SkiArea).
			var before: Piste = last_build_before
			ok = before != null and ski_area.replace_piste(id, before)
		"cannons":
			ok = snow_provider != null and snow_provider.remove_cannons(id)
		_:
			ok = ski_area.remove(id)
	last_build_before = null
	if not ok:
		if kind == "building" and village.last_error != "":
			_flash_error(village.last_error)
		return -1
	_credit(cost)
	_update_markers()
	_refresh()
	if bar != null:
		var what: String = {"piste_edit": "Modification annulée", "cannons": "Canons retirés"}.get(kind, "Construction annulée")
		bar.flash_success("%s : +%s remboursés" % [what, Hud.format_thousands(cost)])
	demolished.emit(kind, id, cost)
	return cost


## Raison courte d'un refus de placement, écrite sur la carte (« Trop raide », « Hors zone »…).
static func short_reason(err: String) -> String:
	var e: String = err.to_lower()
	if e.contains("pentu") or e.contains("raide"):
		return "Trop raide"
	if e.contains("déjà prise"):
		return "Place occupée"
	if e.contains("sur ") and e.contains("rue") or e.contains("route"):
		return "Sur la route"
	if e.contains("trop loin"):
		return "Trop loin de la station"
	if e.contains("hors") or e.contains("pas au village"):
		return "Hors zone"
	if e.contains("gare d'arrivée") and e.contains("près"):
		return "Loin d'une gare"
	if e.contains("trop près"):
		return "Trop près"
	return "Impossible ici"


func _show_reason(b: Building) -> void:
	var want: bool = b != null and not b.is_valid() and village_view != null
	if not want:
		if _reason_label != null:
			_reason_label.visible = false
		return
	if _reason_label == null:
		_reason_label = Label3D.new()
		_reason_label.name = "PlacementReason"
		_reason_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_reason_label.no_depth_test = true
		_reason_label.fixed_size = true
		_reason_label.pixel_size = 0.0011
		_reason_label.font_size = 40
		_reason_label.outline_size = 14
		_reason_label.modulate = Color("FFF4EC")
		_reason_label.outline_modulate = Color("A3262E")
		_reason_label.render_priority = 10
		_reason_label.outline_render_priority = 9
		_reason_label.visible = false
		world.add_child(_reason_label)
	if not _reason_label.visible:
		placement_blocked.emit()
	_reason_label.text = "✕ " + short_reason(b.errors[0])
	var r: Rect2 = b.rect()
	_reason_label.position = _ground(b.xz) + Vector3(0.0, maxf(r.size.x, r.size.y) * 0.9 + 8.0, 0.0)
	_reason_label.visible = true


func can_build() -> bool:
	return _route_job == null and _draft_valid() and current_cost() <= money


## Construit le brouillon : renvoie l'id créé, ou 0 (last_error explique pourquoi).
func confirm() -> int:
	if tool == TOOL_DEMOLISH:
		var did: int = int(demolish_target.get("id", 0))
		return did if confirm_demolish() >= 0 else 0
	if tool == TOOL_VILLAGE:
		return _confirm_building()
	if tool == TOOL_PISTES and snow_mode:
		return _confirm_cannons()
	if tool == TOOL_PISTES and zone_kind >= 0:
		return _confirm_zone()
	if not _draft_valid():
		_refresh()
		return 0
	var cost: int = current_cost()
	if cost > money:
		_refresh()
		return 0
	var id: int = 0
	var label: String = ""
	# Étape 14 : la piste d'avant la modification, pour « Annuler » (10 s).
	var before: Piste = ski_area.get_piste(editing_id) if tool == TOOL_PISTES and editing_id != 0 else null
	_committing = true
	if tool == TOOL_PISTES:
		if editing_id != 0:
			id = editing_id if ski_area.replace_piste(editing_id, draft_piste) else 0
		else:
			id = ski_area.add_piste(draft_piste)
		if id != 0:
			var pv: PisteView = _preview as PisteView
			pv.build(heightfield, draft_piste)   # reconstruit avec l'id et le nom attribués
			pv.commit()
			label = ("Piste %s modifiée" if editing_id != 0 else "Piste %s construite") % draft_piste.name
	else:
		id = ski_area.add_lift(draft_lift)
		if id != 0:
			var lv: LiftView = _preview as LiftView
			lv.build(draft_lift)
			lv.time_scale = time_scale
			lv.commit()
			lv.set_window_glow(window_glow)
			label = "%s construit" % draft_lift.name
	_committing = false
	if id == 0:
		_refresh()
		return 0
	_preview.name = "Built%d" % id
	_views[id] = _preview
	_preview = null
	_spend(cost)
	waypoints = PackedVector2Array()
	seg_widths = PackedFloat32Array()
	editing_id = 0
	selected_pin = -1
	_undo.clear()
	_redo.clear()
	lift_bottom = null
	lift_top = null
	_rebuild_draft()
	if bar != null:
		bar.flash_success("%s : −%s" % [label, Hud.format_thousands(cost)])
	if before != null:
		_remember_build("piste_edit", id, cost, before)
	else:
		_remember_build("piste" if tool == TOOL_PISTES else "lift", id, cost)
	built.emit(id)
	return id


## Canons à neige sur la piste touchée : payés par la simulation (même économie).
func _confirm_cannons() -> int:
	var p: Piste = ski_area.get_piste(snow_target)
	if not _draft_valid() or snow_provider == null or p == null:
		_refresh()
		return 0
	var cost: int = SnowCover.cannon_cost(p)
	if not snow_provider.install_cannons(p.id):
		_refresh()
		return 0
	snow_target = 0
	if bar != null:
		bar.flash_success("Canons à neige sur la piste %s : −%s" % [p.name, Hud.format_thousands(cost)])
	_remember_build("cannons", p.id, cost)
	cannons_installed.emit(p.id)
	_refresh()
	return p.id


func _confirm_zone() -> int:
	if not _draft_valid() or draft_zone.cost() > money:
		_refresh()
		return 0
	var cost: int = draft_zone.cost()
	var id: int = ski_area.add_zone(draft_zone)
	if id == 0:
		_refresh()
		return 0
	_spend(cost)
	var nm: String = draft_zone.display_name()
	draft_zone = null
	_update_zone_preview()
	if bar != null:
		bar.flash_success("%s construit : −%s" % [nm, Hud.format_thousands(cost)])
	_remember_build("zone", id, cost)
	built.emit(id)
	_refresh()
	return id


func _update_zone_preview() -> void:
	if draft_zone == null or ski_area.get_piste(draft_zone.piste_id) == null:
		if _zone_preview != null:
			_zone_preview.queue_free()
			_zone_preview = null
		return
	if _zone_preview == null:
		_zone_preview = ZoneView.new()
		_zone_preview.name = "ZonePreview"
		world.add_child(_zone_preview)
	_zone_preview.build(heightfield, ski_area.get_piste(draft_zone.piste_id), draft_zone)
	_zone_preview.set_preview(draft_zone.is_valid())


func _on_zone_added(z: SpecialZone) -> void:
	if _views.has(z.id):
		return
	var zv: ZoneView = ZoneView.new()
	zv.name = "Built%d" % z.id
	world.add_child(zv)
	zv.build(heightfield, ski_area.get_piste(z.piste_id), z)
	zv.commit()
	_views[z.id] = zv


func _confirm_building() -> int:
	if not _draft_valid():
		_refresh()
		return 0
	var cost: int = current_cost()
	if cost > money:
		_refresh()
		return 0
	var b: Building = Building.create(draft_building.type_id, draft_building.xz, draft_building.rotation)
	var id: int = village.add_building(b)
	if id == 0:
		_refresh()
		return 0
	_spend(cost)
	building_pos = null
	building_type = ""   # retour au choix des cartes (pas de deuxième pose du même type par erreur)
	_rebuild_draft()
	if bar != null:
		bar.flash_success("%s construit : −%s" % [b.display_name(), Hud.format_thousands(cost)])
	_remember_build("building", id, cost)
	building_built.emit(id)
	return id


## Vue construite pour un id (null si inconnue).
func view_for(id: int) -> Node3D:
	return _views.get(id, null)


func preview_view() -> Node3D:
	return _preview


## État affiché par la barre (consigne, mesures, coût, erreur…) : voir BuildBar.show_state.
func status() -> Dictionary:
	var st: Dictionary = {"difficulty": -1, "cost": -1, "can_undo": has_draft(), "kind": lift_kind,
		"locked": locked_items(), "can_redo": can_redo()}
	var err: String = ""
	var info: String = ""
	if tool == TOOL_PISTES and snow_mode:
		st["piste_color"] = SNOW_CHOICE
		var tp: Piste = ski_area.get_piste(snow_target)
		if tp == null:
			st["title"] = "Canons à neige : touche une piste"
			info = "La piste garde au moins %d cm de neige, même au printemps · %d €/jour d'entretien." % [
				int(SnowCover.CANNON_MIN_CM), SnowCover.CANNON_UPKEEP]
		else:
			st["title"] = "Canons à neige sur la piste %s : Construire" % tp.name
			st["cost"] = SnowCover.cannon_cost(tp)
			if snow_provider != null:
				info = "Neige en bas de la piste : %d cm%s · qualité %d/100." % [int(snow_provider.piste_snow_cm(tp)),
					" (fermée)" if snow_provider.is_piste_closed(tp.id) else "", int(round(snow_provider.piste_quality(tp.id)))]
				if snow_provider.snow.has_cannons(tp.id):
					err = "Cette piste a déjà ses canons à neige."
	elif tool == TOOL_PISTES and zone_kind >= 0:
		var zs: Dictionary = SpecialZone.SPECS[zone_kind]
		st["piste_color"] = ZONE_CHOICE + zone_kind
		var cn: PackedStringArray = PackedStringArray()
		for c: int in zs["colors"]:
			cn.append(Piste.difficulty_name(c).to_lower())
		if draft_zone == null:
			st["title"] = "%s : touche une piste %s" % [zs["name"], " ou ".join(cn)]
			info = "%s m de piste équipée · %s €/jour d'entretien · attire des visiteurs." % [int(zs["length"]), int(zs["upkeep"])]
		else:
			st["title"] = "%s : Construire, ou touche ailleurs pour déplacer" % zs["name"]
			st["cost"] = draft_zone.cost()
			if not draft_zone.is_valid():
				err = draft_zone.errors[0]
	elif tool == TOOL_PISTES:
		var n: int = waypoints.size()
		var cname: String = Piste.difficulty_name(piste_color).to_lower()
		st["piste_color"] = piste_color
		if n == 0:
			if ski_area.lifts.is_empty():
				st["title"] = "Construis d'abord une remontée : les pistes partent de son sommet"
			else:
				st["title"] = "Piste %s : touche le cercle de départ d'une gare du haut" % cname
				info = "Le tracé se fait seul jusqu'au pied d'une remontée. Ou glisse le doigt depuis le cercle vers le bas. Touche l'arrivée d'une piste pour la modifier ou la prolonger."
		elif _route_job != null:
			st["title"] = "Tracé… (piste %s)" % cname
			st["busy"] = true
		elif n == 1:
			st["title"] = "Glisse le doigt depuis l'épingle, ou touche plus bas"
			err = route_error
		else:
			st["title"] = ("Touche ailleurs pour changer l'arrivée, ou construis" if not auto_route.is_empty()
					else "Continue plus bas (touche ou glisse), ou construis")
			# La couleur n'a de sens que si la piste descend vraiment.
			st["difficulty"] = draft_piste.difficulty if draft_piste.drop > 0.0 else -1
			if int(st["difficulty"]) >= 0:
				st["title"] = "Piste %s prévue : %s" % [Piste.difficulty_name(draft_piste.difficulty).to_lower(),
						"touche ailleurs pour changer l'arrivée, ou construis" if not auto_route.is_empty() else "continue plus bas, ou construis"]
				var linked: bool = not ski_area.lifts_serving(draft_piste).is_empty()
				if editing_id != 0:
					st["title"] = "Modifier %s : déplace les épingles, prolonge depuis la dernière, ou construis" % (
							ski_area.get_piste(editing_id).name if ski_area.get_piste(editing_id) != null else "la piste")
				if route_error != "":
					pass   # le message d'erreur dit déjà pourquoi la couleur choisie est impossible ici
				elif draft_piste.difficulty != piste_color:
					# Couleur réelle (pente du terrain, comme les normes françaises : le passage le plus raide
					# décide) face à la couleur voulue.
					st["goal"] = {"ok": false, "text": "Le terrain fait une %s (max %d %%), pas une %s : %s" % [
						Piste.difficulty_name(draft_piste.difficulty).to_lower(), int(round(draft_piste.max_slope_pct)), cname,
						"passe par une pente plus douce, en lacets." if draft_piste.difficulty > piste_color else "descends plus droit dans la pente."]}
				elif goal_provider.is_valid():
					var g: Variant = goal_provider.call(draft_piste.difficulty, linked)
					if g is Dictionary and not (g as Dictionary).is_empty():
						st["goal"] = g
				if not st.has("goal") and route_error == "":
					st["goal"] = {"ok": true, "text": "Respecte la couleur choisie : %s" % cname}
			st["length"] = draft_piste.length
			st["height"] = draft_piste.drop
			st["cost"] = current_cost()
			st["width"] = current_width()
			st["width_scope"] = "tronçon" if selected_pin >= 0 else "toute la piste"
			st["can_narrow"] = current_width() > Piste.MIN_WIDTH + 0.1
			st["can_widen"] = current_width() < Piste.MAX_WIDTH - 0.1
			info = "Pente moy. %d %% · max %d %% · %d m de large" % [int(round(draft_piste.mean_slope_pct)),
					int(round(draft_piste.max_slope_pct)), int(round(current_width()))]
			if route_error != "":
				err = route_error
			elif not draft_piste.is_valid():
				err = draft_piste.errors[0]
				if editing_id != 0 and ski_area.edit_blocked(editing_id) != "":
					err = ski_area.edit_blocked(editing_id)
			elif not dragging and not _finish_linked():
				err = "Finis la piste au pied d'une remontée (anneau blanc) ou sur une autre piste."
		if n < 2:
			info = _snap_info(info)
		else:
			var snap: String = _snap_info("")
			if snap != "":
				info += " · " + snap
	elif tool == TOOL_LIFTS:
		if lift_bottom == null:
			st["title"] = "Touche le bas (départ)"
		elif lift_top == null:
			st["title"] = "Touche le haut (arrivée)"
		else:
			st["title"] = "Retouche pour déplacer le haut"
			st["length"] = draft_lift.length
			st["height"] = draft_lift.rise
			st["cost"] = draft_lift.cost()
			if not draft_lift.is_valid():
				err = draft_lift.errors[0]
		info = _snap_info(info)
		if draft_lift != null:
			# Pendant le tracé : dénivelé, débit, durée du trajet et pylônes (hauteur adaptée au relief).
			info = "Dénivelé %d m · %s skieurs/h · trajet %s · %d pylône%s" % [int(round(draft_lift.rise)),
					Hud.format_thousands(int(draft_lift.capacity())), _minutes(draft_lift.ride_seconds()),
					draft_lift.pylons.size(), "s" if draft_lift.pylons.size() > 1 else ""]
			if _lift_link != "":
				info += " · " + _lift_link
		elif lift_bottom != null and _lift_link != "":
			info = _lift_link.substr(0, 1).to_upper() + _lift_link.substr(1)
	elif tool == TOOL_VILLAGE:
		st["money"] = money
		st["building_type"] = building_type
		st["can_rotate"] = building_type != ""
		st["can_undo"] = building_pos != null
		if building_type == "":
			st["title"] = "Choisis un bâtiment dans les cartes"
			info = "Touche un bâtiment existant pour voir sa fiche et l'améliorer."
		else:
			var nm: String = BuildingCatalog.display_name(building_type)
			st["cost"] = BuildingCatalog.build_cost(building_type)
			if building_pos == null:
				st["title"] = "Touche le sol du village pour placer : %s" % nm
				info = VillageZones.role_line(building_type) + " " + BuildingCatalog.explain(building_type)
			else:
				st["title"] = "%s : Construire, ou touche ailleurs pour déplacer" % nm
				if draft_building != null and not draft_building.is_valid():
					err = draft_building.errors[0]
				elif draft_building != null:
					# Quartiers : conseil (vert = bon quartier, orange = ailleurs, construction permise).
					var adv: Array = VillageZones.advice(heightfield, draft_building)
					st["goal"] = {"ok": bool(adv[0]), "text": str(adv[1])}
			if err == "" and BuildingCatalog.build_cost(building_type) > money:
				err = "Pas assez d'argent pour %s : il manque %s." % [nm, Hud.format_thousands(BuildingCatalog.build_cost(building_type) - money)]
				st["too_expensive"] = true
	elif tool == TOOL_DEMOLISH:
		st["confirm_text"] = "Démolir"
		if demolish_target.is_empty():
			st["title"] = "Touche ce que tu veux démolir"
			info = "Piste, remontée ou bâtiment : tu récupères la moitié de son prix."
		else:
			st["title"] = "Démolir %s ?" % String(demolish_target["name"])
			info = "Remboursement : %s (la moitié du prix)." % Hud.format_thousands(int(demolish_target["refund"]))
			err = String(demolish_target.get("blocked", ""))
		st["error"] = err
		st["info"] = info
		st["can_build"] = _draft_valid()
		return st
	var cost: int = current_cost()
	if err == "" and _draft_valid() and cost > money:
		err = "Pas assez d'argent : il manque %s." % Hud.format_thousands(cost - money)
		st["too_expensive"] = true
	st["error"] = err
	st["info"] = info
	st["can_build"] = _draft_valid() and cost <= money
	return st


## Objets ajoutés hors de l'outil (chargement d'une sauvegarde) : on crée leur vue définitive
## et on émet `built` pour que la scène dégage la forêt comme pour une construction.
func _on_piste_added(p: Piste) -> void:
	if _committing or _views.has(p.id):
		return
	var pv: PisteView = PisteView.new()
	pv.name = "Built%d" % p.id
	world.add_child(pv)
	pv.build(heightfield, p)
	pv.commit()
	_views[p.id] = pv
	built.emit(p.id)


func _on_lift_added(l: Lift) -> void:
	if _committing or _views.has(l.id):
		return
	var lv: LiftView = LiftView.new()
	lv.name = "Built%d" % l.id
	lv.heightfield = heightfield
	world.add_child(lv)
	lv.build(l)
	lv.time_scale = time_scale
	lv.commit()
	lv.set_window_glow(window_glow)
	_views[l.id] = lv
	built.emit(l.id)


# --- Interne --------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _route_job != null:
		_advance_route()
	if lift_sheet_id != 0 and lift_sheet != null and ops_provider.is_valid():
		_ops_timer -= delta
		if _ops_timer <= 0.0:
			_ops_timer = 1.0   # file et vent en direct sur la fiche ouverte
			lift_sheet.show_info(lift_info(lift_sheet_id))
	if _refresh_due:
		_refresh_timer -= delta
		if _refresh_timer <= 0.0:
			_refresh_due = false
			_refresh_timer = 0.25
			_refresh()
			if sheet_id != 0 and sheet != null:
				sheet.show_info(building_info(sheet_id))
	if markers != null and rig != null:
		# Épingles de taille constante à l'écran (≈ 3 % de la hauteur), quel que soit le zoom.
		markers.marker_scale = clampf(rig.distance * 0.011, 1.6, 22.0)
	if overlay != null and rig != null:
		overlay.camera_distance = rig.distance
	if rig != null:
		# Vue lointaine : jalons des pistes masqués, sièges et skieurs des remontées simplifiés (hystérésis 650-720 m, pas de clignotement).
		var far: bool = rig.distance > (650.0 if PisteView.far_view else 720.0)
		if far != PisteView.far_view:
			PisteView.far_view = far
			LiftView.far_view = far
			for v: Variant in _views.values():
				if not is_instance_valid(v):
					continue
				if v is PisteView:
					(v as PisteView).refresh_detail()
				elif v is LiftView:
					(v as LiftView).refresh_detail()


## L'argent de l'économie a changé (recettes, dépenses) : la barre et la fiche suivent, sans excès.
func _on_economy_money(m: int) -> void:
	money_changed.emit(m)
	if tool != "" or sheet_id != 0:
		_refresh_due = true


## Débite l'argent (économie ou compteur interne). Faux si l'argent manque.
func _spend(amount: int) -> bool:
	if economy != null:
		var ok: bool = economy.spend(amount)
		_refresh()
		return ok
	if amount > _money:
		return false
	money = _money - amount
	return true


func _credit(amount: int) -> void:
	money = money + amount


## Arrivée du brouillon raccordée : au pied d'une remontée, ou sur une autre piste (jonction).
func _finish_linked() -> bool:
	if waypoints.size() < 2:
		return false
	var f: Vector2 = waypoints[waypoints.size() - 1]
	if ski_area.snap_point(f, "finish") != null or ski_area.piste_at(f, 4.0) != null:
		return true
	for l: Lift in ski_area.lifts:
		if Vector2(l.bottom.x, l.bottom.z).distance_to(f) <= SkiArea.LINK_RADIUS:
			return true
	return false


func _draft_valid() -> bool:
	if tool == TOOL_PISTES and snow_mode:
		return snow_target != 0 and ski_area.get_piste(snow_target) != null and snow_provider != null \
				and not snow_provider.snow.has_cannons(snow_target)
	if tool == TOOL_PISTES and zone_kind >= 0:
		return draft_zone != null and draft_zone.is_valid()
	if tool == TOOL_PISTES:
		return draft_piste != null and waypoints.size() >= 2 and draft_piste.is_valid() and _finish_linked()
	if tool == TOOL_LIFTS:
		return draft_lift != null and lift_top != null and draft_lift.is_valid()
	if tool == TOOL_VILLAGE:
		return draft_building != null and building_pos != null and draft_building.is_valid()
	if tool == TOOL_DEMOLISH:
		return not demolish_target.is_empty() and String(demolish_target.get("blocked", "")) == ""
	return false


func _rebuild_draft() -> void:
	draft_piste = null
	draft_lift = null
	draft_building = null
	if tool == TOOL_VILLAGE and village != null and building_type != "" and building_pos != null:
		draft_building = Building.create(building_type, building_pos as Vector2, building_rotation)
		village.check_building(draft_building)
	if tool == TOOL_PISTES and waypoints.size() >= 1:
		_sync_widths()
		draft_piste = Piste.create(heightfield, waypoints, seg_widths)
		draft_piste.id = editing_id   # modification : le routeur ignore la piste d'origine
		ski_area.check_new_piste(draft_piste)
		if editing_id != 0:
			ski_area.check_edit(editing_id, draft_piste)
		if domain != null:
			domain.check_piste(draft_piste)   # secteurs achetables (agent « domaine »)
	elif tool == TOOL_LIFTS and lift_bottom != null and lift_top != null:
		draft_lift = Lift.create(heightfield, lift_kind, lift_bottom as Vector2, lift_top as Vector2)
		ski_area.check_lift(draft_lift)
		if domain != null:
			domain.check_lift(draft_lift)
	_update_preview()
	_refresh()


func _update_preview() -> void:
	if village_view != null:
		if draft_building != null:
			village_view.show_preview(draft_building, draft_building.is_valid(), village.zone_ok(draft_building))
		else:
			village_view.clear_preview()
	_show_reason(draft_building if tool == TOOL_VILLAGE else null)
	var want_piste: bool = draft_piste != null and waypoints.size() >= 2
	var want_lift: bool = draft_lift != null
	if _preview != null and ((want_piste and not _preview is PisteView) or (want_lift and not _preview is LiftView)
			or (not want_piste and not want_lift)):
		_preview.queue_free()
		_preview = null
	if want_piste:
		if _preview == null:
			_preview = PisteView.new()
			_preview.name = "PistePreview"
			world.add_child(_preview)
		var pv: PisteView = _preview as PisteView
		pv.build(heightfield, draft_piste)
		pv.set_preview(draft_piste.is_valid())
	elif want_lift:
		if _preview == null:
			_preview = LiftView.new()
			_preview.name = "LiftPreview"
			(_preview as LiftView).heightfield = heightfield
			world.add_child(_preview)
		var lv: LiftView = _preview as LiftView
		lv.time_scale = time_scale
		lv.build(draft_lift)
		lv.set_preview(draft_lift.is_valid())
	_update_markers()


func _update_markers() -> void:
	if markers == null:
		return
	var pins: PackedVector3Array = PackedVector3Array()
	var pts: PackedVector2Array = waypoints if tool == TOOL_PISTES else PackedVector2Array()
	if tool == TOOL_LIFTS:
		if lift_bottom != null:
			pts.append(lift_bottom as Vector2)
		if lift_top != null:
			pts.append(lift_top as Vector2)
	_snapped = PackedVector2Array()
	for p: Vector2 in pts:
		pins.append(_ground(p))
		if _station_name(p) != "":
			_snapped.append(p)
	if tool == TOOL_DEMOLISH and not demolish_target.is_empty():
		pins.append(demolish_target["pos"] as Vector3)
	markers.set_pins(pins)
	var stations: PackedVector3Array = PackedVector3Array()
	var snapped3: PackedVector3Array = PackedVector3Array()
	var starts: PackedVector3Array = PackedVector3Array()
	var used: Array[bool] = []
	var areas: PackedVector3Array = PackedVector3Array()
	var active: int = -1
	if tool == TOOL_PISTES and zone_kind < 0 and not snow_mode:
		# Pistes (étape 8) : aire de départ autour de chaque gare amont, anneau d'arrivée au pied.
		var s0: Lift = ski_area.start_area_lift(waypoints[0]) if not waypoints.is_empty() else null
		for l: Lift in ski_area.lifts:
			stations.append(l.bottom)
			if l == s0:
				active = areas.size()
			areas.append(l.top)
		# Arrivée aimantée : l'anneau du pied concerné pulse.
		if waypoints.size() >= 2:
			var f: Variant = ski_area.snap_point(waypoints[waypoints.size() - 1], "finish")
			if f != null:
				for l: Lift in ski_area.lifts:
					if Vector2(l.bottom.x, l.bottom.z).distance_to(f as Vector2) <= SkiArea.ACCESS_OFFSET + 1.0:
						snapped3.append(l.bottom)
	elif tool == TOOL_LIFTS:
		for l: Lift in ski_area.lifts:
			stations.append(l.bottom)
			stations.append(l.top)
		for s: Vector2 in _snapped:
			snapped3.append(_ground(s))
	markers.set_stations(stations, snapped3)
	markers.set_start_points(starts, used)
	markers.set_start_areas(areas, active)


func _ground(xz: Vector2) -> Vector3:
	return Vector3(xz.x, heightfield.height_at(xz.x, xz.y), xz.y)


## « gare d'arrivée du Téléski 1 » si le point est une gare existante, sinon "".
func _station_name(p: Vector2) -> String:
	var n: String = ski_area.access_label(p)
	if n == "" and tool == TOOL_PISTES and not waypoints.is_empty() and p == waypoints[0]:
		var l: Lift = ski_area.start_area_lift(p)
		if l != null:
			return "l'aire de départ du %s" % l.name
		var st: Dictionary = ski_area.start_at(p, 2.0)
		if not st.is_empty() and st.get("parent") is Piste:
			return "la piste %s (embranchement)" % (st["parent"] as Piste).name
	return n


## Message d'aimantation pour le dernier point aimanté du brouillon.
func _snap_info(fallback: String) -> String:
	var pts: PackedVector2Array = waypoints if tool == TOOL_PISTES else PackedVector2Array()
	if tool == TOOL_LIFTS:
		if lift_bottom != null:
			pts.append(lift_bottom as Vector2)
		if lift_top != null:
			pts.append(lift_top as Vector2)
	for i: int in range(pts.size() - 1, -1, -1):
		var n: String = _station_name(pts[i])
		if n != "":
			if i == 0:
				return ("Part du %s" % n.trim_prefix("le ")) if n.begins_with("le point") else "Départ accroché à %s" % n
			if i == pts.size() - 1:
				return "Arrivée accrochée à %s" % n
			return "Point accroché à %s" % n
	return fallback


## Rafraîchit la barre (après un déblocage, par exemple).
func refresh() -> void:
	_refresh()


func _refresh() -> void:
	var st: Dictionary = status()
	last_error = String(st.get("error", ""))
	if bar != null:
		bar.show_state(st)
	if lift_sheet_id != 0 and lift_sheet != null:
		lift_sheet.show_info(lift_info(lift_sheet_id))
	state_changed.emit()


func _on_cancel_pressed() -> void:
	if has_draft():
		cancel()
	else:
		select_tool("")
		exit_requested.emit()


func _on_removed(id: int) -> void:
	if id == lift_sheet_id:
		close_lift_sheet()
	if not focus_chain.is_empty():
		set_focus({})
	var v: Node3D = _views.get(id, null)
	if v != null:
		v.queue_free()
		_views.erase(id)
	_update_markers()
