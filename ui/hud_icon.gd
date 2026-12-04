class_name HudIcon
extends Control
## Icônes vectorielles décrites en code (aucune image, aucun emoji), dans un carré unité mis à l'échelle.
##
## Coût de rendu : chaque cercle / trait / polygone anticrénelé dessiné directement coûtait un appel de
## dessin (≈ 5 à 10 par icône, ×20 icônes dans le HUD). L'icône est donc décrite une fois en SVG, tramée
## à sa taille exacte en pixels (Image.load_svg_from_string, anticrénelage de ThorVG) et mise en cache
## (texture partagée par toutes les icônes identiques) : une icône = un rectangle texturé, et les icônes
## identiques voisines (étoiles) se regroupent en un seul appel. Repli sur le dessin direct si la
## trame échoue.

enum Kind { COIN, CLOCK, STAR, PAUSE, SPEED1, SPEED2, SPEED3, PISTE, LIFT, VILLAGE, ROAD, DEMOLISH, VISITOR, FLAG }

@export var kind: Kind = Kind.COIN:
	set(v):
		kind = v
		queue_redraw()
## Couleur principale du trait.
@export var color: Color = AltitudeTheme.SLATE:
	set(v):
		color = v
		queue_redraw()
## Couleur d'accent (laiton) pour les détails.
@export var accent: Color = AltitudeTheme.BRASS:
	set(v):
		accent = v
		queue_redraw()
## Pour STAR : étoile pleine ou contour.
@export var filled: bool = false:
	set(v):
		filled = v
		queue_redraw()

var _s: float = 1.0
var _o: Vector2 = Vector2.ZERO


func _init(p_kind: Kind = Kind.COIN, p_size: float = 24.0) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Cache partagé : clé (type, couleurs, état, taille en px) → texture tramée.
static var _cache: Dictionary = {}
const CACHE_MAX: int = 256
const PAD: float = 0.12                 ## marge autour du carré unité (traits qui débordent), en fraction

var _svg: PackedStringArray = PackedStringArray()   ## non vide pendant la description SVG
var _svg_mode: bool = false


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	if s <= 0.0:
		return
	var o: Vector2 = (size - Vector2(s, s)) * 0.5
	var tex: Texture2D = _texture_for(s)
	if tex != null:
		var pad: float = s * PAD
		draw_texture_rect(tex, Rect2(o - Vector2(pad, pad), Vector2(s + 2.0 * pad, s + 2.0 * pad)), false)
		return
	_s = s
	_o = o
	_paint()


## Échelle points → pixels réels (étirement du projet, calque, racine de l'interface en points).
## Mesurée sur le Control racine et non sur l'icône : les petites animations d'échelle (bouton enfoncé,
## pulsation du compteur) ne déclenchent pas une nouvelle trame à chaque image.
func _pixel_scale() -> float:
	if not is_inside_tree():
		return 1.0
	var top: CanvasItem = self
	var n: Node = get_parent()
	while n is Control:
		top = n as Control
		n = n.get_parent()
	var t: Transform2D = get_viewport().get_final_transform() * top.get_global_transform_with_canvas()
	return maxf(0.25, t.get_scale().x)


func _texture_for(s_pt: float) -> Texture2D:
	var px: int = clampi(int(round(s_pt * _pixel_scale())), 4, 512)
	var key: String = "%d|%s|%s|%d|%d" % [kind, color.to_html(), accent.to_html(), int(filled), px]
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = _rasterize(px)
	if _cache.size() >= CACHE_MAX:
		_cache.clear()
	_cache[key] = tex   # null mémorisé aussi : pas de nouvel essai à chaque image
	return tex


## Décrit l'icône en SVG à `px` pixels et la trame (marge PAD comprise). null si la trame échoue.
func _rasterize(px: int) -> Texture2D:
	var pad: float = float(px) * PAD
	var full: int = int(ceil(float(px) + 2.0 * pad))
	_s = float(px)
	_o = Vector2(pad, pad)
	_svg = PackedStringArray()
	_svg_mode = true
	_paint()
	_svg_mode = false
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [
		full, full, full, full, "".join(_svg)]
	_svg = PackedStringArray()
	var img: Image = Image.new()
	if img.load_svg_from_string(svg, 1.0) != OK or img.is_empty():
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Vide le cache (tests).
static func clear_cache() -> void:
	_cache.clear()


static func cache_size() -> int:
	return _cache.size()


# --- Primitives : SVG pendant la trame, dessin direct sinon ---------------------------------------

static func _c(col: Color, what: String) -> String:
	return '%s="#%s" %s-opacity="%.3f"' % [what, col.to_html(false), what, col.a]


static func _pts(pts: PackedVector2Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for p: Vector2 in pts:
		parts.append("%.2f,%.2f" % [p.x, p.y])
	return " ".join(parts)


func _circle(c: Vector2, r: float, col: Color, fill: bool, width: float) -> void:
	if not _svg_mode:
		draw_circle(c, r, col, fill, width, true)
		return
	if fill:
		_svg.append('<circle cx="%.2f" cy="%.2f" r="%.2f" %s/>' % [c.x, c.y, r, _c(col, "fill")])
	else:
		_svg.append('<circle cx="%.2f" cy="%.2f" r="%.2f" fill="none" %s stroke-width="%.2f"/>' % [c.x, c.y, r, _c(col, "stroke"), width])


func _line(a: Vector2, b: Vector2, col: Color, width: float) -> void:
	if not _svg_mode:
		draw_line(a, b, col, width, true)
		return
	_svg.append('<line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f" %s stroke-width="%.2f"/>' % [a.x, a.y, b.x, b.y, _c(col, "stroke"), width])


func _polyline(pts: PackedVector2Array, col: Color, width: float) -> void:
	if not _svg_mode:
		draw_polyline(pts, col, width, true)
		return
	_svg.append('<polyline points="%s" fill="none" %s stroke-width="%.2f" stroke-linejoin="round"/>' % [_pts(pts), _c(col, "stroke"), width])


func _paint() -> void:
	var w: float = maxf(1.4, _s * 0.085)  # épaisseur de trait
	match kind:
		Kind.COIN:
			_circle(_p(0.5, 0.5), _s * 0.46, accent, true, -1.0)
			_circle(_p(0.5, 0.5), _s * 0.46, AltitudeTheme.BRASS_DARK, false, maxf(1.0, _s * 0.05))
			_circle(_p(0.5, 0.5), _s * 0.34, AltitudeTheme.BRASS_LIGHT, false, maxf(1.0, _s * 0.04))
			# Petit sommet gravé.
			_poly([_p(0.27, 0.64), _p(0.44, 0.36), _p(0.53, 0.5), _p(0.6, 0.42), _p(0.74, 0.64)], AltitudeTheme.SNOW_WHITE)
		Kind.CLOCK:
			_circle(_p(0.5, 0.5), _s * 0.40, color, false, w)
			_line(_p(0.5, 0.5), _p(0.5, 0.25), color, w)
			_line(_p(0.5, 0.5), _p(0.68, 0.58), accent, w)
			_circle(_p(0.5, 0.5), w * 0.7, color, true, -1.0)
		Kind.STAR:
			var pts: PackedVector2Array = _star_points(_p(0.5, 0.54), _s * 0.47, _s * 0.2)
			if filled:
				_poly(pts, accent)
			else:
				_poly(pts, Color(accent, 0.16))
			var closed: PackedVector2Array = pts.duplicate()
			closed.append(pts[0])
			_polyline(closed, accent if filled else Color(accent, 0.95), maxf(1.0, _s * 0.06))
		Kind.PAUSE:
			_rrect(Rect2(_p(0.3, 0.26), Vector2(_s * 0.14, _s * 0.48)), color)
			_rrect(Rect2(_p(0.56, 0.26), Vector2(_s * 0.14, _s * 0.48)), color)
		Kind.SPEED1:
			_tri_play(0.5, 0.26)
		Kind.SPEED2:
			_tri_play(0.37, 0.22)
			_tri_play(0.63, 0.22)
		Kind.SPEED3:
			_tri_play(0.25, 0.18)
			_tri_play(0.5, 0.18)
			_tri_play(0.75, 0.18)
		Kind.PISTE:
			# Montagne + piste sinueuse + fanion.
			_polyline(PackedVector2Array([_p(0.06, 0.86), _p(0.42, 0.18), _p(0.58, 0.4), _p(0.66, 0.3), _p(0.94, 0.86)]), color, w)
			_polyline(PackedVector2Array([_p(0.42, 0.26), _p(0.34, 0.44), _p(0.56, 0.56), _p(0.4, 0.72), _p(0.52, 0.86)]), accent, w * 0.95)
			_line(_p(0.66, 0.3), _p(0.66, 0.08), color, w * 0.7)
			_poly([_p(0.66, 0.08), _p(0.82, 0.13), _p(0.66, 0.19)], accent)
		Kind.LIFT:
			# Câble, pylône et siège suspendu.
			_line(_p(0.04, 0.62), _p(0.96, 0.16), color, w * 0.7)
			_line(_p(0.78, 0.25), _p(0.78, 0.94), color, w)
			_line(_p(0.68, 0.25), _p(0.88, 0.25), color, w)
			_line(_p(0.36, 0.46), _p(0.36, 0.66), color, w * 0.7)
			_rrect(Rect2(_p(0.22, 0.64), Vector2(_s * 0.28, _s * 0.1)), accent)
			_line(_p(0.22, 0.74), _p(0.22, 0.86), accent, w * 0.8)
		Kind.VILLAGE:
			# Chalet : toit débordant, façade, fenêtre/porte.
			_poly([_p(0.2, 0.52), _p(0.8, 0.52), _p(0.8, 0.9), _p(0.2, 0.9)], Color(accent, 0.28))
			_polyline(PackedVector2Array([_p(0.2, 0.52), _p(0.2, 0.9), _p(0.8, 0.9), _p(0.8, 0.52)]), color, w)
			_polyline(PackedVector2Array([_p(0.06, 0.58), _p(0.5, 0.16), _p(0.94, 0.58)]), color, w * 1.15)
			_rrect(Rect2(_p(0.42, 0.64), Vector2(_s * 0.16, _s * 0.26)), color)
			_line(_p(0.66, 0.2), _p(0.66, 0.34), color, w)  # cheminée
		Kind.ROAD:
			_poly([_p(0.36, 0.1), _p(0.64, 0.1), _p(0.92, 0.9), _p(0.08, 0.9)], Color(color, 0.14))
			_line(_p(0.36, 0.1), _p(0.08, 0.9), color, w)
			_line(_p(0.64, 0.1), _p(0.92, 0.9), color, w)
			for i: int in 3:
				var a: float = 0.16 + i * 0.26
				_line(_p(0.5, a), _p(0.5, a + 0.14 + i * 0.03), accent, w * (0.8 + i * 0.25))
		Kind.DEMOLISH:
			# Masse : manche en diagonale + tête rectangulaire.
			_line(_p(0.2, 0.86), _p(0.62, 0.36), color, w * 1.2)
			var c: Vector2 = _p(0.66, 0.3)
			var ang: float = deg_to_rad(-50.0 + 90.0)
			var hx: Vector2 = Vector2(cos(ang), sin(ang)) * _s * 0.24
			var hy: Vector2 = Vector2(-sin(ang), cos(ang)) * _s * 0.11
			_poly([c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy], accent)
			_polyline(PackedVector2Array([c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy, c - hx - hy]), AltitudeTheme.BRASS_DARK, maxf(1.0, w * 0.5))
			# Éclats.
			_line(_p(0.88, 0.62), _p(0.96, 0.7), color, w * 0.6)
			_line(_p(0.82, 0.72), _p(0.86, 0.84), color, w * 0.6)
		Kind.VISITOR:
			# Skieur stylisé : tête + buste (bonnet laiton), sans visage.
			_circle(_p(0.5, 0.3), _s * 0.15, color, true, -1.0)
			_poly([_p(0.38, 0.2), _p(0.5, 0.1), _p(0.62, 0.2)], accent)
			_poly([_p(0.22, 0.9), _p(0.3, 0.58), _p(0.5, 0.5), _p(0.7, 0.58), _p(0.78, 0.9)], color)
		Kind.FLAG:
			# Fanion d'objectif sur un mât, petit sommet au pied.
			_line(_p(0.3, 0.08), _p(0.3, 0.92), color, w)
			_poly([_p(0.3, 0.1), _p(0.84, 0.24), _p(0.3, 0.4)], accent)
			_polyline(PackedVector2Array([_p(0.3, 0.1), _p(0.84, 0.24), _p(0.3, 0.4)]), AltitudeTheme.BRASS_DARK, maxf(1.0, w * 0.5))
			_line(_p(0.14, 0.92), _p(0.62, 0.92), color, w)


func _p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _s


func _poly(pts: Array, col: Color) -> void:
	var arr: PackedVector2Array = PackedVector2Array(pts)
	if _svg_mode:
		_svg.append('<polygon points="%s" %s/>' % [_pts(arr), _c(col, "fill")])
		return
	draw_colored_polygon(arr, col)
	# Bord anticrénelé fin pour adoucir les polygones pleins.
	var closed: PackedVector2Array = arr.duplicate()
	closed.append(arr[0])
	draw_polyline(closed, col, 1.0, true)


func _rrect(r: Rect2, col: Color) -> void:
	if _svg_mode:
		var rad: float = float(int(minf(r.size.x, r.size.y) * 0.4))
		_svg.append('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" rx="%.2f" %s/>' % [
			r.position.x, r.position.y, r.size.x, r.size.y, rad, _c(col, "fill")])
		return
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(minf(r.size.x, r.size.y) * 0.4))
	sb.anti_aliasing = true
	draw_style_box(sb, r)


func _tri_play(cx: float, half_w: float) -> void:
	var h: float = 0.27
	_poly([_p(cx - half_w * 0.55, 0.5 - h), _p(cx + half_w * 0.65, 0.5), _p(cx - half_w * 0.55, 0.5 + h)], color)


func _star_points(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 10:
		var a: float = -PI * 0.5 + i * PI / 5.0
		var r: float = r_out if i % 2 == 0 else r_in
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts
