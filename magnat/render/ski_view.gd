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
const WOOD_DARK: Color = Color(0.36, 0.23, 0.14)
const SNOW: Color = Color(0.96, 0.96, 0.955)
const ROW_STEP: float = 4.0
const SMOOTH: int = 14             ## passes d'adoucissement du tracé
const ACROSS: Array[float] = [-1.14, -0.97, -0.62, -0.22, 0.22, 0.62, 0.97, 1.14]
const RUN_OUT: float = 14.0
## Réglages par type de remontée. Gares et pylônes sont dessinés pour un demi-écart de 2,6 m et un câble à 4,45 m du quai :
## `size` les met à l'échelle. `gauge` : demi-écart des câbles ; `clear` : dégagement sous le câble ; vitesses en m/s ;
## `slow` : allure en gare des débrayables (0 : pinces fixes) ; `seat` : échelle du siège ; `row` : peinture.
const KINDS: Dictionary = {
	"tire": {"gauge": 1.61, "station_h": 4.0, "clear": 4.0, "spacing": 11.0, "speed": 3.0, "slow": 0.0, "size": 1.0, "head": 0.62, "seat": 1.0, "car": "perche", "station": "gare_tk", "row": 12},
	"tsd": {"gauge": 2.86, "station_h": 4.895, "clear": 6.8, "spacing": 21.0, "speed": 5.4, "slow": 1.1, "size": 1.1, "head": 1.1, "seat": 1.1, "car": "siege6", "station": "gare_ts", "row": 13},
	"teleski": {"gauge": 2.34, "station_h": 4.0, "clear": 5.6, "spacing": 13.0, "speed": 2.7, "slow": 0.0, "size": 0.9, "head": 0.86, "seat": 0.92, "car": "siege2", "station": "gare_ts", "row": 13},
	"telesiege": {"gauge": 2.6, "station_h": 4.45, "clear": 6.4, "spacing": 17.0, "speed": 3.4, "slow": 0.0, "size": 1.0, "head": 1.0, "seat": 1.0, "car": "siege4", "station": "gare_ts", "row": 12},
	"telecabine": {"gauge": 3.0, "station_h": 5.12, "clear": 7.6, "spacing": 34.0, "speed": 5.2, "slow": 0.9, "size": 1.15, "head": 1.15, "seat": 1.12, "car": "cabine", "station": "gare_tc", "row": 12},
}
## Câble : ruban tourné vers la caméra, au moins un pixel de large et d'autant plus fondu qu'il est fin.
const CABLE_SHADER: String = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform vec3 steel = vec3(0.105, 0.115, 0.135);
varying float cover;
varying float across;
void vertex() {
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 s = normalize(cross(d, p) + vec3(1e-6));
	float px = -p.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float want = UV.y;
	float w = max(want, px * 1.15);
	cover = clamp(want / w * 1.7, 0.22, 1.0);
	across = UV.x;
	VERTEX = p + s * UV.x * w * 0.5;
	VERTEX -= normalize(p) * 0.02;
}
void fragment() {
	ALBEDO = steel * (1.0 + 1.3 * smoothstep(0.2, 0.9, across));
	ALPHA = cover;
}
"""

const PISTE_SHADER: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_burley;
// Neige damée : même blanc que le relief, relief du velours et des bosses éclairé par le soleil, bords fondus.
#include "res://render/street/common.gdshaderinc"
uniform float summer = 0.0;
uniform float flood = 0.0;            // piste éclairée, la nuit
uniform sampler2D piste_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;   // tools/make_piste.py
uniform sampler2D snow_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
varying float v_dist;
varying float v_half;
varying float v_lit;
varying float v_diff;
varying float v_steep;
varying vec3 wpos;
void vertex() {
	v_half = abs(UV2.x);
	v_lit = UV2.x < 0.0 ? 1.0 : 0.0;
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
// Bosses : deux semis décalés, de tailles variées ; chaque dôme s'éteint avant le bord de sa case, donc sans arête.
float mogul_layer(vec2 q, float k) {
	vec2 id = floor(q);
	float r = hsh(id + k);
	vec2 f = fract(q) - 0.5 - (vec2(hsh(id + 3.1 + k), hsh(id + 7.7 + k)) - 0.5) * 0.18;
	float d = length(f * vec2(1.0, 0.92)) / mix(0.34, 0.43, r);
	float b = max(0.0, 1.0 - d * d);
	return b * b * (3.0 - 2.0 * b) * mix(0.18, 1.0, r * r);
}
float moguls(float m, float along) {
	// La grille ondule largement : à distance, aucun nid d'abeille.
	vec2 q = vec2(m, along) + 7.0 * (vec2(vnoise(vec2(m, along) / 11.0), vnoise(vec2(along, m) / 13.0 + 5.0)) - 0.5);
	return max(mogul_layer(q / vec2(4.3, 5.1), 0.0), mogul_layer(q / vec2(4.3, 5.1) + 0.5, 13.0));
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
	// Neige damée puis skiée : la même trame lue à deux échelles, mêlées par nappes pour que rien ne se répète à l'œil.
	vec2 q1 = vec2(m / 26.0, along / 52.0);
	vec2 q2 = vec2(m / 26.0 * 0.71 + 0.37, along / 52.0 * 0.71 + 0.19);
	vec4 t1 = texture(piste_tex, q1);
	vec4 t2 = texture(piste_tex, q2);
	vec4 t = mix(t1, t2, smoothstep(0.38, 0.62, n1));
	// Vallonnement du terrain sous la lame : mêmes dunes que la neige vierge, adoucies.
	vec4 big = texture(snow_tex, vec2(g.x * 0.80 - g.y * 0.60, g.x * 0.60 + g.y * 0.80) / 168.0 + 0.31);
	float mog = step(1.5, v_diff) * smoothstep(0.26, 0.46, v_steep) * (v_diff > 2.5 ? 1.0 : 0.65) * (1.0 - smoothstep(0.8, 2.4, fw))
		* smoothstep(0.40, 0.62, fbm(g / 40.0 + 4.0)) * (1.0 - 0.85 * smoothstep(140.0, 380.0, v_dist));
	float dome = mog > 0.01 ? moguls(m, along) : 0.0;
	// Bord : bourrelet poussé par la lame, puis fondu irrégulier dans la neige vierge.
	float wob = (vnoise(vec2(along / 6.0, u > 0.0 ? 3.0 : 9.0)) - 0.5) * 0.10 + (n3 - 0.5) * 0.03;
	float e = abs(u) + wob;
	float bank = smoothstep(0.84, 0.93, e) * (1.0 - smoothstep(0.95, 1.05, e));
	vec3 n = normalize(NORMAL);
	n = bump(n, VERTEX, vec2(m, along), t.rg, 0.92 * (1.0 - 0.6 * mog) * mix(1.0, 0.55, smoothstep(60.0, 300.0, v_dist)));
	vec2 bg = big.rg * 2.0 - 1.0;
	n = normalize(n - (VIEW_MATRIX * vec4(bg.x * 0.80 + bg.y * 0.60, 0.0, bg.y * 0.80 - bg.x * 0.60, 0.0)).xyz * 0.12);
	float berm = smoothstep(0.80, 0.93, abs(u)) * (1.0 - smoothstep(0.93, 1.08, abs(u)));
	// Grandes courbes taillées, lisibles du village : la même trame lue trois fois plus large.
	vec4 arc = texture(piste_tex, vec2(m / 78.0 + 0.13, along / 171.0));
	float carve = smoothstep(0.30, 0.85, arc.a) * (1.0 - mog);
	n = bump(n, VERTEX, vec2(m, along), arc.rg, 0.55 * (1.0 - mog));
	n = relief(n, VERTEX, mog * 0.42 * dome + berm * 0.30);
	NORMAL = n;
	// Même blanc que la neige du relief ; creux bleutés, neige brassée un peu plus mate.
	float cav = t.b * 0.62 + big.b * 0.16 + arc.b * 0.22;
	vec3 col = mix(vec3(0.47, 0.545, 0.665), vec3(0.71, 0.73, 0.76), smoothstep(0.30, 0.60, cav));
	col *= 0.965 + 0.06 * n1;
	col *= mix(vec3(1.0), vec3(0.74, 0.83, 0.97), clamp(t.a * 0.9 + carve * 0.55, 0.0, 1.0));
	col = mix(col, col * vec3(0.80, 0.88, 1.03), mog * (1.0 - dome) * 0.35);
	// Passages de dameuse montants puis descendants : le velours couché dans un sens puis dans l'autre prend la lumière autrement.
	float lane = m / 5.2 + 0.10 * sin(along / 38.0);
	float comb = smoothstep(0.42, 0.50, abs(fract(lane * 0.5) - 0.5) * 2.0 * 0.5 + 0.22) * 2.0 - 1.0;
	col *= (1.0 + 0.085 * comb * (1.0 - mog) * (1.0 - 0.5 * t.a)) * vec3(0.965, 0.98, 1.0);
	col *= 1.0 + 0.22 * bank;
	col *= mix(vec3(1.0), vec3(0.78, 0.86, 0.98), smoothstep(0.70, 0.82, e) * (1.0 - smoothstep(0.82, 0.88, e)) * 0.7);   // ombre au pied du bourrelet
	col = mix(col, col * vec3(0.84, 0.90, 1.0), smoothstep(0.96, 1.05, e) * 0.45);
	// Couleur de la piste : invisible de près (les jalons suffisent), léger filet au loin pour lire le domaine.
	float far = smoothstep(220.0, 700.0, v_dist);
	float bw = max(0.5, v_dist * 0.0016) / v_half;
	float edge = 1.0 - smoothstep(bw * 0.4, bw * 0.6 + fwidth(u), abs(e - 0.93));
	float melt = smoothstep(0.6, 1.0, summer);
	col = mix(col, mix(col, COLOR.rgb, 0.75), edge * far * 0.55 * (1.0 - melt));
	col = mix(col, vec3(0.20, 0.25, 0.08) * (0.8 + 0.5 * n2), melt * 0.92);
	float alpha = (1.0 - smoothstep(0.96, 1.10, e)) * COLOR.a * mix(1.0, 0.55, melt);
	float gl = step(0.990, hsh(floor(g * 18.0) + floor(VIEW.xy * 16.0))) * (1.0 - melt) * (1.0 - smoothstep(30.0, 110.0, v_dist));
	ALBEDO = col * clouds_on(g) * near_ao(g);
	EMISSION = ALBEDO * lamp_on(wpos.xz);
	// Projecteurs des mâts : flaques ovales, plus vives du côté du mât.
	vec2 pool = vec2((u - 0.35) * 1.05, (fract(along / 44.0) - 0.5) * 2.1);
	EMISSION += ALBEDO * vec3(1.0, 0.92, 0.78) * v_lit * flood * (0.14 + 0.80 * exp(-dot(pool, pool) * 1.25));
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
var carrier_mat: ShaderMaterial    ## sièges et cabines
var skier_mat: ShaderMaterial      ## matière du kit, tirée devant la neige damée
var piste_mat: ShaderMaterial
var summer: float = 0.0
var _ver: int = -1
var _pistes_mi: MeshInstance3D
var _props_mi: MeshInstance3D
var _lifts_mi: MeshInstance3D
var _preview_mi: MeshInstance3D
var _cable_mi: MeshInstance3D
var _mound_mi: MeshInstance3D
var edge: PisteEdge
## Terre-pleins des gares : {o: centre, f: axe vers la ligne, r: Rect2 local, y, reach}. Le sol du domaine (_gy) les épouse.
var _pads: Array[Dictionary] = []
var lift_keys: Array[String] = []  ## gares et pylônes posés dans view.houses
var _kit: Dictionary = {}          ## modèle -> MultiMeshInstance3D (gares, pylônes, transports, skieurs, enneigeurs)
## Boucle de câble de chaque remontée ouverte : {kind, pts, cum, len, up_len, spacing, speed}
var _loops: Array[Dictionary] = []
var _loop_t: float = 0.0
var pulled_v: PackedFloat32Array = PackedFloat32Array()
var pulled: Array[Transform3D] = []   ## skieurs tirés par une perche (téléskis), dessinés par SkierField
var _drive: float = 1.0   ## allure des remontées, 0 à l'arrêt
## Tracés des pistes ouvertes (pour les skieurs) : {pts: PackedVector3Array (centre), cum, len, half, grad, diff}
var _runs: Array[Dictionary] = []
var skiers: SkierField
var front_keys: Array[String] = []      ## bâtiments du front de neige (SnowFront)
var front_spots: Dictionary = {}
var front_mi: MeshInstance3D
var _boxes: Array[Rect2] = []      ## emprise de chaque couloir (piste ou remontée), pour la forêt
var _corr: Array[Dictionary] = []  ## {path: PackedVector2Array, half: float}
var _skier_count: int = 0


func setup(v: StationView, dom: SkiDomain, mat: ShaderMaterial, count: int) -> void:
	view = v
	domain = dom
	building_mat = mat
	_skier_count = count
	skier_mat = view.kit_mat.duplicate() as ShaderMaterial
	skier_mat.set_shader_parameter("pull", 1.0)
	carrier_mat = view.kit_mat.duplicate() as ShaderMaterial
	piste_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = PISTE_SHADER
	piste_mat.shader = sh
	piste_mat.set_shader_parameter("piste_tex", load("res://assets/street/piste.webp") as Texture2D)
	piste_mat.set_shader_parameter("snow_tex", load("res://assets/street/neige.webp") as Texture2D)
	_pistes_mi = _new_mi(false)
	_props_mi = _new_mi(true)
	_lifts_mi = _new_mi(true)
	_mound_mi = _new_mi(false)
	_cable_mi = _new_mi(false)
	var cm: ShaderMaterial = ShaderMaterial.new()
	var cs: Shader = Shader.new()
	cs.code = CABLE_SHADER
	cm.shader = cs
	_cable_mi.material_override = cm
	edge = PisteEdge.new()
	add_child(edge)
	edge.setup(self)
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
	skiers = SkierField.new()
	add_child(skiers)
	skiers.setup(self)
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
		var mi: MultiMeshInstance3D = kit_mm(model, skier_mat if model.begins_with("skieur") or model.begins_with("surf") or model.begins_with("dameuse") else (carrier_mat if model.begins_with("siege") or model.begins_with("cabine") or model == "perche" else view.kit_mat))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_kit[model] = mi
	return _kit[model] as MultiMeshInstance3D


## Pièce fixe (gare, pylône, enneigeur, engin garé) : confiée au champ d'objets du village, qui règle le détail et les ombres.
func _fix(model: String, xf: Transform3D, row: float, radius: float) -> void:
	var key: String = "ski_%d" % lift_keys.size()
	view.houses.put(key, model, xf, Color(row, 0.35, 0.3, 0.0), radius)
	lift_keys.append(key)


## Hauteur exacte de la surface affichée du relief (mêmes facettes que le maillage du terrain).
func _gy(x: float, z: float) -> float:
	return maxf(view.surface_height(x, z), _pad_y(x, z))


## Hauteur des terre-pleins de gare : plateau, puis talus de neige.
func _pad_y(x: float, z: float) -> float:
	var y: float = -INF
	for p: Dictionary in _pads:
		var o: Vector2 = p["o"]
		var w: Vector2 = Vector2(x, z) - o
		if w.length_squared() > float(p["reach"]):
			continue
		var f: Vector2 = p["f"]
		var r: Rect2 = p["r"]
		var q: Vector2 = Vector2(w.x * f.y - w.y * f.x, w.dot(f))
		var d: float = q.distance_to(q.clamp(r.position, r.end))
		y = maxf(y, float(p["y"]) - 0.62 * (sqrt(d * d + 4.0) - 2.0))
	return y


## Place des gares, avant tout le reste : pistes, skieurs et files se posent dessus.
func _build_pads() -> void:
	_pads.clear()
	for l: Dictionary in domain.lifts:
		var cfg: Dictionary = KINDS.get(String(l["kind"]), KINDS["teleski"])
		var sz: float = cfg["size"]
		var hall: bool = String(cfg["station"]) == "gare_tc"
		var small: bool = String(cfg["station"]) == "gare_tk"
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		for top: bool in [false, true]:
			var at: Vector2 = b if top else a
			var f: Vector2 = (a - b).normalized() if top else (b - a).normalized()
			var hw: float = (7.6 if hall else (3.0 if small else 5.6)) * sz
			var r: Rect2 = Rect2(-hw, -5.0 * sz, hw * 2.0, (6.5 if small else 14.2) * sz)
			if not top:
				r = r.expand(Vector2(0.0, (-8.5 if small else -14.0) * sz))
			# Le quai se cale entre l'amont et l'aval : un peu entaillé d'un côté, en remblai de l'autre.
			var g0: float = view.surface_height(at.x, at.y)
			var hi: float = g0
			for v: float in [r.position.y, r.end.y]:
				hi = maxf(hi, view.surface_height(at.x + f.x * v, at.y + f.y * v))
			_pads.append({"o": at - f, "f": f, "r": r, "y": g0 + minf((hi - g0) * 0.55, 2.4) + 0.06, "reach": pow(maxf(r.size.x, r.size.y) + 26.0, 2.0)})


func _build_mounds() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base: int = 0
	for p: Dictionary in _pads:
		var o: Vector2 = p["o"]
		var f: Vector2 = p["f"]
		var x: Vector2 = Vector2(f.y, -f.x)
		var r: Rect2 = (p["r"] as Rect2).grow(22.0)
		var nx: int = int(r.size.x / 1.9)
		var nz: int = int(r.size.y / 1.9)
		var above: PackedFloat32Array = PackedFloat32Array()
		var pts: PackedVector3Array = PackedVector3Array()
		for j: int in nz + 1:
			for i: int in nx + 1:
				var l: Vector2 = r.position + r.size * Vector2(float(i) / float(nx), float(j) / float(nz))
				var w: Vector2 = o + x * l.x + f * l.y
				var t: float = view.surface_height(w.x, w.y)
				var h: float = _pad_y(w.x, w.y)
				above.append(h - t)
				pts.append(Vector3(w.x, maxf(h, t - 0.5), w.y))
		for j2: int in nz + 1:
			for i2: int in nx + 1:
				var c: int = j2 * (nx + 1) + i2
				var dx: Vector3 = pts[mini(c + 1, j2 * (nx + 1) + nx)] - pts[maxi(c - 1, j2 * (nx + 1))]
				var dz: Vector3 = pts[mini(c + nx + 1, pts.size() - 1) if j2 < nz else c] - pts[c - nx - 1 if j2 > 0 else c]
				var n: Vector3 = dx.cross(dz).normalized()
				st.set_normal(n if n.y > 0.0 else -n)
				st.set_color(Color(0.98, 0.98, 0.98))
				st.add_vertex(pts[c])
		for j3: int in nz:
			for i3: int in nx:
				var q: int = j3 * (nx + 1) + i3
				if maxf(maxf(above[q], above[q + 1]), maxf(above[q + nx + 1], above[q + nx + 2])) < -0.25:
					continue
				var flip: bool = (pts[q + 1] - pts[q]).cross(pts[q + nx + 1] - pts[q]).y > 0.0
				for e: int in ([0, 1, 2, 1, 3, 2] if flip else [0, 2, 1, 1, 2, 3]):
					st.add_index(base + q + [0, 1, nx + 1, nx + 2][e])
		base += (nx + 1) * (nz + 1)
	_mound_mi.mesh = st.commit() if base > 0 else null
	if base > 0:
		_mound_mi.mesh.surface_set_material(0, view.terrain_mat)


func refresh() -> void:
	if domain != null and domain.version != _ver:
		rebuild()


func set_summer(v: float) -> void:
	summer = v
	piste_mat.set_shader_parameter("summer", smoothstep(0.15, 0.55, v))
	_props_mi.visible = v < 0.5
	edge.set_summer(v)
	for model: String in _kit:
		if model.begins_with("skieur") or model.begins_with("surf") or model.contains("_plein"):
			(_kit[model] as MultiMeshInstance3D).visible = v < 0.5
	skiers.visible = v < 0.5


func rebuild() -> void:
	_ver = domain.version
	for old: String in lift_keys:
		view.houses.remove(old)
	lift_keys.clear()
	_build_pads()
	_build_pistes()
	_build_lifts()
	_build_mounds()
	edge.build()
	SnowFront.build(self)
	skiers.rebuild()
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
	# La neige damée déborde un peu l'arrivée : elle s'arrondit et se perd sur le front de neige, sans coupure nette.
	var n: int = pts.size()
	if n > 1:
		arr.append(pts[n - 1] + (pts[n - 1] - pts[n - 2]).normalized() * RUN_OUT)
	var path: PackedVector2Array = StationView.catmull(arr, ROW_STEP)
	# Lissage : les virages s'arrondissent comme sous la lame d'une dameuse, sans bouger le départ ni l'arrivée.
	for r: int in SMOOTH:
		var was: PackedVector2Array = path.duplicate()
		for i: int in range(1, path.size() - 1):
			path[i] = was[i] * 0.5 + (was[i - 1] + was[i + 1]) * 0.25
	return path


func _build_pistes() -> void:
	_boxes.clear()
	_corr.clear()
	_runs.clear()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var props: MeshKit = MeshKit.new()
	var base: int = 0
	var lit_run: int = -1
	var opened: int = 0
	for q0: int in domain.pistes.size():
		if domain.piste_open(q0):
			opened += 1
			lit_run = q0 if lit_run < 0 else lit_run
	lit_run = lit_run if opened > 1 else -1          # même règle que night_run()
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
		var total: float = 0.0
		for i0: int in range(1, n):
			total += path[i0].distance_to(path[i0 - 1])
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
			half *= lerpf(0.55, 1.0, smoothstep(0.0, 34.0, along))
			var out: float = clampf((along - total + RUN_OUT) / RUN_OUT, 0.0, 1.0)
			half *= sqrt(1.0 - 0.80 * out * out)
			var melt: float = smoothstep(0.0, 12.0, along) * (1.0 - smoothstep(0.45, 1.0, out))
			halves.append(half)
			var j0: int = maxi(i - 2, 0)
			var j1: int = mini(i + 2, n - 1)
			var dd: float = maxf(path[j0].distance_to(path[j1]), 1.0)
			var steep: float = clampf((Terrain.height(path[j0].x, path[j0].y) - Terrain.height(path[j1].x, path[j1].y)) / dd, 0.0, 0.99)
			for u: float in ACROSS:
				var q: Vector2 = c + nrm * u * half
				st.set_color(Color(tint, (1.0 if open else 0.5) * melt))
				st.set_normal(Terrain.normal(q.x, q.y))
				st.set_uv(Vector2(u, along))
				st.set_uv2(Vector2(-half if pi == lit_run else half, float(diff) + steep))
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
			_runs.append({"pts": centers, "cum": cum, "len": along - RUN_OUT, "half": halves, "grad": grads, "diff": diff, "path": path, "lift": int(p["lift"]), "name": String(p["name"])})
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


# =============================================================================================
# Remontées
# =============================================================================================

func _build_lifts() -> void:
	_loops.clear()
	var k: MeshKit = MeshKit.new()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in domain.lifts.size():
		var l: Dictionary = domain.lifts[i]
		_add_corridor(PackedVector2Array([l["a"] as Vector2, l["b"] as Vector2]), 6.0)
		_build_lift(k, st, i, l, domain.lift_progress(i), domain.is_open(i))
	_set_kit(_lifts_mi, k)
	_cable_mi.mesh = st.commit() if not _loops.is_empty() else null
	_fill_carriers(0.0)


## Gares, pylônes et câble d'une remontée (chantier : les pylônes montent au fil des jours).
func _build_lift(k: MeshKit, st: SurfaceTool, idx: int, l: Dictionary, progress: float, open: bool) -> void:
	var kind: String = l["kind"]
	var a: Vector2 = l["a"]
	var b: Vector2 = l["b"]
	var cfg: Dictionary = KINDS.get(kind, KINDS["teleski"])
	var g: float = float(cfg["gauge"])
	var sh: float = float(cfg["station_h"])
	var size: float = float(cfg["size"])
	var row: float = float(cfg["row"])
	var dir2: Vector2 = (b - a).normalized()
	var dir: Vector3 = Vector3(dir2.x, 0.0, dir2.y)
	var side: Vector3 = Vector3.UP.cross(dir)          # brin montant, côté embarquement des gares
	var pa: Dictionary = _pads[idx * 2]
	var pb: Dictionary = _pads[idx * 2 + 1]
	var ga: Vector3 = Vector3(a.x, float(pa["y"]), a.y) - dir
	var gb: Vector3 = Vector3(b.x, float(pb["y"]), b.y) + dir
	var wa: Vector3 = ga + Vector3.UP * sh
	var wb: Vector3 = gb + Vector3.UP * sh
	# Pylônes réguliers, à hauteur constante au-dessus du sol, relevés là où le câble frôlerait la pente.
	var length: float = a.distance_to(b)
	var spacing: float = float(SkiDomain.lift_def(kind)["spacing"])
	var tower: float = float(SkiDomain.lift_def(kind)["tower"])
	var nsp: int = maxi(1, roundi(length / spacing))
	var sup: PackedVector3Array = PackedVector3Array([wa])
	for i: int in range(1, nsp):
		var q: Vector2 = a.lerp(b, float(i) / float(nsp))
		sup.append(Vector3(q.x, _gy(q.x, q.y) + tower, q.y))
	# Un dernier pylône juste devant chaque gare : le câble y arrive à plat, comme sur les vraies lignes.
	if String(cfg["station"]) != "gare_tk":
		for top: bool in [false, true]:
			var w: Vector2 = (b - dir2 * 13.0 * size) if top else (a + dir2 * 14.0 * size)
			var v: Vector3 = Vector3(w.x, (wb.y if top else wa.y) + 0.10, w.y)
			if v.y - _gy(w.x, w.y) < float(cfg["clear"]) * 0.80:
				v.y = _gy(w.x, w.y) + float(cfg["clear"]) * 0.80
			if top:
				if sup.size() > 1 and Vector2(sup[-1].x, sup[-1].z).distance_to(w) < 22.0:
					sup.remove_at(sup.size() - 1)
				sup.append(v)
			else:
				if sup.size() > 1 and Vector2(sup[1].x, sup[1].z).distance_to(w) < 22.0:
					sup.remove_at(1)
				sup.insert(1, v)
	sup.append(wb)
	var clear: float = float(cfg["clear"])
	for _it: int in 3:
		for s: int in range(1, sup.size() - 2):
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
				if s + 1 < sup.size() - 2:
					sup[s + 1] = sup[s + 1] + Vector3.UP * need
				if s > 1:
					sup[s] = sup[s] + Vector3.UP * need * 0.5
	var built: int = sup.size() - 2 if progress >= 1.0 else int(float(sup.size() - 2) * clampf(progress * 1.25, 0.0, 1.0))
	var turn: Basis = Basis(Vector3.UP, atan2(dir.x, dir.z))
	var hz: float = float(cfg["head"])
	for i2: int in range(1, sup.size() - 1):
		if i2 > built:
			break
		var top3: Vector3 = sup[i2]
		var foot: float = _gy(top3.x, top3.z)
		_fix("pylone_mat", Transform3D(turn * Basis.from_scale(Vector3(hz, top3.y - 0.8 * hz - foot, hz)), Vector3(top3.x, foot, top3.z)), row, top3.y - foot)
		_fix("pylone_pied", Transform3D(turn * Basis.from_scale(Vector3.ONE * hz), Vector3(top3.x, foot, top3.z)), row, 3.0)
		_fix("pylone_tete", Transform3D(turn * Basis.from_scale(Vector3(g / 2.6, hz, hz)), top3 + Vector3.UP * 0.225 * hz), row, 4.0)
	if progress >= 0.45:
		for e: Array in [[ga, dir], [gb, -dir]]:
			var fw: Vector3 = e[1]
			var at: Vector3 = e[0]
			var face: Basis = Basis(Vector3.UP, atan2(fw.x, fw.z)) * Basis.from_scale(Vector3.ONE * size)
			_fix(String(cfg["station"]), Transform3D(face, at), row, 11.0)
			if String(cfg["station"]) != "gare_tk" and e[0] == ga:
				_fix("file_ts", Transform3D(face, at), row, 9.0)
			if String(cfg["station"]) == "gare_ts":      # poste du conducteur, côté retour, face au quai
				var cab: Vector3 = at - Vector3.UP.cross(fw) * (7.9 * size + 0.6) + fw * 1.0
				cab.y = _gy(cab.x, cab.z) + 0.1
				_fix("cabane", Transform3D(Basis(Vector3.UP, atan2(fw.x, fw.z)) * Basis(Vector3.UP, 0.5), cab), row, 4.0)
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
	var loop: PackedVector3Array = PackedVector3Array()
	loop.append_array(up)
	var up_n: int = loop.size()
	for j2: int in range(1, 12):
		var ang: float = PI * float(j2) / 12.0
		loop.append(wb + side * g * cos(ang) + dir * g * sin(ang))
	loop.append_array(_strand(rev, -side * g))
	for j3: int in range(1, 12):
		var ang2: float = PI * float(j3) / 12.0
		loop.append(wa - side * g * cos(ang2) - dir * g * sin(ang2))
	loop.append(loop[0])
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	for j4: int in range(1, loop.size()):
		cum.append(cum[j4 - 1] + loop[j4].distance_to(loop[j4 - 1]))
	_cable(st, loop, 0.075 if String(cfg["station"]) == "gare_tk" else 0.11)
	var lp: Dictionary = {"kind": kind, "pts": loop, "cum": cum, "len": cum[cum.size() - 1], "up_len": cum[up_n - 1], "lift": idx, "gauge": g,
		"spacing": float(cfg["spacing"]), "speed": float(cfg["speed"]), "car": cfg["car"], "row": cfg["row"], "size": size, "seat": cfg["seat"], "a": a, "b": b, "dir": dir, "side": side, "ga": ga, "gb": gb}
	_pace(lp, float(cfg["slow"]))
	_loops.append(lp)


## Horaire du câble : à quel instant un siège passe à chaque mètre. Les débrayables ralentissent en gare pour embarquer.
func _pace(lp: Dictionary, slow: float) -> void:
	var length: float = lp["len"]
	var up_len: float = lp["up_len"]
	var v: float = lp["speed"]
	var zone: float = 9.0 * float(lp["size"])
	var arc: float = PI * float(lp["gauge"])
	var tm: PackedFloat32Array = PackedFloat32Array([0.0])
	var n: int = ceili(length)
	for i: int in n:
		var d: float = (float(i) + 0.5) * length / float(n)
		var sp: float = v
		if slow > 0.0:
			# Distance à la poulie la plus proche, le long du câble.
			var off: float = minf(minf(d, absf(d - up_len)), minf(absf(d - up_len - arc), absf(length - arc - d)))
			if (d > up_len and d < up_len + arc) or d > length - arc:
				off = 0.0
			sp = lerpf(slow, v, smoothstep(0.30, 1.0, off / zone))
		tm.append(tm[i] + length / float(n) / sp)
	lp["tm"] = tm
	lp["period"] = tm[n]
	lp["n"] = maxi(2, int(tm[n] * v / float(lp["spacing"])))
	lp["t_off"] = when_at(lp, up_len - 3.5 * float(lp["size"]))


## Instant où un transport parti de la gare aval passe à la distance `d`.
func when_at(lp: Dictionary, d: float) -> float:
	var tm: PackedFloat32Array = lp["tm"]
	var u: float = clampf(d / float(lp["len"]), 0.0, 1.0) * float(tm.size() - 1)
	var i: int = mini(int(u), tm.size() - 2)
	return lerpf(tm[i], tm[i + 1], u - float(i))


func _dist_at(lp: Dictionary, t: float) -> float:
	var tm: PackedFloat32Array = lp["tm"]
	var i: int = clampi(tm.bsearch(t) - 1, 0, tm.size() - 2)
	return (float(i) + clampf((t - tm[i]) / maxf(tm[i + 1] - tm[i], 1e-5), 0.0, 1.0)) * float(lp["len"]) / float(tm.size() - 1)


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


## Ruban du câble : la largeur est donnée au shader, qui l'ouvre face à la caméra.
func _cable(st: SurfaceTool, pts: PackedVector3Array, w: float) -> void:
	for i: int in pts.size() - 1:
		var n0: Vector3 = (pts[i + 1] - pts[maxi(i - 1, 0)]).normalized()
		var n1: Vector3 = (pts[mini(i + 2, pts.size() - 1)] - pts[i]).normalized()
		for c: Array in [[0, -1.0], [1, -1.0], [1, 1.0], [0, -1.0], [1, 1.0], [0, 1.0]]:
			st.set_normal(n0 if int(c[0]) == 0 else n1)
			st.set_uv(Vector2(float(c[1]), w))
			st.add_vertex(pts[i + int(c[0])])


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


## Lecture seule pour la caméra de film (ui/ski_film.gd).
func loops() -> Array[Dictionary]:
	return _loops


func runs() -> Array[Dictionary]:
	return _runs


func loop_at(lp: Dictionary, d: float) -> Array[Vector3]:
	return _loop_at(lp, d)


## Piste ouverte en nocturne : la première, dès que la station en compte deux. -1 : tout ferme à la nuit.
func night_run() -> int:
	return 0 if _runs.size() > 1 else -1


func is_night() -> bool:
	return view != null and view.cycle != null and view.cycle.night > PisteEdge.NIGHT_IN


## Position du brin montant à la distance `z` devant la poulie d'une gare (aval ou amont).
func berth(lp: Dictionary, top: bool, z: float) -> Vector3:
	var dir: Vector3 = lp["dir"]
	var side: Vector3 = lp["side"]
	var c: Vector3 = (lp["gb"] as Vector3) - dir * z if top else (lp["ga"] as Vector3) + dir * z
	c += side * float(lp["gauge"])
	return Vector3(c.x, _gy(c.x, c.z), c.z)


func ground(x: float, z: float) -> float:
	return _gy(x, z)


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
	pulled.clear()
	pulled_v.clear()
	for u: String in ["night", "lit", "cover"]:
		carrier_mat.set_shader_parameter(u, view.kit_mat.get_shader_parameter(u))
		skier_mat.set_shader_parameter(u, view.kit_mat.get_shader_parameter(u))
	var near: bool = skiers.near_real        # film : sièges proches en détail complet
	var eye: Vector3 = _eye()
	for lp: Dictionary in _loops:
		var n: int = int(lp["n"])
		var step: float = float(lp["period"]) / float(n)
		var turn: float = _loop_t / step
		var shift: float = (turn - floorf(turn)) * step
		var first: int = int(floorf(turn))
		var up_len: float = float(lp["up_len"])
		var car: String = lp["car"]
		var size: float = float(lp["seat"])
		var on: float = 0.9 * float(lp["size"])
		var off: float = up_len - 3.5 * float(lp["size"])
		for i: int in n:
			var d: float = _dist_at(lp, float(i) * step + shift)
			var r: Array[Vector3] = _loop_at(lp, d)
			var fwd: Vector3 = r[1]
			var pace: float = (_dist_at(lp, minf(float(i) * step + shift + 0.25, float(lp["period"]))) - d) * 4.0
			var climb: float = r[1].y * pace
			fwd.y = 0.0
			pace *= fwd.length()
			if fwd.length_squared() < 1e-6:
				continue
			fwd = fwd.normalized()
			var who: int = posmod(i - first, 997)      # le siège garde ses passagers d'un tour d'image à l'autre
			var taken: bool = d > on and d < off and summer < 0.5 and SimRng.hash2(who, n, 77) % 5 != 0
			if car == "perche":
				_perche(lists, lp, r[0], fwd, taken, pace, climb)
				continue
			var full: bool = car != "cabine" and taken
			var far2: float = eye.distance_squared_to(r[0])
			var low: String = "" if far2 < (3600.0 if near or view.quality == 2 else 700.0) else ("_l" if far2 < 8100.0 else "_x")
			if car == "cabine":     # peu nombreuses et bien visibles : les dorures et la neige du toit se gardent plus loin
				low = "" if far2 < 6400.0 else ("_l" if far2 < 48400.0 else "_x")
			var model: String = car + ("_plein" if full else "") + low
			if not lists.has(model):
				lists[model] = [[] as Array[Transform3D], PackedFloat32Array()]
			# Balancement : à peine visible en ligne, un peu plus à la sortie d'une gare.
			var sway: float = (0.012 + 0.03 * smoothstep(14.0, 0.0, minf(absf(d - 12.0), absf(d - up_len - 14.0)))) * sin(_loop_t * 1.9 + float(who) * 2.1) * _drive
			var bas: Basis = Basis(Vector3.UP.cross(fwd), Vector3.UP, fwd) * Basis(Vector3.BACK, sway) * Basis(Vector3.RIGHT, sway * 0.7)
			(lists[model][0] as Array[Transform3D]).append(Transform3D(bas * Basis.from_scale(Vector3.ONE * size), r[0]))
			var rows: PackedFloat32Array = lists[model][1]
			rows.append(coded(float(KitLook.OUTFIT_ROW + who % KitLook.OUTFITS.size()) if full else float(lp["row"]), pace / size, climb / size))
			lists[model][1] = rows
	for model2: String in _kit:
		if (model2.begins_with("siege") or model2.begins_with("cabine") or model2 == "perche") and not lists.has(model2):
			lists[model2] = [[] as Array[Transform3D], PackedFloat32Array()]
	for model3: String in lists:
		_fill_mm(_pool(model3, not model3.ends_with("_x") and model3 != "perche"), lists[model3][0] as Array[Transform3D], lists[model3][1] as PackedFloat32Array)


## Perche de téléski : tendue jusqu'à la taille du skieur qu'elle tire, rentrée quand elle est libre.
func _perche(lists: Dictionary, lp: Dictionary, at: Vector3, fwd: Vector3, busy: bool, pace: float, climb: float) -> void:
	if not lists.has("perche"):
		lists["perche"] = [[] as Array[Transform3D], PackedFloat32Array()]
	var gy: float = _gy(at.x, at.z)
	var drop: float = clampf(at.y - gy - 0.75, 1.5, 9.0) if busy else 1.7
	(lists["perche"][0] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP.cross(fwd), Vector3.UP * drop, fwd), at))
	var rows: PackedFloat32Array = lists["perche"][1]
	rows.append(coded(float(lp["row"]), pace, climb / drop))
	lists["perche"][1] = rows
	if busy:
		var ahead: Vector3 = at + fwd * 2.0
		var f: Vector3 = Vector3(fwd.x, (_gy(ahead.x, ahead.z) - gy) * 0.5, fwd.z).normalized()
		var x: Vector3 = Vector3.UP.cross(f).normalized()
		pulled_v.append(pace)
		pulled.append(Transform3D(Basis(x, f.cross(x), f), Vector3(at.x, gy + 0.06, at.z)))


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
	if row >= 128.0:
		var c: int = int(row)
		buf[j + 4] = float(c & 127)
		buf[j + 6] = float(((c >> 14) & 255) - 128) / 16.0
		buf[j + 7] = float((c >> 7) & 127) / 8.0


## Ligne de palette, vitesse vers l'avant et vitesse verticale (repère du modèle) réunies dans un seul nombre.
static func coded(row: float, ahead: float, rise: float) -> float:
	return float(int(row) | (clampi(roundi(ahead * 8.0), 0, 127) << 7) | (clampi(roundi(rise * 16.0) + 128, 0, 255) << 14))


# =============================================================================================
# Skieurs : render/skiers.gd
# =============================================================================================

## Skieurs par jour en ce moment ; -1 pour un domaine établi, toujours fréquenté (Val Sorbier).
func riders_now() -> int:
	if _skier_count > 0 or view == null or view.game == null or view.game.city == null:
		return -1
	return int(Resort.month_result(domain, view.game.city, view.game.month_index())["riders"])


func has_school() -> bool:
	return Resort.has(domain, "school")


var _beat: int = 0
var _wait_c: float = 0.0
var _wait_s: float = 0.0


func _eye() -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else Vector3(0.0, 200.0, 0.0)


func _process(delta: float) -> void:
	if domain == null:
		return
	refresh()
	# De loin, un calcul sur deux ou trois suffit : sièges et skieurs passent à tour de rôle.
	_beat += 1
	_wait_c += delta
	_wait_s += delta
	var every: int = 1
	if not skiers.near_real:
		var d: float = _eye().distance_to(Vector3(0.0, 0.0, -260.0))
		every = (2 if d < 420.0 else 3) + (1 if view.quality < 2 else 0)
	if _beat % every == 0:
		_fill_carriers(_wait_c)
		_wait_c = 0.0
	if summer < 0.5 and _beat % every == every / 2:
		skiers.step(_wait_s)
		edge.step(_wait_s, _eye())
		_wait_s = 0.0
	# Entre deux calculs, le shader prolonge le mouvement : sièges et skieurs glissent à chaque image, même sur téléphone.
	carrier_mat.set_shader_parameter("lead", clampf(_wait_c * _drive, 0.0001, 0.2))
	skier_mat.set_shader_parameter("lead", clampf(_wait_s, 0.0001, 0.2))


## Nombre de skieurs affichés (mesures).
func skier_count() -> int:
	return skiers.active


# =============================================================================================
# Aperçu pendant un tracé
# =============================================================================================

func clear_preview() -> void:
	_preview_mi.visible = false


## Aperçu d'une remontée : ligne de câble, gares et pylônes en blanc (rouge si impossible).
func preview_lift(kind: String, a: Vector2, b: Vector2, ok: bool) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pv_lift(st, kind, a, b, ok)
	st.generate_normals()
	_preview_mi.mesh = st.commit()
	_preview_mi.visible = true


## Aperçu de tout un niveau de station : ses remontées et ses pistes, posées sur la montagne.
func preview_plan(plan: Array[Dictionary], pistes: Array[Dictionary]) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Dictionary in pistes:
		_pv_piste(st, p["pts"] as PackedVector2Array, int(p["color"]), float(p["w"]), true)
	for l: Dictionary in plan:
		_pv_lift(st, String(l["kind"]), l["a"] as Vector2, l["b"] as Vector2, true)
	_preview_mi.mesh = st.commit()
	_preview_mi.visible = true


func _pv_lift(st: SurfaceTool, kind: String, a: Vector2, b: Vector2, ok: bool) -> void:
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


## Aperçu d'une piste tracée automatiquement : bande de la couleur choisie.
func preview_piste(pts: PackedVector2Array, color: int, w: float, ok: bool) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pv_piste(st, pts, color, w, ok)
	_preview_mi.mesh = st.commit()
	_preview_mi.visible = true


func _pv_piste(st: SurfaceTool, pts: PackedVector2Array, color: int, w: float, ok: bool) -> void:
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


static func _pv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)
