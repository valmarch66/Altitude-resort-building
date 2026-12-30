shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled, shadows_disabled;
// Sapins : deux triangles face à la caméra. L'image est choisie dans une planche de 8 angles x 3 hauteurs de vue
// (tools/blender/sapin_vues.py). R lumière et creux, G neige, B teinte des aiguilles, A découpe.
#include "res://render/street/common.gdshaderinc"
uniform sampler2D sheet : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D bare : hint_default_white, filter_linear_mipmap, repeat_disable;   // même arbre sans neige
uniform sampler2D larch : hint_default_white, filter_linear_mipmap, repeat_disable;       // mélèze en aiguilles
uniform sampler2D larch_bare : hint_default_white, filter_linear_mipmap, repeat_disable;  // mélèze nu, l'hiver
uniform float back = 0.2;
uniform float leaf = 0.0;                                       // part des mélèzes qui portent leurs aiguilles
uniform vec3 larch_col : source_color = vec3(0.30, 0.38, 0.14);  // vert tendre, vert, or selon le mois
uniform float cover = 0.8;
uniform vec3 green : source_color = vec3(0.135, 0.205, 0.130);
varying flat vec4 cells;      // colonne et rangée principales, puis voisines
varying flat vec4 look;       // part de la voisine, teinte propre, neige propre, ombre de nuage
varying vec2 cuv;
varying vec3 n_side;
varying vec3 n_face;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float sw = length(MODEL_MATRIX[0].xyz);
	float sh = length(MODEL_MATRIX[1].xyz);
	vec3 c = o + vec3(0.0, 5.0 * sh, 0.0);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 d = normalize(eye - c);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), d) + vec3(1e-5, 0.0, 0.0));
	vec3 u = cross(d, r);
	float az = (atan(-d.z, d.x) - atan(-MODEL_MATRIX[0].z, MODEL_MATRIX[0].x)) / 6.2831853 * 8.0;
	float el = degrees(asin(clamp(d.y, -1.0, 1.0)));
	float ev = el < 34.0 ? (el - 10.0) / 24.0 : 1.0 + (el - 34.0) / 26.0;
	ev = clamp(ev, 0.0, 2.0);
	vec2 near = vec2(floor(az + 0.5), floor(ev + 0.5));
	vec2 off = vec2(az, ev) - near;
	vec2 other = near;
	if (abs(off.x) > abs(off.y)) { other.x += sign(off.x); } else { other.y = clamp(near.y + sign(off.y), 0.0, 2.0); }
	cells = vec4(mod(near.x, 8.0), near.y, mod(other.x, 8.0), other.y);
	float rnd = hsh(o.xz);
	float kind = INSTANCE_CUSTOM.x < 0.5 ? 0.0 : (fract(rnd * 7.7) < leaf ? 1.0 : 2.0);
	look = vec4(smoothstep(0.30, 0.50, max(abs(off.x), abs(off.y))) * 0.5, rnd, fract(rnd * 17.3), kind);
	cuv = UV;
	n_side = r * (UV.x * 2.0 - 1.0) * 1.9;
	n_face = d;
	VERTEX = c + r * VERTEX.x * sw + u * VERTEX.y * sh + d * 1.2;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec2 q = clamp(cuv, vec2(0.004), vec2(0.996));
	vec2 dx = dFdx(cuv) / vec2(8.0, 3.0) * 1.35;
	vec2 dy = dFdy(cuv) / vec2(8.0, 3.0) * 1.35;
	vec4 t;
	if (look.w > 1.5) {
		t = textureGrad(larch_bare, (q + cells.xy) / vec2(8.0, 3.0), dx, dy);
		if (look.x > 0.01) { t = mix(t, textureGrad(larch_bare, (q + cells.zw) / vec2(8.0, 3.0), dx, dy), look.x); }
	} else if (look.w > 0.5) {
		t = textureGrad(larch, (q + cells.xy) / vec2(8.0, 3.0), dx, dy);
		if (look.x > 0.01) { t = mix(t, textureGrad(larch, (q + cells.zw) / vec2(8.0, 3.0), dx, dy), look.x); }
		t.r *= 1.25;
		t.g = t.r * 0.9 * smoothstep(0.3, 0.8, cover);
	} else if (cover > 0.35) {
		t = textureGrad(sheet, (q + cells.xy) / vec2(8.0, 3.0), dx, dy);
		if (look.x > 0.01) { t = mix(t, textureGrad(sheet, (q + cells.zw) / vec2(8.0, 3.0), dx, dy), look.x); }
	} else {
		t = textureGrad(bare, (q + cells.xy) / vec2(8.0, 3.0), dx, dy);
		if (look.x > 0.01) { t = mix(t, textureGrad(bare, (q + cells.zw) / vec2(8.0, 3.0), dx, dy), look.x); }
		t.r *= 1.35;
	}
	float lod = max(0.0, log2(max(length(dx) * 2048.0, length(dy) * 1152.0)));
	ALPHA = t.a * (1.0 + lod * (look.w > 1.5 ? 0.8 : 0.35));
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	float s = smoothstep(0.16, 0.86, t.g * mix(0.80, 1.20, look.z)) * smoothstep(0.05, 0.75, cover);
	float shade = 0.10 + 1.30 * t.r;
	vec3 base = look.w < 0.5 ? green : look.w < 1.5 ? larch_col : vec3(0.16, 0.125, 0.105);
	vec3 g = base * mix(vec3(0.72, 0.86, 1.0), vec3(1.30, 1.12, 0.74), clamp(t.b * 0.75 + (look.y - 0.5) * 0.5, 0.0, 1.0));
	ALBEDO = mix(g * shade * mix(1.35, 1.0, cover), vec3(0.84, 0.86, 0.90) * (0.50 + 0.80 * t.r), s);
	vec3 n = normalize(n_side + n_face * 0.8 + vec3(0.0, mix(0.35, 0.95, s), 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
	EMISSION = g * shade * (1.0 - s) * back;     // aiguilles à contre-jour : la lumière traverse
}
