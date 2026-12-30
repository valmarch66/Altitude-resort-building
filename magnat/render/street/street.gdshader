shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Sol de la rue : UV = (distance à l'axe, position le long de la rue), en mètres. Chaussée, bordure, trottoir, neige.
#include "res://render/street/common.gdshaderinc"
uniform sampler2DArray mat_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray mat_n : hint_default_transparent, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float cover = 0.7;
uniform float rainy = 0.0;         // chaussée mouillée par la pluie
uniform float summer = 0.0;       // talus enherbés à la place des congères
uniform float world = 0.0;        // 1 = rues du Hameau : UV.x = distance à l'axe, UV.y = genre du tronçon
uniform float night = 0.0;
uniform float cell = 24.0;        // un lampadaire au milieu de chaque tronçon
uniform vec2 origin = vec2(0.0);
varying vec3 wpos;
varying vec3 wnrm;
varying vec2 tp;                  // mètres au sol, pour les photos et le bruit
varying float axis_;              // rues du Hameau : 1 = tronçon selon x, 0 = selon z
varying float zone;               // 0 tronçon, 1 carrefour (chaussée), 2 carrefour (trottoir)
void vertex() {
	wpos = VERTEX;
	wnrm = NORMAL;
	tp = UV;
	zone = 0.0;
	if (world > 0.5) {
		float kind = UV.y;
		tp = wpos.xz;
		axis_ = abs(kind - 4.5) < 0.1 ? 0.0 : 1.0;
		zone = abs(kind - 4.25) < 0.1 ? 1.0 : (abs(kind - 4.75) < 0.1 ? 2.0 : 0.0);
		UV.y = abs(kind - 4.5) < 0.1 ? wpos.z : wpos.x;
	} else {
		// Congères et neige de trottoir : l'épaisseur suit l'enneigement.
		float d = abs(UV.x);
		VERTEX.y -= smoothstep(5.8, 6.4, d) * (1.0 - smoothstep(7.5, 12.0, d)) * (1.0 - cover) * 0.28;
	}
}
// Relief fin de la chaussée enneigée (m) et ses masques : x hauteur, y trace de pneu, z neige fraîche.
vec3 road_snow(vec2 p, float n1, float n2, float n3) {
	float sd = p.x < 0.0 ? -1.0 : 1.0;
	float d = abs(p.x);
	float wob = (vnoise(vec2(p.y * 0.13, sd * 3.0)) - 0.5) * 0.42;
	float lane = abs(d - 1.62 + wob);
	float rag = (n2 - 0.5) * 0.12 + (n3 - 0.5) * 0.07;
	// Ornières principales, puis un second passage qui s'en écarte et les recoupe.
	float t1 = 1.0 - smoothstep(0.10, 0.27, abs(lane - 0.72) + rag);
	float w2 = (vnoise(vec2(p.y * 0.055, sd * 11.0 + 2.0)) - 0.5) * 1.5;
	float t2 = 1.0 - smoothstep(0.07, 0.20, abs(abs(d - 1.62 + w2) - 0.74) + rag);
	float t = max(t1 * (0.72 + 0.28 * n2), t2 * 0.30);
	// Bourrelets repoussés de part et d'autre des ornières.
	float ridge = smoothstep(0.42, 0.29, abs(lane - 0.72) + rag) * (1.0 - t1);
	float plow = smoothstep(2.55, 3.05, d + (n2 - 0.5) * 0.35);
	float h = 0.05 * (1.0 - t) + 0.035 * ridge * (0.5 + n2) + 0.09 * plow * (0.55 + 0.9 * n2) + 0.025 * n3 * (1.0 - t) + 0.05 * n1;
	return vec3(h, t, max(plow, 0.0));
}
// Empreintes de pas : semelles gauche et droite le long du passage.
float steps_mask(vec2 q, float lateral, float dir) {
	float z = q.y * dir / 0.72 + lateral;
	float id = floor(z);
	float sd = mod(id, 2.0) * 2.0 - 1.0;
	vec2 c = vec2(q.x - lateral - sd * 0.12 - (hsh(vec2(id, lateral)) - 0.5) * 0.10, (fract(z) - 0.5) * 0.72);
	c.x -= c.y * 0.12 * sd;
	float sole = length(vec2(c.x / 0.060, (c.y - 0.05) / 0.105));
	float heel = length(vec2(c.x / 0.050, (c.y + 0.10) / 0.055));
	return 1.0 - smoothstep(0.75, 1.15, min(sole, heel));
}
vec3 relief(vec3 n, vec3 vpos, float h) {
	vec3 px = dFdx(vpos);
	vec3 py = dFdy(vpos);
	vec3 r1 = cross(py, n);
	vec3 r2 = cross(n, px);
	float det = dot(px, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - g);
}
void fragment() {
	vec2 p = UV;
	vec2 g = tp;
	if (zone > 1.5) { p.x = 4.4 + (vnoise(g * 0.6) - 0.5) * 1.6; }
	float d = abs(p.x);
	float dist = length(VERTEX);
	float n1 = fbm(g * 0.55);
	float n2 = vnoise(g * 3.1);
	float n3 = vnoise(g * 9.0);
	float n4 = vnoise(g * 27.0);
	float near = 1.0 - smoothstep(14.0, 42.0, dist);
	vec3 n = normalize(NORMAL);
	vec3 snow = vec3(0.80, 0.80, 0.81);
	vec3 c;
	float rough;
	vec2 nt;
	vec2 nuv;
	float nk;
	float s;                       // 1 = neige
	float h = 0.0;
	float spec = 0.35;
	if ((d < 3.22 && zone < 1.5) || abs(zone - 1.0) < 0.5) {
		// Chaussée : enrobé mouillé au fond des ornières, neige fondante sur leurs bords, neige tassée entre elles.
		nuv = g / 2.5;
		vec3 a = texture(mat_a, vec3(nuv, 7.0)).rgb;
		vec3 nr = texture(mat_n, vec3(nuv, 7.0)).rgb;
		vec3 rs;
		if (zone > 0.5) {
			// Carrefour : neige tassée et brassée par les pneus dans tous les sens, sans trace qui se referme en boucle.
			float tt = smoothstep(0.35, 0.85, n1 * 0.55 + n2 * 0.30 + n3 * 0.15) * 0.45;
			rs = vec3(0.05 * (1.0 - tt) + 0.03 * n2, tt, 0.0);
		} else {
			rs = road_snow(p, n1, n2, n3);
		}
		// Distance au carrefour (rues du Hameau) : les ornières s'y dispersent au lieu de s'arrêter net.
		bool zeb = world > 0.5 && zone < 0.5 && COLOR.r < 0.5;
		float at = cell * 0.5 - abs(fract((p.y - origin.x) / cell) - 0.5) * cell;
		if (zeb) { rs.y *= smoothstep(4.6, 8.6, at + (n2 - 0.5) * 2.0); }
		float thaw = vnoise(vec2(p.y * 0.17, sign(p.x) * 5.0 + d * 0.8));
		float still = smoothstep(0.02, 0.25, cover);     // l'été, plus rien ne reste sur l'enrobé
		rs.z *= still;
		float depth = cover * 1.55 - 0.25 - 0.4 * (1.0 - still) + rs.z * 0.6 + (n1 - 0.5) * 0.7 + (n3 - 0.5) * 0.30 + (n4 - 0.5) * 0.16 * near;
		s = smoothstep(0.02, 0.34, depth - rs.y * (0.30 + 0.62 * thaw));
		// Entre deux dégels, la trace reste blanche et tassée ; de loin, le contraste s'adoucit.
		s = max(s, still * (0.92 - 0.75 * smoothstep(0.42, 0.72, thaw) - 0.10 * n3 + 0.35 * smoothstep(60.0, 220.0, dist)));
		s = clamp(s, still * mix(0.70, 0.40, smoothstep(0.50, 0.80, thaw)), 1.0);
		float slush = s * (1.0 - smoothstep(0.30, 0.95, depth - rs.y * (0.30 + 0.62 * thaw))) ;
		float wet = smoothstep(0.62, 0.95, thaw * 0.75 + n2 * 0.40 + (0.30 - a.g) * 0.9) * (1.0 - s) * (1.0 - s) * (0.15 + 0.85 * still);
		// Bandes de roulement imprimées, en chevrons, là où la neige tient encore.
		float lane = fract(p.x * 4.4);
		float tread = smoothstep(0.30, 0.55, abs(fract(p.y * 7.0 + abs(lane - 0.5) * 1.7) - 0.5) * 2.0) * rs.y * s * near;
		h = (rs.x - 0.010 * tread) * smoothstep(0.0, 1.0, s) * 0.55 + 0.004 * n4 * s * near;
		vec3 asph = vec3(0.165, 0.158, 0.152) * a * 4.0 * (0.70 + 0.6 * n1);
		asph *= mix(1.0, 0.70, wet);
		asph = mix(asph, vec3(0.42, 0.42, 0.44), 0.35 * n3 * (1.0 - wet));   // pellicule de sel et de givre
		vec3 pack_ = mix(vec3(0.46, 0.47, 0.50), snow, smoothstep(0.15, 0.95, depth - rs.y * 0.9));
		pack_ *= mix(vec3(1.0), vec3(0.66, 0.62, 0.58), slush * (0.45 + 0.55 * n2));
		pack_ *= 1.0 - 0.16 * tread;
		// Gravillons semés par la commune.
		vec2 gc = floor(g * 21.0);
		float grit = step(0.90, hsh(gc)) * (1.0 - smoothstep(0.10, 0.30, length(fract(g * 21.0) - 0.5 + (vec2(hsh(gc + 3.0), hsh(gc + 9.0)) - 0.5) * 0.5)));
		grit *= smoothstep(0.42, 0.7, n1 + rs.y * 0.25) * (1.0 - smoothstep(7.0, 20.0, dist));
		pack_ = mix(pack_, vec3(0.22, 0.17, 0.13), grit * 0.75 * (1.0 - rs.z));
		// Peinture routière : axe, rives et passages piétons, usés, et grattés par la lame l'hiver.
		float mark = 0.0;
		if (zone < 0.5) {
			float worn = smoothstep(0.18, 0.50, n2 * 0.5 + n3 * 0.5 + 0.10);
			float aa = max(fwidth(p.x), fwidth(p.y)) * 0.75;
			float axis = (1.0 - smoothstep(0.055, 0.055 + aa, d)) * step(0.5, fract(p.y / 6.0));
			if (zeb && at > 7.6) { axis = 0.0; }
			float band = zeb ? smoothstep(8.0, 8.35, at + (n3 - 0.5) * 0.5) * smoothstep(10.8, 10.45, at + (n2 - 0.5) * 0.5) : 0.0;
			if (band > 0.0) {
				axis = (1.0 - smoothstep(0.27, 0.27 + aa, abs(fract(p.x / 1.06 + 0.5) - 0.5) * 1.06)) * step(d, 3.05) * band;
				s *= 1.0 - 0.5 * band;
			}
			mark = axis * worn;
		}
		asph = mix(asph, vec3(0.62, 0.62, 0.60), mark * 0.85);
		c = mix(asph, pack_, s);
		rough = mix(mix(0.72, 0.20, wet), mix(0.80, 0.48, slush), s);
		spec = mix(mix(0.35, 0.42, wet), 0.32, s);
		nt = mix(nr.rg, texture(mat_n, vec3(g / 2.2, 11.0)).rg, s);
		nk = mix(1.2 * (1.0 - wet * 0.8), 0.55, s);
	} else if (d < 5.78) {
		// Bordure de granit puis trottoir pavé, balayé au milieu, marqué de pas ailleurs.
		bool curb = d < 3.50 && zone < 0.5;
		nuv = curb ? vec2(p.y * 0.55, p.x) : g / 2.2;
		float ly = curb ? 0.0 : 8.0;
		vec3 a = texture(mat_a, vec3(nuv, ly)).rgb;
		vec3 nr = texture(mat_n, vec3(nuv, ly)).rgb;
		c = (curb ? vec3(0.27, 0.27, 0.28) : vec3(0.215, 0.20, 0.19)) * a * 4.0 * (0.75 + 0.5 * n1);
		if (curb) { c *= 0.45 + 0.55 * smoothstep(0.0, 0.025, abs(fract(p.y) - 0.5)); }
		float path = 1.0 - smoothstep(0.30, 0.95, abs(d - 4.50) + (n1 - 0.5) * 1.1);
		float still = smoothstep(0.02, 0.25, cover);
		float depth = cover * 1.5 - 0.22 - 0.5 * (1.0 - still) - path * 0.95 + (n2 - 0.5) * 0.5 + (n1 - 0.5) * 0.6 + (n4 - 0.5) * 0.14 * near;
		// La neige reste dans les joints des pavés.
		depth += (0.27 - a.g) * 0.9;
		s = max(smoothstep(0.16, 0.46, depth), smoothstep(0.02, 0.25, cover) * (0.35 + 0.40 * smoothstep(60.0, 220.0, dist)));
		float foot = near > 0.0 ? max(steps_mask(vec2(d, p.y), 4.95, 1.0), max(steps_mask(vec2(d, p.y + 0.3), 5.35, -1.0), steps_mask(vec2(d, p.y), 4.12, 1.0))) * s * near : 0.0;
		h = 0.05 * smoothstep(0.1, 0.9, depth) + 0.020 * n3 * s - 0.03 * foot;
		float wet = smoothstep(0.35, 0.65, vnoise(g * 0.7 + 4.0)) * (1.0 - s);
		rough = mix(mix(clamp(nr.b, 0.3, 0.8), 0.22, wet), 0.84, s);
		c *= mix(1.0, 0.6, wet);
		c = mix(c, snow * mix(0.88, 1.0, n1) * (1.0 - 0.22 * foot), s);
		nt = mix(nr.rg, texture(mat_n, vec3(g / 2.4, 11.0)).rg, s);
		nk = mix(1.1, 0.6, s);
	} else {
		float tramp = smoothstep(11.0, 7.0, d + n1 * 3.0);
		nt = mix(texture(mat_n, vec3(g / 5.0, 6.0)).rg, texture(mat_n, vec3(g / 2.8, 11.0)).rg, tramp);
		c = snow * (0.94 + 0.08 * n1);
		// Pied de congère sali par le déneigement, mottes projetées.
		float dirt = smoothstep(6.9, 5.8, d);
		c = mix(c, vec3(0.50, 0.48, 0.46), dirt * smoothstep(0.35, 0.8, n2 * 0.6 + n3 * 0.4) * 0.6);
		h = (0.05 * n2 + 0.03 * n3 + 0.008 * n4 * near) * (0.35 + 0.65 * smoothstep(9.0, 6.0, d));
		nk = 0.5 + 0.3 * tramp;
		rough = 0.82;
		s = 1.0 - summer;
		c = mix(c, mix(vec3(0.19, 0.25, 0.085), vec3(0.32, 0.34, 0.14), n1) * (0.75 + 0.5 * n2), summer);
	}
	if (world > 0.5 && zone < 0.5 && d > 5.78 && summer < 0.6) {
		// Bourrelet de déneigement : pente lissée sur son profil au lieu des facettes, et raccord doux avec le champ de neige.
		float e_ = d - 5.85;
		float slope = 1.5 * smoothstep(0.70, 0.10, e_) - 0.80 * smoothstep(0.60, 1.10, e_) * smoothstep(2.05, 1.35, e_);
		slope += (n2 - 0.5) * 0.7 * smoothstep(2.0, 1.4, e_);
		vec3 lat = (axis_ > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(-1.0, 0.0, 0.0)) * sign(p.x);
		vec3 along = axis_ > 0.5 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
		vec3 sm = normalize(vec3(0.0, 1.0, 0.0) - lat * slope - along * (vnoise(g * 0.8 + 9.0) - 0.5) * 0.7 * smoothstep(2.0, 1.2, e_));
		n = normalize(mix(n, (VIEW_MATRIX * vec4(sm, 0.0)).xyz, 0.90));
		h *= smoothstep(2.1, 1.3, e_);
		nk *= smoothstep(2.2, 1.2, e_);
	}
	n = relief(n, VERTEX, h * (1.0 - smoothstep(35.0, 90.0, dist)));
	NORMAL = bump(n, VERTEX, g, nt, nk);
	// Lumière diffusée dans la neige : les creux restent bleutés.
	c = mix(c, c * vec3(0.90, 0.96, 1.08), s * clamp(0.6 - h * 7.0, 0.0, 0.6));
	// Paillettes de neige, de près seulement.
	float gl = step(0.988, hsh(floor(g * 46.0) + floor(VIEW.xy * 16.0))) * s * (1.0 - smoothstep(10.0, 38.0, dist));
	c *= 1.0 - 0.42 * rainy * (1.0 - s);
	rough = mix(rough, 0.16 + 0.35 * n2, rainy * (1.0 - s));
	ROUGHNESS = clamp(rough - gl * 0.6, 0.05, 1.0);
	SPECULAR = max(spec, 0.3 + gl * 0.7);
	float ao = COLOR.a;
	ALBEDO = c * mix(1.0, ao, 0.5) * clouds_on(g);
	if (world > 0.5) { ALBEDO *= near_ao(wpos.xz); }
	AO = mix(1.0, ao, 0.9);
	AO_LIGHT_AFFECT = 0.2;
	if (world > 0.5) {
		EMISSION = ALBEDO * lamp_on(wpos.xz);
	} else if (night > 0.02) {
		// Flaque de lumière au pied des lampadaires (aucune lampe réelle : coût nul).
		vec2 lp = zone < 0.5 ? vec2((fract((p.y - origin.x) / cell) - 0.5) * cell, d - 4.6) : vec2(11.0, 0.0);
		EMISSION = ALBEDO * vec3(1.0, 0.62, 0.30) * night * 1.5 * exp(-dot(lp, lp) / 26.0);
	}
}
