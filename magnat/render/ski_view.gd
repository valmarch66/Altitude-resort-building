class_name SkiView
extends Node3D
## Domaine skiable à l'écran (Val Sorbier et Hameau) : pistes damées, balisage, remontées modelées et animées,
## skieurs. Lit un SkiDomain (sim/ski.gd) sans jamais l'écrire ; se reconstruit quand domain.version change.
## Techniques reprises d'Altitude (render/pistes, render/lifts, render/skiers) : ruban qui colle aux facettes du
## relief et décalé en profondeur vers la caméra, velours de dameuse et traces dans le shader, liseré discret de
## la couleur, câbles en chaînette, transports et skieurs en MultiMesh (un tampon par image).
##
## Appels de dessin : pistes 1 (transparent), balisage et câbles 2, un par modèle du kit employé (gares, pylônes,
## sièges, cabines, skieurs, enneigeurs), aperçu 1 (seulement pendant un tracé).

const TINTS: Array[Color] = [Color(0.15, 0.62, 0.30), Color(0.13, 0.42, 0.86), Color(0.86, 0.15, 0.15), Color(0.07, 0.07, 0.09)]
const FLUO: Color = Color(1.0, 0.52, 0.08)
const CABLE_COL: Color = Color(0.12, 0.125, 0.14)
const WOOD_DARK: Color = Color(0.36, 0.23, 0.14)
const SNOW: Color = Color(0.96, 0.96, 0.955)
const SKIER_SCALE: float = 1.25
const ROW_STEP: float = 5.0
const ACROSS: Array[float] = [-1.14, -0.97, -0.62, -0.22, 0.22, 0.62, 0.97, 1.14]
const POLE_STEP: float = 24.0
## Réglages par type de remontée : demi-écart des câbles, hauteur du câble en gare, dégagement sous le câble,
## espacement des transports et vitesse (m/s, accélérée pour la lisibilité).
## `size` : échelle des modèles du kit (gare et pylônes dessinés pour un demi-écart de 2,6 m) ; `row` : peinture.
const KINDS: Dictionary = {
	"teleski": {"gauge": 2.2, "station_h": 4.4, "clear": 5.4, "spacing": 13.0, "speed": 2.6, "size": 0.846, "car": "siege2", "row": 13},
	"telesiege": {"gauge": 2.6, "station_h": 5.2, "clear": 6.2, "spacing": 17.0, "speed": 3.6, "size": 1.0, "car": "siege4", "row": 12},
	"telecabine": {"gauge": 3.25, "station_h": 6.5, "clear": 7.6, "spacing": 34.0, "speed": 4.6, "size": 1.25, "car": "cabine", "row": 12},
}

const PISTE_SHADER: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_burley;
// Neige damée : même blanc que le relief, relief du velours et des bosses éclairé par le soleil, bords fondus.
#include "res://render/street/common.gdshaderinc"
uniform float summer = 0.0;
varying float v_dist;
varying float v_half;
varying float v_diff;
varying float v_steep;
varying vec3 wpos;
void vertex() {
	v_half = UV2.x;
	v_diff = floor(UV2.y);
	v_steep = fract(UV2.y);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Décalage vers la caméra le long du rayon de vue (la position à l'écran ne change pas) : le ruban
	// passe devant les facettes du relief sans scintiller.
	vec4 vv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(vv.xyz);
	v_dist = d;
	vv.xyz -= vv.xyz / max(d, 0.001) * (0.3 + d * 0.0035);
	VERTEX = vv.xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
vec3 relief(vec3 n, vec3 vpos, float h) {
	vec3 px = dFdx(vpos);
	vec3 py = dFdy(vpos);
	vec3 r1 = cross(py, n);
	vec3 r2 = cross(n, px);
	float det = dot(px, r1);
	return normalize(abs(det) * n - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2));
}
// Bosses : dômes décalés d'un rang à l'autre, creux polis entre eux.
float moguls(float m, float along) {
	float row = floor(along / 4.6);
	vec2 cell = vec2(m / 3.8 + 0.5 * mod(row, 2.0), along / 4.6);
	vec2 id = floor(cell);
	vec2 f = fract(cell) - 0.5 - (vec2(hsh(id + 3.1), hsh(id + 7.7)) - 0.5) * 0.25;
	return smoothstep(0.62, 0.0, length(f * vec2(1.0, 0.95))) * (0.7 + 0.5 * hsh(id));
}
void fragment() {
	float u = UV.x;
	float along = UV.y;
	float m = u * v_half;
	float fw = max(fwidth(m), fwidth(along) * 0.35);
	vec2 g = wpos.xz;
	float n1 = fbm(g / 26.0);
	float n2 = vnoise(g / 3.1);
	float n3 = vnoise(g * 1.7);
	// Passages de dameuse : bandes de 5,2 m, légèrement décalées, avec leur arête entre deux.
	float lane = m / 5.2 + 0.12 * sin(along / 38.0);
	float pass_ = floor(lane);
	float lf = fract(lane);
	float tone = hsh(vec2(pass_, floor(along / 190.0))) - 0.5;
	float ridge = smoothstep(0.045, 0.0, min(lf, 1.0 - lf));
	float cord = 0.5 + 0.5 * sin(m * 6.2832 / 0.34);
	float ck = 1.0 - smoothstep(0.05, 0.20, fw);
	float mog = step(1.5, v_diff) * smoothstep(0.26, 0.46, v_steep) * (v_diff > 2.5 ? 1.0 : 0.65) * (1.0 - smoothstep(0.8, 2.4, fw))
		* smoothstep(0.30, 0.55, fbm(g / 34.0 + 4.0)) * (1.0 - 0.85 * smoothstep(140.0, 380.0, v_dist));
	float worn = smoothstep(0.35, 0.75, n1 + 0.25 * v_steep) * (1.0 - mog);
	// Virages laissés par les skieurs : sillons qui serpentent et se croisent.
	float tr = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float c = (fi - 2.5) * 0.27 * v_half + sin(along / (8.5 + fi * 1.7 - v_diff * 0.8) + fi * 2.1) * (2.2 + fi * 0.35);
		tr = max(tr, (1.0 - smoothstep(0.05, 0.16 + fw, abs(abs(m - c) - 0.16))) * (0.55 + 0.45 * hsh(vec2(fi, floor(along / 40.0)))));
	}
	float tk = 1.0 - smoothstep(0.35, 1.3, fw);
	float h = 0.030 * cord * ck * (1.0 - mog) * (1.0 - 0.7 * worn) + 0.07 * ridge * (1.0 - smoothstep(0.3, 0.9, fw)) * (1.0 - mog)
		+ mog * 0.85 * moguls(m, along) - 0.05 * tr * tk + 0.05 * n2 * worn + 0.012 * n3 * tk;
	vec3 n = relief(normalize(NORMAL), VERTEX, h);
	NORMAL = n;
	vec3 snow = vec3(0.775, 0.795, 0.835) * (0.96 + 0.05 * n1);
	vec3 col = snow * (1.0 + 0.035 * tone * (1.0 - mog)) * (1.0 - 0.035 * ridge);
	col *= 1.0 - 0.09 * tr * tk - 0.04 * worn * n3;
	col = mix(col, col * vec3(0.86, 0.92, 1.04), clamp(tr * tk * 0.5 + mog * (1.0 - moguls(m, along)) * 0.55, 0.0, 0.8));
	// Bord : bourrelet poussé par la lame, puis fondu irrégulier dans la neige vierge.
	float wob = (vnoise(vec2(along / 6.0, u > 0.0 ? 3.0 : 9.0)) - 0.5) * 0.10 + (n3 - 0.5) * 0.03;
	float e = abs(u) + wob;
	float bank = smoothstep(0.88, 0.94, e) * (1.0 - smoothstep(0.94, 1.03, e));
	col *= 1.0 + 0.05 * bank;
	col = mix(col, col * vec3(0.80, 0.87, 1.0), smoothstep(0.93, 1.02, e) * 0.55);
	// Couleur de la piste : invisible de près (les jalons suffisent), léger filet au loin pour lire le domaine.
	float far = smoothstep(220.0, 700.0, v_dist);
	float bw = max(0.5, v_dist * 0.0016) / v_half;
	float edge = 1.0 - smoothstep(bw * 0.4, bw * 0.6 + fwidth(u), abs(e - 0.93));
	float melt = smoothstep(0.6, 1.0, summer);
	col = mix(col, mix(col, COLOR.rgb, 0.75), edge * far * 0.55 * (1.0 - melt));
	col = mix(col, vec3(0.20, 0.25, 0.08) * (0.8 + 0.5 * n2), melt * 0.92);
	float alpha = (1.0 - smoothstep(0.96, 1.10, e)) * COLOR.a * mix(1.0, 0.55, melt);
	float gl = step(0.990, hsh(floor(g * 18.0) + floor(VIEW.xy * 16.0))) * (1.0 - melt) * (1.0 - smoothstep(30.0, 110.0, v_dist));
	ALBEDO = col * clouds_on(g);
	ALPHA = alpha;
	ROUGHNESS = mix(0.66, 0.9, melt) - gl * 0.45;
	SPECULAR = mix(0.32, 0.2, melt) + gl * 0.6;
}
"""

const PREVIEW_OK: Color = Color(1.0, 0.62, 0.12, 0.85)
const PREVIEW_BAD: Color = Color(0.95, 0.22, 0.18, 0.75)

var view: StationView
var domain: SkiDomain
var building_mat: ShaderMaterial
var piste_mat: ShaderMaterial
var summer: float = 0.0
var _ver: int = -1
var _pistes_mi: MeshInstance3D
var _props_mi: MeshInstance3D
var _lifts_mi: MeshInstance3D
var _preview_mi: MeshInstance3D
var _kit: Dictionary = {}          ## modèle -> MultiMeshInstance3D (gares, pylônes, transports, skieurs, enneigeurs)
var _put_kit: Dictionary = {}      ## modèle -> [transformations, lignes de palette], pièces fixes en cours de pose
## Boucle de câble de chaque remontée ouverte : {kind, pts, cum, len, up_len, spacing, speed}
var _loops: Array[Dictionary] = []
var _loop_t: float = 0.0
var _drive: float = 1.0   ## allure des remontées, 0 à l'arrêt
## Tracés des pistes ouvertes (pour les skieurs) : {pts: PackedVector3Array (centre), cum, len, half, grad, diff}
var _runs: Array[Dictionary] = []
var _sk: PackedFloat32Array = PackedFloat32Array()   ## par skieur : piste, distance, phase, amplitude, période, vitesse, décalage
const SK: int = 7
var _queue: Array[Transform3D] = []
var _queue_rows: PackedFloat32Array = PackedFloat32Array()
var _boxes: Array[Rect2] = []      ## emprise de chaque couloir (piste ou remontée), pour la forêt
var _corr: Array[Dictionary] = []  ## {path: PackedVector2Array, half: float}
var _skier_count: int = 0


func setup(v: StationView, dom: SkiDomain, mat: ShaderMaterial, skiers: int) -> void:
	view = v
	domain = dom
	building_mat = mat
	_skier_count = skiers
	piste_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = PISTE_SHADER
	piste_mat.shader = sh
	_pistes_mi = _new_mi(false)
	_props_mi = _new_mi(true)
	_lifts_mi = _new_mi(true)
	_preview_mi = MeshInstance3D.new()
	_preview_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: StandardMaterial3D = StandardMaterial3D.new()
	pm.vertex_color_use_as_albedo = true
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.no_depth_test = true
	pm.render_priority = 2
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_preview_mi.material_override = pm
	_preview_mi.visible = false
	add_child(_preview_mi)
	rebuild()


func _new_mi(shadows: bool) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Modèle du kit alpin en MultiMesh (teintes par instance : ligne de palette dans INSTANCE_CUSTOM.x).
static func kit_mm(model: String, mat: Material, count: int = 0) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = KitField.mesh_of(model)
	mm.instance_count = count
	for i: int in count:
		mm.set_instance_color(i, Color.WHITE)
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	return mi


## Tampon d'un modèle, créé à la demande.
func _pool(model: String, shadows: bool = false) -> MultiMeshInstance3D:
	if not _kit.has(model):
		var mi: MultiMeshInstance3D = kit_mm(model, view.kit_mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_kit[model] = mi
	return _kit[model] as MultiMeshInstance3D


## Pose une pièce fixe (gare, pylône, enneigeur).
func _fix(model: String, xf: Transform3D, row: float) -> void:
	if not _put_kit.has(model):
		_put_kit[model] = [[] as Array[Transform3D], PackedFloat32Array()]
	(_put_kit[model][0] as Array[Transform3D]).append(xf)
	var rows: PackedFloat32Array = _put_kit[model][1]
	rows.append(row)
	_put_kit[model][1] = rows


func _commit_fixed() -> void:
	for model: String in ["gare_ts", "pylone_mat", "pylone_tete", "canon", "dameuse"]:
		var e: Array = _put_kit.get(model, [[] as Array[Transform3D], PackedFloat32Array()])
		_fill_mm(_pool(model, true), e[0] as Array[Transform3D], e[1] as PackedFloat32Array)
	_put_kit.clear()


## Hauteur exacte de la surface affichée du relief (mêmes facettes que le maillage du terrain).
func _gy(x: float, z: float) -> float:
	return view.surface_height(x, z)


func refresh() -> void:
	if domain != null and domain.version != _ver:
		rebuild()


func set_summer(v: float) -> void:
	summer = v
	piste_mat.set_shader_parameter("summer", v)
	_props_mi.visible = v < 0.5
	for model: String in _kit:
		if model.begins_with("skieur") or model.ends_with("_plein"):
			(_kit[model] as MultiMeshInstance3D).visible = v < 0.5


func rebuild() -> void:
	_ver = domain.version
	_build_pistes()
	_build_lifts()
	_commit_fixed()
	_build_skiers()
	set_summer(summer)


# =============================================================================================
# Couloirs (dégagement de la forêt)
# =============================================================================================

func _add_corridor(path: PackedVector2Array, half: float) -> void:
	var r: Rect2 = Rect2(path[0], Vector2.ZERO)
	for q: Vector2 in path:
		r = r.expand(q)
	_boxes.append(r.grow(half + 20.0))
	_corr.append({"path": path, "half": half})


## Vrai si `p` est dans un couloir de piste ou de remontée (élargi de `margin` m) : la forêt s'en écarte.
func near_corridor(p: Vector2, margin: float) -> bool:
	for i: int in _corr.size():
		if not _boxes[i].has_point(p):
			continue
		var path: PackedVector2Array = _corr[i]["path"]
		var lim: float = float(_corr[i]["half"]) + margin
		for j: int in path.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, path[j], path[j + 1]).distance_to(p) < lim:
				return true
	return false


# =============================================================================================
# Pistes
# =============================================================================================

func _piste_center(p: Dictionary) -> PackedVector2Array:
	var pts: PackedVector2Array = p["pts"]
	var arr: Array = []
	for q: Vector2 in pts:
		arr.append(q)
	return StationView.catmull(arr, ROW_STEP)


func _build_pistes() -> void:
	_boxes.clear()
	_corr.clear()
	_runs.clear()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var props: MeshKit = MeshKit.new()
	var base: int = 0
	for pi: int in domain.pistes.size():
		var p: Dictionary = domain.pistes[pi]
		var diff: int = int(p["color"])
		var tint: Color = TINTS[diff]
		var open: bool = domain.piste_open(pi)
		var path: PackedVector2Array = _piste_center(p)
		var w: float = float(p["w"])
		_add_corridor(path, w * 0.5)
		var n: int = path.size()
		if n < 2:
			continue
		var along: float = 0.0
		var halves: PackedFloat32Array = PackedFloat32Array()
		var centers: PackedVector3Array = PackedVector3Array()
		var grads: PackedFloat32Array = PackedFloat32Array()
		var cum: PackedFloat32Array = PackedFloat32Array()
		for i: int in n:
			var c: Vector2 = path[i]
			if i > 0:
				along += c.distance_to(path[i - 1])
			var dir: Vector2 = (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
			var nrm: Vector2 = Vector2(-dir.y, dir.x)
			# Largeur qui respire un peu (élargissements dans les virages et aux replats), resserrée aux extrémités.
			var half: float = w * 0.5 * (1.0 + 0.10 * sin(along / 61.0 + float(pi)) + 0.06 * sin(along / 23.0 + 1.7))
			half *= lerpf(0.7, 1.0, clampf(along / 30.0, 0.0, 1.0))
			halves.append(half)
			var j0: int = maxi(i - 2, 0)
			var j1: int = mini(i + 2, n - 1)
			var dd: float = maxf(path[j0].distance_to(path[j1]), 1.0)
			var steep: float = clampf((Terrain.height(path[j0].x, path[j0].y) - Terrain.height(path[j1].x, path[j1].y)) / dd, 0.0, 0.99)
			for u: float in ACROSS:
				var q: Vector2 = c + nrm * u * half
				st.set_color(Color(tint, 1.0 if open else 0.5))
				st.set_normal(Terrain.normal(q.x, q.y))
				st.set_uv(Vector2(u, along))
				st.set_uv2(Vector2(half, float(diff) + steep))
				st.add_vertex(Vector3(q.x, _gy(q.x, q.y) + 0.12, q.y))
			var lp: Vector2 = c + nrm * half * 0.5
			var rp: Vector2 = c - nrm * half * 0.5
			centers.append(Vector3(c.x, _gy(c.x, c.y), c.y))
			grads.append((Terrain.height(lp.x, lp.y) - Terrain.height(rp.x, rp.y)) / maxf(half, 0.5))
			cum.append(along)
		var rows: int = ACROSS.size()
		for i2: int in n - 1:
			for k: int in rows - 1:
				var a: int = base + i2 * rows + k
				st.add_index(a)
				st.add_index(a + rows)
				st.add_index(a + 1)
				st.add_index(a + 1)
				st.add_index(a + rows)
				st.add_index(a + rows + 1)
		base += n * rows
		if open:
			_runs.append({"pts": centers, "cum": cum, "len": along, "half": halves, "grad": grads, "diff": diff, "path": path})
			_piste_props(props, path, halves, diff, String(p["name"]))
	if base > 0:
		var mesh: ArrayMesh = st.commit()
		mesh.surface_set_material(0, piste_mat)
		_pistes_mi.mesh = mesh
	else:
		_pistes_mi.mesh = null
	_set_kit(_props_mi, props)


func _set_kit(mi: MeshInstance3D, k: MeshKit) -> void:
	if k.tri_count == 0:
		mi.mesh = null
		return
	var mesh: ArrayMesh = k.commit()
	mesh.surface_set_material(0, building_mat)
	mi.mesh = mesh


## Jalons colorés des deux bords (tête fluo côté droit en descendant), panneau de départ, filet d'arrivée.
func _piste_props(k: MeshKit, path: PackedVector2Array, halves: PackedFloat32Array, diff: int, nm: String) -> void:
	var tint: Color = TINTS[diff]
	var acc: float = POLE_STEP * 0.5
	var n: int = path.size()
	for i: int in range(1, n - 1):
		acc += path[i].distance_to(path[i - 1])
		if acc < POLE_STEP:
			continue
		acc = 0.0
		var dir: Vector2 = (path[i + 1] - path[i - 1]).normalized()
		var nrm: Vector2 = Vector2(-dir.y, dir.x)
		for s: float in [-1.0, 1.0]:
			var q: Vector2 = path[i] + nrm * s * (halves[i] * 1.0 + 0.8)
			var y: float = _gy(q.x, q.y)
			k.box(Vector3(q.x, y + 1.0, q.y), Vector3(0.055, 1.0, 0.055), tint)
			k.box(Vector3(q.x, y + 2.2, q.y), Vector3(0.06, 0.22, 0.06), FLUO if s > 0.0 else tint.lightened(0.15))
	# Enneigeurs sur perche, d'un côté puis de l'autre.
	var run: float = 40.0
	var flip: float = 1.0
	for ic: int in range(2, n - 2):
		run += path[ic].distance_to(path[ic - 1])
		if run < 105.0:
			continue
		run = 0.0
		flip = -flip
		var dc: Vector2 = (path[ic + 1] - path[ic - 1]).normalized()
		var nc: Vector2 = Vector2(-dc.y, dc.x) * flip
		var qc: Vector2 = path[ic] + nc * (halves[ic] + 3.0)
		_fix("canon", Transform3D(Basis(Vector3.UP, atan2(-nc.x, -nc.y)).scaled(Vector3.ONE * 1.25), Vector3(qc.x, _gy(qc.x, qc.y), qc.y)), 13.0)
	# Panneau de départ : deux poteaux de bois, planche blanche, pastille de couleur des deux côtés.
	var d0: Vector2 = (path[mini(3, n - 1)] - path[0]).normalized()
	var side: Vector2 = Vector2(-d0.y, d0.x)
	var sp: Vector2 = path[mini(2, n - 1)] + side * (halves[0] + 2.5)
	var sy: float = _gy(sp.x, sp.y)
	var saved: Transform3D = k.xform
	k.xform = Transform3D(Basis(Vector3.UP, atan2(d0.x, d0.y)), Vector3(sp.x, sy, sp.y))
	for x: float in [-1.0, 1.0]:
		k.box(Vector3(x, 1.4, 0.0), Vector3(0.09, 1.4, 0.09), WOOD_DARK)
	k.box(Vector3(0.0, 2.55, 0.0), Vector3(1.3, 0.62, 0.06), Color(0.95, 0.95, 0.93))
	k.box(Vector3(0.0, 3.22, 0.0), Vector3(1.4, 0.06, 0.16), SNOW, MeshKit.KIND_SNOW)
	for zz: float in [-0.075, 0.075]:
		_disc_v(k, Vector3(-0.55, 2.55, zz), 0.42, tint, 8 if diff == 0 else (4 if diff == 1 else (3 if diff == 2 else 4)), diff == 3)
		k.box(Vector3(0.45, 2.66, zz), Vector3(0.55, 0.07, 0.01), Color(0.25, 0.27, 0.30))
		k.box(Vector3(0.38, 2.44, zz), Vector3(0.48, 0.05, 0.01), Color(0.45, 0.47, 0.50))
	k.xform = saved
	# Arrivée : deux filets orange en entonnoir sur les bords (« ralentir »).
	var e0: Vector2 = path[n - 1]
	var de: Vector2 = (path[n - 1] - path[maxi(n - 4, 0)]).normalized()
	var se: Vector2 = Vector2(-de.y, de.x)
	var hw: float = halves[n - 1]
	for sd: float in [-1.0, 1.0]:
		var prev: Vector3 = Vector3.ZERO
		for i3: int in 5:
			var t: float = float(i3) / 4.0
			var q2: Vector2 = e0 - de * lerpf(26.0, 6.0, t) + se * sd * lerpf(hw * 1.02, hw * 0.75, t)
			var v: Vector3 = Vector3(q2.x, _gy(q2.x, q2.y), q2.y)
			k.box(v + Vector3(0, 0.65, 0), Vector3(0.05, 0.65, 0.05), Color(0.3, 0.3, 0.32))
			if i3 > 0:
				for h5: int in 5:
					VillageLife._beam(k, prev + Vector3(0, 0.2 + 0.24 * float(h5), 0), v + Vector3(0, 0.2 + 0.24 * float(h5), 0), 0.022, FLUO if h5 < 4 else TINTS[2])
			prev = v
	var park: Vector2 = path[maxi(n - 6, 0)] + Vector2(-de.y, de.x) * (hw + 7.0)
	if diff == 0:
		_fix("dameuse", Transform3D(Basis(Vector3.UP, atan2(-de.x, -de.y)).scaled(Vector3.ONE * 1.1), Vector3(park.x, _gy(park.x, park.y), park.y)), 12.0)


## Pastille verticale (plan local XY) : polygone régulier ; losange pour la noire.
func _disc_v(k: MeshKit, c: Vector3, r: float, col: Color, sides: int, diamond: bool) -> void:
	var rot: float = PI * 0.25 if sides == 4 and not diamond else 0.0
	if sides == 3:
		rot = PI * 0.5
	if diamond:
		rot = 0.0
	var off: Vector3 = Vector3(0, 0, signf(c.z) * 0.02)
	var n: Vector3 = Vector3(0, 0, signf(c.z) if c.z != 0.0 else 1.0)
	for i: int in sides:
		var a0: float = rot + TAU * float(i) / float(sides)
		var a1: float = rot + TAU * float(i + 1) / float(sides)
		k.tri(c + off, c + off + Vector3(cos(a0), sin(a0), 0) * r, c + off + Vector3(cos(a1), sin(a1), 0) * r, col, MeshKit.KIND_PLAIN, n)


# =============================================================================================
# Remontées
# =============================================================================================

func _build_lifts() -> void:
	_loops.clear()
	var k: MeshKit = MeshKit.new()
	for i: int in domain.lifts.size():
		var l: Dictionary = domain.lifts[i]
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		_add_corridor(PackedVector2Array([a, b]), 6.0)
		_build_lift(k, String(l["kind"]), a, b, domain.lift_progress(i), domain.is_open(i))
	_set_kit(_lifts_mi, k)
	_fill_carriers(0.0)


## Gares, pylônes et câble d'une remontée (chantier : les pylônes montent au fil des jours).
func _build_lift(k: MeshKit, kind: String, a: Vector2, b: Vector2, progress: float, open: bool) -> void:
	var cfg: Dictionary = KINDS.get(kind, KINDS["teleski"])
	var g: float = float(cfg["gauge"])
	var sh: float = float(cfg["station_h"])
	var dir2: Vector2 = (b - a).normalized()
	var dir: Vector3 = Vector3(dir2.x, 0.0, dir2.y)
	var side: Vector3 = Vector3(-dir2.y, 0.0, dir2.x)
	var ga: Vector3 = Vector3(a.x, _gy(a.x, a.y), a.y)
	var gb: Vector3 = Vector3(b.x, _gy(b.x, b.y), b.y)
	var wa: Vector3 = ga + Vector3.UP * sh - dir * 1.0
	var wb: Vector3 = gb + Vector3.UP * sh + dir * 1.0
	# Pylônes réguliers, à hauteur constante au-dessus du sol, relevés là où le câble frôlerait la pente.
	var length: float = a.distance_to(b)
	var spacing: float = float(SkiDomain.lift_def(kind)["spacing"])
	var tower: float = float(SkiDomain.lift_def(kind)["tower"])
	var nsp: int = maxi(1, roundi(length / spacing))
	var sup: PackedVector3Array = PackedVector3Array([wa])
	for i: int in range(1, nsp):
		var q: Vector2 = a.lerp(b, float(i) / float(nsp))
		sup.append(Vector3(q.x, _gy(q.x, q.y) + tower, q.y))
	sup.append(wb)
	var clear: float = float(cfg["clear"])
	for _it: int in 3:
		for s: int in sup.size() - 1:
			var p0: Vector3 = sup[s]
			var p1: Vector3 = sup[s + 1]
			var span: float = Vector2(p0.x, p0.z).distance_to(Vector2(p1.x, p1.z))
			var need: float = 0.0
			for t8: int in range(1, 8):
				var t: float = float(t8) / 8.0
				var c: Vector3 = p0.lerp(p1, t)
				var y: float = c.y - span * 0.011 * 4.0 * t * (1.0 - t)
				need = maxf(need, _gy(c.x, c.z) + clear - y)
			if need > 0.0:
				if s + 1 < sup.size() - 1:
					sup[s + 1] = sup[s + 1] + Vector3.UP * need
				if s > 0:
					sup[s] = sup[s] + Vector3.UP * need * 0.5
	var built: int = sup.size() - 2 if progress >= 1.0 else int(float(sup.size() - 2) * clampf(progress * 1.25, 0.0, 1.0))
	for i2: int in range(1, sup.size() - 1):
		if i2 > built:
			break
		var top: Vector3 = sup[i2]
		var foot: float = _gy(top.x, top.z)
		var sz: float = float(cfg["size"])
		var turn: Basis = Basis(Vector3.UP, atan2(dir.x, dir.z))
		_fix("pylone_mat", Transform3D(turn * Basis.from_scale(Vector3(sz, top.y - 0.8 * sz - foot, sz)), Vector3(top.x, foot, top.z)), 12.0)
		_fix("pylone_tete", Transform3D(turn * Basis.from_scale(Vector3.ONE * sz), top + Vector3.UP * 0.42 * sz), 12.0)
	if progress >= 0.45:
		for e: Array in [[ga, dir], [gb, -dir]]:
			var fw: Vector3 = e[1]
			_fix("gare_ts", Transform3D(Basis(Vector3.UP, atan2(fw.x, fw.z)) * Basis.from_scale(Vector3.ONE * float(cfg["size"])), (e[0] as Vector3) - fw * 1.0), float(cfg["row"]))
	else:
		for g2: Vector3 in [ga, gb]:
			for x3: float in [-3.0, 3.0]:
				for z3: float in [-3.0, 4.0]:
					k.box(g2 + side * x3 + dir * z3 + Vector3.UP * sh * 0.5, Vector3(0.15, sh * 0.5, 0.15), Color(0.85, 0.62, 0.18))
	if not open:
		return
	# Câbles en chaînette (deux brins) et boucle des transports.
	var up: PackedVector3Array = _strand(sup, side * g)
	var rev: PackedVector3Array = PackedVector3Array()
	for i3: int in range(sup.size() - 1, -1, -1):
		rev.append(sup[i3])
	var down: PackedVector3Array = _strand(rev, -side * g)
	for strand: PackedVector3Array in [up, down]:
		for j: int in strand.size() - 1:
			_cable(k, strand[j], strand[j + 1], 0.10)
	var loop: PackedVector3Array = PackedVector3Array()
	loop.append_array(up)
	var up_n: int = loop.size()
	for j2: int in range(1, 8):
		var ang: float = PI * float(j2) / 8.0
		loop.append(wb + side * g * cos(ang) + dir * g * sin(ang))
	loop.append_array(down)
	for j3: int in range(1, 8):
		var ang2: float = PI * float(j3) / 8.0
		loop.append(wa - side * g * cos(ang2) - dir * g * sin(ang2))
	loop.append(loop[0])
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	for j4: int in range(1, loop.size()):
		cum.append(cum[j4 - 1] + loop[j4].distance_to(loop[j4 - 1]))
	_loops.append({"kind": kind, "pts": loop, "cum": cum, "len": cum[cum.size() - 1], "up_len": cum[up_n - 1],
		"spacing": float(cfg["spacing"]), "speed": float(cfg["speed"]), "car": cfg["car"], "row": cfg["row"], "size": cfg["size"], "a": a, "dir": dir, "side": side})


## Brin de câble entre les appuis, décalé latéralement, avec une flèche de 1,1 % de la portée.
func _strand(sup: PackedVector3Array, off: Vector3) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for s: int in sup.size() - 1:
		var p0: Vector3 = sup[s] + off
		var p1: Vector3 = sup[s + 1] + off
		var span: float = Vector2(p0.x, p0.z).distance_to(Vector2(p1.x, p1.z))
		var sub: int = 6
		for t6: int in sub:
			var t: float = float(t6) / float(sub)
			out.append(p0.lerp(p1, t) - Vector3.UP * span * 0.011 * 4.0 * t * (1.0 - t))
	out.append(sup[sup.size() - 1] + off)
	return out


## Câble : prisme triangulaire fin.
func _cable(k: MeshKit, p0: Vector3, p1: Vector3, r: float) -> void:
	var d: Vector3 = (p1 - p0).normalized()
	var u: Vector3 = Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var x: Vector3 = d.cross(u).normalized() * r
	var y: Vector3 = d.cross(x).normalized() * r
	var o: Array[Vector3] = [y, -y * 0.5 + x * 0.866, -y * 0.5 - x * 0.866]
	for i: int in 3:
		var a0: Vector3 = o[i]
		var a1: Vector3 = o[(i + 1) % 3]
		k.quad(p0 + a0, p1 + a0, p1 + a1, p0 + a1, CABLE_COL, MeshKit.KIND_PLAIN, (a0 + a1))


# =============================================================================================
# Transports (sièges, cabines) : un tampon MultiMesh par image
# =============================================================================================

func _loop_at(lp: Dictionary, d: float) -> Array[Vector3]:
	var cum: PackedFloat32Array = lp["cum"]
	var pts: PackedVector3Array = lp["pts"]
	var i: int = clampi(cum.bsearch(d) - 1, 0, pts.size() - 2)
	var seg: float = maxf(cum[i + 1] - cum[i], 0.001)
	var t: float = clampf((d - cum[i]) / seg, 0.0, 1.0)
	return [pts[i].lerp(pts[i + 1], t), (pts[i + 1] - pts[i]) / seg]


static func _put(buf: PackedFloat32Array, i: int, stride: int, b: Basis, o: Vector3) -> void:
	var j: int = i * stride
	buf[j] = b.x.x
	buf[j + 1] = b.y.x
	buf[j + 2] = b.z.x
	buf[j + 3] = o.x
	buf[j + 4] = b.x.y
	buf[j + 5] = b.y.y
	buf[j + 6] = b.z.y
	buf[j + 7] = o.y
	buf[j + 8] = b.x.z
	buf[j + 9] = b.y.z
	buf[j + 10] = b.z.z
	buf[j + 11] = o.z


## Sans neige, les remontées s'arrêtent (sauf l'été avec la luge et les sentiers) ; elles ralentissent avant de se figer.
func _fill_carriers(delta: float) -> void:
	var goal: float = 1.0 if summer < 0.5 or Resort.has(domain, "luge") else 0.0
	_drive = goal if delta <= 0.0 else move_toward(_drive, goal, delta * 0.4)
	_loop_t += delta * _drive
	var lists: Dictionary = {}
	for lp: Dictionary in _loops:
		var length: float = float(lp["len"])
		var spacing: float = float(lp["spacing"])
		var n: int = maxi(1, int(length / spacing))
		var step: float = length / float(n)
		var turn: float = _loop_t * float(lp["speed"]) / step
		var shift: float = (turn - floorf(turn)) * step
		var first: int = int(floorf(turn))
		var up_len: float = float(lp["up_len"])
		var car: String = lp["car"]
		var size: float = minf(float(lp["size"]) * 1.12, 1.2)
		for i: int in n:
			var d: float = float(i) * step + shift
			var r: Array[Vector3] = _loop_at(lp, d)
			var fwd: Vector3 = r[1]
			fwd.y = 0.0
			if fwd.length_squared() < 1e-6:
				continue
			fwd = fwd.normalized()
			var who: int = posmod(i - first, 997)      # le siège garde ses passagers d'un tour d'image à l'autre
			var full: bool = car != "cabine" and d > 6.0 and d < up_len - 5.0 and summer < 0.5 and SimRng.hash2(who, n, 77) % 5 != 0
			var model: String = car + ("_plein" if full else "") + "_l" if car != "cabine" else "cabine_l"
			if not lists.has(model):
				lists[model] = [[] as Array[Transform3D], PackedFloat32Array()]
			(lists[model][0] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP.cross(fwd), Vector3.UP, fwd) * Basis.from_scale(Vector3.ONE * size), r[0]))
			var rows: PackedFloat32Array = lists[model][1]
			rows.append(float(KitLook.OUTFIT_ROW + who % KitLook.OUTFITS.size()) if full else float(lp["row"]))
			lists[model][1] = rows
	for model2: String in ["siege2_l", "siege2_plein_l", "siege4_l", "siege4_plein_l", "cabine_l"]:
		var e: Array = lists.get(model2, [[] as Array[Transform3D], PackedFloat32Array()])
		if _kit.has(model2) or not (e[0] as Array).is_empty():
			_fill_mm(_pool(model2), e[0] as Array[Transform3D], e[1] as PackedFloat32Array)


func _fill_mm(mmi: MultiMeshInstance3D, xf: Array[Transform3D], rows: PackedFloat32Array) -> void:
	var mm: MultiMesh = mmi.multimesh
	if mm.instance_count < xf.size() or mm.instance_count > xf.size() + 64:
		mm.instance_count = xf.size() + 16
	mm.visible_instance_count = xf.size()
	if xf.is_empty():
		return
	var buf: PackedFloat32Array = mm.buffer
	for i: int in xf.size():
		_put(buf, i, 20, xf[i].basis, xf[i].origin)
		_tint(buf, i, rows[i])
	mm.buffer = buf


## Teinte blanche et ligne de palette d'une instance (tampon : 12 transformation, 4 couleur, 4 donnée libre).
static func _tint(buf: PackedFloat32Array, i: int, row: float) -> void:
	var j: int = i * 20 + 12
	for q: int in 4:
		buf[j + q] = 1.0
		buf[j + 4 + q] = 0.0
	buf[j + 4] = row


# =============================================================================================
# Skieurs : descente en courbes, file d'attente aux gares
# =============================================================================================

func _build_skiers() -> void:
	var rng: SimRng = SimRng.new(4711 + domain.pistes.size())
	var total_len: float = 0.0
	for r: Dictionary in _runs:
		total_len += float(r["len"])
	var count: int = _skier_count if _skier_count > 0 else mini(10 + 14 * _runs.size(), 120)
	if _runs.is_empty():
		count = 0
	_sk.resize(count * SK)
	for i: int in count:
		# Piste tirée au prorata de la longueur.
		var pick: float = rng.next_float() * total_len
		var ri: int = 0
		for j: int in _runs.size():
			pick -= float(_runs[j]["len"])
			if pick <= 0.0:
				ri = j
				break
		var diff: int = int(_runs[ri]["diff"])
		_sk[i * SK] = float(ri)
		_sk[i * SK + 1] = rng.next_float() * float(_runs[ri]["len"])
		_sk[i * SK + 2] = rng.next_float() * TAU
		_sk[i * SK + 3] = rng.range_float(0.25, 0.7)
		_sk[i * SK + 4] = rng.range_float(16.0, 30.0) - float(diff) * 2.5
		_sk[i * SK + 5] = rng.range_float(4.5, 7.5) + float(diff) * 0.8
		_sk[i * SK + 6] = rng.range_float(-0.3, 0.3)
	# Files d'attente en serpentin au pied des remontées ouvertes desservant une piste.
	_queue.clear()
	_queue_rows.clear()
	for li: int in domain.lifts.size():
		if not domain.is_open(li) or domain.open_pistes_of(li) == 0:
			continue
		var l: Dictionary = domain.lifts[li]
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		var d2: Vector2 = (b - a).normalized()
		var s2: Vector2 = Vector2(-d2.y, d2.x)
		var g: float = float((KINDS.get(String(l["kind"]), KINDS["teleski"]) as Dictionary)["gauge"])
		var nq: int = 10 if String(l["kind"]) == "teleski" else 14
		for q: int in nq:
			var row: int = q / 5
			var col: int = q % 5
			var x: float = g + 0.3 + (float(col) if row % 2 == 0 else float(4 - col)) * 1.05
			var p2: Vector2 = a + d2 * (9.5 + float(row) * 2.4) + s2 * (x - 2.4)
			var face: Vector3 = Vector3(-d2.x, 0, -d2.y)
			var bas: Basis = Basis(Vector3.UP.cross(face).normalized(), Vector3.UP, face) * Basis.from_scale(Vector3.ONE * SKIER_SCALE)
			_queue.append(Transform3D(bas, Vector3(p2.x, _gy(p2.x, p2.y) + 0.05, p2.y)))
			_queue_rows.append(float(KitLook.OUTFIT_ROW + rng.range_int(0, KitLook.OUTFITS.size() - 1)))
	_fill_mm(_pool("skieur_debout_l"), _queue, _queue_rows)


func _step_skiers(delta: float) -> void:
	var mm: MultiMesh = _pool("skieur_l").multimesh
	var count: int = int(float(_sk.size()) / float(SK))
	if mm.instance_count != count:
		mm.instance_count = count
	if count == 0:
		return
	var buf: PackedFloat32Array = mm.buffer
	var stride: int = 20
	# Skieurs grossis avec la distance de la caméra (lisibles sur un téléphone, réalistes de près).
	var grow: float = 1.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var cp: Vector3 = cam.global_position
		grow = clampf((cp.y - _gy(cp.x, cp.z)) / 110.0, 1.0, 1.9)
	var gs: Basis = Basis.from_scale(Vector3.ONE * grow)
	for i: int in count:
		var o: int = i * SK
		var r: Dictionary = _runs[int(_sk[o])]
		var length: float = float(r["len"])
		var s: float = _sk[o + 1] + delta * _sk[o + 5]
		if s >= length - 2.0:
			s = 0.0
		_sk[o + 1] = s
		var cum: PackedFloat32Array = r["cum"]
		var pts: PackedVector3Array = r["pts"]
		var halves: PackedFloat32Array = r["half"]
		var grads: PackedFloat32Array = r["grad"]
		var path: PackedVector2Array = r["path"]
		var j: int = clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
		var t: float = clampf((s - cum[j]) / maxf(cum[j + 1] - cum[j], 0.001), 0.0, 1.0)
		var c2: Vector2 = path[j].lerp(path[j + 1], t)
		var tan2: Vector2 = (path[j + 1] - path[j]).normalized()
		var n2: Vector2 = Vector2(-tan2.y, tan2.x)
		var half: float = lerpf(halves[j], halves[j + 1], t)
		var per: float = _sk[o + 4]
		var ph: float = s * TAU / per + _sk[o + 2]
		var amp: float = _sk[o + 3] * half * 0.8
		var lat: float = _sk[o + 6] * half + amp * sin(ph)
		lat = clampf(lat, -half * 0.85, half * 0.85)
		var p2: Vector2 = c2 + n2 * lat
		var dlat: float = amp * cos(ph) * TAU / per
		var head2: Vector2 = (tan2 + n2 * dlat).normalized()
		var y: float = lerpf(pts[j].y, pts[j + 1].y, t) + lerpf(grads[j], grads[j + 1], t) * lat
		var fwd: Vector3 = Vector3(head2.x, 0, head2.y)
		var bas: Basis = Basis(Vector3.UP.cross(fwd).normalized(), Vector3.UP, fwd)
		bas = bas * Basis(Vector3.BACK, sin(ph) * 0.35) * Basis.from_scale(Vector3.ONE * SKIER_SCALE)
		_put(buf, i, stride, bas * gs, Vector3(p2.x, y + 0.1, p2.y))
		_tint(buf, i, float(KitLook.OUTFIT_ROW + i % KitLook.OUTFITS.size()))
	mm.buffer = buf


func _process(delta: float) -> void:
	if domain == null:
		return
	refresh()
	_fill_carriers(delta)
	if summer < 0.5:
		_step_skiers(delta)


## Nombre de skieurs affichés (mesures).
func skier_count() -> int:
	return _pool("skieur_l").multimesh.instance_count


# =============================================================================================
# Aperçu pendant un tracé
# =============================================================================================

func clear_preview() -> void:
	_preview_mi.visible = false


## Aperçu d'une remontée : ligne de câble, gares et pylônes en blanc (rouge si impossible).
func preview_lift(kind: String, a: Vector2, b: Vector2, ok: bool) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col: Color = PREVIEW_OK if ok else PREVIEW_BAD
	var d: Vector2 = (b - a).normalized()
	var s: Vector2 = Vector2(-d.y, d.x)
	var n: int = maxi(2, int(a.distance_to(b) / 8.0))
	var tower: float = float(SkiDomain.lift_def(kind)["tower"])
	for i: int in n:
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		var y0: float = _gy(p0.x, p0.y) + tower
		var y1: float = _gy(p1.x, p1.y) + tower
		_pv_quad(st, Vector3(p0.x + s.x * 1.6, y0, p0.y + s.y * 1.6), Vector3(p1.x + s.x * 1.6, y1, p1.y + s.y * 1.6), Vector3(p1.x - s.x * 1.6, y1, p1.y - s.y * 1.6), Vector3(p0.x - s.x * 1.6, y0, p0.y - s.y * 1.6), col)
		var c0: Vector2 = p0 + s * 6.0
		var c1: Vector2 = p1 + s * 6.0
		var c2: Vector2 = p1 - s * 6.0
		var c3: Vector2 = p0 - s * 6.0
		_pv_quad(st, Vector3(c0.x, _gy(c0.x, c0.y) + 0.3, c0.y), Vector3(c1.x, _gy(c1.x, c1.y) + 0.3, c1.y), Vector3(c2.x, _gy(c2.x, c2.y) + 0.3, c2.y), Vector3(c3.x, _gy(c3.x, c3.y) + 0.3, c3.y), Color(col, 0.22))
	for p: Vector2 in [a, b]:
		var y: float = _gy(p.x, p.y)
		for k: int in 4:
			var a0: float = TAU * float(k) / 4.0 + PI * 0.25
			var a1: float = TAU * float(k + 1) / 4.0 + PI * 0.25
			var o0: Vector3 = Vector3(cos(a0), 0, sin(a0)) * 7.0
			var o1: Vector3 = Vector3(cos(a1), 0, sin(a1)) * 7.0
			var base: Vector3 = Vector3(p.x, y, p.y)
			_pv_quad(st, base + o0, base + o1, base + o1 + Vector3.UP * tower, base + o0 + Vector3.UP * tower, Color(col, 0.45))
	st.generate_normals()
	_preview_mi.mesh = st.commit()
	_preview_mi.visible = true


## Aperçu d'une piste tracée automatiquement : bande de la couleur choisie.
func preview_piste(pts: PackedVector2Array, color: int, w: float, ok: bool) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arr: Array = []
	for q: Vector2 in pts:
		arr.append(q)
	var path: PackedVector2Array = StationView.catmull(arr, 6.0)
	var col: Color = Color(TINTS[color].lightened(0.45), 0.42) if ok else Color(PREVIEW_BAD, 0.45)
	var rim: Color = Color(TINTS[color], 0.9) if ok else PREVIEW_BAD
	# Côtés calculés par sommet (tangente moyenne) : bande continue, sans recouvrement aux virages
	# (les quads superposés se doublaient en stries avec la transparence).
	var side: PackedVector2Array = PackedVector2Array()
	for i: int in path.size():
		var t: Vector2 = path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		t = t.normalized()
		side.append(Vector2(-t.y, t.x))
	var hw: float = w * 0.5
	for i: int in path.size() - 1:
		for band: Array in [[-hw + 1.8, hw - 1.8, col], [hw - 1.8, hw, rim], [-hw, -hw + 1.8, rim]]:
			var o0: float = band[0]
			var o1: float = band[1]
			var a0: Vector2 = path[i] + side[i] * o1
			var b0: Vector2 = path[i] + side[i] * o0
			var a1: Vector2 = path[i + 1] + side[i + 1] * o1
			var b1: Vector2 = path[i + 1] + side[i + 1] * o0
			_pv_quad(st, Vector3(a0.x, _gy(a0.x, a0.y) + 0.4, a0.y), Vector3(a1.x, _gy(a1.x, a1.y) + 0.4, a1.y),
				Vector3(b1.x, _gy(b1.x, b1.y) + 0.4, b1.y), Vector3(b0.x, _gy(b0.x, b0.y) + 0.4, b0.y), band[2] as Color)
	_preview_mi.mesh = st.commit()
	_preview_mi.visible = true


static func _pv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)
