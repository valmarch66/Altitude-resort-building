class_name MedalIcon
extends Control
## Médaille de scénario (lot J) dessinée : pleine (laiton, ruban) ou en creux (contour). La forme double
## la couleur : une médaille non obtenue est un simple cercle vide.

var filled: bool = false
var diameter: float = 22.0


func _init(is_filled: bool = false, d: float = 22.0) -> void:
	filled = is_filled
	diameter = d
	custom_minimum_size = Vector2(d, d * 1.25)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r: float = diameter * 0.5
	var c: Vector2 = Vector2(size.x * 0.5, size.y - r)
	if filled:
		# Ruban en V au-dessus de la médaille.
		var top: float = size.y - diameter * 1.25
		draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.75, -r * 0.2), Vector2(c.x - r * 0.75, top),
			Vector2(c.x - r * 0.1, top), c + Vector2(r * 0.15, -r * 0.4)]), Color("3F6E9A"))
		draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.75, -r * 0.2), Vector2(c.x + r * 0.75, top),
			Vector2(c.x + r * 0.1, top), c + Vector2(-r * 0.15, -r * 0.4)]), Color("B5483D"))
		draw_circle(c, r, AltitudeTheme.BRASS_DARK)
		draw_circle(c, r * 0.82, AltitudeTheme.BRASS)
		draw_arc(c, r * 0.6, 0.0, TAU, 24, AltitudeTheme.BRASS_LIGHT, maxf(1.0, r * 0.12), true)
	else:
		draw_arc(c, r - 1.0, 0.0, TAU, 32, Color(AltitudeTheme.SLATE_SOFT, 0.55), maxf(1.5, r * 0.14), true)
