class_name Chart
extends Control
## Petite courbe (patrimoine mois par mois), sans axes superflus : aire teintée, trait bleu nuit, dernier point laiton.

var values: Array[int] = []


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2(8, 10), size - Vector2(16, 26))
	draw_style_box(Kit.flat(Kit.PAPER, 10, Color(Kit.BRASS, 0.45), 1, 0.0), Rect2(Vector2.ZERO, size))
	if values.size() < 2:
		draw_string(Kit.base_font(), Vector2(12, size.y * 0.5), "La courbe apparaît après le premier mois.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.SLATE_SOFT)
		return
	var lo: float = float(values.min())
	var hi: float = float(values.max())
	if hi - lo < 1.0:
		hi = lo + 1.0
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in values.size():
		var x: float = r.position.x + r.size.x * float(i) / float(values.size() - 1)
		var y: float = r.position.y + r.size.y * (1.0 - (float(values[i]) - lo) / (hi - lo))
		pts.append(Vector2(x, y))
	var area: PackedVector2Array = pts.duplicate()
	area.append(Vector2(r.end.x, r.end.y))
	area.append(Vector2(r.position.x, r.end.y))
	draw_colored_polygon(area, Color(Kit.SKY, 0.14))
	draw_polyline(pts, Kit.INK, 2.0, true)
	draw_circle(pts[pts.size() - 1], 4.0, Kit.BRASS)
	var f: Font = Kit.base_font()
	draw_string(f, Vector2(r.position.x, size.y - 4), Catalog.money(values[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Kit.SLATE_SOFT)
	var last: String = Catalog.money(values[values.size() - 1])
	var w: float = f.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(f, Vector2(r.end.x - w, size.y - 4), last, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Kit.INK)
