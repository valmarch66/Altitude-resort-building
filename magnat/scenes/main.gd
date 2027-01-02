extends Node
## Assemblage : simulation, carte 3D, caméra, interface, écran titre, sauvegarde automatique.

const DAYS_PER_SEC: Array[float] = [0.0, 0.75, 2.4]
## Part « été » du décor selon le mois (0 = janvier) : neige partout l'hiver, prairies de juin à septembre.
const SUMMER_BY_MONTH: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.55, 1.0, 1.0, 1.0, 1.0, 0.55, 0.0, 0.0]

var game: Game
var view: StationView
var rig: CameraRig
var hud: Hud
var layer: CanvasLayer
var title: Control
var build_mode: BuildMode
var _compose_tilt: float = 0.0   ## inclinaison ajoutée pendant la composition d'un projet
var guide: Guide   ## parcours guidé du Hameau (ui/guide.gd)
var _acc: float = 0.0
var _save_cd: float = 25.0
var _focused: int = -1
var _orbit: bool = true
var _summer: float = 0.0
var _saved_at: float = 0.0
## Absence : 2 jours de jeu par heure réelle, plafonnés à un mois.
const OFFLINE_DAYS_PER_HOUR: float = 2.0
const OFFLINE_MAX_DAYS: int = 30


func _ready() -> void:
	PagesSettings.apply_zoom(get_tree().root, PagesSettings.zoom())
	City.relief = Terrain.height  # la ville du Hameau lit le relief (la simulation ne dépend pas du rendu)
	game = Game.new()
	# On prépare tout de suite la partie qui sera jouée (le Hameau, repris ou neuf) : le village n'est construit qu'une fois,
	# derrière l'écran de chargement, au lieu d'une seconde fois au moment de toucher « Continuer ».
	var loaded: bool = false
	if has_meta("capture_opts"):
		game.new_game()
	else:
		var data: Dictionary = SaveStore.load_data(true)
		_ready_fresh = data.is_empty() or not game.from_dict(data) or game.city == null
		if _ready_fresh:
			game = Game.new()
			game.new_hameau()
		_ready_hameau = true
		_saved_at = 0.0 if _ready_fresh else float(data.get("saved_at", 0.0))
		loaded = not SaveStore.load_data(false).is_empty()
	view = StationView.new()
	add_child(view)
	view.setup(game)
	rig = CameraRig.new()
	rig.min_distance = 38.0
	rig.max_distance = 1300.0
	rig.distance = 340.0
	# Vue 3/4 basse comme Altitude : rasante de près, jamais plongeante à pic (horizon et ciel visibles).
	rig.pitch_near_deg = 13.0
	rig.pitch_far_deg = 36.0
	rig.bounds_min = Vector3(-640.0, -100.0, -1000.0)
	rig.bounds_max = Vector3(640.0, 700.0, 520.0)
	add_child(rig)
	rig.set_height_sampler(Terrain.height)
	rig.obstacle_sampler = func(x: float, z: float) -> float: return view.roof_at(x, z) if view != null and game != null else -INF
	rig.focus_on(Vector3(0.0, 0.0, -90.0), 340.0, 0.0)
	rig.tapped.connect(_on_tap)
	layer = CanvasLayer.new()
	add_child(layer)
	var snd: Sound = Sound.new()
	add_child(snd)
	hud = Hud.new()
	hud.sound = snd
	layer.add_child(hud)
	hud.size = get_viewport().get_visible_rect().size
	hud.setup(game)
	hud.markers.game = game
	hud.markers.view = view
	hud.markers.camera = rig.camera
	hud.focus_building.connect(_on_focus)
	hud.compass.turned.connect(rig.orbit)
	hud.compass.reset.connect(func() -> void: rig.reset_orbit(HOME_YAW if game.city != null else 0.0))
	hud.speed_changed.connect(func(_s: int) -> void: pass)
	hud.set_speed(1)
	build_mode = BuildMode.new()
	hud.add_child(build_mode)
	build_mode.setup(game, view, hud, rig.camera)
	build_mode.compose_view.connect(func(p: int) -> void:
		# Le futur bâtiment reste visible au-dessus de la fiche, vu d'un peu plus haut.
		if p < 0:
			rig.orbit(0.0, -_compose_tilt)
			_compose_tilt = 0.0
			return
		if _compose_tilt == 0.0:
			_compose_tilt = 20.0
			rig.orbit(0.0, _compose_tilt)
		var sp: Dictionary = build_mode.spec()
		var at: Vector2 = game.city.site_center(p, sp)
		var wide: bool = bool(sp.get("wide", false))
		# Vue de la façade : la caméra tourne si elle regarde le bâtiment de dos ou de côté.
		var face: float = float(game.city.partner(p)["rot"]) if wide else build_mode.rot
		var look: float = rig.yaw_deg
		if absf(wrapf(look - face, -180.0, 180.0)) > 50.0:
			rig.orbit(wrapf(face + 28.0 - look, -180.0, 180.0), 0.0)
			look = face + 28.0
		var yaw: float = deg_to_rad(look)
		rig.focus_on(Vector3(at.x, 0.0, at.y) + Vector3(sin(yaw), 0.0, cos(yaw)) * (46.0 if wide else 34.0), 116.0 if wide else 84.0, 0.7))
	hud.film_asked.connect(_play_film)
	hud.travel_asked.connect(_travel)
	hud.time_jumped.connect(func() -> void: view.refresh())
	hud.link_seen.connect(_see_link)
	hud.party_seen.connect(_see_party)
	hud.site_seen.connect(func(i: int) -> void:
		var s: Vector2 = Sectors.at(game.place, String(Sectors.LIST[i]["id"]))
		var yaw: float = deg_to_rad(rig.yaw_deg)
		rig.focus_on(Vector3(s.x, 0.0, s.y) + Vector3(sin(yaw), 0.0, cos(yaw)) * 54.0, 135.0, 0.9))
	guide = Guide.new()
	hud.add_child(guide)
	guide.setup(game, hud, build_mode, rig)
	hud.site_asked.connect(func(item: String, p: int) -> void: guide._open_build(String(City.item(item)["cat"]), item, p))
	game.month_closed.connect(func(_r: Dictionary) -> void: SaveStore.write(game))
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	_summer = SUMMER_BY_MONTH[game.month_index()]
	view.set_summer(_summer)
	if not has_meta("capture_opts"):
		_show_title(loaded)


var film: SkiFilm


## Film du domaine : le jeu continue derrière, l'interface revient à la sortie.
func _play_film() -> void:
	var why: String = SkiFilm.available(view)
	if why != "":
		hud.toast(why)
		return
	if film != null:
		return
	if build_mode.active:
		build_mode.set_active(false)
	film = SkiFilm.new()
	add_child(film)
	film.setup(view.ski, hud.safe_bottom, hud.theme)
	layer.visible = false
	rig.process_mode = Node.PROCESS_MODE_DISABLED
	film.closed.connect(func() -> void:
		film = null
		rig.process_mode = Node.PROCESS_MODE_INHERIT
		rig.camera.make_current()
		layer.visible = true)


func _on_resize() -> void:
	if hud == null:
		return
	hud.size = get_viewport().get_visible_rect().size
	var top: float = 0.0
	var bottom: float = 0.0
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var raw: Variant = JavaScriptBridge.eval("(function(){var s=getComputedStyle(document.documentElement);return [parseFloat(s.getPropertyValue('--sat'))||0,parseFloat(s.getPropertyValue('--sab'))||0,window.innerWidth||390].join(',')})()", true)
		if raw is String:
			var parts: PackedStringArray = String(raw).split(",")
			if parts.size() == 3:
				var k: float = hud.size.x / maxf(1.0, float(parts[2]))
				top = float(parts[0]) * k
				bottom = float(parts[1]) * k
	hud.set_safe(top, maxf(bottom, 6.0))
	if build_mode != null:
		build_mode.set_safe(maxf(bottom, 6.0))


# =============================================================================================
# Temps
# =============================================================================================

func _process(delta: float) -> void:
	if title != null:
		if _orbit:
			rig.yaw_deg = sin(Time.get_ticks_msec() * 0.00012) * 18.0
		return
	hud.compass.yaw = rig.yaw_deg
	if game.region != null:
		game.region.lazy = true
		game.region.tick(game)   # un village lointain à la fois : jamais d'à-coup
	var running: bool = not hud.has_modal()
	if running:
		_acc += delta * DAYS_PER_SEC[hud.speed]
		var steps: int = 0
		while _acc >= 1.0 and steps < 4:
			_acc -= 1.0
			steps += 1
			game.step_day()
			if hud.has_modal():
				_acc = 0.0
				break
		if steps > 0:
			view.refresh()
			hud.call_to_hall()
	var target: float = SUMMER_BY_MONTH[game.month_index()]
	if absf(target - _summer) > 0.001:
		_summer = move_toward(_summer, target, delta * 0.5)
		view.set_summer(_summer)
	_save_cd -= delta
	if _save_cd <= 0.0:
		_save_cd = 25.0 if game.region == null or game.region.away.size() < 3 else 75.0   # un grand groupe est plus long à écrire
		SaveStore.write(game)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if game != null and title == null:
			SaveStore.write(game)


# =============================================================================================
# Carte : toucher un bâtiment
# =============================================================================================

func _on_tap(pos: Vector2) -> void:
	if title != null or hud.has_modal():
		return
	if build_mode.active:
		build_mode.on_map_tap(pos, rig.screen_to_ground(pos))
		return
	if pos.y > hud.sheet_top() - 2.0:
		return
	var id: int = hud.markers.pick(pos, rig.screen_to_ground(pos))
	if id < 0:
		hud.close_sheet()
		# Hameau : toucher une parcelle libre ouvre directement l'achat (ou la construction si elle est à vous).
		var gp: Variant = rig.screen_to_ground(pos)
		if game.city != null and gp != null:
			var gq: int = City.parcel_at((gp as Vector3).x, (gp as Vector3).z)
			var gs: int = Sectors.near(game.place, Vector2((gp as Vector3).x, (gp as Vector3).z)) if gq < 0 else -1
			if gs >= 0:
				hud._stack.clear()
				hud.open_page("sectors", gs, {})
				hud.site_seen.emit(gs)
				return
			if not game.firms.at(gq).is_empty():
				hud._stack.clear()
				hud.open_page("firm", gq, {})
				return
			if gq >= 0 and gq == game.casino.p:
				hud._stack.clear()
				hud.open_page("casino", -1, {})
				return
			for mk: Variant in game.prestige.built:
				if gq >= 0 and int((game.prestige.built[mk] as Dictionary)["p"]) == gq:
					hud._stack.clear()
					hud.open_page("empire", -1, {"tab": "prestige"})
					return
			build_mode.open_parcel(gq)
		return
	# Étiquette « Enchères » : la vente d'abord, pas la fiche de l'immeuble.
	if game.auction_lot() != null and game.auction_lot().building == id:
		hud.open_sale()
		return
	open_building(id)


func open_building(id: int) -> void:
	var b: Building = game.building(id)
	if game.city != null and not game.city.site_of(id).is_empty():
		PagesCity.show_site(hud, game, id)
		return
	hud._stack.clear()
	if b.kind == "gone":
		return
	if b.is_plot():
		hud.open_page("plot", id)
	elif b.lots.size() == 1:
		hud.open_page("lot", b.lots[0])
	else:
		hud.open_page("building", id)


func _on_focus(id: int) -> void:
	view.select(id)
	var dist: float = clampf(rig.distance, 160.0, 380.0)
	var yaw: float = deg_to_rad(rig.yaw_deg)
	var toward_cam: Vector3 = Vector3(sin(yaw), 0.0, cos(yaw))
	if id < 0:
		# Feuille ouverte sans bâtiment (onglet) : on cadre le village au-dessus de la feuille.
		var open: bool = not hud.current_page().is_empty()
		if open and _focused == -1:
			_focused = -2
			rig.focus_on(_village_center() + toward_cam * dist * 0.40, dist, 0.7)
		elif not open:
			_focused = -1
		return
	if id == _focused:
		return
	_focused = id
	var b: Building = game.building(id)
	# La feuille couvre le bas de l'écran : on décale la cible vers la caméra pour que le bâtiment
	# apparaisse dans la bande visible au-dessus.
	dist = clampf(rig.distance, 160.0, 320.0)
	rig.focus_on(Vector3(b.x, 0.0, b.z) + toward_cam * dist * 0.58, dist, 0.7)


func _village_center() -> Vector3:
	var c: Vector3 = Vector3.ZERO
	var n: int = 0
	for b: Building in game.buildings:
		if b.kind != "plot" and b.kind != "gone":
			c += Vector3(b.x, 0.0, b.z)
			n += 1
	return c / maxf(1.0, float(n))


# =============================================================================================
# Écran titre et accueil
# =============================================================================================

var _ready_hameau: bool = false    ## la partie du Hameau est déjà en place derrière l'accueil
var _ready_fresh: bool = false     ## ... et c'est une partie neuve


## Derrière l'écran de chargement : on dessine une fois tout le village et l'interface, vus de loin puis de près.
func _warm_up() -> void:
	view.visible = true
	hud.visible = true
	title.visible = false
	rig.yaw_deg = HOME_YAW
	rig.focus_on(_home(), 620.0, 0.0)
	view.warm(true)
	for k: int in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	view.warm(false)
	for d: float in [420.0, _home_distance(), 60.0]:
		rig.focus_on(_home(), d, 0.0)
		for k2: int in 7:
			await get_tree().process_frame
	view.visible = false
	hud.visible = false
	title.visible = true


func _show_title(has_save: bool) -> void:
	hud.visible = false
	view.visible = false   # la carte 3D attend derrière le tableau : rien à dessiner pour rien
	title = Control.new()
	title.theme = Kit.build_theme()
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hero: Hero = Hero.new()
	hero.name = "Hero"
	title.add_child(hero)
	# Nom du jeu : même place et même taille que sur la page de chargement.
	var sz: Vector2 = get_viewport().get_visible_rect().size
	var tall: bool = sz.x < sz.y
	var unit: float = sz.x / 100.0 if tall else minf(sz.x * 0.42, sz.y * 0.9) / 100.0
	var brand: VBoxContainer = Kit.vbox(-int(10.6 * unit * 0.32))
	brand.name = "Brand"
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(brand)
	brand.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	brand.offset_top = hud.safe_top + sz.y * 0.05
	if not tall:
		brand.offset_left = sz.x * 0.50
		brand.offset_right = -sz.x * 0.05
	var crest: Hero.Crest = Hero.Crest.new()
	crest.custom_minimum_size = Vector2(28.0, 9.6) * unit
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	brand.add_child(crest)
	for row: Array in [["PIERRE", 10.6, Color.WHITE, 0.12], ["& POUDREUSE", 10.6, Color.WHITE, 0.12], ["EMPIRE IMMOBILIER ALPIN", 3.5, Color("E8C277"), 0.28]]:
		var t1: Label = Kit.label(String(row[0]), "Title")
		var fs: int = int(float(row[1]) * unit)
		t1.add_theme_font_size_override("font_size", fs)
		t1.add_theme_font_override("font", Kit.caps_font(int(float(fs) * float(row[3])), true))
		t1.add_theme_color_override("font_color", row[2] as Color)
		t1.add_theme_color_override("font_shadow_color", Color(0.02, 0.04, 0.10, 0.35))
		t1.add_theme_constant_override("shadow_offset_x", 0)
		t1.add_theme_constant_override("shadow_offset_y", 2)
		t1.add_theme_constant_override("shadow_outline_size", 6)
		t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t1.custom_minimum_size.y = float(fs) * (1.445 if float(row[1]) > 5.0 else 3.2)
		t1.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		brand.add_child(t1)
	# Boutons : une colonne étroite, même sur un écran large.
	var v: VBoxContainer = Kit.vbox(8)
	v.name = "Menu"
	v.alignment = BoxContainer.ALIGNMENT_END
	title.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var side: float = maxf(24.0, (sz.x - 400.0) * 0.5)
	v.offset_left = side
	v.offset_right = -side
	if not tall:            # sous le nom du jeu, à côté du personnage
		v.offset_left = sz.x * 0.75 - 180.0
		v.offset_right = 180.0 - sz.x * 0.25
	v.offset_bottom = -(18.0 + hud.safe_bottom)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_buttons(v, has_save)
	v.modulate.a = 0.0
	create_tween().tween_property(v, "modulate:a", 1.0, 0.7).set_delay(0.25)
	rig.focus_on(Vector3(-10.0, 0.0, 30.0), 330.0, 0.0)
	if OS.has_feature("web"):
		await _warm_up()
		rig.focus_on(Vector3(-10.0, 0.0, 30.0), 330.0, 0.0)
		await get_tree().process_frame
		await get_tree().process_frame
		JavaScriptBridge.eval("window.ppHandoff&&window.ppHandoff()", true)


## Lancement depuis le tableau : on plonge dans le village, puis la caméra descend sur la vallée.
func _leave_title(on_done: Callable) -> void:
	var hero: Hero = title.get_node("Hero") as Hero
	var old: Control = title
	view.visible = true
	var guard: Control = Control.new()   # plus aucun bouton du menu ne répond pendant la descente
	guard.mouse_filter = Control.MOUSE_FILTER_STOP
	old.add_child(guard)
	guard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rig.yaw_deg = HOME_YAW + 34.0
	rig.focus_on(_home(), 620.0, 0.0)
	rig.focus_on(_home(), _home_distance(), 2.6)
	create_tween().tween_property(rig, "yaw_deg", HOME_YAW, 2.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(old.get_node("Brand"), "modulate:a", 0.0, 0.35)
	tw.tween_property(old.get_node("Menu"), "modulate:a", 0.0, 0.25)
	tw.tween_property(hero, "leaving", 1.0, 1.0).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tw.tween_property(old, "modulate:a", 0.0, 0.55).set_delay(0.55)
	tw.chain().tween_interval(1.4)
	tw.chain().tween_callback(func() -> void:
		old.queue_free()
		on_done.call())


## Boutons de l'écran titre : le Hameau (recommandé) et Val Sorbier, chacun avec sa sauvegarde.
func _title_buttons(v: VBoxContainer, has_save: bool) -> void:
	var hg: Game = game
	var has_hameau: bool = _ready_hameau and not _ready_fresh
	var sorbier: Game = Game.new()
	has_save = has_save and sorbier.from_dict(SaveStore.load_data(false))
	# Un seul grand bouton ; le reste tient sur une ligne discrète et ne s'ouvre qu'à la demande.
	var more: VBoxContainer = Kit.vbox(8)
	more.visible = false
	v.add_child(more)
	more.add_child(_glass(("Val Sorbier · continuer · %s" % sorbier.date_label()) if has_save else "Val Sorbier, station établie", 15, _launch.bind(false, false)))
	if has_save:
		var nb: Button = _glass("Recommencer Val Sorbier", 15, Callable())
		nb.pressed.connect(func() -> void:
			if nb.has_meta("armed"):
				_launch(false, true)
			else:
				nb.set_meta("armed", true)
				nb.text = "Confirmer l'effacement")
		more.add_child(nb)
	more.add_child(_glass("Rue témoin", 15, func() -> void: get_tree().change_scene_to_file("res://scenes/street.tscn")))
	if has_hameau:
		var when: Label = Kit.label("%s · %s" % [hg.date_label(), Kit.short_money(hg.group_worth())], "Light")
		when.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(when)
	v.add_child(Kit.button("Continuer" if has_hameau else "Commencer", "Accent", _launch.bind(true, not has_hameau)))
	var row: HBoxContainer = Kit.hbox(8)
	if has_hameau:
		var nh: Button = _link("Nouvelle partie", Callable())
		nh.pressed.connect(func() -> void:
			if not nh.has_meta("armed"):
				nh.set_meta("armed", true)
				nh.text = "Effacer et recommencer ?"
				return
			_launch(true, true))
		row.add_child(nh)
	row.add_child(_link("Autres modes", func() -> void: more.visible = not more.visible))
	v.add_child(row)


## Lien discret de l'accueil : du texte, sans cadre.
func _link(text: String, cb: Callable) -> Button:
	var b: Button = _glass(text, 15, cb)
	for st: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_color_override("font_shadow_color", Color(0.04, 0.07, 0.16, 0.7))
	return b


## Bouton secondaire de l'accueil : verre sombre posé sur le tableau.
func _glass(text: String, font_size: int, cb: Callable) -> Button:
	var b: Button = Kit.button(text, "Seg", cb) if cb.is_valid() else Kit.button(text, "Seg")
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size.y = 46.0
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for st: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, Kit.flat(Color(0.05, 0.08, 0.17, 0.58 if st == "normal" else 0.8), 14, Color(1, 1, 1, 0.20), 1, 8.0))
	for col: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(col, Kit.CREAM)
	return b


## Lance une partie : le Hameau (nouveau ou repris) ou Val Sorbier. Les sauvegardes restent séparées.
func _launch(hameau: bool, fresh: bool) -> void:
	var was_city: bool = game.city != null
	if hameau and _ready_hameau and fresh == _ready_fresh:
		# Déjà prête : rien à recharger ni à reconstruire.
		_ready_hameau = false
		_start_game(fresh)
		return
	_ready_hameau = false
	if hameau:
		var g2: Game = Game.new()
		var data: Dictionary = {} if fresh else SaveStore.load_data(true)
		if data.is_empty() or not g2.from_dict(data) or g2.city == null:
			g2 = Game.new()
			g2.new_hameau()
			fresh = true
			_saved_at = 0.0
		else:
			_saved_at = float(data.get("saved_at", 0.0))
		game.from_dict(g2.to_dict())
	else:
		var g3: Game = Game.new()
		var d3: Dictionary = {} if fresh else SaveStore.load_data(false)
		if d3.is_empty() or not g3.from_dict(d3):
			g3 = Game.new()
			g3.new_game()
			fresh = true
			_saved_at = 0.0
		else:
			_saved_at = float(d3.get("saved_at", 0.0))
		game.from_dict(g3.to_dict())
	if fresh:
		build_mode.reset()
	if (game.city != null) != was_city or fresh:
		_rebuild_view()
	_start_game(fresh)


func _rebuild_view() -> void:
	var old: StationView = view
	view = StationView.new()
	add_child(view)
	view.setup(game)
	if old != null:
		old.queue_free()
	hud.markers.view = view
	build_mode.view = view
	view.set_summer(_summer)
	hud.refresh_bar()
	build_mode.sync_visibility()


## Partir pour un autre village : un voile porte son nom pendant que la vallée change, puis la caméra descend.
func _travel(to: int) -> void:
	if game.region == null or has_meta("travelling"):
		return
	set_meta("travelling", true)
	var veil: ColorRect = ColorRect.new()
	veil.color = RegionMap.NIGHT
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.theme = hud.theme
	layer.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v: VBoxContainer = Kit.vbox(4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	veil.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var d: Dictionary = Region.place(to)
	var n: Label = Kit.label(String(d["name"]), "Title")
	n.add_theme_font_override("font", Kit.display_font())
	n.add_theme_font_size_override("font_size", 46)
	n.add_theme_color_override("font_color", Color.WHITE)
	var s: Label = Kit.label("%s · %s m" % [String(d["kind"]), Region.alt_text(to)], "Light")
	for l: Label in [n, s]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	veil.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(veil, "modulate:a", 1.0, 0.35)
	tw.tween_interval(0.12)
	await tw.finished
	if hud.map != null:
		hud.map.leave()
	hud.close_sheet()
	hud.clear_toasts()
	build_mode.reset()
	hud.markers.layer = ""
	hud.markers.selected = -1
	hud.markers.highlight = -1
	_focused = -1
	game.region.travel(game, to)
	SaveStore.write(game)
	_summer = SUMMER_BY_MONTH[game.month_index()]
	_rebuild_view()
	rig.yaw_deg = HOME_YAW + 30.0
	rig.focus_on(_home(), 560.0, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	rig.focus_on(_home(), _home_distance() + 40.0, 2.2)
	create_tween().tween_property(rig, "yaw_deg", HOME_YAW, 2.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var out: Tween = create_tween()
	out.tween_property(veil, "modulate:a", 0.0, 0.6)
	out.tween_callback(veil.queue_free)
	remove_meta("travelling")
	hud.refresh_bar()


const HOME_YAW: float = -28.0


func _home() -> Vector3:
	return Vector3(32.0, 0.0, -72.0) if game.city != null else Vector3(0.0, 0.0, -90.0)


## Distance de départ : le Hameau est petit, on le cadre de près (hameau + montagne + un peu de ciel).
func _home_distance() -> float:
	return 205.0 if game.city != null else 330.0


func _start_game(fresh: bool) -> void:
	_snap_season()
	if title != null and not has_meta("capture_opts"):
		_orbit = false
		_leave_title(_enter_game.bind(fresh))
		return
	if title != null:
		title.queue_free()
		view.visible = true
	# Vue de trois quarts (deux façades visibles, soleil de côté) plutôt que face au nord.
	rig.yaw_deg = HOME_YAW
	rig.focus_on(_home(), _home_distance(), 1.2)
	_enter_game(fresh)


## Le joueur prend la main (après la descente de la caméra, ou tout de suite pour les outils).
func _enter_game(fresh: bool) -> void:
	title = null
	hud.visible = true
	build_mode.sync_visibility()
	if fresh:
		_welcome()
	else:
		hud.set_speed(1)
		_catch_up()
	_snap_season()
	SaveStore.write(game)


## À l'ouverture, le village est tout de suite à sa saison : pas de neige qui fond sous les yeux du joueur.
func _snap_season() -> void:
	_summer = SUMMER_BY_MONTH[game.month_index()]
	view.set_summer(_summer)


## Rattrapage de l'absence : la station a vécu pendant que le joueur était parti (loyers, marché, chantiers).
func _catch_up() -> void:
	if _saved_at <= 0.0:
		return
	var hours: float = (Time.get_unix_time_from_system() - _saved_at) / 3600.0
	var days: int = mini(OFFLINE_MAX_DAYS, int(hours * OFFLINE_DAYS_PER_HOUR))
	_saved_at = 0.0
	if days < 1:
		return
	var cash0: int = game.cash
	var worth0: int = game.net_worth()
	var news0: int = game.news.size()
	for i: int in days:
		game.step_day()
	view.refresh()
	hud.close_modal()
	hud.clear_toasts()
	hud.set_speed(0)
	var v: VBoxContainer = Kit.vbox(8)
	var t: Label = Kit.label("Pendant votre absence", "Title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub: Label = Kit.label("%s à %s · nous sommes le %s" % [Catalog.days(days), game.city_name(), game.date_label()], "Caption")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var dc: int = game.cash - cash0
	var dw: int = game.net_worth() - worth0
	v.add_child(Kit.kv("Trésorerie", "%s (%s%s)" % [Catalog.money(game.cash), "+" if dc >= 0 else "", Catalog.money(dc)], Kit.GREEN if dc >= 0 else Kit.RED, true))
	v.add_child(Kit.kv("Patrimoine net", "%s (%s%s)" % [Catalog.money(game.net_worth()), "+" if dw >= 0 else "", Catalog.money(dw)], Kit.GREEN if dw >= 0 else Kit.RED, true))
	var fresh_news: int = mini(4, game.news.size() - news0)
	for i2: int in fresh_news:
		v.add_child(Kit.label("· " + String(game.news[i2]["text"]), "Small", true))
	v.add_child(Kit.button("Reprendre", "Primary", func() -> void:
		hud.close_modal()
		hud.set_speed(1)))
	hud.show_modal(v)


func _welcome() -> void:
	hud.set_speed(0)
	if game.city != null:
		_welcome_hameau()
		return
	var v: VBoxContainer = Kit.vbox(10)
	var t: Label = Kit.label("Bienvenue à Val Sorbier", "Title")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(Kit.label("Vous arrivez avec %s d'économies, un salaire de consultant et un banquier qui vous trouve sympathique." % Catalog.money(Catalog.START_CASH), "Body", true))
	v.add_child(Kit.label("Achetez avec un prêt, louez à la semaine l'hiver, rénovez pour faire monter les prix, revendez au bon moment, puis construisez vos propres chalets et résidences.", "Body", true))
	v.add_child(Kit.label("Trois investisseurs rivaux guettent les mêmes affaires. Ne traînez pas.", "Small", true))
	v.add_child(Kit.button("Ouvrir le Marché", "Primary", func() -> void:
		hud.close_modal()
		hud._stack.clear()
		hud.open_page("market", -1)
		hud.set_speed(1)))
	hud.show_modal(v)


func _welcome_hameau() -> void:
	guide.welcome(0)


## Prépare une partie du Hameau pour une capture : n jours de jeu automatique (routes, zonage, chantiers).
func _capture_hameau(days: int) -> void:
	_launch(true, true)
	hud.close_modal()
	hud.clear_toasts()
	var co: Dictionary = get_meta("capture_opts", {})
	if co.has("level"):
		var dm: SkiDomain = game.city.domain
		for lv: int in range(2, int(co["level"]) + 1):
			SkiPlan._lay(dm, lv, 0)
			dm.level = lv
		for u: Dictionary in Resort.UPGRADES:
			if not co.has("bare"):
				dm.works[String(u["id"])] = 0
		dm.pass_price = Resort.fair_price(dm)
		dm.version += 1
	for d: int in days:
		if d % 30 == 0:
			game.city.autoplay(game)
		if d % 10 == 0:
			AutoPlayer.play(game)
		game.step_day()
	view.refresh()
	hud.close_modal()
	hud.clear_toasts()
	print("hameau : %s, %d habitants, %d bâtiments, %d tronçons, trésorerie %s" % [game.city.tier_name(), game.city.pop,
		game.buildings.size(), game.city.roads.size(), Catalog.money(game.cash)])


## Groupe de démonstration pour les captures : n villages de plus, quelques mois, lignes et services.
## Survol d'une liaison du village : la caméra tourne vers le viaduc, le téléphérique ou l'arrêt d'autocar.
## Voir la fête ou la course en cours, à la bonne heure.
func _see_party() -> void:
	if view.party == null or view.party.shown == "":
		view.refresh()
	if view.party == null or view.party.shown == "":
		return
	if view.party.shown in LifeView.NIGHTLY and StationView.light_mode == "auto":
		view.go_evening()
	var race: bool = view.party.shown.begins_with("r_") or view.party.shown == "flambeaux"
	rig.focus_on(view.party.spot, 80.0 if race else (150.0 if view.party.shown in LifeView.FIRE else 44.0), 0.0 if has_meta("capture_opts") else 1.2)


func _see_link(kind: String) -> void:
	var v: Array = LinksView.view_of(game.place, kind)
	rig.orbit(wrapf(float(v[2]) - rig.yaw_deg, -180.0, 180.0), 0.0)
	rig.focus_on(v[0] as Vector3, float(v[1]), 1.2)


func _capture_group(n: int) -> void:
	var keep: int = game.cash
	game.cash = 90000000
	game.city.tier = maxi(1, game.city.tier)
	for p: int in range(1, n + 1):
		game.region.found(game, p, 600000)
	if n > 1:
		game.region.build_link(game, 0, 1, "train")
		game.region.build_link(game, 0, 2, "bus")
		game.region.start_service(game, "achats")
	if n > 4:
		game.region.build_link(game, 0, 5, "cable")
	for d: int in 185:
		for p2: int in game.region.away:
			if d % 10 == 0:
				AutoPlayer.play(game.region.away[p2] as Game)
				City.place = game.place
		game.step_day()
	if n > 2:
		game.region.build_link(game, 2, 3, "train")
	game.cash = keep + 2500000
	hud.close_modal()
	hud.clear_toasts()


## Préparation d'une capture (outil tools/capture.gd).
func capture_setup(opts: Dictionary) -> void:
	if opts.has("page"):
		var p: String = String(opts["page"])
		if p == "hameau":
			_capture_hameau(0)
			return
		if p == "hameau_page":
			_capture_hameau(0)
			for k: int in int(opts.get("lots", "3")):
				game.buy(game.listings()[0], game.listings()[0].ask, 0.3, 20)
			if opts.has("butler"):
				Butler.hire(game, true, "jeanne")
				for bd: int in 34:
					game.step_day()
			hud.close_modal()
			hud.clear_toasts()
			if opts.has("invest"):
				game.cash += 600000
				for ia: Array in [["monde", 120000], ["fonciere", 60000], ["crs", 30000], ["or", 25000]]:
					game.markets.buy(game, String(ia[0]), int(ia[1]))
				for wd: int in 200:
					game.step_day()
				hud.close_modal()
				hud.clear_toasts()
			if opts.has("firms"):
				_demo_firms(String(opts["firms"]))
			if opts.has("team"):
				_demo_team(String(opts["team"]))
			if opts.has("casino"):
				_demo_casino(String(opts["casino"]))
			if opts.has("empire"):
				_demo_empire(String(opts["empire"]))
			if opts.has("party"):
				_demo_party(String(opts["party"]))
			if opts.has("rivals"):
				for rd: int in int(opts["rivals"]):
					game.step_day()
				game.rivals.offers = []
				if opts.has("offers"):
					game.rivals.offers.append({"kind": "copro", "who": 4, "until": game.day + 40, "put": 180000, "months": 11})
				hud.close_modal()
				hud.clear_toasts()
			if opts.has("sale"):
				game.auction = {}
				game.cash += 500000
				for al: Lot in game.lots:
					if al.owner < 0 and not al.listed and al.kind in ["t3", "chalet", "duplex", "t2"]:
						Auctions.open(game, al)
						break
				if opts.has("empty"):
					game.auction = {}
					game.auction_log = [{"day": game.day - 40, "name": "T2, Les Mélèzes", "price": 188000, "value": 214000, "who": 0, "in": true},
						{"day": game.day - 96, "name": "Chalet, Le Refuge", "price": 402000, "value": 418000, "who": 2, "in": true}]
				elif String(opts["sale"]) == "visit":
					Auctions.visit(game)
					Auctions.attend(game, true)
				elif String(opts["sale"]) != "open":
					if opts.has("zoom"):
						PagesSettings.apply_zoom(get_tree().root, float(opts["zoom"]))
						await get_tree().process_frame
					hud.open_hall()
					if String(opts["sale"]) == "call":
						hud.hall._leave()
						game.auction["stage"] = "annonce"
						game.auction["late"] = true
						hud.hall = null
						hud.call_to_hall()
						return
					for an: int in int(opts.get("turns", "2")):
						Auctions.act(game, "bid")
					if opts.has("more"):
						hud.hall._more = true
					if String(opts["sale"]) == "lost":
						Auctions.act(game, "leave")
					if String(opts["sale"]) == "won":
						game.auction["ins"] = []
						Auctions.act(game, "bid")
					hud.hall._refresh()
					return
			if opts.has("away"):
				_capture_group(int(opts["away"]))
			if opts.has("go"):
				if not game.region.is_open(game, int(opts["go"])):
					_capture_group(5)
				game.region.travel(game, int(opts["go"]))
				_summer = SUMMER_BY_MONTH[game.month_index()] if not opts.has("summer") else float(opts["summer"])
				_rebuild_view()
				rig.focus_on(Vector3(float(opts.get("cx", "32")), 0.0, float(opts.get("cz", "-72"))), float(opts.get("dist", "245")), 0.0)
				rig.yaw_deg = float(opts.get("yaw", "-28"))
			if opts.has("see"):
				hud.show_party()
			if has_meta("civic_seen"):
				var cv: Array = get_meta("civic_seen") as Array
				rig.yaw_deg = float(cv[1]) + float(opts.get("turn", "28"))
				rig.focus_on(Vector3((cv[0] as Vector2).x, 0.0, (cv[0] as Vector2).y), float(opts.get("dist", "60")), 0.0)
			if opts.has("link"):
				if game.region.links.is_empty():
					_capture_group(5)
				view.refresh()
				_see_link(String(opts["link"]))
				rig.focus_on(LinksView.view_of(game.place, String(opts["link"]))[0] as Vector3, float(LinksView.view_of(game.place, String(opts["link"]))[1]), 0.0)
				view.links.step(float(opts.get("t", "18")))
			if opts.has("month"):
				for mg: int in 370:
					if game.month_index() == int(opts["month"]):
						break
					game.step_day()
				for mh: int in 10:
					game.step_day()
				hud.close_modal()
				hud.clear_toasts()
				_summer = SUMMER_BY_MONTH[game.month_index()]
				view.set_summer(_summer)
				view.refresh()
			if opts.has("sectors"):
				game.cash += 9000000
				game.city.tier = 2
				var so: String = String(opts["sectors"])
				for sd: Dictionary in Sectors.LIST:
					Sectors.buy(game, String(sd["id"]))
					if so != "bought":
						Sectors.build(game, String(sd["id"]), String(((sd["options"] as Array)[int(so)] as Dictionary)["id"]))
				for sdd: int in 131:
					game.step_day()
				hud.close_modal()
				view.refresh()
			if opts.has("seen"):
				hud.site_seen.emit(int(opts["seen"]))
			if opts.has("free"):
				game.guide = Game.GUIDE_STEPS
				hud.refresh_bar()
			if String(opts["sub"]) == "none":
				hud.close_sheet()
				hud.clear_toasts()
				return
			if opts.has("zoom"):
				PagesSettings.apply_zoom(get_tree().root, float(opts["zoom"]))
			if String(opts["sub"]) == "map":
				hud.clear_toasts()
				hud.open_map(int(opts.get("id", "-1")))
				return
			var target: int = int(opts.get("id", "-1"))
			if opts.has("firm"):
				target = int(game.firms.find(String(opts["firm"]))["p"])
			hud.open_page(String(opts["sub"]), target, {"asset": String(opts.get("asset", "fonciere")), "tab": String(opts.get("tab", "bourse")), "fam": String(opts.get("fam", "Indices")), "id": String(opts.get("id", "refuge")), "who": "jeanne", "step": int(opts.get("step", "1"))})
			hud.set_sheet_expanded(true)
			return
		if p == "hameau_civic":
			_capture_hameau(0)
			if opts.has("casino"):
				_demo_casino(String(opts["casino"]))
			if opts.has("empire"):
				_demo_empire(String(opts["empire"]))
			if opts.has("party"):
				_demo_party(String(opts["party"]))
			build_mode.set_active(true)
			build_mode.set_tool("build")
			var cp: int = game.guide_parcel("mairie")
			build_mode.item_pick = String(opts.get("item", "mairie"))
			build_mode._pick_cat(String(City.item(build_mode.item_pick)["cat"]))
			build_mode.on_map_tap(Vector2(10, 10), Vector3(City.center(cp).x, 0.0, City.center(cp).y))
			return
		if p == "hameau_2y" or p == "hameau_2y_build":
			_capture_hameau(int(opts.get("days", "720")))
			if opts.has("cx"):
				rig.focus_on(Vector3(float(opts["cx"]), 0.0, float(opts.get("cz", "0"))), float(opts.get("dist", "300")), 0.0)
			if opts.has("skier"):
				var sk0: SkierField.Skier = view.ski.skiers.all[int(opts["skier"])]
				for w0: int in 240:
					view.ski.skiers.step(1.0 / 30.0)
				rig.focus_on(sk0.pos, float(opts.get("dist", "20")), 0.0)
			if opts.has("nohud"):
				hud.visible = false
			if p == "hameau_2y_build":
				build_mode.set_active(true)
				build_mode.set_tool("zone")
			return
		if p == "hameau_build":
			_capture_hameau(0)
			build_mode.set_active(true)
			build_mode.set_tool("build")
			var target: int = -1
			for q: int in City.parcel_count():
				if game.city.can_buy(q) == "" and game.city.road_access(q) and City.center(q).distance_to(City.CENTER) < 60.0 \
						and (not opts.has("wide") or game.city.partner(q).has("q")):
					target = q
					break
			game.city.buy_parcel(game, target)
			view.refresh()
			var c: Vector2 = City.center(target)
			build_mode.on_map_tap(Vector2(10, 10), Vector3(c.x, 0.0, c.y))
			rig.focus_on(Vector3(c.x + 10.0, 0.0, c.y + 75.0), 190.0, 0.0)
			if opts.has("compose"):
				game.cash += 3000000
				build_mode.item_pick = String(opts["compose"])
				if String(opts["compose"]) in ["residence", "hotel"]:
					game.cash += 20000000
					game.city.tier = 2
					for need: String in ["mairie", "pompiers"]:
						var spot: int = game.city.civic_spot(game, need)
						game.city.start_build(game, need, spot, game.city.facing(spot))
						(game.city.civic[str(spot)] as Dictionary)["left"] = 0
				if opts.has("wide"):
					game.city.buy_parcel(game, int(game.city.partner(target)["q"]))
					build_mode.set_spec("wide", true)
					c = game.city.site_center(target, build_mode.spec())
				if opts.has("sale"):
					build_mode.set_spec("sale", true)
					build_mode.set_spec("standing", 4)
				build_mode.compose()
				if opts.has("launch"):
					var site: int = game.buildings.size()
					build_mode.launch()
					build_mode.set_active(false)
					for d9: int in int(opts["launch"]):
						game.step_day()
					hud.close_modal()
					view.refresh()
					rig.yaw_deg = game.building(site).rot + float(opts.get("yoff", "28"))
					rig.focus_on(Vector3(c.x, 0.0, c.y), float(opts.get("dist", "90")), 0.0)
					if opts.has("fiche"):
						PagesCity.show_site(hud, game, site)
			return
		if p == "hameau_train":
			_capture_hameau(0)
			build_mode.set_active(true)
			build_mode.set_tool("line")
			build_mode.line_kind = "train"
			game.cash = 900000
			for ti: int in range(4, 24):
				var tp: Vector2 = City.center(City.pidx(ti, 11))
				if game.city.rail_error(game, City.pidx(ti, 11)) == "":
					build_mode.on_map_tap(Vector2(10, 10), Vector3(tp.x, 0.0, tp.y))
					rig.focus_on(Vector3(tp.x, 0.0, tp.y + 60.0), 260.0, 0.0)
					break
			return
		if p == "hameau_road":
			_capture_hameau(0)
			build_mode.set_active(true)
			build_mode.set_tool("road")
			var a: Vector2 = City.node_pos(13, 14)
			var b: Vector2 = City.node_pos(18, 16)
			build_mode.on_map_tap(Vector2(10, 10), Vector3(a.x, 0.0, a.y))
			build_mode.on_map_tap(Vector2(10, 10), Vector3(b.x, 0.0, b.y))
			rig.focus_on(Vector3(40.0, 0.0, 180.0), 300.0, 0.0)
			return
		if p == "title":
			_show_title(true)
			return
		if p == "map0":
			# Carte d'hiver au démarrage, sans interface (captures des bâtiments).
			view.refresh()
			hud.close_modal()
			hud.clear_toasts()
			hud.visible = false
			return
		if p == "prices" or p == "map":
			for d4: int in 200:
				game.step_day()
			view.refresh()
			hud.close_modal()
			hud.clear_toasts()
			if p == "prices":
				hud._layer_btn.button_pressed = true
			return
		if p == "offline":
			var l0: Lot = game.listings()[0]
			game.buy(l0, l0.ask, 0.2, 20)
			game.set_rent(l0, "saison", game.fair_week(l0))
			_saved_at = Time.get_unix_time_from_system() - 9.0 * 3600.0
			_catch_up()
			return
		if p == "report":
			for i: int in 31:
				game.step_day()
			view.refresh()
			return
		if p == "lot_mine" or p == "offer" or p == "building":
			var l: Lot = game.listings()[0]
			for l2: Lot in game.listings():
				if l2.kind == "studio":
					l = l2
					break
			if p == "offer":
				hud.open_page("lot", l.id)
				hud.open_page("offer", l.id, {})
				return
			if p == "building":
				open_building(l.building)
				return
			game.buy(l, l.ask, 0.2, 20)
			game.set_rent(l, "saison", game.fair_week(l))
			for i2: int in 40:
				game.step_day()
			view.refresh()
			hud.open_page("lot", l.id)
			return
		if p.begins_with("mid_"):
			for d: int in 420:
				if d % 10 == 0:
					AutoPlayer.play(game)
				game.step_day()
			view.refresh()
			hud.close_modal()
			hud.clear_toasts()
			p = p.substr(4)
			var pick: Lot = game.my_lots()[0]
			for l3: Lot in game.my_lots():
				if not l3.in_works() and not l3.selling:
					pick = l3
					break
			if p == "lot":
				hud.open_page("lot", pick.id)
				return
			if p == "asset" or p == "invest":
				game.cash += 120000
				game.markets.buy(game, "crs", 40000)
				game.markets.buy(game, "index", 30000)
				game.markets.livret_deposit(game, 15000)
				game.markets.buy_bond(game, 20000)
				for d5: int in 40:
					game.step_day()
				hud.close_modal()
				hud.clear_toasts()
				hud.open_page("bank", -1)
				hud.open_page("invest", -1, {})
				if p == "asset":
					hud.open_page("asset", -1, {"asset": "crs", "amount": 20000, "sell": 0.5})
				return
			if p.begins_with("venture"):
				var vl: Lot = null
				for l5: Lot in game.lots:
					if l5.venture == "bar":
						vl = l5
				if p == "venture_open":
					for l6: Lot in game.lots:
						if l6.kind == "commerce" and l6.owner != 0 and game.building_of(l6).district == "front":
							l6.owner = 0
							hud.open_page("lot", l6.id)
							hud.open_page("venture_open", l6.id)
							return
				vl.owner = 0
				vl.listed = false
				vl.rent_mode = "exploit"
				for d6: int in 45:
					game.step_day()
				hud.close_modal()
				hud.clear_toasts()
				hud.open_page("lot", vl.id)
				if p == "venture":
					hud.open_page("venture", vl.id)
				return
			if p == "auction" or p == "auction_market":
				if game.auction_days_left() < 6:
					game.auction = {}
					for l4: Lot in game.lots:
						if l4.owner < 0 and not l4.listed and l4.kind == "t2":
							game.start_auction(l4)
							break
				for d3: int in 4:
					game.step_day()
				hud.close_modal()
				hud.clear_toasts()
				if p == "auction":
					hud.open_page("auction", -1, {})
				else:
					hud.open_page("market", -1)
				return
			if p in ["rent", "renovate", "sell"]:
				hud.open_page("lot", pick.id)
				hud.open_page(p, pick.id, {"artisan": 1} if p == "renovate" else {})
				return
			if p == "plot" or p == "program" or p == "site":
				var pl: Building = game.plot_listings()[0]
				game.cash += pl.plot_price + 2000000
				game.buy_plot(pl)
				if p == "site":
					game.start_program(pl, "chalet", 4)
					for d2: int in 30:
						game.step_day()
					view.refresh()
				hud.open_page("plot", pl.id)
				if p == "program":
					hud.open_page("program", pl.id, {"standing": 4})
				return
		hud.open_page(p, -1)


## Captures : crée et ouvre les entreprises citées (outil de contrôle, jamais appelé en jeu).
func _demo_firms(list: String) -> void:
	game.cash += 4000000
	game.city.pop = maxi(game.city.pop, 420)
	game.city.tourists = maxi(game.city.tourists, 300)
	game.city.tier = maxi(game.city.tier, 3)
	for id: String in list.split(","):
		var p: int = game.firms.spot(game, id)
		if p >= 0 and game.city.start_build(game, id, p, 0.0, {"credit": true}) == "":
			game.city.civic_at(p)["left"] = 0
	game.firms.refresh(game)
	for i: int in 95:
		game.step_day()
	hud.close_modal()
	hud.clear_toasts()
	view.refresh()


## Capture : équipe embauchée (« alix,clara ») puis deux mois de comptes.
func _demo_team(who: String) -> void:
	game.cash += 900000
	for id: String in who.split(",", false):
		game.team.hire(game, id)
	for l: Lot in game.my_lots():
		if not l.in_works():
			game.start_works(l, "refresh", 1)
			break
	for d: int in 75:
		game.step_day()
	hud.close_modal()
	hud.clear_toasts()


## Capture : fête ou course en cours, avec avis, demande et champion.
func _demo_party(id: String) -> void:
	game.cash += 3000000
	game.city.domain.level = maxi(6, game.city.domain.level)
	for d: int in 140:
		game.step_day()
	game.life.support(game, "lea")
	game.life.champion["last"] = [["Coupe du village", 2, 0], ["Course de janvier", 11, 0]]
	game.life.champion["podiums"] = 1
	if id != "none":
		game.day += (((Life.event(id)["months"] as Array)[0] as int) - game.month_index() + 12) % 12 * 30
		game.life.plan = [{"id": id, "budget": 2, "start": game.day, "paid": 20000, "extra": 0, "trouble": "foule", "answer": 0 if not has_meta("trouble") else -1}]
	_snap_season()
	hud.close_modal()
	hud.clear_toasts()
	view.refresh()


## Capture : casino « ask » (conditions), « ok » (autorisé), « build » (chantier), « open » (en service), « full » (agrandi).
func _demo_casino(stage: String) -> void:
	game.cash += 30000000
	game.city.domain.level = 5
	if stage == "ask":
		return
	game.city.tier = 2
	game.casino.file = 0
	if stage != "ok":
		game.city.start_build(game, Casino.ID, game.casino.spot(game), 0.0, {})
		for d: int in (40 if stage == "build" else 185):
			game.step_day()
		if stage == "full":
			for e: Dictionary in Casino.EXTS:
				game.casino.ext[String(e["id"])] = 0
	hud.close_modal()
	hud.clear_toasts()


## Capture : équipements posés et ouverts tout de suite (« sherpa,palace,mairie »), ventes et alliances prêtes à montrer. « tout » : la liste entière.
func _demo_empire(what: String) -> void:
	game.cash += 40000000
	game.city.tier = 3
	game.city.domain.level = maxi(6, game.city.domain.level)
	var ids: PackedStringArray = "mairie,sherpa,palace,palais,belvedere,ecole,poste".split(",") if what == "tout" else what.split(",")
	for id: String in ids:
		if City.item(id)["id"] != id or game.city.has_civic(id, false):
			continue
		var p: int = Prestige.spot(game)
		if p < 0:
			continue
		if id in ["sherpa"]:
			game.firms.list.append(Firms._fresh(id, p, 1.0))
		elif Prestige.is_one(id):
			game.prestige.create(game, id, p)
			(game.prestige.built[id] as Dictionary)["paid"] = 3
		game.city.feature[p] = City.F_CIVIC
		game.city.civic[str(p)] = {"id": id, "left": 0, "days": 1, "rot": game.city.facing(p)}
		game.city.version += 1
	for q: String in Quarters.IDS:
		game.quarters.note[q] = {"centre": 3.6, "front": 2.7, "adret": 2.1, "granges": 1.2, "bois": 0.6}[q]
	game.quarters.works["centre"] = {"rues": 0, "patrimoine": 26}
	game.quarters.focus = "centre"
	game.rivals.mood[0] = 81
	game.empire.sign_pact(game, 0, "paix")
	game.rivals.mood[3] = 66
	game.empire.sign_pact(game, 3, "paix")
	game.empire.announce(game)
	hud.close_modal()
	hud.clear_toasts()
	view.refresh()
	if ids.size() == 1 and what != "tout" and what != "none":
		for k: Variant in game.city.civic:
			if String((game.city.civic[k] as Dictionary)["id"]) == what:
				set_meta("civic_seen", [City.center(int(String(k))), float((game.city.civic[k] as Dictionary)["rot"])])
