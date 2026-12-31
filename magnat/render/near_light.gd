class_name NearLight
extends RefCounted
## Lumière de proximité du village, calculée une fois quand il change puis lue par toutes les matières (coût : une lecture) :
## - « near_occ » : ombre douce au pied des bâtiments, là où le ciel est caché ;
## - « near_lamp » : halo chaud des lampadaires et des fenêtres sur la neige, la chaussée et le bas des façades, la nuit.
## Le rectangle couvert est celui de common.gdshaderinc (near_uv).

const ORIGIN: Vector2 = Vector2(-340.0, -290.0)
const SIDE: float = 680.0
const RES: int = 512

static var _occ: ImageTexture
static var _lamp: ImageTexture
static var _disc: Image


static func _poly(img: Image, pts: PackedVector2Array, c: Color) -> void:
	var lo: float = INF
	var hi: float = -INF
	for p: Vector2 in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	for y: int in range(maxi(0, floori(lo)), mini(RES - 1, ceili(hi)) + 1):
		var a: float = INF
		var b: float = -INF
		var cy: float = clampf(float(y) + 0.5, lo, hi)
		for i: int in pts.size():
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[(i + 1) % pts.size()]
			if (p0.y <= cy) != (p1.y <= cy):
				var x: float = lerpf(p0.x, p1.x, (cy - p0.y) / (p1.y - p0.y))
				a = minf(a, x)
				b = maxf(b, x)
		if b > a:
			img.fill_rect(Rect2i(roundi(a), y, maxi(1, roundi(b - a)), 1), c)


static func _soft(img: Image, down: int) -> void:
	img.resize(down, down, Image.INTERPOLATE_TRILINEAR)
	img.resize(RES, RES, Image.INTERPOLATE_CUBIC)


## Boîtes au sol des bâtiments affichés et pieds des lampadaires.
static func bake(field: KitField, posts: Array[Transform3D]) -> void:
	var k: float = float(RES) / SIDE
	var occ: Image = Image.create_empty(RES, RES, true, Image.FORMAT_L8)
	for id: Variant in field.items:
		var it: KitField.Item = field.items[id]
		var box: AABB = KitField.mesh_of(it.model + "_x").get_aabb()
		if box.size.y < 1.8:
			continue
		# Les débords de toit ne touchent pas le sol : l'emprise est un peu plus petite que le modèle.
		var e: Vector3 = box.size * 0.44
		var m: Vector3 = box.get_center()
		var pts: PackedVector2Array = PackedVector2Array()
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var w: Vector3 = it.xf * Vector3(m.x + e.x * s.x, 0.0, m.z + e.z * s.y)
			pts.append((Vector2(w.x, w.z) - ORIGIN) * k)
		_poly(occ, pts, Color.WHITE)
	occ.clear_mipmaps()
	var glow: Image = occ.duplicate() as Image
	_soft(occ, 170)
	_soft(glow, 64)
	glow.convert(Image.FORMAT_RGBA8)
	# Halo des pièces éclairées, puis chaque lampadaire par-dessus.
	glow.adjust_bcs(0.42, 1.0, 1.0)
	if _disc == null:
		var r: int = 15
		_disc = Image.create_empty(r * 2 + 1, r * 2 + 1, false, Image.FORMAT_RGBA8)
		for y: int in r * 2 + 1:
			for x: int in r * 2 + 1:
				var d: float = Vector2(x - r, y - r).length() / float(r)
				_disc.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - d, 0.0, 1.0), 2.2)))
	for t: Transform3D in posts:
		var c: Vector2 = (Vector2(t.origin.x, t.origin.z) - ORIGIN) * k
		glow.blend_rect(_disc, Rect2i(Vector2i.ZERO, _disc.get_size()), Vector2i(roundi(c.x), roundi(c.y)) - _disc.get_size() / 2)
	glow.convert(Image.FORMAT_L8)
	# Bord éteint : la lecture au-delà du rectangle répète le dernier point et tirerait sinon des bandes sur toute la montagne.
	for img: Image in [occ, glow]:
		for r: Rect2i in [Rect2i(0, 0, RES, 2), Rect2i(0, RES - 2, RES, 2), Rect2i(0, 0, 2, RES), Rect2i(RES - 2, 0, 2, RES)]:
			img.fill_rect(r, Color.BLACK)
	if _occ == null:
		_occ = ImageTexture.create_from_image(occ)
		_lamp = ImageTexture.create_from_image(glow)
		RenderingServer.global_shader_parameter_set("near_occ", _occ)
		RenderingServer.global_shader_parameter_set("near_lamp", _lamp)
	else:
		_occ.update(occ)
		_lamp.update(glow)
