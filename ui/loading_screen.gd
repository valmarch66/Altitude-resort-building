class_name LoadingScreen
extends CanvasLayer
## Écran de chargement : la salle d'attente de la gare de départ (même décor que l'écran web,
## ui/waiting_room/waiting_room.svg généré par tools/gen_waiting_room.py). Le décor est rendu à la
## résolution exacte de l'écran ; par-dessus : neige derrière la vitre, télécabines rouges sur le câble,
## horloge à l'heure réelle, enseigne et tableau des départs dont la jauge suit la génération du monde.
## Sur le web, il prend le relais de la page HTML (window.altitudeHandoff) sans saut visible.

const ROOM_SVG: String = "res://ui/waiting_room/waiting_room.svg"
const CABIN_SVG: String = "res://ui/waiting_room/cabin.svg"
const VIEWBOX: Rect2 = Rect2(-400, 0, 1800, 1000)
## Repères du décor (unités du SVG), recopiés de tools/gen_waiting_room.py (LAYOUT).
const GLASS: Rect2 = Rect2(314, 214, 372, 380)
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

var _root: Control
var _bg: Control
var _glass: Control
var _room_tex: Texture2D
var _cabin_tex: Texture2D
var _progress: float = 0.0
var _status_text: String = "Montée des cabines"
var _labels: Dictionary = {}       ## nom → Label posé en unités SVG
var _flakes: Array[Vector4] = []   ## x, y, rayon, vitesse (unités SVG)
var _time: float = 0.0
var _scale: float = 1.0            ## points par unité SVG
var _offset: Vector2 = Vector2.ZERO
var _web_base: float = 0.0         ## sur le web, la page a déjà rempli la moitié de la jauge


func _init() -> void:
	layer = 100


func _ready() -> void:
	if OS.has_feature("web"):
		_web_base = 0.5
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_bg = Control.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.draw.connect(_draw_room)
	_root.add_child(_bg)
	_glass = Control.new()
	_glass.clip_contents = true
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.draw.connect(_draw_outside)
	_root.add_child(_glass)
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
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1450
	for i: int in FLAKES:
		var near: bool = i % 5 == 0
		_flakes.append(Vector4(GLASS.position.x + rng.randf() * GLASS.size.x, GLASS.position.y + rng.randf() * GLASS.size.y,
			(1.8 + rng.randf() * 1.6) if near else (0.6 + rng.randf() * 1.1),
			(46.0 + rng.randf() * 30.0) if near else (16.0 + rng.randf() * 18.0)))
	_cabin_tex = _svg_texture(CABIN_SVG, "", Vector2i(60, 80) * 2)
	_fit()
	get_viewport().size_changed.connect(_fit)
	_refresh_board()
	if OS.has_feature("web"):
		_handoff.call_deferred()


## Relais avec la page web : deux images Godot affichées, puis la page s'efface en fondu.
func _handoff() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	JavaScriptBridge.eval("window.altitudeHandoff && window.altitudeHandoff()")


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
	_root.add_child(l)
	_labels[key] = l


## Met à jour la jauge (0..1) et la ligne du tableau.
func set_progress(value: float, status: String) -> void:
	_progress = clampf(value, 0.0, 1.0)
	if status != "":
		_status_text = status.trim_suffix("…").trim_suffix("...")
	_refresh_board()


## Termine : jauge pleine, fondu, puis libération.
func finish() -> void:
	set_progress(1.0, "Embarquement")
	var tw: Tween = create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_delay(0.25)
	tw.tween_callback(queue_free)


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


## Points d'écran → unités du viewport, cadrage « slice » du SVG (paysage très large : « meet »).
func _fit() -> void:
	var vp: Viewport = get_viewport()
	var u: float = AltitudeTheme.units_per_pt(vp)
	var vis: Rect2 = vp.get_visible_rect()
	_root.position = vis.position
	_root.scale = Vector2(u, u)
	_root.size = vis.size / u
	var sz: Vector2 = _root.size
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
	_room_tex = _svg_texture(ROOM_SVG, "%s %s %s %s" % [crop.position.x, crop.position.y, crop.size.x, crop.size.y], svg_px)
	for l: Label in _labels.values():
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


## Dehors (repère du vitrage) : neige lointaine, télécabines, flocons proches.
func _draw_outside() -> void:
	var c: Control = _glass
	var o: Vector2 = GLASS.position
	for f: Vector4 in _flakes:
		if f.z <= 1.7:
			c.draw_circle((Vector2(f.x, f.y) - o) * _scale, f.z * _scale, Color(1, 1, 1, 0.7))
	if _cabin_tex != null:
		var up: float = 1.0 - fmod(_time / 26.0, 1.0) * 1.15 + 0.08
		var down: float = fmod(_time / 26.0 + 0.45, 1.0) * 1.15 - 0.08
		for pair: Vector2 in [Vector2(up, 0.0), Vector2(down, 14.0)]:
			var p: Vector2 = _cable_at(pair.x, pair.y) - o
			var s: float = 0.62 * _scale
			c.draw_texture_rect(_cabin_tex, Rect2((p - Vector2(30.0 * 0.62, 1.0)) * _scale, Vector2(60, 80) * s), false)
	for f: Vector4 in _flakes:
		if f.z > 1.7:
			c.draw_circle((Vector2(f.x, f.y) - o) * _scale, f.z * _scale, Color(1, 1, 1, 0.85))
