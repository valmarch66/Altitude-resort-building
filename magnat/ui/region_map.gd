class_name RegionMap
extends Control
## La région, plein écran : maquette de la vallée (tools/blender/region.py), six villages à toucher, liaisons animées,
## et en bas la fiche du village choisi : s'installer, s'y rendre, envoyer des fonds, ouvrir une ligne. Le temps est arrêté.

signal closed
signal travel_asked(to: int)

const DIR: String = "res://assets/region/"
const NIGHT: Color = Color("0E1930")

var hud: Hud
var g: Game
var pick: int = 0
var grant: int = 0
var _data: Dictionary = {}
var _pic: TextureRect
var _lines: Control
var _pins: Array[Button] = []
var _panel: PanelContainer
var _scroll: ScrollContainer
var _box: VBoxContainer
var _t: float = 0.0
var _y0: float = 0.0
var _s0: float = -1.0


func _init(h: Hud, sel: int = -1) -> void:
	hud = h
	g = h.game
	pick = sel if sel >= 0 else g.place


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "carte.json"))
	_data = raw as Dictionary if raw is Dictionary else {}
	var back: ColorRect = ColorRect.new()
	back.color = NIGHT
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var wide: float = minf(size.x, size.y * 0.60)
	var frame: Control = Control.new()
	frame.clip_contents = true
	frame.position = Vector2((size.x - wide) * 0.5, 0.0)
	frame.size = Vector2(wide, size.y)
	add_child(frame)
	_pic = TextureRect.new()
	_pic.texture = load(DIR + "carte.webp") as Texture2D
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_SCALE
	var k: float = maxf(wide, size.y * 0.5)
	_pic.size = Vector2(k, k * 2.0)
	_pic.position = Vector2((wide - k) * 0.5, -0.065 * size.y)
	frame.add_child(_pic)
	_lines = Control.new()
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	_pic.add_child(_lines)
	_lines.size = _pic.size
	var veil: TextureRect = TextureRect.new()
	veil.texture = Hero._gradient([[0.0, Color(NIGHT, 0.62)], [0.16, Color(NIGHT, 0.0)], [0.52, Color(NIGHT, 0.0)], [0.72, Color(NIGHT, 0.85)], [1.0, NIGHT]], false)
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.position = Vector2.ZERO
	veil.size = frame.size
	frame.add_child(veil)
	# Tête : patrimoine du groupe, fermeture.
	var head: HBoxContainer = Kit.hbox(8)
	head.position = Vector2(frame.position.x + 18.0, hud.safe_top + 14.0)
	head.size = Vector2(wide - 32.0, 46.0)
	add_child(head)
	var hv: VBoxContainer = Kit.vbox(-2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(_text("LA RÉGION", "Caption", Kit.BRASS_LIGHT))
	var tot: Label = _text(Catalog.money(g.group_worth()), "Big", Color.WHITE)
	tot.add_theme_font_size_override("font_size", 24)
	hv.add_child(tot)
	head.add_child(hv)
	var x: Button = Kit.button("Fermer", "Ghost", leave)
	x.custom_minimum_size = Vector2(92, 44)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for st: String in ["normal", "hover", "pressed"]:
		x.add_theme_stylebox_override(st, Kit.glass(22, 10.0))
	for fc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		x.add_theme_color_override(fc, Color.WHITE)
	head.add_child(x)
	# Fiche du village.
	_panel = PanelContainer.new()
	var ps: StyleBoxFlat = Kit.flat(Color(Kit.PAPER, 0.98), 22, Color(0, 0, 0, 0), 0, 0.0)
	ps.content_margin_left = 16.0
	ps.content_margin_right = 16.0
	ps.content_margin_top = 14.0
	ps.content_margin_bottom = 10.0
	ps.shadow_color = Color(0, 0, 0, 0.35)
	ps.shadow_size = 14
	_panel.add_theme_stylebox_override("panel", ps)
	var ph: float = clampf(size.y * 0.385, 270.0, 380.0)
	_panel.position = Vector2(frame.position.x + 8.0, size.y - ph - 8.0 - hud.safe_bottom)
	_panel.size = Vector2(wide - 16.0, ph)
	add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	_box = Kit.vbox(8)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_box)
	for p: int in Region.PLACES.size():
		var b: Button = Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(choose.bind(p))
		b.set_meta("place", p)
		_pins.append(b)
		_pic.add_child(b)
	refresh()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


static func _text(t: String, style: String, col: Color, wrap: bool = false) -> Label:
	var l: Label = Kit.label(t, style, wrap)
	l.add_theme_color_override("font_color", col)
	return l


func leave() -> void:
	closed.emit()
	queue_free()


func choose(p: int) -> void:
	pick = p
	grant = 0
	_scroll.scroll_vertical = 0
	refresh()


func refresh() -> void:
	for p: int in _pins.size():
		_pin(p)
	for c: Node in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	if g.region.is_open(g, pick):
		_village()
	else:
		_land()


func at(p: int) -> Vector2:
	var pins: Array = _data.get("pins", []) as Array
	return Vector2(float((pins[p] as Array)[0]), float((pins[p] as Array)[1])) * _pic.size if p < pins.size() else (Region.PLACES[p]["at"] as Vector2) * _pic.size


## Étiquette d'un village : blanche s'il est à vous, corail si vous y êtes, sombre et cadenassée sinon.
func _pin(p: int) -> void:
	var b: Button = _pins[p]
	var on: bool = g.region.is_open(g, p)
	var here: bool = p == g.place
	var bg: Color = Kit.RED if here else (Color.WHITE if on else Color(0.06, 0.10, 0.20, 0.84))
	var fg: Color = Kit.INK if on and not here else Color.WHITE
	b.text = Region.pname(p)
	b.icon = null
	b.add_theme_font_size_override("font_size", 14)
	for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(fc, fg)
	var st: StyleBoxFlat = Kit.flat(bg, 15, Kit.BRASS_LIGHT if p == pick else Color(1, 1, 1, 0.0 if on else 0.35), 3 if p == pick else 1, 0.0)
	st.content_margin_left = 11.0
	st.content_margin_right = 11.0
	st.content_margin_top = 5.0
	st.content_margin_bottom = 5.0
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 6
	for s: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, st)
	b.reset_size()
	var q: Vector2 = at(p) - Vector2(b.size.x * 0.5, b.size.y + 4.0)
	var lo: float = -_pic.position.x + 6.0
	q.x = clampf(q.x, lo, lo + minf(size.x, size.y * 0.60) - 12.0 - b.size.x)
	b.position = q
	b.z_index = 2 if p == pick else 1


# ---- Fiche --------------------------------------------------------------------------------------------

func _title(p: int) -> void:
	var d: Dictionary = Region.place(p)
	var h: HBoxContainer = Kit.hbox(8)
	var v: VBoxContainer = Kit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Kit.label(String(d["name"]), "Title"))
	v.add_child(Kit.label("%s · %s m" % [String(d["kind"]), Region.alt_text(p)], "Caption"))
	h.add_child(v)
	if p == g.place:
		h.add_child(Kit.chip("Vous êtes ici", Kit.RED))
	elif g.region.is_open(g, p):
		h.add_child(Kit.chip("À vous", Kit.GREEN))
	_box.add_child(h)


## Territoire encore fermé : ce qu'il vaut, ce qu'il demande, avec quoi démarrer.
func _land() -> void:
	var d: Dictionary = Region.place(pick)
	_title(pick)
	_box.add_child(_text(String(d["plus"]), "H2", Kit.BRASS_DARK, true))
	_box.add_child(Kit.stats_row([["Prix au m²", _pct(float(d["price"]))], ["Terrains", _pct(float(d["land"]))], ["Chantiers", _pct(float(d["build"]))]]))
	var home: Game = g.region.game_of(g, 0)
	var w: int = int(d["worth"])
	if home.city.tier < 1:
		_box.add_child(Kit.label("La région s'ouvre quand Arcelles devient un village.", "Small", true))
	if g.group_worth() < w:
		_box.add_child(Kit.kv("Patrimoine demandé", "%s sur %s" % [Kit.short_money(g.group_worth()), Kit.short_money(w)]))
		_box.add_child(Kit.progress(float(g.group_worth()) / float(w), Kit.BRASS))
	if home.city.tier < 1 or g.group_worth() < w:
		_box.add_child(Kit.label(String(d["text"]), "Small", true))
		return
	_box.add_child(Kit.label("Trésorerie confiée au nouveau village", "Caption"))
	var opts: Array = []
	for i: int in Region.GRANTS.size():
		opts.append([i, Kit.short_money(Region.GRANTS[i])])
	_box.add_child(hud.pages._seg(opts, grant, func(key: Variant) -> void:
		grant = int(key)
		refresh()))
	var err: String = g.region.found_error(g, pick, Region.GRANTS[grant])
	var b: Button = Kit.button("S'installer · %s" % Catalog.money(int(d["cost"]) + Region.GRANTS[grant]), "Accent", func() -> void:
		var e: String = g.region.found(g, pick, Region.GRANTS[grant])
		if e != "":
			hud.toast(e, "bad")
		elif hud.sound != null:
			hud.sound.play("coins")
		refresh())
	b.disabled = err != ""
	_box.add_child(b)
	_box.add_child(Kit.label(err if err != "" else "Dont %s de droits d'aménagement, comptés dans votre patrimoine." % Kit.short_money(int(d["cost"])), "Caption", true))
	_box.add_child(Kit.label(String(d["text"]), "Small", true))


static func _pct(k: float) -> String:
	var v: int = int(round((k - 1.0) * 100.0))
	return "comme ici" if v == 0 else "%s%d %%" % ["+" if v > 0 else "−", absi(v)]


## Village ouvert : son état, s'y rendre, l'approvisionner, le relier.
func _village() -> void:
	var v: Game = g.region.game_of(g, pick)
	_title(pick)
	_box.add_child(Kit.stats_row([["Rang", v.city.tier_name()], ["Habitants", str(v.city.pop)], ["Patrimoine", Kit.short_money(v.net_worth())]]))
	var row: HBoxContainer = Kit.hbox(8)
	if pick != g.place:
		var go: Button = Kit.button("S'y rendre", "Accent", func() -> void:
			travel_asked.emit(pick))
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(go)
	var gr: Button = Kit.button("Gérer le groupe", "Primary" if pick == g.place else "", func() -> void:
		leave()
		hud._stack.clear()
		hud.open_page("group", -1, {})
		hud.set_sheet_expanded(true))
	gr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gr)
	_box.add_child(row)
	if pick != g.place:
		_box.add_child(PagesGroup.funds(hud, g, pick, refresh))
	var any: bool = false
	for r: Array in Region.ROUTES:
		var a: int = int(r[0])
		var b: int = int(r[1])
		if (a != pick and b != pick) or not g.region.is_open(g, a) or not g.region.is_open(g, b):
			continue
		if not any:
			_box.add_child(Kit.section("Liaisons"))
			any = true
		_box.add_child(PagesGroup.route(hud, g, r, pick, refresh))


# ---- Dessin -------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	_lines.queue_redraw()


func _draw_lines() -> void:
	var routes: Dictionary = _data.get("routes", {}) as Dictionary
	for l: Dictionary in g.region.links:
		var a: int = mini(int(l["a"]), int(l["b"]))
		var b: int = maxi(int(l["a"]), int(l["b"]))
		var raw: Array = routes.get("%d-%d" % [a, b], []) as Array
		if raw.size() < 2:
			continue
		var pts: PackedVector2Array = PackedVector2Array()
		for q: Variant in raw:
			pts.append(Vector2(float((q as Array)[0]), float((q as Array)[1])) * _pic.size)
		var kind: String = String(l["kind"])
		var done: bool = int(l["left"]) <= 0
		var col: Color = {"bus": Color.WHITE, "train": Color("FFD98A"), "cable": Color("FF7A66")}[kind]
		if done:
			_lines.draw_polyline(pts, Color(0.05, 0.08, 0.16, 0.55), 5.5, true)
			_lines.draw_polyline(pts, col, 2.6, true)
			for i: int in (2 if kind != "cable" else 4):
				var f: float = fposmod(_t * (0.10 if kind != "cable" else 0.05) + float(i) / (2.0 if kind != "cable" else 4.0), 1.0)
				var c: Vector2 = _along(pts, f if i % 2 == 0 else 1.0 - f)
				_lines.draw_circle(c + Vector2(0, 1.5), 5.5, Color(0, 0, 0, 0.35))
				_lines.draw_circle(c, 5.0, Color.WHITE)
				_lines.draw_circle(c, 3.4, Kit.RED if kind == "cable" else Kit.INK)
		else:
			# Ligne en chantier : pointillés jusqu'à l'avancement.
			var n: int = pts.size() - 1
			var prog: float = 1.0 - float(int(l["left"])) / float(int(l["days"]))
			for i2: int in 26:
				var f0: float = float(i2) / 26.0
				_lines.draw_line(_along(pts, f0), _along(pts, f0 + 0.02), col if f0 < prog else Color(1, 1, 1, 0.45), 3.0, true)
			if n > 0 and prog > 0.0:
				_lines.draw_circle(_along(pts, prog), 4.0, col)
	for p: int in Region.PLACES.size():
		var c2: Vector2 = at(p)
		if p == g.place:
			_lines.draw_arc(c2 + Vector2(0, 14), 26.0 + 3.0 * sin(_t * 2.4), 0.0, TAU, 40, Color(Kit.RED, 0.85), 2.5, true)


static func _along(pts: PackedVector2Array, f: float) -> Vector2:
	var t: float = 0.0
	for i: int in pts.size() - 1:
		t += pts[i].distance_to(pts[i + 1])
	var want: float = t * clampf(f, 0.0, 1.0)
	for i2: int in pts.size() - 1:
		var d: float = pts[i2].distance_to(pts[i2 + 1])
		if want <= d:
			return pts[i2].lerp(pts[i2 + 1], want / maxf(d, 0.001))
		want -= d
	return pts[pts.size() - 1]


## Défilement de la fiche au doigt, même en partant d'un bouton.
func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb: InputEventMouseButton = e as InputEventMouseButton
		if mb.pressed and _panel.get_global_rect().has_point(mb.position):
			_y0 = mb.position.y
			_s0 = float(_scroll.scroll_vertical)
		else:
			_s0 = -1.0
	elif e is InputEventMouseMotion and _s0 >= 0.0:
		var dy: float = (e as InputEventMouseMotion).position.y - _y0
		if absf(dy) > 10.0:
			_scroll.scroll_vertical = int(_s0 - dy)
