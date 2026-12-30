shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Ombre portée d'un sapin : sa silhouette couchée sur la pente, à l'opposé du soleil. Remplace le rendu d'ombre de toute la forêt.
uniform sampler2D sheet : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 sun = vec3(0.4, 0.5, 0.4);
uniform float strength = 0.45;
uniform vec3 tint = vec3(0.30, 0.38, 0.58);
varying vec2 cuv;
varying float fade;
varying float far;       // 0 au pied, 1 à la cime : la pénombre s'élargit en s'éloignant de l'arbre
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float sw = length(MODEL_MATRIX[0].xyz);
	float sh = length(MODEL_MATRIX[1].xyz);
	vec2 dir = normalize(-sun.xz + vec2(1e-5));
	float len = min(length(sun.xz) / max(sun.y, 0.05), 1.7);
	vec2 g = dir * (VERTEX.y + 5.0) * sh * len + vec2(-dir.y, dir.x) * VERTEX.x * sw;
	vec2 sl = INSTANCE_CUSTOM.xy;
	vec3 w = o + vec3(g.x, 0.45 + dot(sl, g), g.y);
	far = 1.0 - UV.y;
	cuv = (vec2(floor(INSTANCE_CUSTOM.z * 7.99), 0.0) + UV) / vec2(8.0, 3.0);
	fade = 1.0 - smoothstep(260.0, 420.0, distance(INV_VIEW_MATRIX[3].xyz, o));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	ALBEDO = tint;
	float a = textureLod(sheet, cuv, 0.8 + 3.0 * far).a;
	ALPHA = smoothstep(0.12, 0.85 - 0.2 * far, a) * strength * fade * (1.0 - 0.55 * far * far);
}
