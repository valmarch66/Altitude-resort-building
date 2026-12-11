class_name PisteView
extends Node3D
## Vue d'une piste : ruban damé posé sur le relief, balisage coloré selon la difficulté, panneau de départ.
## CONTRAT (fixé par l'orchestrateur, ne pas changer les signatures) :
## - build(hf: Heightfield, piste: Piste) -> void : (re)construit la vue (lecture seule de la simulation).
## - set_preview(valid: bool) -> void : aperçu pendant le tracé (couleur de difficulté translucide si valide,
##   rouge sinon) ; peut être appelé à chaque nouveau point (build puis set_preview).
## - commit() -> void : passe en vue définitive.
## - piste_id: int.
##
## Composition (3 appels de dessin hors ombres, ~4 k triangles pour 1 km) :
## - ruban de neige damée (shader) : épouse exactement les facettes du relief (même triangulation que
##   TerrainView), lissé à l'affichage, bords fondus en transparence, rayures de dameuse dans le sens de
##   la pente, liseré discret de la couleur de difficulté (plus marqué au loin pour rester lisible) ;
##   ne projette pas d'ombre ; décalé en profondeur vers la caméra (pas de scintillement avec le relief) ;
## - jalons des deux bords tous les MARKER_STEP mètres (un MultiMesh) ;
## - panneau de départ (forme selon la difficulté : rond, carré, triangle, losange) et arche d'arrivée
##   (un seul maillage fusionné).
## Pendant l'aperçu, seul le ruban est reconstruit (jalons et panneaux masqués) : build() reste rapide.
## Les nœuds enfants sont créés une fois et réutilisés : aucun nœud n'est recréé à chaque build().

const DIFFICULTY_COLORS: Array[Color] = [
	Color(0.18, 0.62, 0.32), Color(0.16, 0.42, 0.85), Color(0.86, 0.2, 0.2), Color(0.1, 0.1, 0.12),
]
const INVALID_COLOR: Color = Color(0.95, 0.22, 0.18)
const GROOMED: Color = Color(0.93, 0.925, 0.91)     ## neige damée : plus claire et plus lisse que la vierge
const LIFT: float = 0.12                            ## décalage vertical du ruban au-dessus des facettes (m)
const ROW_STEP: float = 5.0                         ## pas des sections du ruban le long du tracé (m)
const ACROSS: Array[float] = [-1.08, -0.93, -0.55, -0.18, 0.18, 0.55, 0.93, 1.08]  ## sections (× demi-largeur)
const MARKER_STEP: float = 40.0                     ## espacement des jalons (m)
const MARKER_OUT: float = 1.2                       ## jalons posés juste hors du damé (m)
const MARKER_SCALE: Vector3 = Vector3(1.35, 1.35, 1.35)  ## jalons exagérés : lisibles sur un écran de téléphone
const PROP_SCALE: float = 1.6                       ## panneau et arche exagérés (échelle maquette)

const RIBBON_SHADER: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, skip_vertex_transform, diffuse_burley;

uniform vec3 groomed : source_color = vec3(0.93, 0.925, 0.91);
uniform vec3 tint : source_color = vec3(0.2, 0.6, 0.3);
uniform vec4 preview_color : source_color = vec4(1.0);
uniform float preview = 0.0;
uniform float half_width = 14.0;
uniform float dim = 0.0;       // 1 = estompée (une autre chaîne est mise en avant)
uniform float glow = 0.0;      // 1 = mise en avant (liseré plus large et plus franc)
uniform float fresh = 0.0;     // 1 = damage frais du matin (velours net, sans traces), 0 = piste skiée
uniform float moguls = 0.0;    // bosses dans les passages raides : 1 noire, 0,4 rouge, 0 sinon
uniform float tracks = 0.0;    // densité de traces de ski (0 verte … 1 noire)
uniform float icy = 0.0;       // neige dure et bleutée des noires
uniform float invalid_all = 0.0;  // aperçu : tracé impossible sans tronçon fautif précis (tout en rouge)

varying float v_dist;
varying float v_half;    // demi-largeur (m) de la section
varying float v_steep;   // pente locale (/100) ; négative = tronçon fautif (aperçu)

void vertex() {
	// Repère vue : on rapproche le ruban de la caméra le long du rayon de vue (pur décalage de
	// profondeur, la position à l'écran ne change pas) : plus de scintillement avec le relief.
	v_half = UV2.x;
	v_steep = UV2.y;
	vec4 vv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(vv.xyz);
	v_dist = d;
	vv.xyz -= vv.xyz / max(d, 0.001) * (0.25 + d * 0.0035);
	VERTEX = vv.xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float u = UV.x;
	float a = abs(u);
	float m = u * v_half;                // mètres en travers de la piste
	float along = UV.y;                  // mètres le long du tracé
	float fw = max(fwidth(m), 1e-4);
	// Rayures de dameuse (velours côtelé, ~0,8 m) et raccords entre passages (~4,7 m), dans le sens
	// de la pente ; estompées quand elles deviennent plus fines qu'un pixel (pas de moiré au loin).
	float fine = 0.5 + 0.5 * sin(m * 6.2832 / 0.8);
	float fine_k = 1.0 - smoothstep(0.12, 0.35, fw);
	float seam = 1.0 - smoothstep(0.0, max(0.18, fw * 1.2), abs(fract(m / 4.7 + 0.5) - 0.5) * 4.7);
	float seam_k = 1.0 - smoothstep(0.6, 1.6, fw);
	float steep = abs(v_steep);
	// Bosses : champ de bosses en quinconce (≈ 4 × 5,5 m) dans les passages raides, jamais damé.
	float mog = moguls * smoothstep(0.32, 0.55, steep) * (1.0 - smoothstep(0.7, 1.7, fw));
	float groom_k = 1.0 - mog * 0.85;
	vec3 base = mix(groomed, groomed * vec3(0.93, 0.955, 1.0), icy);
	vec3 col = base * (1.0 + 0.025 * fresh - (0.06 + 0.06 * fresh) * fine * fine_k * groom_k
			- (0.07 + 0.03 * fresh) * seam * seam_k * groom_k);
	if (mog > 0.001) {
		float row = floor(along / 5.5);
		vec2 cell = vec2(m / 4.0 + 0.5 * mod(row, 2.0), along / 5.5);
		vec2 f = fract(cell) - 0.5;
		float hb = cos(f.x * 3.1416) * cos(f.y * 3.1416);
		hb *= hb;
		float dhy = -sin(f.y * 6.2832) * 0.5;   // flanc amont éclairé, flanc aval dans l'ombre bleutée
		vec3 lit = mix(vec3(0.80, 0.86, 0.97), vec3(1.05), hb) * (1.0 + 0.16 * dhy);
		col = mix(col, col * lit, mog);
	}
	// Traces de ski : courbes qui serpentent dans la pente ; plus nombreuses et plus serrées sur les
	// pistes difficiles (de près seulement).
	float tr = 0.0;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float on = i < 3 ? 1.0 : step(fi - 2.5, tracks * 2.0);
		float c = (fi - 2.0) * 0.3 * v_half + sin(along / (11.0 + fi * 3.0 - tracks * 4.0) + fi * 2.1) * (2.6 + tracks * 1.2);
		tr += on * (1.0 - smoothstep(0.0, max(0.16, fw), abs(m - c)));
	}
	col *= 1.0 - (0.05 + 0.04 * (1.0 - fresh) + 0.03 * tracks) * min(tr, 1.0) * (1.0 - smoothstep(0.25, 0.8, fw)) * (1.0 - 0.9 * fresh);
	// Bord irrégulier (neige repoussée par la dameuse) : la limite ondule, jamais tirée à la règle.
	float wob = sin(along / 7.3) * 0.018 + sin(along / 2.9 + 1.3) * 0.010;
	float e = a + wob;
	// Bourrelet de bord : crête claire, flanc extérieur bleuté (relief sans géométrie supplémentaire).
	float crest = 1.0 - smoothstep(0.0, 0.035, abs(e - 0.95));
	float flank = smoothstep(0.95, 0.985, e) * (1.0 - smoothstep(0.985, 1.04, e));
	col *= 1.0 + 0.05 * crest;
	col = mix(col, col * vec3(0.86, 0.9, 0.98), flank * 0.7);
	// Liseré de difficulté au pied intérieur du bourrelet : fin et net de près, plus présent au loin.
	// Liseré fin : ~0,22 m de près, jamais plus d'environ 1,5 px au loin (bords plus fins qu'avant).
	float bw = (max(0.35, v_dist * 0.0022) * (1.0 + glow * 1.6)) / v_half;
	float edge = 1.0 - smoothstep(bw * 0.35, bw * 0.5 + fwidth(u), abs(e - (0.92 - bw * 0.5)));
	float edge_k = mix(0.55, 0.85, smoothstep(150.0, 900.0, v_dist));
	edge_k = mix(edge_k, 1.0, glow);
	// Étape 15 (retour iPhone) : aplat doux de la couleur de difficulté sur toute la largeur (la piste se lit
	// comme une bande colorée, pas comme deux traits sur du blanc) ; plus franc au loin, velours gardé.
	float wash = mix(0.20, 0.42, smoothstep(200.0, 1100.0, v_dist)) + glow * 0.1;
	vec3 wash_col = col * mix(vec3(1.0), tint * 1.6 + vec3(0.18), 0.85);
	col = mix(col, wash_col, wash * (1.0 - smoothstep(0.9, 0.97, e)) * (1.0 - preview) * (1.0 - dim * 0.7));
	col = mix(col, tint, edge * edge_k * (1.0 - preview) * (1.0 - dim * 0.8));
	float alpha = (1.0 - smoothstep(0.985, 1.03, e)) * COLOR.a * (1.0 - dim * 0.55);
	if (preview > 0.5) {
		// Aperçu : chaque tronçon prend la couleur de sa pente réelle ; un tronçon impossible (trop
		// raide, remontée, croisement) est rouge et hachuré (la couleur est doublée d'un motif).
		col = mix(groomed, COLOR.rgb, 0.8);
		float bad = max(step(v_steep, -0.0001), invalid_all);
		float hatch = step(0.5, fract((m + along) / 5.0));
		col = mix(col, mix(vec3(0.93, 0.18, 0.16), vec3(1.0, 0.78, 0.74), hatch * (1.0 - invalid_all)), bad);
		alpha *= preview_color.a;
	}
	ALBEDO = col;
	ALPHA = alpha;
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
}
"""

var piste_id: int = 0

var _hf: Heightfield = null
var _piste: Piste = null
var _difficulty: int = 0
var _preview: bool = false
var _preview_valid: bool = true
var _props_dirty: bool = true
var _center: PackedVector2Array = PackedVector2Array()   ## tracé lissé (xz) affiché
var _halfs: PackedFloat32Array = PackedFloat32Array()     ## demi-largeur (m) à chaque point affiché
var _steep: PackedFloat32Array = PackedFloat32Array()     ## pente locale (/100) à chaque point affiché
var _bad: PackedByteArray = PackedByteArray()             ## 1 = point d'un tronçon fautif (aperçu)
var _rowcol: PackedColorArray = PackedColorArray()        ## couleur de la pente réelle du tronçon (aperçu)
var _labels: Array[Label3D] = []
var _label_root: Node3D                          ## pente de chaque tronçon (aperçu seulement)
const BANK_H: float = 0.9                                 ## dévers maximal (m) du bord extérieur d'un virage
## Bosses, traces et neige dure selon la difficulté : une noire ne ressemble jamais à une verte.
const MOGULS: Array[float] = [0.0, 0.0, 0.45, 1.0]
const TRACKS: Array[float] = [0.0, 0.3, 0.65, 1.0]
const ICY: Array[float] = [0.0, 0.0, 0.25, 0.6]

var _ribbon: MeshInstance3D
var _markers: MultiMeshInstance3D
var _props: MeshInstance3D
var _ribbon_mat: ShaderMaterial
var _joined: bool = false            ## piste qui finit sur une autre (jonction) : pas d'arche, queue non redessinée
var _focus: int = 0                  ## 1 mise en avant, -1 estompée, 0 normale
var _closed: bool = false            ## fermée faute de neige (étape 6) : estompée

## Vue lointaine (caméra de la station au-delà de ~700 m, réglée par BuildController) : jalons masqués (moins
## d'un pixel de large à cette distance, 1 appel + ombres par piste) et panneaux sans ombre.
static var far_view: bool = false
## Fraîcheur du damage (0..1, réglée par GroomerView) partagée par tous les rubans (paramètre isolé « fresh »).
static var freshness: float = 0.0
static var _fresh_mats: Array[WeakRef] = []
static var _ribbon_shader: Shader = null
static var _marker_meshes: Dictionary = {}
static var _props_mat: StandardMaterial3D = null


func _init() -> void:
	_ribbon = MeshInstance3D.new()
	_ribbon.name = "Ribbon"
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _ribbon_shader == null:
		_ribbon_shader = Shader.new()
		_ribbon_shader.code = RIBBON_SHADER
	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = _ribbon_shader
	_ribbon_mat.set_shader_parameter("groomed", GROOMED)
	_ribbon_mat.set_shader_parameter("fresh", freshness)
	_fresh_mats.append(weakref(_ribbon_mat))
	_ribbon.material_override = _ribbon_mat
	add_child(_ribbon)
	_markers = MultiMeshInstance3D.new()
	_markers.name = "Markers"
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	_markers.multimesh = mm
	add_child(_markers)
	_props = MeshInstance3D.new()
	_props.name = "Signs"
	add_child(_props)
	_label_root = Node3D.new()
	_label_root.name = "SlopeLabels"   # étiquettes de pente de l'aperçu (créées une fois, réutilisées)
	add_child(_label_root)


func build(hf: Heightfield, piste: Piste) -> void:
	piste_id = piste.id
	_hf = hf
	_piste = piste
	_difficulty = clampi(piste.difficulty, 0, DIFFICULTY_COLORS.size() - 1)
	_ribbon_mat.set_shader_parameter("tint", DIFFICULTY_COLORS[_difficulty])
	_ribbon_mat.set_shader_parameter("moguls", MOGULS[_difficulty])
	_ribbon_mat.set_shader_parameter("tracks", TRACKS[_difficulty])
	_ribbon_mat.set_shader_parameter("icy", ICY[_difficulty])
	# Jonction : la queue commune avec la piste rejointe n'est pas redessinée (raccord propre, sans
	# double ruban) ; le ruban s'arrête un peu après le point de jonction, fondu dans la piste rejointe.
	_joined = piste.join_id != 0 and piste.shared_from > 0 and piste.shared_from < piste.path.size() - 1
	var disp: Array = _display(piste.path.slice(0, mini(piste.shared_from + 3, piste.path.size())) if _joined else piste.path)
	_center = disp[0]
	_sample_rows(piste, disp[1])
	_build_ribbon()
	_props_dirty = true
	if not _preview:
		_build_props()
	_apply_mode()


func set_preview(valid: bool) -> void:
	_preview = true
	_preview_valid = valid
	var any_bad: bool = false
	for b: int in _bad:
		if b != 0:
			any_bad = true
			break
	_ribbon_mat.set_shader_parameter("invalid_all", 1.0 if not valid and not any_bad else 0.0)
	_update_labels()
	_apply_mode()


func commit() -> void:
	_preview = false
	for l: Label3D in _labels:
		l.visible = false
	if _props_dirty and _piste != null:
		_build_props()
	_apply_mode()


## Nombre de triangles affichés (ruban + jalons + panneaux), pour les mesures de budget.
func triangle_count() -> int:
	var n: int = 0
	for mi: MeshInstance3D in [_ribbon, _props]:
		if mi.mesh != null and mi.visible:
			for s: int in mi.mesh.get_surface_count():
				var arr: Array = mi.mesh.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				n += idx.size() / 3 if not idx.is_empty() else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	var mm: MultiMesh = _markers.multimesh
	if _markers.visible and mm.mesh != null:
		var va: Array = mm.mesh.surface_get_arrays(0)
		n += (va[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3 * mm.instance_count
	return n


## Tracé lissé (xz) pour l'affichage : moyenne glissante pondérée (virages arrondis sur ~30 m,
## extrémités conservées) puis densification Catmull-Rom au pas ROW_STEP.
## Fraîcheur du damage sur toutes les pistes (0 skiée, 1 damage frais du matin).
static func set_freshness(v: float) -> void:
	var f: float = snappedf(clampf(v, 0.0, 1.0), 0.01)
	if is_equal_approx(f, freshness):
		return
	freshness = f
	var keep: Array[WeakRef] = []
	for w: WeakRef in _fresh_mats:
		var m: ShaderMaterial = w.get_ref() as ShaderMaterial
		if m != null:
			m.set_shader_parameter("fresh", f)
			keep.append(w)
	_fresh_mats = keep


static func display_path(path: PackedVector3Array) -> PackedVector2Array:
	return _display(path)[0]


## Comme display_path ; renvoie [points, position (fractionnaire) de chaque point affiché dans `path`].
static func _display(path: PackedVector3Array) -> Array:
	var src: PackedFloat32Array = PackedFloat32Array()
	var n: int = path.size()
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(n)
	for i: int in n:
		pts[i] = Vector2(path[i].x, path[i].z)
	if n < 3:
		for i: int in n:
			src.append(float(i))
		return [pts, src]
	for it: int in 4:
		var nxt: PackedVector2Array = pts.duplicate()
		for i: int in range(1, n - 1):
			var r: int = mini(2, mini(i, n - 1 - i))
			if r == 1:
				nxt[i] = (pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) * 0.25
			else:
				nxt[i] = (pts[i - 2] + pts[i - 1] * 4.0 + pts[i] * 6.0 + pts[i + 1] * 4.0 + pts[i + 2]) / 16.0
		pts = nxt
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in n - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, n - 1)]
		var sub: int = maxi(1, int(ceil(p1.distance_to(p2) / ROW_STEP)))
		for k: int in sub:
			var t: float = float(k) / float(sub)
			src.append(float(i) + t)
			var t2: float = t * t
			var t3: float = t2 * t
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(pts[n - 1])
	src.append(float(n - 1))
	return [out, src]


## Largeur, pente, défauts et couleur réelle de chaque point affiché (lus sur les échantillons de la piste).
func _sample_rows(piste: Piste, src: PackedFloat32Array) -> void:
	var rows: int = _center.size()
	var n: int = piste.path.size()
	_halfs.resize(rows)
	_steep.resize(rows)
	_bad.resize(rows)
	_rowcol.resize(rows)
	var sec_diff: PackedInt32Array = PackedInt32Array()
	sec_diff.resize(n)
	sec_diff.fill(_difficulty)
	if n >= 2 and piste.sample_slope.size() == n:
		for sec: Dictionary in piste.sections():
			for i: int in range(int(sec["from"]), int(sec["to"]) + 1):
				sec_diff[i] = Piste.difficulty_for(float(sec["max"]))
	for r: int in rows:
		var f: float = src[r] if r < src.size() else 0.0
		var i0: int = clampi(int(f), 0, maxi(n - 1, 0))
		var i1: int = mini(i0 + 1, maxi(n - 1, 0))
		var t: float = f - float(i0)
		_halfs[r] = lerpf(piste.half_width_at(i0), piste.half_width_at(i1), t)
		var sl: float = 0.0
		if piste.sample_slope.size() == n and n > 0:
			sl = lerpf(piste.sample_slope[i0], piste.sample_slope[i1], t)
		_steep[r] = clampf(sl / 100.0, 0.0, 2.0)
		var near: int = i0 if t < 0.5 else i1
		_bad[r] = 1 if piste.flags.size() == n and n > 0 and piste.flags[near] != 0 else 0
		_rowcol[r] = DIFFICULTY_COLORS[clampi(sec_diff[near] if n > 0 else _difficulty, 0, 3)]


## Pente de chaque tronçon (aperçu) : « 32 % » dans la couleur de sa pente réelle, « max 48 % » si un
## passage est nettement plus raide ; « ✕ » rouge sur un tronçon impossible.
func _update_labels() -> void:
	var secs: Array[Dictionary] = []
	if _preview and _piste != null and _piste.path.size() >= 2 and _piste.sample_slope.size() == _piste.path.size():
		secs = _piste.sections()
	while _labels.size() < secs.size():
		var lb: Label3D = Label3D.new()
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = true
		lb.pixel_size = 0.0009
		lb.font_size = 44
		lb.outline_size = 14
		lb.render_priority = 10
		lb.outline_render_priority = 9
		lb.outline_modulate = Color(0.98, 0.97, 0.94)
		lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_label_root.add_child(lb)
		_labels.append(lb)
	for i: int in _labels.size():
		var lb: Label3D = _labels[i]
		lb.visible = i < secs.size()
		if not lb.visible:
			continue
		var sec: Dictionary = secs[i]
		var mean: int = int(round(float(sec["mean"])))
		var mx: int = int(round(float(sec["max"])))
		var ok: bool = bool(sec["ok"])
		var txt: String = "%d %%" % mean
		if mx >= mean + 8:
			txt += " · max %d %%" % mx
		if not ok:
			txt = "× " + txt
		lb.text = txt
		lb.modulate = INVALID_COLOR if not ok else DIFFICULTY_COLORS[Piste.difficulty_for(float(sec["max"]))].darkened(0.1)
		var mid: Vector3 = sec["mid"]
		lb.position = Vector3(mid.x, facet_height(_hf, mid.x, mid.z) + 7.0, mid.z)


## Altitude exacte de la surface affichée par TerrainView (mêmes facettes, même choix de diagonale),
## et non l'interpolation bilinéaire : le ruban colle aux facettes sans les traverser.
static func facet_height(hf: Heightfield, wx: float, wz: float) -> float:
	var n: int = hf.size
	var fx: float = clampf(wx / hf.cell, 0.0, float(n - 1) - 0.001)
	var fz: float = clampf(wz / hf.cell, 0.0, float(n - 1) - 0.001)
	var x0: int = int(fx)
	var z0: int = int(fz)
	var tx: float = fx - x0
	var tz: float = fz - z0
	var i: int = z0 * n + x0
	var h00: float = hf.heights[i]
	var h10: float = hf.heights[i + 1]
	var h01: float = hf.heights[i + n]
	var h11: float = hf.heights[i + n + 1]
	if absf(h00 - h11) <= absf(h10 - h01):
		if tx >= tz:
			return h00 + tx * (h10 - h00) + tz * (h11 - h10)
		return h00 + tz * (h01 - h00) + tx * (h11 - h01)
	if tx + tz <= 1.0:
		return h00 + tx * (h10 - h00) + tz * (h01 - h00)
	return h11 + (1.0 - tx) * (h01 - h11) + (1.0 - tz) * (h10 - h11)


func _apply_mode() -> void:
	_ribbon_mat.set_shader_parameter("preview", 1.0 if _preview else 0.0)
	var c: Color = DIFFICULTY_COLORS[_difficulty] if _preview_valid else INVALID_COLOR
	c.a = 0.72
	_ribbon_mat.set_shader_parameter("preview_color", c)
	_markers.visible = not _preview and _focus >= 0 and not far_view
	_props.visible = not _preview
	_props.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far_view \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_ribbon_mat.set_shader_parameter("dim", 1.0 if (_focus < 0 or _closed) and not _preview else 0.0)
	_ribbon_mat.set_shader_parameter("glow", 1.0 if _focus > 0 and not _preview else 0.0)


## Relit PisteView.far_view (passage vue proche / vue lointaine).
func refresh_detail() -> void:
	_apply_mode()


## Piste fermée faute de neige (étape 6) : ruban estompé, comme une piste hors de la chaîne en avant.
func set_closed(closed: bool) -> void:
	if closed == _closed:
		return
	_closed = closed
	_apply_mode()


## Mise en avant d'une chaîne (toucher une remontée ou une piste) : 1 = en avant, -1 = estompée, 0 = normale.
func set_focus(state: int) -> void:
	_focus = clampi(state, -1, 1)
	_apply_mode()


## Direction (xz, unitaire) du tracé lissé au point i.
func _dir_at(i: int) -> Vector2:
	var n: int = _center.size()
	var d: Vector2 = _center[mini(i + 1, n - 1)] - _center[maxi(i - 1, 0)]
	return d.normalized() if d.length_squared() > 1e-6 else Vector2(0.0, 1.0)


func _build_ribbon() -> void:
	var rows: int = _center.size()
	if rows < 2:
		_ribbon.mesh = null
		return
	var cols: int = ACROSS.size()
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	verts.resize(rows * cols)
	norms.resize(rows * cols)
	uvs.resize(rows * cols)
	uv2s.resize(rows * cols)
	colors.resize(rows * cols)
	# Longueur cumulée (fondu des extrémités sur ~5 m).
	var total: float = 0.0
	for i: int in range(1, rows):
		total += _center[i].distance_to(_center[i - 1])
	var along: float = 0.0
	var k: int = 0
	for i: int in rows:
		if i > 0:
			along += _center[i].distance_to(_center[i - 1])
		var c: Vector2 = _center[i]
		var dir: Vector2 = _dir_at(i)
		var side: Vector2 = Vector2(-dir.y, dir.x)
		var fade: float = clampf(minf(along, total - along) / 5.0 + 0.25, 0.0, 1.0)
		var col: Color = _rowcol[i] if i < _rowcol.size() else Color.WHITE
		col.a = fade
		var half: float = _halfs[i] if i < _halfs.size() else Piste.WIDTH * 0.5
		# Dévers : dans un virage, le bord extérieur est relevé (jusqu'à BANK_H), comme une piste damée
		# en appui ; la courbure se mesure sur ±15 m du tracé lissé.
		var d0: Vector2 = _center[i] - _center[maxi(i - 3, 0)]
		var d1: Vector2 = _center[mini(i + 3, rows - 1)] - _center[i]
		var turn: float = 0.0
		if d0.length() > 1.0 and d1.length() > 1.0:
			turn = d0.normalized().angle_to(d1.normalized()) / ((d0.length() + d1.length()) * 0.5)   # rad/m
		var bank: float = clampf(absf(turn) / 0.02, 0.0, 1.0) * BANK_H * minf(fade * 2.0, 1.0)
		# Côté extérieur : à l'opposé du centre du virage (d1 - d0 pointe vers l'intérieur).
		var outer: float = -signf(side.dot(d1.normalized() - d0.normalized()))
		var steep: float = _steep[i] if i < _steep.size() else 0.0
		var bad: bool = i < _bad.size() and _bad[i] != 0
		for j: int in cols:
			var u: float = ACROSS[j]
			var q: Vector2 = c + side * (u * half)
			var raise: float = clampf(u * outer, 0.0, 1.0) * bank
			verts[k] = Vector3(q.x, facet_height(_hf, q.x, q.y) + LIFT + raise, q.y)
			uvs[k] = Vector2(u, along)
			uv2s[k] = Vector2(half, -maxf(steep, 0.01) if bad else steep)
			colors[k] = col
			k += 1
	# Normales lisses depuis la grille du ruban (la neige damée paraît lisse, le relief reste facetté).
	for i: int in rows:
		var ia: int = maxi(i - 1, 0) * cols
		var ib: int = mini(i + 1, rows - 1) * cols
		for j: int in cols:
			var ja: int = maxi(j - 1, 0)
			var jb: int = mini(j + 1, cols - 1)
			var t_along: Vector3 = verts[ib + j] - verts[ia + j]
			var t_across: Vector3 = verts[i * cols + jb] - verts[i * cols + ja]
			var nrm: Vector3 = t_along.cross(t_across)
			if nrm.y < 0.0:
				nrm = -nrm
			norms[i * cols + j] = nrm.normalized() if nrm.length_squared() > 1e-8 else Vector3.UP
	# Sens d'enroulement : face avant (horaire pour Godot) tournée vers le ciel.
	var e_across: Vector3 = verts[1] - verts[0]
	var e_along: Vector3 = verts[cols] - verts[0]
	var flip: bool = e_along.cross(e_across).y < 0.0
	var idx: PackedInt32Array = PackedInt32Array()
	idx.resize((rows - 1) * (cols - 1) * 6)
	var w: int = 0
	for i: int in rows - 1:
		for j: int in cols - 1:
			var a: int = i * cols + j
			var b: int = a + 1
			var c2: int = a + cols
			var d: int = c2 + 1
			idx[w] = a
			idx[w + 1] = c2 if flip else b
			idx[w + 2] = d
			idx[w + 3] = a
			idx[w + 4] = d
			idx[w + 5] = b if flip else c2
			w += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_ribbon.mesh = am


func _build_props() -> void:
	_props_dirty = false
	_build_markers()
	var rows: int = _center.size()
	if rows < 2:
		_props.mesh = null
		return
	var k: MeshKit = MeshKit.new()
	_add_start_sign(k)
	if not _joined:
		_add_finish_arch(k)
	var m: ArrayMesh = k.commit()
	if _props_mat == null:
		_props_mat = StandardMaterial3D.new()
		_props_mat.vertex_color_use_as_albedo = true
		_props_mat.vertex_color_is_srgb = true
		_props_mat.roughness = 0.7
	m.surface_set_material(0, _props_mat)
	_props.mesh = m


func _build_markers() -> void:
	var mm: MultiMesh = _markers.multimesh
	mm.mesh = marker_mesh(_difficulty)
	var xf: Array[Transform3D] = []
	var rows: int = _center.size()
	if rows >= 2:
		var along: float = 0.0
		var next_at: float = MARKER_STEP * 0.5
		for i: int in range(1, rows):
			var seg: float = _center[i].distance_to(_center[i - 1])
			while next_at <= along + seg and seg > 0.0:
				var t: float = (next_at - along) / seg
				var c: Vector2 = _center[i - 1].lerp(_center[i], t)
				var half: float = (_halfs[i] if i < _halfs.size() else Piste.WIDTH * 0.5) * ACROSS[ACROSS.size() - 2] + MARKER_OUT
				var dir: Vector2 = _dir_at(i)
				var side: Vector2 = Vector2(-dir.y, dir.x)
				var yaw: float = atan2(dir.x, dir.y)
				for sgn: float in [-1.0, 1.0]:
					var q: Vector2 = c + side * (half * sgn)
					var h: float = facet_height(_hf, q.x, q.y) - 0.3
					# Légère variation d'inclinaison : jalons plantés à la main, pas au cordeau.
					var lean: float = (float(SimRng.hash2(int(q.x), int(q.y), 31)) / 4294967295.0 - 0.5) * 0.08
					var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean) * Basis.from_scale(MARKER_SCALE)
					xf.append(Transform3D(b, Vector3(q.x, h, q.y)))
				next_at += MARKER_STEP
			along += seg
	mm.instance_count = xf.size()
	for i: int in xf.size():
		mm.set_instance_transform(i, xf[i])


## Jalon : piquet de la couleur de difficulté, bande blanche réfléchissante, pied sombre.
## Un maillage par difficulté (couleurs de sommet), partagé entre toutes les pistes.
static func marker_mesh(difficulty: int) -> ArrayMesh:
	if _marker_meshes.has(difficulty):
		return _marker_meshes[difficulty]
	var col: Color = DIFFICULTY_COLORS[difficulty]
	var k: MeshKit = MeshKit.new()
	var r: float = 0.09   # piquet fin (≈ 25 cm affiché) : jalon, pas poteau
	k.box(Vector3(0.0, 0.6, 0.0), Vector3(r, 0.9, r), Color(0.22, 0.22, 0.24))
	k.box(Vector3(0.0, 2.15, 0.0), Vector3(r, 0.65, r), col)
	k.box(Vector3(0.0, 3.05, 0.0), Vector3(r, 0.25, r), Color(0.96, 0.96, 0.94) if difficulty != 3 else Color(0.98, 0.8, 0.2))
	k.box(Vector3(0.0, 3.55, 0.0), Vector3(r * 1.25, 0.25, r * 1.25), col)
	var m: ArrayMesh = k.commit()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.6
	m.surface_set_material(0, mat)
	_marker_meshes[difficulty] = m
	return m


## Contour (plan local x/y, rayon ~1) de la plaque selon la difficulté :
## rond (verte), carré (bleue), triangle (rouge), losange (noire).
static func sign_outline(difficulty: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	match difficulty:
		0:
			for i: int in 16:
				var a: float = TAU * i / 16.0
				out.append(Vector2(cos(a), sin(a)))
		1:
			for v: Vector2 in [Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(0.85, 0.85), Vector2(-0.85, 0.85)]:
				out.append(v)
		2:
			for i: int in 3:
				var a: float = PI * 0.5 + TAU * i / 3.0
				out.append(Vector2(cos(a), sin(a) + 0.18) * 1.1)
		_:
			for v: Vector2 in [Vector2(0.0, -1.1), Vector2(1.1, 0.0), Vector2(0.0, 1.1), Vector2(-1.1, 0.0)]:
				out.append(v)
	return out


## Plaque extrudée convexe (centre c, axe horizontal r, normale n) ; faces avant et arrière.
static func _plate(k: MeshKit, c: Vector3, r: Vector3, n: Vector3, outline: PackedVector2Array, scale: float, depth: float, col: Color, side_col: Color) -> void:
	var front: Array[Vector3] = []
	var back: Array[Vector3] = []
	for p: Vector2 in outline:
		var w: Vector3 = c + r * (p.x * scale) + Vector3.UP * (p.y * scale)
		front.append(w + n * depth)
		back.append(w - n * depth)
	var cf: Vector3 = c + n * depth
	var cb: Vector3 = c - n * depth
	var cnt: int = front.size()
	for i: int in cnt:
		var j: int = (i + 1) % cnt
		k.tri(cf, front[i], front[j], col, MeshKit.KIND_PLAIN, n)
		k.tri(cb, back[j], back[i], col, MeshKit.KIND_PLAIN, -n)
		var mid: Vector3 = (front[i] + front[j]) * 0.5
		k.quad(front[i], front[j], back[j], back[i], side_col, MeshKit.KIND_PLAIN, mid - c)


## Panneau de départ : poteau, plaque blanche bordée et forme colorée sur les deux faces.
func _add_start_sign(k: MeshKit) -> void:
	var c: Vector2 = _center[0]
	var dir: Vector2 = _dir_at(0)
	var side: Vector2 = Vector2(-dir.y, dir.x)
	# Côté du panneau : celui qui regarde le plus vers l'aval de la carte (vers la caméra habituelle).
	var sgn: float = 1.0 if side.y >= 0.0 else -1.0
	var q: Vector2 = c + side * sgn * ((_halfs[0] if not _halfs.is_empty() else Piste.WIDTH * 0.5) + 2.5) + dir * 4.0
	var base: Vector3 = Vector3(q.x, facet_height(_hf, q.x, q.y) - 0.4, q.y)
	var wood: Color = Color(0.36, 0.25, 0.18)
	var white: Color = Color(0.97, 0.96, 0.93)
	var col: Color = DIFFICULTY_COLORS[_difficulty]
	# Repère local : +z = sens de la descente ; tout est construit à l'échelle 1 puis agrandi.
	k.xform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)).scaled(Vector3.ONE * PROP_SCALE), base)
	# Portique de départ : deux poteaux de bois, linteau anthracite coiffé de neige, plaque de la forme
	# de difficulté (liseré blanc) au centre, petit fanion rouge alpin au sommet.
	var anth: Color = Color(0.20, 0.21, 0.24)
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * 1.25, 2.6, -0.3), Vector3(0.13, 2.6, 0.13), wood)
	k.box(Vector3(0.0, 5.25, -0.3), Vector3(1.55, 0.2, 0.2), anth)
	k.box(Vector3(0.0, 5.5, -0.3), Vector3(1.5, 0.07, 0.17), Color(0.96, 0.96, 0.95))
	k.box(Vector3(0.0, 2.75, -0.3), Vector3(1.2, 0.07, 0.07), wood.darkened(0.15))
	k.box(Vector3(1.25, 6.2, -0.3), Vector3(0.04, 0.75, 0.04), anth)
	k.tri(Vector3(1.29, 6.85, -0.3), Vector3(1.29, 6.35, -0.3), Vector3(2.05, 6.6, -0.3), Color(0.78, 0.2, 0.24), MeshKit.KIND_PLAIN, Vector3.BACK)
	k.tri(Vector3(1.29, 6.85, -0.3), Vector3(1.29, 6.35, -0.3), Vector3(2.05, 6.6, -0.3), Color(0.78, 0.2, 0.24), MeshKit.KIND_PLAIN, Vector3.FORWARD)
	var plate_c: Vector3 = Vector3(0.0, 4.0, 0.0)
	# Liseré blanc qui suit la forme (lisible sur fond de neige comme sur la forêt), forme colorée devant.
	var outline: PackedVector2Array = sign_outline(_difficulty)
	var rim: float = 1.22 if _difficulty == 2 else 1.14
	_plate(k, plate_c, Vector3.RIGHT, Vector3.BACK, outline, 0.95 * rim, 0.08, white, Color(0.75, 0.74, 0.72))
	_plate(k, plate_c, Vector3.RIGHT, Vector3.BACK, outline, 0.95, 0.12, col, col.darkened(0.3))
	k.xform = Transform3D.IDENTITY


## Arche d'arrivée : deux mâts aux bords de la piste et banderole colorée bordée de blanc.
func _add_finish_arch(k: MeshKit) -> void:
	var last: int = _center.size() - 1
	var c: Vector2 = _center[last]
	var dir: Vector2 = _dir_at(last)
	var side: Vector2 = Vector2(-dir.y, dir.x)
	c -= dir * 6.0
	var half: float = (_halfs[last] if last < _halfs.size() else Piste.WIDTH * 0.5) * 0.92
	var col: Color = DIFFICULTY_COLORS[_difficulty]
	var white: Color = Color(0.97, 0.96, 0.93)
	var pole: Color = Color(0.3, 0.3, 0.33)
	var tops: Array[Vector3] = []
	for sgn: float in [-1.0, 1.0]:
		var q: Vector2 = c + side * (half * sgn)
		var b: Vector3 = Vector3(q.x, facet_height(_hf, q.x, q.y) - 0.4, q.y)
		k.xform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)).scaled(Vector3.ONE * PROP_SCALE), b)
		k.box(Vector3(0.0, 3.4, 0.0), Vector3(0.2, 3.4, 0.2), pole)
		k.box(Vector3(0.0, 6.95, 0.0), Vector3(0.28, 0.15, 0.28), col)
		tops.append(b + Vector3.UP * 6.4 * PROP_SCALE)
	k.xform = Transform3D.IDENTITY
	# Banderole : bande colorée encadrée de deux rangs de damier (motif d'arrivée), légère flèche.
	var segs: int = 12
	var n: Vector3 = Vector3(dir.x, 0.0, dir.y)
	var dark: Color = Color(0.16, 0.16, 0.18)
	for s: int in segs:
		var t0: float = float(s) / segs
		var t1: float = float(s + 1) / segs
		var p0: Vector3 = tops[0].lerp(tops[1], t0) + Vector3.DOWN * (sin(t0 * PI) * 0.6)
		var p1: Vector3 = tops[0].lerp(tops[1], t1) + Vector3.DOWN * (sin(t1 * PI) * 0.6)
		var bands: Array[Array] = [
			[0.0, 0.45, white if s % 2 == 0 else dark],
			[0.45, 1.75, col],
			[1.75, 2.2, dark if s % 2 == 0 else white],
		]
		for band: Array in bands:
			var y0: float = -float(band[1])
			var y1: float = -float(band[0])
			var bc: Color = band[2]
			var a0: Vector3 = p0 + Vector3.UP * y0
			var a1: Vector3 = p1 + Vector3.UP * y0
			var b1: Vector3 = p1 + Vector3.UP * y1
			var b0: Vector3 = p0 + Vector3.UP * y1
			k.quad(a0 + n * 0.06, a1 + n * 0.06, b1 + n * 0.06, b0 + n * 0.06, bc, MeshKit.KIND_PLAIN, n)
			k.quad(a0 - n * 0.06, a1 - n * 0.06, b1 - n * 0.06, b0 - n * 0.06, bc, MeshKit.KIND_PLAIN, -n)
