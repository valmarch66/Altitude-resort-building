class_name BuildIcon
extends Control
## Icônes vectorielles de la barre de construction (dessinées en code, aucune image ni emoji),
## dans le même esprit que HudIcon : trait ardoise, accents laiton.

enum Kind { CHECK, CROSS, UNDO, TBAR, CHAIR, LENGTH, DROP, MAGNET, WARNING, INFO, ROTATE, TRASH, LOCK,
	SHAPE_CIRCLE, SHAPE_SQUARE, SHAPE_TRIANGLE, SHAPE_DIAMOND, HINT, CARPET, GONDOLA, CABLE_CAR,
	REDO, NARROW, WIDEN }

## Forme de chaque difficulté (vert ●, bleu ■, rouge ▲, noir ◆) : la couleur est toujours doublée d'une forme.
const DIFFICULTY_SHAPES: Array[Kind] = [Kind.SHAPE_CIRCLE, Kind.SHAPE_SQUARE, Kind.SHAPE_TRIANGLE, Kind.SHAPE_DIAMOND]

var kind: Kind = Kind.CHECK:
	set(v):
		kind = v
		queue_redraw()
var color: Color = AltitudeTheme.SLATE:
	set(v):
		color = v
		queue_redraw()
var accent: Color = AltitudeTheme.BRASS:
	set(v):
		accent = v
		queue_redraw()

var _s: float = 1.0
var _o: Vector2 = Vector2.ZERO


func _init(p_kind: Kind = Kind.CHECK, p_size: float = 20.0) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _draw() -> void:
	_s = minf(size.x, size.y)
	_o = (size - Vector2(_s, _s)) * 0.5
	var w: float = maxf(1.5, _s * 0.11)
	match kind:
		Kind.CHECK:
			draw_polyline(PackedVector2Array([_p(0.16, 0.54), _p(0.4, 0.78), _p(0.86, 0.24)]), color, w * 1.25, true)
		Kind.CROSS:
			draw_line(_p(0.24, 0.24), _p(0.76, 0.76), color, w * 1.15, true)
			draw_line(_p(0.76, 0.24), _p(0.24, 0.76), color, w * 1.15, true)
		Kind.UNDO:
			# Flèche en arc qui revient vers la gauche.
			var pts: PackedVector2Array = PackedVector2Array()
			for i: int in 13:
				var a: float = lerpf(-PI * 0.5, PI * 0.62, float(i) / 12.0)
				pts.append(_p(0.52, 0.55) + Vector2(cos(a), sin(a)) * _s * 0.3)
			pts.reverse()
			pts.append(_p(0.2, 0.25))
			draw_polyline(pts, color, w, true)
			_poly([_p(0.12, 0.25), _p(0.34, 0.1), _p(0.34, 0.4)], color)
		Kind.REDO:
			# Miroir d'UNDO : flèche en arc qui repart vers la droite.
			var rp: PackedVector2Array = PackedVector2Array()
			for i: int in 13:
				var a: float = lerpf(-PI * 0.5, PI * 0.62, float(i) / 12.0)
				var q: Vector2 = Vector2(0.52, 0.55) + Vector2(cos(a), sin(a)) * 0.3
				rp.append(_p(1.0 - q.x, q.y))
			rp.reverse()
			rp.append(_p(0.8, 0.25))
			draw_polyline(rp, color, w, true)
			_poly([_p(0.88, 0.25), _p(0.66, 0.1), _p(0.66, 0.4)], color)
		Kind.NARROW, Kind.WIDEN:
			# Deux bords de piste et deux flèches : vers l'intérieur (rétrécir) ou l'extérieur (élargir).
			draw_line(_p(0.08, 0.12), _p(0.08, 0.88), color, w * 0.8, true)
			draw_line(_p(0.92, 0.12), _p(0.92, 0.88), color, w * 0.8, true)
			var inward: bool = kind == Kind.NARROW
			for sgn: float in [-1.0, 1.0]:
				var x0: float = 0.5 + sgn * (0.34 if inward else 0.08)
				var x1: float = 0.5 + sgn * (0.1 if inward else 0.32)
				draw_line(_p(x0, 0.5), _p(x1, 0.5), color, w * 0.9, true)
				var tip: float = x1 + sgn * (-0.02 if inward else 0.06)
				var back: float = x1 + sgn * (0.12 if inward else -0.08)
				_poly([_p(tip, 0.5), _p(back, 0.34), _p(back, 0.66)], color)
		Kind.TBAR:
			# Câble, perche en T et pylône.
			draw_line(_p(0.04, 0.66), _p(0.96, 0.2), color, w * 0.65, true)
			draw_line(_p(0.82, 0.27), _p(0.82, 0.96), color, w, true)
			draw_line(_p(0.72, 0.3), _p(0.92, 0.24), color, w, true)
			draw_line(_p(0.38, 0.49), _p(0.38, 0.84), accent, w * 0.85, true)
			draw_line(_p(0.24, 0.84), _p(0.52, 0.84), accent, w * 1.1, true)
		Kind.CHAIR:
			draw_line(_p(0.04, 0.6), _p(0.96, 0.14), color, w * 0.65, true)
			draw_line(_p(0.82, 0.21), _p(0.82, 0.96), color, w, true)
			draw_line(_p(0.72, 0.24), _p(0.92, 0.18), color, w, true)
			draw_line(_p(0.36, 0.43), _p(0.36, 0.64), color, w * 0.7, true)
			_rrect(Rect2(_p(0.2, 0.62), Vector2(_s * 0.32, _s * 0.1)), accent)
			draw_line(_p(0.21, 0.5), _p(0.21, 0.66), accent, w * 0.8, true)
			draw_line(_p(0.2, 0.72), _p(0.2, 0.86), accent, w * 0.8, true)
		Kind.CARPET:
			# Tapis roulant en pente douce : bande, rouleaux, petit skieur.
			draw_line(_p(0.06, 0.82), _p(0.94, 0.52), color, w * 1.3, true)
			for t: float in [0.1, 0.9]:
				draw_circle(_p(lerpf(0.06, 0.94, t), lerpf(0.82, 0.52, t) + 0.08), _s * 0.06, color)
			draw_line(_p(0.46, 0.64), _p(0.46, 0.36), accent, w, true)
			draw_circle(_p(0.46, 0.28), _s * 0.07, accent)
			draw_line(_p(0.34, 0.7), _p(0.6, 0.61), accent, w * 0.9, true)
		Kind.GONDOLA:
			# Câble, pince et cabine vitrée.
			draw_line(_p(0.04, 0.34), _p(0.96, 0.1), color, w * 0.65, true)
			draw_line(_p(0.5, 0.22), _p(0.5, 0.42), color, w * 0.8, true)
			_rrect(Rect2(_p(0.28, 0.42), Vector2(_s * 0.44, _s * 0.44)), color)
			_rrect(Rect2(_p(0.34, 0.5), Vector2(_s * 0.32, _s * 0.16)), accent)
		Kind.CABLE_CAR:
			# Deux câbles, suspente en V et grande cabine sous un sommet.
			_poly([_p(0.0, 0.96), _p(0.3, 0.5), _p(0.52, 0.96)], Color(color, 0.35))
			draw_line(_p(0.04, 0.3), _p(0.96, 0.04), color, w * 0.55, true)
			draw_line(_p(0.04, 0.38), _p(0.96, 0.12), color, w * 0.55, true)
			draw_line(_p(0.6, 0.18), _p(0.5, 0.48), color, w * 0.8, true)
			draw_line(_p(0.6, 0.18), _p(0.74, 0.48), color, w * 0.8, true)
			_rrect(Rect2(_p(0.42, 0.48), Vector2(_s * 0.42, _s * 0.3)), accent)
			_rrect(Rect2(_p(0.47, 0.53), Vector2(_s * 0.32, _s * 0.1)), color)
		Kind.LENGTH:
			draw_line(_p(0.1, 0.5), _p(0.9, 0.5), color, w * 0.9, true)
			draw_line(_p(0.1, 0.3), _p(0.1, 0.7), color, w * 0.9, true)
			draw_line(_p(0.9, 0.3), _p(0.9, 0.7), color, w * 0.9, true)
		Kind.DROP:
			# Dénivelé : pente + double flèche verticale.
			draw_line(_p(0.04, 0.9), _p(0.6, 0.12), Color(color, 0.5), w * 0.8, true)
			draw_line(_p(0.04, 0.9), _p(0.96, 0.9), Color(color, 0.5), w * 0.8, true)
			draw_line(_p(0.78, 0.2), _p(0.78, 0.8), color, w * 0.9, true)
			_poly([_p(0.78, 0.06), _p(0.64, 0.28), _p(0.92, 0.28)], color)
			_poly([_p(0.78, 0.9), _p(0.64, 0.68), _p(0.92, 0.68)], color)
		Kind.MAGNET:
			# Aimant en U.
			var arc: PackedVector2Array = PackedVector2Array()
			for i: int in 13:
				var a: float = lerpf(0.0, PI, float(i) / 12.0)
				arc.append(_p(0.5, 0.5) + Vector2(cos(a), sin(a)) * _s * 0.28)
			arc.insert(0, _p(0.78, 0.18))
			arc.append(_p(0.22, 0.18))
			draw_polyline(arc, color, w * 1.6, true)
			draw_line(_p(0.78, 0.12), _p(0.78, 0.3), accent, w * 1.7)
			draw_line(_p(0.22, 0.12), _p(0.22, 0.3), accent, w * 1.7)
		Kind.WARNING:
			draw_circle(_p(0.5, 0.5), _s * 0.46, color, true, -1.0, true)
			draw_line(_p(0.5, 0.24), _p(0.5, 0.58), AltitudeTheme.SNOW_WHITE, w * 1.1, true)
			draw_circle(_p(0.5, 0.74), w * 0.65, AltitudeTheme.SNOW_WHITE, true, -1.0, true)
		Kind.ROTATE:
			# Flèche circulaire (quart de tour dans le sens horaire).
			var rp: PackedVector2Array = PackedVector2Array()
			for i: int in 15:
				var a: float = lerpf(-PI * 0.95, PI * 0.45, float(i) / 14.0)
				rp.append(_p(0.5, 0.52) + Vector2(cos(a), sin(a)) * _s * 0.3)
			draw_polyline(rp, color, w, true)
			var tip: Vector2 = rp[rp.size() - 1]
			_poly([tip + Vector2(_s * 0.16, -_s * 0.04), tip + Vector2(-_s * 0.1, -_s * 0.12), tip + Vector2(-_s * 0.04, _s * 0.14)], color)
		Kind.TRASH:
			# Pelle de démolition stylisée : poubelle à couvercle.
			draw_line(_p(0.2, 0.26), _p(0.8, 0.26), color, w, true)
			draw_line(_p(0.4, 0.26), _p(0.42, 0.14), color, w * 0.8, true)
			draw_line(_p(0.42, 0.14), _p(0.58, 0.14), color, w * 0.8, true)
			draw_line(_p(0.58, 0.14), _p(0.6, 0.26), color, w * 0.8, true)
			_poly([_p(0.27, 0.34), _p(0.73, 0.34), _p(0.67, 0.9), _p(0.33, 0.9)], color)
		Kind.LOCK:
			# Cadenas : anse + corps plein (élément verrouillé par la progression).
			var arc2: PackedVector2Array = PackedVector2Array()
			for i: int in 11:
				var a2: float = lerpf(PI, TAU, float(i) / 10.0)
				arc2.append(_p(0.5, 0.44) + Vector2(cos(a2), sin(a2)) * _s * 0.2)
			draw_polyline(arc2, color, w * 1.1, true)
			_rrect(Rect2(_p(0.22, 0.44), Vector2(_s * 0.56, _s * 0.46)), color)
			draw_circle(_p(0.5, 0.64), _s * 0.06, AltitudeTheme.SNOW_WHITE, true, -1.0, true)
		Kind.SHAPE_CIRCLE:
			draw_circle(_p(0.5, 0.5), _s * 0.36, color, true, -1.0, true)
		Kind.SHAPE_SQUARE:
			draw_rect(Rect2(_p(0.18, 0.18), Vector2(_s * 0.64, _s * 0.64)), color)
		Kind.SHAPE_TRIANGLE:
			_poly([_p(0.5, 0.12), _p(0.9, 0.84), _p(0.1, 0.84)], color)
		Kind.SHAPE_DIAMOND:
			_poly([_p(0.5, 0.06), _p(0.94, 0.5), _p(0.5, 0.94), _p(0.06, 0.5)], color)
		Kind.HINT:
			# « i » dans un rond ardoise clair.
			draw_circle(_p(0.5, 0.5), _s * 0.44, Color(color, 0.14), true, -1.0, true)
			draw_circle(_p(0.5, 0.5), _s * 0.44, color, false, w * 0.8, true)
			draw_circle(_p(0.5, 0.29), w * 0.7, color, true, -1.0, true)
			draw_line(_p(0.5, 0.43), _p(0.5, 0.74), color, w * 1.1, true)
		Kind.INFO:
			draw_circle(_p(0.5, 0.5), _s * 0.46, color, true, -1.0, true)
			draw_polyline(PackedVector2Array([_p(0.27, 0.52), _p(0.44, 0.68), _p(0.74, 0.34)]), AltitudeTheme.SNOW_WHITE, w * 1.1, true)


func _p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _s


func _poly(pts: Array, col: Color) -> void:
	var arr: PackedVector2Array = PackedVector2Array(pts)
	draw_colored_polygon(arr, col)
	var closed: PackedVector2Array = arr.duplicate()
	closed.append(arr[0])
	draw_polyline(closed, col, 1.0, true)


func _rrect(r: Rect2, col: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(minf(r.size.x, r.size.y) * 0.4))
	sb.anti_aliasing = true
	draw_style_box(sb, r)
