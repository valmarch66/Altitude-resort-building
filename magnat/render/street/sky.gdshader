shader_type sky;
// Ciel des Alpes : dégradé, lueur du soleil, voiles de cirrus, lune et étoiles. Les couleurs viennent de day_cycle.gd.
#include "res://render/street/common.gdshaderinc"
uniform vec3 top_col = vec3(0.1, 0.3, 0.7);
uniform vec3 hor_col = vec3(0.7, 0.8, 0.9);
uniform vec3 glow_col = vec3(1.0, 0.6, 0.3);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float glow_k = 0.3;
uniform float stars = 0.0;
uniform float clouds = 0.35;
uniform float drift = 0.0;
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 c = mix(hor_col, top_col, pow(clamp(h / 0.70, 0.0, 1.0), 0.72));
	float s = max(dot(d, sun_dir), 0.0);
	float low = 1.0 - smoothstep(0.0, 0.45, h);
	c += glow_col * (pow(s, 5.0) * 0.45 * (0.35 + 0.65 * low) + pow(s, 48.0) * 0.6) * glow_k;
	if (d.y > 0.015) {
		vec2 q = d.xz / (d.y + 0.22);
		q = vec2(q.x * 0.8 + q.y * 0.6, q.y * 0.8 - q.x * 0.6);
		float w = fbm(q * 0.7 + drift);
		float n = fbm(q * vec2(0.55, 1.5) + w * 1.6 + drift) * 0.62 + fbm(q * vec2(2.1, 5.2) + w * 2.4) * 0.26 + fbm(q * vec2(7.0, 15.0) + w * 3.0) * 0.12;
		float k = smoothstep(0.62 - clouds * 0.42, 1.02 - clouds * 0.36, n) * smoothstep(0.02, 0.22, d.y);
		vec3 cc = mix(hor_col * 1.04 + 0.03, glow_col, pow(s, 3.0) * 0.55 * glow_k);
		c = mix(c, cc, k * 0.72);
		if (stars > 0.01 && !AT_CUBEMAP_PASS) {
			vec3 g = d * 210.0;
			vec3 id = floor(g);
			float r = hsh(id.xy + id.z * 17.3);
			float tw = step(0.9965, r) * smoothstep(0.42, 0.05, length(fract(g) - 0.5));
			c += vec3(0.85, 0.9, 1.0) * tw * stars * (1.0 - k) * smoothstep(0.03, 0.3, h) * (0.35 + 0.65 * fract(r * 991.0));
		}
	}
	if (!AT_CUBEMAP_PASS) {
		c += LIGHT0_COLOR * LIGHT0_ENERGY * smoothstep(0.99955, 0.9998, dot(d, LIGHT0_DIRECTION)) * 3.0;
	}
	COLOR = c * 1.35;
}
