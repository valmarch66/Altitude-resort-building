class_name BuildMode
extends Control
## Mode Construire du « Hameau », pensé pour le doigt : un bouton rond ouvre un bandeau d'outils en bas d'écran
## (Route, Zoner, Acheter, Bâtir, Démolir). On touche la carte, on voit l'aperçu (tracé, parcelle, fantôme
## translucide), le coût s'affiche, on valide. La simulation reste dans City ; ce nœud ne fait que l'appeler.

signal toggled(on: bool)
signal compose_view(parcel: int)   ## la caméra doit montrer la parcelle au-dessus de la fiche

const TOOLS: Array[Array] = [["road", "Route"], ["zone", "Zoner"], ["buy", "Acheter"], ["build", "Bâtir"], ["line", "Lignes"], ["ski", "Ski"], ["demolish", "Démolir"]]
const ZONE_UI: Array[Color] = [Color("9AA3A8"), Color("4E9A57"), Color("3F78C8"), Color("D98A35"), Color("8C735A"), Color("2F6B45")]

var game: Game
var view: StationView
var hud: Hud
var camera: Camera3D
var active: bool = false
var tool: String = "road"
var zone_pick: int = City.Z_RES
var civic_credit: bool = false   ## équipement public payé par emprunt plutôt que comptant
var item_pick: String = "chalet"
var cat_pick: String = "logement"
var road_kind: int = City.ROAD_STREET
var round_pick: bool = false     ## outil Route : on pose un rond-point au lieu de tracer
var round_at: Vector2i = Vector2i(-1, -1)
var line_kind: String = "bus"   ## outil Transports : bus ou train
var line_stops: Array = []      ## arrêts touchés pour la ligne en préparation (Vector2i)
var rot: float = 0.0
var specs: Dictionary = {}      ## réglages du joueur par type de bâtiment (voir Promo)
var composing: bool = false     ## la fiche « Votre projet » est ouverte
var sel_parcel: int = -1
var sel_edge: int = -1
var road_a: Vector2i = Vector2i(-1, -1)
var road_b: Vector2i = Vector2i(-1, -1)
var message: String = ""
var msg_bad: bool = false

var _fab: Button
var _panel: PanelContainer
var _tool_btns: Dictionary = {}
var _ctx: VBoxContainer
var _demand: HBoxContainer
var _rank_label: Label
var _msg: Label
var _launch: Button            ## action principale de la fiche projet, toujours sous le pouce
var _safe_bottom: float = 0.0
var _last_ver: int = -1
var ski_mode: SkiMode   ## outil « Domaine » (ui/ski_mode.gd)


func setup(g: Game, v: StationView, h: Hud, cam: Camera3D) -> void:
	game = g
	view = v
	hud = h
	camera = cam
	ski_mode = SkiMode.new(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_fab()
	_build_panel()
	_panel.visible = false
	_launch = _button("", Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0), 50.0)
	_launch.visible = false
	_launch.pressed.connect(launch)
	add_child(_launch)
	sync_visibility()


func sync_visibility() -> void:
	var on: bool = game != null and game.city != null
	_fab.visible = on and not active
	if not on and active:
		set_active(false)
	_update_header()
	_layout()


func set_safe(bottom: float) -> void:
	_safe_bottom = bottom
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _layout() -> void:
	if _fab == null:
		return
	var tab_h: float = 62.0 + _safe_bottom
	_fab.position = Vector2(12.0, size.y - tab_h - 12.0 - 52.0)
	_launch.position = Vector2(14.0, size.y - _safe_bottom - 58.0)
	_launch.size = Vector2(size.x - 28.0, 50.0)
	var ph: float = _panel.get_combined_minimum_size().y
	_panel.size = Vector2(size.x, ph)
	_panel.position = Vector2(0.0, size.y - ph)
	hud.place_compass(_panel.position.y - 12.0 if active else -1.0)


## Haut du bandeau d'outils (les touchers plus bas ne visent pas la carte).
func panel_top() -> float:
	return _panel.position.y if active else size.y


# =============================================================================================
# Construction de l'interface
# =============================================================================================

static func _style(bg: Color, border: Color, radius: int, bw: int = 1) -> StyleBoxFlat:
	var s: StyleBoxFlat = Kit.flat(bg, radius, border, bw, 8.0)
	return s


static func _button(text: String, bg: Color, fg: Color, border: Color, h: float = 46.0) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, h)
	for st: String in ["normal", "hover", "pressed", "disabled"]:
		var c: Color = bg.darkened(0.12) if st == "pressed" else (Color(bg, 0.45) if st == "disabled" else bg)
		b.add_theme_stylebox_override(st, _style(c, border, 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for fc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(fc, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.5))
	b.add_theme_font_size_override("font_size", 14)
	return b


func _build_fab() -> void:
	_fab = _button("", Kit.CORAL.darkened(0.06), Color.WHITE, Color(1, 1, 1, 0.25), 52.0)
	_fab.custom_minimum_size = Vector2(140, 52)
	for st: String in ["normal", "hover", "pressed"]:
		var fs: StyleBoxFlat = _fab.get_theme_stylebox(st) as StyleBoxFlat
		fs.set_corner_radius_all(26)
		fs.shadow_color = Color(0.25, 0.05, 0.02, 0.35)
		fs.shadow_size = 9
		fs.shadow_offset = Vector2(0, 3)
	_fab.tooltip_text = "Construire"
	var h: HBoxContainer = Kit.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	var ic: ToolGlyph = ToolGlyph.new()
	ic.glyph = "build"
	ic.color = Color.WHITE
	ic.custom_minimum_size = Vector2(22, 22)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l: Label = Kit.label("Construire", "H2")
	l.add_theme_color_override("font_color", Color.WHITE)
	h.add_child(l)
	_fab.add_child(h)
	_fab.pressed.connect(func() -> void: set_active(true))
	add_child(_fab)


func _build_panel() -> void:
	_panel = PanelContainer.new()
	var st: StyleBoxFlat = Kit.flat(Color(Kit.CREAM, 0.98), 0, Color(0, 0, 0, 0), 0, 10.0)
	st.corner_radius_top_left = 26
	st.corner_radius_top_right = 26
	st.shadow_color = Color(0, 0, 0, 0.18)
	st.shadow_size = 12
	_panel.add_theme_stylebox_override("panel", st)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var m: MarginContainer = MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(m)
	var v: VBoxContainer = Kit.vbox(8)
	m.add_child(v)
	# En-tête : rang de la ville (touche = fiche de la ville), demande, bouton Terminer.
	var head: HBoxContainer = Kit.hbox(8)
	var rank_btn: Button = _button("", Color(Kit.CREAM, 1.0), Kit.INK, Kit.LINE, 44.0)
	rank_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rv: HBoxContainer = Kit.hbox(10)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.set_anchors_preset(Control.PRESET_FULL_RECT)
	rv.offset_left = 10
	rv.offset_right = -8
	_rank_label = Kit.label("", "H2")
	_rank_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rv.add_child(_rank_label)
	_demand = Kit.hbox(6)
	_demand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_demand.alignment = BoxContainer.ALIGNMENT_END
	_demand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(_demand)
	rank_btn.add_child(rv)
	rank_btn.pressed.connect(func() -> void: PagesCity.show_city(hud, game))
	head.add_child(rank_btn)
	var done: Button = _button("Terminer", Kit.INK, Kit.BRASS_LIGHT, Kit.BRASS, 44.0)
	done.custom_minimum_size.x = 96
	done.pressed.connect(func() -> void: set_active(false))
	head.add_child(done)
	v.add_child(head)
	# Outils.
	var tools: HBoxContainer = Kit.hbox(6)
	for t: Array in TOOLS:
		var key: String = String(t[0])
		var b: Button = _button("", Kit.PAPER, Kit.INK, Kit.LINE, 58.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		var tv: VBoxContainer = Kit.vbox(2)
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.set_anchors_preset(Control.PRESET_FULL_RECT)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		var g: ToolGlyph = ToolGlyph.new()
		g.glyph = key
		g.color = Kit.INK
		g.custom_minimum_size = Vector2(24, 24)
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tv.add_child(g)
		var tl: Label = Kit.label(String(t[1]), "Caption")
		tl.add_theme_font_size_override("font_size", 11)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(tl)
		b.add_child(tv)
		b.text = ""
		b.set_meta("tool", key)
		b.tooltip_text = String(t[1])
		b.pressed.connect(func() -> void: set_tool(key))
		tools.add_child(b)
		_tool_btns[key] = b
	v.add_child(tools)
	_ctx = Kit.vbox(6)
	v.add_child(_ctx)
	_msg = Kit.label("", "Small", true)
	v.add_child(_msg)
	var pad: Control = Control.new()
	pad.custom_minimum_size = Vector2(0, 0)
	pad.name = "SafePad"
	v.add_child(pad)


# =============================================================================================
# États
# =============================================================================================

## Nouvelle partie : outils remis à leur choix par défaut.
func reset() -> void:
	set_active(false)
	tool = "road"
	zone_pick = City.Z_RES
	item_pick = "chalet"
	cat_pick = "logement"
	road_kind = City.ROAD_STREET
	round_pick = false
	line_kind = "bus"


func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	_panel.visible = on
	hud._tabbar.visible = not on
	hud.markers.visible = not on  # étiquettes de prix masquées : la carte reste lisible pendant les travaux
	if on:
		hud.close_sheet()
		set_tool(tool)
	else:
		_clear_selection()
		view.set_ghost("", -1, 0.0, false)
		view.set_preview([] as Array[int], [] as Array[int], true)
	view.set_overlay(on)
	sync_visibility()
	toggled.emit(on)
	_layout()
	_layout.call_deferred()


func set_tool(key: String) -> void:
	tool = key
	_clear_selection()
	for k: String in _tool_btns:
		var b: Button = _tool_btns[k]
		var on: bool = k == key
		b.set_pressed_no_signal(on)
		var bg: Color = Kit.INK if on else Kit.PAPER
		for st: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, _style(bg, Kit.BRASS if on else Kit.LINE, 12))
		var tv: VBoxContainer = b.get_child(0) as VBoxContainer
		var g: ToolGlyph = tv.get_child(0) as ToolGlyph
		g.color = Kit.BRASS_LIGHT if on else Kit.INK
		g.queue_redraw()
		(tv.get_child(1) as Label).add_theme_color_override("font_color", Kit.BRASS_LIGHT if on else Kit.SLATE_SOFT)
	match key:
		"road":
			_say("Touchez un coin de parcelle pour le départ, puis un autre pour l'arrivée.")
		"zone":
			_say("Choisissez une zone puis touchez les parcelles. Les promoteurs y construiront selon la demande.")
		"buy":
			_say("Touchez une parcelle de la commune (desservie par une route) pour voir son prix.")
		"build":
			_say("Choisissez une catégorie, un bâtiment, puis touchez une parcelle. Les services publics se posent sur une parcelle de la commune.")
		"line":
			_say(_line_hint())
		"ski":
			_say(ski_mode.hint())
		"demolish":
			_say("Touchez une route, une place ou une zone à effacer.")
	_rebuild_ctx()


func _clear_selection() -> void:
	sel_parcel = -1
	sel_edge = -1
	road_a = Vector2i(-1, -1)
	road_b = Vector2i(-1, -1)
	round_at = Vector2i(-1, -1)
	line_stops = []
	if ski_mode != null:
		ski_mode.clear()
	if view != null:
		view.set_project({}, Vector2.ZERO, 0.0)
		view.set_ghost("", -1, 0.0, false)
		view.set_preview([] as Array[int], [] as Array[int], true)


func _say(text: String, bad: bool = false) -> void:
	message = text
	msg_bad = bad
	if _msg != null:
		_msg.text = text
		_msg.add_theme_color_override("font_color", Kit.RED if bad else Kit.SLATE_SOFT)


func _after_action(err: String, ok_text: String) -> void:
	if err != "":
		_say(err, true)
	else:
		_say(ok_text)
	view.refresh()
	hud.refresh_bar()
	_rebuild_ctx()
	_update_header()


# =============================================================================================
# Carte
# =============================================================================================

## Toucher sur la carte pendant le mode Construire (point au sol, ou null).
## Toucher une parcelle vide hors du mode Construire : on ouvre l'outil qui convient, parcelle déjà choisie.
func open_parcel(p: int) -> void:
	if game == null or game.city == null or p < 0 or not game.city.is_empty(p):
		return
	var c: City = game.city
	if c.owner[p] == City.PLAYER:
		set_active(true)
		set_tool("build")
		var at: Vector2 = City.center(p)
		on_map_tap(Vector2(10, 10), Vector3(at.x, 0.0, at.y))
	elif c.owner[p] == City.COMMUNE and c.can_buy(p) == "":
		set_active(true)
		set_tool("buy")
		var at2: Vector2 = City.center(p)
		on_map_tap(Vector2(10, 10), Vector3(at2.x, 0.0, at2.y))


func on_map_tap(screen: Vector2, ground: Variant) -> void:
	if not active or composing or ground == null or (_panel.position.y > 0.0 and screen.y >= panel_top()):
		return
	var g: Vector3 = ground
	match tool:
		"road":
			var n: Vector2i = City.node_at(g.x, g.z)
			if n.x < 0:
				_say("Hors de la vallée constructible.", true)
				return
			if round_pick:
				round_at = n
				var rerr: String = game.city.round_error(game, n)
				view.set_preview([] as Array[int], [] as Array[int], rerr == "", n)
				_say(rerr if rerr != "" else "Rond-point · %s. Le trafic tourne sans s'arrêter, les parcelles autour gagnent %d %%." % [Catalog.money(City.ROUND_COST), int(City.ROUND_BONUS * 100.0)], rerr != "")
				_rebuild_ctx()
				return
			if road_a.x < 0:
				road_a = n
				road_b = Vector2i(-1, -1)
				_say("Départ posé. Touchez le point d'arrivée.")
			elif n == road_a:
				_say("Touchez un autre point pour l'arrivée.")
			else:
				road_b = n
				var cost: int = game.city.road_cost(City.road_path(road_a, road_b), road_kind)
				_say("%s de %d m · %s. Validez ou touchez un autre point." % ["Avenue" if road_kind == City.ROAD_AVENUE else "Rue",
					City.road_path(road_a, road_b).size() * int(City.CELL), Catalog.money(cost)])
			_show_road_preview()
			_rebuild_ctx()
		"zone":
			var p: int = City.parcel_at(g.x, g.z)
			if p < 0:
				return
			var z: int = zone_pick
			if game.city.zone[p] == z and z != City.Z_NONE:
				z = City.Z_NONE
			var err: String = game.city.set_zone(game, p, z)
			_after_action(err, "%s : parcelle %s." % [City.ZONE_NAMES[z], "zonée" if z != City.Z_NONE else "sans zone"])
		"buy":
			sel_parcel = City.parcel_at(g.x, g.z)
			if sel_parcel >= 0 and game.city.owner[sel_parcel] == City.PLAYER and game.city.is_empty(sel_parcel):
				set_tool("build")   # déjà à vous : on passe à la construction
				on_map_tap(screen, ground)
				return
			view.set_preview([] as Array[int], _one(sel_parcel), game.city.can_buy(sel_parcel) == "")
			_say(game.city.can_buy(sel_parcel) if game.city.can_buy(sel_parcel) != "" else "Parcelle à vendre par la commune.", game.city.can_buy(sel_parcel) != "")
			_rebuild_ctx()
		"build":
			var p2: int = City.parcel_at(g.x, g.z)
			if p2 != sel_parcel and p2 >= 0:
				rot = game.city.facing(p2)
			sel_parcel = p2
			_show_ghost()
			_rebuild_ctx()
		"line" when line_kind == "train":
			sel_parcel = City.parcel_at(g.x, g.z)
			_show_rail_preview()
			_rebuild_ctx()
		"line":
			var n2: Vector2i = City.node_at(g.x, g.z)
			if not game.city.node_on_road(n2):
				_say("Posez l'arrêt sur une route (un croisement ou un coin de parcelle).", true)
				return
			if not line_stops.is_empty() and line_stops[line_stops.size() - 1] == n2:
				line_stops.pop_back()
			else:
				line_stops.append(n2)
			_show_line_preview()
			_rebuild_ctx()
		"ski":
			ski_mode.on_tap(g)
		"demolish":
			sel_edge = _edge_near(g)
			sel_parcel = City.parcel_at(g.x, g.z) if sel_edge < 0 else -1
			var what: String = _demolish_label()
			view.set_preview(_one(sel_edge), _one(sel_parcel if what != "" else -1), what != "")
			var why: String = "Rien à démolir ici."
			if sel_parcel >= 0 and game.city.bld[sel_parcel] >= 0:
				why = Promo.wreck_error(game, game.building(game.city.bld[sel_parcel]))
			_say(what if what != "" else why, what == "")
			_rebuild_ctx()


static func _one(v: int) -> Array[int]:
	var out: Array[int] = []
	if v >= 0:
		out.append(v)
	return out


func _edge_near(g: Vector3) -> int:
	var fx: float = (g.x - City.X0) / City.CELL
	var fz: float = (g.z - City.Z0) / City.CELL
	var dx: float = absf(fx - roundf(fx)) * City.CELL
	var dz: float = absf(fz - roundf(fz)) * City.CELL
	var key: int = -1
	if dz < 5.5 and dz <= dx:
		key = City.edge_key(floori(fx), roundi(fz), 0)
	elif dx < 5.5:
		key = City.edge_key(roundi(fx), floori(fz), 1)
	return key if key >= 0 and game.city.has_road(key) else -1


func _demolish_label() -> String:
	if sel_edge >= 0:
		return "Tronçon de route sélectionné."
	if sel_parcel < 0:
		return ""
	if game.city.feature[sel_parcel] == City.F_PLACE:
		return "Place publique sélectionnée."
	if game.city.feature[sel_parcel] == City.F_RAIL:
		return "Chemin de fer sélectionné : la gare et toute la voie seront démontées."
	if game.city.feature[sel_parcel] == City.F_CIVIC and not game.firms.at(sel_parcel).is_empty():
		var fd: Dictionary = game.firms.at(sel_parcel)
		return "%s : l'entreprise disparaît et son prêt est à solder. La vendre rapporte bien plus." % Firms.label(fd) if float(fd["share"]) >= 0.99 else ""
	if sel_parcel == game.casino.p:
		return "Casino : il disparaît avec son autorisation%s." % (", et son prêt est à solder" if game.casino.loan > 0 else "")
	if game.city.feature[sel_parcel] == City.F_CIVIC:
		return "%s sélectionnée : ses effets disparaîtront." % String(City.item(String(game.city.civic_at(sel_parcel)["id"]))["name"])
	if game.city.bld[sel_parcel] >= 0:
		var b: Building = game.building(game.city.bld[sel_parcel])
		if Promo.wreck_error(game, b) != "":
			return ""
		return "%s : démolition et prêts à solder, %s. La parcelle reste à vous." % [b.name, Catalog.money(Promo.wreck_cost(game, b))]
	if game.city.bld[sel_parcel] < 0 and game.city.zone[sel_parcel] != City.Z_NONE and game.city.owner[sel_parcel] in [City.COMMUNE, City.PLAYER]:
		return "Zone %s sélectionnée." % City.ZONE_NAMES[game.city.zone[sel_parcel]].to_lower()
	return ""


func _show_road_preview() -> void:
	var edges: Array[int] = []
	if road_b.x >= 0:
		edges = City.road_path(road_a, road_b)
	view.set_preview(edges, [], true, road_a)
	if road_b.x >= 0:
		_say("%s · %s. Validez ou touchez un autre point." % ["Avenue" if road_kind == City.ROAD_AVENUE else "Rue",
			Catalog.money(game.city.road_cost(edges, road_kind))])


func _line_hint() -> String:
	if line_kind == "train":
		if not game.city.rail.is_empty():
			return "Votre gare est en service : un train descend vers la vallée toutes les deux minutes." if game.city.rail_open() else "Chantier du chemin de fer : premier train dans %s." % Catalog.days(int(game.city.rail["left"]))
		return "Touchez la parcelle de la future gare, au bord d'une rue. La voie descend de là vers la vallée, plein sud."
	return "Touchez les arrêts dans l'ordre, sur les routes. Le bus suit la route d'un arrêt à l'autre."


## Aperçu du chemin de fer : la gare et la voie jusqu'au bas de la vallée.
func _show_rail_preview() -> void:
	var c: City = game.city
	var err: String = c.rail_error(game, sel_parcel, civic_credit)
	var path: Array[int] = City.rail_path(sel_parcel) if c.rail.is_empty() else [] as Array[int]
	view.set_preview([] as Array[int], path, err == "")
	_say(err if err != "" else "Gare et %d m de voie · %s (%s) · ouverture dans %s · exploitation %s / mois. Terrains à moins de %d m : +%d %%." % [path.size() * int(City.CELL),
		Kit.short_money(City.rail_cost(sel_parcel)), _shares(c.funding(game, "rail", City.rail_cost(sel_parcel), civic_credit)), Catalog.days(City.RAIL_DAYS), Catalog.money(City.RAIL_MONTH), int(City.RAIL_RADIUS), int(City.RAIL_BONUS * 100.0)], err != "")


func _validate_rail() -> void:
	var err: String = game.city.build_rail(game, sel_parcel, civic_credit)
	if err == "":
		_clear_selection()
	_after_action(err, "Chantier lancé : premier train dans %s." % Catalog.days(City.RAIL_DAYS))


func _validate_round() -> void:
	var err: String = game.city.build_round(game, round_at)
	if err == "":
		_clear_selection()
	_after_action(err, "Rond-point ouvert. Touchez un autre carrefour pour en ajouter un.")


## Deux ou trois choix côte à côte, un seul actif.
func _segment(choices: Array[Array], current: Variant, pick: Callable) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox(6)
	for ch: Array in choices:
		var on: bool = str(ch[0]) == str(current)
		var b: Button = _button(String(ch[1]), Kit.INK if on else Kit.PAPER, Kit.BRASS_LIGHT if on else Kit.INK, Kit.BRASS if on else Kit.LINE, 44.0)
		b.add_theme_font_size_override("font_size", 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val: Variant = ch[0]
		b.pressed.connect(func() -> void: pick.call(val))
		h.add_child(b)
	return h


## Aperçu de la ligne : tracé par la route et arrêts.
## Comptant ou emprunt sur 15 ans pour votre part d'un équipement public.
func _credit_choice(f_cash: Dictionary, f_loan: Dictionary, after: Callable) -> HBoxContainer:
	return _segment([[false, "Comptant · %s" % Kit.short_money(int(f_cash["down"]))],
		[true, "Emprunt · %s + %s / mois" % [Kit.short_money(int(f_loan["down"])), Catalog.money(int(f_loan["monthly"]))]]] as Array[Array], civic_credit, func(val: Variant) -> void:
			civic_credit = bool(val)
			after.call()
			_rebuild_ctx())


## Qui paie : commune, région, vous.
static func _shares(f: Dictionary) -> String:
	var parts: Array[String] = []
	if int(f["commune"]) > 0:
		parts.append("commune %s" % Kit.short_money(int(f["commune"])))
	if int(f["region"]) > 0:
		parts.append("région %s" % Kit.short_money(int(f["region"])))
	parts.append("vous %s" % Kit.short_money(int(f["you"])))
	return ", ".join(PackedStringArray(parts))


func _show_line_preview() -> void:
	var edges: Array[int] = []
	var route: Array[Vector2i] = []
	if line_stops.size() >= 2:
		route = game.city.line_route(line_stops)
	for i: int in route.size() - 1:
		var a: Vector2i = route[i]
		var b: Vector2i = route[i + 1]
		edges.append(City.edge_key(mini(a.x, b.x), mini(a.y, b.y), 0 if a.y == b.y else 1))
	var last: Vector2i = line_stops[line_stops.size() - 1] if not line_stops.is_empty() else Vector2i(-1, -1)
	view.set_preview(edges, [] as Array[int], line_stops.size() < 2 or not route.is_empty(), last)
	if line_stops.size() >= 2:
		var err: String = game.city.line_error(game, line_stops)
		_say(err if err != "" else "%d arrêts, %d m de trajet · exploitation %s / mois. Ajoutez un arrêt ou ouvrez la ligne." % [line_stops.size(),
			(route.size() - 1) * int(City.CELL), Catalog.money(City.LINE_MONTH + City.STOP_MONTH * line_stops.size())], err != "")
	elif line_stops.size() == 1:
		_say("Premier arrêt posé. Touchez l'arrêt suivant.")


func _show_ghost() -> void:
	view.set_project({}, Vector2.ZERO, 0.0)
	if sel_parcel < 0:
		view.set_ghost("", -1, 0.0, false)
		return
	var err: String = game.city.can_build(game, item_pick, sel_parcel, spec())
	var it: Dictionary = game.city.project(item_pick, spec())
	# Un projet possible se voit tel qu'il sera ; un projet refusé reste un fantôme rouge.
	var free: bool = Promo.COMPOSABLE.has(item_pick) and game.city.is_empty(sel_parcel) and game.city.buildable[sel_parcel]
	if free and (err == "" or composing):
		view.set_ghost("", -1, 0.0, false)
		var land: Array[int] = _one(sel_parcel)
		var face: float = rot
		if bool(spec().get("wide", false)):
			var mate: Dictionary = game.city.partner(sel_parcel)
			land.append(int(mate["q"]))
			face = float(mate["rot"])
		view.set_project(it, game.city.site_center(sel_parcel, spec()), face)
		view.set_preview([] as Array[int], land, err == "")
	else:
		view.set_ghost(item_pick, sel_parcel, rot, err == "")
		view.set_preview([] as Array[int], [] as Array[int], true)
	if err != "":
		_say(err, true)
	elif it.has("firm"):
		var plan2: Dictionary = game.city.funding(game, item_pick, int(it["cost"]), civic_credit)
		var y: int = game.firms.year_net(game, game.firms.sample(game, item_pick))
		var loud: float = float((it["nuis"] as Array)[1])
		_say("%s · %s%s · %s · bénéfice estimé %s%s par an.%s%s" % [String(it["name"]), Kit.short_money(int(it["cost"])),
			", dont prêt %s" % Kit.short_money(int(plan2["loan"])) if int(plan2["loan"]) > 0 else "", Catalog.days(int(it["days"])), "+" if y >= 0 else "", Kit.short_money(y),
			" Bruit et camions : préférez une zone d'artisanat à l'écart." if loud > 0.0 else "",
			"" if game.city.owner[sel_parcel] == City.PLAYER else " Terrain loué à la commune."])
	elif it.has("casino"):
		var plan3: Dictionary = game.city.funding(game, item_pick, int(it["cost"]), civic_credit)
		var yc: int = int(game.casino.year(game)["net"])
		_say("Casino · %s%s · %s · bénéfice estimé %s%s par an. À l'écart des logements, il gênera moins." % [Kit.short_money(int(it["cost"])),
			", dont prêt %s" % Kit.short_money(int(plan3["loan"])) if int(plan3["loan"]) > 0 else "", Catalog.days(int(it["days"])), "+" if yc >= 0 else "", Kit.short_money(yc)])
	elif it.has("prestige"):
		var up: int = game.city.gain_if_open(game, item_pick, sel_parcel)
		_say("%s · %s en trois tranches · %s · +%s par an.%s" % [String(it["name"]), Kit.short_money(int(it["cost"])), Catalog.days(int(it["days"])), Kit.short_money(Prestige.year(game, item_pick)),
			" Vos biens et terrains autour prendront +%s." % Kit.short_money(up) if up >= 500 else ""])
	elif String(it["kind"]) == "civic":
		var f: Dictionary = game.city.funding(game, item_pick, int(it["cost"]), civic_credit)
		var gain: int = game.city.gain_if_open(game, item_pick, sel_parcel)
		_say("%s · %s (%s) · %s · entretien %s / mois.%s" % [String(it["name"]), Kit.short_money(int(it["cost"])), _shares(f),
			Catalog.days(int(it["days"])), Catalog.money(int(it["upkeep"])),
			" Vos terrains et biens autour prendront +%s." % Kit.short_money(gain) if gain >= 500 else " Achetez des terrains à côté avant l'ouverture : ils prendront de la valeur."])
	else:
		var plan: Dictionary = game.city.finance(game, it)
		var bank: String = ""
		if int(plan["loan"]) > 0:
			bank = " · prêt %s, soit %s / mois à la livraison%s" % [Kit.short_money(int(plan["loan"])), Catalog.money(int(plan["monthly"])),
				" (plafonné par vos revenus)" if bool(plan["capped"]) else ""]
		_say("%s · apport %s%s · %s" % [String(it["name"]), Catalog.money(int(plan["down"])), bank,
			"tout de suite" if int(it["days"]) == 0 else "livré en " + Catalog.days(int(it["days"]))])


# =============================================================================================
# Zone de contexte (sous les outils)
# =============================================================================================

func _rebuild_ctx() -> void:
	for c: Node in _ctx.get_children():
		_ctx.remove_child(c)
		c.queue_free()
	match tool:
		"ski":
			ski_mode.build_ctx(_ctx)
		"road":
			_ctx.add_child(_segment([[City.ROAD_STREET, "Rue · %s" % Kit.short_money(City.ROAD_COST)], [City.ROAD_AVENUE, "Avenue · %s" % Kit.short_money(City.AVENUE_COST)],
				["round", "Rond-point"]] as Array[Array], "round" if round_pick else road_kind, func(val: Variant) -> void:
					round_pick = val is String
					if round_pick:
						_clear_selection()
						_say("Touchez un carrefour d'au moins trois rues : %s le rond-point." % Catalog.money(City.ROUND_COST))
					else:
						road_kind = int(val)
						_say("Avenue : plus large, arbres et lampadaires des deux côtés, +6 % de valeur le long. Tracez sur une rue pour l'élargir." if road_kind == City.ROAD_AVENUE else "Rue : le gabarit simple, %s par tronçon de 24 m." % Catalog.money(City.ROAD_COST))
						if road_b.x >= 0:
							_show_road_preview()
					_rebuild_ctx()))
			if round_pick:
				var rb2: Button = _button("Poser le rond-point · %s" % Catalog.money(City.ROUND_COST), Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0))
				rb2.disabled = round_at.x < 0 or game.city.round_error(game, round_at) != ""
				rb2.pressed.connect(_validate_round)
				_ctx.add_child(rb2)
				_layout.call_deferred()
				return
			var row: HBoxContainer = Kit.hbox(8)
			var cancel: Button = _button("Annuler", Kit.PAPER, Kit.INK, Kit.LINE)
			cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cancel.disabled = road_a.x < 0
			cancel.pressed.connect(func() -> void:
				_clear_selection()
				_say("Tracé annulé. Touchez un point de départ.")
				_rebuild_ctx())
			row.add_child(cancel)
			var cost: int = game.city.road_cost(City.road_path(road_a, road_b), road_kind) if road_b.x >= 0 else 0
			var ok: Button = _button("Tracer · %s" % Catalog.money(cost) if road_b.x >= 0 else "Tracer la route", Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0))
			ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ok.disabled = road_b.x < 0
			ok.pressed.connect(_validate_road)
			row.add_child(ok)
			_ctx.add_child(row)
		"zone":
			var grid: GridContainer = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 6)
			grid.add_theme_constant_override("v_separation", 6)
			for z: int in [City.Z_RES, City.Z_COM, City.Z_TOUR, City.Z_ART, City.Z_NATURE, City.Z_NONE]:
				var on: bool = z == zone_pick
				var label: String = City.ZONE_NAMES[z] if z != City.Z_NONE else "Effacer"
				var b: Button = _button(label, ZONE_UI[z] if on else Kit.PAPER, Kit.PAPER if on else Kit.INK, ZONE_UI[z], 44.0)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if not on:
					var dot: StyleBoxFlat = _style(Kit.PAPER, ZONE_UI[z], 12, 2)
					b.add_theme_stylebox_override("normal", dot)
					b.add_theme_stylebox_override("hover", dot)
				var zz: int = z
				b.set_meta("zone", z)
				b.pressed.connect(func() -> void:
					zone_pick = zz
					_say("Touchez les parcelles à passer en « %s »." % City.ZONE_NAMES[zz].to_lower() if zz != City.Z_NONE else "Touchez les parcelles dont on efface la zone.")
					_rebuild_ctx())
				grid.add_child(b)
			_ctx.add_child(grid)
		"buy":
			if sel_parcel >= 0:
				var c: City = game.city
				var info: Label = Kit.label("%s · %s · %s" % [Catalog.district(City.district_at(City.center(sel_parcel)))["name"],
					City.ZONE_NAMES[c.zone[sel_parcel]], "desservie" if c.road_access(sel_parcel) else "sans route"], "Small", true)
				_ctx.add_child(info)
				var price: int = c.parcel_price(game, sel_parcel)
				var bb: Button = _button("Acheter · %s" % Catalog.money(price), Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0))
				bb.disabled = c.can_buy(sel_parcel) != ""
				bb.pressed.connect(func() -> void:
					var p: int = sel_parcel
					var err: String = game.city.buy_parcel(game, p)
					if err == "":
						view.set_preview([] as Array[int], [] as Array[int], true)
						_after_action(err, "Parcelle à vous. Choisissez ce que vous voulez y bâtir.")
						# Enchaîne directement sur la construction, parcelle déjà choisie.
						set_tool("build")
						var at: Vector2 = City.center(p)
						on_map_tap(Vector2(10, 10), Vector3(at.x, 0.0, at.y))
						return
					_after_action(err, ""))
				_ctx.add_child(bb)
		"build":
			var cats: GridContainer = GridContainer.new()
			cats.columns = 4
			cats.add_theme_constant_override("h_separation", 5)
			cats.add_theme_constant_override("v_separation", 5)
			for ca: Array in City.CATS:
				var ck: String = String(ca[0])
				var con: bool = ck == cat_pick
				var cb: Button = _button(String(ca[2]), Kit.INK if con else Color(Kit.CREAM, 1.0), Kit.BRASS_LIGHT if con else Kit.INK, Kit.BRASS if con else Kit.LINE, 40.0)
				cb.add_theme_font_size_override("font_size", 12)
				cb.custom_minimum_size.x = 0
				cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				cb.tooltip_text = String(ca[1])
				for st2: String in ["normal", "hover", "pressed", "disabled"]:
					var sb: StyleBoxFlat = (cb.get_theme_stylebox(st2) as StyleBoxFlat).duplicate() as StyleBoxFlat
					sb.content_margin_left = 2
					sb.content_margin_right = 2
					cb.add_theme_stylebox_override(st2, sb)
				cb.set_meta("cat", ck)
				cb.pressed.connect(func() -> void: _pick_cat(ck))
				cats.add_child(cb)
			_ctx.add_child(cats)
			var grid2: GridContainer = GridContainer.new()
			grid2.columns = {3: 3, 6: 3, 8: 4, 7: 4, 4: 4}.get(City.items_in(cat_pick).size(), 5)
			grid2.add_theme_constant_override("h_separation", 6)
			grid2.add_theme_constant_override("v_separation", 6)
			for it: Dictionary in City.items_in(cat_pick):
				grid2.add_child(_item_card(it))
			_ctx.add_child(grid2)
			var row3: HBoxContainer = Kit.hbox(8)
			var rb: Button = _button("Tourner", Kit.PAPER, Kit.INK, Kit.LINE)
			rb.custom_minimum_size.x = 84
			rb.disabled = sel_parcel < 0
			rb.pressed.connect(func() -> void:
				rot = fmod(rot + 90.0, 360.0)
				_show_ghost())
			row3.add_child(rb)
			if Promo.COMPOSABLE.has(item_pick):
				var pb: Button = _button("Composer", Kit.PAPER, Kit.INK, Kit.LINE)
				pb.custom_minimum_size.x = 104
				pb.disabled = sel_parcel < 0 or not game.city.is_empty(sel_parcel) or game.city.owner[sel_parcel] != City.PLAYER
				pb.pressed.connect(compose)
				row3.add_child(pb)
			var it2: Dictionary = game.city.project(item_pick, spec())
			var civ: bool = String(it2["kind"]) == "civic"
			if civ:
				var ic: int = int(it2["cost"])
				var lent: Dictionary = game.city.funding(game, item_pick, ic, true)
				if (it2.has("firm") or it2.has("casino") or it2.has("prestige")) and int(lent["loan"]) <= 0:
					civic_credit = false
				else:
					_ctx.add_child(_credit_choice(game.city.funding(game, item_pick, ic, false), lent, _show_ghost))
			var due: int = int((game.city.funding(game, item_pick, int(it2["cost"]), civic_credit) if civ else game.city.finance(game, it2))["down"])
			var vb: Button = _button("Construire · %s" % Kit.short_money(due), Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0))
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.disabled = sel_parcel < 0 or game.city.can_build(game, item_pick, sel_parcel, spec()) != ""
			vb.pressed.connect(_validate_build)
			row3.add_child(vb)
			_ctx.add_child(row3)
			if sel_parcel >= 0 and game.city.owner[sel_parcel] == City.PLAYER and game.city.is_empty(sel_parcel):
				_ctx.add_child(_resale_row())
		"line":
			var c: City = game.city
			_ctx.add_child(_segment([["bus", "Bus"], ["train", "Train"]] as Array[Array], line_kind, func(val: Variant) -> void:
				line_kind = String(val)
				_clear_selection()
				_say(_line_hint())
				_rebuild_ctx()))
			if line_kind == "train":
				if c.rail.is_empty():
					if sel_parcel >= 0:
						var rc: int = City.rail_cost(sel_parcel)
						_ctx.add_child(_credit_choice(c.funding(game, "rail", rc, false), c.funding(game, "rail", rc, true), _show_rail_preview))
					var tb: Button = _button("Construire la gare · %s" % Kit.short_money(int(c.funding(game, "rail", City.rail_cost(sel_parcel), civic_credit)["down"])) if sel_parcel >= 0 else "Construire la gare", Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0))
					tb.disabled = c.rail_error(game, sel_parcel, civic_credit) != ""
					tb.pressed.connect(_validate_rail)
					_ctx.add_child(tb)
				_layout.call_deferred()
				return
			var row4: HBoxContainer = Kit.hbox(8)
			var lc: Button = _button("Annuler", Kit.PAPER, Kit.INK, Kit.LINE)
			lc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lc.disabled = line_stops.is_empty()
			lc.pressed.connect(func() -> void:
				_clear_selection()
				_say("Ligne annulée. Touchez le premier arrêt.")
				_rebuild_ctx())
			row4.add_child(lc)
			var ob: Button = _button("Ouvrir la ligne · %s" % Kit.short_money(c.line_cost(line_stops)) if line_stops.size() >= 2 else "Ouvrir la ligne", Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0))
			ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ob.disabled = c.line_error(game, line_stops) != ""
			ob.pressed.connect(_validate_line)
			row4.add_child(ob)
			_ctx.add_child(row4)
			for li: int in c.lines.size():
				var lr: HBoxContainer = Kit.hbox(8)
				var ll: Label = Kit.label("Ligne %d · %d arrêts" % [li + 1, (c.lines[li] as Array).size()], "Small")
				ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lr.add_child(ll)
				var fb: Button = _button("Fermer", Kit.PAPER, Kit.INK, Kit.LINE, 44.0)
				fb.custom_minimum_size.x = 88
				var idx: int = li
				fb.pressed.connect(func() -> void:
					game.city.close_line(game, idx)
					_after_action("", "Ligne %d fermée." % (idx + 1)))
				lr.add_child(fb)
				_ctx.add_child(lr)
		"demolish":
			var db: Button = _button("Démolir", Kit.CORAL.darkened(0.08), Kit.PAPER, Color(0, 0, 0, 0))
			db.disabled = _demolish_label() == ""
			db.pressed.connect(func() -> void:
				var err: String = game.city.demolish(game, sel_parcel, sel_edge)
				_clear_selection()
				_after_action(err, "C'est fait."))
			_ctx.add_child(db)
	_layout.call_deferred()


## Terrain nu à vous : sa valeur du jour et la revente en deux touches.
func _resale_row() -> Button:
	var s: Dictionary = game.city.land_sale(game, sel_parcel)
	var gain: int = int(s["net"]) - int(s["paid"])
	var tail: String = ""
	if int(s["paid"]) > 0:
		tail = " (%s%s)" % ["+" if gain >= 0 else "", Kit.short_money(gain)]
	var b: Button = _button("Revendre le terrain nu · %s%s" % [Kit.short_money(int(s["net"])), tail], Kit.PAPER, Kit.INK, Kit.LINE, 44.0)
	b.set_meta("resale", true)
	b.pressed.connect(func() -> void:
		if not b.has_meta("armed"):
			b.set_meta("armed", true)
			b.text = "Toucher encore pour vendre %s" % Kit.short_money(int(s["net"]))
			return
		var err: String = game.city.sell_parcel(game, sel_parcel)
		if err == "":
			_clear_selection()
		_after_action(err, "Terrain vendu. Un promoteur y bâtira sans doute."))
	return b


func _item_card(it: Dictionary) -> Button:
	var id: String = String(it["id"])
	var on: bool = id == item_pick
	var b: Button = _button("", Kit.INK if on else Kit.PAPER, Kit.INK, Kit.BRASS if on else Kit.LINE, 92.0)
	b.custom_minimum_size = Vector2(0, 92)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = Kit.vbox(0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 4
	v.offset_right = -4
	v.offset_top = 4
	v.alignment = BoxContainer.ALIGNMENT_BEGIN
	var pic: String = Photo.id_for_item(id)
	if Photo.has(pic):
		var ph: Photo = Photo.make(pic, Vector2(0, 48), 9.0)
		ph.frame = Kit.BRASS if on else Color(0, 0, 0, 0)
		v.add_child(ph)
	else:
		var g: ToolGlyph = ToolGlyph.new()
		g.glyph = "item_" + id
		g.color = Kit.BRASS_LIGHT if on else Kit.INK
		g.custom_minimum_size = Vector2(22, 48)
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(g)
	var n: Label = Kit.label(String(it["short"]), "Small")
	if City.items_in(cat_pick).size() >= 6:
		n.add_theme_font_size_override("font_size", 12)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_color_override("font_color", Kit.PAPER if on else Kit.INK)
	v.add_child(n)
	var c: Label = Kit.label(Kit.short_money(game.city.priced(it)), "Caption")
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_theme_color_override("font_color", Kit.BRASS_LIGHT if on else Kit.SLATE_SOFT)
	v.add_child(c)
	b.add_child(v)
	b.set_meta("item", id)
	b.tooltip_text = String(it["name"])
	b.pressed.connect(func() -> void:
		item_pick = id
		if sel_parcel >= 0:
			_show_ghost()
		else:
			_say("%s : %s Touchez une de vos parcelles." % [String(it["name"]), String(it["blurb"])])
		_rebuild_ctx())
	return b


func _pick_cat(cat: String) -> void:
	cat_pick = cat
	var first: Array[Dictionary] = City.items_in(cat)
	var keep: bool = false
	for it: Dictionary in first:
		if String(it["id"]) == item_pick:
			keep = true
	if not keep and not first.is_empty():
		item_pick = String(first[0]["id"])
	if sel_parcel >= 0:
		_show_ghost()
	_rebuild_ctx()


func _validate_line() -> void:
	var err: String = game.city.open_line(game, line_stops)
	if err == "":
		_clear_selection()
	_after_action(err, "Ligne ouverte : le bus marque chaque arrêt. Les parcelles à moins de 40 m d'un arrêt prennent de la valeur.")


func _validate_road() -> void:
	var b: Vector2i = road_b
	var err: String = game.city.build_road(game, road_a, road_b, road_kind)
	if err == "":
		road_a = b
		road_b = Vector2i(-1, -1)
		_show_road_preview()
	_after_action(err, "Route tracée. Continuez depuis ce point, ou touchez Annuler.")


func _validate_build() -> void:
	var it: Dictionary = City.item(item_pick)
	var err: String = game.city.start_build(game, item_pick, sel_parcel, rot, spec())
	if err == "" and bool(spec().get("sale", false)):
		_clear_selection()
		_after_action(err, "Bureau de vente ouvert. Le chantier démarre dès les premières réservations.")
		return
	if err == "":
		_clear_selection()
	_after_action(err, "%s : %s." % [String(it["name"]), "inaugurée" if int(it["days"]) == 0 else "chantier lancé, ouverture dans " + Catalog.days(int(it["days"]))])


# =============================================================================================
# Projet composé (fiche « Votre projet », ui/pages.gd)
# =============================================================================================

## Réglages du bâtiment choisi. Tant que le joueur n'a rien décidé, la façade varie d'une parcelle à l'autre.
func spec() -> Dictionary:
	if String(City.item(item_pick).get("kind", "")) == "civic":
		return {"credit": civic_credit}
	if not Promo.COMPOSABLE.has(item_pick):
		return {}
	var d: Dictionary = Promo.default_spec(item_pick)
	if sel_parcel >= 0:
		d["facade"] = SimRng.hash2(sel_parcel, 5, 71) % 4
	d.merge(specs.get(item_pick, {}) as Dictionary, true)
	# Le réglage « deux parcelles » ne vaut que là où la voisine est disponible et à vous.
	d["wide"] = bool(d["wide"]) and bool(game.city.partner(sel_parcel).get("owned", false))
	return Promo.clean(game.city, item_pick, d)


func set_spec(key: String, val: Variant) -> void:
	if not specs.has(item_pick):
		specs[item_pick] = {}
	(specs[item_pick] as Dictionary)[key] = val
	_show_ghost()
	if key == "wide" and composing:
		compose_view.emit(sel_parcel)   # le terrain change de taille : la caméra recadre


func compose() -> void:
	if sel_parcel < 0 or not Promo.COMPOSABLE.has(item_pick):
		return
	composing = true
	hud.set_quiet(true)
	_launch.visible = true
	_panel.visible = false
	_show_ghost()
	hud.open_page("project", sel_parcel)
	compose_view.emit(sel_parcel)


## Libellé et état du bouton de lancement, tenus à jour par la fiche.
func set_launch(text: String, ok: bool) -> void:
	_launch.text = text
	_launch.disabled = not ok


func launch() -> void:
	_validate_build()
	if sel_parcel < 0:
		hud.close_sheet()


func _end_compose() -> void:
	composing = false
	hud.set_quiet(false)
	_launch.visible = false
	compose_view.emit(-1)
	_panel.visible = active
	if active:
		_rebuild_ctx()


# =============================================================================================
# Bandeau de la ville et étiquettes des chantiers
# =============================================================================================

func _update_header() -> void:
	var c: City = game.city
	if c == null:
		return
	_rank_label.text = c.tier_name()   # habitants : barre du haut (fiche Habitants)
	for ch: Node in _demand.get_children():
		_demand.remove_child(ch)
		ch.queue_free()
	# Cycle C : au lieu des barres H/C/T, ce qui manque le plus aux habitants, en clair (détail : fiche Habitants).
	var need: Label = Kit.label(c.people.short_need(c), "Small")
	need.add_theme_color_override("font_color", Kit.GREEN if c.people.advice(c).is_empty() else Kit.RED)
	if hud.guide != null and hud.guide.in_tutorial():
		# Parcours guidé : une seule consigne à la fois (les besoins des habitants viendront après).
		need.text = "Étape %d / %d" % [game.guide + 1, Game.GUIDE_STEPS]
		need.add_theme_color_override("font_color", Kit.BRASS_DARK)
	need.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_demand.add_child(need)


func _process(_delta: float) -> void:
	if game == null or game.city == null:
		return
	if composing and (hud._stack.is_empty() or not hud._sheet.visible):
		_end_compose()
	# Le bouton Construire et le badge s'effacent quand une fiche est ouverte (ils la recouvraient).
	var sheet_open: bool = hud._sheet != null and hud._sheet.visible
	_fab.visible = not active and not sheet_open
	if game.city.version != _last_ver:
		_last_ver = game.city.version
		_update_header()
		if active and tool == "build" and sel_parcel >= 0:
			_rebuild_ctx()
	var pad: Control = _panel.find_child("SafePad", true, false) as Control
	if pad != null and pad.custom_minimum_size.y != _safe_bottom:
		pad.custom_minimum_size.y = _safe_bottom
		_layout()
	queue_redraw()


func _draw() -> void:
	# Étiquettes des chantiers du joueur (le système d'étiquettes de la carte ne les connaît pas).
	if game == null or game.city == null or camera == null or not camera.is_inside_tree() or hud._modal != null:
		return
	var font: Font = Kit.base_font()
	for key: Variant in game.city.sites:
		var s: Dictionary = game.city.sites[key]
		if int(s["owner"]) != City.PLAYER:
			continue
		var b: Building = game.building(int(String(key)))
		if b == null:
			continue
		var top: Vector3 = view.top_of(b)
		if camera.is_position_behind(top):
			continue
		var p: Vector2 = camera.unproject_position(top)
		if p.y > panel_top() - 10.0:
			continue
		var txt: String = "Chantier %d %%" % int(b.progress() * 100.0)
		if Promo.is_waiting(s):
			txt = "Réservations %d / %d" % [Promo.sold_count(s), Promo.needed(s)]
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0
		var r: Rect2 = Rect2(p - Vector2(w * 0.5, 26.0), Vector2(w, 22.0))
		draw_style_box(Kit.flat(Kit.INK, 11, Kit.BRASS, 1, 4.0), r)
		draw_rect(Rect2(r.position + Vector2(6, 17), Vector2((w - 12.0) * b.progress(), 2.0)), Kit.BRASS)
		draw_string(font, r.position + Vector2(9, 15), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.BRASS_LIGHT)
	for ck: Variant in game.city.civic:
		var e: Dictionary = game.city.civic[ck]
		if int(e["left"]) <= 0:
			continue
		var cp: int = int(String(ck))
		var cc: Vector2 = City.center(cp)
		var top2: Vector3 = Vector3(cc.x, Terrain.height(cc.x, cc.y) + 9.0, cc.y)
		if camera.is_position_behind(top2):
			continue
		var p2: Vector2 = camera.unproject_position(top2)
		if p2.y > panel_top() - 10.0:
			continue
		var pr: float = game.city.civic_progress(cp)
		var txt2: String = "%s %d %%" % [String(City.item(String(e["id"]))["short"]), int(pr * 100.0)]
		var w2: float = font.get_string_size(txt2, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0
		var r2: Rect2 = Rect2(p2 - Vector2(w2 * 0.5, 26.0), Vector2(w2, 22.0))
		draw_style_box(Kit.flat(Kit.INK, 11, Kit.BRASS, 1, 4.0), r2)
		draw_rect(Rect2(r2.position + Vector2(6, 17), Vector2((w2 - 12.0) * pr, 2.0)), Kit.BRASS)
		draw_string(font, r2.position + Vector2(9, 15), txt2, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.BRASS_LIGHT)


## Barre de demande verticale : au-dessus du trait, la ville en redemande ; en dessous, l'offre dépasse.
class DemandBar extends Control:
	var letter: String = ""
	var value: float = 0.0
	var color: Color = Color.WHITE

	func _draw() -> void:
		var h: float = size.y - 12.0
		var mid: float = h * 0.5
		draw_rect(Rect2(Vector2(5, 0), Vector2(size.x - 10.0, h)), Color(0, 0, 0, 0.06))
		var v: float = clampf(value, -1.0, 1.0) * mid
		var r: Rect2 = Rect2(Vector2(5, mid - maxf(v, 0.0)), Vector2(size.x - 10.0, absf(v)))
		draw_rect(r, color if value >= 0.0 else Color(color, 0.45))
		draw_line(Vector2(2, mid), Vector2(size.x - 2.0, mid), Color(0, 0, 0, 0.35), 1.0)
		var f: Font = Kit.base_font()
		draw_string(f, Vector2(0, size.y), letter, HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, Kit.SLATE_SOFT)


## Petits pictogrammes dessinés au trait (outils et catalogue), dans le style laiton et encre du jeu.
class ToolGlyph extends Control:
	var glyph: String = ""
	var color: Color = Color.BLACK

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		var o: Vector2 = (size - Vector2(s, s)) * 0.5
		var w: float = maxf(1.6, s * 0.08)
		var c: Color = color
		var P: Callable = func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
		match glyph:
			"ski":
				SkiMode.draw_glyph(self, o, s, c, w)
			"road":
				draw_line(P.call(0.3, 0.95), P.call(0.42, 0.05), c, w, true)
				draw_line(P.call(0.7, 0.95), P.call(0.58, 0.05), c, w, true)
				for y: float in [0.2, 0.5, 0.8]:
					draw_line(P.call(0.5, y - 0.08), P.call(0.5, y + 0.06), c, w * 0.8, true)
			"zone":
				for q: Vector2 in [Vector2(0.08, 0.08), Vector2(0.54, 0.08), Vector2(0.08, 0.54), Vector2(0.54, 0.54)]:
					var rr: Rect2 = Rect2(P.call(q.x, q.y), Vector2(0.38, 0.38) * s)
					if q == Vector2(0.54, 0.54):
						draw_rect(rr, Color(c, 0.85))
					else:
						draw_rect(rr, c, false, w * 0.8)
			"buy":
				draw_arc(P.call(0.32, 0.5), s * 0.2, 0.0, TAU, 20, c, w, true)
				draw_line(P.call(0.52, 0.5), P.call(0.95, 0.5), c, w, true)
				draw_line(P.call(0.82, 0.5), P.call(0.82, 0.68), c, w, true)
				draw_line(P.call(0.92, 0.5), P.call(0.92, 0.64), c, w, true)
			"build", "item_chalet", "item_chalet_luxe":
				var roof: PackedVector2Array = PackedVector2Array([P.call(0.05, 0.5), P.call(0.5, 0.1), P.call(0.95, 0.5)])
				draw_polyline(roof, c, w * 1.2, true)
				draw_rect(Rect2(P.call(0.2, 0.48), Vector2(0.6, 0.44) * s), c, false, w)
				draw_rect(Rect2(P.call(0.42, 0.64), Vector2(0.16, 0.28) * s), c)
				if glyph == "item_chalet_luxe":
					draw_circle(P.call(0.5, 0.34), s * 0.07, c)
			"demolish":
				draw_line(P.call(0.15, 0.15), P.call(0.85, 0.85), c, w * 1.3, true)
				draw_line(P.call(0.85, 0.15), P.call(0.15, 0.85), c, w * 1.3, true)
			"item_immeuble", "item_residence", "item_hotel":
				var tall: float = 0.1 if glyph != "item_immeuble" else 0.25
				draw_rect(Rect2(P.call(0.22, tall), Vector2(0.56, 0.92 - tall) * s), c, false, w)
				var rows: int = 3 if glyph == "item_immeuble" else 4
				for i: int in rows:
					var y2: float = tall + 0.1 + float(i) * (0.8 - tall) / float(rows)
					draw_rect(Rect2(P.call(0.32, y2), Vector2(0.12, 0.08) * s), c)
					draw_rect(Rect2(P.call(0.56, y2), Vector2(0.12, 0.08) * s), c)
				if glyph == "item_hotel":
					draw_line(P.call(0.3, 0.04), P.call(0.7, 0.04), c, w, true)
			"item_commerce":
				draw_rect(Rect2(P.call(0.1, 0.4), Vector2(0.8, 0.52) * s), c, false, w)
				for i2: int in 4:
					var x0: float = 0.1 + float(i2) * 0.2
					draw_rect(Rect2(P.call(x0, 0.24), Vector2(0.2, 0.16) * s), c if i2 % 2 == 0 else Color(c, 0.35))
				draw_rect(Rect2(P.call(0.4, 0.6), Vector2(0.2, 0.32) * s), c)
			"item_garage":
				draw_polyline(PackedVector2Array([P.call(0.05, 0.92), P.call(0.05, 0.35), P.call(0.95, 0.35), P.call(0.95, 0.92)]), c, w, true)
				for y3: float in [0.5, 0.62, 0.74, 0.86]:
					draw_line(P.call(0.2, y3), P.call(0.8, y3), c, w * 0.7, true)
			"item_parking":
				draw_rect(Rect2(P.call(0.12, 0.08), Vector2(0.76, 0.84) * s), c, false, w)
				var font: Font = Kit.base_font()
				draw_string(font, P.call(0.12, 0.76), "P", HORIZONTAL_ALIGNMENT_CENTER, s * 0.76, int(s * 0.6), c)
			"line", "item_gare":
				draw_rect(Rect2(P.call(0.12, 0.12), Vector2(0.76, 0.62) * s), c, false, w)
				draw_line(P.call(0.12, 0.42), P.call(0.88, 0.42), c, w * 0.8, true)
				draw_rect(Rect2(P.call(0.22, 0.2), Vector2(0.56, 0.16) * s), Color(c, 0.5))
				draw_circle(P.call(0.3, 0.82), s * 0.08, c)
				draw_circle(P.call(0.7, 0.82), s * 0.08, c)
			"item_mairie":
				draw_polyline(PackedVector2Array([P.call(0.08, 0.42), P.call(0.5, 0.16), P.call(0.92, 0.42)]), c, w, true)
				draw_rect(Rect2(P.call(0.14, 0.42), Vector2(0.72, 0.5) * s), c, false, w)
				draw_arc(P.call(0.5, 0.34), s * 0.07, 0.0, TAU, 12, c, w * 0.7, true)
				for xx: float in [0.26, 0.42, 0.58, 0.74]:
					draw_line(P.call(xx, 0.52), P.call(xx, 0.86), c, w * 0.8, true)
				draw_line(P.call(0.5, 0.16), P.call(0.5, 0.02), c, w * 0.7, true)
			"item_ecole":
				draw_polyline(PackedVector2Array([P.call(0.06, 0.5), P.call(0.5, 0.22), P.call(0.94, 0.5)]), c, w, true)
				draw_rect(Rect2(P.call(0.14, 0.5), Vector2(0.72, 0.42) * s), c, false, w)
				draw_circle(P.call(0.5, 0.12), s * 0.08, c)
				draw_rect(Rect2(P.call(0.24, 0.6), Vector2(0.16, 0.14) * s), c)
				draw_rect(Rect2(P.call(0.6, 0.6), Vector2(0.16, 0.14) * s), c)
			"item_poste":
				draw_rect(Rect2(P.call(0.08, 0.24), Vector2(0.84, 0.54) * s), c, false, w)
				draw_polyline(PackedVector2Array([P.call(0.08, 0.26), P.call(0.5, 0.56), P.call(0.92, 0.26)]), c, w, true)
			"item_medical":
				draw_rect(Rect2(P.call(0.38, 0.1), Vector2(0.24, 0.8) * s), c)
				draw_rect(Rect2(P.call(0.1, 0.38), Vector2(0.8, 0.24) * s), c)
			"item_pompiers":
				var fl: PackedVector2Array = PackedVector2Array([P.call(0.5, 0.06), P.call(0.7, 0.36), P.call(0.8, 0.64), P.call(0.68, 0.88),
					P.call(0.5, 0.94), P.call(0.32, 0.88), P.call(0.2, 0.64), P.call(0.3, 0.36), P.call(0.5, 0.06)])
				draw_polyline(fl, c, w, true)
				draw_colored_polygon(PackedVector2Array([P.call(0.5, 0.5), P.call(0.6, 0.7), P.call(0.56, 0.84), P.call(0.44, 0.84), P.call(0.4, 0.7)]), c)
			"item_scierie":
				draw_arc(P.call(0.5, 0.5), s * 0.30, 0.0, TAU, 24, c, w, true)
				draw_circle(P.call(0.5, 0.5), s * 0.07, c)
				for t0: int in 8:
					var td: Vector2 = Vector2.RIGHT.rotated(TAU * float(t0) / 8.0)
					draw_line(P.call(0.5, 0.5) + td * s * 0.30, P.call(0.5, 0.5) + td.rotated(0.22) * s * 0.44, c, w * 1.2, true)
			"item_menuiserie":
				draw_line(P.call(0.18, 0.88), P.call(0.62, 0.40), c, w * 1.8, true)
				draw_colored_polygon(PackedVector2Array([P.call(0.42, 0.24), P.call(0.58, 0.10), P.call(0.90, 0.42), P.call(0.74, 0.56)]), c)
			"item_btp":
				draw_line(P.call(0.34, 0.92), P.call(0.34, 0.12), c, w * 1.4, true)
				draw_line(P.call(0.10, 0.26), P.call(0.92, 0.26), c, w * 1.4, true)
				draw_line(P.call(0.34, 0.12), P.call(0.80, 0.26), c, w * 0.8, true)
				draw_line(P.call(0.76, 0.26), P.call(0.76, 0.58), c, w * 0.8, true)
				draw_rect(Rect2(P.call(0.66, 0.58), Vector2(s * 0.2, s * 0.16)), c, false, w)
				draw_line(P.call(0.18, 0.92), P.call(0.50, 0.92), c, w * 1.4, true)
			"item_hydro":
				draw_colored_polygon(PackedVector2Array([P.call(0.58, 0.06), P.call(0.26, 0.54), P.call(0.47, 0.54), P.call(0.40, 0.82), P.call(0.74, 0.38), P.call(0.53, 0.38)]), c)
				draw_polyline(PackedVector2Array([P.call(0.10, 0.92), P.call(0.26, 0.86), P.call(0.42, 0.92), P.call(0.58, 0.86), P.call(0.74, 0.92), P.call(0.90, 0.86)]), c, w, true)
			"item_fromagerie":
				draw_polyline(PackedVector2Array([P.call(0.08, 0.52), P.call(0.72, 0.20), P.call(0.92, 0.52), P.call(0.92, 0.84), P.call(0.08, 0.84), P.call(0.08, 0.52), P.call(0.92, 0.52)]), c, w, true)
				draw_circle(P.call(0.34, 0.68), s * 0.06, c)
				draw_circle(P.call(0.64, 0.70), s * 0.08, c)
			"item_brasserie":
				draw_polyline(PackedVector2Array([P.call(0.20, 0.34), P.call(0.24, 0.90), P.call(0.62, 0.90), P.call(0.66, 0.34), P.call(0.20, 0.34)]), c, w, true)
				draw_arc(P.call(0.66, 0.58), s * 0.17, -PI * 0.5, PI * 0.5, 12, c, w, true)
				for mx: float in [0.28, 0.43, 0.58]:
					draw_circle(P.call(mx, 0.26), s * 0.11, c)
			"item_cars":
				draw_rect(Rect2(P.call(0.08, 0.24), Vector2(s * 0.84, s * 0.50)), c, false, w)
				draw_line(P.call(0.08, 0.50), P.call(0.92, 0.50), c, w, true)
				draw_line(P.call(0.36, 0.24), P.call(0.36, 0.50), c, w, true)
				draw_line(P.call(0.64, 0.24), P.call(0.64, 0.50), c, w, true)
				draw_circle(P.call(0.28, 0.78), s * 0.09, c)
				draw_circle(P.call(0.72, 0.78), s * 0.09, c)
			"item_blanchisserie":
				draw_rect(Rect2(P.call(0.16, 0.08), Vector2(s * 0.68, s * 0.84)), c, false, w)
				draw_line(P.call(0.16, 0.26), P.call(0.84, 0.26), c, w, true)
				draw_arc(P.call(0.5, 0.58), s * 0.21, 0.0, TAU, 24, c, w, true)
				draw_line(P.call(0.36, 0.62), P.call(0.64, 0.56), c, w, true)
			"item_dechets":
				draw_polyline(PackedVector2Array([P.call(0.2, 0.3), P.call(0.28, 0.92), P.call(0.72, 0.92), P.call(0.8, 0.3)]), c, w, true)
				draw_line(P.call(0.1, 0.26), P.call(0.9, 0.26), c, w * 1.2, true)
				draw_line(P.call(0.4, 0.16), P.call(0.6, 0.16), c, w, true)
				for xx2: float in [0.4, 0.5, 0.6]:
					draw_line(P.call(xx2, 0.42), P.call(xx2, 0.8), c, w * 0.6, true)
			"item_tourisme":
				draw_arc(P.call(0.5, 0.5), s * 0.42, 0.0, TAU, 24, c, w, true)
				draw_circle(P.call(0.5, 0.28), s * 0.07, c)
				draw_line(P.call(0.5, 0.42), P.call(0.5, 0.76), c, w * 1.4, true)
			"item_parc":
				draw_colored_polygon(PackedVector2Array([P.call(0.5, 0.06), P.call(0.8, 0.62), P.call(0.2, 0.62)]), c)
				draw_line(P.call(0.5, 0.62), P.call(0.5, 0.8), c, w, true)
				draw_line(P.call(0.08, 0.9), P.call(0.92, 0.9), c, w, true)
			"item_fetes":
				draw_polyline(PackedVector2Array([P.call(0.04, 0.2), P.call(0.5, 0.42), P.call(0.96, 0.2)]), c, w * 0.8, true)
				for i5: int in 5:
					var t2: float = (float(i5) + 0.5) / 5.0
					var x0: float = 0.04 + 0.92 * t2
					var y0: float = 0.2 + 0.22 * (1.0 - absf(t2 * 2.0 - 1.0))
					draw_colored_polygon(PackedVector2Array([P.call(x0 - 0.07, y0), P.call(x0 + 0.07, y0), P.call(x0, y0 + 0.2)]), c)
				draw_rect(Rect2(P.call(0.2, 0.66), Vector2(0.6, 0.26) * s), c, false, w)
			"item_casino":          # dôme, lanternon et façade
				draw_arc(P.call(0.5, 0.42), s * 0.22, PI, TAU, 18, c, w, true)
				draw_line(P.call(0.5, 0.2), P.call(0.5, 0.05), c, w, true)
				draw_rect(Rect2(P.call(0.08, 0.42), Vector2(0.84, 0.5) * s), c, false, w)
				for xk: float in [0.26, 0.5, 0.74]:
					draw_arc(P.call(xk, 0.68), s * 0.08, PI, TAU, 10, c, w * 0.8, true)
					draw_line(P.call(xk - 0.08, 0.68), P.call(xk - 0.08, 0.92), c, w * 0.8, true)
					draw_line(P.call(xk + 0.08, 0.68), P.call(xk + 0.08, 0.92), c, w * 0.8, true)
			"item_place":
				draw_arc(P.call(0.5, 0.62), s * 0.3, PI, TAU, 16, c, w, true)
				draw_line(P.call(0.2, 0.62), P.call(0.8, 0.62), c, w, true)
				draw_line(P.call(0.5, 0.62), P.call(0.5, 0.2), c, w, true)
				draw_circle(P.call(0.5, 0.16), s * 0.07, c)
				draw_line(P.call(0.1, 0.92), P.call(0.9, 0.92), c, w, true)
