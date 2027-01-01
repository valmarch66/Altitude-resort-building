class_name SkierField
extends Node3D
## Skieurs et surfeurs des pistes : virages coupés, vitesse qui suit la pente, distances gardées, pauses au bord,
## file d'attente qui avance avec les sièges, gerbes de neige et traces fraîches. Le nombre suit la fréquentation réelle
## du domaine (sim/resort.gd). Modèles : tools/blender/skieurs.py, cinq postures par engin.

const TRACK_STEP: float = 1.5      ## longueur d'un morceau de trace
const TRACKS_MAX: int = 2600
const TRACK_LIFE: float = 26.0
const FULL_DIST: float = 34.0      ## en deçà, modèle détaillé
const SCALE: float = 1.12

class Skier:
	var run: int = 0
	var s: float = 0.0
	var was: Vector3 = Vector3.ZERO     ## position au calcul précédent
	var pace: float = 0.0              ## vitesse réelle vers l'avant, virages compris
	var v: float = 6.0
	var base_v: float = 7.0
	var ph: float = 0.0
	var per: float = 24.0
	var amp: float = 0.4
	var off: float = 0.0
	var surf: bool = false
	var straight: bool = false
	var size: float = 1.0
	var outfit: int = 0
	var rest_at: float = -1.0      ## endroit de la pause, -1 : aucune
	var rest: float = 0.0
	var drop: float = 0.0
	var pos: Vector3 = Vector3.ZERO
	var fwd: Vector3 = Vector3.FORWARD
	var up: Vector3 = Vector3.UP
	var turn: float = 0.0
	var last: Vector3 = Vector3.ZERO
	var state: int = RUN
	var glide: PackedVector3Array = PackedVector3Array()   ## courbe de Bézier entre remontée, piste et file
	var gt: float = 0.0
	var glen: float = 1.0
	var skill: float = 0.5
	var seed: float = 0.0

enum {RUN, TO_RUN, TO_LIFT, WAIT}
const NEVER: int = -999999
const START: float = 17.0          ## les skieurs rejoignent le tracé après la gare amont

var ski: SkiView
var all: Array[Skier] = []
var active: int = 0
var near_real: bool = false        ## caméra de film : tailles réelles
var _order: Array[int] = []
var _sort_cd: float = 0.0
var _spray: MultiMeshInstance3D
var _tracks: MultiMeshInstance3D
var _track_i: int = 0
var _now: float = 0.0
var _count_cd: float = 0.0
var _queues: Array[Dictionary] = []

const SPRAY_SHADER: String = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Gerbe de neige : chaque grain part de la carre, monte, retombe. INSTANCE_CUSTOM : côté, force, décalage, vitesse.
varying float fade;
uniform float soft = 1.0;
uniform vec3 tint = vec3(0.90, 0.93, 0.99);
void vertex() {
	float id = UV2.x;
	float h = fract(sin(id * 91.7 + INSTANCE_CUSTOM.z * 13.0) * 4375.5);
	float t = fract(TIME * (1.5 + 0.7 * h) + id * 0.37 + INSTANCE_CUSTOM.z);
	float side = INSTANCE_CUSTOM.x;
	vec3 p = vec3(side * (0.15 + t * (0.7 + 1.5 * h)), 0.06 + t * (1.5 + 1.2 * h) - t * t * (1.6 + 0.9 * h), -0.35 - t * (1.0 + 1.4 * h) + (h - 0.5) * 0.9);
	vec3 w = (MODEL_MATRIX * vec4(p * mix(0.6, 1.15, INSTANCE_CUSTOM.y), 1.0)).xyz;
	vec4 vp = VIEW_MATRIX * vec4(w, 1.0);
	vp.xy += VERTEX.xy * mix(0.10, 0.85 * soft, t) * mix(0.6, 1.0, INSTANCE_CUSTOM.y);
	VERTEX = vp.xyz;
	fade = INSTANCE_CUSTOM.y * smoothstep(0.0, 0.08, t) * (1.0 - t);
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	ALBEDO = tint;
	ALPHA = (1.0 - smoothstep(0.0, 1.0, dot(d, d))) * fade * 0.5;
}
"""

const TRACK_SHADER: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, diffuse_burley;
// Deux sillons bleutés ; INSTANCE_CUSTOM : instant de naissance, appui du virage, planche unique.
uniform float now = 0.0;
varying float age;
varying float press;
varying float board;
varying float dist;
void vertex() {
	vec4 vv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(vv.xyz);
	dist = d;
	vv.xyz -= vv.xyz / max(d, 0.001) * (0.36 + d * 0.0040);
	VERTEX = vv.xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	age = clamp((now - INSTANCE_CUSTOM.x) / 26.0, 0.0, 1.0);
	press = INSTANCE_CUSTOM.y;
	board = INSTANCE_CUSTOM.z;
}
void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float w = mix(0.10, 0.30, press);
	float g = board > 0.5 ? 1.0 - smoothstep(w * 0.8, w * 1.3 + 0.1, abs(x)) : 1.0 - smoothstep(w * 0.6, w + 0.08, abs(abs(x) - 0.45));
	ALBEDO = vec3(0.50, 0.58, 0.74);
	ROUGHNESS = 0.9;
	ALPHA = g * (1.0 - age) * (0.16 + 0.26 * press) * smoothstep(0.0, 0.02, age) * (1.0 - smoothstep(180.0, 420.0, dist));
}
"""


func setup(v: SkiView) -> void:
	ski = v
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 26:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(c)
			st.set_uv2(Vector2(float(i), 0.0))
			st.add_vertex(Vector3(c.x - 0.5, c.y - 0.5, 0.0))
	_spray = _field(st.commit(), SPRAY_SHADER, 0)
	var q: PlaneMesh = PlaneMesh.new()
	q.size = Vector2(0.85, 1.0)
	_tracks = _field(q, TRACK_SHADER, TRACKS_MAX)
	for i2: int in TRACKS_MAX:
		_tracks.multimesh.set_instance_transform(i2, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func _field(mesh: Mesh, code: String, n: int) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	var mat: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = code
	mat.shader = sh
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-900.0, -200.0, -1500.0), Vector3(1800.0, 1200.0, 2400.0))
	add_child(mi)
	return mi


# =============================================================================================
# Tirage des skieurs
# =============================================================================================

func rebuild() -> void:
	all.clear()
	_order.clear()
	var runs: Array[Dictionary] = ski._runs
	_build_queues()
	if runs.is_empty():
		active = 0
		return
	var rng: SimRng = SimRng.new(4711 + runs.size())
	var total: float = 0.0
	for r: Dictionary in runs:
		total += float(r["len"])
	# Le skieur du film : bon niveau, virages réguliers, jamais en pause.
	var hero: Skier = Skier.new()
	hero.run = _longest(runs)
	hero.per = 34.0
	hero.amp = 0.50
	hero.base_v = 11.5
	hero.skill = 1.0
	hero.s = 24.0
	all.append(hero)
	if ski.has_school():
		var ri0: int = 0
		var e0: int = 99
		for i0: int in runs.size():
			if int(runs[i0]["diff"]) < e0:
				e0 = int(runs[i0]["diff"])
				ri0 = i0
		# École de ski : le moniteur, puis les enfants dans sa trace.
		for k: int in 6:
			var c: Skier = Skier.new()
			c.run = ri0
			c.per = 24.0
			c.amp = 0.50
			c.base_v = 4.6
			c.skill = 0.6 if k == 0 else 0.0
			c.s = 90.0 - 3.6 * float(k)
			c.ph = c.s * TAU / c.per
			c.size = 1.0 if k == 0 else 0.70 + 0.03 * float(k % 3)
			c.outfit = 0 if k == 0 else 2 + k
			all.append(c)
	var n: int = ski._skier_count if ski._skier_count > 0 else mini(14 + 14 * runs.size(), 150)
	while all.size() < n:
		var sk: Skier = Skier.new()
		var pick: float = rng.next_float() * total
		for j: int in runs.size():
			pick -= float(runs[j]["len"])
			if pick <= 0.0:
				sk.run = j
				break
		var len: float = float(runs[sk.run]["len"])
		var diff: float = float(runs[sk.run]["diff"])
		var skill: float = rng.next_float()
		sk.s = rng.next_float() * len
		sk.ph = rng.next_float() * TAU
		sk.skill = skill
		sk.seed = rng.next_float() * 100.0
		# Du chasse-neige aux grandes courbes coupées : l'allure et le rayon montent ensemble, un virage dure deux à trois secondes.
		sk.base_v = lerpf(5.4, 13.0, skill) + diff * 0.8
		sk.per = sk.base_v * lerpf(3.7, 2.7, rng.next_float())
		sk.amp = rng.range_float(0.24, 0.56)
		sk.off = rng.range_float(-0.36, 0.36)
		sk.surf = rng.next_float() < 0.24 and skill > 0.2
		sk.straight = not sk.surf and skill > 0.88
		sk.size = rng.range_float(0.94, 1.04) if rng.next_float() > 0.14 else rng.range_float(0.68, 0.80)
		sk.outfit = rng.range_int(0, KitLook.OUTFITS.size() - 1)
		if rng.next_float() < 0.16:
			sk.rest_at = rng.range_float(0.15, 0.85) * len
		all.append(sk)
	for i: int in all.size():
		_order.append(i)
	_count_cd = 0.0


static func _longest(runs: Array[Dictionary]) -> int:
	var b: int = 0
	for i: int in runs.size():
		if float(runs[i]["len"]) > float(runs[b]["len"]):
			b = i
	return b


## File d'attente : elle arrive du village, derrière la gare aval, passe les portillons deux par deux et finit sur le tapis
## d'embarquement. Au-delà de cinq rangs, la file fait demi-tour dans un second couloir.
func _build_queues() -> void:
	_queues.clear()
	for lp: Dictionary in ski._loops:
		var a: Vector3 = lp["ga"]
		var dir: Vector3 = lp["dir"]
		var side: Vector3 = lp["side"]
		var sz: float = float(lp["size"])
		var g: float = float(lp["gauge"])
		var spots: Array[Vector3] = []
		for z: float in [0.6, -2.6, -5.2, -6.8, -8.3, -9.8, -11.3]:
			spots.append(a + dir * z * sz + side * g)
		for z2: float in [-11.6, -10.1, -8.6, -7.1, -5.6]:
			spots.append(a + dir * z2 * sz + side * (g - 2.5 * sz))
		var slots: Array[Transform3D] = []
		for q: int in spots.size():
			var to: Vector3 = (spots[q - 1] - spots[q]).normalized() if q > 0 else dir
			var x: Vector3 = Vector3.UP.cross(to).normalized()
			for m: float in [-0.36, 0.36]:
				var w: Vector3 = spots[q] + x * m
				w.y = ski._gy(w.x, w.z) + (0.19 if q < 3 else 0.05)
				slots.append(Transform3D(Basis(x, Vector3.UP, to), w))
		var tail: Vector3 = a - dir * 14.5 * sz + side * (g - 1.0 * sz)
		tail.y = ski._gy(tail.x, tail.z)
		_queues.append({"slots": slots, "loop": lp, "n": 0, "tail": tail, "seen": NEVER})


# =============================================================================================
# Une image
# =============================================================================================

## Combien de skieurs dehors : la fréquentation du mois, ramenée à ce que l'on voit d'un coup d'œil.
func _recount() -> void:
	var riders: int = ski.riders_now()
	if riders < 0:
		active = all.size()   # Val Sorbier : domaine établi
	else:
		active = clampi(int(ceilf(float(riders) / 1.9)), mini(12, all.size()), all.size()) if riders > 0 else 0
		if ski.has_school() and active > 0:
			active = mini(all.size(), active + 6)
	for q: Dictionary in _queues:
		q["n"] = clampi(int(float(maxi(riders, 0)) / 7.0 / sqrt(float(_queues.size()))) + 4, 4, 24) if riders != 0 else 0
		if riders < 0:
			q["n"] = 18


func hero() -> Skier:
	return all[0] if not all.is_empty() else null


func step(delta: float) -> void:
	_now += delta
	(_tracks.material_override as ShaderMaterial).set_shader_parameter("now", _now)
	_count_cd -= delta
	if _count_cd <= 0.0:
		_count_cd = 1.5
		_recount()
	_sort_cd -= delta
	if _sort_cd <= 0.0:
		_sort_cd = 0.7
		_order.sort_custom(func(i: int, j: int) -> bool:
			return all[i].s > all[j].s if all[i].run == all[j].run else all[i].run < all[j].run)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cp: Vector3 = cam.global_position if cam != null else Vector3.ZERO
	# Un peu plus grands vus de haut (lisibles sur un téléphone), à l'échelle de près.
	var grow: float = 1.0 if near_real else clampf((cp.y - ski._gy(cp.x, cp.z)) / 130.0, 1.0, 1.55)
	(_spray.material_override as ShaderMaterial).set_shader_parameter("soft", 0.42 if near_real else 1.0)
	var ahead: Skier = null
	for i: int in _order:
		if i >= active:
			continue
		var sk: Skier = all[i]
		if sk.state != RUN:
			_glide(sk, delta)
			continue
		_move(sk, ahead if ahead != null and ahead.run == sk.run else null, delta, i == 0)
		ahead = sk
	_unload()
	var lists: Dictionary = {}
	var spray_x: Array[Transform3D] = []
	var spray_c: Array[Color] = []
	for i2: int in active:
		var k: Skier = all[i2]
		var dist: float = cp.distance_to(k.pos)
		if k.state == WAIT:
			continue
		var leap: Vector3 = k.pos - k.was
		k.pace = clampf(leap.dot(k.fwd) / maxf(delta, 0.001), 0.0, 15.0) if k.rest <= 0.0 and leap.length() < 6.0 else 0.0
		k.was = k.pos
		var model: String = "skieur_debout" if i2 % 4 != 1 else "skieur_sac"
		var roll: float = 0.0
		if k.rest <= 0.0 and k.v > 0.6:
			if k.skill < 0.24 and not k.surf:
				model = "skieur_chasse"
				roll = -k.turn * 0.16
			elif k.straight and absf(k.turn) < 0.25:
				model = "skieur_schuss"
			else:
				# Cinq postures, et l'inclinaison qui comble l'écart de l'une à l'autre : le mouvement reste continu.
				var pose: float = (k.turn + 1.0) * 2.0
				var pi: int = clampi(roundi(pose), 0, 4)
				model = ("surf_v%d" if k.surf else "skieur_v%d") % pi
				roll = -(pose - float(pi)) * 0.20
		if near_real and i2 > 0 and dist < 4.6:
			continue                         # film : personne ne passe devant l'objectif
		var side: Vector3 = k.up.cross(k.fwd).normalized()
		var bas: Basis = Basis(side, k.up, k.fwd) * Basis(Vector3.BACK, roll)
		_add(lists, model + _level(dist), Transform3D(bas * Basis.from_scale(Vector3.ONE * SCALE * k.size * grow), k.pos), k.outfit, k.pace / (SCALE * k.size * grow))
		var force: float = clampf((absf(k.turn) - 0.30) * 1.5, 0.0, 1.0) * clampf(k.v / 7.0, 0.0, 1.3)
		if force > 0.05 and dist < 420.0 and k.rest <= 0.0:
			# La neige gicle vers l'extérieur du virage.
			spray_x.append(Transform3D(bas * Basis.from_scale(Vector3.ONE * k.size * grow), k.pos))
			spray_c.append(Color(-signf(k.turn), minf(force, 1.0), fposmod(float(i2) * 0.377, 1.0), 0.0))
	_step_queues(lists, cp, grow)
	for i4: int in ski.pulled.size():
		var px: Transform3D = ski.pulled[i4]
		_add(lists, "skieur_debout" + _level(cp.distance_to(px.origin)), Transform3D(px.basis * Basis.from_scale(Vector3.ONE * SCALE * grow), px.origin), i4 * 3 + 1, ski.pulled_v[i4] / (SCALE * grow))
	for model2: String in ski._kit:
		if (model2.begins_with("skieur") or model2.begins_with("surf")) and not lists.has(model2):
			lists[model2] = [[] as Array[Transform3D], PackedFloat32Array()]
	for model3: String in lists:
		ski._fill_mm(ski._pool(model3, not model3.ends_with("_x")), lists[model3][0] as Array[Transform3D], lists[model3][1] as PackedFloat32Array)
	var mm: MultiMesh = _spray.multimesh
	if mm.instance_count < spray_x.size():
		mm.instance_count = spray_x.size() + 12
	mm.visible_instance_count = spray_x.size()
	for i3: int in spray_x.size():
		mm.set_instance_transform(i3, spray_x[i3])
		mm.set_instance_custom_data(i3, spray_c[i3])


## Détail selon la distance ; seul le film montre les modèles complets en nombre.
func _level(dist: float) -> String:
	if dist < (FULL_DIST if near_real or ski.view.quality == 2 else 16.0):
		return ""
	return "_l" if dist < (110.0 if near_real else 62.0) else "_x"


func _add(lists: Dictionary, model: String, xf: Transform3D, outfit: int, v: float = 0.0) -> void:
	if not lists.has(model):
		lists[model] = [[] as Array[Transform3D], PackedFloat32Array()]
	(lists[model][0] as Array[Transform3D]).append(xf)
	var rows: PackedFloat32Array = lists[model][1]
	rows.append(SkiView.coded(float(KitLook.OUTFIT_ROW + outfit % KitLook.OUTFITS.size()), v, 0.0))
	lists[model][1] = rows


func _move(sk: Skier, ahead: Skier, delta: float, is_hero: bool) -> void:
	var r: Dictionary = ski._runs[sk.run]
	var length: float = float(r["len"])
	if sk.rest > 0.0:
		sk.rest -= delta
		sk.v = 0.0
		return
	var cum: PackedFloat32Array = r["cum"]
	var pts: PackedVector3Array = r["pts"]
	var halves: PackedFloat32Array = r["half"]
	var grads: PackedFloat32Array = r["grad"]
	var path: PackedVector2Array = r["path"]
	# Vitesse : élan au départ, freinage en bas, plus vite quand la pente se redresse, moins en travers.
	var j: int = clampi(cum.bsearch(sk.s) - 1, 0, pts.size() - 2)
	var seg: float = maxf(cum[j + 1] - cum[j], 0.001)
	var fall: float = clampf((pts[j].y - pts[j + 1].y) / seg, 0.0, 0.9)
	var goal: float = sk.base_v * (0.70 + 1.05 * fall) * (1.0 - 0.16 * absf(sk.turn))
	goal *= 1.0 + 0.14 * sin(sk.s / 47.0 + sk.seed)
	goal *= clampf(0.35 + (sk.s - START) / 34.0, 0.35, 1.0) * clampf(0.30 + (length - sk.s) / 44.0, 0.30, 1.0)
	if ahead != null and not is_hero:
		var gap: float = ahead.s - sk.s
		if gap > 0.0 and gap < 7.0 and Vector2(ahead.pos.x - sk.pos.x, ahead.pos.z - sk.pos.z).length() < 5.0:
			goal = minf(goal, ahead.v * 0.85)
	var to_rest: float = sk.rest_at - sk.s
	if sk.rest_at > 0.0 and to_rest > 0.0 and to_rest < 14.0:
		goal = minf(goal, 0.8 + to_rest * 0.45)
	sk.v = move_toward(sk.v, goal, delta * (2.6 if goal > sk.v else 4.5))
	var from: float = sk.s
	sk.s += sk.v * delta
	if sk.rest_at > 0.0 and from < sk.rest_at and sk.s >= sk.rest_at:
		sk.rest = 5.0 + fposmod(sk.rest_at * 1.7, 9.0)
		sk.turn = 0.0
		var f0: Vector3 = Vector3(sk.fwd.x, 0.0, sk.fwd.z).normalized().rotated(Vector3.UP, 1.25)
		sk.fwd = f0
		sk.up = Vector3.UP
		return
	if sk.s >= length - 3.0:
		sk.s = START
		sk.last = Vector3.ZERO
		if is_hero:
			sk.v = 3.0
		else:
			_leave(sk)
			return
	j = clampi(cum.bsearch(sk.s) - 1, 0, pts.size() - 2)
	seg = maxf(cum[j + 1] - cum[j], 0.001)
	var t: float = clampf((sk.s - cum[j]) / seg, 0.0, 1.0)
	sk.ph += sk.v * delta * TAU / sk.per * (1.0 + 0.22 * sin(sk.s / 31.0 + sk.seed * 1.7))
	var half: float = lerpf(halves[j], halves[j + 1], t)
	var amp: float = sk.amp * half * (0.12 if sk.straight else 1.0) * smoothstep(START, START + 26.0, sk.s) * (1.0 - 0.75 * smoothstep(length - 34.0, length - 4.0, sk.s))
	amp = minf(amp, sk.per * 0.17)     # au-delà, le skieur se retrouverait en travers de la pente
	var lat: float = clampf(sk.off * half + amp * sin(sk.ph), -half * 0.86, half * 0.86)
	var tan2: Vector2 = (path[j + 1] - path[j]).normalized()
	if j + 2 < path.size():
		tan2 = tan2.lerp((path[j + 2] - path[j + 1]).normalized(), t).normalized()
	var n2: Vector2 = Vector2(-tan2.y, tan2.x)
	var p2: Vector2 = path[j].lerp(path[j + 1], t) + n2 * lat
	var head: Vector2 = (tan2 + n2 * amp * cos(sk.ph) * TAU / sk.per).normalized()
	var gl: float = lerpf(grads[j], grads[j + 1], t)
	var y: float = lerpf(pts[j].y, pts[j + 1].y, t) + gl * lat
	if near_real:
		y = ski._gy(p2.x, p2.y)
	# Skis posés sur la pente : avant et côté suivent le relief.
	var dy: float = -fall * head.dot(tan2) + gl * head.dot(n2)
	var fwd: Vector3 = Vector3(head.x, dy, head.y).normalized()
	var sx: Vector2 = Vector2(head.y, -head.x)
	var sidev: Vector3 = Vector3(sx.x, -fall * sx.dot(tan2) + gl * sx.dot(n2), sx.y).normalized()
	var up: Vector3 = fwd.cross(sidev).normalized()
	var ease: float = 1.0 - exp(-delta * 9.0)
	sk.fwd = sk.fwd.slerp(fwd, ease).normalized() if sk.last != Vector3.ZERO and sk.fwd.dot(fwd) > -0.9 else fwd
	sk.up = up
	# up doit rester perpendiculaire à l'avant.
	sk.up = (sk.up - sk.fwd * sk.up.dot(sk.fwd)).normalized()
	sk.pos = Vector3(p2.x, y + 0.13, p2.y)
	var lean: float = clampf(amp * TAU * TAU / (sk.per * sk.per) * 4.2, 0.0, 1.0)
	sk.turn = lerpf(sk.turn, sin(sk.ph) * lean, 1.0 - exp(-delta * 8.0))
	if sk.last == Vector3.ZERO:
		sk.last = sk.pos
	elif sk.pos.distance_squared_to(sk.last) > TRACK_STEP * TRACK_STEP:
		_drop_track(sk)


## Bas de la piste : le skieur glisse jusqu'à la queue de sa remontée.
func _leave(sk: Skier) -> void:
	var q: Dictionary = _queue_of(sk)
	if q.is_empty():
		sk.state = RUN
		return
	var tail: Vector3 = q["tail"]
	var dir: Vector3 = (q["loop"] as Dictionary)["dir"]
	var f: Vector3 = Vector3(sk.fwd.x, 0.0, sk.fwd.z).normalized()
	var far: float = sk.pos.distance_to(tail)
	sk.glide = PackedVector3Array([sk.pos, sk.pos + f * far * 0.45, tail - dir * far * 0.35, tail])
	sk.glen = maxf(far * 1.15, 1.0)
	sk.gt = 0.0
	sk.state = TO_LIFT


func _queue_of(sk: Skier) -> Dictionary:
	for q: Dictionary in _queues:
		if int((q["loop"] as Dictionary)["lift"]) == int(ski._runs[sk.run].get("lift", -1)):
			return q
	return {}


## Un siège arrive en haut : un ou deux skieurs en descendent et rejoignent leur piste.
func _unload() -> void:
	for q: Dictionary in _queues:
		var lp: Dictionary = q["loop"]
		var cnt: int = int(floorf((ski._loop_t - float(lp["t_off"])) / (float(lp["period"]) / float(int(lp["n"])))))
		if int(q["seen"]) == cnt:
			continue
		var first: bool = int(q["seen"]) == NEVER
		q["seen"] = cnt
		if first:
			continue
		var left: int = 2
		for i: int in range(1, active):
			var sk: Skier = all[i]
			if sk.state != WAIT or int(ski._runs[sk.run].get("lift", -1)) != int(lp["lift"]):
				continue
			if ski.is_night() and sk.run != ski.night_run():
				continue
			_board_off(sk, lp, float(left) - 1.5)
			left -= 1
			if left == 0:
				break


func _board_off(sk: Skier, lp: Dictionary, across: float) -> void:
	var r: Dictionary = ski._runs[sk.run]
	var dir: Vector3 = lp["dir"]
	var at: Vector3 = ski.berth(lp, true, 3.5) + (lp["side"] as Vector3) * across * 0.7
	var path: PackedVector2Array = r["path"]
	var cum: PackedFloat32Array = r["cum"]
	var j: int = clampi(cum.bsearch(START) - 1, 0, path.size() - 2)
	var d: Vector2 = (path[j + 1] - path[j]).normalized()
	var to2: Vector2 = path[j].lerp(path[j + 1], (START - cum[j]) / maxf(cum[j + 1] - cum[j], 0.01)) + Vector2(-d.y, d.x) * sk.off * lerpf(r["half"][j], r["half"][j + 1], 0.5)
	var to: Vector3 = Vector3(to2.x, ski._gy(to2.x, to2.y), to2.y)
	var far: float = at.distance_to(to)
	sk.glide = PackedVector3Array([at, at - dir * maxf(5.0, far * 0.4), to - Vector3(d.x, 0.0, d.y) * far * 0.35, to])
	sk.glen = maxf(far * 1.1, 1.0)
	sk.gt = 0.0
	sk.s = START
	sk.ph = 0.0
	sk.v = 2.2
	sk.state = TO_RUN
	sk.last = Vector3.ZERO
	sk.pos = at + Vector3.UP * 0.13
	sk.fwd = -dir


func _glide(sk: Skier, delta: float) -> void:
	if sk.state == WAIT or sk.glide.size() < 4:
		return
	var goal: float = 3.6 if sk.state == TO_RUN else lerpf(4.2, 1.2, sk.gt)
	sk.v = move_toward(sk.v, goal, delta * 2.4)
	sk.gt += sk.v * delta / sk.glen
	sk.turn = move_toward(sk.turn, 0.0, delta * 1.5)
	if sk.gt >= 1.0:
		sk.last = Vector3.ZERO
		sk.state = RUN if sk.state == TO_RUN else WAIT
		return
	var g: PackedVector3Array = sk.glide
	var p: Vector3 = g[0].bezier_interpolate(g[1], g[2], g[3], sk.gt)
	var p2: Vector3 = g[0].bezier_interpolate(g[1], g[2], g[3], minf(sk.gt + 0.03, 1.02))
	p.y = ski._gy(p.x, p.z)
	var f: Vector3 = Vector3(p2.x - p.x, 0.0, p2.z - p.z).normalized()
	f.y = clampf((ski._gy(p.x + f.x, p.z + f.z) - ski._gy(p.x - f.x, p.z - f.z)) * 0.5, -0.8, 0.8)
	f = f.normalized()
	sk.fwd = sk.fwd.slerp(f, 1.0 - exp(-delta * 7.0)).normalized() if sk.fwd.dot(f) > -0.9 and sk.gt > 0.02 else f
	var x: Vector3 = Vector3.UP.cross(sk.fwd).normalized()
	sk.up = sk.fwd.cross(x).normalized()
	sk.pos = p + Vector3.UP * 0.13


func _drop_track(sk: Skier) -> void:
	var d: Vector3 = sk.pos - sk.last
	var ln: float = d.length()
	if ln < 6.0:
		var z: Vector3 = d / ln
		var x: Vector3 = sk.up.cross(z).normalized()
		var b: Basis = Basis(x, z.cross(x), z * (ln * 1.04))
		_tracks.multimesh.set_instance_transform(_track_i, Transform3D(b, (sk.pos + sk.last) * 0.5 - Vector3.UP * 0.10))
		_tracks.multimesh.set_instance_custom_data(_track_i, Color(_now, absf(sk.turn), 1.0 if sk.surf else 0.0, 0.0))
		_track_i = (_track_i + 1) % TRACKS_MAX
	sk.last = sk.pos


func _step_queues(lists: Dictionary, cp: Vector3, grow: float) -> void:
	for q: Dictionary in _queues:
		var lp: Dictionary = q["loop"]
		var slots: Array[Transform3D] = q["slots"]
		var n: int = int(q["n"])
		if n == 0:
			continue
		var turn: float = ski._loop_t / (float(lp["period"]) / float(int(lp["n"])))
		var who: int = int(floorf(turn))
		# On avance pendant le premier tiers, puis on attend.
		var mv: float = smoothstep(0.0, 0.38, turn - floorf(turn))
		for i: int in n:
			var from: Transform3D = slots[mini(i + 2, slots.size() - 1)]
			var to: Transform3D = slots[i]
			var xf: Transform3D = from.interpolate_with(to, mv)
			var o: int = posmod(who * 2 + i, 997)
			var sz: float = 0.74 if o % 7 == 3 else 0.94 + 0.02 * float(o % 5)
			xf.basis = xf.basis.orthonormalized() * Basis(Vector3.UP, 0.25 * sin(float(o) * 2.4)) * Basis.from_scale(Vector3.ONE * SCALE * sz * grow)
			_add(lists, ("skieur_debout" if o % 3 != 0 else "skieur_sac") + _level(cp.distance_to(xf.origin)), xf, o * 5)
