class_name BuildingGlyphs
extends RefCounted
## Pictogrammes maison des bâtiments (polygones 2D dans le carré [-1, 1], y vers le haut).
## Servent aux enseignes 3D des bâtiments (BuildingKit.sign_plate) et aux repères lointains
## (PlayerVillageView). Formes simples et pleines, lisibles à quelques pixels :
## ticket = forfait à encoches, skis = paire de skis croisés, food = fourchette et couteau,
## bed = lit, parking = lettre P, star = étoile de l'école de ski.

const ALL: Array[String] = ["ticket", "skis", "food", "bed", "parking", "star"]


static func index_of(glyph: String) -> int:
	return ALL.find(glyph)


static func polys(glyph: String) -> Array[PackedVector2Array]:
	match glyph:
		"ticket":
			return [_ticket()]
		"skis":
			return [_ski(Vector2(-0.3, 0.0)), _ski(Vector2(0.22, 0.0)),
					_rot(_rect(-0.5, -0.2, -0.1, 0.02), Vector2(-0.3, 0.0)), _rot(_rect(0.02, -0.2, 0.42, 0.02), Vector2(0.22, 0.0))]
		"food":
			return _food()
		"bed":
			return [_rect(-0.85, -0.55, -0.68, 0.55), _rect(-0.68, -0.2, 0.85, 0.12), _rect(-0.6, 0.14, -0.22, 0.38),
					_rect(-0.22, 0.14, 0.85, 0.26), _rect(0.72, -0.55, 0.85, -0.2)]
		"parking":
			return [_rect(-0.5, -0.85, -0.2, 0.85), _rect(-0.2, 0.6, 0.3, 0.85), _rect(-0.2, -0.05, 0.3, 0.2),
					_rect(0.3, 0.2, 0.55, 0.6), _arc_corner(Vector2(0.3, 0.6), 0.25, 0.0), _arc_corner(Vector2(0.3, 0.2), 0.25, -1.0)]
		"star":
			return [_star(0.92, 0.4)]
	return []


static func _rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


## Ski incliné à spatule recourbée, centré en c.
static func _ski(c: Vector2) -> PackedVector2Array:
	var pts: Array[Vector2] = [Vector2(-0.11, -0.95), Vector2(0.11, -0.95), Vector2(0.11, 0.55), Vector2(0.26, 0.78),
			Vector2(0.16, 0.92), Vector2(-0.02, 0.74), Vector2(-0.11, 0.6)]
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		out.append(c + p.rotated(deg_to_rad(-18.0)))
	return out


static func _rot(poly: PackedVector2Array, pivot: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in poly:
		out.append(pivot + (p - pivot).rotated(deg_to_rad(-18.0)))
	return out


static func _ticket() -> PackedVector2Array:
	var hw: float = 0.9
	var hh: float = 0.55
	var r: float = 0.2
	var out: PackedVector2Array = PackedVector2Array()
	out.append(Vector2(-hw, -hh))
	out.append(Vector2(hw, -hh))
	# Encoche droite (demi-cercle vers l'intérieur).
	for i: int in 7:
		var a: float = -PI * 0.5 + PI * float(i) / 6.0
		out.append(Vector2(hw - cos(a) * r, sin(a) * r))
	out.append(Vector2(hw, hh))
	out.append(Vector2(-hw, hh))
	for i: int in 7:
		var a2: float = PI * 0.5 - PI * float(i) / 6.0
		out.append(Vector2(-hw + cos(a2) * r, sin(a2) * r))
	return out


static func _food() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	# Fourchette : manche, base, trois dents.
	out.append(_rect(-0.52, -0.9, -0.34, 0.15))
	out.append(_rect(-0.72, 0.1, -0.14, 0.3))
	for x: float in [-0.72, -0.5, -0.28]:
		out.append(_rect(x, 0.28, x + 0.14, 0.88))
	# Couteau : manche et lame arrondie.
	out.append(_rect(0.3, -0.9, 0.5, 0.0))
	out.append(PackedVector2Array([Vector2(0.3, 0.0), Vector2(0.62, 0.0), Vector2(0.64, 0.5), Vector2(0.55, 0.8), Vector2(0.3, 0.9)]))
	return out


## Quart d'anneau du P (arrondi de la boucle). sgn = 0 : coin haut-droit, -1 : coin bas-droit.
static func _arc_corner(c: Vector2, r: float, sgn: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.append(c)
	var a0: float = 0.0 if sgn == 0.0 else -PI * 0.5
	for i: int in 5:
		var a: float = a0 + PI * 0.5 * float(i) / 4.0
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


static func _star(r_out: float, r_in: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 10:
		var a: float = PI * 0.5 + TAU * float(i) / 10.0
		var r: float = r_out if i % 2 == 0 else r_in
		out.append(Vector2(cos(a), sin(a) - 0.06) * r)
	return out


## Triangles (liste plate de sommets, 3 par triangle) d'un pictogramme.
static func triangles(glyph: String) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for poly: PackedVector2Array in polys(glyph):
		var idx: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
		for i: int in idx:
			out.append(poly[i])
	return out
