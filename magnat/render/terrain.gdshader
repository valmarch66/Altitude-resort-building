shader_type spatial;
render_mode cull_back, diffuse_burley;
// Relief de la station : neige travaillée par le vent, barres rocheuses photographiées, alpage l'été.
#include "res://render/street/common.gdshaderinc"
uniform sampler2D snow_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;   // tools/make_snow.py
uniform sampler2D rock_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float graze = 1.0;          // relief adouci quand le soleil rase, pour garder des ombres douces
uniform float snowline = -9999.0;
uniform float autumn = 0.0;         // herbe rousse et brûlée
uniform float spring = 0.0;         // herbe tendre, plaques de neige tardives, fleurs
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
	float steep = smoothstep(0.06, 0.26, 1.0 - wn.y);
	float a = fbm(p / 60.0);
	vec3 n = normalize(wn);
	float snow = smoothstep(snowline - 25.0, snowline + 25.0, wpos.y + (a - 0.5) * 60.0 + (vnoise(p / 17.0) - 0.5) * 46.0 * max(spring, autumn * 0.6));
	float r0 = 0.5;
	float rock = 0.0;
	vec3 rk = vec3(0.3);
	// Versants : couloirs, arêtes et barres rocheuses. Rien de tout cela n'est calculé sur le plat.
	if (steep > 0.01) {
		float e = 5.0;
		r0 = gully(p, wpos.y);
		n = normalize(n + vec3(gully(p + vec2(e, 0.0), wpos.y) - r0, 0.0, gully(p + vec2(0.0, e), wpos.y) - r0) * -1.7 * steep);
		vec3 g1 = crag(wpos, normalize(wn), 190.0);
		vec3 g2 = crag(wpos, normalize(wn), 43.0);
		float b = fbm(p / 9.0 + wpos.y / 26.0);
		float stone = g1.g * 0.40 + g1.b * 0.25 + g2.r * 0.35;
		float slope = 1.0 - n.y + (stone - 0.5) * -0.34;
		rock = smoothstep(0.30, 0.44, slope + (b - 0.5) * 0.20 + (r0 - 0.4) * 0.12) * steep;
		rk = mix(vec3(0.15, 0.17, 0.215), vec3(0.34, 0.34, 0.36), b) * (0.25 + 1.5 * stone);
		rk = mix(rk, vec3(0.78, 0.81, 0.87), snow * smoothstep(0.50, 0.74, vnoise(p / 9.0 + 2.0) * 0.30 + vnoise(p / 3.4) * 0.16 + n.y * 0.46) * 0.75);
	}
	vec3 c = vec3(0.0);
	float gl = 0.0;
	if (snow > 0.01) {
		// Neige : grandes dunes, vagues de vent et grain lus à trois échelles ; traces de pas et de skis par endroits.
		vec4 big = texture(snow_tex, vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80) / 168.0 + 0.31);
		vec4 mid = texture(snow_tex, p / 47.0);
		vec4 fin = texture(snow_tex, p / 24.0);
		vec2 bg = big.rg * 2.0 - 1.0;
		vec2 sl = vec2(bg.x * 0.80 + bg.y * 0.60, bg.y * 0.80 - bg.x * 0.60) * mix(0.60, 0.34, smoothstep(160.0, 420.0, dist)) + (mid.rg * 2.0 - 1.0) * 0.40 + (fin.rg * 2.0 - 1.0) * 0.30 * close;
		sl *= graze / (1.0 + length(sl) * 0.8);
		float tr = (fin.a - 0.502) * smoothstep(0.50, 0.62, a) * (1.0 - steep) * close;
		n = normalize(n - vec3(sl.x, 0.0, sl.y) * mix(1.0, 0.45, steep) * snow * (1.0 - rock));
		float cav = big.b * 0.45 + mid.b * 0.35 + fin.b * 0.20;
		vec3 sn = mix(vec3(0.50, 0.58, 0.72), vec3(0.745, 0.748, 0.765), smoothstep(0.14, 0.62, cav + 0.05 * r0 + tr * 0.9));
		sn *= 0.95 + 0.07 * a + tr * 0.35;
		// Paillettes : des points ronds et rares, seulement quand ils couvrent plus qu'un point d'écran.
		gl = step(0.995, hsh(floor(p * 26.0) + floor(VIEW.xy * 14.0))) * smoothstep(0.42, 0.18, length(fract(p * 26.0) - 0.5)) * snow * (1.0 - rock) * (1.0 - smoothstep(14.0, 34.0, dist));
		c = sn + gl * 0.45;
	}
	if (snow < 0.99) {
		// Prairie : grandes nappes, touffes et brins de près, fleurs éparses.
		vec3 grass = mix(vec3(0.23, 0.275, 0.105), vec3(0.36, 0.36, 0.165), vnoise(p / 27.0) * 0.7 + 0.3 * vnoise(p / 7.0)) * (0.88 + 0.26 * a);
		grass = mix(grass, vec3(dot(grass, vec3(0.6, 0.5, 0.2))) * vec3(1.36, 1.10, 0.60), autumn * (0.62 + 0.38 * vnoise(p / 19.0 + 3.0)));
		grass = mix(grass, grass * vec3(1.04, 1.10, 0.86), spring);
		if (dist < 190.0) {
			float nearby = 1.0 - smoothstep(60.0, 190.0, dist);
			float fine = 1.0 - smoothstep(18.0, 75.0, dist);
			float tufts = vnoise(p * 1.9) * 0.6 + vnoise(p * 4.7 + 3.0) * 0.4;
			float blades = vnoise(vec2(p.x * 21.0 + p.y * 6.0, p.y * 7.0 - p.x * 2.0));
			grass *= mix(1.0, 0.72 + 0.56 * tufts, nearby) * mix(1.0, 0.70 + 0.60 * blades, fine);
			vec2 fc = floor(p * 2.6);
			float fh = hsh(fc);
			float fl = step(mix(0.955, 0.90, spring) + autumn * 0.05, fh) * smoothstep(0.55, 0.75, vnoise(p / 8.0 + 11.0)) * (1.0 - smoothstep(0.10, 0.17, length(fract(p * 2.6) - vec2(0.3 + 0.4 * hsh(fc + 7.0), 0.5))));
			grass = mix(grass, fh > 0.98 ? vec3(0.80, 0.68, 0.16) : vec3(0.80, 0.80, 0.76), fl * nearby);
		}
		c = mix(grass, c, snow);
	}
	c = mix(c, rk, rock);
	c *= mix(1.0, COLOR.r, 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = c * clouds_on(p) * near_ao(p);
	EMISSION = ALBEDO * lamp_on(p);
	ROUGHNESS = 0.86 - gl * 0.5;
	SPECULAR = 0.3;
}
