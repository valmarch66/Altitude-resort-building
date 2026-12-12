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
	game = Game.new()
	var data: Dictionary = SaveStore.read()
	var loaded: bool = not data.is_empty() and game.from_dict(data)
	_saved_at = float(data.get("saved_at", 0.0)) if loaded else 0.0
	if not loaded:
		game.new_game()
	view = StationView.new()
	add_child(view)
	view.setup(game)
	rig = CameraRig.new()
	rig.min_distance = 90.0
	rig.max_distance = 1300.0
	rig.distance = 340.0
	rig.pitch_near_deg = 20.0
	rig.pitch_far_deg = 40.0
	rig.bounds_min = Vector3(-420.0, -100.0, -700.0)
	rig.bounds_max = Vector3(420.0, 600.0, 380.0)
	add_child(rig)
	rig.set_height_sampler(Terrain.height)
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
	hud.speed_changed.connect(func(_s: int) -> void: pass)
	hud.set_speed(1)
	game.month_closed.connect(func(_r: Dictionary) -> void: SaveStore.write(game))
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	_summer = SUMMER_BY_MONTH[game.month_index()]
	view.set_summer(_summer)
	if not has_meta("capture_opts"):
		_show_title(loaded)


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


# =============================================================================================
# Temps
# =============================================================================================

func _process(delta: float) -> void:
	if title != null:
		if _orbit:
			rig.yaw_deg = sin(Time.get_ticks_msec() * 0.00012) * 18.0
		return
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
	var target: float = SUMMER_BY_MONTH[game.month_index()]
	if absf(target - _summer) > 0.001:
		_summer = move_toward(_summer, target, delta * 0.5)
		view.set_summer(_summer)
	_save_cd -= delta
	if _save_cd <= 0.0:
		_save_cd = 25.0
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
	if pos.y > hud.sheet_top() - 2.0:
		return
	var id: int = hud.markers.pick(pos, rig.screen_to_ground(pos))
	if id < 0:
		hud.close_sheet()
		return
	open_building(id)


func open_building(id: int) -> void:
	var b: Building = game.building(id)
	hud._stack.clear()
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
		if b.kind != "plot":
			c += Vector3(b.x, 0.0, b.z)
			n += 1
	return c / maxf(1.0, float(n))


# =============================================================================================
# Écran titre et accueil
# =============================================================================================

func _show_title(has_save: bool) -> void:
	hud.visible = false
	title = Control.new()
	title.theme = Kit.build_theme()
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grad: TextureRect = TextureRect.new()
	var gt: GradientTexture2D = GradientTexture2D.new()
	var gr: Gradient = Gradient.new()
	gr.set_color(0, Color(0.07, 0.11, 0.17, 0.0))
	gr.set_color(1, Color(0.07, 0.11, 0.17, 0.94))
	gr.add_point(0.36, Color(0.07, 0.11, 0.17, 0.0))
	gr.add_point(0.52, Color(0.07, 0.11, 0.17, 0.62))
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	grad.texture = gt
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(grad)
	grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m: MarginContainer = MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		m.add_theme_constant_override(side, 28)
	m.add_theme_constant_override("margin_bottom", 46 + int(hud.safe_bottom))
	title.add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v: VBoxContainer = Kit.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_END
	m.add_child(v)
	var kicker: Label = Kit.label(WorldGen.STATION_NAME.to_upper() + "  ·  ALPES", "Brass")
	kicker.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	v.add_child(kicker)
	var t1: Label = Kit.label("Pierre", "Title")
	t1.add_theme_font_size_override("font_size", 50)
	t1.add_theme_color_override("font_color", Kit.PAPER)
	v.add_child(t1)
	var t2: Label = Kit.label("& Poudreuse", "Title")
	t2.add_theme_font_size_override("font_size", 50)
	t2.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	v.add_child(t2)
	var orn: HBoxContainer = Kit.hbox(8)
	var r1: ColorRect = Kit.rule(0.8)
	r1.size_flags_horizontal = Control.SIZE_FILL
	r1.custom_minimum_size = Vector2(54, 1)
	orn.add_child(r1)
	var dia: Label = Kit.label("◆", "Caption")
	dia.add_theme_font_size_override("font_size", 8)
	dia.add_theme_color_override("font_color", Kit.BRASS)
	orn.add_child(dia)
	var r2: ColorRect = Kit.rule(0.8)
	r2.size_flags_horizontal = Control.SIZE_FILL
	r2.custom_minimum_size = Vector2(54, 1)
	orn.add_child(r2)
	v.add_child(orn)
	var sub: Label = Kit.label("Achetez, rénovez, louez, construisez. Devenez le magnat des stations de ski.", "Light", true)
	sub.custom_minimum_size.x = hud.size.x - 56.0
	v.add_child(sub)
	var sp: Control = Control.new()
	sp.custom_minimum_size = Vector2(0, 14)
	v.add_child(sp)
	if has_save:
		var cont: Button = Kit.button("Continuer · %s · %s" % [game.date_label(), Kit.short_money(game.net_worth())], "Accent", _start_game.bind(false))
		v.add_child(cont)
		var nb: Button = Kit.button("Nouvelle partie", "Seg")
		nb.add_theme_color_override("font_color", Kit.CREAM)
		nb.pressed.connect(func() -> void:
			if nb.has_meta("armed"):
				_start_game(true)
			else:
				nb.set_meta("armed", true)
				nb.text = "Toucher encore : la partie en cours sera effacée")
		v.add_child(nb)
	else:
		v.add_child(Kit.button("Commencer", "Accent", _start_game.bind(true)))
	var foot: Label = Kit.label("Démo · progression sauvegardée sur cet appareil", "Caption")
	foot.add_theme_color_override("font_color", Color(Kit.CREAM, 0.6))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(foot)
	rig.focus_on(Vector3(-10.0, 0.0, 30.0), 330.0, 0.0)


func _start_game(fresh: bool) -> void:
	if fresh:
		SaveStore.erase()
		var g2: Game = Game.new()
		g2.new_game()
		game.from_dict(g2.to_dict())
		view.refresh()
		hud.refresh_bar()
	title.queue_free()
	title = null
	hud.visible = true
	rig.yaw_deg = 0.0
	rig.focus_on(Vector3(0.0, 0.0, -90.0), 340.0, 1.2)
	if fresh:
		_welcome()
	else:
		hud.set_speed(1)
		_catch_up()
	SaveStore.write(game)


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
	var sub: Label = Kit.label("%s à Val Sorbier · nous sommes le %s" % [Catalog.days(days), game.date_label()], "Caption")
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


## Préparation d'une capture (outil tools/capture.gd).
func capture_setup(opts: Dictionary) -> void:
	if opts.has("page"):
		var p: String = String(opts["page"])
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
