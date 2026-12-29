class_name MeshKit
extends RefCounted
## Petit outil de construction de maillages low-poly facettés (normales plates, couleurs de sommet).
## Convention des UV partagée par les shaders du décor :
##   UV.x = hauteur normalisée (sapins) ou libre ; UV.y = « genre » du sommet
##   (0 = neutre, 1 = teinté par instance, 2 = neige, 3 = vitre/lumière émissive).

const KIND_PLAIN: float = 0.0
const KIND_TINT: float = 1.0
const KIND_SNOW: float = 2.0
const KIND_GLOW: float = 3.0
const KIND_GROUND: float = 2.25   ## neige au sol (bas-côtés, chemins) : devient prairie l'été
const KIND_ROAD: float = 4.0     ## chaussée : UV.x = position en travers (-1..1), traces de pneus et neige de rive

var st: SurfaceTool
var xform: Transform3D = Transform3D.IDENTITY
var tri_count: int = 0


func _init() -> void:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


## Triangle orienté : la face visible regarde vers `outward` (si nul, ordre tel quel).
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, kind: float = KIND_PLAIN, outward: Vector3 = Vector3.ZERO, ha: float = 0.0, hb: float = 0.0, hc: float = 0.0) -> void:
	var pa: Vector3 = xform * a
	var pb: Vector3 = xform * b
	var pc: Vector3 = xform * c
	var n: Vector3 = (pc - pa).cross(pb - pa)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if outward != Vector3.ZERO and n.dot(xform.basis * outward) < 0.0:
		n = -n
		var tp: Vector3 = pb
		pb = pc
		pc = tp
		var th: float = hb
		hb = hc
		hc = th
	st.set_color(col)
	st.set_normal(n)
	st.set_uv(Vector2(ha, kind))
	st.add_vertex(pa)
	st.set_uv(Vector2(hb, kind))
	st.add_vertex(pb)
	st.set_uv(Vector2(hc, kind))
	st.add_vertex(pc)
	tri_count += 1


## Quadrilatère a-b-c-d (dans l'ordre du contour).
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, kind: float = KIND_PLAIN, outward: Vector3 = Vector3.ZERO) -> void:
	tri(a, b, c, col, kind, outward)
	tri(a, c, d, col, kind, outward)


## Boîte alignée (dans le repère courant) de centre `c` et de demi-tailles `h`.
func box(c: Vector3, h: Vector3, col: Color, kind: float = KIND_PLAIN, skip_bottom: bool = true, side_col: Color = Color(0, 0, 0, 0)) -> void:
	var sc: Color = col if side_col.a == 0.0 else side_col
	var p: Array[Vector3] = []
	for i: int in 8:
		p.append(c + Vector3(h.x * (1.0 if i & 1 else -1.0), h.y * (1.0 if i & 2 else -1.0), h.z * (1.0 if i & 4 else -1.0)))
	quad(p[2], p[3], p[7], p[6], col, kind, Vector3.UP)
	if not skip_bottom:
		quad(p[0], p[1], p[5], p[4], sc, kind, Vector3.DOWN)
	quad(p[0], p[2], p[6], p[4], sc, kind, Vector3.LEFT)
	quad(p[1], p[3], p[7], p[5], sc, kind, Vector3.RIGHT)
	quad(p[0], p[1], p[3], p[2], sc, kind, Vector3.FORWARD)
	quad(p[4], p[5], p[7], p[6], sc, kind, Vector3.BACK)


## Rectangle sur un mur : origine o, axe horizontal r (unitaire), normale n ; u/v en mètres.
func wall_rect(o: Vector3, r: Vector3, n: Vector3, u0: float, v0: float, u1: float, v1: float, off: float, col: Color, kind: float = KIND_PLAIN) -> void:
	var base: Vector3 = o + n * off
	quad(base + r * u0 + Vector3.UP * v0, base + r * u1 + Vector3.UP * v0, base + r * u1 + Vector3.UP * v1, base + r * u0 + Vector3.UP * v1, col, kind, n)


func commit() -> ArrayMesh:
	return st.commit()


## Variation déterministe d'une couleur (luminosité ± amp) à partir d'un entier.
static func jitter(col: Color, key: int, amp: float) -> Color:
	var k: float = float(SimRng.hash2(key, key * 7 + 3, 911)) / 4294967295.0
	var f: float = 1.0 + (k * 2.0 - 1.0) * amp
	return Color(col.r * f, col.g * f, col.b * f, col.a)
