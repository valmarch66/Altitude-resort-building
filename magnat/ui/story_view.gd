class_name StoryView
extends Control
## Scène plein écran (accueil, tutoriel, histoire) : grande illustration qui glisse lentement, neige, dégradé nuit, portrait
## en médaillon et réplique qui s'écrit. Un appui montre toute la phrase, le suivant passe à la suite.
## Réplique : [personnage, humeur, texte, illustration facultative].

signal finished(pick: String)

const NAMES: Dictionary = {"victoire": "Victoire Delmas", "valbrune": "Armand Valbrune", "": ""}
## Point fort de chaque illustration (part de la largeur), gardé à l'écran quand l'image est recadrée en portrait.
const FOCUS: Dictionary = {"prologue": 0.56, "achat": 0.50, "batir": 0.42, "ski": 0.50, "chapitre1": 0.45, "chapitre2": 0.50, "chapitre3": 0.55, "chapitre4": 0.47,
	"chapitre5": 0.64, "chapitre6": 0.52}
const DRY: Array[String] = ["prologue", "chapitre3", "chapitre4"]      ## à l'intérieur ou sans neige : pas de flocons
const SPEED: float = 62.0       ## lettres par seconde

var data: Dictionary = {}       ## {art, title, kick, lines, choice, phase}
var last_label: String = "Continuer"
var skippable: bool = false
var safe_top: float = 0.0
var safe_bottom: float = 0.0
var _i: int = -1
var _t: float = 0.0
var _shown: float = 0.0
var _art_id: String = ""
var _art: TextureRect
var _old: TextureRect
var _fade: float = 1.0
var _shade: TextureRect
var _grad: Gradient
var _snow: Snow
var _face: Panel
var _face_tex: TextureRect
var _name: Label
var _kick: Label
var _title: Label
var _text: Label
var _box: VBoxContainer
var _foot: VBoxContainer
var _dots: HBoxContainer
var _next: Button
var _skip: Button
var _answered: bool = false


func setup(d: Dictionary) -> void:
	data = d


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var bg: ColorRect = ColorRect.new()
	bg.color = Kit.NIGHT
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_old = _picture()
	_art = _picture()
	_shade = TextureRect.new()
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.14, 0.50, 0.73, 1.0])
	g.colors = PackedColorArray([Color(Kit.NIGHT, 0.55), Color(Kit.NIGHT, 0.0), Color(Kit.NIGHT, 0.0), Kit.NIGHT, Kit.NIGHT])
	var gt: GradientTexture2D = GradientTexture2D.new()
	gt.gradient = g
	gt.width = 4
	gt.height = 256
	gt.fill_to = Vector2(0, 1)
	_shade.texture = gt
	_grad = g
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_snow = Snow.new()
	_snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_snow)
	_snow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_kick = Kit.label(String(data.get("kick", "")), "Brass")
	_kick.add_theme_color_override("font_color", Kit.BRASS)
	_kick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_kick)
	_title = Kit.label(String(data.get("title", "")).to_upper(), "Title")
	_title.add_theme_font_override("font", Kit.caps_font(3))
	_title.add_theme_font_size_override("font_size", 23)
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.add_theme_color_override("font_shadow_color", Color(Kit.NIGHT, 0.75))
	_title.add_theme_constant_override("shadow_outline_size", 10)
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_box = Kit.vbox(6)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_name = Kit.label("", "H2")
	_name.add_theme_font_override("font", Kit.display_font())
	_name.add_theme_font_size_override("font_size", 19)
	_name.add_theme_color_override("font_color", Kit.BRASS)
	_box.add_child(_name)
	_text = Kit.label("", "Body", true)
	_text.add_theme_font_size_override("font_size", 18)
	_text.add_theme_color_override("font_color", Kit.CREAM)
	_text.add_theme_constant_override("line_spacing", 4)
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_box.add_child(_text)
	_foot = Kit.vbox(10)
	add_child(_foot)
	_dots = Kit.hbox(6)
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_face = medal("victoire", 84.0)
	_face_tex = _face.get_meta("tex") as TextureRect
	add_child(_face)
	_skip = Kit.button("Passer", "Ghost", func() -> void: _end(""))
	_skip.add_theme_color_override("font_color", Color(Kit.CREAM, 0.85))
	_skip.custom_minimum_size = Vector2(72, 44)
	_skip.visible = skippable
	add_child(_skip)
	resized.connect(_place)
	gui_input.connect(_on_input)
	_go(0)


func _picture() -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t


## Portrait rond cerclé de laiton. Le TextureRect intérieur est dans la métadonnée « tex ».
static func medal(who: String, side: float) -> Panel:
	var ring: Panel = Panel.new()
	ring.custom_minimum_size = Vector2(side, side)
	ring.size = Vector2(side, side)
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st: StyleBoxFlat = Kit.flat(Kit.BRASS, int(side * 0.5), Color("FFE2A6"), 1, 0.0)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 8
	st.shadow_offset = Vector2(0, 2)
	st.corner_detail = 16
	ring.add_theme_stylebox_override("panel", st)
	var hole: Panel = Panel.new()
	hole.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hs: StyleBoxFlat = Kit.flat(Kit.CREAM_DEEP, int(side * 0.5), Color(0, 0, 0, 0), 0, 0.0)
	hs.corner_detail = 16
	hole.add_theme_stylebox_override("panel", hs)
	ring.add_child(hole)
	hole.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
	var rim: float = maxf(2.0, side * 0.04)
	hole.offset_left = rim
	hole.offset_top = rim
	hole.offset_right = -rim
	hole.offset_bottom = -rim
	var t: TextureRect = TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.texture = face(who, "")
	hole.add_child(t)
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.set_meta("tex", t)
	return ring


static func face(who: String, mood: String) -> Texture2D:
	for id: String in [who + "_" + mood, who]:
		var path: String = "res://assets/people/%s.webp" % id
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


func _line() -> Array:
	var ls: Array = data.get("lines", []) as Array
	return (ls[_i] as Array) if _i >= 0 and _i < ls.size() else ["", "", ""]


func _count() -> int:
	return (data.get("lines", []) as Array).size()


func _go(i: int) -> void:
	_i = i
	_shown = 0.0
	# Le titre s'affiche à l'ouverture, puis laisse toute la place à l'image.
	if _title.visible and i > 0:
		var tw: Tween = create_tween()
		for n: Label in [_title, _kick]:
			tw.parallel().tween_property(n, "modulate:a", 0.0, 0.5)
	var l: Array = _line()
	var who: String = String(l[0])
	_set_art(String(l[3]) if l.size() > 3 else String(data.get("art", "")))
	_name.text = String(NAMES.get(who, who))
	_name.visible = who != ""
	_face.visible = who != ""
	if who != "":
		_face_tex.texture = face(who, String(l[1]))
	_text.text = String(l[2])
	_text.visible_ratio = 0.0
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if who != "" else HORIZONTAL_ALIGNMENT_CENTER
	_foot_build()
	_place()


func _foot_build() -> void:
	for c: Node in _foot.get_children():
		_foot.remove_child(c)
		c.queue_free()
	var last: bool = _i >= _count() - 1
	var ch: Dictionary = data.get("choice", {}) as Dictionary
	if last and not ch.is_empty() and not _answered:
		for key: String in ["a", "b"]:
			var opt: Array = ch[key] as Array
			_foot.add_child(_option(key, String(opt[0]), String(opt[1])))
		return
	var dots: HBoxContainer = Kit.hbox(6)
	dots.alignment = BoxContainer.ALIGNMENT_CENTER
	for i: int in _count():
		var p: Panel = Panel.new()
		p.custom_minimum_size = Vector2(20 if i == _i else 7, 7)
		p.add_theme_stylebox_override("panel", Kit.flat(Kit.BRASS if i <= _i else Color(1, 1, 1, 0.25), 4, Color(0, 0, 0, 0), 0, 0.0))
		dots.add_child(p)
	_foot.add_child(dots)
	_next = Kit.button(last_label if last else "Suivant", "", _advance)
	for st: String in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = Kit.flat(Kit.OR if st != "pressed" else Kit.OR.darkened(0.18), 10, Color("F0D08A"), 1, 13.0)
		sb.shadow_color = Color(Kit.BRASS, 0.28)
		sb.shadow_size = 10
		_next.add_theme_stylebox_override(st, sb)
	for fc: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_next.add_theme_color_override(fc, Kit.NIGHT)
	_next.add_theme_font_size_override("font_size", 17)
	_next.custom_minimum_size = Vector2(0, 54)
	_foot.add_child(_next)


## Carte de choix : l'action, puis sa conséquence.
func _option(key: String, title: String, sub: String) -> Button:
	var b: Button = Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 86)
	b.set_meta("story_pick", key)
	for st: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, Kit.flat(Color(1, 1, 1, 0.08 if st != "pressed" else 0.2), 18, Kit.BRASS, 1, 12.0))
	var v: VBoxContainer = Kit.vbox(1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	var t: Label = Kit.label(title, "H2")
	t.add_theme_color_override("font_color", Kit.BRASS_LIGHT)
	v.add_child(t)
	var s: Label = Kit.label(sub, "Caption", true)
	s.add_theme_color_override("font_color", Kit.MIST)
	v.add_child(s)
	b.pressed.connect(func() -> void: _choose(key))
	return b


var _pick: String = ""


## Le personnage répond au choix, puis la scène se termine.
func _choose(key: String) -> void:
	_pick = key
	_answered = true
	var ch: Dictionary = data["choice"] as Dictionary
	(data["lines"] as Array).append(ch["say_" + key])
	_go(_count() - 1)


func _set_art(id: String) -> void:
	if id == _art_id or id == "":
		return
	var path: String = "res://assets/story/%s.webp" % id
	if not ResourceLoader.exists(path):
		return
	_old.texture = _art.texture
	_art.texture = load(path) as Texture2D
	_fade = 0.0 if _art_id != "" else 1.0
	_art_id = id
	_snow.visible = id not in DRY
	_t = 0.0


## Un appui : toute la phrase d'abord, puis la suite.
func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _text.visible_ratio < 1.0:
			_shown = 9999.0
		elif _i < _count() - 1:
			_advance()


func _advance() -> void:
	if _i < _count() - 1:
		_go(_i + 1)
	else:
		_end(_pick)


func _end(pick: String) -> void:
	finished.emit(pick)


func _place() -> void:
	if _box == null or size.x < 10.0:
		return
	var w: float = minf(size.x - 40.0, 560.0)
	var x: float = (size.x - w) * 0.5
	var foot_h: float = _foot.get_combined_minimum_size().y
	_foot.position = Vector2(x, size.y - safe_bottom - 22.0 - foot_h)
	_foot.size = Vector2(w, foot_h)
	var top: float = minf(size.y * 0.685, _foot.position.y - 158.0)
	_box.position = Vector2(x, top + (30.0 if _face.visible else 12.0))
	_box.size = Vector2(w, 0.0)
	_text.custom_minimum_size.x = w
	_face.position = Vector2(x, top - 58.0)
	_name.custom_minimum_size.x = w
	_kick.position = Vector2(60.0, safe_top + 22.0)
	_kick.size = Vector2(size.x - 120.0, 0.0)
	# Un titre long rétrécit un peu au lieu de déborder.
	var fs: int = 23
	while fs > 15 and _title.get_theme_font("font").get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 48.0:
		fs -= 1
	_title.add_theme_font_size_override("font_size", fs)
	_title.position = Vector2(12.0, safe_top + 40.0)
	_title.size = Vector2(size.x - 24.0, 0.0)
	_skip.position = Vector2(size.x - 80.0, safe_top + 8.0)
	_frame_art()


## L'illustration glisse lentement de gauche à droite. Sur un téléphone tenu droit, elle commence sous le titre :
## le visage n'est jamais caché par les lettres.
func _frame_art() -> void:
	var tall: bool = size.y > size.x * 1.2
	var y0: float = safe_top + 52.0 if tall else 0.0
	var h: float = size.y * (0.70 if tall else 0.75) - y0
	if tall:
		_grad.offsets = PackedFloat32Array([0.0, (y0 + 2.0) / size.y, (y0 + 84.0) / size.y, (y0 + h * 0.62) / size.y, (y0 + h - 6.0) / size.y])
		_grad.colors = PackedColorArray([Kit.NIGHT, Kit.NIGHT, Color(Kit.NIGHT, 0.0), Color(Kit.NIGHT, 0.0), Kit.NIGHT])
	for t: TextureRect in [_old, _art]:
		if t.texture == null:
			continue
		var ts: Vector2 = t.texture.get_size()
		var k: float = maxf(h / ts.y, size.x / ts.x) * (1.0 if tall else 1.04)
		t.size = ts * k
		var id: String = t.texture.resource_path.get_file().get_basename()
		var f: float = float(FOCUS.get(id, 0.5)) + 0.05 * sin(_t * 0.22 - 0.6)
		t.position = Vector2(clampf(size.x * 0.5 - f * t.size.x, size.x - t.size.x, 0.0), y0 if tall else minf(0.0, (h - t.size.y) * 0.5))


func _process(delta: float) -> void:
	_t += delta
	_shown += delta * SPEED
	var n: int = maxi(1, _text.text.length())
	_text.visible_ratio = clampf(_shown / float(n), 0.0, 1.0)
	_fade = minf(1.0, _fade + delta * 2.2)
	_art.modulate.a = _fade
	_frame_art()


## Neige légère devant l'illustration.
class Snow extends Control:
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		for i: int in 34:
			var k: float = 0.4 + 0.6 * fposmod(float(i) * 0.618, 1.0)
			var y: float = fposmod(float(i) * 97.3 + _t * (16.0 + 26.0 * k), size.y * 0.73)
			var x: float = fposmod(float(i) * 151.7 + sin(_t * 0.7 + float(i)) * 14.0 + _t * 5.0 * k, size.x)
			var a: float = 0.42 * k * clampf((size.y * 0.73 - y) / 90.0, 0.0, 1.0)
			draw_circle(Vector2(x, y), 0.9 + 1.7 * k, Color(1, 1, 1, a))
