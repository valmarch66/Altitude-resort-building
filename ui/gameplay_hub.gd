class_name GameplayHub
extends Node
## Activités de l'étape 13 (lot U), branchées d'un seul appel depuis main.gd (_setup_gameplay) :
##  - dameuse pilotée le soir (bilan ou feuille Activités) : GroomerDrive + GroomerDriveView + DriveHud ;
##  - hélicoptère : blessés à secourir (bouton SOS posé sur le repère), héliport et héliski ;
##  - courses au stade : RaceView (coureurs animés) + RacePanel (chrono, classement, recette),
##    lancée par le joueur ou automatiquement le jour de la « Coupe régionale de géant » ;
##  - missions du jour et succès (DailyMissions) avec récompenses ;
##  - gains hors ligne au retour (« Pendant ton absence : +X », 8 h au plus).
## L'état persistant est GameplayState (clé facultative « gameplay » de la sauvegarde).

signal changed                          ## état modifié : sauvegarde à prévoir
signal chains_requested                 ## étape 14 : ouvrir le panneau « Enseignes » (main)

const CUP_HOUR: float = 13.0
const MISSION_REFRESH: float = 1.0

var state: GameplayState = GameplayState.new()
var sim: ResortSim
var area: SkiArea
var village: Village
var rig: CameraRig
var hud: Hud
var toast: RewardToast
var day_report: DayReport
var hide_nodes: Array[Node3D] = []
var speed_source: Callable = Callable()       ## () -> int
var title_open: Callable = Callable()         ## () -> bool
var per_minute_source: Callable = Callable()  ## () -> float (€/min récents de la station)
var world_sites_source: Callable = Callable() ## () -> int
var chains_source: Callable = Callable()      ## () -> {brands, outlets, net} (étape 14, enseignes du groupe)
var career: bool = true

var activities: ActivitiesPanel
var race_panel: RacePanel
var heli_view: HelicopterView
var race_view: RaceView
var _layer: CanvasLayer
var _ui: Control
var _dock: Button
var _badge: Label
var _sos: Button
var _drive: GroomerDrive
var _drive_view: GroomerDriveView
var _drive_hud: DriveHud
var _hidden: Array[CanvasLayer] = []
var _hidden3d: Array[Node3D] = []
var _last_minute: float = -1.0
var _mission_t: float = 0.0
var _offline_pending: int = 0
var _offline_away_s: int = 0
var _saved_target: Vector3 = Vector3.ZERO
var _saved_distance: float = 0.0
var _race_elapsed: float = 0.0
var _race_done: int = 0
var _tool: String = ""


func setup(p: Dictionary, saved: Dictionary) -> void:
	sim = p["sim"]
	area = sim.ski_area
	village = p.get("village") as Village
	rig = p["rig"]
	hud = p["hud"]
	toast = p["toast"]
	day_report = p.get("day_report") as DayReport
	speed_source = p.get("speed", Callable())
	title_open = p.get("title_open", Callable())
	per_minute_source = p.get("per_minute", Callable())
	world_sites_source = p.get("world_sites", Callable())
	chains_source = p.get("chains", Callable())
	career = bool(p.get("career", true))
	for n: Variant in p.get("hide_nodes", []):
		if n is Node3D:
			hide_nodes.append(n as Node3D)
	state.load_dict(saved)
	state.heli.set_base(sim.village_point())
	state.ensure_day(sim.clock.day)
	sim.activity_reasons = func() -> Array: return state.heli.satisfaction_reasons()
	sim.day_started.connect(_on_day_started)
	heli_view = HelicopterView.new()
	heli_view.name = "Helicopter"
	add_child(heli_view)
	heli_view.setup(state.heli, area.heightfield)
	race_view = RaceView.new()
	race_view.name = "Race"
	add_child(race_view)
	race_view.racer_started.connect(_on_racer_started)
	race_view.racer_finished.connect(_on_racer_finished)
	race_view.race_finished.connect(_on_race_finished)
	activities = ActivitiesPanel.new()
	activities.data_source = activity_data
	add_child(activities)
	activities.drive_requested.connect(start_drive)
	activities.build_pad_requested.connect(build_pad)
	activities.heliski_requested.connect(start_heliski)
	activities.race_requested.connect(func() -> void: start_race(false))
	activities.chains_requested.connect(func() -> void: chains_requested.emit())
	race_panel = RacePanel.new()
	add_child(race_panel)
	race_panel.closed.connect(_restore_camera)
	if day_report != null and day_report.has_signal("drive_requested"):
		day_report.connect("drive_requested", start_drive)
	hud.tool_selected.connect(func(id: String) -> void: _tool = id)
	sim.day_ended.connect(func(_r: Dictionary) -> void: _tool = "")
	var bc: BuildController = p.get("build") as BuildController
	if bc != null:
		bc.exit_requested.connect(func() -> void: _tool = "")
		bc.built.connect(func(_id: int) -> void: note_built())
	_build_ui()
	_roll_missions()
	# Gains hors ligne : calculés au chargement, annoncés quand l'écran d'accueil est fermé.
	if career and state.last_seen_unix > 0:
		var away: int = int(Time.get_unix_time_from_system()) - state.last_seen_unix
		_offline_pending = ResortGroup.offline_income(_per_minute(), away)
		_offline_away_s = away


func to_dict() -> Dictionary:
	# Horodatage arrondi à 5 min : la sauvegarde automatique ne réécrit pas à chaque seconde.
	state.last_seen_unix = int(Time.get_unix_time_from_system()) / 300 * 300
	return state.to_dict()


func _per_minute() -> float:
	var v: float = float(per_minute_source.call()) if per_minute_source.is_valid() else 0.0
	if v <= 0.0 and not sim.economy.history.is_empty():
		v = float(sim.economy.history[-1].get("profit", 0)) / ResortGroup.DAY_MINUTES
	return v


func _title_is_open() -> bool:
	return title_open.is_valid() and bool(title_open.call())


func is_driving() -> bool:
	return _drive != null


# --- Boucle -------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null:
		return
	if _offline_pending > 0 and not _title_is_open():
		_grant_offline()
	if _drive != null:
		_update_drive(delta)
		return
	var spd: int = int(speed_source.call()) if speed_source.is_valid() else 1
	var now: float = sim.clock.minutes
	if _last_minute < 0.0 or now < _last_minute:
		_last_minute = now
	var elapsed: float = now - _last_minute
	if elapsed >= 1.0:
		_last_minute = now
		if sim.present() > 4 and not _title_is_open():
			state.heli.roll_incident(elapsed, sim.clock.is_open(), _incident_spot)
	state.heli.advance(delta * float(spd), now, sim.economy)
	_read_heli_event()
	_maybe_cup_race()
	if race_view.running:
		_update_race_live(delta)
	_mission_t -= delta
	if _mission_t <= 0.0:
		_mission_t = MISSION_REFRESH
		_evaluate_missions()
	_update_ui()


func _incident_spot() -> Dictionary:
	var ps: Array[Piste] = sim.linked_pistes()
	var cand: Array[Piste] = []
	for p: Piste in ps:
		if not sim.is_piste_closed(p.id) and p.path.size() > 8:
			cand.append(p)
	if cand.is_empty():
		return {}
	var rng: SimRng = state.heli.rng
	var pp: Piste = cand[rng.range_int(0, cand.size() - 1)]
	var i: int = rng.range_int(pp.path.size() / 5, pp.path.size() * 4 / 5)
	return {"pos": pp.path[i], "piste": pp.name}


func _on_day_started(d: int) -> void:
	state.heli.start_day()
	state.ensure_day(d)
	_roll_missions()
	changed.emit()


func _station_size() -> float:
	return clampf(float(sim.expected_visitors()) / 60.0, 1.0, 12.0)


func _has_stadium() -> bool:
	return _stadium() != null


func _stadium() -> SpecialZone:
	for z: SpecialZone in area.zones:
		if z.kind == SpecialZone.Kind.GS_STADIUM and area.get_piste(z.piste_id) != null:
			return z
	return null


func _roll_missions() -> void:
	state.missions.roll(sim.clock.day, _station_size(), {"has_pad": state.heli.has_pad, "has_stadium": _has_stadium(),
		"has_brand": int(_chains().get("brands", 0)) > 0})


func _facts() -> Dictionary:
	var ws: int = int(world_sites_source.call()) if world_sites_source.is_valid() else 0
	return state.facts({"visitors_today": sim.visitors_today(), "income_today": sim.economy.income_total(),
		"satisfaction": sim.satisfaction() if sim.visitors_today() > 0 else 0, "has_stadium": _has_stadium(),
		"days": sim.clock.day, "world_sites": ws, "built_today": int(state.today.get("built_today", 0)),
		"chain_outlets": int(_chains().get("outlets", 0))})


func _chains() -> Dictionary:
	return chains_source.call() if chains_source.is_valid() else {}


## Étape 14 : une enseigne a ouvert un établissement ("opened") ou acheté une amélioration ("upgraded").
func note_chain(kind: String) -> void:
	state.note("chain_%s_today" % kind)
	_evaluate_missions()
	activities.refresh()
	changed.emit()


func note_built() -> void:
	state.note("built_today")


func _evaluate_missions() -> void:
	var got: Array[Dictionary] = state.missions.evaluate(_facts())
	for g: Dictionary in got:
		var reward: int = int(g["reward"])
		if reward > 0:
			sim.economy.set_money(sim.economy.money + reward)
		toast.show_message("MISSION RÉUSSIE" if String(g["kind"]) == "mission" else "SUCCÈS DÉBLOQUÉ", String(g["title"]), reward)
	if not got.is_empty():
		activities.refresh()
		changed.emit()


func _grant_offline() -> void:
	var amount: int = _offline_pending
	_offline_pending = 0
	sim.economy.set_money(sim.economy.money + amount)
	var h: int = mini(_offline_away_s, ResortGroup.OFFLINE_CAP_S) / 3600
	var m: int = (mini(_offline_away_s, ResortGroup.OFFLINE_CAP_S) % 3600) / 60
	var dur: String = ("%d h %02d" % [h, m]) if h > 0 else ("%d min" % m)
	var cap: String = " (8 h au plus)" if _offline_away_s > ResortGroup.OFFLINE_CAP_S else ""
	toast.show_message("PENDANT TON ABSENCE", "+%s € en %s%s" % [Hud.format_thousands(amount), dur, cap], amount)
	changed.emit()


## Données de la feuille Activités.
func activity_data() -> Dictionary:
	var f: Dictionary = _facts()
	var ms: Array = []
	for m: Dictionary in state.missions.today:
		ms.append({"title": m["title"], "reward": m["reward"], "done": m["done"], "progress": DailyMissions.progress(m, f)})
	var ach: Array = []
	for a: Dictionary in DailyMissions.ACHIEVEMENTS:
		ach.append({"title": a["title"], "text": a["text"], "reward": a["reward"], "done": state.missions.achieved.has(String(a["id"]))})
	var gp: Array = []
	for p: Piste in sim.linked_pistes():
		gp.append({"id": p.id, "name": p.name, "quality": sim.groom.quality_of(p.id), "difficulty": p.difficulty})
	gp.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["quality"]) < float(b["quality"]))
	var cup: bool = _cup_today()
	return {"missions": ms, "achievements": ach,
		"heli": {"has_pad": state.heli.has_pad, "pad_cost": HelicopterOps.PAD_COST, "heliski_block": state.heli.can_heliski(),
			"heliski_income": HelicopterOps.heliski_income(), "rescues": state.heli.total_rescues},
		"race": {"block": _race_block(cup), "cup": cup, "cost": Competition.CLUB_COST, "best": state.race.best_time},
		"groom": {"evening": _is_evening(), "pistes": gp}, "chains": _chains() if career else {}}


func _is_evening() -> bool:
	return not sim.clock.is_open() and (sim.clock.minutes >= GameClock.CLOSE or sim.clock.is_night())


func _cup_today() -> bool:
	return sim.events.active == ResortEvents.Kind.GS_CUP


func _race_block(cup: bool) -> String:
	if race_view != null and race_view.running:
		return "Course en cours."
	if not sim.clock.is_open():
		return "Les courses ont lieu pendant l'ouverture des pistes."
	return state.race.block_reason(sim.clock.day, _has_stadium(), sim.economy.money, cup)


# --- Hélicoptère ----------------------------------------------------------------------------------------

func build_pad() -> void:
	var r: Rect2 = village.buildable_rect() if village != null else Rect2(sim.village_point().x - 40.0, sim.village_point().z - 40.0, 80.0, 80.0)
	var target: Vector2 = r.position + Vector2(r.size.x * 0.88, r.size.y * 0.15)
	if village != null:
		var b: Building = village.find_spot(BuildingCatalog.TICKETS, target, 0)
		if b != null:
			target = b.xz
	var at: Vector3 = Vector3(target.x, area.heightfield.height_at(target.x, target.y), target.y)
	if not state.heli.build_pad(at, sim.economy):
		toast.show_message("HÉLIPORT", "Il faut %s € pour construire l'héliport." % Hud.format_thousands(HelicopterOps.PAD_COST))
		return
	_roll_missions()
	toast.show_message("HÉLIPORT", "Héliport construit : l'héliski est ouvert !")
	rig.focus_on(at, minf(rig.distance, 380.0), 0.8)
	activities.refresh()
	changed.emit()


func start_heliski() -> void:
	var why: String = state.heli.can_heliski()
	if why != "":
		toast.show_message("HÉLISKI", why)
		return
	var top: Vector3 = area.heightfield.summit_position()
	state.heli.start_heliski(top)
	toast.show_message("HÉLISKI", "Décollage ! %d skieurs vers le sommet." % HelicopterOps.HELISKI_GROUP)


func dispatch_rescue() -> void:
	if state.heli.dispatch_rescue():
		toast.show_message("SECOURS", "L'hélicoptère décolle vers la piste %s." % String(state.heli.incident.get("piste", "")))


func _read_heli_event() -> void:
	var e: Dictionary = state.heli.last_event
	if e.is_empty():
		return
	state.heli.last_event = {}
	match String(e["kind"]):
		"incident":
			toast.show_message("SKIEUR BLESSÉ", "Sur la piste %s : touche SOS pour envoyer l'hélicoptère." % String(e["piste"]))
		"rescued":
			toast.show_message("SECOURS RÉUSSI", "Blessé pris en charge en %d min. Les clients sont rassurés." % int(e["minutes"]))
			changed.emit()
		"expired":
			toast.show_message("SECOURS", "Le blessé de la piste %s a attendu trop longtemps." % String(e["piste"]))
		"heliski":
			changed.emit()


# --- Course -------------------------------------------------------------------------------------------

func _maybe_cup_race() -> void:
	if not _cup_today() or race_view.running or _title_is_open() or state.race.day == sim.clock.day:
		return
	if sim.clock.hour() >= CUP_HOUR and sim.clock.is_open() and _has_stadium():
		toast.show_message("COUPE DE GÉANT", "La course commence au stade !")
		start_race(true)


func start_race(cup: bool) -> void:
	cup = cup or _cup_today()
	var why: String = _race_block(cup)
	if why != "":
		toast.show_message("COURSE", why)
		return
	var z: SpecialZone = _stadium()
	var p: Piste = area.get_piste(z.piste_id)
	var race: Dictionary = state.race.start(sim.clock.day, int(sim.clock.minutes) + 13, cup, true,
		float(z.to_i - z.from_i) * Piste.SAMPLE_STEP, sim.economy)
	if race.is_empty():
		return
	state.note("races_today")
	_saved_target = rig.target
	_saved_distance = rig.distance
	var mid: Vector3 = p.path[clampi((z.from_i + z.to_i) / 2, 0, p.path.size() - 1)]
	rig.focus_on(mid, 200.0, 0.9)
	_race_done = 0
	race_view.start(race, p.path, z.from_i, z.to_i, area.heightfield)


func _on_racer_started(_i: int) -> void:
	_race_elapsed = 0.0


func _on_racer_finished(_i: int) -> void:
	_race_done += 1


func _update_race_live(delta: float) -> void:
	var i: int = race_view.current_racer()
	if i < 0:
		return
	var racers: Array = state.race.race["racers"]
	var r: Dictionary = racers[i]
	var t: float = float(r["time"])
	var shown: float = t * race_view.progress()
	var leader: String = ""
	var best: float = INF
	for k: int in racers.size():
		var rk: Dictionary = racers[k]
		if int(rk["bib"]) < int(r["bib"]) or (int(rk["bib"]) == int(r["bib"]) and race_view.progress() >= 1.0):
			if float(rk["time"]) < best:
				best = float(rk["time"])
				leader = "%s %s" % [String(rk["name"]), Competition.time_text(float(rk["time"]))]
	race_panel.show_live(String(state.race.race["title"]), r, shown, _race_done, racers.size(), leader)
	_race_elapsed += delta


func _on_race_finished() -> void:
	var z: SpecialZone = _stadium()
	var pos: Vector3 = sim.village_point()
	if z != null:
		var p: Piste = area.get_piste(z.piste_id)
		if p != null:
			pos = p.path[mini(z.to_i, p.path.size() - 1)]
	state.race.finish(sim.present(), sim.economy, sim.events, pos)
	race_panel.show_ranking(state.race.race)
	changed.emit()


func _restore_camera() -> void:
	if _saved_distance > 0.0:
		rig.focus_on(_saved_target, _saved_distance, 0.7)
		_saved_distance = 0.0


# --- Dameuse pilotée ------------------------------------------------------------------------------------

func start_drive(piste_id: int) -> void:
	if _drive != null:
		return
	var p: Piste = area.get_piste(piste_id)
	var d: GroomerDrive = GroomerDrive.new()
	if p == null or not d.setup(p):
		return
	_drive = d
	_drive_view = GroomerDriveView.new()
	_drive_view.name = "GroomerDrive"
	add_child(_drive_view)
	_drive_view.setup(d, area.heightfield)
	_hide_ui()
	_drive_hud = DriveHud.new()
	add_child(_drive_hud)
	_drive_hud.stop_requested.connect(_finish_drive)
	_drive_hud.done_pressed.connect(_end_drive)


func _update_drive(delta: float) -> void:
	if _drive.finished:
		return
	var alive: bool = _drive.step(minf(delta, 0.1), _drive_hud.input_vector())
	_drive_hud.show_status(_drive.piste_name, _drive.time_left, _drive.coverage(), _drive.score(), _drive.on_piste())
	if not alive:
		_finish_drive()


func _finish_drive() -> void:
	if _drive == null or _drive.finished:
		return
	var prev_best: int = state.best_groom_score
	var r: Dictionary = _drive.finish(sim.groom)
	r["record"] = int(r["score"]) > prev_best and prev_best > 0
	state.note_groom(r)
	_drive_hud.show_result(r)
	_evaluate_missions()
	changed.emit()


func _end_drive() -> void:
	if _drive_hud != null:
		_drive_hud.queue_free()
		_drive_hud = null
	if _drive_view != null:
		_drive_view.queue_free()
		_drive_view = null
	_drive = null
	_restore_ui()
	rig.camera.make_current()
	if day_report != null and day_report.is_open():
		day_report.set_staff_info(sim.staff_info())


func _hide_ui() -> void:
	_hidden.clear()
	_hidden3d.clear()
	for n3: Node3D in hide_nodes:
		if is_instance_valid(n3) and n3.visible:
			n3.visible = false
			_hidden3d.append(n3)
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var l: CanvasLayer = n as CanvasLayer
		if l == null or not l.visible or l is DriveHud:
			continue
		l.visible = false
		_hidden.append(l)


func _restore_ui() -> void:
	for l: CanvasLayer in _hidden:
		if is_instance_valid(l):
			l.visible = true
	_hidden.clear()
	for n3: Node3D in _hidden3d:
		if is_instance_valid(n3):
			n3.visible = true
	_hidden3d.clear()


# --- Interface flottante : bouton Activités et SOS ------------------------------------------------------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "GameplayUI"
	_layer.layer = 6
	add_child(_layer)
	_ui = Control.new()
	_ui.theme = AltitudeTheme.build(true)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_ui)
	_dock = Button.new()
	_dock.name = "ActivitiesButton"
	_dock.theme_type_variation = "RoundButton"
	_dock.focus_mode = Control.FOCUS_NONE
	_dock.custom_minimum_size = Vector2(52, 52)
	_dock.tooltip_text = "Activités : missions, hélicoptère, courses, dameuse"
	_dock.pressed.connect(activities.open_panel)
	_ui.add_child(_dock)
	var icon: ActivityIcon = ActivityIcon.new()
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dock.add_child(icon)
	_badge = Label.new()
	_badge.theme_type_variation = "StrongLabel"
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.add_theme_color_override("font_color", AltitudeTheme.CREAM)
	_badge.add_theme_font_size_override("font_size", 12)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = AltitudeTheme.ALPINE_RED
	sb.set_corner_radius_all(10)
	_badge.add_theme_stylebox_override("normal", sb)
	_badge.size = Vector2(20, 20)
	_badge.position = Vector2(36, -4)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_child(_badge)
	_sos = Button.new()
	_sos.name = "SosButton"
	_sos.text = "SOS"
	_sos.theme_type_variation = "BrassButton"
	_sos.focus_mode = Control.FOCUS_NONE
	_sos.custom_minimum_size = Vector2(64, 44)
	_sos.add_theme_color_override("font_color", AltitudeTheme.CREAM)
	var ssb: StyleBoxFlat = StyleBoxFlat.new()
	ssb.bg_color = AltitudeTheme.ALPINE_RED
	ssb.set_corner_radius_all(22)
	ssb.border_color = AltitudeTheme.CREAM
	ssb.set_border_width_all(2)
	for st: String in ["normal", "hover", "pressed"]:
		_sos.add_theme_stylebox_override(st, ssb)
	_sos.visible = false
	_sos.pressed.connect(dispatch_rescue)
	_ui.add_child(_sos)


func _update_ui() -> void:
	var u: float = AltitudeTheme.units_per_pt(get_viewport())
	var vis: Rect2 = get_viewport().get_visible_rect()
	_ui.position = vis.position
	_ui.scale = Vector2(u, u)
	_ui.size = vis.size / u
	var hud_on: bool = hud.visible and not _title_is_open()
	var busy_tool: bool = _tool != ""
	_dock.visible = hud_on and not busy_tool
	var ins: Vector4 = AltitudeTheme.safe_insets_pt()
	var bottom: float = hud.bottom_reserved_px() / u
	_dock.position = Vector2(_ui.size.x - ins.z - 52.0 - 12.0, _ui.size.y - bottom - 52.0 - 14.0)
	_dock.size = Vector2(52, 52)
	var left: int = DailyMissions.PER_DAY - state.missions.done_count()
	_badge.visible = left > 0 and not state.missions.today.is_empty()
	_badge.text = str(left)
	var mp: Vector3 = heli_view.marker_point()
	var show_sos: bool = hud_on and mp != Vector3.INF and rig.camera != null and not rig.camera.is_position_behind(mp)
	_sos.visible = show_sos
	if show_sos:
		var sp: Vector2 = (rig.camera.unproject_position(mp) - vis.position) / u
		_sos.size = _sos.get_combined_minimum_size()
		var lo: Vector2 = Vector2(8.0, hud.top_reserved_px() / u + 4.0)
		var hi: Vector2 = Vector2(_ui.size.x - _sos.size.x - 8.0, _ui.size.y - bottom - _sos.size.y - 8.0)
		_sos.position = (sp - Vector2(_sos.size.x * 0.5, _sos.size.y + 6.0)).clamp(lo, hi.max(lo))


## Pictogramme du bouton Activités : drapeau de course sur un sommet.
class ActivityIcon extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var mount: PackedVector2Array = PackedVector2Array([c + Vector2(-14, 10), c + Vector2(-3, -6), c + Vector2(3, 2),
			c + Vector2(8, -3), c + Vector2(15, 10)])
		draw_colored_polygon(mount, AltitudeTheme.INK)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -6), c + Vector2(-6.5, -1), c + Vector2(-3, -2.5), c + Vector2(0.5, -1.5)]), AltitudeTheme.SNOW_WHITE)
		draw_line(c + Vector2(-3, -6), c + Vector2(-3, -16), AltitudeTheme.INK, 1.6)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-2.5, -16), c + Vector2(7, -13), c + Vector2(-2.5, -10)]), AltitudeTheme.ALPINE_RED)
