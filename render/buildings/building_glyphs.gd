class_name BuildingGlyphs
extends RefCounted
## Pictogrammes maison des bâtiments (polygones 2D dans le carré [-1, 1], y vers le haut).
## Servent aux enseignes 3D des bâtiments (BuildingKit.sign_plate) et aux repères lointains
## (PlayerVillageView). Formes simples et pleines, lisibles à quelques pixels :
## ticket = forfait à encoches, skis = paire de skis croisés, food = fourchette et couteau,
## bed = lit, parking = lettre P, star = étoile de l'école de ski ; tourisme : house = chalet,
## skate = patin à glace, spa = bassin fumant, bag = sac de courses, sled = luge, bauble = boule de Noël,
## tree = sapin, lamp = lanterne, arch = arche.
## L'ordre de ALL est l'index du repère lointain : ajouter à la fin seulement.

const ALL: Array[String] = ["ticket", "skis", "food", "bed", "parking", "star",
	"house", "skate", "spa", "bag", "sled", "bauble", "tree", "lamp", "arch",
	# Étape 6 : chaussure de ski, chope, sommet, couronne, vague, car, croix de secours.
	"boot", "mug", "peak", "crown", "wave", "bus", "cross",
	# Étape 12 : pain, haltère, mairie, écusson, chasse-neige, caisse.
	"bread", "dumbbell", "hall", "shield", "plough", "crate"]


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
		"house":
			return [PackedVector2Array([Vector2(-0.95, 0.1), Vector2(0.95, 0.1), Vector2(0.0, 0.92)]),
					_rect(-0.68, -0.82, -0.16, 0.1), _rect(0.16, -0.82, 0.68, 0.1), _rect(-0.16, -0.2, 0.16, 0.1)]
		"skate":
			return [PackedVector2Array([Vector2(-0.55, -0.32), Vector2(0.72, -0.32), Vector2(0.72, -0.04), Vector2(0.18, 0.08),
					Vector2(0.02, 0.72), Vector2(-0.55, 0.72)]),
					_rect(-0.72, -0.64, 0.72, -0.5), _strip(_arc(Vector2(0.72, -0.42), 0.15, -PI * 0.5, PI * 0.5, 4), 0.07),
					_rect(-0.42, -0.5, -0.28, -0.32), _rect(0.38, -0.5, 0.52, -0.32)]
		"spa":
			var out: Array[PackedVector2Array] = [_bowl()]
			for x: float in [-0.42, 0.0, 0.42]:
				out.append(_strip(_wave(x, -0.02, 0.88), 0.075))
			return out
		"bag":
			return [PackedVector2Array([Vector2(-0.68, -0.85), Vector2(0.68, -0.85), Vector2(0.56, 0.3), Vector2(-0.56, 0.3)]),
					_strip(_arc(Vector2(0.0, 0.3), 0.3, PI, 0.0, 8), 0.07)]
		"sled":
			return [_rect(-0.85, -0.58, 0.55, -0.44), _strip(_arc(Vector2(0.55, -0.3), 0.21, -PI * 0.5, PI * 0.45, 5), 0.07),
					_rect(-0.72, -0.12, 0.62, 0.08), _rect(-0.52, -0.44, -0.38, -0.12), _rect(0.3, -0.44, 0.44, -0.12),
					_rect(-0.72, 0.08, -0.58, 0.42)]
		"bauble":
			return [_arc_poly(Vector2(0.0, -0.18), 0.62, 14), _rect(-0.2, 0.42, 0.2, 0.62),
					_strip(_arc(Vector2(0.0, 0.74), 0.13, PI, 0.0, 5), 0.05)]
		"tree":
			return [PackedVector2Array([Vector2(-0.8, -0.5), Vector2(0.8, -0.5), Vector2(0.0, 0.2)]),
					PackedVector2Array([Vector2(-0.62, -0.08), Vector2(0.62, -0.08), Vector2(0.0, 0.58)]),
					PackedVector2Array([Vector2(-0.44, 0.3), Vector2(0.44, 0.3), Vector2(0.0, 0.92)]),
					_rect(-0.12, -0.85, 0.12, -0.5)]
		"lamp":
			return [_rect(-0.07, -0.78, 0.07, 0.32), _rect(-0.28, -0.9, 0.28, -0.76), _rect(-0.26, 0.32, 0.26, 0.72),
					PackedVector2Array([Vector2(-0.38, 0.72), Vector2(0.38, 0.72), Vector2(0.0, 0.95)])]
		"arch":
			return [_strip(_arc(Vector2(0.0, -0.05), 0.66, PI, 0.0, 10), 0.11),
					_rect(-0.77, -0.85, -0.55, -0.05), _rect(0.55, -0.85, 0.77, -0.05),
					_star_at(Vector2(0.0, 0.2), 0.22, 0.1)]
		"boot":
			return [PackedVector2Array([Vector2(-0.45, 0.85), Vector2(0.2, 0.85), Vector2(0.2, -0.1), Vector2(0.8, -0.35),
					Vector2(0.8, -0.62), Vector2(-0.45, -0.62)]),
					_rect(-0.6, -0.85, 0.9, -0.7), _rect(-0.45, 0.25, 0.32, 0.38)]
		"mug":
			return [_rect(-0.6, -0.8, 0.3, 0.45), _strip(_arc(Vector2(0.3, -0.18), 0.32, -PI * 0.5, PI * 0.5, 6), 0.1),
					_arc_poly(Vector2(-0.38, 0.55), 0.24, 8), _arc_poly(Vector2(0.0, 0.6), 0.28, 8), _arc_poly(Vector2(0.2, 0.5), 0.2, 8)]
		"peak":
			return [PackedVector2Array([Vector2(-0.95, -0.75), Vector2(-0.15, 0.85), Vector2(0.35, -0.05), Vector2(0.55, 0.3),
					Vector2(0.95, -0.75)])]
		"crown":
			return [PackedVector2Array([Vector2(-0.85, -0.6), Vector2(0.85, -0.6), Vector2(0.95, 0.55), Vector2(0.45, 0.05),
					Vector2(0.0, 0.7), Vector2(-0.45, 0.05), Vector2(-0.95, 0.55)]), _rect(-0.85, -0.85, 0.85, -0.68)]
		"wave":
			var w_out: Array[PackedVector2Array] = []
			for y: float in [-0.5, 0.0, 0.5]:
				var pts: PackedVector2Array = PackedVector2Array()
				for i: int in 9:
					var x: float = lerpf(-0.9, 0.9, float(i) / 8.0)
					pts.append(Vector2(x, y + sin(x * PI * 1.5) * 0.14))
				w_out.append(_strip(pts, 0.09))
			return w_out
		"bus":
			return [_rect(-0.9, -0.5, 0.9, 0.7), _arc_poly(Vector2(-0.5, -0.55), 0.2, 8), _arc_poly(Vector2(0.5, -0.55), 0.2, 8)]
		"cross":
			return [_rect(-0.25, -0.85, 0.25, 0.85), _rect(-0.85, -0.25, 0.85, 0.25)]
		"bread":
			return [_rot(PackedVector2Array([Vector2(-0.9, -0.18), Vector2(-0.6, -0.36), Vector2(0.6, -0.36), Vector2(0.9, -0.18),
					Vector2(0.9, 0.18), Vector2(0.6, 0.36), Vector2(-0.6, 0.36), Vector2(-0.9, 0.18)]), Vector2.ZERO)]
		"dumbbell":
			return [_rect(-0.5, -0.08, 0.5, 0.08), _rect(-0.85, -0.45, -0.5, 0.45), _rect(0.5, -0.45, 0.85, 0.45)]
		"hall":
			return [PackedVector2Array([Vector2(-0.95, 0.35), Vector2(0.95, 0.35), Vector2(0.0, 0.9)]),
					_rect(-0.95, -0.85, 0.95, -0.68), _rect(-0.75, -0.68, -0.5, 0.3), _rect(-0.12, -0.68, 0.12, 0.3),
					_rect(0.5, -0.68, 0.75, 0.3)]
		"shield":
			return [PackedVector2Array([Vector2(-0.75, 0.85), Vector2(0.75, 0.85), Vector2(0.75, 0.0), Vector2(0.0, -0.9),
					Vector2(-0.75, 0.0)])]
		"plough":
			return [_rect(-0.45, -0.3, 0.75, 0.35), _rect(0.1, 0.35, 0.65, 0.75),
					PackedVector2Array([Vector2(-0.95, -0.55), Vector2(-0.55, -0.55), Vector2(-0.55, 0.45), Vector2(-0.95, 0.2)]),
					_arc_poly(Vector2(-0.15, -0.55), 0.2, 8), _arc_poly(Vector2(0.5, -0.55), 0.2, 8)]
		"crate":
			return [_rect(-0.85, -0.85, 0.85, -0.65), _rect(-0.85, 0.65, 0.85, 0.85), _rect(-0.85, -0.65, -0.65, 0.65),
					_rect(0.65, -0.65, 0.85, 0.65), _rot(_rect(-0.9, -0.09, 0.9, 0.09), Vector2.ZERO)]
	return []


## Points d'un arc de cercle de a0 à a1 (radians), `segs` segments.
static func _arc(c: Vector2, r: float, a0: float, a1: float, segs: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in segs + 1:
		var a: float = lerpf(a0, a1, float(i) / segs)
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


## Ligne ondulée verticale (vapeur) de y0 à y1 autour de x.
static func _wave(x: float, y0: float, y1: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 9:
		var t: float = float(i) / 8.0
		out.append(Vector2(x + 0.1 * sin(t * TAU), lerpf(y0, y1, t)))
	return out


## Disque plein (polygone à `segs` côtés).
static func _arc_poly(c: Vector2, r: float, segs: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in segs:
		var a: float = TAU * i / segs
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


## Trait épais (polygone) le long d'une polyligne, demi-épaisseur hw.
static func _strip(path: PackedVector2Array, hw: float) -> PackedVector2Array:
	var left: PackedVector2Array = PackedVector2Array()
	var right: PackedVector2Array = PackedVector2Array()
	for i: int in path.size():
		var a: Vector2 = path[maxi(i - 1, 0)]
		var b: Vector2 = path[mini(i + 1, path.size() - 1)]
		var n: Vector2 = (b - a).normalized().orthogonal()
		left.append(path[i] + n * hw)
		right.append(path[i] - n * hw)
	right.reverse()
	left.append_array(right)
	return left


## Bassin (demi-ellipse) du pictogramme spa.
static func _bowl() -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 11:
		var a: float = PI + PI * float(i) / 10.0
		out.append(Vector2(cos(a) * 0.88, -0.22 + sin(a) * 0.62))
	return out


static func _star_at(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 10:
		var a: float = PI * 0.5 + TAU * float(i) / 10.0
		out.append(c + Vector2(cos(a), sin(a)) * (r_out if i % 2 == 0 else r_in))
	return out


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
