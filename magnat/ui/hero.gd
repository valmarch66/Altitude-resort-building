class_name Hero
extends Control
## Tableau de l'accueil : la même illustration que la page de chargement (web/shell.html), en deux plans qui glissent l'un devant
## l'autre (le décor, puis le personnage détouré), avec le soleil qui respire et la neige. Images : tools/make_hero.py.

const DIR: String = "res://assets/hero/"
const FLAKES: int = 80

var data: Dictionary = {}
var spec: Dictionary = {}
var mode: String = ""
var back: Texture2D
var front: Texture2D
var puff: GradientTexture2D
var glow: GradientTexture2D
var shade: GradientTexture2D
var t: float = 0.0
var leaving: float = 0.0   ## 0 à 1 : la caméra passe le personnage et plonge vers la station au lancement
var _look: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "hero.json"))
	data = raw as Dictionary if raw is Dictionary else {}
	puff = _gradient([[0.0, Color(1.0, 0.97, 0.92, 0.80)], [0.5, Color(1.0, 0.95, 0.90, 0.30)], [1.0, Color(1.0, 0.95, 0.90, 0.0)]], true)
	glow = _gradient([[0.0, Color(1.0, 0.72, 0.36, 0.55)], [0.45, Color(1.0, 0.56, 0.26, 0.20)], [1.0, Color(1.0, 0.5, 0.2, 0.0)]], true)
	shade = _gradient([[0.0, Color(0.03, 0.06, 0.13, 0.62)], [0.30, Color(0.03, 0.06, 0.13, 0.12)], [0.44, Color(0.03, 0.06, 0.12, 0.0)],
		[0.62, Color(0.03, 0.05, 0.11, 0.0)], [0.82, Color(0.03, 0.05, 0.11, 0.80)], [1.0, Color(0.03, 0.05, 0.11, 0.97)]], false)


static func _gradient(stops: Array[Array], radial: bool) -> GradientTexture2D:
	var g: Gradient = Gradient.new()
	var off: PackedFloat32Array = PackedFloat32Array()
	var cols: PackedColorArray = PackedColorArray()
	for s: Array in stops:
		off.append(float(s[0]))
		cols.append(s[1] as Color)
	g.offsets = off
	g.colors = cols
	var x: GradientTexture2D = GradientTexture2D.new()
	x.gradient = g
	x.width = 64 if radial else 4
	x.height = 64 if radial else 256
	if radial:
		x.fill = GradientTexture2D.FILL_RADIAL
		x.fill_from = Vector2(0.5, 0.5)
		x.fill_to = Vector2(1.0, 0.5)
	else:
		x.fill_to = Vector2(0, 1)
	return x


static func _load(file: String) -> Texture2D:
	var img: Image = Image.new()
	if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(DIR + file)) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	t += delta
	var m: String = "portrait" if size.x < size.y else "paysage"
	if m != mode and data.has(m):
		mode = m
		spec = data[m]
		back = _load(m + "_fond.webp")
		front = _load(m + "_sujet.webp")
	var mouse: Vector2 = get_local_mouse_position() / size.max(Vector2.ONE) - Vector2(0.5, 0.5)
	_look = _look.lerp(mouse.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)), minf(1.0, delta * 2.5))
	queue_redraw()


static func _rnd(i: float) -> float:
	return fposmod(sin(i * 127.1 + 11.7) * 43758.5, 1.0)


## Rectangle d'un plan : cadré en couverture, puis grossi depuis le bas (avancée de la caméra).
func _plane(shift: Vector2, zoom: float) -> Rect2:
	var k: float = maxf(size.x / float(spec["w"]), size.y / float(spec["h"]))
	var s: Vector2 = Vector2(float(spec["w"]), float(spec["h"])) * k
	var at: Vector2 = Vector2((size.x - s.x) * float(spec["ax"]), (size.y - s.y) * float(spec["ay"]))
	var pivot: Vector2 = at + Vector2(s.x * 0.5, s.y)
	return Rect2(pivot + (at - pivot) * zoom - _look * shift, s * zoom)


func _flakes(from: int, to: int) -> void:
	for i: int in range(from, to):
		var z: float = 0.25 + 0.75 * pow(_rnd(float(i + 400)), 2.0)
		var y: float = (fposmod(_rnd(float(i + 200)) + t * (0.018 + 0.05 * z), 1.06) - 0.03) * size.y
		var x: float = fposmod(_rnd(float(i)) + t * 0.006 * z + sin(t * 0.5 + _rnd(float(i + 600)) * 6.0) * 0.012, 1.0) * size.x
		var rr: float = 1.4 + 4.0 * z
		draw_texture_rect(puff, Rect2(x - rr, y - rr, rr * 2.0, rr * 2.0), false, Color(1, 1, 1, 0.35 + 0.45 * z))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b1526"))
	if spec.is_empty() or back == null or front == null:
		return
	var push: float = 1.0 - exp(-t / 18.0)
	var dive: float = leaving * leaving
	var far: Rect2 = _plane(Vector2(8, 4), 1.01 + 0.02 * push + 0.55 * dive)
	var near: Rect2 = _plane(Vector2(20, 6), 1.02 + 0.045 * push + 1.9 * dive)
	draw_texture_rect(back, far, false)
	var sun: Array = spec["soleil"]
	var c: Vector2 = far.position + Vector2(float(sun[0]), float(sun[1])) * far.size
	var r: float = far.size.y * 0.24 * (1.0 + 0.04 * sin(t * 0.7))
	draw_texture_rect(glow, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, 0.75 + 0.15 * sin(t * 0.7)))
	_flakes(0, FLAKES / 2)
	draw_texture_rect(front, near, false, Color(1, 1, 1, 1.0 - dive))
	draw_texture_rect(shade, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, (1.0 if mode == "portrait" else 0.72) * (1.0 - dive)))
	_flakes(FLAKES / 2, FLAKES)


## Emblème : une ligne de crêtes dorée, la même que dans la page de chargement.
class Crest extends Control:
	const PTS: Array[float] = [0, 60, 50, 29, 72, 45, 110, 3, 148, 45, 170, 29, 220, 60]
	const RIDGE: Array[float] = [110, 3, 99, 31, 111, 25, 121, 37, 134, 30]

	func _draw() -> void:
		var k: float = size.x / 220.0
		for l: Array[float] in [PTS, RIDGE]:
			var p: PackedVector2Array = PackedVector2Array()
			for i: int in l.size() / 2:
				p.append(Vector2(l[i * 2], l[i * 2 + 1]) * k)
			draw_polyline(p, Color("E8C277"), (4.0 if l == PTS else 2.6) * k, true)
