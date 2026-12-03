class_name HudIcon
extends Control
## Icônes vectorielles dessinées en code (aucune image, aucun emoji), dans un carré unité mis à l'échelle.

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


func _draw() -> void:
	_s = minf(size.x, size.y)
	_o = (size - Vector2(_s, _s)) * 0.5
	var w: float = maxf(1.4, _s * 0.085)  # épaisseur de trait
	match kind:
		Kind.COIN:
			draw_circle(_p(0.5, 0.5), _s * 0.46, accent, true, -1.0, true)
			draw_circle(_p(0.5, 0.5), _s * 0.46, AltitudeTheme.BRASS_DARK, false, maxf(1.0, _s * 0.05), true)
			draw_circle(_p(0.5, 0.5), _s * 0.34, AltitudeTheme.BRASS_LIGHT, false, maxf(1.0, _s * 0.04), true)
			# Petit sommet gravé.
			_poly([_p(0.27, 0.64), _p(0.44, 0.36), _p(0.53, 0.5), _p(0.6, 0.42), _p(0.74, 0.64)], AltitudeTheme.SNOW_WHITE)
		Kind.CLOCK:
			draw_circle(_p(0.5, 0.5), _s * 0.40, color, false, w, true)
			draw_line(_p(0.5, 0.5), _p(0.5, 0.25), color, w, true)
			draw_line(_p(0.5, 0.5), _p(0.68, 0.58), accent, w, true)
			draw_circle(_p(0.5, 0.5), w * 0.7, color, true, -1.0, true)
		Kind.STAR:
			var pts: PackedVector2Array = _star_points(_p(0.5, 0.54), _s * 0.47, _s * 0.2)
			if filled:
				_poly(pts, accent)
			else:
				_poly(pts, Color(accent, 0.16))
			var closed: PackedVector2Array = pts.duplicate()
			closed.append(pts[0])
			draw_polyline(closed, accent if filled else Color(accent, 0.95), maxf(1.0, _s * 0.06), true)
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
			draw_polyline(PackedVector2Array([_p(0.06, 0.86), _p(0.42, 0.18), _p(0.58, 0.4), _p(0.66, 0.3), _p(0.94, 0.86)]), color, w, true)
			draw_polyline(PackedVector2Array([_p(0.42, 0.26), _p(0.34, 0.44), _p(0.56, 0.56), _p(0.4, 0.72), _p(0.52, 0.86)]), accent, w * 0.95, true)
			draw_line(_p(0.66, 0.3), _p(0.66, 0.08), color, w * 0.7, true)
			_poly([_p(0.66, 0.08), _p(0.82, 0.13), _p(0.66, 0.19)], accent)
		Kind.LIFT:
			# Câble, pylône et siège suspendu.
			draw_line(_p(0.04, 0.62), _p(0.96, 0.16), color, w * 0.7, true)
			draw_line(_p(0.78, 0.25), _p(0.78, 0.94), color, w, true)
			draw_line(_p(0.68, 0.25), _p(0.88, 0.25), color, w, true)
			draw_line(_p(0.36, 0.46), _p(0.36, 0.66), color, w * 0.7, true)
			_rrect(Rect2(_p(0.22, 0.64), Vector2(_s * 0.28, _s * 0.1)), accent)
			draw_line(_p(0.22, 0.74), _p(0.22, 0.86), accent, w * 0.8, true)
		Kind.VILLAGE:
			# Chalet : toit débordant, façade, fenêtre/porte.
			_poly([_p(0.2, 0.52), _p(0.8, 0.52), _p(0.8, 0.9), _p(0.2, 0.9)], Color(accent, 0.28))
			draw_polyline(PackedVector2Array([_p(0.2, 0.52), _p(0.2, 0.9), _p(0.8, 0.9), _p(0.8, 0.52)]), color, w, true)
			draw_polyline(PackedVector2Array([_p(0.06, 0.58), _p(0.5, 0.16), _p(0.94, 0.58)]), color, w * 1.15, true)
			_rrect(Rect2(_p(0.42, 0.64), Vector2(_s * 0.16, _s * 0.26)), color)
			draw_line(_p(0.66, 0.2), _p(0.66, 0.34), color, w, true)  # cheminée
		Kind.ROAD:
			_poly([_p(0.36, 0.1), _p(0.64, 0.1), _p(0.92, 0.9), _p(0.08, 0.9)], Color(color, 0.14))
			draw_line(_p(0.36, 0.1), _p(0.08, 0.9), color, w, true)
			draw_line(_p(0.64, 0.1), _p(0.92, 0.9), color, w, true)
			for i: int in 3:
				var a: float = 0.16 + i * 0.26
				draw_line(_p(0.5, a), _p(0.5, a + 0.14 + i * 0.03), accent, w * (0.8 + i * 0.25), true)
		Kind.DEMOLISH:
			# Masse : manche en diagonale + tête rectangulaire.
			draw_line(_p(0.2, 0.86), _p(0.62, 0.36), color, w * 1.2, true)
			var c: Vector2 = _p(0.66, 0.3)
			var ang: float = deg_to_rad(-50.0 + 90.0)
			var hx: Vector2 = Vector2(cos(ang), sin(ang)) * _s * 0.24
			var hy: Vector2 = Vector2(-sin(ang), cos(ang)) * _s * 0.11
			_poly([c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy], accent)
			draw_polyline(PackedVector2Array([c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy, c - hx - hy]), AltitudeTheme.BRASS_DARK, maxf(1.0, w * 0.5), true)
			# Éclats.
			draw_line(_p(0.88, 0.62), _p(0.96, 0.7), color, w * 0.6, true)
			draw_line(_p(0.82, 0.72), _p(0.86, 0.84), color, w * 0.6, true)
		Kind.VISITOR:
			# Skieur stylisé : tête + buste (bonnet laiton), sans visage.
			draw_circle(_p(0.5, 0.3), _s * 0.15, color, true, -1.0, true)
			_poly([_p(0.38, 0.2), _p(0.5, 0.1), _p(0.62, 0.2)], accent)
			_poly([_p(0.22, 0.9), _p(0.3, 0.58), _p(0.5, 0.5), _p(0.7, 0.58), _p(0.78, 0.9)], color)
		Kind.FLAG:
			# Fanion d'objectif sur un mât, petit sommet au pied.
			draw_line(_p(0.3, 0.08), _p(0.3, 0.92), color, w, true)
			_poly([_p(0.3, 0.1), _p(0.84, 0.24), _p(0.3, 0.4)], accent)
			draw_polyline(PackedVector2Array([_p(0.3, 0.1), _p(0.84, 0.24), _p(0.3, 0.4)]), AltitudeTheme.BRASS_DARK, maxf(1.0, w * 0.5), true)
			draw_line(_p(0.14, 0.92), _p(0.62, 0.92), color, w, true)


func _p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _s


func _poly(pts: Array, col: Color) -> void:
	var arr: PackedVector2Array = PackedVector2Array(pts)
	draw_colored_polygon(arr, col)
	# Bord anticrénelé fin pour adoucir les polygones pleins.
	var closed: PackedVector2Array = arr.duplicate()
	closed.append(arr[0])
	draw_polyline(closed, col, 1.0, true)


func _rrect(r: Rect2, col: Color) -> void:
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
