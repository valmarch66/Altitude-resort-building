shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Matière unique des bâtiments, véhicules, passants et arbres du kit alpin (voir kit_mesh.gd pour le format des sommets).
#include "res://render/street/common.gdshaderinc"
uniform sampler2DArray mat_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D snow_tex : hint_default_white, repeat_enable, filter_linear_mipmap;   // même neige que le sol (tools/make_snow.py)
uniform sampler2DArray mat_n : hint_default_transparent, repeat_enable, filter_linear_mipmap;
uniform float night = 0.0;        // 0 = plein jour, 1 = nuit : lampes et enseignes
uniform float lit = 0.0;          // part des pièces allumées
uniform float cover = 0.7;        // neige accumulée
uniform float walk = 0.0;         // passants : balancement des jambes et des bras
uniform float phase = 0.0;
uniform float tree = 0.0;         // 1 = sapins
uniform float pull = 0.0;         // skieurs : avancés vers la caméra d'un peu plus que la piste, sinon la neige damée leur mange les jambes
uniform float lead = 0.0;         // skieurs et sièges : secondes écoulées depuis leur dernier calcul, prolongées ici image par image
uniform float use_pal = 0.0;      // 1 = objets instanciés : teintes lues dans la planche, ligne INSTANCE_CUSTOM.x
uniform sampler2D pal : filter_nearest;
varying flat vec2 inst;           // usure, graine des fenêtres
varying flat float layer;
varying flat float kind;
varying float extra;
varying flat float tone;          // nuance propre à chaque arbre
varying vec3 wpos;
varying vec3 wnrm;
varying float above;              // hauteur au-dessus du pied de l'objet
const float TILE[14] = float[14](2.6, 1.7, 1.3, 2.1, 2.2, 2.4, 3.2, 2.5, 2.4, 1.25, 1.0, 2.6, 2.6, 2.4);
// Au-delà de la planche : 12 = brique, 13 = zinc à joints debout ; leur dessin est calculé, le grain vient du crépi et de l'ardoise.
const float SHEET[14] = float[14](0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 0.0, 10.0);

void vertex() {
	inst = vec2(0.0);
	tone = fract(sin(dot(floor(MODEL_MATRIX[3].xz * 3.0), vec2(12.9898, 78.233))) * 43758.5453);
	layer = UV2.x;
	kind = floor(UV2.y);
	extra = fract(UV2.y) * 1.02;
	if (use_pal > 0.5) {
		vec4 q = texelFetch(pal, ivec2(int(COLOR.r * 255.0 + 0.5), int(INSTANCE_CUSTOM.x + 0.5)), 0);
		COLOR.rgb = q.rgb;
		layer = floor(q.a * 32.0 + 0.5);
		inst = INSTANCE_CUSTOM.yz;
		if (lead > 0.0) {
			// Vitesse propre : w le long de l'avant, z en hauteur (repère du modèle).
			inst = vec2(0.0);
			VERTEX += vec3(0.0, INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w) * lead;
		}
	}
	if (kind > 0.5 && kind < 1.5) {
		// Les plaques de neige des toits et des appuis montent et fondent avec l'enneigement.
		VERTEX.y -= extra * (1.0 - clamp(cover * 1.15, 0.0, 1.15)) * 1.02 + 0.14 * smoothstep(0.24, 0.04, cover);
		if (cover < 0.03) { VERTEX = vec3(0.0); }      // plus de neige : la plaque disparaît
	}
	if (walk > 0.0) {
		float s = sin(TIME * 5.2 + phase);
		float leg = clamp((0.9 - VERTEX.y) / 0.9, 0.0, 1.0);
		VERTEX.z += sign(VERTEX.x) * s * leg * 0.24 * walk;
		float arm = step(0.5, extra) * clamp((1.42 - VERTEX.y) / 0.5, 0.0, 1.0);
		VERTEX.z -= sign(VERTEX.x) * s * arm * 0.16 * walk;
		VERTEX.y += abs(cos(TIME * 5.2 + phase)) * 0.022 * walk;
	}
	// Sapins : normales de cône, pour que tout le flanc au soleil s'éclaire au lieu de scintiller rameau par rameau.
	if (kind > 4.5 && kind < 5.5 && UV2.x > 9.5 && length(VERTEX.xz) > 0.0 && tree > 0.5) { NORMAL = normalize(NORMAL * 0.45 + vec3(VERTEX.x, 0.35 * length(VERTEX.xz), VERTEX.z) / max(length(VERTEX.xz), 0.01)); }
	if (pull > 0.5 && !IN_SHADOW_PASS) {
		vec3 w0 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 ray = CAMERA_POSITION_WORLD - w0;
		float rl = length(ray);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * (ray / rl * min(rl * 0.5, 0.42 + rl * 0.0046));
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	above = wpos.y - MODEL_MATRIX[3].y;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Pièce derrière la vitre : on suit le regard jusqu'aux murs d'une boîte (aucune géométrie en plus).
vec3 room(vec2 p, vec3 d, float id, float shop, out float curtain) {
	vec3 lo = shop > 0.5 ? vec3(-0.6, -0.55, 0.0) : vec3(-0.75, -0.95, 0.0);
	vec3 hi = shop > 0.5 ? vec3(3.7, 2.5, 4.2) : vec3(2.05, 1.75, 3.2);
	vec3 o = vec3(p, 0.0);
	vec3 inv = 1.0 / (d + vec3(1e-4));
	vec3 t = max((lo - o) * inv, (hi - o) * inv);
	float k = min(t.x, min(t.y, t.z));
	vec3 h = o + d * k;
	float r2 = hsh(vec2(id * 91.7, 3.1));
	vec3 wall = mix(vec3(0.62, 0.40, 0.22), vec3(0.78, 0.66, 0.50), r2);
	vec3 c;
	if (k == t.z) {
		c = wall;
		vec2 q = h.xy;
		if (shop > 0.5) {
			// Rayonnages garnis.
			float sh = fract(q.y * 1.7);
			vec2 cell = floor(vec2(q.x * 5.0, q.y * 1.7));
			float g = hsh(cell + id * 13.0);
			vec3 goods = mix(vec3(0.75, 0.42, 0.16), vec3(0.92, 0.80, 0.58), g);
			c = mix(goods, vec3(0.24, 0.13, 0.07), max(step(0.82, sh), step(0.8, fract(q.x * 5.0))));
			c *= 0.75 + 0.5 * step(0.12, sh);
		} else {
			float fr = step(abs(q.x - 0.5 - r2 * 0.5), 0.34) * step(abs(q.y - 0.75), 0.26);
			c = mix(c, mix(vec3(0.20, 0.30, 0.38), vec3(0.75, 0.55, 0.35), r2), fr);
			c = mix(c, vec3(0.23, 0.13, 0.08), step(q.y, -0.2) * step(abs(q.x - 0.7), 0.75));
		}
	} else if (k == t.y) {
		c = d.y > 0.0 ? vec3(0.62, 0.50, 0.38) : vec3(0.33, 0.20, 0.12);
	} else {
		c = wall * 0.72;
		if (shop > 0.5) {
			vec2 cell = floor(vec2(h.z * 4.0, h.y * 1.7));
			c = mix(mix(vec3(0.75, 0.42, 0.16), vec3(0.92, 0.80, 0.58), hsh(cell + id * 13.0)), vec3(0.24, 0.13, 0.07), max(step(0.82, fract(h.y * 1.7)), step(0.8, fract(h.z * 4.0))));
		}
	}
	// Lampe : halo chaud au milieu de la pièce, coins plus sombres.
	vec3 lp = shop > 0.5 ? vec3(1.5, 2.2, 1.8) : vec3(0.6, 1.35, 1.5);
	c *= 0.28 + 1.5 / (1.0 + 0.9 * dot(h - lp, h - lp));
	curtain = 0.0;
	if (shop < 0.5) {
		vec3 cp = o + d * (0.10 / max(d.z, 0.05));
		float w = 0.10 + 0.22 * hsh(vec2(id * 37.0, 8.0));
		float fold = 0.75 + 0.25 * sin(cp.x * 46.0);
		curtain = smoothstep(w, w - 0.02, cp.x) * step(hsh(vec2(id, 1.7)), 0.75) * fold;
	}
	return c;
}

void fragment() {
	vec3 tint = lin(COLOR.rgb);
	float ao = kind > 4.5 && kind < 5.5 ? COLOR.a : 1.0 - (1.0 - COLOR.a) * 0.66;
	vec3 wn = normalize(wnrm);
	vec3 n = normalize(NORMAL);
	float dist = length(VERTEX);
	int ly = int(layer + 0.5);
	vec2 uv = UV / TILE[ly];
	SPECULAR = 0.35;
	float room_id = fract(extra + inst.y);
	if (kind < 0.5) {
		// Entretien : les façades fatiguées grisent et ternissent.
		float g = dot(tint, vec3(0.3, 0.6, 0.1));
		tint = mix(tint, vec3(g) * vec3(1.0, 0.98, 0.95), inst.x * 0.7) * (1.0 - inst.x * 0.35);
		vec3 t = texture(mat_a, vec3(uv, SHEET[ly])).rgb;
		vec3 nr = texture(mat_n, vec3(uv, SHEET[ly])).rgb;
		// Usure : variation lente de teinte, bas des murs plus sombre et givré.
		float big = vnoise(wpos.xz * 0.35 + wpos.y * 0.5);
		vec3 c = tint * t * 4.2 * (0.88 + 0.24 * big);
		float close = 1.0 - smoothstep(25.0, 70.0, dist);
		if (ly == 1) {
			// Bardage : chaque lame a sa teinte, joints sombres, bois grisé par le soleil en haut des murs.
			float bd = floor(UV.y / 1.7 * 14.0);
			float r = hsh(vec2(bd, floor(UV.x / 3.1 + bd * 0.37)));
			c *= 0.80 + 0.40 * r;
			c = mix(c, vec3(dot(c, vec3(0.33))) * vec3(1.08, 1.0, 0.92), 0.35 * vnoise(vec2(UV.x * 0.4, bd * 0.7)));
		} else if (ly == 0) {
			// Crépi : coulures sous les appuis et patine en nuages.
			float run = vnoise(vec2(UV.x * 5.0, UV.y * 0.35)) * vnoise(vec2(UV.x * 1.1, UV.y * 0.9 + 3.0));
			c *= 1.0 - 0.22 * smoothstep(0.30, 0.65, run);
			c *= 0.82 + 0.10 * vnoise(UV * 1.7);
		} else if (ly == 3) {
			// Pierre : tons ocre et gris mêlés, joints enneigés.
			float r3 = vnoise(UV * 1.35);
			c *= mix(vec3(1.10, 0.98, 0.84), vec3(0.88, 0.95, 1.04), r3);
		} else if (ly == 12) {
			// Brique : rangs décalés, chaque brique a sa cuisson, joints clairs qui s'effacent avec la distance.
			vec2 bq = UV / vec2(0.46, 0.155);
			bq.x += 0.5 * mod(floor(bq.y), 2.0);
			vec2 bf = abs(fract(bq) - 0.5);
			float far = smoothstep(0.35, 1.1, max(fwidth(bq.x), fwidth(bq.y)));
			float joint = max(smoothstep(0.43, 0.48, bf.x), smoothstep(0.36, 0.45, bf.y)) * (1.0 - far);
			c *= mix(0.80 + 0.42 * hsh(floor(bq)), 1.0, far);
			c = mix(c, vec3(0.42, 0.39, 0.35), joint * 0.62 + far * 0.12);
		} else if (ly == 13) {
			// Zinc : bacs de cinquante centimètres, joint debout éclairé d'un côté.
			float st = fract(UV.x / 0.52);
			float sharp = 1.0 - smoothstep(0.2, 0.6, fwidth(UV.x / 0.52));
			c *= 0.92 + 0.12 * hsh(vec2(floor(UV.x / 0.52), 3.0));
			c *= 1.0 + sharp * (0.35 * smoothstep(0.90, 0.95, st) - 0.40 * smoothstep(0.96, 0.99, st));
		} else if (ly == 9 && extra > 0.9) {
			// Garde-corps lointain : les vides entre balustres sont peints.
			float bl = abs(fract(UV.x / 0.19) - 0.5) * 2.0;
			float gap = smoothstep(0.52, 0.72, bl + 0.18 * sin(UV.y * 9.0)) * step(0.10, UV.y) * step(UV.y, 0.84);
			c *= 1.0 - 0.80 * gap;
		}
		if (ly != 10 && ly != 13) { NORMAL = bump(n, VERTEX, uv, nr.rg, ly == 0 ? 0.7 : 1.15); }
		ROUGHNESS = ly == 13 ? 0.42 : ly == 10 ? 0.62 : clamp(nr.b * 0.9 + 0.12, 0.35, 1.0);
		// Neige posée sur ce qui regarde le ciel et n'est pas abrité.
		float s = smoothstep(0.62, 0.86, wn.y + (vnoise(wpos.xz * 5.0) - 0.5) * 0.25) * smoothstep(0.52, 0.80, COLOR.a);
		s = max(s, smoothstep(0.55, 0.0, wpos.y) * 0.45 * smoothstep(0.35, 0.65, vnoise(wpos.xz * 3.0 + wpos.y * 4.0)) * float(ly == 3));
		s *= smoothstep(0.02, 0.5, cover) * (1.0 - walk);
		c = mix(c, vec3(0.86, 0.88, 0.92), s);
		ROUGHNESS = mix(ROUGHNESS, 0.85, s);
		ALBEDO = c;
	} else if (kind < 1.5) {
		// Neige des toits : ondulations du vent, creux bleutés, tranche plus dense au bord.
		vec2 q = wpos.xz + wpos.y * 0.6;
		vec3 nr = texture(mat_n, vec3(q / 2.8, 6.0)).rgb;
		vec4 dr = texture(snow_tex, q / 9.0);
		float near = 1.0 - smoothstep(60.0, 260.0, dist);
		vec2 sl = (nr.rg - 0.5) * 0.45 * near + (dr.rg - 0.5) * 0.55;
		NORMAL = normalize(n - (VIEW_MATRIX * vec4(sl.x, 0.0, sl.y, 0.0)).xyz * wn.y);
		float hollow = smoothstep(0.62, 0.30, dr.b) * wn.y;
		ALBEDO = tint * mix(vec3(0.99), vec3(0.80, 0.87, 0.97), hollow * 0.32 + (1.0 - smoothstep(0.15, 0.7, wn.y)) * 0.55);
		ROUGHNESS = 0.78;
		float gl = step(0.993, hsh(floor(q * 42.0) + floor(VIEW.xy * 14.0))) * (1.0 - smoothstep(12.0, 42.0, dist));
		SPECULAR = 0.3 + gl * 0.7;
		ROUGHNESS -= gl * 0.5;
	} else if (kind < 2.5 || (kind > 5.5 && kind < 6.5)) {
		float shop = step(3.0, kind);
		vec3 dir = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
		vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), wn));
		float cur;
		vec3 d = vec3(dot(dir, t), dir.y, max(-dot(dir, wn), 0.03));
		vec3 c = room(UV, d, room_id, shop, cur);
		float on = shop > 0.5 ? 1.0 : smoothstep(room_id * 0.96, room_id * 0.96 + 0.03, lit);
		float power = on * mix(shop > 0.5 ? 0.55 : 0.22, 1.0, night);
		vec3 warm = mix(vec3(1.0, 0.70, 0.40), vec3(1.0, 0.84, 0.62), hsh(vec2(room_id * 57.0, 2.0)));
		vec3 e = c * warm * (power * 1.9) + c * vec3(0.55, 0.65, 0.8) * 0.10 * (1.0 - night);
		vec3 cc = mix(vec3(0.80, 0.72, 0.60), vec3(0.62, 0.22, 0.18), step(0.7, room_id));
		e = mix(e, cc * (warm * power * 0.75 + 0.10 * (1.0 - night)), clamp(cur, 0.0, 1.0) * 0.92);
		EMISSION = e;
		ALBEDO = vec3(0.015);
		ROUGHNESS = 0.06;
		SPECULAR = 0.75;
		METALLIC = 0.12;
		// Givre au bas des carreaux.
		float fr = smoothstep(0.16, 0.0, UV.y + (vnoise(UV * 14.0) - 0.5) * 0.12) * cover * 0.6;
		ALBEDO = mix(ALBEDO, vec3(0.8), fr);
		ROUGHNESS = mix(ROUGHNESS, 0.8, fr);
	} else if (kind < 3.5) {
		ALBEDO = tint * 0.7;
		EMISSION = tint * mix(0.12, 2.3, night);
		ROUGHNESS = 0.4;
	} else if (kind < 4.5) {
		float dirt = smoothstep(0.75, 0.2, wpos.y) * 0.55 * (0.6 + 0.4 * vnoise(wpos.xz * 6.0 + wpos.y * 9.0));
		vec3 c = mix(tint, vec3(0.42, 0.41, 0.40), dirt * 0.6);
		float s = smoothstep(0.86, 0.99, wn.y + (vnoise(wpos.xz * 7.0) - 0.5) * 0.12) * cover * 0.28;
		ALBEDO = mix(c, vec3(0.86, 0.88, 0.92), s);
		METALLIC = 0.10 * (1.0 - s) * (1.0 - dirt);
		ROUGHNESS = mix(mix(0.24, 0.7, dirt), 0.85, s);
		SPECULAR = 0.6;
	} else if (kind < 5.5) {
		// Épicéa : aiguilles sombres, bout des rameaux plus clair, neige portée selon l'enneigement.
		// Rameaux découpés dans la palme : dents obliques, plus fines vers le bord.
		float phase_ = UV.x * mix(6.5, 7.0, tree) - UV.y * 1.15;
		float sharp = 1.0 - smoothstep(0.25, 0.9, fwidth(phase_));
		float comb = mix(0.5, abs(fract(phase_) * 2.0 - 1.0), sharp);
		if (UV.y > 0.26 + 0.74 * mix(1.0, comb, sharp)) { discard; }
		float tuft = vnoise(vec2(wpos.x * 3.1 + wpos.z * 2.3, wpos.y * 4.0) * 2.2);
		vec3 green = tint * mix(vec3(0.72, 0.86, 0.98), vec3(1.22, 1.08, 0.72), tone);
		vec3 c = green * (0.55 + 0.85 * tuft) * (0.35 + 0.85 * ao) * (0.75 + 0.5 * comb);
		// Paquets de neige : posés sur le dessus des rameaux, glissés au bord ; certains arbres en ont perdu.
		float clump = vnoise(wpos.xz * 2.3 + wpos.y * 1.9) * 0.6 + vnoise(wpos.xz * 6.1 - wpos.y * 4.3) * 0.4;
		float s = smoothstep(0.50, 0.66, wn.y * 0.34 + ao * 0.30 + (clump - 0.5) * 0.95 + 0.20 - 0.16 * tone - UV.y * 0.10);
		c = mix(c, vec3(0.83, 0.86, 0.91) * (0.72 + 0.28 * ao), s * smoothstep(0.0, 0.9, cover) * 0.94);
		if (tree > 0.5) { NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz); }
		else if (!FRONT_FACING) { c *= 0.7; }
		ALBEDO = c;
		ROUGHNESS = 0.9;
		SPECULAR = 0.15;
	} else if (kind < 7.5) {
		ALBEDO = tint * 0.8;
		EMISSION = vec3(1.0, 0.93, 0.80) * night * 3.0;
		ROUGHNESS = 0.12;
		METALLIC = 0.3;
	} else if (kind < 8.5) {
		ALBEDO = tint;
		EMISSION = vec3(1.0, 0.06, 0.04) * (0.05 + night * 1.6);
		ROUGHNESS = 0.2;
	} else if (kind < 9.5) {
		// Pare-brise : habitacle sombre, ciel réfléchi selon l'angle, reflet doux vers le haut.
		vec3 rd = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
		float fres = 0.10 + 0.55 * pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
		vec3 sky = mix(vec3(0.16, 0.17, 0.18), vec3(0.62, 0.70, 0.78), smoothstep(-0.05, 0.55, rd.y)) * (1.0 - 0.9 * night);
		ALBEDO = vec3(0.020, 0.022, 0.026);
		EMISSION = sky * fres;
		ROUGHNESS = 0.18;
		SPECULAR = 0.25;
	} else if (kind < 10.5) {
		ALBEDO = vec3(0.70, 0.82, 0.92);
		ROUGHNESS = 0.12;
		SPECULAR = 0.8;
	} else {
		ALBEDO = tint;
		METALLIC = 0.75;
		ROUGHNESS = 0.38;
	}
	float occ = mix(1.0, ao, kind > 0.5 && kind < 1.5 ? 0.55 : 0.92);
	if (kind > 4.5 && kind < 5.5) { occ = mix(1.0, ao, 0.45); }
	AO = occ;
	ALBEDO *= mix(1.0, occ, 0.25) * clouds_on(wpos.xz);
	if (use_pal > 0.5 && tree < 0.5) {
		// Pied des murs plus sombre, neige du sol qui éclaire les façades et le dessous des toits, lampes de la rue le soir.
		ALBEDO *= mix(vec3(0.66, 0.70, 0.78), vec3(1.0), smoothstep(-0.2, 2.6, above));
		EMISSION += ALBEDO * (bounce.rgb * (0.55 - 0.45 * wn.y) * occ + lamp_on(wpos.xz + wn.xz * 2.5) * exp(-max(above, 0.0) * 0.30) * (0.8 + 1.4 * walk));
	}
	AO_LIGHT_AFFECT = 0.25;
}
