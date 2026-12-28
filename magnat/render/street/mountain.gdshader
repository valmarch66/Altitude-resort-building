shader_type spatial;
render_mode cull_back, diffuse_burley;
// Versants et sommets : neige, barres rocheuses et forêts lointaines selon la pente et l'altitude.
#include "res://render/street/common.gdshaderinc"
uniform float cover = 0.7;
varying vec3 wpos;
varying vec3 wn;
varying float occ;
void vertex() { wpos = VERTEX; wn = NORMAL; occ = fract(UV2.y); }
float relief(vec2 p, float y) {
	// Couloirs et arêtes : bruit étiré dans le sens de la pente, puis grain de roche.
	float r = abs(vnoise(vec2(p.x / 34.0 + y * 0.006, p.y / 34.0)) - 0.5) * 2.0;
	return r * 0.55 + vnoise(p / 13.0 + 5.0) * 0.28 + vnoise(p / 5.2 + y / 14.0) * 0.17;
}
void fragment() {
	vec2 p = wpos.xz;
	float a = fbm(p / 60.0);
	float b = fbm(p / 8.0 + wpos.y / 26.0);
	float far_ = smoothstep(320.0, 620.0, -wpos.z);
	float e = 5.0;
	float r0 = relief(p, wpos.y);
	float steep = smoothstep(0.10, 0.34, 1.0 - wn.y);
	vec3 n = normalize(wn + vec3(relief(p + vec2(e, 0.0), wpos.y) - r0, 0.0, relief(p + vec2(0.0, e), wpos.y) - r0) * -mix(0.35, 1.9, steep));
	float slope = 1.0 - n.y;
	float rock = smoothstep(0.36, 0.47, slope + (b - 0.5) * 0.20 + (r0 - 0.4) * 0.12 - (cover - 0.7) * 0.10) * steep;
	vec3 rk = mix(vec3(0.15, 0.17, 0.215), vec3(0.32, 0.33, 0.36), b);
	rk = mix(rk, vec3(0.80, 0.83, 0.88), smoothstep(0.50, 0.74, vnoise(p / 9.0 + 2.0) * 0.30 + vnoise(p / 3.4) * 0.16 + n.y * 0.46) * 0.75);
	vec3 sn = vec3(0.885, 0.88, 0.87) * (0.90 + 0.10 * a + 0.05 * r0);
	vec3 c = mix(sn, rk, rock);
	// Au-delà des vrais sapins : forêt lointaine peinte, limite irrégulière en altitude.
	float line = smoothstep(330.0, 210.0, wpos.y + (a - 0.5) * 150.0) * smoothstep(0.42, 0.50, fbm(p / 46.0 + 9.0) + (vnoise(p / 5.0) - 0.5) * 0.22);
	float tree = line * far_ * (1.0 - smoothstep(0.45, 0.6, slope));
	c = mix(c, mix(vec3(0.045, 0.075, 0.062), vec3(0.42, 0.46, 0.49), smoothstep(0.55, 0.9, vnoise(p / 2.6)) * 0.45), tree * 0.9);
	ALBEDO = c * mix(0.62, 1.0, occ);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n * vec3(1.0, 1.7, 1.0)), 0.0)).xyz);
	ROUGHNESS = 0.88;
	SPECULAR = 0.2;
}
