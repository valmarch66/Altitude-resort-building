extends RefCounted
## Étape 2 : outil de construction (BuildController), simulé sans écran par ses méthodes publiques.

var runner: Object
var _hf: Heightfield = null


func _h() -> Heightfield:
	if _hf == null:
		_hf = Heightfield.new(Heightfield.DEFAULT_SIZE, Heightfield.DEFAULT_CELL, 7)
	return _hf


## Point sur l'axe du secteur central, à d m (horizontaux) au-dessus du pied du versant, décalé de
## side m en x. Repères : Heightfield.difficulty_band (vert ≈ 30–450, bleu ≈ 620–1030…).
func _up(d: float, side: float = 0.0) -> Vector2:
	return _h().fall_line(d) + Vector2(side, 0.0)


## Contrôleur prêt à l'emploi (sans caméra ni barre), avec le relevé des signaux.
func _make(money: int = 60000) -> Dictionary:
	var world: Node3D = Node3D.new()
	(runner as SceneTree).root.add_child(world)
	var area: SkiArea = SkiArea.new(_h())
	var bc: BuildController = BuildController.new()
	world.add_child(bc)
	bc.setup(_h(), area, null, world)
	var log: Dictionary = {"money": [], "built": []}
	bc.money_changed.connect(func(a: int) -> void: (log["money"] as Array).append(a))
	bc.built.connect(func(id: int) -> void: (log["built"] as Array).append(id))
	bc.money = money
	return {"bc": bc, "area": area, "world": world, "log": log}


## Télésiège du fond de la combe jusqu'à mi-pente (v = 0,62) : les pistes partent de ses départs.
func _chair(area: SkiArea) -> Lift:
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(360))
	area.add_lift(l)
	return l


func _top(l: Lift) -> Vector2:
	return Vector2(l.top.x, l.top.z)


func _done(ctx: Dictionary) -> void:
	(ctx["world"] as Node3D).queue_free()


func test_piste_valid_builds_and_debits() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var l: Lift = _chair(area)
	bc.select_tool("pistes")
	runner.check(String(bc.status()["title"]).contains("cercle de départ"), "consigne initiale : %s" % bc.status()["title"])
	bc.tap_ground(_top(l) + Vector2(10.0, 10.0))   # un départ : le tracé automatique (verte) se fait seul
	runner.check(bc.draft_piste != null and bc.draft_piste.difficulty == Piste.Difficulty.GREEN, "tracé automatique vert")
	runner.check(bc.preview_view() is PisteView, "aperçu de piste affiché")
	runner.check(bc.can_build(), "piste valide et payable : %s" % bc.last_error)
	runner.check(bc.last_error == "", "aucun message d'erreur")
	var cost: int = bc.current_cost()
	runner.check(cost > 0 and cost == bc.draft_piste.cost(), "coût affiché = coût de la simulation (%d)" % cost)
	var id: int = bc.confirm()
	runner.check(id > 0, "piste construite (id %d)" % id)
	runner.check(area.pistes.size() == 1 and area.get_piste(id) != null, "piste ajoutée au domaine")
	runner.check(bc.money == 60000 - cost, "argent débité (%d)" % bc.money)
	var log: Dictionary = ctx["log"]
	runner.check((log["money"] as Array).back() == 60000 - cost, "signal money_changed émis avec le nouveau solde")
	runner.check((log["built"] as Array).back() == id, "signal built(id) émis")
	runner.check(bc.view_for(id) is PisteView, "la vue d'aperçu devient la vue définitive")
	runner.check(bc.preview_view() == null and bc.waypoints.is_empty(), "brouillon remis à zéro, outil prêt pour une autre piste")
	runner.check(bc.tool == "pistes", "l'outil reste actif")
	_done(ctx)


func test_piste_invalid_refused_with_message() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var l: Lift = _chair(ctx["area"])
	bc.select_tool("pistes")
	bc.drag_begin((ctx["area"] as SkiArea).start_points(l)[1])   # tracé à la main depuis un départ
	bc.tap_ground(_up(360) + Vector2(0.0, -200.0))   # vers le haut : la piste remonte
	runner.check(bc.preview_view() is PisteView, "aperçu affiché même invalide")
	runner.check(not bc.can_build(), "tracé qui monte : construction impossible")
	runner.check(bc.last_error != "", "message d'erreur en français : %s" % bc.last_error)
	runner.check(bc.confirm() == 0, "confirm() refuse")
	runner.check(bc.money == 60000 and (ctx["area"] as SkiArea).pistes.is_empty(), "rien débité, rien ajouté")
	_done(ctx)


func test_too_expensive_refused() -> void:
	var ctx: Dictionary = _make(1000)
	var bc: BuildController = ctx["bc"]
	var l: Lift = _chair(ctx["area"])
	bc.select_tool("pistes")
	bc.tap_ground(_top(l))
	runner.check(bc.draft_piste.is_valid(), "tracé valide")
	runner.check(not bc.can_build(), "trop cher : bouton désactivé")
	runner.check(bc.last_error.contains("argent"), "refus clair : %s" % bc.last_error)
	runner.check(bool(bc.status().get("too_expensive", false)), "coût signalé comme trop élevé")
	runner.check(bc.confirm() == 0 and bc.money == 1000, "confirm() refuse, argent intact")
	runner.check((ctx["area"] as SkiArea).pistes.is_empty(), "rien ajouté au domaine")
	_done(ctx)


func test_undo_and_cancel() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var l: Lift = _chair(ctx["area"])
	bc.select_tool("pistes")
	bc.drag_begin((ctx["area"] as SkiArea).start_points(l)[0])
	for d: float in [210.0, 120.0]:
		bc.tap_ground(_up(d))
	bc.undo_point()
	runner.check(bc.waypoints.size() == 2, "annuler le dernier point (%d points)" % bc.waypoints.size())
	var preview: Node3D = bc.preview_view()
	bc.cancel()
	runner.check(bc.preview_view() == null and preview.is_queued_for_deletion(), "annuler supprime l'aperçu")
	runner.check(not bc.has_draft() and bc.money == 60000, "brouillon vide, argent intact")
	bc.tap_ground(_top(l))
	bc.select_tool("")
	runner.check(bc.tool == "" and not bc.has_draft(), "fermer l'outil abandonne le brouillon")
	bc.select_tool("village")
	runner.check(bc.tool == "", "les autres outils ne déclenchent pas le tracé")
	bc.tap_ground(_up(400))
	runner.check(not bc.has_draft(), "sans outil, un tap ne fait rien")
	_done(ctx)


func test_lift_valid_moves_top_and_snaps() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	bc.select_tool("lifts")
	bc.set_lift_kind(Lift.Kind.TBAR)
	bc.tap_ground(_up(20))
	runner.check(bc.preview_view() == null and String(bc.status()["title"]).contains("haut"), "départ posé, on attend l'arrivée")
	bc.tap_ground(_up(210))
	bc.tap_ground(_up(330))   # nouveau tap : l'arrivée se déplace
	runner.check(bc.lift_top == _up(330) and bc.lift_bottom == _up(20), "un nouveau tap déplace l'arrivée")
	runner.check(bc.preview_view() is LiftView, "aperçu de remontée")
	runner.check(bc.can_build(), "téléski valide : %s" % bc.last_error)
	bc.time_scale = 2.0
	runner.check(is_equal_approx((bc.preview_view() as LiftView).time_scale, 2.0), "time_scale transmis à l'aperçu")
	var cost: int = bc.current_cost()
	var id: int = bc.confirm()
	runner.check(id > 0 and area.lifts.size() == 1, "téléski construit")
	runner.check(bc.money == 60000 - cost, "argent débité (%d)" % bc.money)
	bc.time_scale = 3.0
	runner.check(is_equal_approx((bc.view_for(id) as LiftView).time_scale, 3.0), "time_scale transmis aux remontées construites")
	# Aimantation : un départ de piste touché près de la gare d'arrivée s'accroche à sa sortie.
	var top: Vector2 = Vector2(area.lifts[0].top.x, area.lifts[0].top.z)
	bc.select_tool("pistes")
	bc.tap_ground(top + Vector2(18.0, 15.0))
	runner.check(area.start_area_lift(bc.waypoints[0]) == area.lifts[0], "départ de piste pris dans l'aire de départ de la gare")
	runner.check(String(bc.status()["info"]).contains("Téléski 1"), "aimantation annoncée : %s" % bc.status()["info"])
	# La vue disparaît si la remontée est démolie.
	area.remove(id)
	runner.check(bc.view_for(id) == null, "vue retirée à la démolition")
	_done(ctx)


func test_lift_invalid_and_kind_switch() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	bc.select_tool("lifts")
	bc.set_lift_kind(Lift.Kind.TBAR)
	bc.tap_ground(_up(20))
	bc.tap_ground(_up(980))
	runner.check(not bc.can_build() and bc.last_error != "", "téléski trop long refusé : %s" % bc.last_error)
	runner.check(bc.confirm() == 0 and bc.money == 60000, "rien débité")
	bc.set_lift_kind(Lift.Kind.CHAIR)
	runner.check(bc.can_build(), "en télésiège, le même tracé devient valide : %s" % bc.last_error)
	bc.undo_point()
	runner.check(bc.lift_top == null and bc.lift_bottom != null and bc.preview_view() == null, "annuler retire l'arrivée")
	_done(ctx)


## Choix de la couleur dans la barre : le tracé automatique suit (verte puis noire depuis le même
## télésiège) ; les départs numérotés sont affichés (4 pour un télésiège).
func test_color_choice_reroutes() -> void:
	var ctx: Dictionary = _make(200000)
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var markers: BuildMarkers = BuildMarkers.new()
	(ctx["world"] as Node3D).add_child(markers)
	bc.markers = markers
	# Télésiège jusqu'en haut de la bande rouge du secteur central : bleue, rouge et noire en partent.
	var top_d: float = Heightfield.difficulty_band(Piste.Difficulty.RED, Heightfield.Lane.CENTER).y - 130.0
	var l: Lift = Lift.create(_h(), Lift.Kind.CHAIR, _up(20), _up(top_d))
	area.add_lift(l)
	bc.select_tool("pistes")
	runner.check(markers.area_count() == 1 and markers.start_count() == 0, "une aire de départ affichée, plus de départs numérotés (%d)" % markers.area_count())
	var got: Dictionary = {}
	for i: int in 4:
		bc.cancel()
		bc.set_piste_color(Piste.Difficulty.BLUE)
		bc.tap_ground(area.start_points(l)[i])
		if bc.draft_piste != null and bc.draft_piste.is_valid() and bc.draft_piste.difficulty == Piste.Difficulty.BLUE:
			if not got.has("blue"):
				got["blue_start"] = i
			got["blue"] = true
		bc.set_piste_color(Piste.Difficulty.BLACK)   # même départ : nouveau tracé
		if bc.draft_piste != null and bc.draft_piste.is_valid() and bc.draft_piste.difficulty == Piste.Difficulty.BLACK:
			got["black"] = true
		elif bc.route_error != "":
			runner.check(bc.last_error == bc.route_error, "échec expliqué dans la barre : %s" % bc.last_error)
	runner.check(got.has("blue") and got.has("black"), "bleue et noire depuis le même télésiège (%s)" % [got.keys()])
	# Toucher sur un départ reçu comme un glisser très court (écran tactile) : tracé automatique quand même.
	bc.cancel()
	bc.set_piste_color(Piste.Difficulty.BLUE)
	var s0: Vector2 = area.start_points(l)[int(got.get("blue_start", 1))]   # un départ d'où la bleue passe
	bc.drag_begin(s0)
	bc.drag_end_ground(s0 + Vector2(3.0, 2.0))
	runner.check(bc.waypoints.size() > 2 and not bc.auto_route.is_empty(), "toucher bref sur un départ : tracé automatique (%d points)" % bc.waypoints.size())
	bc.tap_ground(_up(210) + Vector2(400.0, 0.0))
	runner.check(bc.waypoints.size() >= 1, "toucher loin : nouvelle arrivée tentée sans planter")
	_done(ctx)


## Lot V : « Annuler » pendant 10 s après une construction, remboursement complet.
func test_undo_last_build_refunds_fully() -> void:
	var ctx: Dictionary = _make()
	var bc: BuildController = ctx["bc"]
	var area: SkiArea = ctx["area"]
	var l: Lift = _chair(area)
	bc.select_tool("pistes")
	bc.tap_ground(_top(l) + Vector2(10.0, 10.0))
	var id: int = bc.confirm()
	runner.check(id > 0 and bc.can_undo_build(), "construction annulable juste après")
	var refund: int = bc.undo_last_build()
	runner.check(refund > 0 and bc.money == 60000, "remboursement complet (%d, solde %d)" % [refund, bc.money])
	runner.check(area.get_piste(id) == null, "piste retirée")
	runner.check(bc.undo_last_build() == -1, "pas de deuxième annulation")
	bc.last_build = {"kind": "piste", "id": 1, "cost": 10, "until_ms": Time.get_ticks_msec() - 1}
	runner.check(not bc.can_undo_build(), "délai de 10 s dépassé : plus annulable")
	_done(ctx)


func test_short_placement_reasons() -> void:
	runner.check(BuildController.short_reason("Terrain trop pentu ici (22°) : choisis un endroit plus plat.") == "Trop raide", "pente")
	runner.check(BuildController.short_reason("Hors de la zone du village : rapproche-toi des autres bâtiments.") == "Hors zone", "zone")
	runner.check(BuildController.short_reason("La place est déjà prise par : Chalet.") == "Place occupée", "occupée")
	runner.check(BuildController.short_reason("Sur la rue principale : décale le bâtiment au bord de la rue.") == "Sur la route", "route")
	runner.check(BuildController.short_reason("Trop loin de la station : rapproche-la du village (moins de 300 m).") == "Trop loin de la station", "loin")


func test_feature_tips_once() -> void:
	var t: FeatureTips = FeatureTips.new()
	t.save_path = ""
	(runner as SceneTree).root.add_child(t)
	runner.check(t.show_once("city"), "astuce nouvelle")
	runner.check(t.current() == "city" and t.was_seen("city"), "astuce affichée")
	runner.check(not t.show_once("city"), "jamais deux fois")
	runner.check(t.show_once("customize") and t.current() == "city", "la suivante attend son tour")
	t.dismiss()
	runner.check(not t.show_once("inconnue"), "astuce inconnue ignorée")
	t.queue_free()
