shader_type spatial;
// Lac de montagne : eau qui ondule et reflète le ciel ; en hiver, une banquise neigeuse gagne depuis les rives.
render_mode cull_disabled, depth_draw_opaque;

uniform float summer = 0.0;
varying vec3 wp;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fb(vec2 p) { return vn(p) * 0.55 + vn(p * 2.1 + 3.7) * 0.3 + vn(p * 4.3 + 1.1) * 0.15; }

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 q = wp.xz;
	float r = length(UV);
	float t = TIME * 0.35;
	vec2 e = vec2(0.6, 0.0);
	float a = fb(q * 0.22 + t) + fb(q * 0.31 - t * 0.7);
	float ax = fb((q + e.xy) * 0.22 + t) + fb((q + e.xy) * 0.31 - t * 0.7);
	float az = fb((q + e.yx) * 0.22 + t) + fb((q + e.yx) * 0.31 - t * 0.7);
	float ice = smoothstep(-0.06, 0.05, r + (fb(q * 0.05) - 0.5) * 0.55 - mix(0.46, 1.25, summer));
	vec3 deep = mix(vec3(0.020, 0.085, 0.125), vec3(0.030, 0.150, 0.170), smoothstep(0.4, 1.0, r));
	float snow = smoothstep(0.35, 0.62, fb(q * 0.09 + 9.0));
	vec3 frozen = mix(vec3(0.42, 0.56, 0.66), vec3(0.80, 0.84, 0.90), snow);
	ALBEDO = mix(deep, frozen, ice);
	vec3 n = normalize(vec3((a - ax) * 0.16, 1.0, (a - az) * 0.16));
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(n, vec3(0.0, 1.0, 0.0), ice), 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = vec3(0.30, 0.42, 0.60) * fres * 0.32 * (1.0 - ice);
	ROUGHNESS = mix(0.12, 0.75, ice);
	SPECULAR = mix(0.6, 0.3, ice);
}
