class_name ChimneySmoke
extends MultiMeshInstance3D
## Étape 14 (lot X, réalisme) : fumée des cheminées du village, en aplats d'illustration (bouffées rondes
## crème à bord net, qui montent, s'élargissent et dérivent avec le vent avant de s'effacer).
## Rendu : un seul MultiMesh pour tout le village (1 appel de dessin, aucune ombre), PUFFS quads par
## cheminée, animés et orientés face à la caméra dans le shader (aucun calcul par image côté GDScript).
## Au-delà de FAR_DIST (m de la caméra), les bouffées sont repliées dans le shader (rien n'est dessiné).
## Le soir, la fumée prend la teinte bleutée de la nuit (set_evening, réglé avec les fenêtres).

const PUFFS: int = 5                ## bouffées par cheminée
const FAR_DIST: float = 520.0       ## LOD : plus de fumée au-delà (m)
const MAX_CHIMNEYS: int = 160       ## plafond (budget de sommets)

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 day_col : source_color = vec3(0.80, 0.81, 0.85);   // gris perle : lisible sur la neige
uniform vec3 night_col : source_color = vec3(0.62, 0.64, 0.76);
uniform float evening = 0.0;
uniform vec2 wind = vec2(0.8, 0.6);
uniform float far_dist = 520.0;
uniform float rise = 11.0;          // hauteur de la colonne (m), exagérée pour la vue de dessus
uniform float scale = 1.0;

varying float v_alpha;
varying vec2 v_uv;

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = INSTANCE_CUSTOM.r;
	float seed = INSTANCE_CUSTOM.g;
	float t = fract(TIME * (0.085 + seed * 0.03) + phase);
	vec3 c = base + vec3(wind.x, 0.0, wind.y) * (t * t * 7.0 + t * 1.2) * scale
			+ vec3(0.0, t * rise * scale, 0.0)
			+ vec3(sin(seed * 31.0 + t * 5.0), 0.0, cos(seed * 17.0 + t * 4.0)) * 0.5 * t;
	float dist = length(c - CAMERA_POSITION_WORLD);
	float lod = 1.0 - smoothstep(far_dist * 0.85, far_dist, dist);
	float size = mix(1.1, 3.8, sqrt(t)) * scale * (0.85 + seed * 0.3) * step(0.001, lod);
	v_alpha = smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.55, 1.0, t)) * lod;
	v_uv = VERTEX.xy;
	vec3 w = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	float r = length(v_uv) * 2.0;
	float fw = fwidth(r) * 1.2 + 0.01;
	float disc = 1.0 - smoothstep(1.0 - fw, 1.0, r);
	// Petit modelé d'aplat : le bas de la bouffée un peu plus sombre (comme une illustration).
	float shade = mix(0.80, 1.06, smoothstep(-0.5, 0.3, v_uv.y));
	ALBEDO = mix(day_col, night_col, evening) * shade;
	ALPHA = disc * v_alpha * 0.82;
}
"""

static var _material: ShaderMaterial
static var _quad: ArrayMesh

var chimney_count: int = 0


func _init() -> void:
	name = "ChimneySmoke"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = material()


static func material() -> ShaderMaterial:
	if _material == null:
		var sh: Shader = Shader.new()
		sh.code = SHADER_CODE
		_material = ShaderMaterial.new()
		_material.shader = sh
		_material.set_shader_parameter("far_dist", FAR_DIST)
	return _material


static func _quad_mesh() -> ArrayMesh:
	if _quad == null:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0),
				Vector3(0.5, 0.5, 0), Vector3(-0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)])
		_quad = ArrayMesh.new()
		_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _quad


## Le soir (0..1) : fumée bleutée de nuit.
static func set_evening(t: float) -> void:
	material().set_shader_parameter("evening", clampf(t, 0.0, 1.0))


## Sorties de cheminée (repère du parent) : une colonne de PUFFS bouffées par point.
func set_points(points: PackedVector3Array) -> void:
	var n: int = mini(points.size(), MAX_CHIMNEYS)
	chimney_count = n
	if n == 0:
		multimesh = null
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad_mesh()
	mm.instance_count = n * PUFFS
	for i: int in n:
		var p: Vector3 = points[i]
		var seed: float = fposmod(sin(p.x * 12.9898 + p.z * 78.233) * 43758.5453, 1.0)
		for j: int in PUFFS:
			var k: int = i * PUFFS + j
			mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, p))
			mm.set_instance_custom_data(k, Color(float(j) / PUFFS + seed * 0.13, seed, 0.0, 0.0))
	# Bornes larges : les bouffées sortent du point d'origine (montée, dérive).
	mm.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 4000, 8000))
	multimesh = mm
