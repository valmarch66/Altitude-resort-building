class_name Icon
extends Control
## Pictogrammes vectoriels dessinés au trait (pas d'émoji, pas de police de symboles) : nets à toute échelle.

var icon: String = "market"
var color: Color = Kit.INK
## Vrai : dessine la vignette en vectoriel (rendu du cache). Faux : affiche la texture en cache.
var raw: bool = false
## Vignettes rendues une seule fois dans une SubViewport : un seul appel de dessin par vignette affichée.
static var _vcache: Dictionary = {}


static func make(name: String, col: Color, px: float = 22.0) -> Icon:
	var i: Icon = Icon.new()
	i.icon = name
	i.color = col
	i.custom_minimum_size = Vector2(px, px)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


func set_icon(name: String, col: Color) -> void:
	icon = name
	color = col
	queue_redraw()


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	var o: Vector2 = (size - Vector2(s, s)) * 0.5
	if icon.begins_with("v_") and not raw:
		draw_texture_rect(_vtex(icon), Rect2(o, Vector2(s, s)), false)
		return
	if icon.begins_with("v_"):
		# Vignettes illustrées (en-têtes de fiches, lignes de listes) : repère 48 × 48.
		draw_set_transform(o, 0.0, Vector2(s / 48.0, s / 48.0))
		_vignette(icon.substr(2))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_set_transform(o, 0.0, Vector2(s / 24.0, s / 24.0))
	var c: Color = color
	var w: float = 2.0
	match icon:
		"gavel":
			# Marteau du commissaire-priseur et son socle.
			draw_set_transform(o + Vector2(10.5, 9.0) * s / 24.0, -0.7, Vector2(s / 24.0, s / 24.0))
			draw_rect(Rect2(-6.0, -4.0, 12.0, 8.0), c, true)
			draw_line(Vector2(0, 4), Vector2(0, 16), c, 2.8, true)
			draw_set_transform(o, 0.0, Vector2(s / 24.0, s / 24.0))
			draw_line(Vector2(2, 21), Vector2(12, 21), c, w + 0.6, true)
		"eye":
			draw_arc(Vector2(12, 19), 12.0, PI * 1.21, PI * 1.79, 20, c, w, true)
			draw_arc(Vector2(12, 5), 12.0, PI * 0.21, PI * 0.79, 20, c, w, true)
			draw_circle(Vector2(12, 12), 3.4, c)
		"limit":
			# Curseur et butée : le maximum que l'on se fixe.
			draw_line(Vector2(2, 14), Vector2(22, 14), c, w, true)
			draw_circle(Vector2(14, 14), 4.2, c)
			draw_line(Vector2(19.5, 6), Vector2(19.5, 20), c, w + 0.4, true)
		"market":
			# Étiquette de prix.
			var pts: PackedVector2Array = PackedVector2Array([Vector2(3, 11), Vector2(11, 3), Vector2(20, 3), Vector2(21, 4), Vector2(21, 13), Vector2(13, 21), Vector2(3, 11)])
			draw_polyline(pts, c, w, true)
			draw_circle(Vector2(16.5, 7.5), 1.8, c)
		"keys":
			# Maison et clé.
			draw_polyline(PackedVector2Array([Vector2(3, 11), Vector2(12, 3), Vector2(21, 11)]), c, w, true)
			draw_polyline(PackedVector2Array([Vector2(5, 9.5), Vector2(5, 21), Vector2(19, 21), Vector2(19, 9.5)]), c, w, true)
			draw_arc(Vector2(10, 14), 2.4, 0.0, TAU, 16, c, 1.8, true)
			draw_line(Vector2(12.4, 14), Vector2(17, 14), c, 1.8, true)
			draw_line(Vector2(15.5, 14), Vector2(15.5, 16.5), c, 1.8, true)
		"bank":
			draw_colored_polygon(PackedVector2Array([Vector2(2, 9), Vector2(12, 3), Vector2(22, 9)]), c)
			for x: float in [5.0, 10.0, 14.0, 19.0]:
				draw_line(Vector2(x, 11), Vector2(x, 18), c, w, true)
			draw_line(Vector2(2, 20.5), Vector2(22, 20.5), c, w + 0.5, true)
		"crane":
			draw_line(Vector2(7, 21), Vector2(7, 4), c, w, true)
			draw_line(Vector2(3, 5), Vector2(22, 5), c, w, true)
			draw_line(Vector2(7, 4), Vector2(10, 1.5), c, 1.5, true)
			draw_line(Vector2(19, 5), Vector2(19, 12), c, 1.5, true)
			draw_rect(Rect2(16.5, 12, 5, 4), c, true)
			draw_line(Vector2(3, 21), Vector2(13, 21), c, w, true)
			draw_line(Vector2(7, 9), Vector2(10, 5), c, 1.2, true)
			draw_line(Vector2(7, 13), Vector2(10, 9), c, 1.2, true)
		"mountain":
			draw_colored_polygon(PackedVector2Array([Vector2(1, 21), Vector2(9, 7), Vector2(13, 13), Vector2(16, 9), Vector2(23, 21)]), c)
			draw_colored_polygon(PackedVector2Array([Vector2(9, 7), Vector2(11.4, 11), Vector2(9.5, 10), Vector2(7.6, 11.2)]), Color(1, 1, 1, 0.85))
		"layers":
			for i: int in 3:
				var y: float = 16.0 - 4.5 * float(i)
				var top: PackedVector2Array = PackedVector2Array([Vector2(2.5, y), Vector2(12, y - 5.0), Vector2(21.5, y), Vector2(12, y + 5.0)])
				if i == 2:
					draw_colored_polygon(top, c)
				else:
					draw_polyline(PackedVector2Array([top[0], top[3], top[2]]), c, w, true)
		"map":
			draw_polyline(PackedVector2Array([Vector2(3, 6), Vector2(9, 4), Vector2(15, 6.5), Vector2(21, 4.5), Vector2(21, 18), Vector2(15, 20), Vector2(9, 17.5),
				Vector2(3, 19.5), Vector2(3, 6)]), c, w, true)
			draw_line(Vector2(9, 4), Vector2(9, 17.5), c, w * 0.8, true)
			draw_line(Vector2(15, 6.5), Vector2(15, 20), c, w * 0.8, true)
		"play":
			draw_colored_polygon(PackedVector2Array([Vector2(8, 5), Vector2(19, 12), Vector2(8, 19)]), c)
		"fast":
			draw_colored_polygon(PackedVector2Array([Vector2(3, 5), Vector2(12, 12), Vector2(3, 19)]), c)
			draw_colored_polygon(PackedVector2Array([Vector2(12, 5), Vector2(21, 12), Vector2(12, 19)]), c)
		"pause":
			draw_rect(Rect2(6.5, 5, 4, 14), c, true)
			draw_rect(Rect2(13.5, 5, 4, 14), c, true)
		"close":
			draw_line(Vector2(6, 6), Vector2(18, 18), c, w + 0.4, true)
			draw_line(Vector2(18, 6), Vector2(6, 18), c, w + 0.4, true)
		"back":
			draw_polyline(PackedVector2Array([Vector2(15, 5), Vector2(8, 12), Vector2(15, 19)]), c, w + 0.4, true)
		"star", "star_empty":
			var pts2: PackedVector2Array = PackedVector2Array()
			for i: int in 10:
				var a: float = -PI / 2.0 + TAU * float(i) / 10.0
				var r: float = 10.0 if i % 2 == 0 else 4.3
				pts2.append(Vector2(12, 12.6) + Vector2(cos(a), sin(a)) * r)
			if icon == "star":
				draw_colored_polygon(pts2, c)
			else:
				pts2.append(pts2[0])
				draw_polyline(pts2, c, 1.3, true)
		"pin":
			draw_circle(Vector2(12, 9), 6.5, c)
			draw_colored_polygon(PackedVector2Array([Vector2(6.5, 11), Vector2(12, 22), Vector2(17.5, 11)]), c)
			draw_circle(Vector2(12, 9), 2.6, Color(1, 1, 1, 0.9))
		"info":
			draw_arc(Vector2(12, 12), 9.5, 0.0, TAU, 28, c, 1.6, true)
			draw_line(Vector2(12, 10.5), Vector2(12, 17), c, 2.2, true)
			draw_circle(Vector2(12, 7), 1.4, c)
		"up":
			draw_colored_polygon(PackedVector2Array([Vector2(12, 5), Vector2(20, 16), Vector2(4, 16)]), c)
		"down":
			draw_colored_polygon(PackedVector2Array([Vector2(12, 19), Vector2(20, 8), Vector2(4, 8)]), c)
		"key":
			draw_arc(Vector2(8, 12), 4.5, 0.0, TAU, 20, c, 2.2, true)
			draw_line(Vector2(12.5, 12), Vector2(22, 12), c, 2.2, true)
			draw_line(Vector2(19, 12), Vector2(19, 16), c, 2.2, true)
			draw_line(Vector2(16, 12), Vector2(16, 15), c, 2.2, true)
		"chart":
			draw_polyline(PackedVector2Array([Vector2(3, 18), Vector2(9, 12), Vector2(13, 15), Vector2(21, 6)]), c, w, true)
			draw_line(Vector2(3, 21), Vector2(21, 21), c, 1.4, true)
		_:
			draw_circle(Vector2(12, 12), 6.0, c)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# =============================================================================================
# Vignettes des types de biens : petite scène ronde, formes douces (toits arrondis chargés de neige).
# =============================================================================================

const V_SKY: Color = Color("DCE6EE")
const V_SKY_LOW: Color = Color("F1E6D6")
const V_SNOW: Color = Color("F7F8FB")
const V_SNOW_SHADE: Color = Color("CCD6E3")
const V_WOOD: Color = Color("8A5D3B")
const V_WOOD_DARK: Color = Color("5E3F2B")
const V_STONE: Color = Color("A39C92")
const V_WALL: Color = Color("EBDDC2")
const V_WARM: Color = Color("FFC27A")
const V_FIR: Color = Color("2E5446")


static func _vtex(name: String) -> Texture2D:
	if _vcache.has(name):
		return _vcache[name] as Texture2D
	var px: int = 168
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var ic: Icon = Icon.new()
	ic.icon = name
	ic.raw = true
	ic.size = Vector2(px, px)
	vp.add_child(ic)
	(Engine.get_main_loop() as SceneTree).root.add_child(vp)
	var tex: Texture2D = vp.get_texture()
	_vcache[name] = tex
	return tex


## Vignette correspondant à un type de lot (Lot.kind).
static func kind_vignette(kind: String) -> String:
	match kind:
		"chalet", "chalet_luxe":
			return "v_chalet"
		"ferme":
			return "v_farm"
		"hotel":
			return "v_hotel"
		"commerce", "venue":
			return "v_shop"
		"garage":
			return "v_garage"
		"parking":
			return "v_parking"
		"plot":
			return "v_plot"
	return "v_apartment"


func _rbox(r: Rect2, radius: float, col: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(round(radius)))
	sb.anti_aliasing = true
	draw_style_box(sb, r)


## Points d'une courbe de Bézier quadratique.
func _quad(a: Vector2, c: Vector2, b: Vector2, n: int = 8) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n + 1:
		var t: float = float(i) / float(n)
		pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	return pts


## Toit à deux pans aux flancs galbés, avec un épais manteau de neige qui déborde.
func _soft_roof(cx: float, eave: float, half: float, peak: float, under: Color) -> void:
	var l: Vector2 = Vector2(cx - half, eave)
	var r: Vector2 = Vector2(cx + half, eave)
	var top: Vector2 = Vector2(cx, peak)
	var body: PackedVector2Array = _quad(l, Vector2(cx - half * 0.45, peak + (eave - peak) * 0.35), top)
	body.append_array(_quad(top, Vector2(cx + half * 0.45, peak + (eave - peak) * 0.35), r).slice(1))
	var under_pts: PackedVector2Array = body.duplicate()
	for i: int in under_pts.size():
		under_pts[i] += Vector2(0, 2.2)
	under_pts.append(Vector2(cx + half - 1.0, eave + 3.4))
	under_pts.append(Vector2(cx - half + 1.0, eave + 3.4))
	draw_colored_polygon(under_pts, under)
	var snow: PackedVector2Array = body.duplicate()
	snow.append_array(_quad(r + Vector2(0.6, 0), Vector2(cx, eave + 2.6), l - Vector2(0.6, 0)).slice(1))
	draw_colored_polygon(snow, V_SNOW)
	draw_polyline(_quad(l + Vector2(1.5, 0.6), Vector2(cx, eave + 2.3), r - Vector2(1.5, -0.6)), V_SNOW_SHADE, 0.9, true)


func _fir(x: float, base: float, h: float) -> void:
	for i: int in 3:
		var top: float = base - h + float(i) * h * 0.26
		var bot: float = base - h * 0.14 - float(2 - i) * h * 0.2
		var hw: float = h * 0.2 * (0.55 + float(i) * 0.3)
		var pts: PackedVector2Array = _quad(Vector2(x, top), Vector2(x + hw * 0.5, top + (bot - top) * 0.5), Vector2(x + hw, bot))
		pts.append_array(_quad(Vector2(x + hw, bot), Vector2(x, bot + 1.6), Vector2(x - hw, bot)).slice(1))
		pts.append_array(_quad(Vector2(x - hw, bot), Vector2(x - hw * 0.5, top + (bot - top) * 0.5), Vector2(x, top)).slice(1))
		draw_colored_polygon(pts, V_FIR)
		draw_polyline(_quad(Vector2(x - hw * 0.8, bot - 0.4), Vector2(x, bot - 2.0), Vector2(x + hw * 0.8, bot - 0.4), 5), V_SNOW, 1.0, true)
	_rbox(Rect2(x - 0.8, base - h * 0.15, 1.6, h * 0.15), 0.6, V_WOOD_DARK)


func _windows(x0: float, y0: float, cols: int, rows: int, dx: float, dy: float, w: float = 3.2, h: float = 3.8) -> void:
	for r: int in rows:
		for c: int in cols:
			_rbox(Rect2(x0 + float(c) * dx, y0 + float(r) * dy, w, h), 1.0, V_WARM)


func _soft_car(x: float, y: float, col: Color) -> void:
	_rbox(Rect2(x, y - 3.2, 11.0, 3.6), 1.6, col)
	var cab: PackedVector2Array = _quad(Vector2(x + 2.2, y - 3.0), Vector2(x + 4.0, y - 6.4), Vector2(x + 6.6, y - 6.0))
	cab.append_array(_quad(Vector2(x + 6.6, y - 6.0), Vector2(x + 8.6, y - 5.6), Vector2(x + 9.2, y - 3.0)).slice(1))
	draw_colored_polygon(cab, col.darkened(0.1))
	draw_colored_polygon(PackedVector2Array([Vector2(x + 3.6, y - 3.4), Vector2(x + 4.6, y - 5.4), Vector2(x + 6.4, y - 5.3), Vector2(x + 6.4, y - 3.4)]), Color("CFE0EC"))
	draw_circle(Vector2(x + 2.8, y + 0.4), 1.5, Color("2A2F36"))
	draw_circle(Vector2(x + 8.4, y + 0.4), 1.5, Color("2A2F36"))


func _vignette(kind: String) -> void:
	var c: Vector2 = Vector2(24, 24)
	draw_circle(c, 23.0, V_SKY)
	draw_circle(c + Vector2(0, 7), 17.0, Color(V_SKY_LOW, 0.55))
	# Montagne lointaine douce.
	var m: PackedVector2Array = _quad(Vector2(4, 30), Vector2(16, 8), Vector2(26, 22))
	m.append_array(_quad(Vector2(26, 22), Vector2(34, 12), Vector2(45, 30)).slice(1))
	draw_colored_polygon(m, Color("B9C6D6"))
	# Sol enneigé, découpé dans le disque.
	var g: PackedVector2Array = PackedVector2Array()
	var a0: float = asin(7.0 / 23.0)
	for i: int in 25:
		var a: float = a0 + (PI - 2.0 * a0) * float(i) / 24.0
		g.append(c + Vector2(cos(a), sin(a)) * 23.0)
	g.append_array(_quad(g[g.size() - 1], Vector2(24, 27.5), g[0]).slice(1))
	draw_colored_polygon(g, V_SNOW)
	match kind:
		"chalet":
			_fir(9.5, 36, 13)
			_rbox(Rect2(14, 25, 20, 12), 1.5, V_WOOD)
			_rbox(Rect2(13.5, 33.5, 21, 4), 1.2, V_STONE)
			_rbox(Rect2(14, 29.5, 20, 1.2), 0.6, V_WOOD_DARK)
			_windows(16.5, 26.5, 3, 1, 5.6, 0.0)
			_rbox(Rect2(29, 13.5, 2.6, 6), 0.8, V_WOOD_DARK)
			_soft_roof(24, 25.5, 13.5, 13.0, V_WOOD_DARK)
		"farm":
			_rbox(Rect2(9, 26, 30, 11), 1.5, V_STONE)
			_rbox(Rect2(9, 26, 16, 11), 1.5, V_WOOD)
			_rbox(Rect2(28, 29, 6, 8), 2.5, V_WOOD_DARK)
			_windows(12, 28.5, 2, 1, 6.5, 0.0)
			_soft_roof(24, 26.5, 18.0, 16.5, V_WOOD_DARK)
			_fir(41, 37, 10)
		"hotel":
			_rbox(Rect2(11, 15, 26, 22), 1.5, V_WALL)
			_rbox(Rect2(11, 33, 26, 4), 1.2, V_STONE)
			_windows(13.8, 18.5, 4, 3, 5.8, 5.0, 3.0, 3.2)
			_rbox(Rect2(20.5, 32.0, 7, 5), 2.0, Kit.RED.darkened(0.1))
			_soft_roof(24, 15.5, 15.0, 7.0, V_WOOD_DARK)
		"shop":
			_rbox(Rect2(11, 24, 26, 13), 1.5, V_WALL)
			_rbox(Rect2(14, 29, 9, 8), 1.2, V_WARM)
			_rbox(Rect2(27, 29, 6, 8), 2.0, V_WOOD)
			# Store à festons arrondis.
			_rbox(Rect2(10, 25.5, 28, 3), 1.0, Kit.RED)
			for i: int in 7:
				draw_circle(Vector2(12.0 + float(i) * 4.0, 28.4), 2.0, Kit.RED if i % 2 == 0 else Kit.PAPER)
			_soft_roof(24, 24.5, 15.0, 15.0, V_WOOD_DARK)
		"garage":
			_rbox(Rect2(9, 26, 30, 11), 1.5, V_WOOD)
			for i: int in 2:
				var gx: float = 12.0 + float(i) * 13.0
				_rbox(Rect2(gx, 29, 10, 8), 3.0, V_WOOD_DARK)
				for k: int in 3:
					_rbox(Rect2(gx + 1.2, 31.0 + float(k) * 2.0, 7.6, 0.8), 0.4, Color(V_WOOD, 0.9))
			_soft_roof(24, 26.5, 17.5, 19.0, V_WOOD_DARK)
		"parking":
			_rbox(Rect2(8, 34.5, 32, 1.0), 0.5, V_SNOW_SHADE)
			for i: int in 4:
				_rbox(Rect2(9.0 + float(i) * 10.0, 30.0, 0.9, 5.0), 0.4, V_SNOW_SHADE)
			_soft_car(12, 34, Kit.SKY)
			_soft_car(26, 34, Kit.RED)
			_rbox(Rect2(36.5, 14.5, 8, 8), 2.5, Kit.SKY)
			_rbox(Rect2(40.0, 22.5, 1.2, 9), 0.5, Color("6B6F75"))
			draw_string(Kit.base_font(), Vector2(38.0, 21.0), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Kit.PAPER)
		"plot":
			var q: PackedVector2Array = PackedVector2Array([Vector2(13, 30), Vector2(35, 30), Vector2(39, 40), Vector2(9, 40)])
			draw_colored_polygon(q, Kit.LINE)
			q.append(q[0])
			draw_polyline(q, Kit.BRASS_DARK, 1.0, true)
			for p: Vector2 in [Vector2(13, 30), Vector2(35, 30), Vector2(39, 40), Vector2(9, 40)]:
				_rbox(Rect2(p.x - 0.7, p.y - 4.5, 1.4, 4.8), 0.6, V_WOOD)
				draw_circle(p - Vector2(0, 4.5), 1.2, Kit.RED)
			_fir(42, 33, 11)
			_fir(24, 28.5, 8)
		_:
			# Résidence : immeuble montagnard aux balcons de bois.
			_fir(8, 37, 12)
			_rbox(Rect2(13, 16, 22, 21), 1.5, V_WALL)
			_rbox(Rect2(13, 33, 22, 4), 1.2, V_STONE)
			for r: int in 3:
				_rbox(Rect2(12, 22.5 + float(r) * 5.0, 24, 1.1), 0.5, V_WOOD)
			_windows(15.5, 18.0, 4, 3, 4.6, 5.0, 2.6, 3.4)
			_soft_roof(24, 16.5, 14.0, 8.5, V_WOOD_DARK)
	draw_arc(c, 23.0, 0.0, TAU, 48, Kit.BRASS, 1.4, true)
