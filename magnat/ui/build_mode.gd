class_name BuildMode
extends Control
## Mode Construire du « Hameau », pensé pour le doigt : un bouton rond ouvre un bandeau d'outils en bas d'écran
## (Route, Zoner, Acheter, Bâtir, Démolir). On touche la carte, on voit l'aperçu (tracé, parcelle, fantôme
## translucide), le coût s'affiche, on valide. La simulation reste dans City ; ce nœud ne fait que l'appeler.

signal toggled(on: bool)

const TOOLS: Array[Array] = [["road", "Route"], ["zone", "Zoner"], ["buy", "Acheter"], ["build", "Bâtir"], ["demolish", "Démolir"]]
const ZONE_UI: Array[Color] = [Color("9AA3A8"), Color("4E9A57"), Color("3F78C8"), Color("D98A35"), Color("8C735A"), Color("2F6B45")]

var game: Game
var view: StationView
var hud: Hud
var camera: Camera3D
var active: bool = false
var tool: String = "road"
var zone_pick: int = City.Z_RES
var item_pick: String = "chalet"
var rot: float = 0.0
var sel_parcel: int = -1
var sel_edge: int = -1
var road_a: Vector2i = Vector2i(-1, -1)
var road_b: Vector2i = Vector2i(-1, -1)
var message: String = ""
var msg_bad: bool = false

var _fab: Button
var _badge: PanelContainer
var _badge_label: Label
var _panel: PanelContainer
var _tool_btns: Dictionary = {}
var _ctx: VBoxContainer
var _demand: HBoxContainer
var _rank_label: Label
var _msg: Label
var _safe_bottom: float = 0.0
var _last_ver: int = -1


func setup(g: Game, v: StationView, h: Hud, cam: Camera3D) -> void:
	game = g
	view = v
	hud = h
	camera = cam
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_fab()
	_build_panel()
	_panel.visible = false
	sync_visibility()


func sync_visibility() -> void:
	var on: bool = game != null and game.city != null
	_fab.visible = on and not active
	_badge.visible = on and not active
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
	_badge.position = Vector2(12.0, _fab.position.y - 34.0)
	var ph: float = _panel.get_combined_minimum_size().y
	_panel.size = Vector2(size.x, ph)
	_panel.position = Vector2(0.0, size.y - ph)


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
	_fab = _button("", Kit.INK, Kit.BRASS_LIGHT, Kit.BRASS, 52.0)
	_fab.custom_minimum_size = Vector2(132, 52)
	var h: HBoxContainer = Kit.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	var ic: ToolGlyph = ToolGlyph.new()
	ic.glyph = "build"
	ic.color = Kit.BRASS_LIGHT
	ic.custom_minimum_size = Vector2(22, 22)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l: Label = Kit.label("Construire", "H2")
	l.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	h.add_child(l)
	_fab.add_child(h)
	_fab.pressed.connect(func() -> void: set_active(true))
	add_child(_fab)
	_badge = PanelContainer.new()
	_badge.add_theme_stylebox_override("panel", Kit.flat(Color(Kit.PAPER, 0.95), 11, Kit.BRASS, 1, 6.0))
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label = Kit.label("", "Small")
	_badge.add_child(_badge_label)
	add_child(_badge)


func _build_panel() -> void:
	_panel = PanelContainer.new()
	var st: StyleBoxFlat = Kit.flat(Color(Kit.PAPER, 0.98), 0, Kit.BRASS, 0, 10.0)
	st.border_width_top = 1
	st.border_color = Kit.BRASS
	st.corner_radius_top_left = 16
	st.corner_radius_top_right = 16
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
	var rank_btn: Button = _button("", Color(Kit.CREAM, 1.0), Kit.INK, Color(Kit.BRASS, 0.7), 44.0)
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
		var b: Button = _button("", Kit.PAPER, Kit.INK, Color(Kit.BRASS, 0.6), 58.0)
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
			b.add_theme_stylebox_override(st, _style(bg, Kit.BRASS if on else Color(Kit.BRASS, 0.6), 12))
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
			_say("Choisissez un bâtiment puis touchez une de vos parcelles.")
		"demolish":
			_say("Touchez une route, une place ou une zone à effacer.")
	_rebuild_ctx()


func _clear_selection() -> void:
	sel_parcel = -1
	sel_edge = -1
	road_a = Vector2i(-1, -1)
	road_b = Vector2i(-1, -1)
	if view != null:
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
func on_map_tap(screen: Vector2, ground: Variant) -> void:
	if not active or ground == null or (_panel.position.y > 0.0 and screen.y >= panel_top()):
		return
	var g: Vector3 = ground
	match tool:
		"road":
			var n: Vector2i = City.node_at(g.x, g.z)
			if n.x < 0:
				_say("Hors de la vallée constructible.", true)
				return
			if road_a.x < 0:
				road_a = n
				road_b = Vector2i(-1, -1)
				_say("Départ posé. Touchez le point d'arrivée.")
			elif n == road_a:
				_say("Touchez un autre point pour l'arrivée.")
			else:
				road_b = n
				var cost: int = game.city.road_cost(City.road_path(road_a, road_b))
				_say("Tracé de %d m · %s. Validez ou touchez un autre point." % [City.road_path(road_a, road_b).size() * int(City.CELL), Catalog.money(cost)])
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
		"demolish":
			sel_edge = _edge_near(g)
			sel_parcel = City.parcel_at(g.x, g.z) if sel_edge < 0 else -1
			var what: String = _demolish_label()
			view.set_preview(_one(sel_edge), _one(sel_parcel if what != "" else -1), what != "")
			_say(what if what != "" else "Rien à démolir ici.", what == "")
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
	if game.city.bld[sel_parcel] < 0 and game.city.zone[sel_parcel] != City.Z_NONE and game.city.owner[sel_parcel] in [City.COMMUNE, City.PLAYER]:
		return "Zone %s sélectionnée." % City.ZONE_NAMES[game.city.zone[sel_parcel]].to_lower()
	return ""


func _show_road_preview() -> void:
	var edges: Array[int] = []
	if road_b.x >= 0:
		edges = City.road_path(road_a, road_b)
	view.set_preview(edges, [], true, road_a)


func _show_ghost() -> void:
	if sel_parcel < 0:
		view.set_ghost("", -1, 0.0, false)
		return
	var err: String = game.city.can_build(game, item_pick, sel_parcel)
	view.set_ghost(item_pick, sel_parcel, rot, err == "")
	var it: Dictionary = City.item(item_pick)
	if err != "":
		_say(err, true)
	else:
		_say("%s · apport %s · %s" % [String(it["name"]), Catalog.money(game.city.down_payment(it)),
			"tout de suite" if int(it["days"]) == 0 else "livré en " + Catalog.days(int(it["days"]))])


# =============================================================================================
# Zone de contexte (sous les outils)
# =============================================================================================

func _rebuild_ctx() -> void:
	for c: Node in _ctx.get_children():
		_ctx.remove_child(c)
		c.queue_free()
	match tool:
		"road":
			var row: HBoxContainer = Kit.hbox(8)
			var cancel: Button = _button("Annuler", Kit.PAPER, Kit.INK, Color(Kit.BRASS, 0.6))
			cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cancel.disabled = road_a.x < 0
			cancel.pressed.connect(func() -> void:
				_clear_selection()
				_say("Tracé annulé. Touchez un point de départ.")
				_rebuild_ctx())
			row.add_child(cancel)
			var cost: int = game.city.road_cost(City.road_path(road_a, road_b)) if road_b.x >= 0 else 0
			var ok: Button = _button("Tracer · %s" % Catalog.money(cost) if road_b.x >= 0 else "Tracer la route", Kit.RED, Kit.PAPER, Kit.RED.darkened(0.3))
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
				var bb: Button = _button("Acheter · %s" % Catalog.money(price), Kit.RED, Kit.PAPER, Kit.RED.darkened(0.3))
				bb.disabled = c.can_buy(sel_parcel) != ""
				bb.pressed.connect(func() -> void:
					var p: int = sel_parcel
					var err: String = game.city.buy_parcel(game, p)
					if err == "":
						view.set_preview([] as Array[int], [] as Array[int], true)
						sel_parcel = -1
					_after_action(err, "Parcelle à vous. Passez à « Bâtir » pour y construire."))
				_ctx.add_child(bb)
		"build":
			var grid2: GridContainer = GridContainer.new()
			grid2.columns = 4
			grid2.add_theme_constant_override("h_separation", 6)
			grid2.add_theme_constant_override("v_separation", 6)
			for it: Dictionary in City.ITEMS:
				grid2.add_child(_item_card(it))
			_ctx.add_child(grid2)
			var row3: HBoxContainer = Kit.hbox(8)
			var rb: Button = _button("Tourner", Kit.PAPER, Kit.INK, Color(Kit.BRASS, 0.6))
			rb.custom_minimum_size.x = 96
			rb.disabled = sel_parcel < 0
			rb.pressed.connect(func() -> void:
				rot = fmod(rot + 90.0, 360.0)
				_show_ghost())
			row3.add_child(rb)
			var it2: Dictionary = City.item(item_pick)
			var vb: Button = _button("Construire · %s" % Kit.short_money(game.city.down_payment(it2)), Kit.RED, Kit.PAPER, Kit.RED.darkened(0.3))
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.disabled = sel_parcel < 0 or game.city.can_build(game, item_pick, sel_parcel) != ""
			vb.pressed.connect(_validate_build)
			row3.add_child(vb)
			_ctx.add_child(row3)
		"demolish":
			var db: Button = _button("Démolir", Kit.RED, Kit.PAPER, Kit.RED.darkened(0.3))
			db.disabled = _demolish_label() == ""
			db.pressed.connect(func() -> void:
				var err: String = game.city.demolish(game, sel_parcel, sel_edge)
				_clear_selection()
				_after_action(err, "C'est fait."))
			_ctx.add_child(db)
	_layout.call_deferred()


func _item_card(it: Dictionary) -> Button:
	var id: String = String(it["id"])
	var on: bool = id == item_pick
	var b: Button = _button("", Kit.INK if on else Kit.PAPER, Kit.INK, Kit.BRASS if on else Color(Kit.BRASS, 0.5), 66.0)
	b.custom_minimum_size = Vector2(0, 66)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = Kit.vbox(0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var g: ToolGlyph = ToolGlyph.new()
	g.glyph = "item_" + id
	g.color = Kit.BRASS_LIGHT if on else Kit.INK
	g.custom_minimum_size = Vector2(22, 20)
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(g)
	var n: Label = Kit.label(String(it["short"]), "Small")
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_color_override("font_color", Kit.PAPER if on else Kit.INK)
	v.add_child(n)
	var c: Label = Kit.label(Kit.short_money(int(it["cost"])), "Caption")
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


func _validate_road() -> void:
	var b: Vector2i = road_b
	var err: String = game.city.build_road(game, road_a, road_b)
	if err == "":
		road_a = b
		road_b = Vector2i(-1, -1)
		_show_road_preview()
	_after_action(err, "Route tracée. Continuez depuis ce point, ou touchez Annuler.")


func _validate_build() -> void:
	var it: Dictionary = City.item(item_pick)
	var err: String = game.city.start_build(game, item_pick, sel_parcel, rot)
	if err == "":
		_clear_selection()
	_after_action(err, "%s : %s." % [String(it["name"]), "inaugurée" if int(it["days"]) == 0 else "chantier lancé, livraison dans " + Catalog.days(int(it["days"]))])


# =============================================================================================
# Bandeau de la ville et étiquettes des chantiers
# =============================================================================================

func _update_header() -> void:
	var c: City = game.city
	if c == null:
		return
	_badge_label.text = "  %s · %d habitants  " % [c.tier_name(), c.pop]
	_rank_label.text = "%s · %d hab." % [c.tier_name(), c.pop]
	for ch: Node in _demand.get_children():
		_demand.remove_child(ch)
		ch.queue_free()
	for d: Array in [["H", c.demand_res, ZONE_UI[City.Z_RES]], ["C", c.demand_com, ZONE_UI[City.Z_COM]], ["T", c.demand_tour, ZONE_UI[City.Z_TOUR]]]:
		var bar: DemandBar = DemandBar.new()
		bar.letter = String(d[0])
		bar.value = float(d[1])
		bar.color = d[2] as Color
		bar.custom_minimum_size = Vector2(20, 34)
		_demand.add_child(bar)


func _process(_delta: float) -> void:
	if game == null or game.city == null:
		return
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
	if game == null or game.city == null or camera == null or not camera.is_inside_tree():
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
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0
		var r: Rect2 = Rect2(p - Vector2(w * 0.5, 26.0), Vector2(w, 22.0))
		draw_style_box(Kit.flat(Kit.INK, 11, Kit.BRASS, 1, 4.0), r)
		draw_rect(Rect2(r.position + Vector2(6, 17), Vector2((w - 12.0) * b.progress(), 2.0)), Kit.BRASS)
		draw_string(font, r.position + Vector2(9, 15), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.BRASS_LIGHT)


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
			"build", "item_chalet":
				var roof: PackedVector2Array = PackedVector2Array([P.call(0.05, 0.5), P.call(0.5, 0.1), P.call(0.95, 0.5)])
				draw_polyline(roof, c, w * 1.2, true)
				draw_rect(Rect2(P.call(0.2, 0.48), Vector2(0.6, 0.44) * s), c, false, w)
				draw_rect(Rect2(P.call(0.42, 0.64), Vector2(0.16, 0.28) * s), c)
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
			"item_place":
				draw_arc(P.call(0.5, 0.62), s * 0.3, PI, TAU, 16, c, w, true)
				draw_line(P.call(0.2, 0.62), P.call(0.8, 0.62), c, w, true)
				draw_line(P.call(0.5, 0.62), P.call(0.5, 0.2), c, w, true)
				draw_circle(P.call(0.5, 0.16), s * 0.07, c)
				draw_line(P.call(0.1, 0.92), P.call(0.9, 0.92), c, w, true)
