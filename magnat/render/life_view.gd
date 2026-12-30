class_name LifeView
extends Node3D
## La vie du village à l'écran (sim/life.gd) : marché, scène, écran, course, flambeaux et feu d'artifice, avec leur public.
## Tout se monte sur une parcelle libre près de la place, ou sur la piste pour les courses. Lit la simulation, ne l'écrit jamais.

const WOOD: Color = Color("7a5233")
const DARK: Color = Color("3c2a20")
const RED: Color = Color("a02c28")
const BLUE: Color = Color("27508f")
const CREAM: Color = Color("efe6d6")
const GOLD: Color = Color("ffcf7a")
const NIGHTLY: Array[String] = ["bal", "noel", "flambeaux", "feu", "concert", "cinema", "festival"]   ## plus beaux le soir
const FIRE: Array[String] = ["feu", "festival", "r_monde", "r_nation"]

const FIRE_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
uniform float power = 0.0;
varying vec3 col;
varying float a;
void vertex() {
	float cyc = TIME / 6.5 + INSTANCE_CUSTOM.x;
	float id = floor(cyc);
	float t = fract(cyc) * 6.5;
	vec3 o = MODEL_MATRIX[3].xyz;
	float r1 = fract(sin(id * 12.9 + INSTANCE_CUSTOM.x * 78.2) * 43758.5);
	float r2 = fract(r1 * 91.7);
	float high = 40.0 + 26.0 * r1;
	vec3 at = o + vec3((r1 - 0.5) * 90.0, 0.0, (r2 - 0.5) * 30.0);
	vec3 dir = MODEL_MATRIX[0].xyz;
	float up = clamp(t / 1.5, 0.0, 1.0);
	float u = max(0.0, t - 1.5);
	float reach = (24.0 + 15.0 * r2) * (1.0 - exp(-2.6 * u)) * INSTANCE_CUSTOM.y;
	vec3 p = at + vec3(0.0, high * (1.0 - pow(1.0 - up, 2.0)), 0.0) + dir * reach - vec3(0.0, 1.5 * u * u, 0.0);
	float s = t < 1.5 ? 0.5 * step(0.93, INSTANCE_CUSTOM.z) : 1.25 * (1.0 - 0.7 * smoothstep(1.0, 2.8, u));
	vec3 v = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	v.xy += VERTEX.xy * (s + 0.0030 * length(v) * step(0.01, s));
	VERTEX = v;
	NORMAL = vec3(0.0, 0.0, 1.0);
	vec3 c1 = r1 < 0.25 ? vec3(1.0, 0.50, 0.08) : r1 < 0.5 ? vec3(1.0, 0.10, 0.10) : r1 < 0.75 ? vec3(0.85, 0.20, 1.0) : vec3(0.15, 0.95, 0.30);
	col = mix(c1, vec3(1.0, 0.9, 0.7), exp(-5.0 * u) * 0.7);
	a = (1.0 - smoothstep(1.0, 2.7, u)) * (0.6 + 0.4 * sin(TIME * 30.0 + INSTANCE_CUSTOM.z * 50.0));
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	// Mélange opaque : la couleur reste franche sur le ciel et la neige bleutés de la nuit.
	ALBEDO = col * 1.15 + 0.35 * smoothstep(0.2, 0.0, d);
	ALPHA = clamp(exp(-d * d * 3.0) * 1.5, 0.0, 1.0) * smoothstep(1.0, 0.7, d) * a * power;
}
"""

const TORCH_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
uniform float power = 1.0;
void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v += normalize(-v) * 1.0;
	VERTEX = v + vec3(VERTEX.xy * (2.6 + 0.4 * sin(TIME * 9.0 + MODEL_MATRIX[3].x * 3.0) + 0.004 * length(v)), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = (vec3(1.0, 0.46, 0.14) * exp(-d * d * 6.0) + vec3(1.0, 0.85, 0.6) * smoothstep(0.22, 0.0, d)) * smoothstep(1.0, 0.75, d) * power;
}
"""

var spot: Vector3 = Vector3.ZERO      ## centre de la fête
var shown: String = ""                ## événement monté
var posts: Array[Transform3D] = []    ## foyers de lumière au sol (render/near_light.gd)
var _crowd: Node3D
var _fire: MultiMeshInstance3D
var _torches: MultiMeshInstance3D
var _trail: PackedVector3Array = PackedVector3Array()
var _k: MeshKit
var _idle: Array[Array] = []


static func state_key(g: Game) -> String:
	if g.city == null:
		return ""
	var e: Dictionary = g.life.running(g)
	return "%s|%d|%d|%d" % [String(e["id"]), int(e["start"]), g.place, g.buildings.size()] if not e.is_empty() else ""


## Parcelle libre la plus proche de la place (ou de la chapelle).
static func free_spot(g: Game, taken: Callable) -> Vector3:
	var c: City = g.city
	var home: Vector2 = City.center(City.parcel_at(20.0, -60.0))
	for p: int in City.parcel_count():
		if c.feature[p] == City.F_PLACE:
			home = City.center(p)
	var best: float = INF
	var at: Vector2 = home + Vector2(0.0, 40.0)
	for p2: int in City.parcel_count():
		if c.feature[p2] != 0:
			continue
		var q: Vector2 = City.center(p2)
		var d: float = q.distance_to(home) + (0.0 if c.road_access(p2) else 60.0)
		if d >= best or bool(taken.call(q)):
			continue
		var h0: float = Terrain.height(q.x - 8.0, q.y - 8.0)
		if absf(h0 - Terrain.height(q.x + 8.0, q.y + 8.0)) > 3.0 or absf(Terrain.height(q.x + 8.0, q.y - 8.0) - Terrain.height(q.x - 8.0, q.y + 8.0)) > 3.0:
			continue
		best = d
		at = q
	return Vector3(at.x, Terrain.height(at.x, at.y), at.y)


func _rnd(i: int, salt: int) -> float:
	return float(SimRng.hash2(i, salt, 5151) % 1000) / 1000.0


func _g(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.height(x, z), z)


func _pole(at: Vector3, h: float, col: Color, r: float = 0.06, kind: float = MeshKit.KIND_PLAIN) -> void:
	_k.box(at + Vector3(0.0, h * 0.5, 0.0), Vector3(r, h * 0.5, r), col, kind)


## Guirlande d'ampoules entre deux points, avec sa flèche.
func _bulbs(a: Vector3, b: Vector3, sag: float) -> void:
	var n: int = maxi(3, int(a.distance_to(b) / 1.1))
	for i: int in range(0, n + 1):
		var t: float = float(i) / float(n)
		_k.box(a.lerp(b, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0), Vector3(0.075, 0.09, 0.075), GOLD, MeshKit.KIND_GLOW, false)


func _person(at: Vector2, look: Vector2, i: int) -> void:
	if look.length() < 0.01:
		look = Vector2(0.0, 1.0)
	_idle.append([_g(at.x, at.y), look.normalized(), 3 if i % 7 == 3 else [0, 1, 4][i % 3], i * 37 + 11])


## Chalet de marché : comptoir, toit à deux pans enneigé, auvent rayé, ampoules.
func _stall(at: Vector2, face: Vector2, i: int) -> void:
	var o: Vector3 = _g(at.x, at.y)
	var r: Vector3 = Vector3(-face.y, 0.0, face.x)
	var f: Vector3 = Vector3(face.x, 0.0, face.y)
	var bx: Callable = func(u: float, y: float, w: float, hu: float, hy: float, hw: float, col: Color, kind: float) -> void:
		var c: Vector3 = o + r * u + f * w + Vector3.UP * y
		var h: Vector3 = Vector3(absf(r.x) * hu + absf(f.x) * hw, hy, absf(r.z) * hu + absf(f.z) * hw)
		_k.box(c, h, col, kind)
	bx.call(0.0, 1.15, -0.95, 1.4, 1.15, 0.07, WOOD, 0.0)
	for s: float in [-1.0, 1.0]:
		bx.call(1.36 * s, 1.15, 0.0, 0.06, 1.15, 0.95, WOOD, 0.0)
	bx.call(0.0, 0.5, 0.92, 1.4, 0.5, 0.08, DARK, 0.0)
	bx.call(0.0, 1.03, 0.85, 1.5, 0.05, 0.28, WOOD, 0.0)
	for j: int in 6:   # étal garni
		var hue: Color = [Color("c8452f"), Color("e0a23c"), Color("5d7d3a"), Color("d9c7a0"), Color("8a4a6a")][SimRng.hash2(i, j, 77) % 5]
		bx.call(-1.1 + 0.44 * float(j), 1.17, 0.82, 0.16, 0.09, 0.15, hue, 0.0)
	var top: Vector3 = Vector3.UP * 3.15
	var e: Vector3 = Vector3.UP * 2.3
	for s2: float in [-1.0, 1.0]:
		var a: Vector3 = o + e + f * 1.35 * s2 - r * 1.65
		var b: Vector3 = o + e + f * 1.35 * s2 + r * 1.65
		_k.quad(a, b, o + top + r * 1.65, o + top - r * 1.65, Color(0.95, 0.95, 0.97), MeshKit.KIND_SNOW, f * s2 + Vector3.UP)
	for s3: float in [-1.0, 1.0]:
		_k.tri(o + e + f * 1.1 + r * 1.42 * s3, o + e - f * 1.1 + r * 1.42 * s3, o + top + r * 1.42 * s3, WOOD, 0.0, r * s3)
	for j2: int in 6:
		var u0: float = -1.5 + 0.5 * float(j2)
		_k.quad(o + e + f * 1.05 + r * u0, o + e + f * 1.05 + r * (u0 + 0.5), o + f * 1.85 + r * (u0 + 0.5) + Vector3.UP * 1.95, o + f * 1.85 + r * u0 + Vector3.UP * 1.95,
			RED if j2 % 2 == 0 else CREAM, MeshKit.KIND_TINT, Vector3.UP)
	_bulbs(o + f * 1.9 - r * 1.5 + Vector3.UP * 1.95, o + f * 1.9 + r * 1.5 + Vector3.UP * 1.95, 0.06)
	posts.append(Transform3D(Basis.IDENTITY, o + f * 2.2))


func _market(big_tree: bool) -> void:
	var c: Vector2 = Vector2(spot.x, spot.z)
	for i: int in 4:
		var z: float = -7.6 + 5.05 * float(i)     # deux rangées qui se font face, ouvertes vers le joueur
		_stall(c + Vector2(-7.4, z), Vector2(1.0, 0.0), i)
		_stall(c + Vector2(7.4, z), Vector2(-1.0, 0.0), i + 9)
	var mid: Vector3 = _g(c.x, c.y)
	if big_tree:
		CivicMesh.fir(_k, mid, 9.5)
		for i2: int in 46:   # boules et lumières en spirale
			var t: float = float(i2) / 46.0
			var rr: float = 2.5 * (1.0 - t) + 0.12
			_k.box(mid + Vector3(cos(t * 38.0) * rr, 1.6 + 7.2 * t, sin(t * 38.0) * rr), Vector3.ONE * 0.10, GOLD if i2 % 3 else Color("ff6a4a"), MeshKit.KIND_GLOW, false)
		_k.box(mid + Vector3.UP * 9.6, Vector3.ONE * 0.26, Color("ffe6a0"), MeshKit.KIND_GLOW, false)
	else:
		_pole(mid, 6.0, DARK, 0.09)
	for s: Vector2 in [Vector2(-10.0, -9.4), Vector2(10.0, -9.4), Vector2(10.0, 9.4), Vector2(-10.0, 9.4)]:
		var p: Vector3 = _g(c.x + s.x, c.y + s.y)
		_pole(p, 4.4, DARK)
		_bulbs(p + Vector3.UP * 4.3, mid + Vector3.UP * (7.0 if big_tree else 5.8), 0.9)
	posts.append(Transform3D(Basis.IDENTITY, mid))
	for i3: int in 44:
		var side: float = -1.0 if i3 % 2 == 0 else 1.0
		var at: Vector2 = c + Vector2(side * (1.9 + 3.0 * _rnd(i3, 2)), -9.0 + 18.0 * _rnd(i3, 1))
		if at.distance_to(c) > 2.9:
			_person(at, Vector2(side, _rnd(i3, 3) - 0.5), i3)


## Scène couverte : plancher, portique, projecteurs, enceintes, trois musiciens, et le public devant.
func _stage(n: int, wide: float) -> void:
	var c: Vector2 = Vector2(spot.x, spot.z)
	var o: Vector3 = _g(c.x, c.y - 7.5)
	_k.box(o + Vector3.UP * 0.6, Vector3(wide, 0.6, 3.0), DARK)
	_k.box(o + Vector3(0.0, 1.24, 0.0), Vector3(wide, 0.04, 3.0), Color("5a4634"))
	for x: float in [-wide, wide]:
		for z: float in [-2.8, 2.8]:
			_pole(o + Vector3(x, 0.0, z), 6.6, Color("8d9096"), 0.11)
		_k.box(o + Vector3(x * 0.86, 2.5, 2.3), Vector3(0.5, 1.2, 0.45), Color("1c1c20"))
	_k.box(o + Vector3(0.0, 6.7, 0.0), Vector3(wide + 0.5, 0.14, 3.4), Color("30333c"))
	_k.box(o + Vector3(0.0, 3.8, -2.85), Vector3(wide - 0.1, 2.6, 0.06), Color("2a2f55"), MeshKit.KIND_TINT)
	for i: int in 9:
		var t: float = -1.0 + 0.25 * float(i)
		_k.box(o + Vector3(t * (wide - 0.4), 6.35, 2.9), Vector3(0.16, 0.16, 0.16), [GOLD, Color("ff6a5a"), Color("7ab0ff")][i % 3], MeshKit.KIND_GLOW, false)
	for i2: int in 14:
		_k.box(o + Vector3(-wide + 0.7 + (wide * 2.0 - 1.4) * _rnd(i2, 4), 2.0 + 3.6 * _rnd(i2, 5), -2.75), Vector3.ONE * 0.09, GOLD, MeshKit.KIND_GLOW, false)
	for i3: int in 3:
		_idle.append([o + Vector3(-2.0 + 2.0 * float(i3), 1.28, 0.4 + 0.5 * float(i3 % 2)), Vector2(0.0, 1.0), [0, 4, 1][i3], 501 + i3 * 13])
	for x2: float in [-0.6, 0.0, 0.6]:
		posts.append(Transform3D(Basis.IDENTITY, o + Vector3(wide * x2, 0.0, 4.6)))
	for i4: int in n:
		var a: float = (_rnd(i4, 6) - 0.5) * 2.0
		var d: float = 4.6 + 12.0 * sqrt(float(i4) / float(n))
		_person(Vector2(o.x + a * (wide + 1.5 + d * 0.15), o.z + d), Vector2(-a * 0.4, -1.0), i4)


func _screen() -> void:
	var c: Vector2 = Vector2(spot.x, spot.z)
	var o: Vector3 = _g(c.x, c.y - 8.5)
	for x: float in [-4.6, 4.6]:
		_pole(o + Vector3(x, 0.0, 0.0), 6.6, DARK, 0.12)
	_k.box(o + Vector3(0.0, 4.0, 0.0), Vector3(4.6, 2.5, 0.10), Color("20222a"))
	_k.box(o + Vector3(0.0, 4.0, 0.14), Vector3(4.35, 2.28, 0.03), Color("86a8dc"), MeshKit.KIND_GLOW)
	# Le film : un soleil couchant derrière trois sommets.
	_k.box(o + Vector3(1.4, 4.5, 0.18), Vector3(0.55, 0.55, 0.01), Color("ffcf7a"), MeshKit.KIND_GLOW)
	for m: Array in [[-2.6, 2.7, 2.6, "46558c"], [2.3, 2.4, 2.0, "5a679c"], [0.1, 1.9, 1.6, "2f3a68"]]:
		var f: Vector3 = o + Vector3(float(m[0]), 1.75, 0.20)
		_k.tri(f - Vector3(minf(float(m[1]), 4.3 + float(m[0])), 0.0, 0.0), f + Vector3(minf(float(m[1]), 4.3 - float(m[0])), 0.0, 0.0), f + Vector3(0.0, float(m[2]) * 1.5, 0.0), Color(String(m[3])), MeshKit.KIND_GLOW, Vector3.BACK)
	posts.append(Transform3D(Basis.IDENTITY, o + Vector3(0.0, 0.0, 4.0)))
	for r: int in 5:
		for i: int in 9:
			var p: Vector3 = _g(c.x - 7.2 + 1.8 * float(i), c.y - 2.0 + 2.2 * float(r))
			_k.box(p + Vector3.UP * 0.28, Vector3(0.36, 0.05, 0.5), RED if (i + r) % 2 == 0 else CREAM, MeshKit.KIND_TINT)
			_k.box(p + Vector3(0.0, 0.55, 0.45), Vector3(0.36, 0.32, 0.05), RED if (i + r) % 2 == 0 else CREAM, MeshKit.KIND_TINT)
			if _rnd(r * 9 + i, 7) < 0.72:
				_person(Vector2(p.x, p.z), Vector2(0.0, -1.0), r * 9 + i)


## Troupeau fleuri et public.
func _herd() -> void:
	var c: Vector2 = Vector2(spot.x, spot.z)
	for i: int in 16:
		var at: Vector3 = _g(c.x - 8.0 + 16.0 * _rnd(i, 8), c.y - 4.0 + 8.0 * _rnd(i, 9))
		var col: Color = [Color("6e4128"), Color("8a5a36"), Color("d8ccba")][i % 3]
		_k.box(at + Vector3.UP * 1.05, Vector3(0.95, 0.42, 0.36), col, MeshKit.KIND_TINT)
		_k.box(at + Vector3(1.15, 1.35, 0.0), Vector3(0.30, 0.22, 0.18), col.lightened(0.12), MeshKit.KIND_TINT)
		_k.box(at + Vector3(1.05, 1.66, 0.0), Vector3(0.16, 0.10, 0.30), [Color("e0485a"), Color("f0c040"), Color("f4f0ea")][i % 3], MeshKit.KIND_TINT)
		for lx: float in [-0.7, 0.7]:
			for lz: float in [-0.22, 0.22]:
				_k.box(at + Vector3(lx, 0.34, lz), Vector3(0.08, 0.34, 0.08), col.darkened(0.2), MeshKit.KIND_TINT)
	for i2: int in 40:
		var side: float = -1.0 if i2 % 2 == 0 else 1.0
		_person(c + Vector2(-9.5 + 19.0 * _rnd(i2, 10), side * (6.4 + 2.6 * _rnd(i2, 11))), Vector2(0.0, -side), i2)


func _arch(a: Vector3, b: Vector3, col: Color) -> void:
	_pole(a, 5.2, col, 0.28, MeshKit.KIND_TINT)
	_pole(b, 5.2, col, 0.28, MeshKit.KIND_TINT)
	var u: Vector3 = b - a
	u.y = 0.0
	var n: Vector3 = Vector3(-u.z, 0.0, u.x).normalized() * 0.3
	var y0: Vector3 = Vector3.UP * 4.0
	var y1: Vector3 = Vector3.UP * 5.3
	for s: float in [-1.0, 1.0]:
		_k.quad(a + y0 + n * s, b + y0 + n * s, b + y1 + n * s, a + y1 + n * s, col, MeshKit.KIND_TINT, n * s)
		for i: int in 12:   # damier d'arrivée
			var t0: float = 0.08 + 0.07 * float(i)
			var lift: Vector3 = Vector3.UP * (0.42 if i % 2 == 0 else 0.76) + n * s * 0.06
			_k.quad(a.lerp(b, t0) + y0 + n * s + lift, a.lerp(b, t0 + 0.07) + y0 + n * s + lift, a.lerp(b, t0 + 0.07) + y0 + n * s + lift + Vector3.UP * 0.34,
				a.lerp(b, t0) + y0 + n * s + lift + Vector3.UP * 0.34, CREAM, MeshKit.KIND_TINT, n * s)
	_k.quad(a + y1 - n, b + y1 - n, b + y1 + n, a + y1 + n, col, MeshKit.KIND_TINT, Vector3.UP)


## Course : portes rouges et bleues, filets, arche et tribune à l'arrivée.
func _race(runs: Array[Dictionary], big: bool) -> void:
	var run: Dictionary = {}
	for r: Dictionary in runs:
		if run.is_empty() or int(r["diff"]) > int(run["diff"]) or (int(r["diff"]) == int(run["diff"]) and float(r["len"]) > float(run["len"])):
			run = r
	if run.is_empty():
		return
	var pts: PackedVector3Array = PackedVector3Array(run["pts"] as Array if run["pts"] is Array else Array(run["pts"] as PackedVector3Array))
	if pts[0].y < pts[pts.size() - 1].y:
		pts.reverse()
	var last: int = pts.size() - 1
	var gone: float = 0.0
	var next: float = 14.0
	var gate: int = 0
	spot = pts[last]
	var done: bool = false
	for i: int in range(last - 1, 0, -1):
		var seg: Vector3 = pts[i] - pts[i + 1]
		gone += Vector2(seg.x, seg.z).length()
		if gone < next:
			continue
		var d: Vector2 = Vector2(seg.x, seg.z).normalized()       # vers l'amont
		var side: Vector2 = Vector2(-d.y, d.x)
		var c: Vector2 = Vector2(pts[i].x, pts[i].z)
		if not done:
			done = true
			spot = pts[i]
			_arch(_g(c.x - side.x * 7.0, c.y - side.y * 7.0), _g(c.x + side.x * 7.0, c.y + side.y * 7.0), RED if not big else BLUE)
			for s: float in [-1.0, 1.0]:
				for j: int in 14:   # filets orange le long de l'aire d'arrivée
					var a: Vector2 = c + side * s * 8.0 + d * (float(j) * 2.0 - 10.0)
					var b: Vector2 = a + d * 1.9
					_k.quad(_g(a.x, a.y), _g(b.x, b.y), _g(b.x, b.y) + Vector3.UP * 1.1, _g(a.x, a.y) + Vector3.UP * 1.1, Color("d8602a"), MeshKit.KIND_TINT, Vector3(-side.x, 0.0, -side.y) * s)
					_k.quad(_g(a.x, a.y), _g(b.x, b.y), _g(b.x, b.y) + Vector3.UP * 1.1, _g(a.x, a.y) + Vector3.UP * 1.1, Color("d8602a"), MeshKit.KIND_TINT, Vector3(side.x, 0.0, side.y) * s)
					if j % 3 == 0:
						_pole(_g(a.x, a.y), 4.6, CREAM, 0.05)
						var f0: Vector3 = _g(a.x, a.y) + Vector3.UP * 4.5
						var along: Vector3 = Vector3(d.x, 0.0, d.y) * 1.1
						for q: float in [-1.0, 1.0]:
							_k.quad(f0, f0 + along, f0 + along - Vector3.UP * 1.9, f0 - Vector3.UP * 1.9, [RED, BLUE, Color("d9a441")][(j / 3) % 3], MeshKit.KIND_TINT, Vector3(side.x, 0.0, side.y) * q)
				for m: int in (60 if big else 34):
					var back: float = 9.2 + 1.1 * float(m % 4) + 0.5 * _rnd(m, 12)
					_person(c + side * s * back + d * (-11.0 + 28.0 * _rnd(m, 13)), -side * s + d * 0.5, m + (200 if s > 0.0 else 0))
			next = gone + 26.0
			continue
		var col: Color = RED if gate % 2 == 0 else BLUE
		var gc: Vector2 = c + side * (3.4 if gate % 2 == 0 else -3.4)
		var p0: Vector3 = _g(gc.x - side.x * 0.9, gc.y - side.y * 0.9)
		var p1: Vector3 = _g(gc.x + side.x * 0.9, gc.y + side.y * 0.9)
		_pole(p0, 1.9, col, 0.045, MeshKit.KIND_TINT)
		_pole(p1, 1.9, col, 0.045, MeshKit.KIND_TINT)
		for z: float in [-1.0, 1.0]:
			_k.quad(p0 + Vector3.UP * 0.9, p1 + Vector3.UP * 0.9, p1 + Vector3.UP * 1.65, p0 + Vector3.UP * 1.65, col, MeshKit.KIND_TINT, Vector3(d.x, 0.0, d.y) * z)
		gate += 1
		next = gone + 13.0
		if gate > 26:
			break


func _torch_run(runs: Array[Dictionary], mat: ShaderMaterial) -> void:
	var run: Dictionary = {}
	for r: Dictionary in runs:
		if run.is_empty() or float(r["len"]) > float(run["len"]):
			run = r
	if run.is_empty():
		return
	for p: Variant in run["pts"]:
		_trail.append(p as Vector3)
	if _trail[0].y < _trail[_trail.size() - 1].y:
		_trail.reverse()
	_torches = _quads(mat, 46)
	spot = _trail[_trail.size() - 1]
	var d: Vector3 = (_trail[_trail.size() - 1] - _trail[_trail.size() - 3]).normalized()
	for b: float in [-9.0, 9.0]:     # deux feux de joie pour le public
		var fp: Vector2 = Vector2(spot.x, spot.z) + Vector2(d.x, d.z) * 4.0 + Vector2(-d.z, d.x) * b
		for j: int in 5:
			var fa: float = TAU * float(j) / 5.0
			_k.box(_g(fp.x + cos(fa) * 0.4, fp.y + sin(fa) * 0.4) + Vector3.UP * 0.45, Vector3(0.13, 0.5, 0.13), DARK)
		_k.box(_g(fp.x, fp.y) + Vector3.UP * 0.9, Vector3(0.34, 0.6, 0.34), Color("ff9a3c"), MeshKit.KIND_GLOW, false)
		posts.append(Transform3D(Basis.IDENTITY, _g(fp.x, fp.y)))
	for i: int in 46:
		_person(Vector2(spot.x, spot.z) + Vector2(d.x, d.z) * (6.0 + 7.0 * _rnd(i, 14)) + Vector2(-d.z, d.x) * (_rnd(i, 15) - 0.5) * 34.0, Vector2(-d.x, -d.z), i)


func _quads(mat: ShaderMaterial, n: int) -> MultiMeshInstance3D:
	var q: QuadMesh = QuadMesh.new()
	q.material = mat
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = n
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1200.0, -200.0, -1500.0), Vector3(2400.0, 1200.0, 2600.0))
	add_child(mi)
	return mi


static func _mat(code: String) -> ShaderMaterial:
	var sh: Shader = Shader.new()
	sh.code = code
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 5     # après le ruban des pistes, qui est lui aussi transparent
	return m


func rebuild(g: Game, mat: Material, runs: Array[Dictionary], taken: Callable) -> void:
	for n: Node in get_children():
		n.queue_free()
	_crowd = null
	_fire = null
	_torches = null
	_trail = PackedVector3Array()
	_idle = []
	posts = []
	shown = ""
	var e: Dictionary = g.life.running(g) if g.city != null else {}
	if e.is_empty():
		return
	shown = String(e["id"])
	_k = MeshKit.new()
	spot = free_spot(g, taken)
	var big: bool = int(e["budget"]) == 2
	match shown:
		"noel":
			_market(true)
		"terroir":
			_market(false)
		"bal":
			_stage(46, 4.2)
		"concert":
			_stage(84, 6.6)
		"festival":
			_stage(96, 7.4)
		"feu":
			_market(false)
		"cinema":
			_screen()
		"alpage":
			_herd()
		"trail":
			_arch(_g(spot.x - 5.0, spot.z), _g(spot.x + 5.0, spot.z), BLUE)
			for i: int in 60:
				var side: float = -1.0 if i % 2 == 0 else 1.0
				_person(Vector2(spot.x + side * (5.8 + 3.0 * _rnd(i, 16)), spot.z - 9.0 + 18.0 * _rnd(i, 17)), Vector2(-side, 0.2), i)
		"flambeaux":
			_torch_run(runs, _mat(TORCH_SHADER))
		_:
			_race(runs, big or shown in ["r_nation", "r_monde"])
	var mesh: ArrayMesh = _k.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = mesh
		add_child(mi)
	_k = null
	if not _idle.is_empty():
		_crowd = VillageLife.walkers([] as Array[PackedVector2Array], 0, Callable(), Callable(), _idle)
		add_child(_crowd)
	if shown in FIRE:
		_fire = _quads(_mat(FIRE_SHADER), 9 * 90)
		for i2: int in 9 * 90:
			var z: float = 1.0 - 2.0 * (float(i2 % 90) + 0.5) / 90.0
			var a: float = float(i2 % 90) * 2.39996
			var s: float = sqrt(1.0 - z * z)
			_fire.multimesh.set_instance_transform(i2, Transform3D(Basis(Vector3(cos(a) * s, z, sin(a) * s), Vector3.UP, Vector3.BACK), spot + Vector3(0.0, 0.0, -26.0)))
			_fire.multimesh.set_instance_custom_data(i2, Color(float(i2 / 90) / 9.0 + 0.013, 0.86 + 0.14 * _rnd(i2, 18), _rnd(i2, 19), 0.0))


## Flambeaux en mouvement, feu et torches seulement quand il fait sombre.
func step(night: float, high: float, summer: float) -> void:
	if shown == "":
		return
	if _crowd != null:
		_crowd.visible = high < 420.0
		VillageLife.walkers_detail(_crowd, "_x" if high > 95.0 else "_l", summer)
	var dark: float = smoothstep(0.35, 0.8, night)
	if _fire != null:
		_fire.visible = dark > 0.01
		((_fire.multimesh.mesh as QuadMesh).material as ShaderMaterial).set_shader_parameter("power", dark)
	if _torches != null:
		var n: int = _torches.multimesh.instance_count
		var t: float = Time.get_ticks_msec() * 0.001
		((_torches.multimesh.mesh as QuadMesh).material as ShaderMaterial).set_shader_parameter("power", 0.25 + 0.95 * dark)
		for i: int in n:
			var f: float = (0.30 + 0.70 * fposmod(t * 0.012 + float(i) / float(n), 1.0)) * float(_trail.size() - 1)
			var j: int = mini(int(f), _trail.size() - 2)
			var p: Vector3 = _trail[j].lerp(_trail[j + 1], f - float(j))
			var w: float = sin(f * 1.1 + float(i % 2) * PI) * 3.2
			_torches.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3(w, 1.6, 0.0)))
