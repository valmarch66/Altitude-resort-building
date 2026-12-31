class_name PisteEdge
extends Node3D
## Bord des pistes : jalons numérotés, panneaux de départ, filets, bandeaux « Ralentir », plan des pistes, enneigeurs et leur
## panache, dameuses et motoneige. Lit les pistes ouvertes de SkiView. Signaux : assets/street/signaux.webp (tools/make_signs.py).
## Appels de dessin : jalons 1, signaux et filets 1, panaches 1, dameuses 1 par niveau de détail, un nom par panneau proche.

const STEP: float = 26.0
const CANON_STEP: float = 92.0
const NIGHT_IN: float = 0.62       ## les dameuses sortent à la nuit tombée

const SIGN_SHADER: String = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// UV2.x : 0 planche de signaux, 1 filet orange, 2 couleur unie (COLOR).
uniform float night = 0.0;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
varying float dist;
void vertex() { dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz); }
void fragment() {
	float a = 1.0;
	vec3 c = COLOR.rgb;
	if (UV2.x < 0.5) {
		vec4 t = texture(atlas, UV);
		c = t.rgb;
		a = t.a;
	} else if (UV2.x < 1.5) {
		// Mailles en losange qui se fondent en voile uni quand elles deviennent plus fines qu'un pixel.
		vec2 g = vec2(UV.x + UV.y, UV.x - UV.y) * 7.0;
		vec2 f = abs(fract(g) - 0.5) * 2.0;
		float fw = max(fwidth(g.x), fwidth(g.y));
		float line = max(smoothstep(0.72 - fw, 0.72 + fw, f.x), smoothstep(0.72 - fw, 0.72 + fw, f.y));
		a = mix(line, mod(floor(FRAGCOORD.x) + floor(FRAGCOORD.y), 2.0), smoothstep(0.35, 0.9, fw));
		float rim = max(smoothstep(0.045, 0.02, UV.y), smoothstep(1.155, 1.18, UV.y));
		a = max(a, rim);
		c = mix(c, c * 0.55, rim);
	}
	if (UV2.x > 2.5) { EMISSION = vec3(1.0, 0.93, 0.78) * mix(0.25, 5.0, night); c = vec3(0.8); }
	ALBEDO = c;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
}
"""
const PLUME_SHADER: String = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Neige de culture : bouffées lancées par la turbine, portées puis retombant. INSTANCE_CUSTOM : phase, force.
uniform vec3 tint = vec3(0.93, 0.95, 1.0);
varying float fade;
void vertex() {
	float id = UV2.x;
	float h = fract(sin(id * 57.3 + INSTANCE_CUSTOM.x * 31.0) * 4375.5);
	float t = fract(TIME * (0.20 + 0.05 * h) + id / 22.0 + INSTANCE_CUSTOM.x);
	vec3 p = vec3((h - 0.5) * 7.0 * t, 3.9 + t * 7.0 - t * t * 9.8, 0.9 + t * (13.0 + 5.0 * h));
	p.x += sin(TIME * 0.4 + INSTANCE_CUSTOM.x * 6.0) * 2.2 * t * t;
	vec4 v = MODELVIEW_MATRIX * vec4(p, 1.0);
	v.xy += VERTEX.xy * mix(0.7, 7.5, sqrt(t));
	VERTEX = v.xyz;
	fade = INSTANCE_CUSTOM.y * smoothstep(0.0, 0.05, t) * pow(1.0 - t, 1.3) * smoothstep(3.0, 12.0, -v.z);
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = dot(d, d);
	ALBEDO = tint;
	ALPHA = exp(-r * 3.2) * (1.0 - smoothstep(0.7, 1.0, r)) * fade * 0.34;
}
"""
const BEAM_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform float power = 0.0;
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz -= normalize(v.xyz) * (0.6 + length(v.xyz) * 0.006);
	VERTEX = v.xyz;
}
void fragment() {
	float z = UV.y;
	float w = mix(0.10, 0.50, z);
	float x = abs(UV.x - 0.5) / w;
	ALBEDO = vec3(1.0, 0.90, 0.70) * power;
	ALPHA = (1.0 - smoothstep(0.35, 1.0, x)) * smoothstep(0.0, 0.10, z) * pow(1.0 - z, 1.5) * 0.65;
}
"""

class Groomer:
	var run: int = 0
	var s: float = 0.0
	var dir: float = 1.0
	var lane: float = 0.0
	var home: Transform3D = Transform3D.IDENTITY   ## place de jour, au pied de la piste
	var at: Transform3D = Transform3D.IDENTITY

var ski: SkiView
var _signs: MeshInstance3D
var _poles: MultiMeshInstance3D
var _plume: MultiMeshInstance3D
var _beams: MultiMeshInstance3D
var _names: Node3D
var _rigs: Array[Groomer] = []
var _st: SurfaceTool
var _count: int = 0
var _summer: float = 0.0
var _plumes: Array[Transform3D] = []


func setup(v: SkiView) -> void:
	ski = v
	_signs = MeshInstance3D.new()
	_signs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var sm: ShaderMaterial = _mat(SIGN_SHADER)
	sm.set_shader_parameter("atlas", load("res://assets/street/signaux.webp") as Texture2D)
	_signs.material_override = sm
	add_child(_signs)
	_poles = SkiView.kit_mm("jalon_l", ski.view.kit_mat)
	_poles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_poles)
	_names = Node3D.new()
	add_child(_names)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 22:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(c)
			st.set_uv2(Vector2(float(i), 0.0))
			st.add_vertex(Vector3(c.x - 0.5, c.y - 0.5, 0.0))
	_plume = _mm(st.commit(), PLUME_SHADER)
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(16.0, 24.0)
	pm.center_offset = Vector3(0.0, 0.0, 14.0)
	_beams = _mm(pm, BEAM_SHADER)


static func _mat(code: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = code
	m.shader = sh
	return m


func _mm(mesh: Mesh, code: String) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat(code)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-900.0, -200.0, -1500.0), Vector3(1800.0, 1200.0, 2400.0))
	add_child(mi)
	return mi


# =============================================================================================
# Pose
# =============================================================================================

func build() -> void:
	for c: Node in _names.get_children():
		c.queue_free()
	_rigs.clear()
	_plumes.clear()
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_count = 0
	var poles: Array[Transform3D] = []
	var rows: PackedFloat32Array = PackedFloat32Array()
	var runs: Array[Dictionary] = ski.runs()
	for ri: int in runs.size():
		_run(ri, runs[ri], poles, rows)
	for lp: Dictionary in ski.loops():
		_board(lp)
	ski._fill_mm(_poles, poles, rows)
	_signs.mesh = _st.commit() if _count > 0 else null
	var mm: MultiMesh = _plume.multimesh
	mm.instance_count = _plumes.size()
	for i: int in _plumes.size():
		mm.set_instance_transform(i, _plumes[i])
	_season()


static func _dir(path: PackedVector2Array, i: int) -> Vector2:
	return (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()


func _p3(q: Vector2, h: float = 0.0) -> Vector3:
	return Vector3(q.x, ski.ground(q.x, q.y) + h, q.y)


func _run(ri: int, r: Dictionary, poles: Array[Transform3D], rows: PackedFloat32Array) -> void:
	var path: PackedVector2Array = r["path"]
	var halves: PackedFloat32Array = r["half"]
	var cum: PackedFloat32Array = r["cum"]
	var length: float = r["len"]
	var diff: int = r["diff"]
	var n: int = path.size()
	# Jalons : numéro décroissant vers l'arrivée, tête fluo à droite en descendant.
	var acc: float = STEP - 16.0
	var total: int = int(length / STEP)
	var k: int = 0
	for i: int in range(1, n - 1):
		if cum[i] > length - 14.0:
			break
		acc += cum[i] - cum[i - 1]
		if acc < STEP:
			continue
		acc -= STEP
		var d: Vector2 = _dir(path, i)
		var nrm: Vector2 = Vector2(-d.y, d.x)
		var num: int = clampi(total - k, 1, 32) - 1
		k += 1
		for s: float in [-1.0, 1.0]:
			var q: Vector2 = path[i] + nrm * s * (halves[i] + 0.7)
			if _blocked(q, ri):
				continue
			var at: Vector3 = _p3(q)
			var tilt: Basis = Basis(Vector3(d.x, 0.0, d.y), 0.05 * sin(q.x * 3.1 + q.y))
			poles.append(Transform3D(tilt, at))
			rows.append(KitLook.PISTE_ROW + diff if s < 0.0 else KitLook.PISTE_ROW + 4.0)
			var x: Vector3 = Vector3(nrm.x, 0.0, nrm.y)
			var u: Vector2 = Vector2(float(num % 16), float(diff * 2 + num / 16)) / 16.0
			_quad(at + Vector3.UP * 1.86 - Vector3(d.x, 0.0, d.y) * 0.06, x * 0.27, Vector3.UP * 0.27, u, u + Vector2.ONE / 16.0, 0.0)
	# Filets : bord extérieur des virages serrés sur les pistes rouges et noires.
	if diff >= 1:
		var i2: int = 4
		while i2 < n - 8:
			var turn: float = _dir(path, i2).angle_to(_dir(path, i2 + 4))
			if absf(turn) > (0.30 if diff > 1 else 0.42):
				var pts: PackedVector2Array = PackedVector2Array()
				for j: int in range(i2 - 2, mini(i2 + 7, n - 2)):
					var d2: Vector2 = _dir(path, j)
					pts.append(path[j] + Vector2(-d2.y, d2.x) * (-signf(turn)) * (halves[j] + 1.6))
				_net(pts, ri)
				i2 += 8
			i2 += 1
	# Enneigeurs : ventilés en bas et sur les grandes pistes, perches plus haut.
	var run: float = CANON_STEP * 0.55
	var flip: float = 1.0
	for ic: int in range(2, n - 3):
		run += cum[ic] - cum[ic - 1]
		if run < CANON_STEP:
			continue
		run = 0.0
		flip = -flip
		var dc: Vector2 = _dir(path, ic)
		var nc: Vector2 = Vector2(-dc.y, dc.x) * flip
		var qc: Vector2 = path[ic] + nc * (halves[ic] + 2.8)
		if _blocked(qc, ri):
			continue
		var aim: Vector2 = (-nc + dc * 0.7).normalized()
		var fan: bool = cum[ic] > length * 0.35 or diff == 0
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, atan2(aim.x, aim.y)), _p3(qc))
		ski._fix("canon" if fan else "lance", xf, 12.0, 4.0)
		if fan:
			_plumes.append(xf)
	_start(r)
	_finish(r, ri)
	if ri == ski.night_run():
		_floods(r)


## Vrai si l'endroit tombe sur une autre piste ou sous une gare : ni jalon ni canon au milieu des skieurs.
func _blocked(q: Vector2, ri: int, margin: float = 0.5) -> bool:
	var runs: Array[Dictionary] = ski.runs()
	for i: int in runs.size():
		if i == ri:
			continue
		var path: PackedVector2Array = runs[i]["path"]
		var halves: PackedFloat32Array = runs[i]["half"]
		for j: int in range(0, path.size(), 2):
			if path[j].distance_squared_to(q) < pow(halves[j] + margin, 2.0):
				return true
	for lp: Dictionary in ski.loops():
		for key: String in ["a", "b"]:
			if (lp[key] as Vector2).distance_squared_to(q) < 150.0:
				return true
	return false


## Piste éclairée : mâts à projecteurs tous les 44 m, en face des flaques de lumière dessinées par la matière de la piste.
func _floods(r: Dictionary) -> void:
	var path: PackedVector2Array = r["path"]
	var cum: PackedFloat32Array = r["cum"]
	var a: float = 22.0
	while a < float(r["len"]) - 6.0:
		var i: int = clampi(cum.bsearch(a), 1, path.size() - 2)
		var d: Vector2 = _dir(path, i)
		var n: Vector2 = Vector2(-d.y, d.x)
		var at: Vector3 = _p3(path[i] + n * (float(r["half"][i]) + 2.4))
		var x: Vector3 = Vector3(d.x, 0.0, d.y)
		var z: Vector3 = Vector3(n.x, 0.0, n.y)
		_box(at + Vector3.UP * 3.9, x * 0.075, Vector3.UP * 4.2, z * 0.075, Color(0.24, 0.26, 0.29))
		_box(at + Vector3.UP * 8.1, x * 0.75, Vector3.UP * 0.05, z * 0.05, Color(0.24, 0.26, 0.29))
		for s: float in [-0.5, 0.5]:
			_box(at + Vector3.UP * 8.0 + x * s - z * 0.16, x * 0.26, (Vector3.UP * 0.8 + z * 0.6) * 0.20, (Vector3.UP * 0.6 - z * 0.8) * -0.07, Color(0.10, 0.105, 0.12))
			_quad(at + Vector3.UP * 7.95 + x * s - z * 0.25, x * 0.22, (Vector3.UP * 0.8 + z * 0.6) * 0.17, Vector2.ZERO, Vector2.ONE, 3.0, -z)
		a += 44.0


## Portique de départ : deux mâts de bois, planche au nom de la piste, pastille de couleur, casquette de neige.
func _start(r: Dictionary) -> void:
	var path: PackedVector2Array = r["path"]
	var i: int = mini(4, path.size() - 1)
	var d: Vector2 = _dir(path, i)
	var side: Vector2 = Vector2(-d.y, d.x)
	var at: Vector3 = _p3(path[i] + side * (float(r["half"][i]) + 2.2))
	var f: Vector3 = Vector3(d.x, 0.0, d.y)
	var x: Vector3 = Vector3(side.x, 0.0, side.y)
	var wood: Color = Color(0.20, 0.115, 0.065)
	for s: float in [-1.0, 1.0]:
		_box(at + x * 1.55 * s + Vector3.UP * 1.6, x * 0.09, Vector3.UP * 1.9, f * 0.09, wood)
	_box(at + Vector3.UP * 2.75, x * 1.50, Vector3.UP * 0.56, f * 0.05, Color(0.045, 0.075, 0.14))
	_box(at + Vector3.UP * 3.42, x * 1.85, Vector3.UP * 0.10, f * 0.26, wood)
	_box(at + Vector3.UP * 3.58, x * 1.88, Vector3.UP * 0.08, f * 0.29, Color(0.93, 0.94, 0.97))
	var tint: Color = SkiView.TINTS[int(r["diff"])]
	for s2: float in [-1.0, 1.0]:
		_disc(at + x * -1.08 + Vector3.UP * 2.75 + f * 0.058 * s2, x * 0.33, Vector3.UP * 0.33, Color(0.96, 0.96, 0.94), f * s2)
		_disc(at + x * -1.08 + Vector3.UP * 2.75 + f * 0.064 * s2, x * 0.27, Vector3.UP * 0.27, tint, f * s2)
		var t: Label3D = Label3D.new()
		t.text = String(r["name"])
		t.font = load("res://ui/theme/fonts/Caladea-Bold.ttf") as Font
		t.font_size = 64
		t.pixel_size = minf(0.0052, 2.0 / maxf(1.0, float(t.text.length()) * 34.0))
		t.modulate = Color(0.95, 0.86, 0.66)
		t.outline_size = 0
		t.shaded = true
		t.double_sided = false
		t.visibility_range_end = 130.0
		_names.add_child(t)
		var fw: Vector3 = f * s2
		t.transform = Transform3D(Basis(Vector3.UP.cross(fw), Vector3.UP, fw), at + x * 0.32 + Vector3.UP * 2.75 + f * 0.07 * s2)


## Arrivée : deux filets en entonnoir et leurs bandeaux « Ralentir ».
func _finish(r: Dictionary, ri: int) -> void:
	var path: PackedVector2Array = r["path"]
	var halves: PackedFloat32Array = r["half"]
	var cum: PackedFloat32Array = r["cum"]
	var length: float = r["len"]
	var e: int = clampi(cum.bsearch(length - 8.0), 1, path.size() - 1)
	var d: Vector2 = _dir(path, e)
	var nrm: Vector2 = Vector2(-d.y, d.x)
	for s: float in [-1.0, 1.0]:
		var pts: PackedVector2Array = PackedVector2Array()
		for j: int in 6:
			var t: float = float(j) / 5.0
			pts.append(path[e] - d * lerpf(27.0, 2.0, t) + nrm * s * halves[e] * lerpf(1.10, 0.66, t * t))
		_net(pts, ri)
	for m: int in 2:                      # bandeaux tendus en chicane
		var c: Vector2 = path[e] - d * (17.0 - 9.0 * float(m)) + nrm * halves[e] * (0.52 if m == 0 else -0.46)
		var at: Vector3 = _p3(c)
		var x: Vector3 = Vector3(nrm.x, 0.0, nrm.y)
		var f: Vector3 = Vector3(d.x, 0.0, d.y)
		if _blocked(c, ri):
			continue
		for s2: float in [-1.0, 1.0]:
			_box(at + x * 2.55 * s2 + Vector3.UP * 0.75, x * 0.045, Vector3.UP * 0.95, f * 0.045, Color(0.95, 0.40, 0.06))
		for s3: float in [-1.0, 1.0]:
			_quad(at + Vector3.UP * 1.12 + f * 0.03 * s3, x * -2.5 * s3, Vector3.UP * 0.32, Vector2(0.0, 0.5), Vector2(1.0, 0.625), 0.0, f * s3)
	# Dameuse de la piste : garée près de l'arrivée le jour.
	if ri != ski.night_run() and _rigs.size() < 4 and (ri % 2 == 1 or ski.runs().size() == 1):
		var g: Groomer = Groomer.new()
		g.run = ri
		g.s = length * 0.9
		g.dir = -1.0
		var i: int = clampi(cum.bsearch(length - 46.0), 1, path.size() - 1)
		var dp: Vector2 = _dir(path, i)
		var q: Vector2 = path[i] + Vector2(-dp.y, dp.x) * (halves[i] + 6.5)
		if _blocked(q, ri):
			q = path[i] - Vector2(-dp.y, dp.x) * (halves[i] + 6.5)
		g.home = _pose(q, dp.rotated(0.35))
		g.at = g.home
		_rigs.append(g)
		var mq: Vector2 = q + dp * 9.0
		ski._fix("motoneige", _pose(mq, dp.rotated(-0.5)), 12.0, 3.0)


## Plan des pistes sous un petit toit, à l'entrée de la file.
func _board(lp: Dictionary) -> void:
	var dir: Vector3 = lp["dir"]
	var side: Vector3 = lp["side"]
	var sz: float = lp["size"]
	var c: Vector3 = (lp["ga"] as Vector3) - dir * 14.5 * sz + side * (float(lp["gauge"]) + 4.6)
	var at: Vector3 = _p3(Vector2(c.x, c.z))
	var x: Vector3 = side
	var wood: Color = Color(0.20, 0.115, 0.065)
	for s: float in [-1.0, 1.0]:
		_box(at + x * 1.55 * s + Vector3.UP * 1.35, x * 0.09, Vector3.UP * 1.65, dir * 0.09, wood)
	_box(at + Vector3.UP * 1.95, x * 1.50, Vector3.UP * 1.06, dir * 0.05, wood)
	_box(at + Vector3.UP * 3.10, x * 1.95, Vector3.UP * 0.09, dir * 0.42, wood)
	_box(at + Vector3.UP * 3.25, x * 1.98, Vector3.UP * 0.09, dir * 0.45, Color(0.93, 0.94, 0.97))
	_quad(at + Vector3.UP * 1.95 - dir * 0.06, -x * 1.32, Vector3.UP * 0.98, Vector2(0.0, 0.625), Vector2(0.5, 1.0), 0.0, -dir)


# --- Primitives ------------------------------------------------------------------------------

func _v(p: Vector3, n: Vector3, uv: Vector2, kind: float, col: Color) -> void:
	_st.set_normal(n)
	_st.set_uv(uv)
	_st.set_uv2(Vector2(kind, 0.0))
	_st.set_color(col)
	_st.add_vertex(p)


func _quad(c: Vector3, x: Vector3, y: Vector3, uv0: Vector2, uv1: Vector2, kind: float, n: Vector3 = Vector3.ZERO, col: Color = Color.WHITE) -> void:
	var nn: Vector3 = n if n != Vector3.ZERO else (Vector3.UP * 0.6 + x.cross(y).normalized() * 0.4).normalized()
	var p: Array[Vector3] = [c - x - y, c + x - y, c + x + y, c - x + y]
	var u: Array[Vector2] = [Vector2(uv0.x, uv1.y), uv1, Vector2(uv1.x, uv0.y), uv0]
	for i: int in [0, 1, 2, 0, 2, 3]:
		_v(p[i], nn, u[i], kind, col)
	_count += 2


func _box(c: Vector3, x: Vector3, y: Vector3, z: Vector3, col: Color) -> void:
	for e: Array in [[x, y, z], [y, x, z], [x, z, y]]:
		for s: float in [-1.0, 1.0]:
			_quad(c + (e[2] as Vector3) * s, e[0] as Vector3, e[1] as Vector3, Vector2.ZERO, Vector2.ONE, 2.0, (e[2] as Vector3).normalized() * s, col)


func _disc(c: Vector3, x: Vector3, y: Vector3, col: Color, n: Vector3) -> void:
	for i: int in 16:
		var a: float = TAU * float(i) / 16.0
		var b: float = TAU * float(i + 1) / 16.0
		_v(c, n, Vector2.ZERO, 2.0, col)
		_v(c + x * cos(a) + y * sin(a), n, Vector2.ZERO, 2.0, col)
		_v(c + x * cos(b) + y * sin(b), n, Vector2.ZERO, 2.0, col)
		_count += 1


## Filet de sécurité : piquets fins et maille orange tendue, légèrement creusée entre deux piquets.
func _net(pts: PackedVector2Array, ri: int) -> void:
	var col: Color = Color(0.98, 0.30, 0.04)
	var u: float = 0.0
	for i: int in pts.size():
		var a: Vector3 = _p3(pts[i])
		if not _blocked(pts[i], ri, 5.0):
			_box(a + Vector3.UP * 0.70, Vector3.RIGHT * 0.028, Vector3.UP * 0.86, Vector3.BACK * 0.028, Color(0.98, 0.45, 0.06))
		if i == 0 or _blocked(pts[i], ri, 5.0) or _blocked(pts[i - 1], ri, 5.0):
			continue
		var b: Vector3 = _p3(pts[i - 1])
		var ln: float = a.distance_to(b)
		var n: Vector3 = Vector3.UP.cross(a - b).normalized()
		var prev: Vector3 = b
		for s: int in 4:
			var t: float = float(s + 1) / 4.0
			var c: Vector3 = b.lerp(a, t) - Vector3.UP * 0.10 * sin(PI * t)
			var du: float = ln / 4.0
			for e: Array in [[prev, 0.0, 0.0], [c, du, 0.0], [c, du, 1.0], [prev, 0.0, 0.0], [c, du, 1.0], [prev, 0.0, 1.0]]:
				_v((e[0] as Vector3) + Vector3.UP * (0.10 + 1.2 * float(e[2])), n, Vector2(u + float(e[1]), 1.2 * float(e[2])), 1.0, col)
			_count += 2
			u += du
			prev = c


func _pose(q: Vector2, d: Vector2) -> Transform3D:
	var a: Vector3 = _p3(q + d * 2.2)
	var b: Vector3 = _p3(q - d * 2.2)
	var r: Vector2 = Vector2(d.y, -d.x)
	var f: Vector3 = (a - b).normalized()
	var x: Vector3 = (_p3(q + r * 1.6) - _p3(q - r * 1.6)).normalized()
	var up: Vector3 = f.cross(x).normalized()
	return Transform3D(Basis(up.cross(f).normalized(), up, f), _p3(q, 0.10))


# =============================================================================================
# Une image
# =============================================================================================

func set_summer(v: float) -> void:
	_summer = v
	_signs.visible = v < 0.5
	_poles.visible = v < 0.5
	_names.visible = v < 0.5
	_season()


## La neige de culture se fabrique en début d'hiver ; ensuite, un panache sur trois suffit à entretenir.
func _season() -> void:
	var month: int = ski.view.game.month_index() if ski.view != null and ski.view.game != null else 0
	var early: bool = month in [10, 11, 0]
	_plume.visible = _summer < 0.5 and not _plumes.is_empty()
	for i: int in _plume.multimesh.instance_count:
		_plume.multimesh.set_instance_custom_data(i, Color(fposmod(float(i) * 0.377, 1.0), 1.0 if (early and i % 2 == 0) or i % 4 == 0 else 0.0, 0.0, 0.0))


func step(delta: float, eye: Vector3) -> void:
	var night: float = ski.view.cycle.night if ski.view.cycle != null else 0.0
	var work: bool = night > NIGHT_IN and _summer < 0.5
	(_plume.material_override as ShaderMaterial).set_shader_parameter("tint", Color(0.93, 0.95, 1.0).lerp(Color(0.30, 0.36, 0.50), night))
	(_signs.material_override as ShaderMaterial).set_shader_parameter("night", night)
	ski.piste_mat.set_shader_parameter("flood", smoothstep(0.35, 0.85, night) if _summer < 0.5 else 0.0)
	var lists: Dictionary = {}
	var beams: Array[Transform3D] = []
	var runs: Array[Dictionary] = ski.runs()
	for g: Groomer in _rigs:
		if work and g.run < runs.size() and not (g.run == ski.night_run()):
			_drive(g, runs[g.run], delta)
			beams.append(g.at)
		else:
			g.at = g.home
			g.s = float(runs[g.run]["len"]) * 0.9 if g.run < runs.size() else 0.0
			g.dir = -1.0
		var far: float = eye.distance_to(g.at.origin)
		var model: String = "dameuse" + ("" if far < 45.0 else ("_l" if far < 170.0 else "_x"))
		if not lists.has(model):
			lists[model] = [[] as Array[Transform3D], PackedFloat32Array()]
		(lists[model][0] as Array[Transform3D]).append(g.at)
		var rows: PackedFloat32Array = lists[model][1]
		rows.append(12.0)
		lists[model][1] = rows
	for m: String in ["dameuse", "dameuse_l", "dameuse_x"]:
		if lists.has(m) or ski._kit.has(m):
			var e: Array = lists.get(m, [[] as Array[Transform3D], PackedFloat32Array()])
			ski._fill_mm(ski._pool(m, true), e[0] as Array[Transform3D], e[1] as PackedFloat32Array)
	var mm: MultiMesh = _beams.multimesh
	if mm.instance_count < beams.size():
		mm.instance_count = beams.size()
	mm.visible_instance_count = beams.size()
	for i: int in beams.size():
		mm.set_instance_transform(i, beams[i])
	(_beams.material_override as ShaderMaterial).set_shader_parameter("power", smoothstep(NIGHT_IN, 1.0, night) * 0.9)


## Va-et-vient sur la piste, une bande de plus à chaque passage ; demi-tour large en haut et en bas.
func _drive(g: Groomer, r: Dictionary, delta: float) -> void:
	var length: float = r["len"]
	g.s += g.dir * 4.6 * delta
	if g.s < 34.0 or g.s > length - 12.0:
		g.s = clampf(g.s, 34.0, length - 12.0)
		g.dir = -g.dir
		g.lane = fposmod(g.lane + 1.0, 5.0)
	var cum: PackedFloat32Array = r["cum"]
	var path: PackedVector2Array = r["path"]
	var j: int = clampi(cum.bsearch(g.s) - 1, 0, path.size() - 2)
	var t: float = clampf((g.s - cum[j]) / maxf(cum[j + 1] - cum[j], 0.001), 0.0, 1.0)
	var d: Vector2 = _dir(path, j).lerp(_dir(path, j + 1), t).normalized()
	var lat: float = (g.lane - 2.0) * 0.36 * lerpf(r["half"][j], r["half"][j + 1], t)
	var want: Transform3D = _pose(path[j].lerp(path[j + 1], t) + Vector2(-d.y, d.x) * lat, d * g.dir)
	var k: float = 1.0 - exp(-delta * 1.6)
	if g.at.origin.distance_to(want.origin) > 40.0:
		g.at = want
	else:
		g.at = Transform3D(g.at.basis.orthonormalized().slerp(want.basis.orthonormalized(), k), g.at.origin.lerp(want.origin, k * 1.6))
