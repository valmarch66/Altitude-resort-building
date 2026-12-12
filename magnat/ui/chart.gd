class_name Chart
extends Control
## Petite courbe (patrimoine mois par mois, échéancier de la dette), sans axes superflus : aire teintée,
## trait bleu nuit, dernier point laiton. Repères verticaux optionnels (fin d'un prêt, par exemple).

var values: Array[int] = []
## Libellés sous la courbe à gauche et à droite (par défaut : première et dernière valeur).
var left_label: String = ""
var right_label: String = ""
var line_color: Color = Kit.INK
var fill_color: Color = Color(Kit.SKY, 0.14)
## Repères : [[indice, texte], ...] dessinés en pointillés laiton.
var marks: Array = []
var empty_text: String = "La courbe apparaît après le premier mois."
## Le dernier point est mis en valeur (courbe historique) ; sinon c'est le premier (projection).
var accent_last: bool = true


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2(8, 12), size - Vector2(16, 30))
	draw_style_box(Kit.flat(Kit.PAPER, 10, Color(Kit.BRASS, 0.45), 1, 0.0), Rect2(Vector2.ZERO, size))
	var f: Font = Kit.base_font()
	if values.size() < 2:
		draw_string(f, Vector2(12, size.y * 0.5), empty_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24.0, 12, Kit.SLATE_SOFT)
		return
	var lo: float = minf(float(values.min()), 0.0) if not accent_last else float(values.min())
	var hi: float = float(values.max())
	if hi - lo < 1.0:
		hi = lo + 1.0
	# Lignes de repère horizontales discrètes.
	for gi: int in 3:
		var gy: float = r.position.y + r.size.y * float(gi + 1) / 4.0
		draw_line(Vector2(r.position.x, gy), Vector2(r.end.x, gy), Color(Kit.BRASS, 0.16), 1.0)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in values.size():
		var x: float = r.position.x + r.size.x * float(i) / float(values.size() - 1)
		var y: float = r.position.y + r.size.y * (1.0 - (float(values[i]) - lo) / (hi - lo))
		pts.append(Vector2(x, y))
	var area: PackedVector2Array = pts.duplicate()
	area.append(Vector2(r.end.x, r.end.y))
	area.append(Vector2(r.position.x, r.end.y))
	draw_colored_polygon(area, fill_color)
	for m: Variant in marks:
		var ma: Array = m as Array
		var mi: int = clampi(int(ma[0]), 0, values.size() - 1)
		var mx: float = pts[mi].x
		var yy: float = r.position.y
		while yy < r.end.y:
			draw_line(Vector2(mx, yy), Vector2(mx, minf(yy + 4.0, r.end.y)), Color(Kit.BRASS_DARK, 0.8), 1.0)
			yy += 7.0
		var txt: String = String(ma[1])
		var tw: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(f, Vector2(clampf(mx - tw * 0.5, 2.0, size.x - tw - 2.0), 10.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Kit.BRASS_DARK)
	draw_polyline(pts, line_color, 2.0, true)
	draw_circle(pts[pts.size() - 1] if accent_last else pts[0], 4.0, Kit.BRASS)
	var ll: String = left_label if left_label != "" else Catalog.money(values[0])
	draw_string(f, Vector2(r.position.x, size.y - 5), ll, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Kit.SLATE_SOFT)
	var last: String = right_label if right_label != "" else Catalog.money(values[values.size() - 1])
	var w: float = f.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(f, Vector2(r.end.x - w, size.y - 5), last, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Kit.INK)


## Jauge horizontale : remplissage `value` (0-1) et seuil `limit` (trait laiton), vert puis or puis rouge.
class Gauge:
	extends Control

	var value: float = 0.0
	var limit: float = 0.4
	var dark: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(0, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h: float = 10.0
		var y: float = (size.y - h) * 0.5
		var bg: Color = Color(Kit.CREAM, 0.18) if dark else Color(Kit.CREAM_DEEP, 0.9)
		draw_style_box(Kit.flat(bg, 5, Color(0, 0, 0, 0), 0, 0.0), Rect2(0, y, size.x, h))
		var v: float = clampf(value, 0.0, 1.0)
		var col: Color = Kit.GREEN
		if value > limit:
			col = Kit.RED
		elif value > limit * 0.8:
			col = Kit.GOLD
		if dark and col == Kit.GREEN:
			col = Color("6FB38A")
		if v > 0.0:
			draw_style_box(Kit.flat(col, 5, Color(0, 0, 0, 0), 0, 0.0), Rect2(0, y, maxf(size.x * v, h), h))
		var lx: float = size.x * clampf(limit, 0.0, 1.0)
		draw_line(Vector2(lx, y - 3.0), Vector2(lx, y + h + 3.0), Kit.BRASS_LIGHT if dark else Kit.BRASS_DARK, 2.0)
