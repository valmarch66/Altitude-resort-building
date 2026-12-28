shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Sol de la rue : UV = (distance à l'axe, position le long de la rue), en mètres. Chaussée, bordure, trottoir, neige.
#include "res://render/street/common.gdshaderinc"
uniform sampler2DArray mat_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray mat_n : hint_default_transparent, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float cover = 0.7;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = VERTEX;
	wnrm = NORMAL;
	float d = abs(UV.x);
	// Congères et neige de trottoir : l'épaisseur suit l'enneigement.
	VERTEX.y -= smoothstep(5.8, 6.4, d) * (1.0 - smoothstep(7.5, 12.0, d)) * (1.0 - cover) * 0.28;
}
void fragment() {
	float d = abs(UV.x);
	float dist = length(VERTEX);
	vec2 p = vec2(UV.x, UV.y);
	float n1 = fbm(p * 0.55);
	float n2 = vnoise(p * 3.1);
	float n3 = vnoise(p * 9.0);
	vec3 n = normalize(NORMAL);
	vec3 snow = vec3(0.885, 0.875, 0.855);
	vec3 c;
	float rough;
	vec2 nt;
	vec2 nuv;
	float nk;
	float s;                       // 1 = neige
	if (d < 3.22) {
		// Chaussée : asphalte humide dans les traces, neige tassée grise entre elles.
		nuv = p / 2.5;
		vec3 a = texture(mat_a, vec3(nuv, 7.0)).rgb;
		vec3 nr = texture(mat_n, vec3(nuv, 7.0)).rgb;
		c = vec3(0.075, 0.076, 0.080) * a * 4.0 * (0.8 + 0.5 * n1);
		float lane = abs(d - 1.62);
		float wob = (vnoise(vec2(UV.y * 0.16, sign(UV.x) * 3.0)) - 0.5) * 0.35;
		float track = 1.0 - smoothstep(0.06, 0.50, abs(lane - 0.72 + wob * 0.6) + (n2 - 0.5) * 0.10);
		track *= 0.72 + 0.45 * vnoise(vec2(UV.y * 0.22, sign(UV.x) * 7.0 + lane));
		s = clamp(cover * 1.45 - 0.18 - track * 1.25 + (n1 - 0.5) * 0.8 + (n3 - 0.5) * 0.22 + (a.g - 0.25) * 0.6, 0.0, 1.0);
		s = smoothstep(0.05, 0.80, s);
		s = max(s, 0.30 * smoothstep(0.2, 0.7, cover) * n1 * 1.6);
		s = max(s, smoothstep(2.55, 3.10, d + (n2 - 0.5) * 0.5) * smoothstep(0.05, 0.4, cover));
		float wet = track * smoothstep(0.35, 0.6, n1 + 0.12);
		rough = mix(0.75, 0.34, wet * (1.0 - s));
		vec3 packed_ = mix(vec3(0.62, 0.62, 0.63), snow * 0.96, smoothstep(0.35, 0.75, n1 + (cover - 0.6) * 0.7));
		// Sculptures des pneus dans la neige tassée.
		float tread = step(0.5, fract(UV.y * 9.0 + abs(fract(UV.x * 5.0) - 0.5) * 2.0)) * (1.0 - smoothstep(0.2, 0.55, abs(lane - 0.72 + wob)));
		packed_ *= 1.0 - 0.10 * tread * (1.0 - smoothstep(15.0, 45.0, dist));
		c = mix(c, packed_, s);
		nt = mix(nr.rg, texture(mat_n, vec3(p / 2.2, 11.0)).rg, s);
		nk = mix(0.8, 0.7, s) * (1.0 - wet * 0.7 * (1.0 - s));
		SPECULAR = mix(0.5, 0.3, s);
	} else if (d < 5.78) {
		// Bordure de granit puis trottoir pavé, déneigé au milieu du passage.
		bool curb = d < 3.50;
		nuv = curb ? vec2(UV.y * 0.55, UV.x) : p / 2.2;
		float ly = curb ? 0.0 : 8.0;
		vec3 a = texture(mat_a, vec3(nuv, ly)).rgb;
		vec3 nr = texture(mat_n, vec3(nuv, ly)).rgb;
		c = (curb ? vec3(0.30, 0.29, 0.28) : vec3(0.235, 0.215, 0.195)) * a * 4.0 * (0.8 + 0.4 * n1);
		if (curb) { c *= 0.55 + 0.45 * smoothstep(0.0, 0.02, abs(fract(UV.y) - 0.5) - 0.0); }
		float path = 1.0 - smoothstep(0.35, 0.95, abs(d - 4.55) + (n1 - 0.5) * 0.9);
		s = smoothstep(0.18, 0.78, cover * 1.5 - 0.22 - path * 0.85 + (n2 - 0.5) * 0.55 + (n1 - 0.5) * 0.5);
		rough = mix(clamp(nr.b, 0.3, 0.8) * 0.8, 0.86, s);
		c = mix(c, snow * mix(0.86, 1.0, n1), s);
		nt = mix(nr.rg, texture(mat_n, vec3(p / 2.4, 11.0)).rg, s);
		nk = mix(1.1, 1.0, s);
	} else {
		nuv = p / 3.4;
		float tramp = smoothstep(11.0, 7.0, d + n1 * 3.0);
		nt = mix(texture(mat_n, vec3(p / 5.0, 6.0)).rg, texture(mat_n, vec3(p / 2.8, 11.0)).rg, tramp);
		c = snow * (0.95 + 0.07 * n1);
		c = mix(c, vec3(0.60, 0.59, 0.58), smoothstep(6.6, 5.8, d) * smoothstep(0.45, 0.75, n2) * 0.45);
		nk = 0.55 + 0.5 * tramp;
		rough = 0.82;
		s = 1.0;
	}
	NORMAL = bump(n, VERTEX, p, nt, nk);
	// Paillettes de neige, de près seulement.
	float gl = step(0.988, hsh(floor(p * 46.0) + floor(VIEW.xy * 16.0))) * s * (1.0 - smoothstep(10.0, 38.0, dist));
	ROUGHNESS = clamp(rough - gl * 0.6, 0.05, 1.0);
	SPECULAR = max(SPECULAR, 0.3 + gl * 0.7);
	float ao = COLOR.a;
	ALBEDO = c * mix(1.0, ao, 0.5);
	AO = mix(1.0, ao, 0.9);
	AO_LIGHT_AFFECT = 0.2;
}
