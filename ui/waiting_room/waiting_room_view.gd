class_name WaitingRoomView
extends Control
## La salle d'attente de la gare de départ (même décor que l'écran web,
## ui/waiting_room/waiting_room.svg généré par tools/gen_waiting_room.py). Le décor est rendu à la
## résolution exacte de l'écran ; par-dessus : neige derrière la vitre, télécabines rouges sur le câble,
## horloge à l'heure réelle, enseigne et tableau des départs dont la jauge suit la génération du monde.
## Remplit son parent (tailles en points). Utilisée par l'écran de chargement et l'écran titre.

const ROOM_SVG: String = "res://ui/waiting_room/waiting_room.svg"
const ROOM_TITLE_SVG: String = "res://ui/waiting_room/waiting_room_title.svg"
const CABIN_SVG: String = "res://ui/waiting_room/cabin.svg"
## Menuiserie seule (cadre, croisillons, reflets) : posée par-dessus les télécabines.
const FRONT_SVG: String = "res://ui/waiting_room/window_front.svg"
const VIEWBOX: Rect2 = Rect2(-400, 0, 1800, 1000)
## Repères du décor (unités du SVG), recopiés de tools/gen_waiting_room.py (LAYOUT).
const GLASS: Rect2 = Rect2(314, 214, 372, 380)
## Cadre de fenêtre avec son ombre portée (unités SVG).
const FRAME: Rect2 = Rect2(288, 188, 424, 432)
const BOARD: Rect2 = Rect2(312, 640, 288, 104)
const CLOCK: Vector3 = Vector3(652, 692, 44)
const CABLE_A: Vector2 = Vector2(250, 318)
const CABLE_B: Vector2 = Vector2(760, 512)
const FLAKES: int = 150
const INK: Color = Color("1d3447")
const ALPINE_RED: Color = Color("a8232c")
const FLAP_GOLD: Color = Color("d9b56a")
const FLAP_CREAM: Color = Color("f1e9d8")
const FLAP_GREEN: Color = Color("9fcf9a")

## Tableau des départs et horloge visibles (l'écran titre les remplace par son menu).
var show_board: bool = true
## Étape 13 : « carte postale du jour » vue par la baie (Postcard : moment selon l'heure et la météo).
var postcard: String = ""
var _card_tex: Texture2D
var _bg: Control
var _glass: Control
var _front: Control
var _front_tex: Texture2D
var _room_tex: Texture2D
var _tex_key: String = ""
var _cabin_tex: Texture2D
var _progress: float = 0.0
var _status_text: String = "Montée des cabines"
var _labels: Dictionary = {}       ## nom → Label posé en unités SVG
var _flakes: Array[Vector4] = []   ## x, y, rayon, vitesse (unités SVG)
var _time: float = 0.0
var _scale: float = 1.0            ## points par unité SVG
var _offset: Vector2 = Vector2.ZERO
var _web_base: float = 0.0         ## part de jauge déjà remplie par la page web


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg = Control.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.draw.connect(_draw_room)
	add_child(_bg)
	_glass = Control.new()
	_glass.clip_contents = true
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.draw.connect(_draw_outside)
	add_child(_glass)
	_front = Control.new()
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	add_child(_front)
	var display: Font = AltitudeTheme.display_font()
	var flap: Font = AltitudeTheme.base_font()
	_add_label("title", "ALTITUDE", display, 46.0, INK, Vector2(500, 134), HORIZONTAL_ALIGNMENT_CENTER, 7)
	_add_label("subtitle", "GARE DE DÉPART · 1 450 M", display, 10.5, ALPINE_RED, Vector2(500, 154), HORIZONTAL_ALIGNMENT_CENTER, 3)
	_add_label("departures", "DÉPARTS", flap, 12.0, FLAP_GOLD, Vector2(324, 663), HORIZONTAL_ALIGNMENT_LEFT, 2)
	_add_label("time", "", flap, 12.0, FLAP_GOLD, Vector2(588, 663), HORIZONTAL_ALIGNMENT_RIGHT, 1)
	_add_label("line", "Télécabine du Grand Plan", flap, 12.5, FLAP_CREAM, Vector2(324, 686), HORIZONTAL_ALIGNMENT_LEFT, 0)
	_add_label("ontime", "À L'HEURE", flap, 11.0, FLAP_GREEN, Vector2(588, 686), HORIZONTAL_ALIGNMENT_RIGHT, 1)
	_add_label("step", _status_text, flap, 12.5, FLAP_CREAM, Vector2(324, 709), HORIZONTAL_ALIGNMENT_LEFT, 0)
	_add_label("pct", "", flap, 11.0, FLAP_GOLD, Vector2(588, 709), HORIZONTAL_ALIGNMENT_RIGHT, 1)
	_add_label("card", "", display, 8.5, Postcard.PAPER, Vector2(500, 576), HORIZONTAL_ALIGNMENT_CENTER, 2)
	(_labels["card"] as Label).add_theme_color_override("font_outline_color", Color(Postcard.INK, 0.85))
	(_labels["card"] as Label).add_theme_constant_override("outline_size", 6)
	if postcard == "":
		postcard = Postcard.today()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1450
	for i: int in FLAKES:
		var near: bool = i % 5 == 0
		_flakes.append(Vector4(GLASS.position.x + rng.randf() * GLASS.size.x, GLASS.position.y + rng.randf() * GLASS.size.y,
			(1.8 + rng.randf() * 1.6) if near else (0.6 + rng.randf() * 1.1),
			(46.0 + rng.randf() * 30.0) if near else (16.0 + rng.randf() * 18.0)))
	_cabin_tex = _svg_texture(CABIN_SVG, "", Vector2i(60, 80) * 2)
	resized.connect(_fit)
	_fit()
	_refresh_board()


func _add_label(key: String, text: String, font: Font, size: float, col: Color, baseline: Vector2,
		align: HorizontalAlignment, spacing: int) -> void:
	var l: Label = Label.new()
	l.text = text
	var fv: FontVariation = FontVariation.new()
	fv.base_font = font
	fv.spacing_glyph = spacing
	l.add_theme_font_override("font", fv)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = align
	l.set_meta("size", size)
	l.set_meta("baseline", baseline)
	add_child(l)
	_labels[key] = l


## Change la carte postale de la baie (Postcard.MORNING…SNOW) : heure et météo de la partie.
func set_postcard(moment: String) -> void:
	postcard = moment
	_tex_key = ""
	if is_inside_tree():
		_fit()


## Met à jour la jauge (0..1) et la ligne du tableau ; base = part déjà remplie (page web).
func set_progress(value: float, status: String, base: float = 0.0) -> void:
	_web_base = base
	_progress = clampf(value, 0.0, 1.0)
	if status != "":
		_status_text = status.trim_suffix("…").trim_suffix("...")
	_refresh_board()


func _shown_progress() -> float:
	return _web_base + (1.0 - _web_base) * _progress


func _refresh_board() -> void:
	if _labels.is_empty():
		return
	(_labels["step"] as Label).text = _status_text
	(_labels["pct"] as Label).text = "%d %%" % roundi(_shown_progress() * 100.0)
	var t: Dictionary = Time.get_time_dict_from_system()
	(_labels["time"] as Label).text = "%02d:%02d" % [int(t["hour"]), int(t["minute"])]
	_bg.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var dt: float = minf(delta, 0.05)
	for i: int in _flakes.size():
		var f: Vector4 = _flakes[i]
		f.y += f.w * dt
		f.x += (sin(_time * 0.7 + float(i)) * 8.0 + 10.0) * dt * (1.6 if f.z > 1.7 else 1.0)
		if f.y > GLASS.end.y + 4.0:
			f.y = GLASS.position.y - 4.0
			f.x = GLASS.position.x - 30.0 + randf() * (GLASS.size.x + 30.0)
		_flakes[i] = f
	_glass.queue_redraw()
	_bg.queue_redraw()


## Cadrage « slice » du SVG sur la taille du contrôle (paysage très large : « meet »).
func _fit() -> void:
	if not is_inside_tree() or size.x < 1.0 or size.y < 1.0:
		return
	var vp: Viewport = get_viewport()
	var vis: Rect2 = vp.get_visible_rect()
	var sz: Vector2 = size
	var meet: bool = sz.x / maxf(sz.y, 1.0) > 1.6
	_scale = minf(sz.x / VIEWBOX.size.x, sz.y / VIEWBOX.size.y) if meet else maxf(sz.x / VIEWBOX.size.x, sz.y / VIEWBOX.size.y)
	_offset = (sz - VIEWBOX.size * _scale) * 0.5 - VIEWBOX.position * _scale
	_bg.position = Vector2.ZERO
	_bg.size = sz
	var g: Rect2 = _to_pt(GLASS)
	_glass.position = g.position
	_glass.size = g.size
	# Décor rendu à la taille exacte en pixels (plafonnée), cadré sur la partie visible.
	var crop: Rect2 = Rect2(-_offset / _scale, sz / _scale)
	var px: Vector2 = Vector2(DisplayServer.window_get_size())
	if px.x <= 0.0 or px.y <= 0.0 or vp is SubViewport:
		px = vis.size
	var cap: float = minf(1.0, 2200.0 / maxf(px.x, px.y))
	var svg_px: Vector2i = Vector2i(maxi(64, int(px.x * cap)), maxi(64, int(px.y * cap)))
	var tex_key: String = "%s|%s" % [crop, svg_px]
	if tex_key != _tex_key:
		_tex_key = tex_key
		# Carte postale : cadrée au format de la vitre, à la résolution de l'écran.
		var gpx: Vector2 = GLASS.size * _scale * (float(svg_px.x) / maxf(sz.x, 1.0))
		var cw: float = Postcard.VIEW.size.y * GLASS.size.x / GLASS.size.y
		_card_tex = Postcard.texture(postcard, Rect2((Postcard.VIEW.size.x - cw) * 0.5, 0.0, cw, Postcard.VIEW.size.y),
			Vector2i(maxi(16, int(gpx.x)), maxi(16, int(gpx.y))))
		if _labels.has("card"):
			(_labels["card"] as Label).text = Postcard.caption(postcard)
		_room_tex = _svg_texture(ROOM_SVG if show_board else ROOM_TITLE_SVG, "%s %s %s %s" % [crop.position.x, crop.position.y, crop.size.x, crop.size.y], svg_px)
		var fpx: Vector2 = FRAME.size * _scale * (float(svg_px.x) / maxf(sz.x, 1.0))
		_front_tex = _svg_texture(FRONT_SVG, "%s %s %s %s" % [FRAME.position.x, FRAME.position.y, FRAME.size.x, FRAME.size.y],
			Vector2i(maxi(16, int(fpx.x)), maxi(16, int(fpx.y))))
	var fr: Rect2 = _to_pt(FRAME)
	_front.position = fr.position
	_front.size = fr.size
	_front.queue_redraw()
	for key: String in _labels:
		var l: Label = _labels[key]
		l.visible = show_board or not (key in ["departures", "time", "line", "ontime", "step", "pct"])
		var fs: int = maxi(6, roundi(float(l.get_meta("size")) * _scale))
		l.add_theme_font_size_override("font_size", fs)
		var font: Font = l.get_theme_font("font")
		var base: Vector2 = _to_pt_point(l.get_meta("baseline") as Vector2)
		var asc: float = font.get_ascent(fs)
		var w: float = 600.0 * _scale
		l.size = Vector2(w, font.get_height(fs))
		match l.horizontal_alignment:
			HORIZONTAL_ALIGNMENT_CENTER:
				l.position = Vector2(base.x - w * 0.5, base.y - asc)
			HORIZONTAL_ALIGNMENT_RIGHT:
				l.position = Vector2(base.x - w, base.y - asc)
			_:
				l.position = Vector2(base.x, base.y - asc)
	_bg.queue_redraw()
	_glass.queue_redraw()


## Point du décor (unités SVG) → points de ce contrôle.
func svg_to_pt(p: Vector2) -> Vector2:
	return _to_pt_point(p)


func _to_pt_point(p: Vector2) -> Vector2:
	return _offset + p * _scale


func _to_pt(r: Rect2) -> Rect2:
	return Rect2(_to_pt_point(r.position), r.size * _scale)


## Rend un fichier SVG (importé « tel quel ») en texture ; view_box vide = cadrage d'origine.
static func _svg_texture(path: String, view_box: String, px: Vector2i) -> Texture2D:
	var src: String = FileAccess.get_file_as_string(path)
	if src == "":
		return null
	var head_end: int = src.find(">")
	var vb: String = view_box
	if vb == "":
		var from: int = src.find("viewBox=\"") + 9
		vb = src.substr(from, src.find("\"", from) - from)
	var head: String = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%s\" width=\"%d\" height=\"%d\" preserveAspectRatio=\"none\"" % [vb, px.x, px.y]
	var img: Image = Image.new()
	if img.load_svg_from_string(head + src.substr(head_end), 1.0) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _draw_room() -> void:
	var c: Control = _bg
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("3b2618"))
	if _room_tex != null:
		c.draw_texture_rect(_room_tex, Rect2(Vector2.ZERO, c.size), false)
	if not show_board:
		return
	# jauge du tableau
	var g: Rect2 = _to_pt(Rect2(BOARD.position.x + 15.0, BOARD.end.y - 21.0, 260.0 * _shown_progress(), 5.0))
	if g.size.x > 0.5:
		c.draw_rect(g, FLAP_GOLD)
	# aiguilles de l'horloge (heure réelle), trotteuse rouge à palette
	var t: Dictionary = Time.get_time_dict_from_system()
	var sec: float = float(t["second"]) + fmod(_time, 1.0)
	var mins: float = float(t["minute"])
	var hours: float = float(int(t["hour"]) % 12) + mins / 60.0
	var center: Vector2 = _to_pt_point(Vector2(CLOCK.x, CLOCK.y))
	_hand(c, center, hours / 12.0 * TAU, 22.0, 6.0, 4.4, Color("141414"))
	_hand(c, center, mins / 60.0 * TAU, 36.0, 7.0, 3.4, Color("141414"))
	var a: float = minf(sec * 6.1, 360.0) / 360.0 * TAU
	_hand(c, center, a, 26.0, 10.0, 1.4, Color("b3262f"))
	c.draw_circle(center + Vector2(sin(a), -cos(a)) * 27.0 * _scale, 4.4 * _scale, Color("b3262f"))
	c.draw_circle(center, 2.2 * _scale, Color("141414"))


func _hand(c: Control, center: Vector2, angle: float, length: float, tail: float, width: float, col: Color) -> void:
	var dir: Vector2 = Vector2(sin(angle), -cos(angle))
	c.draw_line(center - dir * tail * _scale, center + dir * length * _scale, col, width * _scale, true)


func _cable_at(t: float, off: float) -> Vector2:
	return CABLE_A + (CABLE_B - CABLE_A) * t + Vector2(0.0, off + 10.0 * sin(PI * t))


func _draw_front() -> void:
	if _front_tex != null:
		_front.draw_texture_rect(_front_tex, Rect2(Vector2.ZERO, _front.size), false)


## Dehors (repère du vitrage) : neige lointaine, télécabines, flocons proches.
func _draw_outside() -> void:
	var c: Control = _glass
	var o: Vector2 = GLASS.position
	if _card_tex != null:
		c.draw_texture_rect(_card_tex, Rect2(Vector2.ZERO, c.size), false)
		# Câble de la télécabine (le décor d'origine est recouvert par la carte).
		for off: float in [0.0, 14.0]:
			var pts: PackedVector2Array = PackedVector2Array()
			for i: int in 17:
				pts.append((_cable_at(float(i) / 16.0, off) - o + Vector2(0.0, 1.0)) * _scale)
			c.draw_polyline(pts, Color(0.12, 0.12, 0.14, 0.9), maxf(1.0, 1.6 * _scale), true)
	# Flocons : seulement les jours de neige (la carte du jour dit le temps qu'il fait).
	var flakes_on: bool = _card_tex == null or postcard == Postcard.SNOW
	for f: Vector4 in _flakes:
		if f.z <= 1.7 and flakes_on:
			c.draw_circle((Vector2(f.x, f.y) - o) * _scale, f.z * _scale, Color(1, 1, 1, 0.7))
	if _cabin_tex != null:
		var up: float = 1.0 - fmod(_time / 26.0, 1.0) * 1.15 + 0.08
		var down: float = fmod(_time / 26.0 + 0.45, 1.0) * 1.15 - 0.08
		for pair: Vector2 in [Vector2(up, 0.0), Vector2(down, 14.0)]:
			var p: Vector2 = _cable_at(pair.x, pair.y) - o
			var s: float = 0.62 * _scale
			c.draw_texture_rect(_cabin_tex, Rect2((p - Vector2(30.0 * 0.62, 1.0)) * _scale, Vector2(60, 80) * s), false)
	for f: Vector4 in _flakes:
		if f.z > 1.7 and flakes_on:
			c.draw_circle((Vector2(f.x, f.y) - o) * _scale, f.z * _scale, Color(1, 1, 1, 0.85))
