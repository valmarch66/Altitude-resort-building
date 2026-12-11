class_name Icon
extends Control
## Pictogrammes vectoriels dessinés au trait (pas d'émoji, pas de police de symboles) : nets à toute échelle.

var icon: String = "market"
var color: Color = Kit.INK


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
	draw_set_transform(o, 0.0, Vector2(s / 24.0, s / 24.0))
	var c: Color = color
	var w: float = 2.0
	match icon:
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
