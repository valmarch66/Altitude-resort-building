class_name RoadView
extends Node3D
## Rendu du réseau routier du village (RoadNetwork) : asphalte, marquage, bas-côtés enneigés, rond-point
## (îlot central enneigé et sapin), place du front de neige pavée, lampadaires, panneau d'entrée.
## Tout le décor routier tient dans un seul maillage (1 appel de dessin, sans ombre portée) ; le texte
## du panneau est un Label3D (1 appel).
##
## Utilisation : var rv := RoadView.new(); add_child(rv); rv.build(heightfield, village.roads)
##               atmosphere.window_glow_changed.connect(rv.set_window_glow)

const ASPHALT: Color = Color(0.27, 0.28, 0.31)
const ASPHALT_RING: Color = Color(0.29, 0.30, 0.33)
const PAVING: Color = Color(0.66, 0.61, 0.56)
const PAVING_LINE: Color = Color(0.55, 0.50, 0.46)
const MARK: Color = Color(0.93, 0.93, 0.90)
const BANK: Color = Color(0.95, 0.96, 0.98)
const CURB: Color = Color(0.70, 0.70, 0.72)
const DARK: Color = Color(0.16, 0.15, 0.15)
const DAY_GLOW: float = 0.3
const NIGHT_GLOW: float = 2.8
const LIFT: Dictionary = {RoadNetwork.KIND_ACCESS: 0.14, RoadNetwork.KIND_MAIN: 0.15, RoadNetwork.KIND_STREET: 0.13,
		RoadNetwork.KIND_RING: 0.17, RoadNetwork.KIND_SQUARE: 0.12}

const SHADER_CODE: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float glow = 0.3;
uniform vec3 glow_color : source_color = vec3(1.0, 0.68, 0.36);
varying float kind;

void vertex() {
	kind = UV.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = kind < 0.5 ? 0.82 : 0.95;
	SPECULAR = 0.25;
	if (kind > 2.5 && kind < 3.5) {
		ALBEDO = COLOR.rgb * 0.6;
		ROUGHNESS = 0.3;
		EMISSION = glow_color * glow * 2.0;
	}
}
"""

var triangle_count: int = 0
var _hf: Heightfield
var _net: RoadNetwork
var _material: ShaderMaterial
var _mi: MeshInstance3D
var _label: Label3D


func build(hf: Heightfield, net: RoadNetwork) -> void:
	_hf = hf
	_net = net
	var k: MeshKit = MeshKit.new()
	for r: Dictionary in net.roads:
		var kind: String = str(r["kind"])
		match kind:
			RoadNetwork.KIND_RING:
				_ring(k, r)
			RoadNetwork.KIND_SQUARE:
				_square(k, r)
			_:
				_road(k, r)
	for p: Vector2 in net.lamps:
		_lamp(k, _ground(p, 0.0), net.ring_center)
	_sign(k)
	triangle_count = k.tri_count
	var mesh: ArrayMesh = k.commit()
	_material = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = SHADER_CODE
	_material.shader = sh
	_material.set_shader_parameter("glow", DAY_GLOW)
	mesh.surface_set_material(0, _material)
	_mi = MeshInstance3D.new()
	_mi.name = "Roads"
	_mi.mesh = mesh
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	_make_label()


func set_window_glow(t: float) -> void:
	if _material != null:
		_material.set_shader_parameter("glow", lerpf(DAY_GLOW, NIGHT_GLOW, clampf(t, 0.0, 1.0)))


func _ground(p: Vector2, lift: float) -> Vector3:
	return Vector3(p.x, VillageView.ground_height(_hf, p.x, p.y) + lift, p.y)


## Vrai si p est sur la chaussée d'une AUTRE route que `self_r` (carrefour : pas de talus ni de marquage).
func _on_other_road(p: Vector2, self_r: Dictionary, margin: float) -> bool:
	for r: Dictionary in _net.roads:
		if r == self_r:
			continue
		var pts: PackedVector2Array = r["points"]
		var hw: float = float(r["width"]) * 0.5 + margin
		for i: int in pts.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1]).distance_to(p) < hw:
				return true
	return false


## Ruban de chaussée le long de la polyligne (tronçons de ~6 m qui suivent le sol).
func _road(k: MeshKit, r: Dictionary) -> void:
	var pts: PackedVector2Array = r["points"]
	var w: float = float(r["width"])
	var kind: String = str(r["kind"])
	var lift: float = float(LIFT.get(kind, 0.13))
	var dashed: bool = kind != RoadNetwork.KIND_STREET
	for i: int in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		var d: Vector2 = (b - a) / maxf(seg, 0.001)
		var n: Vector2 = RoadNetwork.right_of(d)
		# Raccord des virages : on prolonge un peu chaque tronçon (sauf aux extrémités).
		var ext0: float = 0.0 if i == 0 else w * 0.5
		var ext1: float = 0.0 if i == pts.size() - 2 else w * 0.5
		var steps: int = maxi(1, int(ceil((seg + ext0 + ext1) / 6.0)))
		for j: int in steps:
			var t0: float = -ext0 + (seg + ext0 + ext1) * float(j) / steps
			var t1: float = -ext0 + (seg + ext0 + ext1) * float(j + 1) / steps
			var p0: Vector2 = a + d * t0
			var p1: Vector2 = a + d * t1
			_strip(k, p0, p1, n, -w * 0.5, w * 0.5, lift, ASPHALT, MeshKit.KIND_PLAIN)
			var mid: Vector2 = (p0 + p1) * 0.5
			# Bordures et talus de neige (pas sur les carrefours).
			for side: float in [-1.0, 1.0]:
				var edge: Vector2 = mid + n * side * (w * 0.5 + 0.9)
				if _on_other_road(edge, r, 0.8) or edge.distance_to(_net.ring_center) < _net.ring_radius + 5.5:
					continue
				var lo: float = w * 0.5 if side > 0.0 else -w * 0.5 - 0.25
				_strip(k, p0, p1, n, lo, lo + 0.25, lift + 0.08, CURB, MeshKit.KIND_PLAIN)
				var b0: float = w * 0.5 + 0.25 if side > 0.0 else -w * 0.5 - 1.6
				_bank(k, p0, p1, n, b0, b0 + 1.35, lift, side)
		# Marquage axial : tirets de 3 m tous les 9 m.
		if dashed:
			var s: float = 2.0
			while s < seg - 1.0:
				var q0: Vector2 = a + d * s
				var q1: Vector2 = a + d * minf(s + 3.0, seg)
				if not _on_other_road((q0 + q1) * 0.5, r, 1.0) and q0.distance_to(_net.ring_center) > _net.ring_radius + 4.0:
					_strip(k, q0, q1, n, -0.09, 0.09, lift + 0.02, MARK, MeshKit.KIND_PLAIN)
				s += 9.0


## Bande plate entre les décalages latéraux u0 et u1 (m), de p0 à p1, à `lift` au-dessus du sol.
func _strip(k: MeshKit, p0: Vector2, p1: Vector2, n: Vector2, u0: float, u1: float, lift: float, col: Color, kind: float) -> void:
	var a0: Vector3 = _ground(p0 + n * u0, lift)
	var a1: Vector3 = _ground(p0 + n * u1, lift)
	var b0: Vector3 = _ground(p1 + n * u0, lift)
	var b1: Vector3 = _ground(p1 + n * u1, lift)
	k.quad(a0, b0, b1, a1, col, kind, Vector3.UP)


## Talus de neige arrondi (profil en toit bas) entre u0 et u1.
func _bank(k: MeshKit, p0: Vector2, p1: Vector2, n: Vector2, u0: float, u1: float, lift: float, side: float) -> void:
	var um: float = (u0 + u1) * 0.5 + 0.1 * side
	var h: float = 0.42
	var a0: Vector3 = _ground(p0 + n * u0, lift)
	var am: Vector3 = _ground(p0 + n * um, lift + h)
	var a1: Vector3 = _ground(p0 + n * u1, lift - 0.1)
	var b0: Vector3 = _ground(p1 + n * u0, lift)
	var bm: Vector3 = _ground(p1 + n * um, lift + h)
	var b1: Vector3 = _ground(p1 + n * u1, lift - 0.1)
	k.quad(a0, b0, bm, am, BANK * 0.97, MeshKit.KIND_SNOW, Vector3.UP)
	k.quad(am, bm, b1, a1, BANK, MeshKit.KIND_SNOW, Vector3.UP)


func _ring(k: MeshKit, r: Dictionary) -> void:
	var c: Vector2 = _net.ring_center
	var rr: float = _net.ring_radius
	var w: float = float(r["width"])
	var lift: float = float(LIFT[RoadNetwork.KIND_RING])
	var seg: int = 32
	var r_in: float = rr - w * 0.5
	var r_out: float = rr + w * 0.5
	for i: int in seg:
		var a0: float = TAU * float(i) / seg
		var a1: float = TAU * float(i + 1) / seg
		var u0: Vector2 = Vector2(cos(a0), sin(a0))
		var u1: Vector2 = Vector2(cos(a1), sin(a1))
		# Anneau d'asphalte (débordant un peu pour couvrir les raccords).
		k.quad(_ground(c + u0 * r_in, lift), _ground(c + u0 * (r_out + 1.0), lift), _ground(c + u1 * (r_out + 1.0), lift),
				_ground(c + u1 * r_in, lift), ASPHALT_RING, MeshKit.KIND_PLAIN, Vector3.UP)
		# Bordure franchissable et îlot central enneigé (dôme bas).
		k.quad(_ground(c + u0 * (r_in - 0.6), lift + 0.12), _ground(c + u0 * r_in, lift + 0.02),
				_ground(c + u1 * r_in, lift + 0.02), _ground(c + u1 * (r_in - 0.6), lift + 0.12), CURB, MeshKit.KIND_PLAIN, Vector3.UP)
		k.tri(_ground(c, lift + 1.1), _ground(c + u0 * (r_in - 0.6), lift + 0.14), _ground(c + u1 * (r_in - 0.6), lift + 0.14),
				BANK, MeshKit.KIND_SNOW, Vector3.UP)
		# Talus extérieur, sauf devant les routes qui arrivent.
		var mid: Vector2 = c + (u0 + u1).normalized() * (r_out + 2.0)
		if not _on_other_road(mid, r, 1.2):
			var o0: Vector2 = c + u0 * (r_out + 1.0)
			var o1: Vector2 = c + u1 * (r_out + 1.0)
			var o2: Vector2 = c + u1 * (r_out + 2.6)
			var o3: Vector2 = c + u0 * (r_out + 2.6)
			k.quad(_ground(o0, lift), _ground(o1, lift), _ground(o2, lift + 0.4), _ground(o3, lift + 0.4), BANK, MeshKit.KIND_SNOW, Vector3.UP)
	# Sapin décoré au centre de l'îlot.
	var base: Vector3 = _ground(c, lift + 0.9)
	k.box(base + Vector3(0, 0.6, 0), Vector3(0.25, 0.6, 0.25), Color(0.36, 0.24, 0.16))
	for t: int in 3:
		var y0: float = 1.0 + 1.6 * t
		var rad: float = 2.4 - 0.65 * t
		_cone(k, base + Vector3(0, y0, 0), rad, 2.4, Color(0.17, 0.34, 0.25).lerp(Color(0.22, 0.42, 0.30), t * 0.3))
	for i: int in 8:
		var a: float = TAU * i / 8.0 + 0.3
		var h: float = 1.4 + 1.6 * float(i % 3)
		var rad2: float = 2.1 - 0.5 * float(i % 3)
		BuildingKit.bulb(k, base + Vector3(cos(a) * rad2, h, sin(a) * rad2), 0.16, Color(1.0, 0.78, 0.4), MeshKit.KIND_GLOW)
	BuildingKit.bulb(k, base + Vector3(0, 6.3, 0), 0.3, Color(1.0, 0.85, 0.45), MeshKit.KIND_GLOW)


func _cone(k: MeshKit, at: Vector3, r: float, h: float, col: Color) -> void:
	var n: int = 7
	for i: int in n:
		var a0: float = TAU * i / n
		var a1: float = TAU * (i + 1) / n
		var p0: Vector3 = at + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1: Vector3 = at + Vector3(cos(a1) * r, 0, sin(a1) * r)
		k.tri(at + Vector3(0, h, 0), p0, p1, col, MeshKit.KIND_PLAIN, (p0 + p1) * 0.5 - at + Vector3(0, r * 0.5, 0))
		k.tri(at + Vector3(0, h * 0.35, 0), p1, p0, BANK, MeshKit.KIND_SNOW, Vector3.UP)


## Place pavée : dalles, liseré, bancs et deux sapins décorés aux angles.
func _square(k: MeshKit, r: Dictionary) -> void:
	var pts: PackedVector2Array = r["points"]
	var w: float = float(r["width"])
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[pts.size() - 1]
	var d: Vector2 = (b - a).normalized()
	var n: Vector2 = RoadNetwork.right_of(d)
	var lift: float = float(LIFT[RoadNetwork.KIND_SQUARE])
	var a2: Vector2 = a - d * 3.0
	var b2: Vector2 = b + d * 3.0
	var len: float = a2.distance_to(b2)
	var steps: int = int(ceil(len / 6.0))
	for j: int in steps:
		var p0: Vector2 = a2 + d * len * float(j) / steps
		var p1: Vector2 = a2 + d * len * float(j + 1) / steps
		_strip(k, p0, p1, n, -w * 0.5, w * 0.5, lift, PAVING, MeshKit.KIND_PLAIN)
		_strip(k, p0, p1, n, -w * 0.5, -w * 0.5 + 0.4, lift + 0.03, PAVING_LINE, MeshKit.KIND_PLAIN)
		_strip(k, p0, p1, n, w * 0.5 - 0.4, w * 0.5, lift + 0.03, PAVING_LINE, MeshKit.KIND_PLAIN)
	# Lignes de dalles (motif en long).
	for u: float in [-3.5, 0.0, 3.5]:
		_strip(k, a2, b2, n, u - 0.06, u + 0.06, lift + 0.02, PAVING_LINE, MeshKit.KIND_PLAIN)
	for p: Vector2 in [a2 + n * (w * 0.5 - 1.5), b2 + n * (w * 0.5 - 1.5)]:
		_lamp(k, _ground(p, lift), _net.ring_center)


## Lampadaire de rue : poteau, crosse vers la chaussée, lanterne chaude, chapeau de neige.
func _lamp(k: MeshKit, at: Vector3, _toward: Vector2) -> void:
	var p2: Vector2 = Vector2(at.x, at.z)
	var near: Array = _net.nearest_on_road(p2)
	var to_road: Vector2 = ((near[0] as Vector2) - p2)
	var dir: Vector3 = Vector3(to_road.x, 0, to_road.y).normalized() if to_road.length() > 0.1 else Vector3.FORWARD
	# Lampadaire de fonte (étape 9) : socle mouluré, fût avec bagues, crosse, lanterne à chapeau pyramidal.
	k.box(at + Vector3(0, 0.25, 0), Vector3(0.26, 0.25, 0.26), DARK)
	k.box(at + Vector3(0, 0.62, 0), Vector3(0.18, 0.12, 0.18), DARK)
	k.box(at + Vector3(0, 2.7, 0), Vector3(0.07, 2.0, 0.07), DARK)
	for y: float in [1.3, 3.9]:
		k.box(at + Vector3(0, y, 0), Vector3(0.12, 0.05, 0.12), DARK)
	var top: Vector3 = at + Vector3(0, 4.7, 0)
	var head: Vector3 = top + dir * 1.0 - Vector3(0, 0.15, 0)
	k.box((top + head) * 0.5 + Vector3(0, 0.1, 0), Vector3(absf(dir.x) * 0.5 + 0.04, 0.04, absf(dir.z) * 0.5 + 0.04), DARK)
	k.box(top + dir * 0.35 - Vector3(0, 0.2, 0), Vector3(0.03, 0.25, 0.03), DARK)
	k.box(head + Vector3(0, -0.35, 0), Vector3(0.2, 0.3, 0.2), Chalet.GLASS, MeshKit.KIND_GLOW)
	k.box(head + Vector3(0, -0.68, 0), Vector3(0.24, 0.04, 0.24), DARK)
	# Chapeau pyramidal enneigé et fleuron.
	var c: Vector3 = head + Vector3(0, -0.05, 0)
	var r: float = 0.32
	var apex: Vector3 = c + Vector3(0, 0.32, 0)
	var cs: Array[Vector3] = [c + Vector3(-r, 0, -r), c + Vector3(r, 0, -r), c + Vector3(r, 0, r), c + Vector3(-r, 0, r)]
	for i: int in 4:
		var e0: Vector3 = cs[i]
		var e1: Vector3 = cs[(i + 1) % 4]
		var o: Vector3 = ((e0 + e1) * 0.5 - c).normalized() + Vector3(0, 0.8, 0)
		k.tri(e0, e1, apex, DARK, MeshKit.KIND_PLAIN, o)
		k.tri(e0.lerp(apex, 0.45) + Vector3(0, 0.03, 0), e1.lerp(apex, 0.45) + Vector3(0, 0.03, 0), apex + Vector3(0, 0.04, 0), BANK, MeshKit.KIND_SNOW, o)
	k.box(apex + Vector3(0, 0.1, 0), Vector3(0.03, 0.1, 0.03), DARK)


## Panneau d'entrée : deux poteaux de bois, grand panneau, toit enneigé (le texte est un Label3D).
func _sign(k: MeshKit) -> void:
	var at: Vector3 = _ground(_net.sign_pos, 0.0)
	var f: Vector2 = _net.sign_facing
	var yaw: float = atan2(f.x, f.y)
	var saved: Transform3D = k.xform
	k.xform = saved * Transform3D(Basis(Vector3.UP, yaw), at)
	var wood: Color = Color(0.42, 0.27, 0.16)
	for x: float in [-3.4, 3.4]:
		k.box(Vector3(x, 2.4, 0), Vector3(0.18, 2.4, 0.18), wood)
	k.box(Vector3(0, 3.5, 0), Vector3(4.1, 1.55, 0.14), Color(0.13, 0.27, 0.22), MeshKit.KIND_PLAIN, true, wood)
	k.box(Vector3(0, 3.5, 0.15), Vector3(3.85, 1.32, 0.02), Color(0.16, 0.33, 0.27))
	# Bande rouge et liseré crème (couleurs du jeu).
	k.box(Vector3(0, 2.25, 0.17), Vector3(3.85, 0.08, 0.02), BuildingKit.RED)
	BuildingKit.roof(k, 8.8, 0.9, 5.15, 0.35)
	k.box(Vector3(0, 0.25, 0), Vector3(4.6, 0.25, 0.9), BANK, MeshKit.KIND_SNOW)
	k.xform = saved


func _make_label() -> void:
	_label = Label3D.new()
	_label.name = "EntrySign"
	_label.text = RoadNetwork.SIGN_TEXT
	_label.font_size = 96
	_label.pixel_size = 0.012
	_label.outline_size = 0
	_label.modulate = Color(0.97, 0.95, 0.90)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.line_spacing = -18.0
	_label.double_sided = false
	_label.shaded = false
	var at: Vector3 = _ground(_net.sign_pos, 0.0)
	var f: Vector2 = _net.sign_facing
	var yaw: float = atan2(f.x, f.y)
	_label.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 3.62, 0) + Vector3(f.x, 0, f.y) * 0.2)
	add_child(_label)
