class_name SkiView
extends Node3D
## Domaine skiable à l'écran (Val Sorbier et Hameau) : pistes damées, balisage, remontées modelées et animées,
## skieurs. Lit un SkiDomain (sim/ski.gd) sans jamais l'écrire ; se reconstruit quand domain.version change.
## Techniques reprises d'Altitude (render/pistes, render/lifts, render/skiers) : ruban qui colle aux facettes du
## relief et décalé en profondeur vers la caméra, velours de dameuse et traces dans le shader, liseré discret de
## la couleur, câbles en chaînette, transports et skieurs en MultiMesh (un tampon par image).
##
## Appels de dessin : pistes 1 (transparent), balisage et remontées 2 (+ ombres), sièges / cabines / perches 4,
## skieurs 1, aperçu 1 (seulement pendant un tracé).

const TINTS: Array[Color] = [Color(0.15, 0.62, 0.30), Color(0.13, 0.42, 0.86), Color(0.86, 0.15, 0.15), Color(0.07, 0.07, 0.09)]
const FLUO: Color = Color(1.0, 0.52, 0.08)
const STEEL: Color = Color(0.45, 0.51, 0.58)
const STEEL_DARK: Color = Color(0.22, 0.25, 0.30)
const CABLE_COL: Color = Color(0.12, 0.125, 0.14)
const CONCRETE: Color = Color(0.70, 0.69, 0.66)
const WOOD: Color = Color(0.50, 0.32, 0.19)
const WOOD_DARK: Color = Color(0.36, 0.23, 0.14)
const ACCENT: Color = Color(0.70, 0.16, 0.14)
const BELT: Color = Color(0.17, 0.19, 0.22)
const SNOW: Color = Color(0.96, 0.96, 0.955)
const GLASS: Color = Color(0.62, 0.76, 0.86)
const SEAT_COL: Color = Color(0.20, 0.24, 0.34)
const CABIN_COL: Color = Color(0.78, 0.13, 0.13)
const PANTS: Color = Color(0.17, 0.19, 0.25)
const SKIN: Color = Color(0.92, 0.74, 0.60)
const SKI_COL: Color = Color(0.20, 0.21, 0.26)
const JACKETS: Array[Color] = [Color(0.78, 0.13, 0.14), Color(0.12, 0.30, 0.62), Color(0.95, 0.70, 0.14), Color(0.13, 0.52, 0.40),
	Color(0.94, 0.94, 0.92), Color(0.42, 0.28, 0.58), Color(0.10, 0.62, 0.78), Color(0.13, 0.13, 0.15), Color(0.93, 0.40, 0.55),
	Color(0.98, 0.45, 0.10)]
const SKIER_SCALE: float = 1.5
const ROW_STEP: float = 5.0
const ACROSS: Array[float] = [-1.12, -0.97, -0.62, -0.22, 0.22, 0.62, 0.97, 1.12]
const POLE_STEP: float = 24.0
## Réglages par type de remontée : demi-écart des câbles, hauteur du câble en gare, dégagement sous le câble,
## espacement des transports et vitesse (m/s, accélérée pour la lisibilité).
const KINDS: Dictionary = {
	"teleski": {"gauge": 1.5, "station_h": 4.4, "clear": 3.6, "spacing": 12.0, "speed": 3.2},
	"telesiege": {"gauge": 2.6, "station_h": 5.2, "clear": 6.2, "spacing": 17.0, "speed": 3.6},
	"telecabine": {"gauge": 3.0, "station_h": 6.0, "clear": 7.4, "spacing": 34.0, "speed": 4.6},
}

const PISTE_SHADER: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_burley;
uniform float summer = 0.0;
varying float v_dist;
varying float v_half;
varying float v_diff;
varying float v_steep;
float hsh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	v_half = UV2.x;
	v_diff = floor(UV2.y);
	v_steep = fract(UV2.y);
	// Décalage vers la caméra le long du rayon de vue (la position à l'écran ne change pas) : le ruban
	// passe devant les facettes du relief sans scintiller.
	vec4 vv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(vv.xyz);
	v_dist = d;
	vv.xyz -= vv.xyz / max(d, 0.001) * (0.3 + d * 0.0035);
	VERTEX = vv.xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float u = UV.x;
	float along = UV.y;
	float m = u * v_half;
	float fw = max(fwidth(m), 1e-4);
	vec3 groomed = vec3(0.845, 0.848, 0.86);
	// Velours de dameuse (~0,8 m) et raccords entre passages (~4,6 m), dans le sens de la pente.
	float fine = 0.5 + 0.5 * sin(m * 6.2832 / 0.8);
	float fine_k = 1.0 - smoothstep(0.10, 0.32, fw);
	float seam = 1.0 - smoothstep(0.0, max(0.2, fw * 1.2), abs(fract(m / 4.6 + 0.5) - 0.5) * 4.6);
	float seam_k = 1.0 - smoothstep(0.2, 0.6, fw);
	// Bosses dans les passages raides des rouges et des noires.
	float mog = step(1.5, v_diff) * (v_diff > 2.5 ? 1.0 : 0.5) * smoothstep(0.30, 0.50, v_steep) * (1.0 - smoothstep(0.25, 0.7, fw));
	float groom_k = 1.0 - mog * 0.85;
	vec3 col = groomed * (1.0 - 0.05 * fine * fine_k * groom_k - 0.04 * seam * seam_k * groom_k);
	if (mog > 0.001) {
		// Bosses irrégulières (taille et place tirées par cellule) : flanc amont éclairé, aval bleuté.
		float row = floor(along / 5.0);
		vec2 cell = vec2(m / 3.6 + 0.5 * mod(row, 2.0), along / 5.0);
		vec2 id = floor(cell);
		float rnd = hsh(id);
		vec2 f = fract(cell) - 0.5 - (vec2(hsh(id + 3.1), hsh(id + 7.7)) - 0.5) * 0.3;
		float hb = clamp(1.0 - length(f * vec2(2.2, 2.0)) * (0.8 + 0.4 * rnd), 0.0, 1.0);
		float dhy = -f.y * 2.0 * hb;
		vec3 lit = mix(vec3(0.88, 0.92, 0.99), vec3(1.03), hb) * (1.0 + 0.14 * dhy);
		col = mix(col, col * lit, mog * (0.3 + 0.4 * rnd));
	}
	// Traces de ski qui serpentent (plus nombreuses sur les pistes difficiles), de près seulement.
	float tr = 0.0;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float on = i < 3 ? 1.0 : step(fi - 2.5, v_diff * 0.7);
		float c = (fi - 2.0) * 0.3 * v_half + sin(along / (12.0 + fi * 3.0 - v_diff) + fi * 2.1) * (2.4 + v_diff * 0.5);
		tr += on * (1.0 - smoothstep(0.0, max(0.16, fw), abs(m - c)));
	}
	col *= 1.0 - 0.07 * min(tr, 1.0) * (1.0 - smoothstep(0.25, 0.8, fw));
	// Bord irrégulier : la neige repoussée par la dameuse forme un bourrelet clair, flanc extérieur bleuté.
	float wob = sin(along / 7.3) * 0.02 + sin(along / 2.9 + 1.3) * 0.011;
	float e = abs(u) + wob;
	float crest = 1.0 - smoothstep(0.0, 0.04, abs(e - 0.96));
	// Flanc extérieur : ombre bleutée qui s'élargit au loin (le couloir damé se détache de la neige vierge).
	float fl = max(1.2, v_dist * 0.005) / v_half;
	float flank = smoothstep(0.955, 0.955 + fl * 0.35, e) * (1.0 - smoothstep(0.955 + fl * 0.35, min(0.955 + fl * 1.2, 1.1), e));
	col *= 1.0 + 0.05 * crest;
	col = mix(col, col * vec3(0.84, 0.89, 0.98), flank * 0.7);
	// Liseré de difficulté, fin, au pied intérieur du bourrelet ; un peu plus présent au loin (les jalons
	// y deviennent invisibles).
	float bw = max(0.30, v_dist * 0.0021) / v_half;
	float edge = 1.0 - smoothstep(bw * 0.35, bw * 0.5 + fwidth(u), abs(e - (0.925 - bw * 0.5)));
	float edge_k = mix(0.45, 0.75, smoothstep(180.0, 900.0, v_dist));
	vec3 tint = COLOR.rgb;
	// Voile pastel très léger de la couleur sur le damé, un peu plus présent au loin : la piste se lit comme
	// un couloir, jamais comme une bande criarde.
	float wash = mix(0.03, 0.09, smoothstep(150.0, 900.0, v_dist));
	vec3 pastel = mix(vec3(1.0), tint * 1.25 + vec3(0.12), 0.5);
	col = mix(col, col * pastel, wash * (1.0 - smoothstep(0.9, 0.97, e)));
	// La neige ne fond qu'en vraie saison d'été, comme celle du relief et des toits.
	float melt = smoothstep(0.6, 1.0, summer);
	col = mix(col, tint, edge * edge_k * (1.0 - melt));
	// L'été, la piste redevient un alpage un peu plus clair que les prés.
	col = mix(col, vec3(0.55, 0.63, 0.38), melt * 0.92);
	float alpha = (1.0 - smoothstep(0.98, 1.10, e)) * COLOR.a * mix(1.0, 0.55, melt);
	ALBEDO = col;
	ALPHA = alpha;
	ROUGHNESS = mix(0.42, 0.85, melt);
	SPECULAR = mix(0.55, 0.2, melt);
}
"""

const SKIER_SHADER: String = """
shader_type spatial;
render_mode cull_back, diffuse_burley;
varying vec3 col;
void vertex() {
	col = COLOR.rgb;
	if (UV.y > 0.5 && UV.y < 1.5) {
		col = INSTANCE_CUSTOM.rgb;
	} else if (UV.y > 4.5) {
		col = mix(vec3(0.93, 0.93, 0.95), vec3(0.10, 0.11, 0.14), INSTANCE_CUSTOM.a);
	}
}
void fragment() {
	ALBEDO = pow(col, vec3(1.9));
	ROUGHNESS = 0.62;
	SPECULAR = 0.4;
}
"""

const PREVIEW_OK: Color = Color(1.0, 0.62, 0.12, 0.85)
const PREVIEW_BAD: Color = Color(0.95, 0.22, 0.18, 0.75)

var view: StationView
var domain: SkiDomain
var building_mat: ShaderMaterial
var piste_mat: ShaderMaterial
var skier_mat: ShaderMaterial
var summer: float = 0.0
var _ver: int = -1
var _pistes_mi: MeshInstance3D
var _props_mi: MeshInstance3D
var _lifts_mi: MeshInstance3D
var _preview_mi: MeshInstance3D
var _mm_chair: MultiMeshInstance3D
var _mm_chair_full: MultiMeshInstance3D
var _mm_cabin: MultiMeshInstance3D
var _mm_tbar: MultiMeshInstance3D
var _mm_skier: MultiMeshInstance3D
## Boucle de câble de chaque remontée ouverte : {kind, pts, cum, len, up_len, spacing, speed}
var _loops: Array[Dictionary] = []
var _loop_t: float = 0.0
## Tracés des pistes ouvertes (pour les skieurs) : {pts: PackedVector3Array (centre), cum, len, half, grad, diff}
var _runs: Array[Dictionary] = []
var _sk: PackedFloat32Array = PackedFloat32Array()   ## par skieur : piste, distance, phase, amplitude, période, vitesse, décalage
const SK: int = 7
var _queue: Array[Transform3D] = []
var _queue_custom: Array[Color] = []
var _rider_max: int = 0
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
	skier_mat = ShaderMaterial.new()
	var sh2: Shader = Shader.new()
	sh2.code = SKIER_SHADER
	skier_mat.shader = sh2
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
	_mm_chair = _new_mm(_chair_mesh(false), false)
	_mm_chair_full = _new_mm(_chair_mesh(true), false)
	_mm_cabin = _new_mm(_cabin_mesh(), false)
	_mm_tbar = _new_mm(_tbar_mesh(), false)
	_mm_skier = _new_mm(_skier_mesh(), true)
	_mm_skier.material_override = skier_mat
	rebuild()


func _new_mi(shadows: bool) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _new_mm(mesh: ArrayMesh, custom: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.mesh = mesh
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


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
	_mm_skier.visible = v < 0.5
	_mm_chair_full.visible = v < 0.5
	_mm_tbar.visible = v < 0.5


func rebuild() -> void:
	_ver = domain.version
	_build_pistes()
	_build_lifts()
	_build_skiers()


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
			# Jalon de 2 m (exagéré x1,5 pour rester lisible sur un téléphone).
			k.box(Vector3(q.x, y + 1.2, q.y), Vector3(0.07, 1.2, 0.07), tint)
			k.box(Vector3(q.x, y + 2.65, q.y), Vector3(0.075, 0.28, 0.075), FLUO if s > 0.0 else tint.lightened(0.15))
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
				k.quad(prev + Vector3(0, 0.25, 0), v + Vector3(0, 0.25, 0), v + Vector3(0, 1.15, 0), prev + Vector3(0, 1.15, 0), FLUO)
				k.quad(v + Vector3(0, 0.25, 0), prev + Vector3(0, 0.25, 0), prev + Vector3(0, 1.15, 0), v + Vector3(0, 1.15, 0), FLUO)
			prev = v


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
		_pylon(k, kind, Vector3(top.x, _gy(top.x, top.z), top.z), top.y, dir, side, g)
	_station(k, kind, ga, dir, true, progress, g, sh)
	_station(k, kind, gb, -dir, false, progress, g, sh)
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
		"spacing": float(cfg["spacing"]), "speed": float(cfg["speed"]), "a": a, "dir": dir, "side": side})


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


## Tube effilé entre deux points (mâts, poteaux).
func _tube(k: MeshKit, p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color, sides: int) -> void:
	var d: Vector3 = (p1 - p0).normalized()
	var u: Vector3 = Vector3.FORWARD if absf(d.y) > 0.9 else Vector3.UP
	var x: Vector3 = d.cross(u).normalized()
	var y: Vector3 = d.cross(x).normalized()
	for i: int in sides:
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var o0: Vector3 = x * cos(a0) + y * sin(a0)
		var o1: Vector3 = x * cos(a1) + y * sin(a1)
		k.quad(p0 + o0 * r0, p0 + o1 * r0, p1 + o1 * r1, p1 + o0 * r1, col, MeshKit.KIND_PLAIN, o0 + o1)
		k.tri(p1, p1 + o0 * r1, p1 + o1 * r1, col, MeshKit.KIND_PLAIN, d)


## Disque horizontal (poulie, roue) : couronne et moyeu.
func _wheel(k: MeshKit, c: Vector3, r: float, col: Color) -> void:
	var n: int = 18
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var o0: Vector3 = Vector3(cos(a0), 0, sin(a0))
		var o1: Vector3 = Vector3(cos(a1), 0, sin(a1))
		k.quad(c + o0 * r + Vector3.UP * 0.18, c + o1 * r + Vector3.UP * 0.18, c + o1 * r - Vector3.UP * 0.18, c + o0 * r - Vector3.UP * 0.18, col, MeshKit.KIND_PLAIN, o0 + o1)
		k.quad(c + o0 * r + Vector3.UP * 0.18, c + o1 * r + Vector3.UP * 0.18, c + o1 * r * 0.8 + Vector3.UP * 0.18, c + o0 * r * 0.8 + Vector3.UP * 0.18, col, MeshKit.KIND_PLAIN, Vector3.UP)
	for i2: int in 4:
		var a: float = TAU * float(i2) / 4.0 + PI * 0.25
		var o: Vector3 = Vector3(cos(a), 0, sin(a))
		k.quad(c - o * r * 0.8 + Vector3(0, 0.1, 0) + o.cross(Vector3.UP) * 0.08, c + o * r * 0.8 + Vector3(0, 0.1, 0) + o.cross(Vector3.UP) * 0.08,
			c + o * r * 0.8 + Vector3(0, 0.1, 0) - o.cross(Vector3.UP) * 0.08, c - o * r * 0.8 + Vector3(0, 0.1, 0) - o.cross(Vector3.UP) * 0.08, STEEL_DARK, MeshKit.KIND_PLAIN, Vector3.UP)
	k.box(c + Vector3.UP * 0.1, Vector3(0.35, 0.22, 0.35), STEEL_DARK)


## Pylône : socle béton, mât effilé, échelle, traverse et balanciers à galets de chaque côté.
func _pylon(k: MeshKit, kind: String, foot: Vector3, top_y: float, dir: Vector3, side: Vector3, g: float) -> void:
	var big: float = 1.0 if kind == "telesiege" else (1.35 if kind == "telecabine" else 0.6)
	k.box(foot + Vector3.UP * 0.25, Vector3(0.9, 0.5, 0.9) * big, CONCRETE)
	_tube(k, foot, Vector3(foot.x, top_y - 0.35, foot.z), 0.42 * big, 0.28 * big, STEEL, 8)
	# Échelle côté aval.
	var lad: Vector3 = -dir * (0.36 * big)
	k.box(Vector3(foot.x, (foot.y + top_y) * 0.5, foot.z) + lad, Vector3(0.12, (top_y - foot.y) * 0.5, 0.03), STEEL_DARK)
	var saved: Transform3D = k.xform
	k.xform = Transform3D(Basis(side, Vector3.UP, dir), Vector3(foot.x, top_y, foot.z))
	k.box(Vector3(0, -0.15, 0), Vector3(g + 0.7, 0.2, 0.22 * big), STEEL)
	if kind != "teleski":
		k.box(Vector3(0, -0.36, -0.55), Vector3(g + 0.5, 0.03, 0.45), STEEL_DARK)   # passerelle
	for s: float in [-g, g]:
		k.box(Vector3(s, -0.05, 0), Vector3(0.09, 0.12, 1.5 * big + 0.4), STEEL_DARK)
		for zz: float in [-1.0, -0.33, 0.33, 1.0]:
			k.box(Vector3(s, -0.02, zz * (1.3 * big + 0.3)), Vector3(0.12, 0.16, 0.16), Color(0.15, 0.15, 0.17))
	if kind == "telecabine":
		k.box(Vector3(0, 0.55, 0), Vector3(0.35, 0.55, 0.35), STEEL)
		k.box(Vector3(0, 1.15, 0), Vector3(g + 0.6, 0.12, 0.3), STEEL)
	k.xform = saved


## Gare : `fwd` pointe vers la ligne. Aval (motrice) plus grande ; le téléski a une cabane en bois.
func _station(k: MeshKit, kind: String, ground: Vector3, fwd: Vector3, bottom: bool, progress: float, g: float, sh: float) -> void:
	var saved: Transform3D = k.xform
	var side: Vector3 = Vector3(fwd.z, 0.0, -fwd.x)
	k.xform = Transform3D(Basis(side, Vector3.UP, fwd), ground)
	var full: bool = progress >= 0.45
	if kind == "teleski":
		# Aire de départ damée et cabane du perchman.
		k.box(Vector3(0, 0.15, 3.0), Vector3(g + 2.5, 0.25, 6.0), Color(0.93, 0.93, 0.92), MeshKit.KIND_SNOW)
		if full:
			for x: float in [-g - 0.6, g + 0.6]:
				_tube(k, Vector3(x, 0.0, -0.6), Vector3(x * 0.4, sh + 0.4, -1.0), 0.16, 0.12, STEEL, 6)
			_wheel(k, Vector3(0, sh, -1.0), g, ACCENT)
			k.box(Vector3(0, sh + 0.55, -1.0), Vector3(g + 0.4, 0.1, 0.8), STEEL_DARK)
		var hx: float = g + 4.2
		k.box(Vector3(hx, 0.4, 1.8), Vector3(1.6, 0.4, 1.6), Color(0.55, 0.54, 0.52))
		k.box(Vector3(hx, 1.9, 1.8), Vector3(1.4, 1.1, 1.4), WOOD)
		k.box(Vector3(hx - 1.42, 2.0, 1.8), Vector3(0.03, 0.45, 0.9), GLASS, MeshKit.KIND_GLOW)
		k.box(Vector3(hx, 2.0, 3.22), Vector3(0.7, 0.45, 0.03), GLASS, MeshKit.KIND_GLOW)
		_gable(k, Vector3(hx, 3.0, 1.8), 1.9, 1.9, 1.0, WOOD_DARK)
		if bottom:
			# Portique de départ : deux poteaux et bandeau rouge.
			for x2: float in [-g - 1.6, g + 1.6]:
				k.box(Vector3(x2, 1.6, 5.5), Vector3(0.1, 1.6, 0.1), WOOD_DARK)
			k.box(Vector3(0, 3.1, 5.5), Vector3(g + 1.8, 0.28, 0.05), ACCENT)
		k.xform = saved
		return
	var cab: bool = kind == "telecabine"
	var hw: float = g + (3.6 if cab else 2.6)
	var front: float = 7.0 if cab else 5.5
	var back: float = -4.5
	# Quai en béton et soubassement en pierre.
	k.box(Vector3(0, 0.35, (front + back) * 0.5), Vector3(hw, 0.45, (front - back) * 0.5), CONCRETE)
	if bottom and not cab:
		k.box(Vector3(g, 0.82, 3.2), Vector3(0.9, 0.02, 2.4), BELT)   # tapis d'embarquement
	if not full:
		# Chantier : poteaux nus et grue de montage.
		for x3: float in [-hw + 0.4, hw - 0.4]:
			for z3: float in [back + 0.5, front - 0.5]:
				k.box(Vector3(x3, sh * 0.5, z3), Vector3(0.15, sh * 0.5, 0.15), Color(0.85, 0.62, 0.18))
		k.xform = saved
		return
	_wheel(k, Vector3(0, sh, 0), g, ACCENT if not cab else STEEL_DARK)
	if bottom:
		k.box(Vector3(0, sh + 0.9, -1.2), Vector3(1.5, 0.6, 1.6), ACCENT)   # carter du moteur
	if cab:
		# Gare fermée façon chalet : pierre, bardage bois, grande vitrine, toit à deux pans enneigé.
		for s: float in [-1.0, 1.0]:
			var x: float = s * hw
			k.box(Vector3(x, 1.4, (front + back) * 0.5), Vector3(0.3, 0.6, (front - back) * 0.5), Color(0.56, 0.55, 0.53))
			k.box(Vector3(x, 3.6, (front + back) * 0.5 - 1.5), Vector3(0.28, 1.6, (front - back) * 0.5 - 1.5), WOOD)
			k.box(Vector3(x + s * 0.3, 3.4, (front + back) * 0.5 - 1.5), Vector3(0.02, 0.9, (front - back) * 0.5 - 2.5), GLASS, MeshKit.KIND_GLOW)
		k.box(Vector3(0, 3.0, back), Vector3(hw, 2.2, 0.3), WOOD)
		k.box(Vector3(0, 1.4, back - 0.02), Vector3(hw, 0.6, 0.32), Color(0.56, 0.55, 0.53))
		_gable(k, Vector3(0, sh + 1.4, (front + back) * 0.5), hw + 1.0, (front - back) * 0.5 + 1.0, 2.6, WOOD_DARK)
		k.box(Vector3(0, sh + 1.0, front + 0.9), Vector3(2.4, 0.4, 0.06), ACCENT)
	else:
		# Gare ouverte : quatre poteaux d'acier, auvent à deux pans enneigé au-dessus de la poulie.
		for x4: float in [-hw + 0.5, hw - 0.5]:
			for z4: float in [back + 0.8, front - 1.2]:
				_tube(k, Vector3(x4, 0.8, z4), Vector3(x4, sh + 1.3, z4), 0.2, 0.17, STEEL, 6)
		_gable(k, Vector3(0, sh + 1.3, (front + back) * 0.5 - 0.2), hw + 0.6, (front - back) * 0.5 + 0.3, 1.2, ACCENT)
		# Cabine du conducteur, au bord du quai.
		var cx: float = hw + 1.9
		k.box(Vector3(cx, 0.45, 2.0), Vector3(1.5, 0.45, 1.6), Color(0.56, 0.55, 0.53))
		k.box(Vector3(cx, 1.95, 2.0), Vector3(1.35, 1.05, 1.45), WOOD)
		k.box(Vector3(cx - 1.37, 2.05, 2.0), Vector3(0.03, 0.5, 1.0), GLASS, MeshKit.KIND_GLOW)
		_gable(k, Vector3(cx, 3.0, 2.0), 1.8, 1.8, 0.9, WOOD_DARK)
	k.xform = saved


## Toit à deux pans (faîtage selon Z local) avec couche de neige débordante et rives de bois.
func _gable(k: MeshKit, c: Vector3, hx: float, hz: float, rise: float, fascia: Color) -> void:
	var r: Vector3 = c + Vector3(0, rise, 0)
	for s: float in [-1.0, 1.0]:
		var e0: Vector3 = c + Vector3(s * hx, 0, -hz)
		var e1: Vector3 = c + Vector3(s * hx, 0, hz)
		var t0: Vector3 = r + Vector3(0, 0, -hz)
		var t1: Vector3 = r + Vector3(0, 0, hz)
		k.quad(e0, e1, t1, t0, fascia, MeshKit.KIND_PLAIN, Vector3(0, -1, 0))
		var up: Vector3 = Vector3(0, 0.28, 0)
		k.quad(e0 + up, e1 + up, t1 + up, t0 + up, SNOW, MeshKit.KIND_SNOW, Vector3(s * rise, hx, 0))
		k.box((e0 + e1) * 0.5 + Vector3(0, 0.1, 0), Vector3(0.12, 0.2, hz), fascia)
	for zs: float in [-1.0, 1.0]:
		var z: float = zs * hz
		k.tri(c + Vector3(-hx, 0.0, z), c + Vector3(hx, 0.0, z), r + Vector3(0, 0, z), fascia, MeshKit.KIND_PLAIN, Vector3(0, 0, zs))
		k.tri(c + Vector3(-hx, 0.28, z), c + Vector3(hx, 0.28, z), r + Vector3(0, 0.28, z), SNOW, MeshKit.KIND_SNOW, Vector3(0, 0, zs))


# =============================================================================================
# Transports (sièges, cabines, perches) : un tampon MultiMesh par image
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


func _fill_carriers(delta: float) -> void:
	_loop_t += delta
	var chairs_full: Array[Transform3D] = []
	var chairs: Array[Transform3D] = []
	var cabins: Array[Transform3D] = []
	var tbars: Array[Transform3D] = []
	var riders: Array[Transform3D] = []
	for lp: Dictionary in _loops:
		var length: float = float(lp["len"])
		var spacing: float = float(lp["spacing"])
		var n: int = maxi(1, int(length / spacing))
		var step: float = length / float(n)
		var shift: float = fmod(_loop_t * float(lp["speed"]), step)
		var kind: String = lp["kind"]
		var up_len: float = float(lp["up_len"])
		for i: int in n:
			var d: float = float(i) * step + shift
			var r: Array[Vector3] = _loop_at(lp, d)
			var pos: Vector3 = r[0]
			var fwd: Vector3 = r[1]
			fwd.y = 0.0
			if fwd.length_squared() < 1e-6:
				continue
			fwd = fwd.normalized()
			var bas: Basis = Basis(Vector3.UP.cross(-fwd).normalized(), Vector3.UP, -fwd)
			var loaded: bool = d > 6.0 and d < up_len - 4.0
			match kind:
				"telesiege":
					if loaded and summer < 0.5:
						chairs_full.append(Transform3D(bas, pos))
					else:
						chairs.append(Transform3D(bas, pos))
				"telecabine":
					cabins.append(Transform3D(bas, pos))
				_:
					var gy: float = _gy(pos.x, pos.z)
					var drop: float = maxf(1.0, pos.y - gy - 1.15) if loaded else 1.6
					tbars.append(Transform3D(bas * Basis.from_scale(Vector3(1.0, drop, 1.0)), pos))
					if loaded:
						riders.append(Transform3D(bas * Basis(Vector3.RIGHT, -0.12) * Basis.from_scale(Vector3.ONE * SKIER_SCALE), Vector3(pos.x, gy + 0.05, pos.z) - fwd * 0.25))
	_fill_mm(_mm_chair_full, chairs_full)
	_fill_mm(_mm_chair, chairs)
	_fill_mm(_mm_cabin, cabins)
	_fill_mm(_mm_tbar, tbars)
	_tbar_riders = riders


var _tbar_riders: Array[Transform3D] = []


func _fill_mm(mmi: MultiMeshInstance3D, xf: Array[Transform3D]) -> void:
	var mm: MultiMesh = mmi.multimesh
	if mm.instance_count < xf.size() or mm.instance_count > xf.size() + 64:
		mm.instance_count = xf.size() + 16
	mm.visible_instance_count = xf.size()
	if xf.is_empty():
		return
	var buf: PackedFloat32Array = mm.buffer
	for i: int in xf.size():
		_put(buf, i, 12, xf[i].basis, xf[i].origin)
	mm.buffer = buf


# =============================================================================================
# Skieurs : descente en courbes, file d'attente aux gares, passagers des téléskis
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
	_queue_custom.clear()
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
			var x: float = g + 0.3 + (float(col) if row % 2 == 0 else float(4 - col)) * 1.3 * (1.0 if row % 2 == 0 else 1.0)
			var p2: Vector2 = a - d2 * (6.0 + float(row) * 2.2) + s2 * (x - 2.5)
			var face: Vector3 = Vector3(d2.x, 0, d2.y)
			var bas: Basis = Basis(Vector3.UP.cross(-face).normalized(), Vector3.UP, -face) * Basis.from_scale(Vector3.ONE * SKIER_SCALE)
			_queue.append(Transform3D(bas, Vector3(p2.x, _gy(p2.x, p2.y) + 0.05, p2.y)))
			_queue_custom.append(_jacket(rng.range_int(0, 999)))
	_rider_max = 0
	for lp: Dictionary in _loops:
		if String(lp["kind"]) == "teleski":
			_rider_max += int(float(lp["up_len"]) / float(lp["spacing"])) + 2
	var mm: MultiMesh = _mm_skier.multimesh
	mm.instance_count = count + _queue.size() + _rider_max
	mm.visible_instance_count = 0


func _jacket(key: int) -> Color:
	var c: Color = JACKETS[key % JACKETS.size()]
	return Color(c.r, c.g, c.b, float((key / 7) % 3) * 0.5)


func _step_skiers(delta: float) -> void:
	var mm: MultiMesh = _mm_skier.multimesh
	var count: int = _sk.size() / SK
	var total: int = count + _queue.size() + _tbar_riders.size()
	if total == 0 or mm.instance_count < total:
		mm.visible_instance_count = 0
		return
	var buf: PackedFloat32Array = mm.buffer
	var stride: int = 16
	# Skieurs grossis avec la distance de la caméra (lisibles sur un téléphone, réalistes de près).
	var grow: float = 1.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var cp: Vector3 = cam.global_position
		grow = clampf((cp.y - _gy(cp.x, cp.z)) / 90.0, 1.0, 3.2)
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
		var bas: Basis = Basis(Vector3.UP.cross(-fwd).normalized(), Vector3.UP, -fwd)
		bas = bas * Basis(Vector3.FORWARD, -sin(ph) * 0.35) * Basis.from_scale(Vector3.ONE * SKIER_SCALE)
		_put(buf, i, stride, bas * gs, Vector3(p2.x, y + 0.1, p2.y))
		var jc: Color = JACKETS[i % JACKETS.size()]
		var jb: int = i * stride + 12
		buf[jb] = jc.r
		buf[jb + 1] = jc.g
		buf[jb + 2] = jc.b
		buf[jb + 3] = float((i / 3) % 3) * 0.5
	var bob: float = Time.get_ticks_msec() * 0.001
	for q: int in _queue.size():
		var xf: Transform3D = _queue[q]
		var ii: int = count + q
		var shuffle: float = sin(bob * 0.8 + float(q) * 1.3) * 0.08
		_put(buf, ii, stride, xf.basis * gs, xf.origin + xf.basis.z.normalized() * shuffle * grow)
		var qc: Color = _queue_custom[q]
		var qb: int = ii * stride + 12
		buf[qb] = qc.r
		buf[qb + 1] = qc.g
		buf[qb + 2] = qc.b
		buf[qb + 3] = qc.a
	for k: int in _tbar_riders.size():
		var ii2: int = count + _queue.size() + k
		_put(buf, ii2, stride, _tbar_riders[k].basis * gs, _tbar_riders[k].origin)
		var rc: Color = JACKETS[(k * 3 + 1) % JACKETS.size()]
		var rb: int = ii2 * stride + 12
		buf[rb] = rc.r
		buf[rb + 1] = rc.g
		buf[rb + 2] = rc.b
		buf[rb + 3] = float(k % 3) * 0.5
	mm.buffer = buf
	mm.visible_instance_count = total


func _process(delta: float) -> void:
	if domain == null:
		return
	refresh()
	_fill_carriers(delta)
	if summer < 0.5:
		_step_skiers(delta)


## Nombre de skieurs affichés (mesures).
func skier_count() -> int:
	return _mm_skier.multimesh.visible_instance_count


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


# =============================================================================================
# Maillages des transports et des skieurs (origine : pince sur le câble, ou pieds du skieur)
# =============================================================================================

static func _mesh(k: MeshKit, mat: Material) -> ArrayMesh:
	var m: ArrayMesh = k.commit()
	if mat != null:
		m.surface_set_material(0, mat)
	return m


func _chair_mesh(full: bool) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, -0.1, 0), Vector3(0.12, 0.14, 0.3), STEEL_DARK)
	k.box(Vector3(0, -1.25, 0.42), Vector3(0.05, 1.15, 0.05), STEEL)
	k.box(Vector3(0, -2.4, 0.42), Vector3(1.3, 0.05, 0.05), STEEL)
	k.box(Vector3(0, -2.78, 0.0), Vector3(1.25, 0.09, 0.34), SEAT_COL)
	k.box(Vector3(0, -2.38, 0.32), Vector3(1.25, 0.36, 0.07), SEAT_COL)
	for x: float in [-1.3, 1.3]:
		k.box(Vector3(x, -2.55, 0.05), Vector3(0.04, 0.3, 0.32), STEEL)
	k.box(Vector3(0, -1.85, -0.15), Vector3(1.22, 0.035, 0.035), STEEL)   # garde-corps relevé
	k.box(Vector3(0, -3.3, -0.5), Vector3(1.0, 0.03, 0.1), STEEL)
	if full:
		var cols: Array[Color] = [JACKETS[0], JACKETS[1], JACKETS[2], JACKETS[5]]
		for i: int in 3:
			var x2: float = -0.85 + float(i) * 0.85
			var jc: Color = cols[i]
			k.box(Vector3(x2, -2.36, 0.12), Vector3(0.24, 0.32, 0.16), jc)
			k.box(Vector3(x2, -1.9, 0.08), Vector3(0.14, 0.14, 0.14), SKIN)
			k.box(Vector3(x2, -1.8, 0.1), Vector3(0.16, 0.08, 0.16), Color(0.15, 0.16, 0.2) if i != 1 else Color(0.92, 0.92, 0.94))
			for s: float in [-0.12, 0.12]:
				k.box(Vector3(x2 + s, -2.66, -0.22), Vector3(0.09, 0.08, 0.3), PANTS)
				k.box(Vector3(x2 + s, -2.98, -0.5), Vector3(0.08, 0.3, 0.08), PANTS)
				k.box(Vector3(x2 + s, -3.3, -0.62), Vector3(0.05, 0.025, 0.85), SKI_COL)
	return _mesh(k, building_mat)


func _cabin_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, -0.12, 0), Vector3(0.14, 0.14, 0.4), STEEL_DARK)
	k.box(Vector3(0, -0.75, 0), Vector3(0.06, 0.6, 0.06), STEEL)
	k.box(Vector3(0, -1.38, 0), Vector3(0.7, 0.06, 0.08), STEEL)
	# Caisse aux angles abattus : bas rouge, bandeau vitré, toit arrondi.
	for layer: Array in [[-3.05, 0.42, CABIN_COL, 1.0], [-2.2, 0.44, GLASS, 1.02], [-1.62, 0.16, CABIN_COL, 0.96]]:
		var y: float = float(layer[0])
		var h: float = float(layer[1])
		var c: Color = layer[2]
		var s: float = float(layer[3])
		k.box(Vector3(0, y, 0), Vector3(0.95 * s, h, 1.1 * s), c)
		k.box(Vector3(0, y, 0), Vector3(1.08 * s, h * 0.98, 0.9 * s), c)
	k.box(Vector3(0, -1.44, 0), Vector3(0.82, 0.05, 0.96), Color(0.92, 0.92, 0.92))
	k.box(Vector3(0, -3.5, 0), Vector3(0.82, 0.04, 0.96), Color(0.25, 0.25, 0.28))
	k.box(Vector3(1.09, -2.55, 0), Vector3(0.02, 0.9, 0.04), Color(0.3, 0.3, 0.33))
	k.box(Vector3(-1.09, -2.55, 0), Vector3(0.02, 0.9, 0.04), Color(0.3, 0.3, 0.33))
	return _mesh(k, building_mat)


## Perche de téléski : tige unitaire (mise à l'échelle selon la hauteur du câble) et barre en T orange.
func _tbar_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.box(Vector3(0, -0.04, 0), Vector3(0.06, 0.04, 0.12), STEEL_DARK)
	k.box(Vector3(0, -0.5, 0), Vector3(0.025, 0.5, 0.025), Color(0.28, 0.29, 0.31))
	k.box(Vector3(0, -0.995, 0.05), Vector3(0.45, 0.012, 0.045), Color(0.97, 0.66, 0.12))
	return _mesh(k, building_mat)


## Skieur fléchi, skis parallèles, bâtons ; veste et casque teintés par instance (INSTANCE_CUSTOM).
func _skier_mesh() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var tint: float = MeshKit.KIND_TINT
	for s: float in [-0.13, 0.13]:
		k.box(Vector3(s, 0.025, -0.12), Vector3(0.05, 0.022, 0.85), SKI_COL)
		k.box(Vector3(s, 0.05, -0.96), Vector3(0.05, 0.03, 0.04), SKI_COL)
		k.box(Vector3(s, 0.14, 0.0), Vector3(0.075, 0.1, 0.14), Color(0.25, 0.26, 0.3))
		var sv: Transform3D = k.xform
		k.xform = Transform3D(Basis(Vector3.RIGHT, -0.38), Vector3(s, 0.45, -0.1))
		k.box(Vector3.ZERO, Vector3(0.075, 0.25, 0.08), PANTS)
		k.xform = Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(s, 0.86, -0.04))
		k.box(Vector3.ZERO, Vector3(0.085, 0.24, 0.09), PANTS)
		k.xform = sv
	k.box(Vector3(0, 1.06, 0.06), Vector3(0.2, 0.1, 0.13), PANTS)
	var sv2: Transform3D = k.xform
	k.xform = Transform3D(Basis(Vector3.RIGHT, -0.38), Vector3(0, 1.4, -0.04))
	k.box(Vector3.ZERO, Vector3(0.22, 0.29, 0.15), Color.WHITE, tint)
	k.xform = sv2
	for s2: float in [-1.0, 1.0]:
		k.xform = Transform3D(Basis(Vector3.RIGHT, -0.85).rotated(Vector3.UP, 0.0), Vector3(s2 * 0.27, 1.38, -0.22))
		k.box(Vector3.ZERO, Vector3(0.065, 0.22, 0.065), Color.WHITE, tint)
		k.xform = Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(s2 * 0.31, 0.62, -0.08))
		k.box(Vector3.ZERO, Vector3(0.018, 0.6, 0.018), Color(0.3, 0.32, 0.36))
		k.xform = sv2
	k.box(Vector3(0, 1.8, -0.2), Vector3(0.11, 0.12, 0.11), SKIN)
	k.box(Vector3(0, 1.9, -0.19), Vector3(0.135, 0.085, 0.135), Color.WHITE, 5.0)
	k.box(Vector3(0, 1.83, -0.315), Vector3(0.1, 0.035, 0.02), Color(0.12, 0.12, 0.16))
	return _mesh(k, null)
