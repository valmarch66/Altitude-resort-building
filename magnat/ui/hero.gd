class_name Hero
extends Control
## Tableau animé de l'accueil : la même image que la page de chargement (web/shell.html), en deux plans qui glissent,
## avec cabines, fumée des cheminées et neige. Images rendues par tools/blender/accueil.py, étalonnées par make_hero.py.

const DIR: String = "res://assets/hero/"
const FLAKES: int = 90

var data: Dictionary = {}
var spec: Dictionary = {}
var mode: String = ""
var back: Texture2D
var front: Texture2D
var cabin: Texture2D
var puff: GradientTexture2D
var shade: GradientTexture2D
var t: float = 0.0
var leaving: float = 0.0   ## 0 à 1 : la caméra plonge vers le village au lancement
var _look: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "hero.json"))
	data = raw as Dictionary if raw is Dictionary else {}
	cabin = _load("gondole.webp", true)
	puff = _gradient([[0.0, Color(0.93, 0.89, 0.93, 0.55)], [0.5, Color(0.89, 0.85, 0.92, 0.22)], [1.0, Color(0.86, 0.84, 0.91, 0.0)]], true)
	shade = _gradient([[0.0, Color(0.055, 0.094, 0.204, 0.50)], [0.26, Color(0.055, 0.094, 0.204, 0.16)], [0.42, Color(0.04, 0.07, 0.15, 0.0)],
		[0.50, Color(0.04, 0.063, 0.133, 0.0)], [0.74, Color(0.04, 0.063, 0.133, 0.74)], [1.0, Color(0.04, 0.063, 0.133, 0.95)]], false)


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


static func _load(file: String, mips: bool = false) -> Texture2D:
	var img: Image = Image.new()
	if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(DIR + file)) != OK:
		return null
	if mips:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	t += delta
	var m: String = "portrait" if size.x < size.y else "paysage"
	if m != mode and data.has(m):
		mode = m
		spec = data[m]
		back = _load(m + "_fond.webp")
		front = _load(m + "_village.webp")
	var mouse: Vector2 = get_local_mouse_position() / size.max(Vector2.ONE) - Vector2(0.5, 0.5)
	_look = _look.lerp(mouse.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)), minf(1.0, delta * 2.5))
	queue_redraw()


static func _rnd(i: float) -> float:
	return fposmod(sin(i * 127.1 + 11.7) * 43758.5, 1.0)


## Rectangle d'un plan : cadré en couverture, puis grossi depuis le bas (avancée de la caméra).
func _plane(shift: Vector2, zoom: float) -> Rect2:
	var k: float = maxf(size.x / float(spec["w"]), size.y / float(spec["h"]))
	var s: Vector2 = Vector2(float(spec["w"]), float(spec["h"])) * k
	var at: Vector2 = Vector2((size.x - s.x) * 0.5, (size.y - s.y) * 0.62)
	var pivot: Vector2 = at + Vector2(s.x * 0.5, s.y)
	return Rect2(pivot + (at - pivot) * zoom - _look * shift, s * zoom)


## Une cabine accrochée par sa pince au point donné.
func _hang(at: Vector2, wide: float, sway: float, tint: Color) -> void:
	if cabin == null:
		return
	var s: Vector2 = Vector2(wide, wide * cabin.get_size().y / cabin.get_size().x)
	draw_set_transform(at, sway)
	draw_texture_rect(cabin, Rect2(Vector2(-0.5, -0.0617) * s, s), false, tint)
	draw_set_transform(Vector2.ZERO)


## La grande cabine de la page de chargement continue sa ronde : une montée toutes les vingt secondes, devant le village.
func _pass(dive: float) -> void:
	var tall: bool = mode == "portrait"
	var tilt: float = deg_to_rad(-13.0 if tall else -9.0)
	var dir: Vector2 = Vector2.from_angle(tilt)
	var wide: float = minf(size.x * 0.46, size.y * 0.22) if tall else size.y * 0.28
	var c: Vector2 = Vector2(size.x * 0.5, size.y * (0.312 if tall else 0.30))
	var fade: Color = Color(1, 1, 1, 1.0 - dive)
	draw_line(c - dir * size.length(), c + dir * size.length(), Color(0.10, 0.12, 0.19, fade.a), 2.5, true)
	var span: float = size.x * 0.5 + wide
	var u: float = fposmod(t / 24.0 + 0.92, 1.0)
	_hang(c + dir * lerpf(-span, span, u) / dir.x, wide, sin(t * 1.1) * 0.022, fade)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("1b2745"))
	if spec.is_empty() or back == null or front == null:
		return
	var push: float = 1.0 - exp(-t / 16.0)
	var dive: float = leaving * leaving
	var far: Rect2 = _plane(Vector2(8, 4), 1.065 + 0.02 * push + 0.25 * dive)
	var near: Rect2 = _plane(Vector2(22, 6), 1.13 + 0.05 * push + 1.1 * dive)
	draw_texture_rect(back, far, false)
	var f: float = float(spec["f"])
	var c: Array = spec["cable"]
	var n: int = c.size() - 1
	for i: int in 15:
		var u: float = fposmod(float(i) / 15.0 + t * 0.006, 1.0) * float(n)
		var a: int = int(u)
		var q: float = u - float(a)
		var p0: Array = c[a]
		var p1: Array = c[mini(n, a + 1)]
		var k: float = f * far.size.y / lerpf(float(p0[2]), float(p1[2]), q)
		var at: Vector2 = far.position + Vector2(lerpf(float(p0[0]), float(p1[0]), q), lerpf(float(p0[1]), float(p1[1]), q)) * far.size
		_hang(at, maxf(5.0, 3.9 * k), 0.0, Color(0.86, 0.84, 0.92))
	draw_texture_rect(front, near, false)
	var ci: int = 0
	for cv: Variant in (spec["cheminees"] as Array):
		var cm: Array = cv
		var k2: float = f * near.size.y / float(cm[2])
		var o: Vector2 = near.position + Vector2(float(cm[0]), float(cm[1])) * near.size
		if o.x > -60.0 and o.x < size.x + 60.0:
			for j: int in 12:
				var u2: float = fposmod(float(j) / 12.0 + t * (0.050 + 0.016 * _rnd(float(ci))) + _rnd(float(ci * 7 + j)) * 0.05, 1.0)
				var r: float = (0.8 + 5.2 * u2) * k2 * (0.9 + 0.3 * _rnd(float(ci + j * 3)))
				var wob: float = sin(u2 * 7.0 + float(ci * 2 + j)) * 0.9 * u2
				draw_texture_rect(puff, Rect2(o + Vector2((wob + 9.0 * u2 * u2) * k2 - r, -15.0 * u2 * k2 - r), Vector2(r, r) * 2.0), false,
					Color(1, 1, 1, minf(1.0, u2 * 9.0) * pow(1.0 - u2, 1.35) * 0.85 * (1.0 - leaving)))
		ci += 1
	_pass(dive)
	draw_texture_rect(shade, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, (1.0 if mode == "portrait" else 0.72) * (1.0 - dive)))
	for i2: int in FLAKES:
		var z: float = 0.25 + 0.75 * pow(_rnd(float(i2 + 400)), 2.0)
		var y: float = (fposmod(_rnd(float(i2 + 200)) + t * (0.018 + 0.05 * z), 1.06) - 0.03) * size.y
		var x: float = fposmod(_rnd(float(i2)) + t * 0.006 * z + sin(t * 0.5 + _rnd(float(i2 + 600)) * 6.0) * 0.012, 1.0) * size.x
		var rr: float = 1.6 + 5.2 * z
		draw_texture_rect(puff, Rect2(x - rr, y - rr, rr * 2.0, rr * 2.0), false, Color(1.15, 1.15, 1.15, 0.45 + 0.55 * z))
