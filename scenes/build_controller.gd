class_name BuildController
extends Node
## Outils de construction des pistes et des remontées.
## - Branché sur Hud.tool_selected (« pistes », « lifts », « » = aucun) et sur CameraRig.tapped.
## - Chaque tap sur la carte devient un point du sol (CameraRig.screen_to_ground), aimanté sur les gares
##   existantes (SkiArea.snap_point) ; le brouillon (Piste / Lift) est recalculé en direct avec son aperçu
##   (PisteView / LiftView) et la barre contextuelle (BuildBar) affiche consigne, mesures, coût, erreurs.
## - confirm() : ajout au domaine, débit de l'argent (refus clair s'il manque de l'argent), vue définitive.
## Toute la logique est accessible par des méthodes publiques (testable sans écran : tap_ground, confirm…).

signal money_changed(amount: int)
signal built(id: int)
signal state_changed
## ✕ Annuler sur un brouillon vide : l'outil doit se fermer (la scène désélectionne le bouton du HUD).
signal exit_requested

const TOOL_PISTES: String = "pistes"
const TOOL_LIFTS: String = "lifts"

var heightfield: Heightfield
var ski_area: SkiArea
var rig: CameraRig
var bar: BuildBar
var markers: BuildMarkers
## Nœud 3D qui reçoit les vues (aperçu puis vues construites).
var world: Node3D

var money: int = 0:
	set(v):
		money = v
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

var _preview: Node3D
var _views: Dictionary = {}           ## id → vue construite
var _snapped: PackedVector2Array = PackedVector2Array()  ## points aimantés du brouillon
var _committing: bool = false          ## vrai pendant confirm() : la vue d'aperçu devient la vue définitive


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
	if rig != null:
		rig.tapped.connect(tap_screen)
	if bar != null:
		bar.confirm_pressed.connect(func() -> void: confirm())
		bar.cancel_pressed.connect(_on_cancel_pressed)
		bar.undo_pressed.connect(undo_point)
		bar.kind_selected.connect(set_lift_kind)
	area.piste_removed.connect(_on_removed)
	area.lift_removed.connect(_on_removed)
	area.piste_added.connect(_on_piste_added)
	area.lift_added.connect(_on_lift_added)


# --- API publique ---------------------------------------------------------------------------------

## Branché sur Hud.tool_selected. Tout autre outil (village, routes…) ferme la construction de pistes.
func select_tool(tool_id: String) -> void:
	var t: String = tool_id if tool_id in [TOOL_PISTES, TOOL_LIFTS] else ""
	if t == tool:
		return
	cancel()
	tool = t
	if bar != null:
		bar.open(tool)
	_update_markers()  # affiche ou retire les anneaux des gares selon l'outil
	_refresh()


## Branché sur CameraRig.tapped : position écran → point du sol.
func tap_screen(screen_pos: Vector2) -> void:
	if tool == "" or rig == null:
		return
	var hit: Variant = rig.screen_to_ground(screen_pos)
	if hit == null:
		return
	var p: Vector3 = hit
	tap_ground(Vector2(p.x, p.z))


## Ajoute un point (plan xz, mètres monde) au tracé en cours, aimanté sur une gare proche.
func tap_ground(xz: Vector2) -> void:
	if tool == "":
		return
	var snapped: Variant = ski_area.snap_point(xz)
	var pt: Vector2 = xz
	if snapped != null:
		pt = snapped
	if tool == TOOL_PISTES:
		waypoints.append(pt)
	elif lift_bottom == null:
		lift_bottom = pt
	else:
		lift_top = pt   # un nouveau tap déplace l'arrivée
	_rebuild_draft()


## Retire le dernier point (piste) ou l'arrivée puis le départ (remontée).
func undo_point() -> void:
	if tool == TOOL_PISTES and not waypoints.is_empty():
		waypoints.remove_at(waypoints.size() - 1)
	elif tool == TOOL_LIFTS:
		if lift_top != null:
			lift_top = null
		elif lift_bottom != null:
			lift_bottom = null
	_rebuild_draft()


## Abandonne le brouillon (supprime l'aperçu) ; l'outil reste actif.
func cancel() -> void:
	waypoints = PackedVector2Array()
	lift_bottom = null
	lift_top = null
	_rebuild_draft()


func set_lift_kind(kind: int) -> void:
	if not Lift.SPECS.has(kind):
		return  # type inconnu : ignoré
	lift_kind = kind
	_rebuild_draft()


func has_draft() -> bool:
	return not waypoints.is_empty() or lift_bottom != null


## Coût du brouillon (0 s'il n'y a rien à construire).
func current_cost() -> int:
	if tool == TOOL_PISTES and draft_piste != null and waypoints.size() >= 2:
		return draft_piste.cost()
	if tool == TOOL_LIFTS and draft_lift != null:
		return draft_lift.cost()
	return 0


## Vrai si le brouillon est valide et payable.
func can_build() -> bool:
	return _draft_valid() and current_cost() <= money


## Construit le brouillon : renvoie l'id créé, ou 0 (last_error explique pourquoi).
func confirm() -> int:
	if not _draft_valid():
		_refresh()
		return 0
	var cost: int = current_cost()
	if cost > money:
		_refresh()
		return 0
	var id: int = 0
	var label: String = ""
	_committing = true
	if tool == TOOL_PISTES:
		id = ski_area.add_piste(draft_piste)
		if id != 0:
			var pv: PisteView = _preview as PisteView
			pv.build(heightfield, draft_piste)   # reconstruit avec l'id et le nom attribués
			pv.commit()
			label = "Piste %s construite" % draft_piste.name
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
	money -= cost
	waypoints = PackedVector2Array()
	lift_bottom = null
	lift_top = null
	_rebuild_draft()
	if bar != null:
		bar.flash_success("%s : −%s" % [label, Hud.format_thousands(cost)])
	built.emit(id)
	return id


## Vue construite pour un id (null si inconnue).
func view_for(id: int) -> Node3D:
	return _views.get(id, null)


func preview_view() -> Node3D:
	return _preview


## État affiché par la barre (consigne, mesures, coût, erreur…) : voir BuildBar.show_state.
func status() -> Dictionary:
	var st: Dictionary = {"difficulty": -1, "cost": -1, "can_undo": has_draft(), "kind": lift_kind}
	var err: String = ""
	var info: String = ""
	if tool == TOOL_PISTES:
		var n: int = waypoints.size()
		if n == 0:
			st["title"] = "Touche le haut de la piste"
			if not ski_area.lifts.is_empty():
				info = "Pars d'une gare d'arrivée : le départ s'y accroche tout seul."
		elif n == 1:
			st["title"] = "Touche plus bas pour tracer"
		else:
			st["title"] = "Continue plus bas, ou construis"
			# La couleur n'a de sens que si la piste descend vraiment.
			st["difficulty"] = draft_piste.difficulty if draft_piste.drop > 0.0 else -1
			st["length"] = draft_piste.length
			st["height"] = draft_piste.drop
			st["cost"] = draft_piste.cost()
			if not draft_piste.is_valid():
				err = draft_piste.errors[0]
		info = _snap_info(info)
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

func _process(_delta: float) -> void:
	if markers != null and rig != null:
		# Épingles de taille constante à l'écran (≈ 3 % de la hauteur), quel que soit le zoom.
		markers.marker_scale = clampf(rig.distance * 0.011, 1.6, 22.0)


func _draft_valid() -> bool:
	if tool == TOOL_PISTES:
		return draft_piste != null and waypoints.size() >= 2 and draft_piste.is_valid()
	if tool == TOOL_LIFTS:
		return draft_lift != null and lift_top != null and draft_lift.is_valid()
	return false


func _rebuild_draft() -> void:
	draft_piste = null
	draft_lift = null
	if tool == TOOL_PISTES and waypoints.size() >= 1:
		draft_piste = Piste.create(heightfield, waypoints)
		ski_area.check_piste(draft_piste)
	elif tool == TOOL_LIFTS and lift_bottom != null and lift_top != null:
		draft_lift = Lift.create(heightfield, lift_kind, lift_bottom as Vector2, lift_top as Vector2)
		ski_area.check_lift(draft_lift)
	_update_preview()
	_refresh()


func _update_preview() -> void:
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
	markers.set_pins(pins)
	var stations: PackedVector3Array = PackedVector3Array()
	var snapped3: PackedVector3Array = PackedVector3Array()
	if tool != "":
		for l: Lift in ski_area.lifts:
			stations.append(l.bottom)
			stations.append(l.top)
		for s: Vector2 in _snapped:
			snapped3.append(_ground(s))
	markers.set_stations(stations, snapped3)


func _ground(xz: Vector2) -> Vector3:
	return Vector3(xz.x, heightfield.height_at(xz.x, xz.y), xz.y)


## « gare d'arrivée du Téléski 1 » si le point est une gare existante, sinon "".
func _station_name(p: Vector2) -> String:
	return ski_area.access_label(p)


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
			var what: String = "Départ" if i == 0 else "Arrivée" if i == pts.size() - 1 else "Point"
			return "%s accroché à %s" % [what, n]
	return fallback


func _refresh() -> void:
	var st: Dictionary = status()
	last_error = String(st.get("error", ""))
	if bar != null:
		bar.show_state(st)
	state_changed.emit()


func _on_cancel_pressed() -> void:
	if has_draft():
		cancel()
	else:
		select_tool("")
		exit_requested.emit()


func _on_removed(id: int) -> void:
	var v: Node3D = _views.get(id, null)
	if v != null:
		v.queue_free()
		_views.erase(id)
	_update_markers()
