shader_type spatial;
render_mode cull_back, diffuse_burley;
// Relief de la station : neige travaillée par le vent, barres rocheuses photographiées, alpage l'été.
#include "res://render/street/common.gdshaderinc"
uniform sampler2DArray mat_n : hint_default_transparent, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float snowline = -9999.0;
varying vec3 wpos;
varying vec3 wn;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
vec3 crag(vec3 w, vec3 n, float size) {
	vec3 k = pow(abs(n), vec3(4.0));
	k /= k.x + k.y + k.z;
	return texture(rock_tex, vec2(w.z, -w.y) / size).rgb * k.x + texture(rock_tex, w.xz / size).rgb * k.y + texture(rock_tex, vec2(w.x, -w.y) / size).rgb * k.z;
}
float gully(vec2 p, float y) {
	float r = abs(vnoise(vec2(p.x / 38.0 + y * 0.005, p.y / 38.0)) - 0.5) * 2.0;
	return r * 0.60 + vnoise(p / 15.0 + 5.0) * 0.27 + vnoise(p / 6.0 + y / 14.0) * 0.13;
}
void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float close = 1.0 - smoothstep(60.0, 260.0, dist);
	float slope0 = 1.0 - wn.y;
	float steep = smoothstep(0.06, 0.26, slope0);
	float a = fbm(p / 60.0);
	float b = fbm(p / 9.0 + wpos.y / 26.0);
	vec3 n = normalize(wn);
	float r0 = 0.5;
	// Couloirs et arêtes sur les versants ; douces ondulations soufflées par le vent sur le plat.
	if (steep > 0.01) {
		float e = 5.0;
		r0 = gully(p, wpos.y);
		n = normalize(n + vec3(gully(p + vec2(e, 0.0), wpos.y) - r0, 0.0, gully(p + vec2(0.0, e), wpos.y) - r0) * -1.7 * steep);
	}
	float e2 = 1.6;
	float s0 = vnoise(p / 11.0) + 0.5 * vnoise(vec2(p.x * 0.83 + p.y * 0.55, p.y * 0.83 - p.x * 0.55) / vec2(2.6, 8.0));
	float sx = vnoise((p + vec2(e2, 0.0)) / 11.0) + 0.5 * vnoise(vec2((p.x + e2) * 0.83 + p.y * 0.55, p.y * 0.83 - (p.x + e2) * 0.55) / vec2(2.6, 8.0));
	float sz = vnoise((p + vec2(0.0, e2)) / 11.0) + 0.5 * vnoise(vec2(p.x * 0.83 + (p.y + e2) * 0.55, (p.y + e2) * 0.83 - p.x * 0.55) / vec2(2.6, 8.0));
	n = normalize(n - vec3(sx - s0, 0.0, sz - s0) * 0.26 * mix(0.35, 1.0, close));
	vec3 g1 = crag(wpos, normalize(wn), 190.0);
	vec3 g2 = crag(wpos, normalize(wn), 43.0);
	float stone = g1.g * 0.40 + g1.b * 0.25 + g2.r * 0.35;
	float slope = 1.0 - n.y + (stone - 0.5) * -0.34;
	float rock = smoothstep(0.30, 0.44, slope + (b - 0.5) * 0.20 + (r0 - 0.4) * 0.12) * steep;
	float snow = smoothstep(snowline - 25.0, snowline + 25.0, wpos.y + (a - 0.5) * 60.0);
	vec3 rk = mix(vec3(0.15, 0.17, 0.215), vec3(0.34, 0.34, 0.36), b) * (0.25 + 1.5 * stone);
	rk = mix(rk, vec3(0.78, 0.81, 0.87), snow * smoothstep(0.50, 0.74, vnoise(p / 9.0 + 2.0) * 0.30 + vnoise(p / 3.4) * 0.16 + n.y * 0.46) * 0.75);
	vec3 sn = vec3(0.81, 0.81, 0.815) * (0.92 + 0.08 * a + 0.05 * r0);
	sn = mix(sn, sn * vec3(0.90, 0.95, 1.06), clamp((1.0 - COLOR.r) * 5.0 + (0.6 - s0) * 0.5, 0.0, 0.8));
	// Prairie : grandes nappes, touffes et brins de près, fleurs éparses. Rien de tout cela ne compte sous la neige.
	vec3 grass = mix(vec3(0.23, 0.30, 0.095), vec3(0.36, 0.38, 0.15), vnoise(p / 27.0) * 0.7 + 0.3 * vnoise(p / 7.0)) * (0.88 + 0.26 * a);
	if (snow < 0.99 && dist < 190.0) {
		float nearby = 1.0 - smoothstep(60.0, 190.0, dist);
		float fine = 1.0 - smoothstep(18.0, 75.0, dist);
		float tufts = vnoise(p * 1.9) * 0.6 + vnoise(p * 4.7 + 3.0) * 0.4;
		float blades = vnoise(vec2(p.x * 21.0 + p.y * 6.0, p.y * 7.0 - p.x * 2.0));
		grass *= mix(1.0, 0.72 + 0.56 * tufts, nearby) * mix(1.0, 0.70 + 0.60 * blades, fine);
		vec2 fc = floor(p * 2.6);
		float fh = hsh(fc);
		float fl = step(0.955, fh) * smoothstep(0.55, 0.75, vnoise(p / 8.0 + 11.0)) * (1.0 - smoothstep(0.10, 0.17, length(fract(p * 2.6) - vec2(0.3 + 0.4 * hsh(fc + 7.0), 0.5))));
		grass = mix(grass, fh > 0.98 ? vec3(0.80, 0.68, 0.16) : vec3(0.80, 0.80, 0.76), fl * nearby);
	}
	vec3 c = mix(mix(grass, sn, snow), rk, rock);
	c *= mix(1.0, COLOR.r, 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	if (dist < 160.0) {
		vec3 t = texture(mat_n, vec3(p / 5.0, 6.0)).rgb;
		NORMAL = bump(NORMAL, VERTEX, p, mix(vec2(0.5), t.rg, 1.0 - smoothstep(60.0, 160.0, dist)), 0.8 * (1.0 - rock) * mix(0.25, 1.0, snow));
	}
	float gl = step(0.988, hsh(floor(p * 20.0) + floor(VIEW.xy * 16.0))) * snow * (1.0 - rock) * (1.0 - smoothstep(30.0, 90.0, dist));
	ALBEDO = c * clouds_on(p);
	ROUGHNESS = 0.86 - gl * 0.6;
	SPECULAR = 0.25 + gl * 0.7;
}
