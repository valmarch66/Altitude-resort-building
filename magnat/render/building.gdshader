shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Matière des maillages faits en code (MeshKit : équipements publics, gares, abords, chantiers). Le genre et la teinte du
// sommet désignent la matière photographiée : bois, pierre, crépi, neige, chaussée, vitre.
#include "res://render/street/common.gdshaderinc"
uniform sampler2DArray mat_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray mat_n : hint_default_transparent, repeat_enable, filter_linear_mipmap;
uniform float night = 0.0;
uniform float lit = 0.3;
uniform float summer = 0.0;
varying float kind;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	kind = UV.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 k = COLOR.rgb;
	vec3 c = lin(k);
	vec3 wn = normalize(wnrm);
	float melt = smoothstep(0.30, 0.55, summer);
	float dist = length(VERTEX);
	float lum = dot(k, vec3(0.299, 0.587, 0.114));
	float sat = max(k.r, max(k.g, k.b)) - min(k.r, min(k.g, k.b));
	bool vertical = abs(wn.y) < 0.5;
	// Repère du mur : horizontale puis verticale.
	vec3 ax = vertical ? normalize(vec3(wn.z, 0.0, -wn.x)) : vec3(1.0, 0.0, 0.0);
	vec2 q = vertical ? vec2(dot(wpos, ax), -wpos.y) : wpos.xz;
	float rough = 0.85;
	float spec = 0.3;
	if (kind < 1.5) {
		if (k.r > k.b + 0.06 && lum < 0.55) { c = mix(vec3(dot(c, vec3(0.35, 0.5, 0.15))), c, 0.72); }
		float ly = -1.0;
		float tile = 2.4;
		float gain = 4.2;
		bool leaf = k.g > k.r * 1.25 && k.g >= k.b && lum < 0.32;
		if (leaf) {
			float tuft = vnoise(vec2(wpos.x + wpos.z, wpos.y * 1.6) * 9.0) * 0.55 + vnoise(wpos.xz * 4.5 + wpos.y * 2.0) * 0.45;
			c = c * (2.6 + 3.2 * tuft);
			c = mix(c, vec3(0.80, 0.83, 0.88), smoothstep(0.45, 0.8, wn.y + (tuft - 0.5) * 0.9) * (1.0 - melt) * 0.85);
			rough = 0.9;
			spec = 0.15;
		} else if (vertical && k.r > k.b + 0.06 && lum < 0.55) {
			ly = 1.0;
			tile = 1.7;
		} else if (k.r > k.b + 0.06 && lum < 0.55) {
			ly = 9.0;
			tile = 1.25;
		} else if (sat < 0.12 && lum > 0.22 && lum < 0.70) {
			ly = vertical ? 3.0 : 8.0;
			tile = vertical ? 2.1 : 2.4;
		} else if (lum >= 0.55) {
			ly = vertical ? 0.0 : 8.0;
			tile = 2.6;
		}
		if (ly >= 0.0) {
			vec3 t = texture(mat_a, vec3(q / tile, ly)).rgb;
			vec3 nr = texture(mat_n, vec3(q / tile, ly)).rgb;
			if (lum >= 0.55) { c = mix(vec3(dot(c, vec3(0.3, 0.5, 0.2))), c, 0.80) * 0.74; }
			c *= t * gain * (0.88 + 0.24 * vnoise(wpos.xz * 0.35 + wpos.y * 0.5));
			if (ly == 1.0) { c *= 0.82 + 0.36 * hsh(vec2(floor(q.y / 1.7 * 14.0), floor(q.x / 3.1))); }
			if (ly == 3.0) { c *= mix(vec3(1.10, 0.98, 0.84), vec3(0.88, 0.95, 1.04), vnoise(q * 1.35)); }
			NORMAL = bump(normalize(NORMAL), VERTEX, q / tile, nr.rg, ly == 0.0 ? 0.6 : 1.0);
			rough = clamp(nr.b * 0.9 + 0.12, 0.35, 1.0);
			// Neige posée sur ce qui regarde le ciel.
			float s = smoothstep(0.62, 0.86, wn.y + (vnoise(wpos.xz * 2.0) - 0.5) * 0.7) * (1.0 - melt) * 0.75;
			c = mix(c, vec3(0.80, 0.82, 0.86), s);
		}
	} else if (kind < 2.5) {
		// Neige des toits (2) et du sol (2,25).
		bool roof = kind < 2.15;
		vec3 nr = texture(mat_n, vec3((wpos.xz + wpos.y * 0.6) / 2.8, 6.0)).rgb;
		NORMAL = bump(normalize(NORMAL), VERTEX, (wpos.xz + wpos.y * 0.6) / 2.8, nr.rg, 0.6 * (1.0 - smoothstep(60.0, 160.0, dist)));
		c = vec3(0.81, 0.81, 0.815) * mix(vec3(1.0), c / 0.90, 0.30) * (0.95 + 0.07 * vnoise(wpos.xz * 0.8));
		c = mix(c, roof ? vec3(0.115, 0.085, 0.062) : vec3(0.26, 0.30, 0.11), melt * 0.92);
		rough = 0.8;
	} else if (kind < 3.5) {
		// Vitres et lampes : de jour un reflet sombre du ciel, le soir une pièce éclairée.
		float id = hsh(floor(wpos.xz * 0.37) + floor(wpos.y * 0.4));
		bool pane = k.r > k.b + 0.12;
		float on = pane ? max(smoothstep(id * 0.96, id * 0.96 + 0.03, lit), 0.15) : 1.0;
		ALBEDO = pane ? vec3(0.03, 0.035, 0.045) : c * 0.5;
		ROUGHNESS = 0.10;
		SPECULAR = 0.7;
		METALLIC = pane ? 0.12 : 0.0;
		EMISSION = c * vec3(1.0, 0.78, 0.55) * on * mix(0.10, 1.5, night);
	} else {
		// Chaussée (UV.x : position en travers) : enrobé humide dans les traces, neige tassée ailleurs.
		float au = abs(UV.x);
		vec3 t = texture(mat_a, vec3(wpos.xz / 2.5, 7.0)).rgb;
		vec3 nr = texture(mat_n, vec3(wpos.xz / 2.5, 7.0)).rgb;
		float n1 = fbm(wpos.xz * 0.55);
		float n2 = vnoise(wpos.xz * 3.1);
		float tr = 1.0 - smoothstep(0.05, 0.17, abs(abs(au - 0.48) - 0.21) + (n2 - 0.5) * 0.06);
		tr *= smoothstep(0.34, 0.66, n1 * 0.7 + 0.3 * vnoise(wpos.xz * 0.21 + 7.0)) * mix(1.0, 0.45, smoothstep(50.0, 200.0, dist));
		float s = smoothstep(0.02, 0.45, 0.80 + (n1 - 0.5) * 0.9 - tr * 0.62 + smoothstep(0.80, 0.98, au)) * (1.0 - melt);
		vec3 as = vec3(0.105, 0.10, 0.10) * t * 4.0;
		vec3 ps = mix(vec3(0.60, 0.61, 0.64), vec3(0.78, 0.78, 0.79), smoothstep(0.2, 0.8, n1 + smoothstep(0.7, 1.0, au)));
		c = mix(as, ps, s);
		NORMAL = bump(normalize(NORMAL), VERTEX, wpos.xz / 2.5, nr.rg, 0.8);
		rough = mix(mix(0.8, 0.42, tr * n1 * (1.0 - melt)), 0.8, s);
	}
	if (kind < 2.5 || kind > 3.5) {
		ALBEDO = c;
		ROUGHNESS = rough;
		SPECULAR = spec;
		// Lampes de la rue et des fêtes sur les façades basses et les étals.
		EMISSION = c * lamp_on(wpos.xz + wn.xz * 1.5) * 0.55;
	}
}
